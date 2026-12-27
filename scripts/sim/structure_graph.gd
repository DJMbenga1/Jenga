class_name StructureGraph
extends RefCounted
## The authoritative structural state of one building.
##
## Members and joints form a graph. Each time something changes the graph
##   1. floods from the foundation and releases every island that lost its support path,
##   2. solves static equilibrium of what remains (FrameSolver, on a worker thread),
##   3. lets overloaded joints and columns creep towards failure at a rate set by the overload,
##   4. repeats until nothing is overloaded.
## It emits signals and never touches the scene tree, so it runs identically in headless tests
## and, later, on a multiplayer host.

## A member was crushed by overload. It is already out of the graph.
signal member_failed(member_id: int)
signal joint_snapped(joint_id: int)
## Members that lost every support path. They are already out of the graph.
signal island_detached(member_ids: PackedInt32Array)
signal solved()

## Which end of a joint is crushed when that joint fails in compression.
const CRUSH_SIDE := {"column_base": "b", "wall_base": "b", "wall_top": "a"}

var members: Array[StructuralMember] = []
var joints: Array[StructuralJoint] = []
## Tests set this to solve on the calling thread and get reproducible step counts.
var synchronous: bool = false

var solve_count: int = 0
var last_solve_ms: float = 0.0
var last_iterations: int = 0
var last_residual: float = 0.0
var failures_total: int = 0

## Set by scale_up. New joints and loads have to follow the same proportions.
var length_scale: float = 1.0
var force_scale: float = 1.0

var _by_key: Dictionary = {}
var _dirty: bool = true
var _topology_changed: bool = true
var _topology_version: int = 0
var _solved_version: int = -1
var _solver: FrameSolver
var _task: int = -1
var _job_nodes := PackedInt32Array()
var _job_joints := PackedInt32Array()
var _job_version: int = 0
var _since_solve: float = 0.0
var _has_baseline: bool = false


# --- Construction -------------------------------------------------------------------------------

func add_member(key: String, kind: String, material: String, level: int, size: Vector3,
		rest: Transform3D, fill: float = 1.0) -> StructuralMember:
	assert(not _by_key.has(key), "Duplicate member key %s" % key)
	var m := StructuralMember.new()
	var c := Tuning.component(kind)
	m.id = members.size()
	m.key = key
	m.kind = kind
	m.material = material
	m.level = level
	m.size = size
	m.rest = rest
	m.mass = size.x * size.y * size.z * fill * float(Tuning.material(material)["density"])
	m.max_hp = c["hp"]
	m.hp = m.max_hp
	m.value = int(c["value"])
	m.structural = c["structural"]
	m.vertical = c["vertical"]
	members.append(m)
	_by_key[key] = m.id
	return m


func connect_members(a: int, b: int, type: String, position: Vector3, axis: Vector3,
		strength: float = 1.0) -> StructuralJoint:
	var j := StructuralJoint.new()
	j.id = joints.size()
	j.a = a
	j.b = b
	j.position = position
	j.axis = axis.normalized()
	j.configure(type, strength)
	joints.append(j)
	if a != StructuralJoint.GROUND:
		members[a].joint_ids.append(j.id)
	members[b].joint_ids.append(j.id)
	return j


## Enlarges a finished design. Every length grows by `length` and every force by `force`; stiffness
## and strength follow, so utilisations stay what they were at design size.
func scale_up(length: float, force: float) -> void:
	length_scale = length
	force_scale = force
	for m in members:
		m.size *= length
		m.rest.origin *= length
		m.mass *= force
		m.art_scale = length
		for b: Dictionary in m.boxes:
			b["size"] = (b["size"] as Vector3) * length
			b["offset"] = (b["offset"] as Vector3) * length
	for j in joints:
		j.scale_by(force, length)


## Wedges a jack or prop between a floor and a ceiling while the building stands.
## `floor_id` may be StructuralJoint.GROUND.
func add_support(kind: String, material: String, floor_id: int, ceiling_id: int, foot: Vector3,
		height: float, width: float, preload_force: float) -> StructuralMember:
	var level := 0 if floor_id < 0 else members[floor_id].level
	var m := add_member("T%d/%s" % [members.size(), kind], kind, material, level, Vector3(width, height, width),
			Transform3D(Basis(), foot + Vector3(0, height * 0.5, 0)), 0.5)
	m.art_scale = 1.0
	m.fresh = true
	m.temporary = true
	m.preload_force = preload_force
	for end in [[floor_id, m.id, kind + "_foot", foot], [m.id, ceiling_id, kind + "_head", foot + Vector3(0, height, 0)]]:
		var j := connect_members(end[0], end[1], end[2], (end[3] as Vector3) / length_scale, Vector3.UP)
		j.scale_by(force_scale, length_scale)
	_mark_topology()
	return m


## Straps a member: heals it and strengthens all its connections. Works once per member.
func reinforce(member_id: int, factor: float) -> bool:
	var m := members[member_id]
	if not m.is_intact() or m.reinforced or m.host_id >= 0:
		return false
	m.reinforced = true
	m.max_hp *= factor
	m.hp = m.max_hp
	m.creep = 0.0
	for jid in m.joint_ids:
		if not joints[jid].broken:
			joints[jid].reinforce(factor)
	_dirty = true
	return true


func host(member_id: int, host_id: int) -> void:
	members[member_id].host_id = host_id
	members[host_id].hosted_ids.append(member_id)


func find(key: String) -> StructuralMember:
	return members[_by_key[key]] if _by_key.has(key) else null


# --- Changes from gameplay ----------------------------------------------------------------------

## Reduces hit points. Returns true when this blow finished the member; the caller then removes it.
func damage(member_id: int, amount: float) -> bool:
	var m := members[member_id]
	if not m.is_intact() or m.kind == "platform":
		return false
	var before := m.damage_ratio()
	m.hp = maxf(0.0, m.hp - amount)
	if absf(m.damage_ratio() - before) > 0.05:
		_dirty = true
	return m.hp <= 0.0


## A sudden extra shock on a member that is already near its limit.
func stress(member_id: int, amount: float) -> void:
	var m := members[member_id]
	if m.is_intact():
		m.creep = minf(0.99, m.creep + amount)
		_dirty = true


## Takes a member out of the structure. Hosted members it carried are released as islands.
func remove(member_id: int, new_state: StructuralMember.State) -> void:
	var m := members[member_id]
	if not m.is_intact():
		return
	m.state = new_state
	for jid in m.joint_ids:
		joints[jid].broken = true
	if m.host_id >= 0 and members[m.host_id].is_intact():
		_dirty = true
	else:
		_mark_topology()
	for hid in m.hosted_ids:
		if members[hid].is_intact():
			_release(PackedInt32Array([hid]))


## loads: member id -> {"force": kN, "torque": kNm}. Members not listed carry nothing.
func set_live_loads(loads: Dictionary) -> void:
	var threshold := Tuning.sim("load_change_threshold")
	for m in members:
		if not m.is_intact() or m.host_id >= 0:
			continue
		var f := Vector3.ZERO
		var t := Vector3.ZERO
		if loads.has(m.id):
			f = loads[m.id]["force"]
			t = loads[m.id]["torque"]
		if (f - m.live_force).length() > threshold or (t - m.live_torque).length() > threshold:
			m.live_force = f
			m.live_torque = t
			_dirty = true


# --- Queries ------------------------------------------------------------------------------------

## True when the current topology is solved and nothing is on its way to failing. A small change in
## resting load may still be waiting for a solve; callers should see this hold for a moment.
func is_settled() -> bool:
	return _solved_version == _topology_version and not has_overload()


func has_overload() -> bool:
	for j in joints:
		if not j.broken and j.utilisation > 1.0:
			return true
	return false


func max_strain() -> float:
	var worst := 0.0
	for j in joints:
		if not j.broken:
			worst = maxf(worst, j.utilisation)
	return worst


func intact_count(solver_only: bool = false) -> int:
	var n := 0
	for m in members:
		if m.is_intact() and (not solver_only or m.host_id < 0):
			n += 1
	return n


func standing_value() -> int:
	var total := 0
	for m in members:
		if m.is_intact():
			total += m.value
	return total


# --- Simulation step ----------------------------------------------------------------------------

func tick(delta: float) -> void:
	_since_solve += delta
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_collect()
	if _topology_changed:
		_topology_changed = false
		_release_unsupported()
	if _dirty and _task < 0 and _since_solve >= Tuning.sim("min_solve_interval"):
		_launch()
	if _solved_version == _topology_version:
		_creep(delta)


## Blocks until the current state is solved. For construction and tests.
func solve_now() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _topology_changed:
		_topology_changed = false
		_release_unsupported()
	var was := synchronous
	synchronous = true
	_launch()
	synchronous = was


func shutdown() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _mark_topology() -> void:
	_topology_version += 1
	_topology_changed = true
	_dirty = true


func _launch() -> void:
	_dirty = false
	_since_solve = 0.0
	_job_version = _topology_version
	_solver = _build_job()
	if synchronous:
		_solver.solve()
		_collect()
	else:
		_task = WorkerThreadPool.add_task(_solver.solve, true, "structural solve")


func _build_job() -> FrameSolver:
	var s := FrameSolver.new()
	s.tolerance = Tuning.sim("solver_tolerance")
	s.max_iterations = int(Tuning.sim("solver_max_iterations"))
	var g := Tuning.sim("gravity") / 1000.0
	var index := PackedInt32Array()
	index.resize(members.size())
	index.fill(-1)
	_job_nodes.clear()
	_job_joints.clear()
	for m in members:
		if not m.is_intact() or m.host_id >= 0:
			continue
		index[m.id] = _job_nodes.size()
		_job_nodes.append(m.id)
		var f := m.live_force + Vector3(0, -m.mass * g, 0)
		var t := m.live_torque
		for hid in m.hosted_ids:
			var h := members[hid]
			if h.is_intact():
				var hf := Vector3(0, -h.mass * g, 0)
				f += hf
				t += (h.rest.origin - m.rest.origin).cross(hf)
		s.force.append(f)
		s.torque.append(t)
		s.u.append(m.displacement)
		s.w.append(m.rotation)
	s.node_count = _job_nodes.size()
	for id in _job_nodes:
		var jack := members[id]
		if jack.preload_force > 0.0:
			_push_apart(s, index, jack)
	var soft := Tuning.sim("damaged_stiffness")
	for j in joints:
		if j.broken:
			continue
		_job_joints.append(j.id)
		var origin_a := j.position
		if j.a == StructuralJoint.GROUND:
			s.ja.append(s.node_count)
		else:
			s.ja.append(index[j.a])
			origin_a = members[j.a].rest.origin
		s.jb.append(index[j.b])
		s.ra.append(j.position - origin_a)
		s.rb.append(j.position - members[j.b].rest.origin)
		s.axis.append(j.axis)
		var k := lerpf(1.0, soft, _joint_damage(j))
		s.kn.append(j.kn * k)
		s.ks.append(j.ks * k)
		s.kr.append(j.kr * k)
	return s


## A pumped jack lifts what is above it and leans on what is below.
func _push_apart(s: FrameSolver, index: PackedInt32Array, jack: StructuralMember) -> void:
	for jid in jack.joint_ids:
		var j := joints[jid]
		var id := j.other(jack.id)
		if j.broken or id < 0:
			continue
		var f := Vector3(0, jack.preload_force if j.a == jack.id else -jack.preload_force, 0)
		s.force[index[id]] += f
		s.torque[index[id]] += (j.position - members[id].rest.origin).cross(f)


func _joint_damage(j: StructuralJoint) -> float:
	var d := maxf(j.damage, members[j.b].damage_ratio())
	if j.a != StructuralJoint.GROUND:
		d = maxf(d, members[j.a].damage_ratio())
	return minf(d, 1.0)


func _collect() -> void:
	var s := _solver
	solve_count += 1
	last_solve_ms = s.elapsed_ms
	last_iterations = s.iterations
	last_residual = s.residual
	_solved_version = _job_version
	for i in _job_nodes.size():
		var m := members[_job_nodes[i]]
		m.displacement = s.u[i]
		m.rotation = s.w[i]
		m.strain = 0.0
		if not _has_baseline or m.fresh:
			m.fresh = false
			m.rest_displacement = m.displacement
			m.rest_rotation = m.rotation
	_has_baseline = true
	for i in _job_joints.size():
		var j := joints[_job_joints[i]]
		if j.broken:
			continue
		var f := s.joint_force[i]
		j.axial = f.dot(j.axis)
		j.shear = (f - j.axis * j.axial).length()
		# The push of a pumped jack comes on top of what its springs carry.
		j.axial -= members[j.b].preload_force
		if j.a != StructuralJoint.GROUND:
			j.axial -= members[j.a].preload_force
		j.moment = s.joint_moment[i].length()
	_refresh_utilisation()
	solved.emit()


func _refresh_utilisation() -> void:
	var weak := Tuning.sim("damaged_capacity")
	for j in joints:
		if j.broken:
			continue
		var cap := lerpf(1.0, weak, _joint_damage(j))
		var axial_cap := j.cap_compression if j.axial < 0.0 else j.cap_tension
		j.utilisation = (absf(j.axial) / axial_cap + j.shear / j.cap_shear
				+ j.moment / j.cap_moment) / cap
		var b := members[j.b]
		b.strain = maxf(b.strain, j.utilisation)
		if j.a != StructuralJoint.GROUND:
			members[j.a].strain = maxf(members[j.a].strain, j.utilisation)


# --- Failure ------------------------------------------------------------------------------------

func _creep(delta: float) -> void:
	var rate := Tuning.sim("creep_rate")
	var base := Tuning.sim("creep_floor")
	var cap := Tuning.sim("creep_overload_cap")
	var crushed := PackedInt32Array()
	var snapped_any := false
	var soften := false
	for j in joints:
		if j.broken or j.utilisation <= 1.0:
			continue
		var step := rate * (minf(j.utilisation - 1.0, cap) + base) * delta
		if CRUSH_SIDE.has(j.type) and j.axial <= 0.0:
			var victim: StructuralMember = members[j.b if CRUSH_SIDE[j.type] == "b" else j.a]
			if not victim.is_intact():
				continue
			var before := victim.creep
			victim.creep = minf(1.0, victim.creep + step)
			soften = soften or int(before * 4.0) != int(victim.creep * 4.0)
			if victim.creep >= 1.0 and not crushed.has(victim.id):
				crushed.append(victim.id)
		else:
			var before := j.damage
			j.damage = minf(1.0, j.damage + step)
			soften = soften or int(before * 4.0) != int(j.damage * 4.0)
			if j.damage >= 1.0:
				j.broken = true
				snapped_any = true
				failures_total += 1
				joint_snapped.emit(j.id)
	for id in crushed:
		failures_total += 1
		remove(id, StructuralMember.State.LOOSE)
		member_failed.emit(id)
	if snapped_any:
		_mark_topology()
	elif soften:
		_dirty = true


func _release_unsupported() -> void:
	var seen := PackedByteArray()
	seen.resize(members.size())
	var queue := PackedInt32Array()
	for j in joints:
		if not j.broken and j.a == StructuralJoint.GROUND and seen[j.b] == 0:
			seen[j.b] = 1
			queue.append(j.b)
	_flood(queue, seen)
	for m in members:
		if m.is_intact() and m.host_id < 0 and seen[m.id] == 0:
			seen[m.id] = 1
			_release(_flood(PackedInt32Array([m.id]), seen))


func _flood(queue: PackedInt32Array, seen: PackedByteArray) -> PackedInt32Array:
	var head := 0
	while head < queue.size():
		var id := queue[head]
		head += 1
		for jid in members[id].joint_ids:
			var j := joints[jid]
			if j.broken:
				continue
			var next := j.other(id)
			if next >= 0 and seen[next] == 0:
				seen[next] = 1
				queue.append(next)
	return queue


func _release(ids: PackedInt32Array) -> void:
	var all := ids.duplicate()
	for id in ids:
		for hid in members[id].hosted_ids:
			if members[hid].is_intact():
				all.append(hid)
	for id in all:
		members[id].state = StructuralMember.State.LOOSE
	island_detached.emit(all)

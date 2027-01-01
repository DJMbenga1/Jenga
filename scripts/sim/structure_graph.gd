class_name StructureGraph
extends RefCounted
## The authoritative structural state of one building.
##
## Members and joints form a graph. Each time something changes the graph
##   1. floods from the foundation and releases every island that lost its support path,
##   2. solves static equilibrium of what remains (FrameSolver, on a worker thread),
##   3. adds what plain statics leaves out: leaning members are pushed further over by the load they
##      carry, columns that lost their beams buckle sooner, and load that arrives suddenly hits harder,
##   4. lets overloaded joints and columns creep towards failure at a rate set by the overload,
##   5. repeats until nothing is overloaded.
## It emits signals and never touches the scene tree, so it runs identically in headless tests
## and, later, on a multiplayer host.

## A member was crushed by overload. It is already out of the graph.
signal member_failed(member_id: int)
signal joint_snapped(joint_id: int)
## Members that lost every support path. They are already out of the graph.
signal island_detached(member_ids: PackedInt32Array)
signal solved()

## How far the current solve has come.
enum Stage { IDLE, NODES, JOINTS, SOLVING, MEMBERS, FORCES }
const JOINTS_PER_TICK := 560

## Which end of a joint is crushed when that joint fails in compression.
const CRUSH_SIDE := {"column_base": "b", "wall_base": "b", "wall_top": "a"}

var members: Array[StructuralMember] = []
var joints: Array[StructuralJoint] = []
## Tests set this to solve on the calling thread and get reproducible step counts.
var synchronous: bool = false
## How much faster than usual overloaded parts give way. Raised when a turn has to come to an end.
var haste: float = 1.0

## Everything built after the start, in order: what to call to get the same component with the same number.
var additions: Array = []
## Members that are no longer as they were. Whoever passes on changes empties this, see StructuralMember.mark().
var news: Array[int] = []

var solve_count: int = 0
var last_solve_ms: float = 0.0
var last_iterations: int = 0
var last_residual: float = 0.0
var failures_total: int = 0
## Highest utilisation anywhere, kept up to date for whoever wants to look worried.
var worst: float = 0.0

## Set by scale_up. New joints and loads have to follow the same proportions.
var length_scale: float = 1.0
var force_scale: float = 1.0

var _strain_seen: int = -100
var _strain_then: float = 0.0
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
## Something was lost since the last solve, so the load it carried lands on its neighbours with a jolt.
var _lost_something: bool = false
var _job_lost: bool = false
var _surging: Dictionary = {}
var _surge_clock: float = 0.0
## Solves in a row that only followed the leaning. It either settles or ends in a failure.
var _lean_passes: int = 0
var _stage: Stage = Stage.IDLE
## Next joint to be gathered or collected.
var _next: int = 0
var _index := PackedInt32Array()
var _worst_next: float = 0.0
## Joints past their limit.
var _over: Dictionary = {}


# --- Construction -------------------------------------------------------------------------------

func add_member(key: String, kind: String, material: String, level: int, size: Vector3,
		rest: Transform3D, fill: float = 1.0) -> StructuralMember:
	assert(not _by_key.has(key), "Duplicate member key %s" % key)
	var m := StructuralMember.new()
	var c := Tuning.component(kind)
	m.id = members.size()
	m.news = news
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
		height: float, width: float, take_up: float) -> StructuralMember:
	additions.append(["support", kind, material, floor_id, ceiling_id, foot, height, width, take_up])
	var level := 0 if floor_id < 0 else members[floor_id].level
	var m := add_member("T%d/%s" % [members.size(), kind], kind, material, level, Vector3(width, height, width),
			Transform3D(Basis(), foot + Vector3(0, height * 0.5, 0)), 0.5)
	m.art_scale = 1.0
	m.fresh = true
	m.temporary = true
	# Under a hanging column it is wedged tight. Pushing a sound floor all the way up would break it.
	if not members[ceiling_id].vertical:
		m.slack = maxf(0.0, _drop_at(ceiling_id, foot + Vector3(0, height, 0)) - _drop_at(floor_id, foot)) * (1.0 - take_up)
	for end in [[floor_id, m.id, kind + "_foot", foot], [m.id, ceiling_id, kind + "_head", foot + Vector3(0, height, 0)]]:
		var j := connect_members(end[0], end[1], end[2], (end[3] as Vector3) / length_scale, Vector3.UP)
		j.scale_by(force_scale, length_scale)
	_mark_topology()
	return m


## Leans a beam from the ground against a column while the building stands. It takes push as well as pull.
func add_rake(kind: String, material: String, column_id: int, foot: Vector3, head: Vector3, width: float) -> StructuralMember:
	additions.append(["rake", kind, material, column_id, foot, head, width])
	var along := (head - foot).normalized()
	var flat := along.slide(Vector3.UP).normalized()
	var side := Vector3.UP.cross(flat)
	var m := add_member("T%d/%s" % [members.size(), kind], kind, material, 0, Vector3(width, foot.distance_to(head), width),
			Transform3D(Basis(side, along, side.cross(along)), (foot + head) * 0.5), 0.35)
	m.art_scale = 1.0
	m.fresh = true
	m.temporary = true
	for end in [[StructuralJoint.GROUND, m.id, kind + "_foot", foot], [m.id, column_id, kind + "_head", head]]:
		var j := connect_members(end[0], end[1], end[2], (end[3] as Vector3) / length_scale, along)
		j.scale_by(force_scale, length_scale)
	_mark_topology()
	return m


## How far a point of a member has sunk under load.
func _drop_at(id: int, at: Vector3) -> float:
	if id < 0:
		return 0.0
	var m := members[id]
	return -(m.displacement + m.rotation.cross(at - m.rest.origin)).y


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


## Mortar: undoes damage to a member and its joints. Returns false if there is nothing to repair.
func repair(member_id: int) -> bool:
	var m := members[member_id]
	if not m.is_intact() or m.kind == "platform":
		return false
	var worst := m.damage_ratio()
	for jid in m.joint_ids:
		worst = maxf(worst, 0.0 if joints[jid].broken else joints[jid].damage)
	if worst < 0.03:
		return false
	m.hp = m.max_hp
	m.creep = 0.0
	for jid in m.joint_ids:
		if not joints[jid].broken:
			joints[jid].damage = 0.0
	_dirty = true
	return true


## A little less damage to a member and its joints. Returns false if there was nothing wrong with it.
func mend(member_id: int, amount: float) -> bool:
	var m := members[member_id]
	if not m.is_intact() or m.kind == "platform":
		return false
	var share := amount / m.max_hp
	var better := m.hp < m.max_hp or m.creep > 0.0
	m.hp = minf(m.max_hp, m.hp + amount)
	m.creep = maxf(0.0, m.creep - share)
	for jid in m.joint_ids:
		var j := joints[jid]
		if not j.broken and j.damage > 0.0:
			j.damage = maxf(0.0, j.damage - share)
			better = true
	if better:
		_dirty = true
	return better


## The member now standing where `id` was built, or -1.
func standing_at(id: int) -> int:
	while id >= 0 and not members[id].is_intact():
		id = members[id].replaced_by
	return id


## Joints of a lost member whose other end still stands (or has been rebuilt).
func open_joints(id: int) -> Array[StructuralJoint]:
	var out: Array[StructuralJoint] = []
	for jid in members[id].joint_ids:
		var j := joints[jid]
		var o := j.other(id)
		if o == StructuralJoint.GROUND or (not members[o].temporary and standing_at(o) >= 0):
			out.append(j)
	return out


## Whether anything is left that a copy of a lost member could be fastened to.
func can_rebuild(id: int) -> bool:
	var m := members[id]
	if m.is_intact() or m.replaced_by >= 0:
		return false
	return standing_at(m.host_id) >= 0 if m.host_id >= 0 else not open_joints(id).is_empty()


## Builds a copy of a lost member in the same place, connected to whatever is still there.
## `on`: what it hangs on, if somebody else has already worked that out.
func rebuild(id: int, on := -2) -> StructuralMember:
	var old := members[id]
	if on == -2:
		on = standing_at(old.host_id) if old.host_id >= 0 else -1
	additions.append(["rebuild", id, on])
	var m := add_member("%s+%d" % [old.key, members.size()], old.kind, old.material, old.level, old.size, old.rest)
	m.mass = old.mass
	m.art_scale = old.art_scale
	m.style = old.style
	m.boxes = old.boxes
	m.value = 0
	m.credited = true
	m.rebuilt = true
	m.fresh = true
	for j in open_joints(id):
		var a := j.a if j.a == StructuralJoint.GROUND else (m.id if j.a == id else standing_at(j.a))
		var b := m.id if j.b == id else standing_at(j.b)
		connect_members(a, b, j.type, j.position, j.axis).copy_from(j)
	if on >= 0:
		host(m.id, on)
	old.replaced_by = m.id
	_mark_topology()
	return m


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


## Part of the material around a connection is gone. With all of it gone nothing connects any more.
func loosen(joint_id: int, share: float, may_break: bool) -> void:
	var j := joints[joint_id]
	if j.broken:
		return
	if may_break and share > 0.97:
		j.broken = true
		failures_total += 1
		j.snapped_at = failures_total
		_lost_something = true
		joint_snapped.emit(j.id)
		_mark_topology()
	elif share * 0.85 > j.damage + 0.03:
		j.damage = share * 0.85
		_dirty = true


## A sudden extra shock on a member that is already near its limit.
func stress(member_id: int, amount: float) -> void:
	var m := members[member_id]
	if m.is_intact():
		m.creep = minf(0.99, m.creep + amount)
		_dirty = true


## A blow that is felt all around: whatever carries load near `at` carries more of it for a moment.
func shock(at: Vector3, radius: float, power: float) -> void:
	if power < 0.01:
		return
	for j in joints:
		if j.broken or j.steady < 0.1:
			continue
		var d := j.position.distance_to(at)
		if d < radius:
			_surge(j, j.steady * power * (1.0 - d / radius))


func _surge(j: StructuralJoint, amount: float) -> void:
	if amount <= j.surge:
		return
	j.surge = amount
	j.utilisation = j.steady + amount
	_surging[j.id] = true
	if j.utilisation > 1.0:
		_over[j.id] = true
	members[j.b].strain = maxf(members[j.b].strain, j.utilisation)
	if j.a != StructuralJoint.GROUND:
		members[j.a].strain = maxf(members[j.a].strain, j.utilisation)
	worst = maxf(worst, j.utilisation)


## Shocks die away. Ten times a second is often enough.
func _calm(delta: float) -> void:
	if _surging.is_empty():
		return
	_surge_clock += delta
	if _surge_clock < 0.1:
		return
	var keep := exp(-Tuning.sim("surge_decay") * _surge_clock)
	_surge_clock = 0.0
	var touched := {}
	for id: int in _surging.keys():
		var j := joints[id]
		j.surge = j.surge * keep if not j.broken else 0.0
		if j.surge < 0.015:
			j.surge = 0.0
			_surging.erase(id)
		j.utilisation = j.steady + j.surge
		touched[j.b] = true
		if j.a != StructuralJoint.GROUND:
			touched[j.a] = true
	for id: int in touched:
		var m := members[id]
		m.strain = 0.0
		for jid in m.joint_ids:
			if not joints[jid].broken:
				m.strain = maxf(m.strain, joints[jid].utilisation)
	if _surging.is_empty():
		worst = max_strain()


## Takes a member out of the structure. Hosted members it carried are released as islands.
func remove(member_id: int, new_state: StructuralMember.State) -> void:
	var m := members[member_id]
	if not m.is_intact():
		return
	_lost_something = true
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


## A hosted member loses its hold on a host that still stands.
func release_hosted(member_id: int) -> void:
	if members[member_id].is_intact():
		_release(PackedInt32Array([member_id]))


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


## Members of the frame that took part in the last solve.
func frame_ids() -> PackedInt32Array:
	return _job_nodes.duplicate()


## Goes up whenever something is lost or added.
func version() -> int:
	return _topology_version


func has_overload() -> bool:
	for id: int in _over:
		var j := joints[id]
		if not j.broken and j.utilisation > 1.0:
			return true
	return false


## The same for whoever asks all the time: at most a tenth of a second old.
func recent_strain() -> float:
	var now := Engine.get_physics_frames()
	if now - _strain_seen >= 6 or now < _strain_seen:
		_strain_seen = now
		_strain_then = max_strain()
	return _strain_then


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
	# First of all: whatever hangs on nothing must never get into a solve, its forces would be endless.
	if _topology_changed:
		_topology_changed = false
		_release_unsupported()
	if _stage != Stage.IDLE:
		_advance(false)
	if _dirty and _stage == Stage.IDLE and _since_solve >= Tuning.sim("min_solve_interval"):
		_launch()
	_calm(delta)
	# While the next solve is under way the last one still says who is in trouble. A collapse does not
	# wait for the arithmetic, it is only a little more careful.
	if not _over.is_empty():
		_creep(delta if _solved_version == _topology_version else delta * Tuning.sim("creep_unsolved"))


## Blocks until the current state is solved. For construction and tests.
func solve_now() -> void:
	_finish()
	if _topology_changed:
		_topology_changed = false
		_release_unsupported()
	_launch()
	_finish()


func shutdown() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

func _mark_topology() -> void:
	_topology_version += 1
	_topology_changed = true
	_dirty = true


func _launch() -> void:
	_since_solve = 0.0
	_stage = Stage.NODES
	if synchronous:
		_finish()


func _finish() -> void:
	while _stage != Stage.IDLE:
		_advance(true)


## One step of a solve. The work around the solver itself is spread over several ticks, because all of
## it at once is a visible hitch. `wait`: do everything now.
func _advance(wait: bool) -> void:
	match _stage:
		Stage.NODES:
			_dirty = false
			_job_version = _topology_version
			_job_lost = _job_lost or (_lost_something and _has_baseline)
			_lost_something = false
			_gather_nodes()
			_next = 0
			_stage = Stage.JOINTS
		Stage.JOINTS:
			# If something breaks meanwhile, this still works out the frame as it was at the start. Starting over
			# every time would mean that a cascade never gets an answer.
			_gather_joints(_job_joints.size() if wait else _next + JOINTS_PER_TICK)
			if _next < _job_joints.size():
				return
			if wait:
				_solver.solve()
				_stage = Stage.MEMBERS
			else:
				_task = WorkerThreadPool.add_task(_solver.solve, true, "structural solve")
				_stage = Stage.SOLVING
		Stage.SOLVING:
			if not wait and not WorkerThreadPool.is_task_completed(_task):
				return
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			_stage = Stage.MEMBERS
		Stage.MEMBERS:
			_collect_members()
			_next = 0
			_stage = Stage.FORCES
		Stage.FORCES:
			_collect_forces(_job_joints.size() if wait else _next + JOINTS_PER_TICK)
			if _next < _job_joints.size():
				return
			for id in _job_nodes:
				members[id].strain = members[id].strain_next
			worst = _worst_next
			_solved_version = _job_version
			_job_lost = false
			_stage = Stage.IDLE
			solved.emit()


func _gather_nodes() -> void:
	var s := FrameSolver.new()
	_solver = s
	s.tolerance = Tuning.sim("solver_tolerance")
	s.max_iterations = int(Tuning.sim("solver_max_iterations"))
	var g := Tuning.sim("gravity") / 1000.0
	var lean_gain := Tuning.sim("lean")
	var lean_max := Tuning.sim("lean_max")
	_index.resize(members.size())
	_index.fill(-1)
	_job_nodes.clear()
	_job_joints.clear()
	var storeys := {}
	for m in members:
		if m.host_id >= 0 or m.state != StructuralMember.State.INTACT:
			continue
		_index[m.id] = _job_nodes.size()
		_job_nodes.append(m.id)
		var f := m.live_force + Vector3(0, -m.mass * g, 0)
		var t := m.live_torque
		for hid in m.hosted_ids:
			var h := members[hid]
			if h.is_intact():
				var hf := Vector3(0, -h.mass * g, 0)
				f += hf
				t += (h.rest.origin - m.rest.origin).cross(hf)
		if _has_baseline and not m.fresh and m.vertical:
			m.lean = ((m.rotation - m.rest_rotation) * lean_gain).limit_length(lean_max)
			if m.lean.length_squared() > 1e-8:
				t += _overturning(m)
		s.force.append(f)
		s.torque.append(t)
		s.place.append(m.rest.origin)
		s.group.append(storeys.get_or_add(m.level, storeys.size()))
		s.u.append(m.displacement)
		s.w.append(m.rotation)
	for j in joints:
		if not j.broken:
			_job_joints.append(j.id)
	s.node_count = _job_nodes.size()
	s.groups = storeys.size()
	for id in _job_nodes:
		if members[id].temporary:
			_push_apart(s, _index, members[id])


func _gather_joints(until: int) -> void:
	var s := _solver
	var soft := Tuning.sim("damaged_stiffness")
	until = mini(until, _job_joints.size())
	while _next < until:
		var j := joints[_job_joints[_next]]
		_next += 1
		if j.a == StructuralJoint.GROUND:
			s.ja.append(s.node_count)
			s.ra.append(Vector3.ZERO)
		else:
			s.ja.append(_index[j.a])
			s.ra.append(j.position - members[j.a].rest.origin)
		s.jb.append(_index[j.b])
		s.rb.append(j.position - members[j.b].rest.origin)
		s.axis.append(j.axis)
		var k := lerpf(1.0, soft, _joint_damage(j))
		s.kn.append(j.kn * k)
		s.ks.append(j.ks * k)
		s.kr.append(j.kr * k)

## A support is solved as if it stood under an unloaded building. Its slack takes back what that is too much.
func _push_apart(s: FrameSolver, index: PackedInt32Array, jack: StructuralMember) -> void:
	jack.preload_force = 0.0
	for jid in jack.joint_ids:
		if not joints[jid].broken:
			var k := lerpf(1.0, Tuning.sim("damaged_stiffness"), _joint_damage(joints[jid]))
			jack.preload_force = -joints[jid].kn * 0.5 * k * jack.slack
	if jack.preload_force == 0.0:
		return
	for jid in jack.joint_ids:
		var j := joints[jid]
		var id := j.other(jack.id)
		if j.broken or id < 0:
			continue
		var f := Vector3(0, jack.preload_force if j.a == jack.id else -jack.preload_force, 0)
		s.force[index[id]] += f
		s.torque[index[id]] += (j.position - members[id].rest.origin).cross(f)


## A leaning column or wall no longer has its load straight above its foot. That offset turns it over
## further, so past a certain load a lean feeds itself.
func _overturning(m: StructuralMember) -> Vector3:
	var t := Vector3.ZERO
	for jid in m.joint_ids:
		var j := joints[jid]
		if not j.broken:
			t += m.lean.cross(j.position - m.rest.origin).cross(j.force if j.a == m.id else -j.force)
	return t


## Beams hold a column upright half way up the building. With none left in one direction it is twice as
## slender that way and buckles under less; a wall that lost its hold at the top stands free.
func _brace(m: StructuralMember) -> void:
	m.bracing = 1.0
	if m.temporary or not m.vertical:
		return
	var had := 0
	var has := 0
	for jid in m.joint_ids:
		var j := joints[jid]
		var side := 0
		if m.kind == "column":
			if j.type != "column_beam" or j.position.y < m.rest.origin.y:
				continue
			side = 1 if absf(j.axis.x) > 0.7 else 2
		elif j.type == "wall_top" and j.a == m.id:
			side = 4
		had |= side
		if not j.broken:
			has |= side
	var lost := had & ~has
	if lost & 4:
		m.bracing = Tuning.sim("free_wall")
	elif lost != 0:
		var left: Array = Tuning.file("structure")["sim"]["unbraced"]
		m.bracing = left[1] if lost == 3 else left[0]


func _joint_damage(j: StructuralJoint) -> float:
	var d := maxf(j.damage, members[j.b].damage_ratio())
	if j.a != StructuralJoint.GROUND:
		d = maxf(d, members[j.a].damage_ratio())
	return minf(d, 1.0)


func _collect_members() -> void:
	var s := _solver
	solve_count += 1
	last_solve_ms = s.elapsed_ms
	last_iterations = s.iterations
	last_residual = s.residual
	_worst_next = 0.0
	var rebrace := _solved_version != _job_version
	for i in _job_nodes.size():
		var m := members[_job_nodes[i]]
		m.displacement = s.u[i]
		m.rotation = s.w[i]
		m.strain_next = 0.0
		if m.vertical and rebrace:
			_brace(m)
		if not _has_baseline or m.fresh:
			m.fresh = false
			m.rest_displacement = m.displacement
			m.rest_rotation = m.rotation
	if not _has_baseline:
		_job_lost = false
	_has_baseline = true
	_follow_lean()


func _collect_forces(until: int) -> void:
	var s := _solver
	var weak := Tuning.sim("damaged_capacity")
	var share := Tuning.sim("surge")
	until = mini(until, _job_joints.size())
	while _next < until:
		var j := joints[_job_joints[_next]]
		var f := s.joint_force[_next]
		var moment := s.joint_moment[_next].length()
		_next += 1
		if j.broken:
			continue
		var b := members[j.b]
		var a: StructuralMember = members[j.a] if j.a != StructuralJoint.GROUND else null
		j.force = f
		j.axial = f.dot(j.axis)
		j.shear = (f - j.axis * j.axial).length()
		# The slack of a support comes off what its springs carry.
		j.axial -= b.preload_force
		if a != null:
			j.axial -= a.preload_force
		j.moment = moment
		var cap := lerpf(1.0, weak, _joint_damage(j))
		if j.axial < 0.0 and b.bracing < 1.0 and CRUSH_SIDE.get(j.type, "") == "b":
			cap *= b.bracing
		var load := (absf(j.axial) / (j.cap_compression if j.axial < 0.0 else j.cap_tension) + j.shear / j.cap_shear
				+ moment / j.cap_moment) / cap
		# Load that arrives all at once hits harder than the same load at rest.
		if _job_lost and load > j.steady + 0.03:
			_surging[j.id] = true
			j.surge = maxf(j.surge, (load - j.steady) * share)
		j.steady = load
		j.utilisation = load + j.surge
		if j.utilisation > 1.0:
			_over[j.id] = true
		_worst_next = maxf(_worst_next, j.utilisation)
		b.strain_next = maxf(b.strain_next, j.utilisation)
		if a != null:
			a.strain_next = maxf(a.strain_next, j.utilisation)

## The lean used above came from the solve before. Once more, then, if this one moved it noticeably.
func _follow_lean() -> void:
	var gain := Tuning.sim("lean")
	var most := Tuning.sim("lean_max")
	for id in _job_nodes:
		var m := members[id]
		if m.vertical and not m.temporary and ((m.rotation - m.rest_rotation) * gain).limit_length(most).distance_to(m.lean) > 0.0025:
			_lean_passes += 1
			if _lean_passes < 8:
				_dirty = true
				return
			break
	_lean_passes = 0


# --- Failure ------------------------------------------------------------------------------------

func _creep(delta: float) -> void:
	var rate := Tuning.sim("creep_rate") * haste
	var base := Tuning.sim("creep_floor")
	var cap := Tuning.sim("creep_overload_cap")
	var crushed := PackedInt32Array()
	var snapped_any := false
	var soften := false
	for jid: int in _over.keys():
		var j := joints[jid]
		if j.broken or j.utilisation <= 1.0:
			_over.erase(jid)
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
				j.snapped_at = failures_total
				_lost_something = true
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

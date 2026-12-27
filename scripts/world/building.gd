class_name Building
extends Node3D
## Connects the structural graph to Jolt: static colliders while members stand, rigid clusters once
## they lose support, impact energy back into damage, and resting weight back into load.

## A component stopped being part of the building. Emitted exactly once per component.
signal component_lost(label: String, value: int, structural: bool, at: Vector3, kind: String)
signal impact(at: Vector3, energy: float, material: String)
signal shattered(at: Vector3, size: Vector3, material: String, tint: Color)
signal cracked(at: Vector3, material: String, severity: float)
signal exploded(at: Vector3, radius: float)
signal reinforced(at: Vector3)

const STEEL_ENERGY_SHARE := 0.35
const MAX_IMPACTS_PER_TICK := 10
const MAX_BONDS_PER_IMPACT := 36

var blueprint: BuildingBlueprint
var graph: StructureGraph
var bodies: Dictionary = {}
var loose: Array[LooseBody] = []
var workers: Array[Node3D] = []

## Profiling counters, read by the debug overlay.
var stats := {"impacts": 0, "splits": 0, "rubble": 0, "survey_ms": 0.0, "tick_ms": 0.0}

var _impacts: Array = []
var _survey_clock: float = 0.0
var _moving: Dictionary = {}
var _strain_seen: Dictionary = {}
var _crushing: bool = false
## Impact energy a hit point is worth, relative to design size.
var _tough: float = 1.0
## Weight relative to design size.
var _heavy: float = 1.0
var _room_floors: Dictionary = {}
## Props set up on furniture: member id -> the PropBody they stand on.
var _improvised: Dictionary = {}


func setup(bp: BuildingBlueprint) -> void:
	blueprint = bp
	graph = bp.graph
	graph.solve_now()
	graph.island_detached.connect(_on_island_detached)
	graph.member_failed.connect(_on_member_failed)
	graph.joint_snapped.connect(_on_joint_snapped)
	graph.solved.connect(_on_solved)
	_room_floors = bp.def.get("room_floors", {})
	_heavy = graph.force_scale
	_tough = graph.force_scale * graph.length_scale
	for m in graph.members:
		var b := MemberBody.create(m, _room_floors)
		add_child(b)
		bodies[m.id] = b


func _exit_tree() -> void:
	if graph:
		graph.shutdown()


func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_impacts()
	_survey_clock += delta
	if _survey_clock >= Tuning.sim("support_survey_interval"):
		_survey_clock = 0.0
		_survey_loads()
		_check_improvised()
		_tidy()
	graph.tick(delta)
	_animate_deflection(delta)
	stats["tick_ms"] = (Time.get_ticks_usec() - t0) / 1000.0


# --- Loose bodies -------------------------------------------------------------------------------

func add_loose(body: LooseBody) -> void:
	body.building = self
	loose.append(body)
	add_child(body)


func remove_loose(body: LooseBody) -> void:
	loose.erase(body)
	body.building = null
	body.queue_free()


func awake_count() -> int:
	var n := 0
	for b in loose:
		if not b.sleeping:
			n += 1
	return n


## True while something heavy is still going somewhere, or is being crushed by what lies on it.
## Small debris never counts.
func has_major_motion() -> bool:
	if _crushing:
		return true
	for b in loose:
		if not b.sleeping and b.mass > 230.0 and not b is RubbleBody:
			if b.linear_velocity.length() > 0.45 or b.angular_velocity.length() > 0.6:
				return true
	return false


func wake_near(center: Vector3, radius: float) -> void:
	for b in loose:
		if b.sleeping and b.global_position.distance_to(center) < radius + 1.0:
			b.sleeping = false


# --- Damage from gameplay -----------------------------------------------------------------------

func body_of(id: int) -> MemberBody:
	return bodies.get(id)


## Hits one intact member. Returns true if it broke.
func damage_member(id: int, amount: float, at: Vector3, push := Vector3.ZERO) -> bool:
	var m := graph.members[id]
	if not m.is_intact():
		return false
	if graph.damage(id, amount):
		_destroy_member(id, push)
		return true
	if bodies.has(id):
		(bodies[id] as MemberBody).set_damage(maxf(m.damage_ratio(), 0.0))
	if amount > 6.0:
		cracked.emit(at, m.material, clampf(amount / m.max_hp, 0.05, 1.0))
	return false


## Wedges a jack or timber prop between floor and ceiling. `base` is furniture it stands on, if any.
func add_support(kind: String, floor_id: int, ceiling_id: int, foot: Vector3, height: float,
		base: PropBody = null) -> MemberBody:
	var d := Tuning.equipment(kind)
	var m := graph.add_support(kind, d["material"], floor_id, ceiling_id, foot, height, d["width"], d.get("lift_kn", 0.0))
	var b := MemberBody.create(m, _room_floors)
	add_child(b)
	bodies[m.id] = b
	if base != null:
		base.freeze = true
		_improvised[m.id] = base
	return b


## Straps a cracked component. Returns false if it cannot be strapped (again).
func reinforce_member(id: int, factor: float) -> bool:
	if not bodies.has(id) or not graph.reinforce(id, factor):
		return false
	var body: MemberBody = bodies[id]
	body.set_damage(0.0)
	_strain_seen[id] = 0.0
	body.add_straps()
	reinforced.emit(body.global_position)
	return true


## Furniture carrying a prop is squeezed by it. Once either gives way, both come loose.
func _check_improvised() -> void:
	for id: int in _improvised.keys():
		var base: Variant = _improvised[id]
		var m := graph.members[id]
		var gone := not is_instance_valid(base) or (base as PropBody).building == null
		if m.is_intact() and not gone:
			var load := 0.0
			for jid in m.joint_ids:
				if not graph.joints[jid].broken:
					load = maxf(load, -graph.joints[jid].axial)
			if load > (base as PropBody).max_hp * 1.6 * _heavy:
				_break_prop(base)
				gone = true
		if gone and m.is_intact():
			_drop_body(id).queue_free()
			graph.remove(id, StructuralMember.State.DESTROYED)
			_shatter(m, m.rest, Vector3.ZERO, Vector3.ZERO)
		if gone or not m.is_intact():
			_improvised.erase(id)
			if not gone:
				(base as PropBody).freeze = false


func damage_loose(body: LooseBody, amount: float, at: Vector3, push := Vector3.ZERO) -> void:
	if body.building == null:
		return  # Already split or removed earlier in this frame.
	if body is ClusterBody:
		var cluster := body as ClusterBody
		var nearest := cluster.member_near(at, graph)
		var m := graph.members[nearest]
		if m.kind == "platform":
			return
		m.hp -= amount
		(cluster.meshes[nearest] as MeshInstance3D).set_instance_shader_parameter("damage", m.damage_ratio())
		if m.hp <= 0.0:
			_split_cluster(cluster, at, 0.0, nearest)
		return
	body.hp -= amount
	if body.hp <= 0.0 and body.max_hp > 0.0:
		_break_prop(body)
	elif push != Vector3.ZERO:
		body.sleeping = false
		body.apply_impulse(push, at - body.global_position)


func explode(at: Vector3, radius: float, amount: float, push: float) -> void:
	exploded.emit(at, radius)
	var victims: Array = []
	for m in graph.members:
		if not m.is_intact() or m.kind == "platform":
			continue
		var xf := (bodies[m.id] as MemberBody).global_transform
		var local := xf.affine_inverse() * at
		var half := m.size * 0.5
		var gap := local.distance_to(local.clamp(-half, half))
		if m.kind == "window" and gap < radius * 3.0:
			victims.append([m.id, 100.0])
		elif gap < radius:
			victims.append([m.id, amount * pow(1.0 - gap / radius, 0.8)])
	for v in victims:
		var m := graph.members[v[0]]
		damage_member(v[0], v[1], at, (m.rest.origin - at).normalized() * 3.5)
	for b: LooseBody in loose.duplicate():
		var to := b.global_position - at
		var d := to.length()
		var reach := radius * 2.0
		if d > reach or not is_instance_valid(b):
			continue
		var fall := 1.0 - d / reach
		b.sleeping = false
		b.apply_central_impulse((to.normalized() + Vector3.UP * 0.6) * push * fall * minf(b.mass, 900.0) / 60.0)
		if d < radius:
			damage_loose(b, amount * fall, at)
	for w in workers:
		if w.global_position.distance_to(at) < radius * 1.9:
			w.knock((w.global_position + Vector3.UP * 0.8 - at).normalized() * push * 0.9
					+ Vector3.UP * 4.0, 2.4)


# --- Losing members -----------------------------------------------------------------------------

func _credit(m: StructuralMember, at: Vector3) -> void:
	if m.credited:
		return
	m.credited = true
	if not m.temporary:
		component_lost.emit(m.label(), m.value, m.structural, at, m.kind)


func _destroy_member(id: int, push: Vector3) -> void:
	var m := graph.members[id]
	var pose := (bodies[id] as MemberBody).global_transform
	_credit(m, pose.origin)
	_drop_body(id).queue_free()
	graph.remove(id, StructuralMember.State.DESTROYED)
	_shatter(m, pose, push, Vector3.ZERO)


## Removes the static collider and hands back the mesh.
func _drop_body(id: int) -> MeshInstance3D:
	var b: MemberBody = bodies[id]
	bodies.erase(id)
	_moving.erase(id)
	var mesh := b.mesh
	b.remove_child(mesh)
	b.collision_layer = 0
	b.queue_free()
	wake_near(b.position, graph.members[id].size.length() * 0.5)
	mesh.visible = true
	mesh.set_instance_shader_parameter("cut_y", 1000.0)
	# Loose members are no longer bent by the load they carried.
	mesh.set_instance_shader_parameter("bend", b._bend * 0.35)
	return mesh


func _on_member_failed(id: int) -> void:
	# A crushed column or wall bursts instead of falling whole.
	var m := graph.members[id]
	var pose := (bodies[id] as MemberBody).global_transform
	_credit(m, pose.origin)
	_drop_body(id).queue_free()
	m.state = StructuralMember.State.DESTROYED
	cracked.emit(pose.origin, m.material, 1.0)
	_shatter(m, pose, Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)), Vector3.ZERO)


func _on_joint_snapped(id: int) -> void:
	var j := graph.joints[id]
	cracked.emit(j.position, graph.members[j.b].material, 0.9)


## A released part of the building does not fall as one unbreakable block: it comes apart along its
## most strained connections into pieces of limited size.
func _on_island_detached(ids: PackedInt32Array) -> void:
	var poses := {}
	var meshes := {}
	var shown := {}
	var mass := 0.0
	var center := Vector3.ZERO
	for id in ids:
		var m := graph.members[id]
		# Physics starts from the true layout: the drawn sag is exaggerated, and pieces that began
		# inside each other would jam instead of falling.
		poses[id] = m.rest
		shown[id] = (bodies[id] as MemberBody).global_transform
		meshes[id] = _drop_body(id)
		_credit(m, (poses[id] as Transform3D).origin)
		mass += m.mass
		center += (poses[id] as Transform3D).origin * m.mass
	var limit := int(Tuning.sim("max_cluster_members"))
	var large := ids.size() > limit
	if large:
		ids = _buckle(ids, poses, meshes)
	var bonds := _bonds_within(ids)
	if large:
		bonds = _bonds_of_pieces(ids, bonds, limit)
	for group in _components(ids, bonds, -1):
		var piece := ClusterBody.create(graph, group[0], group[1], poses, meshes, shown)
		piece.fragile = large
		add_loose(piece)
	if mass > 1500.0 * _heavy:
		cracked.emit(center / mass, "concrete", 1.0)


## Halves a spent piece that hangs from its neighbours instead of falling.
func _crumble(cluster: ClusterBody) -> void:
	var poses := {}
	for id in cluster.member_ids:
		poses[id] = cluster.pose_of(id)
	var bonds := _bonds_of_pieces(cluster.member_ids, cluster.bond_ids, maxi(3, cluster.member_ids.size() / 2))
	for group in _components(cluster.member_ids, bonds, -1):
		var piece := ClusterBody.create(graph, group[0], group[1], poses, cluster.meshes)
		piece.fragile = true
		piece.linear_velocity = cluster.linear_velocity + Vector3(randf() - 0.5, -0.6, randf() - 0.5)
		add_loose(piece)
	cracked.emit(cluster.global_position, "concrete", 0.7)
	remove_loose(cluster)


## The supports under a released section were past their limit when it let go, so they give way with
## it instead of standing on as a rigid stump. Returns the members that are left.
func _buckle(ids: PackedInt32Array, poses: Dictionary, meshes: Dictionary) -> PackedInt32Array:
	var lowest := 99
	for id in ids:
		if graph.members[id].vertical and graph.members[id].host_id < 0:
			lowest = mini(lowest, graph.members[id].level)
	var left := PackedInt32Array()
	var gone := {}
	for id in ids:
		var m := graph.members[id]
		if m.vertical and m.level == lowest and m.strain > 1.0 and m.host_id < 0:
			gone[id] = true
			m.state = StructuralMember.State.DESTROYED
			for jid in m.joint_ids:
				graph.joints[jid].broken = true
			(meshes[id] as Node).queue_free()
			_shatter(m, poses[id], Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), Vector3.ZERO)
		else:
			left.append(id)
	return left


## Joins the calmest bonds first and stops before a piece grows too large, so what separates
## is what was closest to failing. Bonds left out are broken for good.
func _bonds_of_pieces(ids: PackedInt32Array, bonds: PackedInt32Array, limit: int) -> PackedInt32Array:
	var order := Array(bonds)
	order.sort_custom(func(p: int, q: int) -> bool:
		return graph.joints[p].utilisation < graph.joints[q].utilisation)
	var root := {}
	var count := {}
	for id in ids:
		root[id] = id
		count[id] = 1
	var find := func(x: int) -> int:
		while root[x] != x:
			root[x] = root[root[x]]
			x = root[x]
		return x
	var kept := PackedInt32Array()
	for jid: int in order:
		var a: int = find.call(graph.joints[jid].a)
		var b: int = find.call(graph.joints[jid].b)
		if a != b:
			if count[a] + count[b] > limit:
				graph.joints[jid].broken = true
				continue
			root[a] = b
			count[b] += count[a]
		kept.append(jid)
	return kept


## Unbroken joints whose both ends are in `ids`.
func _bonds_within(ids: PackedInt32Array) -> PackedInt32Array:
	var inside := {}
	for id in ids:
		inside[id] = true
	var out := PackedInt32Array()
	for id in ids:
		for jid in graph.members[id].joint_ids:
			var j := graph.joints[jid]
			if not j.broken and j.b == id and j.a >= 0 and inside.has(j.a):
				out.append(jid)
	return out


# --- Impacts ------------------------------------------------------------------------------------

func queue_impact(body: LooseBody, other: Object, at: Vector3, speed: float, shape: int) -> void:
	_impacts.append([body, other, at, speed, shape, body.previous_velocity, body.previous_spin])


func _process_impacts() -> void:
	if _impacts.is_empty():
		return
	var batch := _impacts
	_impacts = []
	batch.sort_custom(func(p: Array, q: Array) -> bool:
		return p[3] * p[3] * _mass_of(p[0]) > q[3] * q[3] * _mass_of(q[0]))
	for i in batch.size():
		if i >= MAX_IMPACTS_PER_TICK:
			break
		var e: Array = batch[i]
		if not is_instance_valid(e[0]) or (e[0] as LooseBody).building == null:
			continue
		_impact(e[0], e[1] if is_instance_valid(e[1]) else null, e[2], minf(e[3], 25.0), e[4], e[5], e[6])


func _mass_of(b: Variant) -> float:
	return (b as LooseBody).mass if is_instance_valid(b) else 0.0


func _impact(body: LooseBody, other: Object, at: Vector3, speed: float, shape: int,
		velocity: Vector3, spin: Vector3) -> void:
	stats["impacts"] += 1
	var energy := 0.5 * minf(body.mass, 60000.0 * _heavy) * speed * speed / 1000.0
	impact.emit(at, energy / _tough, body.material_id)
	var passed := 0.0
	if other is MemberBody:
		var m := (other as MemberBody).member
		var toughness: float = float(Tuning.material(m.material)["impact_kj_per_hp"]) * _tough
		var needed := m.hp * toughness
		if damage_member(m.id, energy / toughness, at, velocity * 0.25):
			# Punching through costs energy; whatever is left keeps falling.
			passed = sqrt(clampf(1.0 - needed / maxf(energy, 0.001), 0.0, 1.0))
	elif other is LooseBody:
		damage_loose(other, energy * 0.3 / _toughness(other), at)
		var struck_body := other as LooseBody
		if body.mass > struck_body.mass * 0.3 and struck_body.building != null and not struck_body.freeze:
			struck_body.sleeping = false
		energy *= 0.6
	elif other is Node and (other as Node).has_method("knock"):
		if energy > 0.25:
			other.knock(velocity * 0.6 + Vector3.UP * 2.0, clampf(energy, 1.0, 2.5))
		return
	if not is_instance_valid(body) or body.building == null:
		return
	if body is ClusterBody:
		var cluster := body as ClusterBody
		var struck := -1
		if shape >= 0 and shape < cluster.shape_owner_ids.size():
			struck = cluster.shape_owner_ids[shape]
		_split_cluster(cluster, at, energy, struck, velocity, spin, passed)
	else:
		if passed > 0.0:
			body.linear_velocity = velocity * passed
		if body.max_hp > 0.0:
			damage_loose(body, energy * 0.5 / _toughness(body), at)


func _toughness(body: LooseBody) -> float:
	var own: float = Tuning.material(body.material_id)["impact_kj_per_hp"]
	if body is ClusterBody:
		return own * _tough
	return own * (PropBody.toughness() if body is PropBody else 1.0)


## Spends impact energy on the bonds nearest the hit, then rebuilds what is left as new clusters.
func _split_cluster(cluster: ClusterBody, at: Vector3, energy: float, struck: int,
		velocity := Vector3.ZERO, spin := Vector3.ZERO, passed := 0.0) -> void:
	var broken_member := -1
	if struck >= 0:
		var m := graph.members[struck]
		if m.kind != "platform":
			m.hp -= energy * STEEL_ENERGY_SHARE / (float(Tuning.material(m.material)["impact_kj_per_hp"]) * _tough)
			(cluster.meshes[struck] as MeshInstance3D).set_instance_shader_parameter("damage", m.damage_ratio())
			if m.hp <= 0.0:
				broken_member = struck
	var snapped := {}
	var budget := energy * 0.45
	if not cluster.bond_ids.is_empty() and budget > 3.0 * _tough:
		var order: Array = []
		var inv := cluster.global_transform
		for jid in cluster.bond_ids:
			var j := graph.joints[jid]
			var where := (cluster.pose_of(j.a).origin + cluster.pose_of(j.b).origin) * 0.5
			order.append([where.distance_squared_to(at), jid, j.fracture_energy])
		order.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		for o in order:
			if budget < o[2] or snapped.size() >= MAX_BONDS_PER_IMPACT:
				break
			budget -= o[2]
			snapped[o[1]] = true
	if snapped.is_empty() and broken_member < 0:
		if passed > 0.0:
			cluster.linear_velocity = velocity * passed
			cluster.angular_velocity = spin * passed
		return
	stats["splits"] += 1
	if velocity == Vector3.ZERO:
		velocity = cluster.linear_velocity
		spin = cluster.angular_velocity
	var bonds := PackedInt32Array()
	for jid in cluster.bond_ids:
		var j := graph.joints[jid]
		if snapped.has(jid) or j.a == broken_member or j.b == broken_member:
			j.broken = true
		else:
			bonds.append(jid)
	var poses := {}
	var meshes := {}
	for id in cluster.member_ids:
		poses[id] = cluster.pose_of(id)
		meshes[id] = cluster.meshes[id]
	var center := cluster.global_position
	for group in _components(cluster.member_ids, bonds, broken_member):
		var ids: PackedInt32Array = group[0]
		var piece := ClusterBody.create(graph, ids, group[1], poses, meshes)
		piece.fragile = cluster.fragile
		var arm := piece.position - center
		# Pieces away from the hit have not stopped yet: they keep most of their speed.
		var keep := lerpf(0.25, 0.9, clampf(piece.position.distance_to(at) / (3.0 * graph.length_scale), 0.0, 1.0))
		piece.linear_velocity = (velocity + spin.cross(arm)) * maxf(keep, passed)
		piece.angular_velocity = spin * keep + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.5
		add_loose(piece)
	remove_loose(cluster)
	if broken_member >= 0:
		(meshes[broken_member] as Node).queue_free()
		var m := graph.members[broken_member]
		m.state = StructuralMember.State.DESTROYED
		_shatter(m, poses[broken_member], Vector3.ZERO, velocity * 0.3)


## Returns [ids, bonds] for every connected group. Hosted members stay with their host.
func _components(ids: PackedInt32Array, bonds: PackedInt32Array, without: int) -> Array:
	var root := {}
	for id in ids:
		if id != without:
			root[id] = id
	var find := func(x: int) -> int:
		while root[x] != x:
			root[x] = root[root[x]]
			x = root[x]
		return x
	for jid in bonds:
		var j := graph.joints[jid]
		root[find.call(j.a)] = find.call(j.b)
	for id in root:
		var h := graph.members[id].host_id
		if h >= 0 and root.has(h):
			root[find.call(id)] = find.call(h)
	var groups := {}
	for id in root:
		var r: int = find.call(id)
		if not groups.has(r):
			groups[r] = [PackedInt32Array(), PackedInt32Array()]
		groups[r][0].append(id)
	for jid in bonds:
		groups[find.call(graph.joints[jid].b)][1].append(jid)
	return groups.values()


# --- Rubble -------------------------------------------------------------------------------------

func _shatter(m: StructuralMember, pose: Transform3D, push: Vector3, velocity: Vector3) -> void:
	var tint := RubbleBody.tint_for(m)
	shattered.emit(pose.origin, m.size, m.material, tint)
	if m.material == "glass" or m.kind == "railing":
		return
	var chunk: float = float(Tuning.material(m.material)["chunk"]) * m.art_scale
	var cells := Vector3i((m.size / chunk).round()).clamp(Vector3i.ONE, Vector3i(4, 4, 4))
	var step := m.size / Vector3(cells)
	for x in cells.x:
		for y in cells.y:
			for z in cells.z:
				if loose.size() >= int(Tuning.sim("max_loose_bodies")):
					return
				if m.material == "plaster" and (x + y + z) % 2 == 1:
					continue
				var local := (Vector3(x, y, z) + Vector3.ONE * 0.5) * step - m.size * 0.5
				if _in_opening(m, local):
					continue
				var piece := RubbleBody.create(m, step, tint)
				piece.transform = pose * Transform3D(Basis(), local)
				piece.linear_velocity = velocity + push * randf_range(0.5, 1.1) \
						+ Vector3(randf() - 0.5, randf() * 0.6, randf() - 0.5) * 1.2
				piece.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 3.0
				add_loose(piece)


func _in_opening(m: StructuralMember, p: Vector3) -> bool:
	if m.boxes.is_empty() or m.kind == "column":
		return false
	for b in m.boxes:
		var half: Vector3 = (b["size"] as Vector3) * 0.5
		var q: Vector3 = (p - b["offset"]).abs()
		if q.x <= half.x + 0.1 and q.y <= half.y + 0.1:
			return false
	return true


func _break_prop(body: LooseBody) -> void:
	if not body.credited and body.value > 0:
		body.credited = true
		component_lost.emit(body.label, body.value, false, body.global_position, "prop")
	shattered.emit(body.global_position, Vector3.ONE * 0.8, body.material_id, Color("d9a066"))
	remove_loose(body)


func _tidy() -> void:
	var rubble: Array[LooseBody] = []
	for b: LooseBody in loose.duplicate():
		if b.global_position.y < -10.0:
			if not b.credited and b.value > 0 and not b is RubbleBody:
				_break_prop(b)
			else:
				remove_loose(b)
		elif b is RubbleBody:
			rubble.append(b)
	stats["rubble"] = rubble.size()
	var excess := rubble.size() - int(Tuning.sim("max_rubble"))
	if excess > 0:
		# Oldest first, but only pieces that have come to rest.
		for b in rubble:
			if excess <= 0:
				break
			if b.linear_velocity.length() < 0.2:
				(b as RubbleBody).retire()
				loose.erase(b)
				excess -= 1


# --- Load transfer ------------------------------------------------------------------------------

func _survey_loads() -> void:
	var t0 := Time.get_ticks_usec()
	var g := Tuning.sim("gravity") / 1000.0
	var loads := {}
	var carried := {}
	_crushing = false
	var order: Array = loose.duplicate()
	order.sort_custom(func(p: LooseBody, q: LooseBody) -> bool:
		return p.global_position.y > q.global_position.y)
	for b: LooseBody in order:
		if not is_instance_valid(b) or b.building == null:
			continue
		var weight: float = b.mass * g + float(carried.get(b, 0.0))
		_pass_down(b.supports, weight, loads, carried, b)
		if b is ClusterBody and (b as ClusterBody).fragile:
			var c := b as ClusterBody
			c.age += Tuning.sim("support_survey_interval")
			if c.age > 0.7 and c.member_ids.size() > 4 and c.linear_velocity.length() < 0.8 \
					and c.lowest_member_height() > 1.7 * graph.length_scale \
					and loose.size() < int(Tuning.sim("max_loose_bodies")):
				_crushing = true
				_crumble(c)
				continue
		if weight > 60.0 * _heavy:
			_crush(b, weight, float(carried.get(b, 0.0)))
	for w in workers:
		if w.has_method("ground_contact"):
			var c: Dictionary = w.ground_contact()
			if not c.is_empty():
				# Workers count for as much as they would in a building of design size.
				_pass_down(c, w.weight_kg() * g * _heavy, loads, carried, null)
	graph.set_live_loads(loads)
	stats["survey_ms"] = (Time.get_ticks_usec() - t0) / 1000.0


## Weight squeezes loose pieces as well: debris under a storey is flattened, and a fallen storey
## balancing on one wall crushes that wall.
func _crush(b: LooseBody, weight: float, on_top: float) -> void:
	if b is RubbleBody:
		if on_top > (20.0 + b.mass * 0.25 / _heavy) * _heavy:
			_crushing = true
			shattered.emit(b.global_position, Vector3.ONE * 0.5, b.material_id, Color("cbbba4"))
			loose.erase(b)
			(b as RubbleBody).retire()
		return
	if b is PropBody:
		if b.max_hp > 0.0 and on_top > b.max_hp * 0.8 * _heavy:
			_crushing = true
			_break_prop(b)
		return
	if not b is ClusterBody or b.supports.is_empty():
		return
	var cluster := b as ClusterBody
	var caps: Dictionary = Tuning.file("structure")["sim"]["crush_capacity"]
	var share := weight / b.supports.size()
	for s: Variant in b.supports:
		var at: Vector3 = b.supports[s]
		var id := cluster.member_near(at, graph)
		var m := graph.members[id]
		var over := share / (float(caps.get(m.kind, caps["default"])) * _heavy)
		if over > 1.0 and m.kind != "platform":
			_crushing = true
			damage_loose(cluster, m.max_hp * minf(over - 0.7, 1.5) * 0.5, at)
			return


func _pass_down(supports: Dictionary, weight: float, loads: Dictionary, carried: Dictionary,
		from: LooseBody) -> void:
	var valid: Array = []
	for s: Variant in supports.keys():
		if is_instance_valid(s) and not (s as Object).is_queued_for_deletion():
			valid.append(s)
	if valid.is_empty():
		return
	# A support near the centre of gravity takes more than one at the far edge.
	var pull := PackedFloat64Array()
	var total := 0.0
	for s in valid:
		var at: Vector3 = supports[s]
		var arm := Vector2(at.x - from.global_position.x, at.z - from.global_position.z).length() if from != null else 0.0
		pull.append(1.0 / (arm + 0.4))
		total += pull[-1]
	for i in valid.size():
		var s: Variant = valid[i]
		var share := weight * pull[i] / total
		if s is MemberBody:
			var m := (s as MemberBody).member
			if m.host_id >= 0:
				m = graph.members[m.host_id]
			var f := Vector3(0, -share, 0)
			var entry: Dictionary = loads.get_or_add(m.id, {"force": Vector3.ZERO, "torque": Vector3.ZERO})
			entry["force"] += f
			entry["torque"] += ((supports[s] as Vector3) - m.rest.origin).cross(f)
		elif s is LooseBody and from != null and s.global_position.y < from.global_position.y:
			carried[s] = float(carried.get(s, 0.0)) + share


# --- Deflection and cracking --------------------------------------------------------------------

func _on_solved() -> void:
	var gain := Tuning.sim("visual_deflection_scale")
	var limit := Tuning.sim("visual_deflection_max")
	for id: int in bodies:
		var m := graph.members[id]
		if m.host_id >= 0:
			continue
		var shift := ((m.displacement - m.rest_displacement) * gain).limit_length(limit)
		var turn := ((m.rotation - m.rest_rotation) * gain).limit_length(0.16)
		var body: MemberBody = bodies[id]
		if shift.distance_to(body.offset.origin) > 0.004 \
				or turn.distance_to(body.offset.basis.get_euler()) > 0.002:
			body.set_deflection(Transform3D(Basis.from_euler(turn), shift))
			_moving[id] = true
		_show_strain(m, body)


## Shoves the structure for a moment: a landing worker, a dropped safe. `kn` at design size.
func jolt(member: StructuralMember, kn: float) -> void:
	var m := member if member.host_id < 0 else graph.members[member.host_id]
	if m.is_intact() and m.strain > 0.85:
		graph.stress(m.id, clampf(kn / 60.0, 0.0, 0.35))


## Cracks appear with real damage and, more faintly, as a component nears its limit.
func _show_strain(m: StructuralMember, body: MemberBody) -> void:
	var visible_damage := maxf(m.damage_ratio(), clampf((m.strain - 0.55) * 0.9, 0.0, 0.55))
	var seen: float = _strain_seen.get(m.id, 0.0)
	var limit := Tuning.sim("visual_bend_max") * (0.45 if m.vertical else 1.0)
	if body.set_strain_bend(limit * clampf(maxf((m.strain - 0.55) * 0.9, m.creep), 0.0, 1.0)):
		_moving[m.id] = true
	if absf(visible_damage - seen) > 0.04:
		_strain_seen[m.id] = visible_damage
		body.set_damage(visible_damage)
		if visible_damage > seen + 0.1:
			cracked.emit(body.position, m.material, visible_damage * 0.6)


func _animate_deflection(delta: float) -> void:
	for id: int in _moving.keys():
		if not bodies.has(id):
			_moving.erase(id)
			continue
		var body: MemberBody = bodies[id]
		if not body.advance(delta):
			_moving.erase(id)
			if body.offset.origin.distance_to(body.settled_offset) > 0.03:
				body.settled_offset = body.offset.origin
				wake_near(body.position, body.member.size.length() * 0.5)
		for hid in body.member.hosted_ids:
			if bodies.has(hid):
				(bodies[hid] as MemberBody).apply_offset(body.offset, body.member.rest)

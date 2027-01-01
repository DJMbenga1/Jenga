class_name Building
extends Node3D
## Connects the structural graph to Jolt: static colliders while members stand, rigid clusters once
## they lose support, impact energy back into damage, and resting weight back into load.

## A component stopped being part of the building. Emitted exactly once per component.
signal component_lost(label: String, value: int, structural: bool, at: Vector3, kind: String)
signal impact(at: Vector3, energy: float, material: String)
signal shattered(at: Vector3, size: Vector3, material: String, tint: Color)
signal cracked(at: Vector3, material: String, severity: float)
## Pieces were knocked out of a component that still stands.
signal chipped(at: Vector3, m: StructuralMember, pieces: int)
signal exploded(at: Vector3, radius: float)
## A section of `count` components came down at once.
signal collapsed(at: Vector3, count: int)
signal reinforced(at: Vector3)
## Something loose is about to explode.
signal loose_blast(at: Vector3)
## A jack, prop or tower has given way.
signal support_lost(kind: String, at: Vector3)
## Something other than pieces comes out of a broken item: "water", "feathers", "sparks", "chord" ...
signal gushed(at: Vector3, kind: String)

const STEEL_ENERGY_SHARE := 0.35
const SUPPORTS := ["jack", "brace", "tower", "foam", "girder"]
## What a building in a bag knows how to put back.
const REBUILDABLE := ["column", "beam", "slab", "wall", "bearing", "partition", "stair", "balcony", "window", "door", "railing", "parapet"]
const MAX_IMPACTS_PER_TICK := 8
## Hits by things under half a tonne are cheap to work out and get their own allowance.
const MAX_LIGHT_IMPACTS_PER_TICK := 10
const LIGHT := 500.0
## Nothing is ever thrown faster than this. Thin walls would not notice it passing.
const THROW_LIMIT := 24.0
const MAX_JETS := 4
const SHOWN_PER_TICK := 170
const MAX_BONDS_PER_IMPACT := 36
## Seconds between two looks at a panel that is giving way, and time (microseconds) for all of them per tick.
const FRAY_EVERY := 0.1
const FRAY_TIME := 1100
## Loose things looked at per tick while weights are passed down.
const SURVEY_PER_TICK := 70
## Components of a collapsing section that start to fall per tick.
const RELEASE_PER_TICK := 150
## How many cells come down in one piece.
const CLUMP := {"brick": 4, "concrete": 5, "wood": 3, "plaster": 3}
## A blow this near the edge of a component is felt next door.
const NEXT_DOOR := 1.0
## Speed at which loose bricks leave a wall.
const TIP_OUT := 1.9

var blueprint: BuildingBlueprint
var graph: StructureGraph
var bodies: Dictionary = {}
var loose: Array[LooseBody] = []
var workers: Array[Node3D] = []

## Profiling counters, read by the debug overlay.
var stats := {"impacts": 0, "splits": 0, "rubble": 0, "survey_ms": 0.0, "tick_ms": 0.0}

## Walls and floors whose cells are giving way: member id -> seconds until the next look.
var _fraying: Dictionary = {}
## kN lying on the cells of floors, by member id. Only where it matters.
var _lying: Dictionary = {}
## The heaviest total each of them has been checked for.
var _checked: Dictionary = {}
## Loose things whose weight has yet to be passed down, highest first, and what has been found so far.
var _to_survey: Array[LooseBody] = []
var _loads_found: Dictionary = {}
var _carried: Dictionary = {}
var _crushed_some: bool = false
var _survey_state := Vector2i(-1, -1)

## Pieces of a large collapse that are about to be let go, lowest last: [[ids, bonds], poses, meshes, shown, tip, foot].
var _letting_go: Array = []

## True while a blow is passed on to neighbouring components, so that it is not passed on again.
var _spreading: bool = false

## Projectiles on their way. The structure is not at rest while something is about to hit it.
var incoming: int = 0

var _impacts: Array = []
## Explosions about to happen: [seconds left, position, {"radius", "damage", "push"}].
var _blasts: Array = []
var _survey_clock: float = 0.0
var _moving: Dictionary = {}
var _strain_seen: Dictionary = {}
var _crushing: bool = false
var _turn: int = 0
## Impact energy a hit point is worth, relative to design size.
var _tough: float = 1.0
## Weight relative to design size.
var _heavy: float = 1.0
var _room_floors: Dictionary = {}
## Props set up on furniture: member id -> the PropBody they stand on.
var _improvised: Dictionary = {}
## Chunks whose mesh has not been built yet: member id * 100 + cell.
var _unbuilt := PackedInt32Array()
## Debris in flight.
var _airborne: Array[RubbleBody] = []
var _airborne_clock: int = 0
## The blast being worked out: whatever breaks meanwhile is thrown away from it.
var _blast_from := Vector3.ZERO
var _blast_speed: float = 0.0
var _blast_reach: float = 1.0
var _jets: int = 0
## Members whose new displacement has not been passed on yet, and how much it is exaggerated.
var _to_show := PackedInt32Array()
var _show_gain: float = 1.0
## Load of everything at rest, valid as long as nothing moves and nothing is lost.
var _resting: Dictionary = {}
var _resting_for := Vector2i(-1, -1)
var _rattle_wait: float = 0.0
## How far the roof is out of place, in metres along x and z. Drawn by shaders/sway.gdshaderinc.
var sway := Vector2.ZERO
var _sway_speed := Vector2.ZERO
var _sway_shown: bool = true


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
		if Fracture.applies(m):
			var cells: Array = Fracture.of(m)["cells"]
			if PanelLoad.applies(m) and not Fracture.of(m).has("queued"):
				Fracture.of(m)["queued"] = true
				_unbuilt.append(-m.id - 1)
			for k in cells.size():
				if float(cells[k]["body"]) >= RubbleBody.LEAST_CELL and Fracture.wants_mesh(m, k):
					_unbuilt.append(m.id * 100 + k)
	_prepare_holes()


## Builds the meshes of chunks that nobody has knocked out yet, a few a frame while things are quiet, so
## the first big hit does not have to make dozens at once.
func _process(_delta: float) -> void:
	if _unbuilt.is_empty():
		set_process(false)
		return
	if not _blasts.is_empty() or not _moving.is_empty():
		return
	var until := Time.get_ticks_usec() + 600
	while not _unbuilt.is_empty() and Time.get_ticks_usec() < until:
		var next := _unbuilt[-1]
		_unbuilt.resize(_unbuilt.size() - 1)
		if next < 0:
			PanelLoad.strain(graph.members[-next - 1], PackedFloat32Array())
			continue
		Fracture.chunk_mesh(graph.members[next / 100], next % 100)


## A speck under the lawn, drawn with the shader for broken walls: its pipelines are ready before the first hole.
func _prepare_holes() -> void:
	var speck := MeshInstance3D.new()
	speck.mesh = MeshKit.new().box(Vector3.ONE * 0.02).commit(MeshKit.holed_material())
	speck.position = Vector3(0, -3, 0)
	add_child(speck)


func _exit_tree() -> void:
	if graph:
		graph.shutdown()


func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_impacts()
	_process_blasts(delta)
	_process_fraying(delta)
	_let_go(RELEASE_PER_TICK)
	_survey_clock += delta
	if not _to_survey.is_empty():
		_survey_some(SURVEY_PER_TICK)
	elif _survey_clock >= Tuning.sim("support_survey_interval"):
		_survey_clock = 0.0
		_survey_loads()
		_check_improvised()
		_tidy()
	graph.tick(delta)
	_show_deflection()
	_animate_deflection(delta)
	_swing(delta)
	_airborne_clock += 1
	if _airborne_clock % 5 == 0:
		_land_debris()
	stats["tick_ms"] = (Time.get_ticks_usec() - t0) / 1000.0


# --- Loose bodies -------------------------------------------------------------------------------

func add_loose(body: LooseBody) -> void:
	body.building = self
	loose.append(body)
	add_child(body)


## Debris that has slowed down stops being dangerous, and stops costing contact reports.
func _land_debris() -> void:
	for i in range(_airborne.size() - 1, -1, -1):
		var r: Variant = _airborne[i]
		if not is_instance_valid(r) or (r as RubbleBody).building == null:
			_airborne.remove_at(i)
		elif (r as RubbleBody).linear_velocity.length() < RubbleBody.LANDED:
			(r as RubbleBody).land()
			_airborne.remove_at(i)


func throw_debris(piece: RubbleBody, velocity: Vector3) -> void:
	var was := piece.flying
	piece.launch(velocity.limit_length(THROW_LIMIT))
	if piece.flying and not was:
		_airborne.append(piece)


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
	if _crushing or incoming > 0 or not _blasts.is_empty() or not _fraying.is_empty() or not _letting_go.is_empty():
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
		var body: MemberBody = bodies[id]
		body.set_damage(maxf(m.damage_ratio(), 0.0))
		if Fracture.applies(m):
			if _chip(m, body.global_transform, at, push, Vector3.ZERO) > 0:
				_after_loss(m, body, at)
				# Worn right through: two stumps do not make a column.
				if m.kind == "column" and m.hp < m.max_hp * 0.18 and Fracture.severed(m) and graph.damage(id, m.hp + 1.0):
					_destroy_member(id, push)
					return true
			else:
				Fracture.show_on(body.mesh, m)
	if amount > 8.0 and _blast_speed == 0.0 and not _spreading:
		_pass_on(m, amount, at, push)
	if amount > 6.0:
		cracked.emit(at, m.material, clampf(amount / m.max_hp, 0.05, 1.0))
	return false


## Collision, picture and connections of a component that has just lost cells, and what lay on them.
func _after_loss(m: StructuralMember, body: MemberBody, at: Vector3) -> void:
	body.refresh_cells()
	wake_near(at, 2.5)
	# A hole beside a beam costs that connection, not the one at the far end.
	for jid in m.joint_ids:
		graph.loosen(jid, Fracture.lost_around(m, m.rest.affine_inverse() * graph.joints[jid].position), m.kind != "column")
	if PanelLoad.applies(m) and not _fraying.has(m.id):
		_fraying[m.id] = FRAY_EVERY


func _joined(m: StructuralMember) -> PackedInt32Array:
	var out := PackedInt32Array()
	for jid in m.joint_ids:
		var o := graph.joints[jid].other(m.id)
		if not graph.joints[jid].broken and o >= 0 and bodies.has(o):
			out.append(o)
	return out


## Cracks do not stop at the edge of a component. What touches the spot that was hit gets a little of it.
func _pass_on(m: StructuralMember, amount: float, at: Vector3, push: Vector3) -> void:
	_spreading = true
	# Walls and floors mostly meet at a beam, so it goes on through that.
	var near := {}
	for o in _joined(m):
		near[o] = true
		if graph.members[o].kind == "beam":
			for further in _joined(graph.members[o]):
				near[further] = true
	near.erase(m.id)
	for o: int in near:
		var n := graph.members[o]
		if not n.is_intact() or not PanelLoad.applies(n):
			continue
		var local := n.rest.affine_inverse() * at
		if local.distance_to(local.clamp(-n.size * 0.5, n.size * 0.5)) < NEXT_DOOR:
			damage_member(o, minf(amount * 0.16, n.max_hp * 0.1), at, push * 0.3)
	_spreading = false


## Panels with holes sort out what still holds. See PanelLoad.
func _process_fraying(delta: float) -> void:
	if _fraying.is_empty():
		return
	var until := Time.get_ticks_usec() + FRAY_TIME
	for id: int in _fraying.keys():
		_fraying[id] = float(_fraying[id]) - delta
		if float(_fraying[id]) > 0.0 or Time.get_ticks_usec() > until:
			continue
		var m := graph.members[id]
		if not m.is_intact() or not bodies.has(id):
			_fraying.erase(id)
			continue
		var lying: PackedFloat32Array = _lying.get(id, PackedFloat32Array())
		var before := Fracture.picture(m)
		var now := PanelLoad.give(m, lying, FRAY_EVERY - float(_fraying[id]), graph)
		_fraying[id] = FRAY_EVERY
		var fell: PackedInt32Array = now["fell"]
		var body: MemberBody = bodies[id]
		if not fell.is_empty():
			_drop_cells(m, body.global_transform, fell, Vector3.ZERO, Vector3.ZERO)
			_shed_hosted(m, Vector3.ZERO)
			chipped.emit(body.global_transform * Fracture.cell_center(m, fell[0]), m, fell.size())
			_after_loss(m, body, body.global_transform * Fracture.cell_center(m, fell[0]))
			# A panel is worth as much to the frame as is left of it.
			var left := 1.0 - Fracture.worn_area(m) / float(Fracture.of(m)["total"]) / Fracture.limit_of(m)
			if m.hp > m.max_hp * left:
				if graph.damage(id, m.hp - m.max_hp * left):
					_destroy_member(id, Vector3.ZERO)
					_fraying.erase(id)
					continue
				body.set_damage(maxf(m.damage_ratio(), 0.0))
		elif now["changed"]:
			if Fracture.picture(m) != before:
				Fracture.show_on(body.mesh, m)
				cracked.emit(body.position, m.material, 0.12)
		else:
			_fraying.erase(id)


## Knocks out the cells the damage has paid for and drops them as chunks. Returns how many went.
func _chip(m: StructuralMember, pose: Transform3D, at: Vector3, push: Vector3, velocity: Vector3, least := Fracture.LEAST_BITE) -> int:
	var lost := Fracture.bite(m, pose.affine_inverse() * at, least)
	if not lost.is_empty():
		_drop_cells(m, pose, lost, push * 1.4, velocity)
		_shed_hosted(m, push)
		chipped.emit(pose * Fracture.cell_center(m, lost[0]), m, lost.size())
	return lost.size()


## Windows, doors and pictures go with the piece of wall they hang on.
func _shed_hosted(m: StructuralMember, push: Vector3) -> void:
	for hid in m.hosted_ids:
		var h := graph.members[hid]
		if not h.is_intact() or not bodies.has(hid) or h.kind == "platform":
			continue
		var hold := Fracture.lost_around(m, m.rest.affine_inverse() * h.rest.origin, 1.2)
		if h.kind == "window" and hold > 0.2:
			damage_member(hid, h.max_hp, h.rest.origin, push)
		elif h.kind in ["door", "fixture", "railing", "parapet", "water_pipe", "gas_pipe"] and hold > 0.45:
			graph.release_hosted(hid)


## Cells come down in clumps that hold together until they hit something. A blast leaves less of them.
func _drop_cells(m: StructuralMember, pose: Transform3D, cells: PackedInt32Array, push: Vector3, velocity: Vector3) -> void:
	var most: int = CLUMP.get(m.material, 3)
	if _blast_speed > 0.0:
		most = 2
	elif loose.size() > 260:
		most += 3
	for clump in Fracture.clumps(m, cells, most):
		_drop_clump(m, pose, clump, push, velocity)


func _drop_clump(m: StructuralMember, pose: Transform3D, cells: PackedInt32Array, push: Vector3, velocity: Vector3) -> void:
	if loose.size() >= int(Tuning.sim("max_loose_bodies")):
		return
	var piece := RubbleBody.from_cells(m, cells)
	if piece == null:
		return
	piece.transform = pose * piece.transform
	var away := velocity + push * randf_range(0.6, 1.2) + Vector3(randf() - 0.5, randf() * 0.5, randf() - 0.5) * 1.3
	if _blast_speed > 0.0:
		away = velocity + _thrown(piece.position, piece.mass)
	elif m.vertical and m.kind != "column":
		# Bricks that come loose tip out of the wall. Left to themselves they would stay stuck in their own hole.
		var out := pose.basis.z.normalized()
		var pace := away.dot(out)
		var side := signf(pace) if absf(push.dot(out)) > 0.3 else (1.0 if (m.id + cells[0] / 12) % 3 != 0 else -1.0)
		away += out * (side * maxf(absf(pace), TIP_OUT) - pace)
		piece.position += out * side * 0.12
	throw_debris(piece, away)
	piece.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * (2.0 + away.length() * 0.6)
	add_loose(piece)


## Velocity a blast gives to something at `p`: away from it, less the further off and the heavier it is.
func _thrown(p: Vector3, kg: float, loft := 1.0) -> Vector3:
	var to := p - _blast_from
	var fall := clampf(1.0 - to.length() / _blast_reach, 0.0, 1.0)
	var way := to.normalized() + Vector3(randf() - 0.5, 0, randf() - 0.5) * 0.45 + Vector3.UP * 0.35 * loft
	var lightness := clampf(pow(250.0 / maxf(kg, 1.0), 0.33), 0.0, 1.5)
	return way.normalized() * minf(_blast_speed * 1.25 * fall * lightness * randf_range(0.75, 1.15) * maxf(1.0, loft * 0.8), THROW_LIMIT)


## Wedges a jack or timber prop between floor and ceiling. `base` is furniture it stands on, if any.
func add_support(kind: String, floor_id: int, ceiling_id: int, foot: Vector3, height: float,
		base: PropBody = null) -> MemberBody:
	var d := Tuning.equipment(kind)
	var m := graph.add_support(kind, d["material"], floor_id, ceiling_id, foot, height, d["width"], d["take_up"])
	var b := MemberBody.create(m, _room_floors)
	add_child(b)
	bodies[m.id] = b
	if base != null:
		base.freeze = true
		_improvised[m.id] = base
	return b


## A giant beam from the yard against a column.
func add_rake(kind: String, column_id: int, foot: Vector3, head: Vector3, width: float, material: String) -> MemberBody:
	var b := MemberBody.create(graph.add_rake(kind, material, column_id, foot, head, width), _room_floors)
	add_child(b)
	bodies[b.member.id] = b
	return b


## Straps a cracked component. Returns false if it cannot be strapped (again).
func reinforce_member(id: int, factor: float) -> bool:
	if not bodies.has(id) or not graph.reinforce(id, factor):
		return false
	var body: MemberBody = bodies[id]
	body.set_damage(0.0)
	if Fracture.heal(body.member):
		body.refresh_cells()
	_strain_seen[id] = 0.0
	body.add_straps()
	reinforced.emit(body.global_position)
	return true


## Mortar: a damaged component and its connections are as good as new. Works as often as needed.
func repair_member(id: int) -> bool:
	if not bodies.has(id) or not graph.repair(id):
		return false
	var body: MemberBody = bodies[id]
	body.set_damage(0.0)
	if Fracture.heal(body.member):
		body.refresh_cells()
	_strain_seen[id] = 0.0
	reinforced.emit((bodies[id] as MemberBody).global_position)
	return true


## A little of the same. Holes close cell by cell. Returns false if there was nothing to do.
func mend_member(id: int, amount: float, at: Vector3) -> bool:
	if not bodies.has(id) or not graph.mend(id, amount):
		return false
	var body: MemberBody = bodies[id]
	var m := body.member
	body.set_damage(m.damage_ratio())
	if Fracture.regrow(m, m.rest.affine_inverse() * at):
		body.refresh_cells()
	_strain_seen[id] = 0.0
	return true


## Puts a copy of a lost component back where it was. It is worth nothing: points are paid once.
func rebuild_member(id: int) -> MemberBody:
	var m := graph.rebuild(id)
	var b := MemberBody.create(m, _room_floors)
	add_child(b)
	bodies[m.id] = b
	reinforced.emit(b.global_position)
	return b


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
				break_prop(base)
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
		else:
			_chip_loose(cluster, nearest, at)
		return
	body.hp -= amount
	if body.hp <= 0.0 and body.max_hp > 0.0:
		break_prop(body)
	elif push != Vector3.ZERO:
		body.sleeping = false
		body.alert()
		body.apply_impulse(push, at - body.global_position)


func _chip_loose(cluster: ClusterBody, id: int, at: Vector3) -> void:
	var m := graph.members[id]
	if Fracture.applies(m) and _chip(m, cluster.pose_of(id), at, Vector3.ZERO, cluster.previous_velocity * 0.6, 0.05) > 0:
		Fracture.show_on(cluster.meshes[id], m)


func queue_blast(at: Vector3, blast: Dictionary, delay := 0.1) -> void:
	blast_soon(at, blast, delay)
	loose_blast.emit(at)


## The same without a warning.
func blast_soon(at: Vector3, blast: Dictionary, delay: float) -> void:
	_blasts.append([delay, at, blast])


func _process_blasts(delta: float) -> void:
	for i in range(_blasts.size() - 1, -1, -1):
		_blasts[i][0] -= delta
		if _blasts[i][0] <= 0.0:
			var due: Array = _blasts.pop_at(i)
			explode(due[1], due[2]["radius"], due[2]["damage"], due[2]["push"])


## Works outwards. What is close goes first, so a wall protects what is behind it only for as long as
## it stands. Everything that breaks is thrown away from the blast and does its own damage where it lands.
func explode(at: Vector3, radius: float, amount: float, push: float) -> void:
	exploded.emit(at, radius)
	# The main frame shrugs off part of a blast: one charge cracks a column, two bring it down.
	var share: Dictionary = Tuning.file("structure")["sim"]["blast_share"]
	var shelter := Tuning.sim("blast_shelter")
	var victims: Array = []
	_blast_from = at
	_blast_speed = push
	_blast_reach = radius * 2.0
	for m in graph.members:
		if not m.is_intact() or m.kind == "platform":
			continue
		var xf := (bodies[m.id] as MemberBody).global_transform
		var local := xf.affine_inverse() * at
		var half := m.size * 0.5
		var gap := local.distance_to(local.clamp(-half, half))
		if m.kind == "window" and gap < radius * 3.0:
			victims.append([gap, m.id, 100.0, Vector3.INF])
		elif gap < radius:
			victims.append([gap, m.id, amount * pow(1.0 - gap / radius, 0.8) * float(share.get(m.kind, share["default"])),
					xf * local.clamp(-half, half)])
	victims.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for v in victims:
		var m := graph.members[v[1]]
		var hurt: float = v[2]
		if v[0] > 0.8 and v[3] != Vector3.INF and _sheltered(at, v[3], m):
			hurt *= shelter
		damage_member(m.id, hurt, at, (m.rest.origin - at).normalized() * 3.5)
	graph.shock(at, radius * 2.2, clampf(push / 45.0, 0.0, 0.5))
	var level := at.y / maxf(blueprint.roof_height(), 1.0)
	kick(Vector2(-at.x, -at.z).normalized() * push * 0.12 * clampf(level, 0.2, 1.0))
	for b: LooseBody in loose.duplicate():
		if not is_instance_valid(b) or b.building == null or b.crushing or (b is RubbleBody and (b as RubbleBody).flying):
			continue
		var d := b.global_position.distance_to(at)
		if d > _blast_reach:
			continue
		var cover := shelter if d > 1.5 and _sheltered(at, b.global_position, null) else 1.0
		_throw(b, cover)
		if d < radius:
			damage_loose(b, amount * (1.0 - d / _blast_reach) * cover, at)
	_blast_speed = 0.0
	for w in workers:
		if w.global_position.distance_to(at) < radius * 1.9:
			w.knock((w.global_position + Vector3.UP * 0.8 - at).normalized() * push * 0.9
					+ Vector3.UP * 4.0, 2.4)


## True if some other component stands between a blast and `to`.
func _sheltered(from: Vector3, to: Vector3, m: StructuralMember) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.MEMBER)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit["collider"] is MemberBody or (hit["position"] as Vector3).distance_to(to) < 0.1:
		return false
	var o := (hit["collider"] as MemberBody).member
	return m == null or (o != m and o.host_id != m.id and m.host_id != o.id)


func _throw(b: LooseBody, cover: float) -> void:
	var loft: float = (b as PropBody).traits.get("loft", 1.0) if b is PropBody else 1.0
	var add := _thrown(b.global_position, b.mass, loft) * cover
	if b.freeze or add.length() < 0.2:
		return
	b.sleeping = false
	if b is RubbleBody:
		throw_debris(b, b.linear_velocity + add)
	else:
		b.alert()
		b.linear_velocity = (b.linear_velocity + add).limit_length(maxf(THROW_LIMIT, b.linear_velocity.length()))
	b.angular_velocity += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * minf(add.length() * 0.8, 9.0)


## Everything nearby that is not fastened hops when something heavy comes down.
func _rattle(at: Vector3, strength: float) -> void:
	if _rattle_wait > 0.0:
		return
	_rattle_wait = 0.5
	var hops := 0
	for b in loose:
		if b.mass > 700.0 or b.freeze or b is RubbleBody or b.linear_velocity.y > 0.5 or is_instance_valid(b.carrier):
			continue
		var d := b.global_position.distance_to(at)
		if d > 10.0 or b.supports.is_empty():
			continue
		b.sleeping = false
		b.linear_velocity += Vector3(randf() - 0.5, 0, randf() - 0.5) * strength + Vector3.UP * strength * randf_range(1.4, 3.2) * (1.0 - d / 10.0)
		b.angular_velocity += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 2.0 * strength
		hops += 1
		if hops >= 24:
			return


# --- Swaying ------------------------------------------------------------------------------------

## Pushes the whole building sideways. `push` is in metres per second at the roof.
func kick(push: Vector2) -> void:
	_sway_speed = (_sway_speed + push).limit_length(1.9)


## A tall frame swings on its foundation. The closer it is to its limit, the slower and wider.
func _swing(delta: float) -> void:
	_rattle_wait -= delta
	var still := sway.length() < 0.003 and _sway_speed.length() < 0.01
	if still and not _sway_shown:
		return
	if still:
		sway = Vector2.ZERO
		_sway_speed = Vector2.ZERO
	var w := TAU * lerpf(1.0, 0.5, clampf(graph.worst - 0.3, 0.0, 1.0))
	_sway_speed += (-sway * w * w - _sway_speed * 0.2 * w) * delta
	sway = (sway + _sway_speed * delta).limit_length(0.32)
	_sway_shown = not still
	RenderingServer.global_shader_parameter_set("sway", Vector4(sway.x, sway.y, blueprint.roof_height(), blueprint.footprint.end.x))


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
	if m.kind in SUPPORTS:
		support_lost.emit(m.kind, pose.origin)


## Removes the static collider and hands back the mesh. `alone`: false when many go at once and the caller
## sees to what rested on them.
func _drop_body(id: int, alone := true) -> MeshInstance3D:
	var b: MemberBody = bodies[id]
	bodies.erase(id)
	_moving.erase(id)
	var mesh := b.mesh
	b.remove_child(mesh)
	b.collision_layer = 0
	b.queue_free()
	if alone:
		wake_near(b.position, graph.members[id].size.length() * 0.5)
	# The floors and walls next to it have lost that side.
	for jid in graph.members[id].joint_ids:
		var o := graph.joints[jid].other(id)
		if o >= 0 and bodies.has(o) and not _fraying.has(o) and PanelLoad.applies(graph.members[o]):
			_fraying[o] = FRAY_EVERY * 1.5
	mesh.visible = true
	# Loose members are no longer bent by the load they carried.
	mesh.set_instance_shader_parameter("bend", b._bend * 0.35)
	if mesh.has_meta("shadow"):
		# Cutaway had left it out. The shader hides what is still above the cut.
		mesh.cast_shadow = mesh.get_meta("shadow")
		mesh.remove_meta("shadow")
	return mesh


func _on_member_failed(id: int) -> void:
	# A crushed column or wall bursts instead of falling whole.
	var m := graph.members[id]
	var pose := (bodies[id] as MemberBody).global_transform
	_credit(m, pose.origin)
	_drop_body(id).queue_free()
	m.state = StructuralMember.State.DESTROYED
	cracked.emit(pose.origin, m.material, 1.0)
	if m.kind in SUPPORTS:
		support_lost.emit(m.kind, pose.origin)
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
	var many := ids.size() > 6
	var space := AABB(graph.members[ids[0]].rest.origin, Vector3.ZERO)
	for id in ids:
		var m := graph.members[id]
		space = space.merge(AABB(m.rest.origin - Vector3.ONE * m.size.length() * 0.5, Vector3.ONE * m.size.length()))
		# Physics starts from the true layout: the drawn sag is exaggerated, and pieces that began
		# inside each other would jam instead of falling.
		poses[id] = m.rest
		shown[id] = (bodies[id] as MemberBody).global_transform
		meshes[id] = _drop_body(id, not many)
		# (Still to be seen while it waits for its turn, see _let_go.)
		add_child(meshes[id])
		(meshes[id] as MeshInstance3D).transform = shown[id]
		_credit(m, (poses[id] as Transform3D).origin)
		mass += m.mass
		center += (poses[id] as Transform3D).origin * m.mass
	if many:
		space = space.grow(1.0)
		for b in loose:
			if b.sleeping and space.has_point(b.global_position):
				b.sleeping = false
	var limit := int(Tuning.sim("max_cluster_members"))
	var large := ids.size() > limit
	if large:
		ids = _buckle(ids, poses, meshes)
	var bonds := _bonds_within(ids)
	if large:
		bonds = _bonds_of_pieces(ids, bonds, limit)
	var foot := 1e9
	for id in ids:
		foot = minf(foot, (poses[id] as Transform3D).origin.y)
	var tip := _tipping(ids, foot) if large else Vector2.ZERO
	if large:
		var pieces: Array = []
		for group in _components(ids, bonds, -1):
			var lowest := INF
			for id in group[0]:
				lowest = minf(lowest, (poses[id] as Transform3D).origin.y)
			pieces.append([lowest, group, poses, meshes, shown, tip, foot])
		pieces.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
		_letting_go = pieces + _letting_go
		_let_go(RELEASE_PER_TICK)
	else:
		for group in _components(ids, bonds, -1):
			var piece := ClusterBody.create(graph, group[0], group[1], poses, meshes, shown)
			add_loose(piece)
			_hang(piece)
	if mass > 1500.0 * _heavy:
		cracked.emit(center / mass, "concrete", 1.0)
	if ids.size() >= 8:
		collapsed.emit(center / mass, ids.size())


## A whole wing coming loose is hundreds of new bodies. They start to fall from the bottom up, within a few
## ticks. Until its turn comes a component stays where it was drawn, and nothing can stand on it any more.
func _let_go(count: int) -> void:
	while count > 0 and not _letting_go.is_empty():
		var next: Array = _letting_go.pop_back()
		var group: Array = next[1]
		count -= (group[0] as PackedInt32Array).size()
		var piece := ClusterBody.create(graph, group[0], group[1], next[2], next[3], next[4])
		piece.fragile = true
		var tip: Vector2 = next[5]
		if tip != Vector2.ZERO:
			var up := piece.position.y - float(next[6])
			piece.linear_velocity = Vector3(tip.x, 0, tip.y) * up
			piece.angular_velocity = Vector3(tip.y, 0, -tip.x)
		add_loose(piece)


## A section that was leaning when it let go carries on in that direction: how fast it turns over, in
## radians per second along x and z, from how far its members were out of place for their height.
func _tipping(ids: PackedInt32Array, foot: float) -> Vector2:
	var slope := Vector2.ZERO
	var total := 0.0
	for id in ids:
		var m := graph.members[id]
		if m.host_id >= 0:
			continue
		var up := m.rest.origin.y - foot
		var off := m.displacement - m.rest_displacement
		slope += Vector2(off.x, off.z) * up * m.mass
		total += up * up * m.mass
	return (slope / maxf(total, 0.001) * Tuning.sim("tipping")).limit_length(Tuning.sim("tipping_max"))


## A floor or beam that has lost its hold swings down from the last connection that gave way, on bent
## reinforcement, before that tears as well.
func _hang(piece: ClusterBody) -> void:
	if piece.member_ids.size() > 8 or piece.mass > 40000.0:
		return
	var last: StructuralJoint = null
	var inside := piece.member_ids
	for id in inside:
		if not graph.members[id].kind in ["slab", "beam", "stair", "balcony", "wall", "partition"]:
			continue
		for jid in graph.members[id].joint_ids:
			var j := graph.joints[jid]
			var o := j.other(id)
			if o >= 0 and bodies.has(o) and not inside.has(o) and not graph.members[o].temporary \
					and j.snapped_at > 0 and (last == null or j.snapped_at > last.snapped_at):
				last = j
	if last == null:
		return
	var pin := PinJoint3D.new()
	piece.add_child(pin)
	pin.global_position = last.position
	pin.node_a = pin.get_path_to(piece)
	pin.node_b = pin.get_path_to(bodies[last.a if bodies.has(last.a) else last.b])
	get_tree().create_timer(randf_range(0.5, 1.5), false, true).timeout.connect(_tear.bind(pin.get_instance_id()))


func _tear(pin_id: int) -> void:
	var pin: PinJoint3D = instance_from_id(pin_id)
	if pin != null and not pin.is_queued_for_deletion():
		cracked.emit(pin.global_position, "steel", 0.5)
		pin.queue_free()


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
	# Whole numbers in plain arrays: a wing of the building has thousands of bonds, and this has to fit into one tick.
	var order := PackedInt64Array()
	for jid in bonds:
		order.append(int(minf(graph.joints[jid].utilisation, 1000.0) * 1e6) * 65536 + jid)
	order.sort()
	var root := PackedInt32Array()
	root.resize(graph.members.size())
	var count := PackedInt32Array()
	count.resize(root.size())
	for id in ids:
		root[id] = id
		count[id] = 1
	var kept := PackedInt32Array()
	for key in order:
		var j := graph.joints[key & 65535]
		var a := j.a
		while root[a] != a:
			root[a] = root[root[a]]
			a = root[a]
		var b := j.b
		while root[b] != b:
			root[b] = root[root[b]]
			b = root[b]
		if a != b:
			if count[a] + count[b] > limit:
				j.broken = true
				continue
			root[a] = b
			count[b] += count[a]
		kept.append(j.id)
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
	var heavy := 0
	var light := 0
	for e: Array in batch:
		if not is_instance_valid(e[0]) or (e[0] as LooseBody).building == null:
			continue
		if (e[0] as LooseBody).mass < LIGHT:
			light += 1
			if light > MAX_LIGHT_IMPACTS_PER_TICK:
				continue
		else:
			heavy += 1
			if heavy > MAX_IMPACTS_PER_TICK:
				continue
		_impact(e[0], e[1] if is_instance_valid(e[1]) else null, e[2], minf(e[3], 25.0), e[4], e[5], e[6])


func _mass_of(b: Variant) -> float:
	return (b as LooseBody).mass if is_instance_valid(b) else 0.0


func _impact(body: LooseBody, other: Object, at: Vector3, speed: float, shape: int,
		velocity: Vector3, spin: Vector3) -> void:
	stats["impacts"] += 1
	var energy := 0.5 * minf(body.mass, 60000.0 * _heavy) * speed * speed / 1000.0 * Tuning.sim("impact_power") * body.ram
	impact.emit(at, energy / _tough, body.material_id)
	var passed := 0.0
	# Soft things give instead of passing the blow on, and spare whatever lands on them.
	var blow := energy * body.hard
	var back := (other as LooseBody).hard if other is LooseBody else 1.0
	if other is MemberBody:
		var m := (other as MemberBody).member
		var toughness: float = float(Tuning.material(m.material)["impact_kj_per_hp"]) * _tough
		var needed := m.hp * toughness
		if energy > 90.0 * _tough:
			var force := clampf(energy / _tough / 2600.0, 0.05, 1.0)
			graph.shock(at, 9.0, 0.45 * force)
			kick(Vector2(velocity.x, velocity.z) * 0.12 * force * clampf(at.y / blueprint.roof_height(), 0.15, 1.0))
			_rattle(at, 0.5 + force)
		var hurt := blow / toughness
		var through := _through(body, m) if hurt < m.hp or not body.crushing else INF
		if hurt > through:
			# It only needs a hole of its own size, and takes the rest of its speed along.
			hurt = through
			needed = through * toughness
		var holes := m.gone
		if damage_member(m.id, hurt, at, velocity * 0.25):
			# Punching through costs energy; whatever is left keeps falling.
			passed = sqrt(clampf(1.0 - needed / maxf(blow, 0.001), 0.0, 1.0))
		elif m.gone != holes and through < INF and (m.gone >> Fracture.cell_at(m, Fracture.to_plane(Fracture.of(m), m.rest.affine_inverse() * at))) & 1:
			passed = sqrt(clampf(1.0 - needed / maxf(blow, 0.001), 0.0, 1.0)) * 0.9
	elif other is AirCushion:
		body.linear_velocity = (other as AirCushion).absorb(at, energy / _heavy, velocity)
		return
	elif other is LooseBody:
		damage_loose(other, blow * 0.3 / _toughness(other), at)
		var struck_body := other as LooseBody
		if body.mass > struck_body.mass * 0.3 and struck_body.building != null and not struck_body.freeze:
			struck_body.sleeping = false
		if body.crushing and struck_body.mass < body.mass * 0.1:
			passed = 0.96  # A sofa jammed against a wall does not stop sixty tonnes.
		energy *= 0.6
	elif other is Node and (other as Node).has_method("knock"):
		# Brushing against furniture is no accident. Being hit by it is.
		# Vehicles have a cage over the seat.
		var seated := (other as Worker).state == Worker.State.OPERATING and (other as Worker).machine is Vehicle
		# Somebody on a harness line pushes aside what lies in their way. What flies at them still counts.
		if (other as Worker).state == Worker.State.RIDING and velocity.dot((other as Worker).velocity) > 0.0:
			return
		if blow > (12.0 if seated else 0.35) and velocity.length() > 2.2:
			other.knock(velocity * 0.6 + Vector3.UP * 2.0, clampf(energy, 1.0, 2.5))
		return
	for b: Variant in [body, other]:
		if b is LooseBody and not (b as LooseBody).blast.is_empty() and (b as LooseBody).building != null \
				and speed > float((b as LooseBody).blast["burst_speed"]):
			break_prop(b)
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
		if body is RubbleBody and (body as RubbleBody).brittle and speed > 7.0 + randf() * 4.0:
			_crush_chunk(body, at, velocity)
		elif body.max_hp > 0.0:
			var brittle: float = Tuning.material(body.material_id)["shatter"]
			if brittle > 0.0 and speed > brittle and back > 0.3 and body is PropBody:
				break_prop(body)
			else:
				damage_loose(body, energy * back * 0.5 / _toughness(body), at)


## Hit points it takes to open a hole that this body fits through.
func _through(body: LooseBody, m: StructuralMember) -> float:
	if not Fracture.applies(m) or m.kind == "column" or body is Vehicle or body is ClusterBody or body is BouncyBall or body.crushing:
		return INF  # (The bouncy ball is supposed to bounce.)
	var width := (body as PropBody).size.length() * 0.7 if body is PropBody else ((body as RubbleBody).reach * 1.6 if body is RubbleBody else 2.0)
	return m.max_hp * minf(1.0, maxf(width * width, 1.0) * 2.2 / float(Fracture.of(m)["total"]) / Fracture.limit_of(m))


## A clump that lands hard comes apart along its seams, and a single chunk breaks into a few smaller ones, once.
func _crush_chunk(chunk: RubbleBody, at: Vector3, velocity: Vector3) -> void:
	if chunk.cells.size() > 1:
		var crumbles := loose.size() < int(Tuning.sim("max_loose_bodies")) * 0.7
		for clump in Fracture.clumps(chunk.source, chunk.cells, 1 if crumbles and chunk.cells.size() < 4 else 2):
			var piece := RubbleBody.from_cells(chunk.source, clump)
			if piece == null:
				continue
			var local := piece.position
			piece.transform = chunk.global_transform * chunk.cell_frame * piece.transform
			var out := chunk.global_basis * (local - chunk.cell_center)
			piece.linear_velocity = velocity * 0.45 + out.normalized() * randf_range(0.6, 2.2) + Vector3(0, randf_range(0.2, 1.4), 0)
			piece.angular_velocity = chunk.previous_spin + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 3.0
			add_loose(piece)
		shattered.emit(at, Vector3.ONE * 0.6, chunk.material_id, chunk.tint)
		remove_loose(chunk)
		return
	shattered.emit(at, Vector3.ONE * 0.9, chunk.material_id, chunk.tint)
	if loose.size() < int(Tuning.sim("max_loose_bodies")) * 0.7:
		for i in 2 + randi() % 2:
			var bit := RubbleBody.crumb(chunk)
			bit.transform = Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU),
					chunk.global_position + Vector3(randf() - 0.5, 0.15 + randf() * 0.3, randf() - 0.5) * 0.9)
			bit.linear_velocity = Vector3(velocity.x * 0.4 + randf_range(-2.5, 2.5), randf_range(1.0, 3.2), velocity.z * 0.4 + randf_range(-2.5, 2.5))
			bit.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 9.0
			add_loose(bit)
	remove_loose(chunk)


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
			else:
				_chip_loose(cluster, struck, at)
	var snapped := {}
	var budget := energy * 0.45
	if not cluster.bond_ids.is_empty() and budget > 3.0 * _tough:
		for jid in cluster.bonds_near(at):
			var needs := graph.joints[jid].fracture_energy
			if budget < needs or snapped.size() >= MAX_BONDS_PER_IMPACT:
				break
			budget -= needs
			snapped[jid] = true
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
	if m.kind == "fixture" and Tuning.file("furniture")["jets"].has(m.style["item"]):
		_let_fly(m.style["item"], pose)
	if m.material == "glass" or m.kind in ["railing", "fixture"]:
		return
	if Fracture.applies(m):
		# What is left falls out along the same pattern. In a big collapse part of it is only dust.
		var cells: Array = Fracture.of(m)["cells"]
		var left := PackedInt32Array()
		for k in cells.size():
			if not m.gone >> k & 1:
				left.append(k)
		var most: int = CLUMP.get(m.material, 3)
		var full := loose.size() > 260
		var clumps := Fracture.clumps(m, left, (most + 2 if full else most) if _blast_speed == 0.0 else 2)
		for i in clumps.size():
			if not full or (i + m.id) % 2 == 0:
				_drop_clump(m, pose, clumps[i], push, velocity)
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
				throw_debris(piece, velocity + (_thrown(piece.position, piece.mass) if _blast_speed > 0.0 else push * randf_range(0.5, 1.1)) \
						+ Vector3(randf() - 0.5, randf() * 0.6, randf() - 0.5) * 1.2)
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


func break_prop(body: LooseBody) -> void:
	if body.building == null:
		return
	if not body.blast.is_empty():
		queue_blast(body.global_position, body.blast)
	if not body.credited and body.value > 0:
		body.credited = true
		component_lost.emit(body.label, body.value, false, body.global_position, "prop")
	shattered.emit(body.global_position, Vector3.ONE * 0.8, body.material_id, Color("d9a066"))
	if body is PropBody and not (body as PropBody).traits.is_empty():
		_spill(body)
	remove_loose(body)


## A broken item leaves pieces of itself and whatever was inside.
func _spill(prop: PropBody) -> void:
	var at := prop.global_position
	if prop.traits.has("gush"):
		gushed.emit(at, prop.traits["gush"])
	var room := int(Tuning.sim("max_spill_bodies")) - loose.size()
	var pieces: Array[RubbleBody] = []
	var count := int(Tuning.material(prop.material_id)["shards"])
	for i in mini(count, room):
		pieces.append(RubbleBody.shard(prop.material_id, prop.size * Vector3(randf_range(0.25, 0.5), randf_range(0.2, 0.4), randf_range(0.25, 0.5)),
				prop.mass * 0.6 / count, prop.color()))
	for entry: Array in prop.traits.get("spill", []):
		for i in mini(int(entry[1]), room - pieces.size()):
			pieces.append(RubbleBody.content(entry[0]))
	for r in pieces:
		var local := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * prop.size * 0.7
		r.transform = Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), prop.global_transform * local)
		var away := prop.previous_velocity * 0.6 + (prop.global_basis * local).normalized() * randf_range(1.5, 3.5) + Vector3.UP * randf_range(1.0, 3.5)
		if _blast_speed > 0.0:
			away = _thrown(r.position, r.mass)
		throw_debris(r, away)
		r.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 12.0
		add_loose(r)


## A damaged pressure vessel leaves the wall it was assigned to.
func _let_fly(item: String, pose: Transform3D) -> void:
	if _jets >= MAX_JETS:
		return
	_jets += 1
	var p := LiveProp.make(item, Tuning.file("furniture")["jets"][item])
	p.transform = pose.translated_local(Vector3(0, 0, 0.5))
	p.hissing.connect(func(at: Vector3) -> void: gushed.emit(at, "foam"))
	p.tree_exited.connect(func() -> void: _jets -= 1)
	add_loose(p)


func _carries_platform(cluster: ClusterBody) -> bool:
	for id in cluster.member_ids:
		if graph.members[id].kind == "platform":
			return true
	return false


func _tidy() -> void:
	var rubble: Array[LooseBody] = []
	for b: LooseBody in loose.duplicate():
		if b.global_position.y < -10.0:
			if b is ClusterBody and _carries_platform(b as ClusterBody):
				# Over the edge of the site with the inspector on it. The company puts it back.
				b.global_position = Vector3(clampf(b.global_position.x, -32.0, 32.0), 9.0, clampf(b.global_position.z, -25.0, 25.0))
				b.linear_velocity = Vector3.ZERO
				b.angular_velocity = Vector3.ZERO
				continue
			if not b.credited and b.value > 0 and not b is RubbleBody:
				break_prop(b)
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
	var state := Vector2i(loose.size(), graph.version())
	if state == _resting_for and awake_count() == 0:
		_crushing = false
		_add_workers(_resting.duplicate(true), g)
		stats["survey_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
		return
	_survey_state = state
	_lying.clear()
	_loads_found = {}
	_carried = {}
	_crushed_some = false
	# From the top down. Sorting whole numbers is much cheaper than comparing bodies.
	var keys := PackedInt64Array()
	for i in loose.size():
		keys.append(int((500.0 - loose[i].global_position.y) * 1000.0) * 4096 + i)
	keys.sort()
	# The last one comes first when they are taken off the end.
	keys.reverse()
	for k in keys:
		_to_survey.append(loose[k & 4095])
	_survey_some(SURVEY_PER_TICK)


## Hundreds of things at once would be a hitch, so it goes on over a few ticks.
func _survey_some(count: int) -> void:
	var t0 := Time.get_ticks_usec()
	var g := Tuning.sim("gravity") / 1000.0
	var was := _crushing
	_crushing = _crushed_some
	for i in count:
		if _to_survey.is_empty():
			break
		var next: Variant = _to_survey.pop_back()
		if not is_instance_valid(next) or (next as LooseBody).building == null:
			continue
		var b: LooseBody = next
		var on_top := float(_carried.get(b.get_instance_id(), 0.0))
		var weight: float = b.mass * g + on_top
		_pass_down(b.supports, weight, _loads_found, _carried, b)
		if b is ClusterBody and (b as ClusterBody).fragile:
			var c := b as ClusterBody
			c.age += Tuning.sim("support_survey_interval")
			if c.age > 0.7 and c.member_ids.size() > (4 if c.age < 3.0 else 2) and c.linear_velocity.length() < 0.8 \
					and c.lowest_member_height() > 1.7 * graph.length_scale and _make_room(4):
				_crushing = true
				_crumble(c)
				continue
		if weight > 60.0 * _heavy:
			_crush(b, weight, on_top)
	_crushed_some = _crushing
	if _to_survey.is_empty():
		_check_floors()
		# Only what was worked out while everything already lay still may be used again.
		var still := awake_count() == 0 and loose.size() == _survey_state.x and graph.version() == _survey_state.y
		_resting_for = _survey_state if still else Vector2i(-1, -1)
		_resting = _loads_found.duplicate(true)
		_add_workers(_loads_found, g)
	else:
		_crushing = _crushing or was
	stats["survey_ms"] = (Time.get_ticks_usec() - t0) / 1000.0


## Splinters must never keep a storey from coming down. If there are too many loose things for a jammed
## piece to break up, the smallest ones lying about turn to dust.
func _make_room(pieces: int) -> bool:
	var excess := loose.size() + pieces - int(Tuning.sim("max_loose_bodies"))
	if excess <= 0:
		return true
	var small: Array[LooseBody] = []
	for b in loose:
		var crumb := b is RubbleBody or (b is ClusterBody and (b as ClusterBody).member_ids.size() == 1 and b.mass < 1500.0)
		if crumb and not b.crushing and b.linear_velocity.length_squared() < 1.0:
			small.append(b)
	if small.size() < excess:
		return false
	small.sort_custom(func(p: LooseBody, q: LooseBody) -> bool: return p.mass < q.mass)
	for i in excess:
		grind(small[i])
	return true


## Nothing but dust is left of it.
func grind(b: LooseBody) -> void:
	shattered.emit(b.global_position, Vector3.ONE * 0.5, b.material_id, Color("cbbba4"))
	if b is RubbleBody:
		loose.erase(b)
		(b as RubbleBody).retire()
	else:
		remove_loose(b)


## Remembers on which part of a floor a weight lies.
func _lie_on(m: StructuralMember, at: Vector3, kn: float) -> void:
	if not _lying.has(m.id):
		var fresh := PackedFloat32Array()
		fresh.resize((Fracture.of(m)["cells"] as Array).size())
		_lying[m.id] = fresh
	# (Arrays in a dictionary are copies as soon as they are changed.)
	var on: PackedFloat32Array = _lying[m.id]
	on[Fracture.cell_at(m, Fracture.to_plane(Fracture.of(m), m.rest.affine_inverse() * at))] += kn
	_lying[m.id] = on


## A heap breaks through where it lies, even if the floor as a whole could carry it.
func _check_floors() -> void:
	for id: int in _lying:
		var total := 0.0
		for kn: float in _lying[id]:
			total += kn
		if total > float(_checked.get(id, 0.0)) * 1.1 + 2.0 and bodies.has(id):
			_checked[id] = total
			if not _fraying.has(id):
				_fraying[id] = 0.0


func _add_workers(loads: Dictionary, g: float) -> void:
	for w in workers:
		if w.has_method("ground_contact"):
			var c: Dictionary = w.ground_contact()
			if not c.is_empty():
				# Workers count for as much as they would in a building of design size.
				_pass_down(c, w.weight_kg() * g * _heavy, loads, {}, null)
	graph.set_live_loads(loads)


## Weight squeezes loose pieces as well: debris under a storey is flattened, and a fallen storey
## balancing on one wall crushes that wall.
func _crush(b: LooseBody, weight: float, on_top: float) -> void:
	if b is RubbleBody:
		if on_top > (20.0 + b.mass * 0.25 / _heavy) * _heavy:
			_crushing = true
			grind(b)
		return
	if b is PropBody:
		if b.max_hp > 0.0 and on_top > b.max_hp * 0.8 * _heavy:
			_crushing = true
			break_prop(b)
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
		if from != null and from.sleeping and not supports.is_empty():
			from.sleeping = false  # What it lay on is gone.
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
			if m.kind == "slab" and (m.gone != 0 or share > 12.0):
				_lie_on(m, supports[s], share)
			var f := Vector3(0, -share, 0)
			var entry: Dictionary = loads.get_or_add(m.id, {"force": Vector3.ZERO, "torque": Vector3.ZERO})
			entry["force"] += f
			entry["torque"] += ((supports[s] as Vector3) - m.rest.origin).cross(f)
		elif s is LooseBody and from != null and s.global_position.y < from.global_position.y:
			var who := (s as LooseBody).get_instance_id()
			carried[who] = float(carried.get(who, 0.0)) + share


# --- Deflection and cracking --------------------------------------------------------------------

func _on_solved() -> void:
	var limit := Tuning.sim("visual_deflection_max")
	# One scale for the whole frame, so that a leaning building stays in one piece. Only the few parts
	# that hang on by a thread are held back one by one.
	var sizes := PackedFloat64Array()
	_to_show = graph.frame_ids()
	for id in _to_show:
		var m := graph.members[id]
		sizes.append((m.displacement - m.rest_displacement).length())
	sizes.sort()
	var gain := Tuning.sim("visual_deflection_scale")
	if not sizes.is_empty():
		gain = minf(gain, limit / maxf(sizes[int((sizes.size() - 1) * 0.94)], 1e-6))
	_show_gain = gain


## Passes the solved displacements on to the bodies, a part of the building per tick.
func _show_deflection() -> void:
	if _to_show.is_empty():
		return
	var gain := _show_gain
	var limit := Tuning.sim("visual_deflection_max")
	var rest := maxi(0, _to_show.size() - SHOWN_PER_TICK)
	for i in range(rest, _to_show.size()):
		var id := _to_show[i]
		if not bodies.has(id):
			continue
		var m := graph.members[id]
		var shift := ((m.displacement - m.rest_displacement) * gain).limit_length(limit)
		var turn := ((m.rotation - m.rest_rotation) * gain).limit_length(0.16)
		var body: MemberBody = bodies[id]
		if shift.distance_to(body.offset.origin) > 0.015 \
				or turn.distance_to(body.offset.basis.get_euler()) > 0.004:
			body.set_deflection(Transform3D(Basis.from_euler(turn), shift))
			_moving[id] = true
		_show_strain(m, body)
	_to_show.resize(rest)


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
	# When the whole building is on the move, a third of it at a time. Nobody sees the difference, and
	# moving a thousand colliders sixty times a second is what a large collapse can least afford.
	var turns := 3 if _moving.size() > 90 else 1
	_turn = (_turn + 1) % turns
	for id: int in _moving.keys():
		if id % turns != _turn:
			continue
		if not bodies.has(id):
			_moving.erase(id)
			continue
		var body: MemberBody = bodies[id]
		if not body.advance(delta * turns):
			_moving.erase(id)
			if body.offset.origin.distance_to(body.settled_offset) > 0.03:
				body.settled_offset = body.offset.origin
				wake_near(body.position, body.member.size.length() * 0.5)
		for hid in body.member.hosted_ids:
			if bodies.has(hid):
				(bodies[hid] as MemberBody).apply_offset(body.offset, body.member.rest)

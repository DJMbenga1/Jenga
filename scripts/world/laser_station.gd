class_name LaserStation
extends Node3D
## A precision instrument on the left of the site, on loan from corporate. The operator sits at the desk and
## moves the point on the building's side; the emitter climbs its mast so that the beam is always level. One
## shot goes straight through everything on the line, a hand's breadth wide, and that was that for this round.

signal charging(at: Vector3)
signal fired(from: Vector3, to: Vector3, hits: Array)

const AT := Vector3(-21.0, 0, 0)
const MAST := Vector3(0, 0, 0)
const SEAT := Vector3(-1.15, 0.62, 1.5)
## The beam leaves the site on the far side.
const LONG := 46.0

var tool_id := "laser"
var building: Building
var pilot: Worker
## Whether there is a shot left this round.
var loaded: bool = false
## Practice: another shot after a few seconds.
var endless: bool = false
## The point on the near side of the building the beam goes in at.
var target := Vector3(-12.0, 8.0, 0.0)
## What the shot would go through, nearest first: {"member", "at"}.
var line_up: Array = []
## Seconds until the shot that has been asked for.
var charge: float = 0.0
## What the camera follows.
var view := Node3D.new()

var _d: Dictionary = Tuning.equipment("laser")
var _was_using: bool = false
var _wait: float = 0.0
var _again: float = 0.0
var _head: Node3D
var _mast: Node3D
var _guide: MeshInstance3D
var _dot: MeshInstance3D
var _lamp: MeshInstance3D
var _lit: Array[MeshInstance3D] = []
var _busy_building: bool = false


func setup(b: Building) -> void:
	building = b
	position = AT


func _ready() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.GROUND | Layers.PICK
	body.collision_mask = 0
	add_child(body)
	Elevator._add_box(body, [Vector3(1.9, 0.9, 1.9), Vector3(0, 0.45, 0)])
	Elevator._add_box(body, [Vector3(0.6, 1.1, 1.3), Vector3(0, 0.55, 1.5)])
	var art := _show(LaserArt.base())
	add_child(art)
	_mast = Node3D.new()
	add_child(_mast)
	_mast.add_child(_show(LaserArt.mast()))
	_head = Node3D.new()
	add_child(_head)
	_head.add_child(_show(LaserArt.head()))
	_lamp = _show(LaserArt.lens())
	_head.add_child(_lamp)
	add_child(view)
	_guide = _glow(CylinderMesh.new(), Color(1.0, 0.2, 0.15, 0.75))
	(_guide.mesh as CylinderMesh).top_radius = 0.045
	(_guide.mesh as CylinderMesh).bottom_radius = 0.045
	(_guide.mesh as CylinderMesh).height = 1.0
	_dot = _glow(SphereMesh.new(), Color(1.0, 0.92, 0.3, 0.95))
	(_dot.mesh as SphereMesh).radius = 0.2
	(_dot.mesh as SphereMesh).height = 0.4
	Toolbox.sign_on(self, "PRECISION LASER", Vector3(0, 0.62, 0.97), 27, Color("fff2d6"), 0.0)
	Toolbox.sign_on(self, "One shot. Property of corporate.", Vector3(0, 0.4, 0.97), 15, Color("ffcf3a"), 0.0)
	_place(1.0)


func _show(m: Mesh) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	return n


func _glow(m: PrimitiveMesh, color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = color
	m.material = mat
	var n := _show(m)
	n.top_level = true
	n.visible = false
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n


## The start of a round: a fresh shot, or an empty patch of dirt.
func deliver(there: bool, practice := false) -> void:
	if is_instance_valid(pilot):
		pilot.stop_operating()
	loaded = there
	endless = practice
	visible = there
	process_mode = Node.PROCESS_MODE_INHERIT if there else Node.PROCESS_MODE_DISABLED
	charge = 0.0
	_again = 0.0
	_hold_building(false)
	target = Vector3(building.blueprint.footprint.position.x, 8.0, 0.0)


# --- Over the network -----------------------------------------------------------------------------

func net_state() -> Array:
	return [target, charge, loaded, endless, visible]


func net_apply(s: Array) -> void:
	target = s[0]
	charge = s[1]
	loaded = s[2]
	endless = s[3]
	if visible != bool(s[4]):
		visible = s[4]
		process_mode = Node.PROCESS_MODE_INHERIT if visible else Node.PROCESS_MODE_DISABLED
	_wait -= get_physics_process_delta_time()
	if _wait <= 0.0:
		_wait = 0.12
		line_up = pierced() if is_busy() and pilot.controlled else []


func become_puppet() -> void:
	set_physics_process(false)


# --- The desk -----------------------------------------------------------------------------------

func is_busy() -> bool:
	return is_instance_valid(pilot)


func in_reach(w: Worker) -> bool:
	return visible and w.global_position.distance_to(global_position + Vector3(-1.0, 0, 1.5)) < float(_d["reach"])


func board(w: Worker) -> bool:
	if is_busy() or not in_reach(w) or w.state != Worker.State.NORMAL or not Tuning.may_drive(w.role):
		return false
	pilot = w
	_was_using = true
	w.start_operating(self)
	return true


func leave(w: Worker) -> void:
	if pilot == w:
		pilot = null


func seat() -> Vector3:
	return global_position + SEAT


func step_off() -> Vector3:
	return global_position + Vector3(-1.6, 0.05, 3.0)


func heading() -> Vector3:
	return Vector3.RIGHT


func muzzle() -> Vector3:
	return Vector3(global_position.x + 0.9, target.y, global_position.z)


## Level, always.
func aim() -> Vector3:
	return (Vector3(target.x, 0, target.z) - Vector3(global_position.x, 0, global_position.z)).normalized()


func _physics_process(delta: float) -> void:
	if building == null or building.graph == null:
		return
	if is_busy() and (pilot.state != Worker.State.OPERATING or pilot.machine != self):
		leave(pilot)
	if is_busy() and charge <= 0.0:
		var i := pilot.input
		var speed := float(_d["slow"] if i.run else _d["speed"]) * delta
		var f := building.blueprint.footprint
		# Seen from the desk: right is towards the street.
		target.z = clampf(target.z + i.drive.x * speed, f.position.y + 0.1, f.end.y - 0.1)
		target.y = clampf(target.y + i.drive.y * speed, 0.5, building.blueprint.roof_height() + 0.8)
	if is_busy():
		if pilot.input.use and not _was_using and loaded and charge <= 0.0:
			charge = _d["charge"]
			loaded = false
			_hold_building(true)
			charging.emit(muzzle())
		_was_using = pilot.input.use
	if charge > 0.0:
		charge -= delta
		if charge <= 0.0:
			_shoot()
	elif endless and not loaded:
		_again += delta
		if _again > 2.5:
			_again = 0.0
			loaded = true
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.12
		line_up = pierced() if is_busy() or charge > 0.0 else []


func _hold_building(on: bool) -> void:
	if _busy_building != on and is_instance_valid(building):
		building.incoming += 1 if on else -1
		_busy_building = on


func _exit_tree() -> void:
	_hold_building(false)
	_light_up([])


# --- The shot -----------------------------------------------------------------------------------

## Everything that stands in the beam, nearest first.
func pierced() -> Array:
	var out: Array = []
	var from := muzzle()
	var to := from + aim() * LONG
	var wide := float(_d["radius"])
	for m in building.graph.members:
		if not m.is_intact() or m.kind == "platform" or absf(m.rest.origin.y - from.y) > m.size.length() * 0.5 + 1.0:
			continue
		var back := m.rest.affine_inverse()
		var a := back * from
		var b := back * to
		var boxes: Array = m.boxes if not m.boxes.is_empty() else [{"size": m.size, "offset": Vector3.ZERO}]
		var near := INF
		var at := Vector3.ZERO
		for box: Dictionary in boxes:
			var size: Vector3 = box["size"]
			var hit: Variant = AABB((box["offset"] as Vector3) - size * 0.5, size).grow(wide * 0.5).intersects_segment(a, b)
			if hit != null and a.distance_to(hit) < near:
				near = a.distance_to(hit)
				at = hit
		if near == INF:
			continue
		# Through a hole that is there already.
		if m.gone != 0 and Fracture.applies(m) and m.kind != "column" and (m.gone >> Fracture.cell_at(m, Fracture.to_plane(Fracture.of(m), at))) & 1 == 1:
			continue
		out.append({"member": m, "at": m.rest * at, "far": near})
	out.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["far"] < q["far"])
	return out


func _shoot() -> void:
	charge = 0.0
	_hold_building(false)
	var from := muzzle()
	var dir := aim()
	var hits := pierced()
	for h: Dictionary in hits:
		var m: StructuralMember = h["member"]
		if not m.is_intact():
			continue
		# What is thin and wide gets a hole, what is narrow is cut in two.
		var share := float(_d["small"]) if m.kind in ["wall", "bearing", "partition", "slab", "stair", "balcony"] else 1.2
		building.damage_member(m.id, m.max_hp * share, h["at"], dir * 3.0)
	for b: LooseBody in building.loose.duplicate():
		if not is_instance_valid(b) or b.building == null or b.crushing or b is Vehicle:
			continue
		var wide := (b as PropBody).size.length() * 0.35 if b is PropBody else 0.5
		var on := Geometry3D.get_closest_point_to_segment(b.global_position, from, from + dir * LONG)
		if on.distance_to(b.global_position) < wide + float(_d["radius"]):
			building.damage_loose(b, float(_d["loose"]), on, dir * minf(b.mass, 300.0) * 3.0)
	for w: Worker in building.workers:
		var on := Geometry3D.get_closest_point_to_segment(w.body_position() + Vector3(0, 0.7, 0), from, from + dir * LONG)
		if w != pilot and on.distance_to(w.body_position() + Vector3(0, 0.7, 0)) < 0.7:
			w.knock(dir * 7.0 + Vector3.UP * 5.0, 1.8)
	fired.emit(from, from + dir * LONG, hits.map(func(h: Dictionary) -> Vector3: return h["at"]))
	_flash(from, dir)


func _flash(from: Vector3, dir: Vector3) -> void:
	for layer: Array in [[0.34, Color(1.0, 0.25, 0.2, 0.55), 0.9], [0.14, Color(1.0, 0.95, 0.85, 1.0), 0.6]]:
		var c := CylinderMesh.new()
		c.top_radius = layer[0]
		c.bottom_radius = layer[0]
		c.height = LONG
		c.radial_segments = 12
		var n := _glow(c, layer[1])
		n.visible = true
		n.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), from + dir * LONG * 0.5)
		var t := n.create_tween()
		t.tween_interval(0.18)
		t.tween_property(n, "scale", Vector3(0.02, 1.0, 0.02), layer[2]).set_trans(Tween.TRANS_QUAD)
		t.tween_callback(n.queue_free)


# --- Looks --------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_place(1.0 - exp(-14.0 * delta))
	var shown := is_busy() and pilot.controlled
	_guide.visible = shown and (loaded or charge > 0.0)
	_dot.visible = _guide.visible
	if shown:
		var from := muzzle()
		var fat := 1.0 + 3.0 * (1.0 - charge / float(_d["charge"])) * absf(sin(Time.get_ticks_msec() * 0.03)) if charge > 0.0 else 1.0
		_guide.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, aim())) * Basis.from_scale(Vector3(fat, LONG, fat)), from + aim() * LONG * 0.5)
		_dot.global_position = target
	view.global_position = Vector3(target.x + 3.0, target.y, target.z * 0.7)
	_light_up(line_up if shown and (loaded or charge > 0.0) else [])


func _place(ease_: float) -> void:
	var y := lerpf(_head.position.y, target.y, ease_)
	_head.position = Vector3(0, y, 0)
	_head.basis = Basis(Vector3.UP, atan2(aim().x, aim().z))
	_mast.scale = Vector3(1, maxf(0.05, (y - 0.4) / LaserArt.MAST), 1)
	_mast.position.y = 0.4
	_lamp.visible = loaded or charge > 0.0
	_lamp.scale = Vector3.ONE * (1.0 + (0.5 * absf(sin(Time.get_ticks_msec() * 0.03)) if charge > 0.0 else 0.0))


## Whatever the shot would go through glows.
func _light_up(what: Array) -> void:
	var now: Array[MeshInstance3D] = []
	for h: Dictionary in what:
		var body: Variant = building.bodies.get((h["member"] as StructuralMember).id)
		if is_instance_valid(body):
			now.append((body as MemberBody).mesh)
	for m in _lit:
		if is_instance_valid(m) and not m in now:
			m.set_instance_shader_parameter("overlay", Vector4.ZERO)
	for m in now:
		if not m in _lit:
			m.set_instance_shader_parameter("overlay", Vector4(1.0, 0.25, 0.15, 0.4))
	_lit = now

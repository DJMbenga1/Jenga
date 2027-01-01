class_name Elevator
extends AnimatableBody3D
## A car running up the outside of the building. The passenger elevator hangs on mast sections that
## are part of the structure: lose one, and the car can neither pass it nor stay on it. The goods
## hoist belongs to the site, so it survives whatever happens to the building.

signal chimed(at: Vector3)
signal running(at: Vector3)
signal fell(at: Vector3)

const SPEED := {"elevator": 5.2, "hoist": 3.4}

var kind: String = "elevator"
var building: Building
var workers: Array[Worker] = []
var out := Vector3.RIGHT
var stops: Array = []
var masts := PackedInt32Array()
var half: float = 1.3
var target_stop: int = 0
var broken: bool = false
## The hoist's own rails, or null.
var tower: MeshInstance3D

var _moving: bool = false
var _hum: float = 0.0
var _mesh: MeshInstance3D
var _boxes: Array = []
## The side facing the street opens while the car stands on the ground.
var _gate: MeshInstance3D
var _gate_shape: CollisionShape3D


func setup(d: Dictionary, b: Building, crew: Array[Worker]) -> void:
	kind = d["kind"]
	building = b
	workers = crew
	out = d["out"]
	stops = d["stops"]
	masts = d["masts"]
	half = float(d["width"]) * 0.5
	position = d["at"]
	basis = Basis(Vector3.UP.cross(out), Vector3.UP, out)
	sync_to_physics = false
	collision_layer = Layers.LIFT | Layers.PICK
	collision_mask = 0
	var wall := 1.15
	_boxes = [
		[Vector3(half * 2.0, 0.2, half * 2.0), Vector3(0, -0.08, 0)],
		[Vector3(half * 2.0, wall, 0.1), Vector3(0, wall * 0.5, half - 0.05)],
		[Vector3(0.1, wall, half * 2.0), Vector3(half - 0.05, wall * 0.5, 0)],
		[Vector3(0.1, wall, half * 2.0), Vector3(-half + 0.05, wall * 0.5, 0)],
	]
	for s in _boxes:
		_add_box(self, s)
	_gate_shape = get_child(get_child_count() - 1)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _draw()
	add_child(_mesh)
	_gate = MeshInstance3D.new()
	var k := MeshKit.new()
	_draw_side(k, Vector3(0.08, 1.1, half * 2.0), Vector3(-half + 0.05, 0.55, 0))
	_gate.mesh = k.commit()
	_mesh.add_child(_gate)


static func _add_box(to: Node, spec: Array) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = spec[0]
	cs.shape = box
	cs.position = spec[1]
	to.add_child(cs)


func _draw() -> ArrayMesh:
	var k := MeshKit.new()
	var body := Color("f5b82e") if kind == "hoist" else Color("fbf1dc")
	var trim := Color("e8502e") if kind == "elevator" else Color("2a2530")
	k.box(Vector3(half * 2.0, 0.2, half * 2.0), Vector3(0, -0.08, 0), Color("6b7480"), MeshKit.Pattern.STEEL, 0.03)
	k.box(Vector3(half * 2.0, 0.04, 0.22), Vector3(0, 0.03, -half + 0.12), Color.WHITE, MeshKit.Pattern.HAZARD, 0.01)
	_draw_side(k, Vector3(half * 2.0, 1.1, 0.08), Vector3(0, 0.55, half - 0.05))
	_draw_side(k, Vector3(0.08, 1.1, half * 2.0), Vector3(half - 0.05, 0.55, 0))
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			k.box(Vector3(0.12, 3.3, 0.12), Vector3(x * (half - 0.07), 1.65, z * (half - 0.07)), trim, MeshKit.Pattern.PLAIN, 0.02)
	if kind == "elevator":
		k.box(Vector3(half * 2.0 + 0.1, 0.16, half * 2.0 + 0.1), Vector3(0, 3.36, 0), body, MeshKit.Pattern.PLAIN, 0.05)
		k.box(Vector3(half * 1.4, 0.3, 0.1), Vector3(0, 3.1, -half + 0.05), trim, MeshKit.Pattern.PLAIN, 0.03)
	else:
		k.box(Vector3(half * 2.0, 0.14, 0.14), Vector3(0, 3.3, 0), body, MeshKit.Pattern.HAZARD, 0.02)
	# Control box.
	k.box(Vector3(0.26, 0.4, 0.14), Vector3(half - 0.35, 1.3, half - 0.16), Color("2a2530"), MeshKit.Pattern.PLAIN, 0.03)
	k.ball(Vector3.ONE * 0.05, Vector3(half - 0.35, 1.4, half - 0.25), Color("6fe3b4"), 10)
	k.ball(Vector3.ONE * 0.05, Vector3(half - 0.35, 1.24, half - 0.25), Color("e8382f"), 10)
	return k.commit()


func _draw_side(k: MeshKit, size: Vector3, at: Vector3) -> void:
	if kind == "elevator":
		k.box(size, at, Color("fbf1dc"), MeshKit.Pattern.PLAIN, 0.03)
	else:
		for y in [0.45, 1.05]:
			k.box(Vector3(size.x, 0.09, size.z), Vector3(at.x, y, at.z), Color("f5b82e"), MeshKit.Pattern.PLAIN, 0.02)
	k.box(Vector3(size.x + 0.04, 0.08, size.z + 0.04), at + Vector3(0, 0.57, 0),
			Color("e8502e") if kind == "elevator" else Color("2a2530"), MeshKit.Pattern.PLAIN, 0.02)


## The fixed tower of the goods hoist.
func build_tower(parent: Node3D) -> void:
	var k := MeshKit.new()
	var top: float = stops[-1] + 4.6
	var body := StaticBody3D.new()
	body.collision_layer = Layers.GROUND
	body.collision_mask = 0
	parent.add_child(body)
	body.transform = Transform3D(basis, Vector3(position.x, 0, position.z))
	for x in [-1.0, 1.0]:
		var at := Vector3(x * (half + 0.12), top * 0.5, half * 0.3)
		k.box(Vector3(0.14, top, 0.3), at, Color("f5b82e"), MeshKit.Pattern.PLAIN, 0.02)
		_add_box(body, [Vector3(0.14, top, 0.3), at])
	k.box(Vector3(half * 2.0 + 0.6, 0.3, 0.4), Vector3(0, top, half * 0.3), Color("e8502e"), MeshKit.Pattern.PLAIN, 0.05)
	k.box(Vector3(0.7, 0.6, 0.8), Vector3(0, top + 0.4, half * 0.3), Color("2a2530"), MeshKit.Pattern.PLAIN, 0.08)
	k.box(Vector3(half * 2.0 + 0.9, 0.12, half * 2.0 + 0.5), Vector3(0, 0.0, 0.1), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.03)
	tower = MeshInstance3D.new()
	tower.mesh = k.commit()
	body.add_child(tower)


# --- Over the network -----------------------------------------------------------------------------

func net_state() -> Array:
	return [global_position.y, target_stop, broken, _gate_shape.disabled]


## Whoever is `riding` and moves by themselves on this computer goes up and down with it.
func net_apply(s: Array, riding: Worker = null) -> void:
	if broken:
		return
	var rise := float(s[0]) - global_position.y
	if riding != null and contains(riding.global_position):
		riding.global_position.y += rise
	if absf(rise) > 0.00005:
		global_position.y = s[0]
	target_stop = s[1]
	if _gate_shape.disabled != bool(s[3]):
		_gate_shape.disabled = s[3]
		_gate.visible = not s[3]
	if s[2]:
		# The car is a loose body by now.
		broken = true
		_mesh.visible = false
		collision_layer = 0
		for c in get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", true)


func become_puppet() -> void:
	set_physics_process(false)


# --- Riding -------------------------------------------------------------------------------------

func contains(p: Vector3) -> bool:
	var q := global_transform.affine_inverse() * p
	return absf(q.x) < half and absf(q.z) < half and q.y > -0.35 and q.y < 2.4


func accepts(w: Worker) -> bool:
	return not broken and contains(w.global_position)


## Close enough to the shaft on this storey to press the call button.
func in_call_range(p: Vector3) -> bool:
	return not broken and not contains(p) and Vector2(p.x - global_position.x, p.z - global_position.z).length() < half + 3.2


func stop_near(y: float) -> int:
	var best := 0
	for i in stops.size():
		if absf(stops[i] - y) < absf(stops[best] - y):
			best = i
	return best


## One floor up or down from where the car is heading.
func step(direction: int) -> void:
	go_to(target_stop + direction)


func go_to(stop: int) -> bool:
	stop = clampi(stop, 0, stops.size() - 1)
	if broken or not reachable(stop):
		return false
	if stop != target_stop:
		chimed.emit(global_position)
	target_stop = stop
	return true


## Every mast section between here and there has to be in place.
func reachable(stop: int) -> bool:
	if masts.is_empty():
		return true
	var a := minf(global_position.y, stops[stop])
	var b := maxf(global_position.y, stops[stop])
	var step_height: float = stops[1] - stops[0]
	for i in masts.size():
		if i * step_height < b - 0.1 and (i + 1) * step_height > a + 0.1 and not _mast_ok(i):
			return false
	return true


func _mast_ok(i: int) -> bool:
	return building.graph.members[masts[i]].is_intact()


func _physics_process(delta: float) -> void:
	if broken:
		return
	if not masts.is_empty():
		var section := clampi(int((global_position.y + 0.6) / (stops[1] - stops[0])), 0, masts.size() - 1)
		# At the bottom the car simply stands on the ground.
		if not _mast_ok(section) and global_position.y > 0.5:
			_let_go()
			return
	var want: float = stops[target_stop]
	var before := global_position.y
	var slow := clampf(absf(want - before) * 2.2, 0.35, 1.0)
	var next := move_toward(before, want, float(SPEED[kind]) * slow * delta)
	if not is_equal_approx(next, want) and not reachable(target_stop):
		target_stop = stop_near(before)
		next = before
	var rise := next - before
	for w in workers:
		if w.state == Worker.State.TUMBLING:
			continue
		if contains(w.global_position):
			w.lift = self
			w.global_position.y += rise
		else:
			if w.lift == self:
				w.lift = null
			var q := global_transform.affine_inverse() * w.global_position
			if rise < 0.0 and absf(q.x) < half and absf(q.z) < half and q.y < -0.2 and q.y > -1.6:
				w.knock(out * 5.0 + Vector3.UP * 2.0, 1.2)
	# Written only when it moves: a body that is placed anew every tick keeps everything that touches it awake,
	# and with it the whole heap behind. Rounding alone makes `rise` differ from zero.
	if absf(rise) > 0.00005:
		global_position.y = next
	var open: bool = target_stop == 0 and next < stops[0] + 0.05
	if _gate_shape.disabled != open:
		_gate_shape.disabled = open
		_gate.visible = not open
	if absf(rise) > 0.0001:
		_moving = true
		_hum -= delta
		if _hum <= 0.0:
			_hum = 0.55
			running.emit(global_position)
	elif _moving:
		_moving = false
		_hum = 0.0
		chimed.emit(global_position)


## The rail under the car is gone, and so is the car.
func _let_go() -> void:
	broken = true
	_gate.visible = true
	for w in workers:
		if w.lift == self:
			w.lift = null
	var car := PropBody.new()
	car.item = "elevator"
	car.name = "elevator_car"
	car.label = "ELEVATOR CAR"
	car.size = Vector3(half * 2.0, 3.4, half * 2.0)
	car.mass = 1600.0
	car.max_hp = 260.0
	car.hp = 260.0
	car.value = Tuning.value_at(60, int(global_position.y / (stops[1] - stops[0])))
	car.material_id = "steel"
	car.collision_layer = Layers.LOOSE | Layers.PICK
	car.collision_mask = Layers.ALL_BODIES
	car.setup_physics(0.5, 0.02, 6)
	for s in _boxes:
		_add_box(car, s)
	car.transform = global_transform
	car.mesh = _mesh
	remove_child(_mesh)
	car.add_child(_mesh)
	building.add_loose(car)
	car.angular_velocity = Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	collision_layer = 0
	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).set_deferred("disabled", true)
	fell.emit(global_position)

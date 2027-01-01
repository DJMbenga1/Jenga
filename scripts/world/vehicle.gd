class_name Vehicle
extends PropBody
## Site vehicles for whoever has the operator's crate. W always drives towards the nose, S brakes and then backs up, A and D
## steer, wherever the camera is. A heavy body on four sprung rays: it leans, tips over and throws its driver out. The forklift carries or stabs, the drill tractor eats whatever is in front, the excavator (excavator.gd) clears up.

signal running(at: Vector3)
signal reversing(at: Vector3)
signal drilling(at: Vector3)
signal crashed(at: Vector3, speed: float)

const RADIUS := 0.42
const TRAVEL := 0.34
const CLEAR := 0.42
## A stop this sudden (m/s within one tick) ends with the driver outside.
const EJECT := 4.2

var tool_id: String
var pilot: Worker
## Height of the forks or the drill above the ground.
var lift: float = 0.0
## What the forks hold.
var load: LooseBody
## 0 still .. 1 at full speed. Runs on for a while after the driver lets go.
var spin: float = 0.0
## Too much power, briefly. And seconds left of a leaking tank.
var turbo := Turbo.new()
var leak: float = 0.0
## Set by whoever keeps track of the puddles: whether the wheels stand in one.
var slippery: Callable

var _d: Dictionary
var _home := Transform3D.IDENTITY
var _wheels: Array[Dictionary] = []
var _front: Node3D
var _bit: Node3D
var _tip_shape: CollisionShape3D
var _reach: float = 2.0
var _last := Vector3.ZERO
var _calm: float = 0.0
var _tick: float = 0.0
var _hum: float = 0.0
var _steer: float = 0.0
var _was_using: bool = false
var _grounded: int = 0
var _throttle: float = 0.0
## On the ground in front of the nose, so the driver sees which way W goes.
var _arrow: MeshInstance3D
## Whoever just stepped off. The vehicle ignores them until they are clear of it.
var _leaving: Worker
var _leaving_for: float = 0.0
## Ticks until it is clear whether a crash stopped the vehicle or the wall gave way.
var _shaken: int = 0
var _before: float = 0.0


static func make(id: String) -> Vehicle:
	var v: Vehicle = Excavator.new() if id == "excavator" else Vehicle.new()
	v._d = Tuning.equipment(id)
	v.tool_id = id
	v.item = id
	v.name = id
	v.label = v._d["label"]
	v.mass = v._d["mass"]
	v.max_hp = 0.0
	v.ram = v._d["ram"]
	v.material_id = "steel"
	v.size = Vector3(1.75, 1.25, 2.9)
	v._build_body()
	return v


func _build_body() -> void:
	collision_layer = Layers.LOOSE | Layers.PICK
	collision_mask = Layers.ALL_BODIES
	setup_physics(0.25, 0.1, 10)
	angular_damp = 1.2
	continuous_cd = true
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.12, -0.15)
	_add_shape(Vector3(1.7, 0.95, 2.8), Vector3(0, 0.1, 0))
	_add_shape(Vector3(1.35, 1.5, 0.9), Vector3(0, 1.1, -0.75))
	mesh = MeshInstance3D.new()
	add_child(mesh)
	_front = Node3D.new()
	add_child(_front)
	_fit_out()
	lift = _d["lift"][0]
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var w := Node3D.new()
			add_child(w)
			w.add_child(_mesh(VehicleArt.wheel(RADIUS, 0.34)))
			_wheels.append({"at": Vector3(x * 0.74, -0.15, z * 0.98), "node": w, "drop": TRAVEL * 0.5, "roll": 0.0, "front": z > 0.0})
	_place_front()
	_arrow = _mesh(VehicleArt.arrow())
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.top_level = true
	_arrow.visible = false
	add_child(_arrow)


## The body, and whatever is at the front of it.
func _fit_out() -> void:
	if tool_id == "forklift":
		mesh.mesh = VehicleArt.forklift()
		_front.add_child(_mesh(VehicleArt.forks()))
		_reach = 2.35
		_tip_shape = _add_shape(Vector3(1.1, 0.12, 1.25), Vector3.ZERO)
	else:
		mesh.mesh = VehicleArt.digger()
		_front.add_child(_mesh(VehicleArt.drill_arm()))
		_bit = Node3D.new()
		_bit.position = Vector3(0, 0, 1.75)
		_front.add_child(_bit)
		_bit.add_child(_mesh(VehicleArt.drill_bit()))
		_reach = 3.0
		_tip_shape = _add_shape(Vector3(0.7, 0.7, 1.3), Vector3.ZERO)


func _mesh(m: Mesh) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	return n


func _add_shape(box: Vector3, at: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = box
	cs.shape = s
	cs.position = at
	add_child(cs)
	return cs


## Height of the body's origin above the ground when it stands still.
static func ride_height() -> float:
	return 0.15 + RADIUS + TRAVEL * 0.55


func park(at: Vector3, yaw: float) -> void:
	_home = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, ride_height(), 0))
	send_home()


func send_home() -> void:
	if is_instance_valid(pilot):
		pilot.stop_operating()
	_release(false)
	spin = 0.0
	turbo.reset()
	leak = 0.0
	lift = _d["lift"][0]
	_place_front()
	transform = _home
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last = Vector3.ZERO
	previous_velocity = Vector3.ZERO
	supports.clear()
	_calm = 0.0


# --- The driver ---------------------------------------------------------------------------------

func is_busy() -> bool:
	return is_instance_valid(pilot)


func in_reach(w: Worker) -> bool:
	return w.global_position.distance_to(global_position - Vector3(0, 0.6, 0)) < float(_d["reach"])


func board(w: Worker) -> bool:
	if is_busy() or not in_reach(w) or w.state != Worker.State.NORMAL or not w.drives():
		return false
	if global_basis.y.y < 0.6:
		# Everybody helps to put it back on its wheels. Nobody saw it fall.
		var ahead := Vector3(global_basis.z.x, 0, global_basis.z.z)
		ahead = ahead.normalized() if ahead.length() > 0.1 else Vector3.BACK
		global_transform = Transform3D(Basis(Vector3.UP, atan2(ahead.x, ahead.z)), global_position + Vector3(0, 0.8, 0))
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_last = Vector3.ZERO
	pilot = w
	if _leaving != null and _leaving != w and is_instance_valid(_leaving):
		remove_collision_exception_with(_leaving)
	_leaving = null
	add_collision_exception_with(w)
	sleeping = false
	w.start_operating(self)
	return true


func leave(w: Worker) -> void:
	if pilot == w:
		pilot = null
		_throttle = 0.0
		_leaving = w
		_leaving_for = 0.0


func seat() -> Vector3:
	return global_transform * Vector3(0, 0.34, -0.42)


func step_off() -> Vector3:
	return global_position + global_basis.x * 1.7 - Vector3(0, 0.6, 0)


func heading() -> Vector3:
	var f := Vector3(global_basis.z.x, 0, global_basis.z.z)
	return f.normalized() if f.length() > 0.1 else Vector3.BACK


## The driver leans with the machine.
func tilt() -> Basis:
	return global_basis.orthonormalized()


func speed() -> float:
	return (previous_velocity if ghost else linear_velocity).dot(global_basis.z)


# --- Over the network -----------------------------------------------------------------------------

func net_state() -> Array:
	return [lift, spin, _steer, _wheels[0]["drop"], _wheels[1]["drop"], _wheels[2]["drop"], _wheels[3]["drop"],
			turbo.is_on(), turbo.is_spent(), leak > 0.0, load.net_id if is_instance_valid(load) else 0]


## (Where it is comes with the loose bodies.)
func net_apply(s: Array) -> void:
	spin = s[1]
	_steer = s[2]
	for i in 4:
		_wheels[i]["drop"] = s[3 + i]
	turbo.left = 1.0 if s[7] else 0.0
	turbo.slump = 1.0 if s[8] else 0.0
	leak = 1.0 if s[9] else 0.0
	if lift != float(s[0]) or self is Excavator:
		lift = s[0]
		_place_front()



# --- Driving ------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if building == null:
		return
	if global_position.y < -4.0:
		send_home()
		return
	if is_busy() and (pilot.state != Worker.State.OPERATING or pilot.machine != self):
		leave(pilot)
	if _leaving != null:
		_leaving_for += delta
		if not is_instance_valid(_leaving):
			_leaving = null
		elif _leaving_for > 0.25 and _leaving.global_position.distance_to(step_off()) < 0.7 or _leaving.global_position.distance_to(global_position) > 2.2 or _leaving_for > 1.5:
			remove_collision_exception_with(_leaving)
			_leaving = null
	if is_busy():
		sleeping = false
	if sleeping:
		_last = Vector3.ZERO
		return
	var jolt := (linear_velocity - _last).length()
	if _shaken == 0 and jolt <= EJECT:
		_before = linear_velocity.length()
	_last = linear_velocity
	turbo.tick(delta)
	_suspend(delta)
	if is_busy():
		_calm = 0.0
		if jolt > EJECT and _shaken == 0:
			_shaken = 5
		elif _shaken > 0:
			_shaken -= 1
			if _shaken == 0 and _before > 5.0 and linear_velocity.length() < _before * 0.4:
				_throw_out(_before)
		elif global_basis.y.y < 0.35:
			_throw_out(4.0)
	if is_busy():
		_drive(delta)
	else:
		_brake(delta)
	_hold(delta)
	_work(delta)
	_was_using = is_busy() and pilot.input.use


## What the thing at the front does.
func _work(delta: float) -> void:
	if tool_id == "digger":
		_drill(delta)


func _throw_out(speed_: float) -> void:
	var w := pilot
	crashed.emit(global_position, speed_)
	w.knock(heading() * clampf(speed_ * 0.9, 2.0, 9.0) + Vector3.UP * 5.0, 1.7)


func _suspend(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var up := global_basis.y
	var stiff := mass * 9.81 / 4.0 / (TRAVEL * 0.45)
	_grounded = 0
	var stood_on := {}
	for w in _wheels:
		var top: Vector3 = global_transform * ((w["at"] as Vector3) + Vector3(0, 0.25, 0))
		var q := PhysicsRayQueryParameters3D.create(top, top - up * (0.25 + TRAVEL + RADIUS), Layers.SOLID | Layers.RUBBLE)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		var drop := TRAVEL
		if not hit.is_empty() and (hit["normal"] as Vector3).dot(up) > 0.4:
			drop = clampf(top.distance_to(hit["position"]) - 0.25 - RADIUS, 0.0, TRAVEL)
			var point: Vector3 = hit["position"] - global_position
			var rate := (linear_velocity + angular_velocity.cross(point)).dot(up)
			var push := stiff * (TRAVEL - drop) - rate * mass * 1.7
			if push > 0.0:
				apply_force(up * minf(push, mass * 24.0), point)
			_grounded += 1
			stood_on[hit["collider"]] = hit["position"]
		w["drop"] = lerpf(w["drop"], drop, 1.0 - exp(-20.0 * delta))
	if not stood_on.is_empty():
		supports = stood_on


func _drive(delta: float) -> void:
	var i := pilot.input
	var t := pilot.operating_for
	var v := speed()
	var normal := float(_d["speed"]) * (float(_d["boost"]) if i.run else 1.0)
	var top := normal * turbo.factor("top", "slump_top")
	var slick: bool = slippery.is_valid() and slippery.call(global_position - Vector3(0, ride_height(), 0))
	var laden := clampf(1.0 - load.mass / (mass * 1.6), 0.45, 1.0) if is_instance_valid(load) else 1.0
	var want := 0.0
	if i.drive.y > 0.1:
		want = top
	elif i.drive.y < -0.1:
		want = -0.6 * top
	elif turbo.is_on():
		want = top  # It is not a question of whether.
	# Backing up, the wheel works the other way round, as in anything with a wheel.
	var backwards := v < -0.3 or (want < 0.0 and v < 0.3)
	var turn := -i.drive.x * (-1.0 if backwards else 1.0)
	if spin > 0.3:
		want = maxf(want, top * 0.35 * spin)  # The drill pulls.
	# Only at the speed nobody recommends does the steering develop an opinion of its own.
	var play := (sin(t * 1.9) * 0.6 + sin(t * 3.7 + 1.0) * 0.4) * 0.1 if i.run and absf(v) > 6.0 else 0.0
	if spin > 0.3:
		play += sin(t * 5.1) * 0.45 * spin
	if turbo.is_on():
		play += sin(t * 6.3) * 0.3
	_steer = lerpf(_steer, turn + play, 1.0 - exp(-9.0 * delta))
	_throttle = want / maxf(normal, 0.1)
	if _grounded >= 2:
		var hold := float(Tuning.equipment("spill")["grip"]) if slick else 1.0
		var pull := float(_d["pull"]) * turbo.factor("pull", "slump_pull") * hold * laden * (1.0 if signf(want) == signf(v) or absf(v) < 0.4 else 1.8)
		var change := clampf(want - v, -pull * delta * (0.45 if want == 0.0 else 1.0), pull * delta)
		linear_velocity += global_basis.z * change
		var side := linear_velocity.dot(global_basis.x)
		linear_velocity -= global_basis.x * side * (1.0 - exp(-float(_d["grip"]) * hold * delta))
		var rate := _steer * float(_d["turn"]) * clampf(absf(v) / 2.2, 0.45, 1.0) / (1.0 + absf(v) * 0.05)
		if slick:
			rate = rate * 1.7 + signf(rate + 0.01) * 0.6  # The back overtakes the front.
		angular_velocity += global_basis.y * (rate - angular_velocity.dot(global_basis.y)) * (1.0 - exp(-10.0 * delta))
	var lifting := float(i.jump_held) - float(i.climb_down)
	if lifting != 0.0:
		lift = clampf(lift + lifting * float(_d["lift_speed"]) * delta, _d["lift"][0], _d["lift"][1])
		_place_front()
		if lifting > 0.0 and tool_id == "forklift":
			_pry(delta)
	if tool_id == "forklift" and i.use and not _was_using and t > 0.4:
		if is_instance_valid(load):
			_release(true)
		else:
			_pick_up()
	_hum -= delta
	if _hum <= 0.0:
		_hum = 0.5
		running.emit(global_position)
		if v < -0.6:
			reversing.emit(global_position)


## Nobody in the seat: it rolls to a stop, and then stays asleep until something hits it.
func _brake(delta: float) -> void:
	if _grounded >= 2:
		var slow := linear_velocity.move_toward(Vector3(0, linear_velocity.y, 0), 4.0 * delta)
		linear_velocity = slow
		angular_velocity *= exp(-2.5 * delta)
	_calm = _calm + delta if linear_velocity.length() < 0.08 and angular_velocity.length() < 0.08 and spin <= 0.0 else 0.0
	if _calm > 0.6:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		sleeping = true


func _place_front() -> void:
	var y := lift - ride_height()
	_front.position = Vector3(0, y, 0.0)
	_tip_shape.position = Vector3(0, y, _reach - 0.1) if tool_id == "forklift" else Vector3(0, y, _reach - 0.75)


func tip() -> Vector3:
	return global_transform * Vector3(0, lift - ride_height(), _reach)


# --- Forks --------------------------------------------------------------------------------------

## Raised forks lever at whatever is above them.
func _pry(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.1
	var from := tip() - global_basis.z * 0.5
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, 0.5, 0), Layers.MEMBER)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit["collider"] is MemberBody:
		building.damage_member((hit["collider"] as MemberBody).member.id, 20.0, hit["position"], Vector3.UP * 2.0)


func load_candidate() -> LooseBody:
	var best: LooseBody
	var near := 1.7
	for b in building.loose:
		if b == self or b is Vehicle or b.freeze or b.mass > float(_d["load"]) or is_instance_valid(b.carrier):
			continue
		var gap := Worker._nearest_point(b, tip()).distance_to(tip())
		if gap < near:
			near = gap
			best = b
	return best


func _pick_up() -> void:
	load = load_candidate()
	if load == null:
		return
	load.sleeping = false
	load.add_collision_exception_with(self)
	add_collision_exception_with(load)
	running.emit(global_position)


## Letting go is a matter of springs.
func _release(toss: bool) -> void:
	if is_instance_valid(load):
		load.remove_collision_exception_with(self)
		remove_collision_exception_with(load)
		if toss:
			load.linear_velocity = linear_velocity + global_basis.z * 5.5 + Vector3.UP * 3.0
			load.thrown_by = pilot
	load = null
	center_of_mass = Vector3(0, -0.12, -0.15)


func _hold(_delta: float) -> void:
	if load == null:
		return
	if not is_instance_valid(load) or load.building == null:
		load = null
		center_of_mass = Vector3(0, -0.12, -0.15)
		return
	var half := Worker.reach_of(load, Vector3.UP)
	var goal := tip() - global_basis.z * 0.45 + global_basis.y * (half + 0.08)
	var gap := goal - load.global_position
	if gap.length() > 3.2:
		_release(false)
		return
	load.sleeping = false
	load.linear_velocity = (gap * 11.0).limit_length(9.0) + linear_velocity
	load.angular_velocity = load.angular_velocity.lerp(angular_velocity + load.global_basis.y.cross(global_basis.y) * 5.0, 0.3)
	# A raised load wants to go over the front.
	var share := load.mass / (mass + load.mass)
	center_of_mass = Vector3(0, -0.12 + share * lift * 0.55, -0.15 + share * 1.5)


# --- Drill --------------------------------------------------------------------------------------

func _drill(delta: float) -> void:
	var on := is_busy() and pilot.input.use and pilot.operating_for > 0.4
	spin = move_toward(spin, 1.0 if on else 0.0, delta / (0.5 if on else float(_d["run_down"])))
	if spin < 0.25:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.95
	q.shape = s
	q.transform = Transform3D(Basis(), tip())
	q.collision_mask = Layers.MEMBER | Layers.LOOSE | Layers.RUBBLE | Layers.WORKER
	q.exclude = [get_rid()]
	var bite := false
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 12):
		var other: Object = hit["collider"]
		if other is MemberBody:
			bite = true
			building.damage_member((other as MemberBody).member.id, float(_d["damage"]) * spin, tip(), -global_basis.z * 2.0)
		elif other is Worker and other != pilot:
			(other as Worker).knock(global_basis.z * 6.0 + Vector3.UP * 5.0, 1.6)
		elif other is RubbleBody and (other as RubbleBody).building != null:
			# Or it would push everything it breaks along in front of it until nothing moves any more.
			bite = true
			building.grind(other)
		elif other is LooseBody:
			bite = true
			building.damage_loose(other, float(_d["damage"]) * spin * 0.6, tip(), global_basis.x * (other as LooseBody).mass * 1.5)
	drilling.emit(tip() if bite else global_position)
	if bite:
		# It grabs and tries to turn the tractor instead.
		angular_velocity += global_basis.z * randf_range(-0.5, 0.5) + global_basis.y * randf_range(-0.35, 0.35)


# --- Looks --------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var v := speed()
	_arrow.visible = is_busy() and pilot.controlled and global_basis.y.y > 0.5
	if _arrow.visible:
		var flip := -1.0 if pilot.input.drive.y < -0.1 and v < 0.3 else 1.0
		var ahead := heading() * flip
		_arrow.global_transform = Transform3D(Basis(Vector3.UP, atan2(ahead.x, ahead.z)),
				global_position + ahead * (3.6 + clampf(absf(v), 0.0, 8.0) * 0.12) - Vector3(0, ride_height() - 0.12, 0))
	for w in _wheels:
		var n: Node3D = w["node"]
		w["roll"] = fmod(float(w["roll"]) + v / RADIUS * delta, TAU)
		n.position = (w["at"] as Vector3) - Vector3(0, w["drop"], 0)
		# Forklifts steer with the back wheels.
		var turns: bool = w["front"] == (tool_id != "forklift")
		n.basis = Basis(Vector3.UP, (_steer * (0.5 if w["front"] else -0.5)) if turns else 0.0) * Basis(Vector3.RIGHT, w["roll"])
	if _bit != null and spin > 0.0:
		_bit.rotate_z(-spin * 22.0 * delta)
		_front.rotation.z = sin(Time.get_ticks_msec() * 0.07) * 0.02 * spin

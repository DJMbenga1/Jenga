class_name Worker
extends CharacterBody3D
## A demolition contractor. Reliable character controller first, physics victim second.

signal footstep(at: Vector3)
signal landed(at: Vector3, speed: float)
signal swung(at: Vector3)
signal hammer_hit(target: Node3D, at: Vector3)
signal tool_used(tool_id: String)
signal knocked_down(at: Vector3)

enum State { NORMAL, CLIMBING, HOISTING, TUMBLING }

const WALK_SPEED := 3.7
const RUN_SPEED := 5.7
const ACCELERATION := 30.0
const AIR_ACCELERATION := 10.0
const GRAVITY := 17.0
const JUMP_SPEED := 6.5
const RADIUS := 0.3
const HEIGHT := 1.4
const STEP_HEIGHT := 0.42
const HOIST_REACH := 2.15
const LIFT_LIMIT_KG := 40.0
const DRAG_LIMIT_KG := 320.0
const HARD_LANDING := 9.2

var team: int = 0
var index: int = 0
var input := WorkerInput.new()
var state: State = State.NORMAL
var facing := Vector3.BACK
var carried: LooseBody
var building: Building
var ladders: Array = []
## Called with (worker, tool id). Decides whether equipment is available and applies its effect.
var use_tool: Callable
var visual: WorkerVisual
var controlled: bool = false

var _shape: CollisionShape3D
var _support: Dictionary = {}
var _coyote: float = 0.0
var _fall_speed: float = 0.0
var _stride: float = 0.0
var _swing_clock: float = 0.0
var _swing_hit_done: bool = true
var _cooldown: float = 0.0
var _hoist_from := Vector3.ZERO
var _hoist_to := Vector3.ZERO
var _hoist_t: float = 0.0
var _ladder: Dictionary = {}
var _tumbler: RigidBody3D
var _tumble_left: float = 0.0
var _tumble_total: float = 0.0
var _home := Vector3.ZERO


func _ready() -> void:
	_home = position
	collision_layer = Layers.WORKER
	collision_mask = Layers.GROUND | Layers.MEMBER | Layers.LOOSE | Layers.RUBBLE
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.35
	floor_constant_speed = true
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HEIGHT
	_shape.shape = capsule
	_shape.position.y = HEIGHT * 0.5
	add_child(_shape)
	visual = WorkerVisual.new()
	visual.setup(team, index)
	add_child(visual)


func weight_kg() -> float:
	var extra := carried.mass if is_instance_valid(carried) and carried.mass <= LIFT_LIMIT_KG else 0.0
	return 95.0 + extra


func ground_contact() -> Dictionary:
	return _support


func is_down() -> bool:
	return state == State.TUMBLING


## Current world position of the body, also while tumbling.
func body_position() -> Vector3:
	return _tumbler.global_position - Vector3(0, 0.4, 0) if is_instance_valid(_tumbler) else global_position


func teleport(to: Vector3) -> void:
	_stop_tumbling()
	drop()
	state = State.NORMAL
	velocity = Vector3.ZERO
	global_position = to
	_home = to


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	match state:
		State.NORMAL:
			_walk(delta)
		State.CLIMBING:
			_climb(delta)
		State.HOISTING:
			_hoist(delta)
		State.TUMBLING:
			_tumble(delta)
	_swing(delta)
	_carry(delta)
	if state != State.TUMBLING and global_position.y < -4.0:
		teleport(Site.spawn_point())
	visual.animate(self, delta)
	input.clear_presses()


# --- Moving -------------------------------------------------------------------------------------

func _walk(delta: float) -> void:
	var burden := 1.0
	if is_instance_valid(carried):
		burden = clampf(1.0 - carried.mass / 360.0, 0.38, 1.0)
	var top := (RUN_SPEED if input.run else WALK_SPEED) * burden
	var want := input.move * top
	var flat := Vector3(velocity.x, 0, velocity.z)
	var grounded := is_on_floor()
	flat = flat.move_toward(want, (ACCELERATION if grounded else AIR_ACCELERATION) * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if input.move.length() > 0.1 and _swing_clock <= 0.0:
		var yaw := lerp_angle(atan2(facing.x, facing.z), atan2(input.move.x, input.move.z), 1.0 - exp(-14.0 * delta))
		facing = Vector3(sin(yaw), 0.0, cos(yaw))
	if grounded:
		_coyote = 0.12
	else:
		_coyote -= delta
		velocity.y -= GRAVITY * delta
	if input.jump:
		if _try_ladder() or (carried == null and _try_hoist()):
			return
		if _coyote > 0.0:
			velocity.y = JUMP_SPEED
			_coyote = 0.0
	elif not grounded and carried == null and velocity.y < 1.5 and input.move.length() > 0.5 and _try_hoist():
		return
	_fall_speed = -velocity.y
	if grounded and flat.length() > 0.2:
		_step_up(flat, delta)
	var before := velocity
	move_and_slide()
	_push_bodies(before, delta)
	if is_on_floor() and not grounded:
		_land(_fall_speed)
	if is_on_floor():
		_stride += flat.length() * delta
		if _stride > 0.95:
			_stride = 0.0
			footstep.emit(global_position)


## Climbs small ledges and rubble, so ordinary walking never snags.
func _step_up(flat: Vector3, delta: float) -> void:
	var motion := flat * delta
	var probe := motion + flat.normalized() * 0.06
	if not test_move(global_transform, probe):
		return
	var up := global_transform.translated(Vector3(0, STEP_HEIGHT, 0))
	if test_move(global_transform, Vector3(0, STEP_HEIGHT, 0)) or test_move(up, probe):
		return
	var hit := KinematicCollision3D.new()
	if test_move(up.translated(probe), Vector3(0, -STEP_HEIGHT, 0), hit):
		if hit.get_normal().y > 0.6:
			var rise := STEP_HEIGHT + hit.get_travel().y
			if rise > 0.03:
				global_position.y += rise


func _land(speed: float) -> void:
	landed.emit(global_position, speed)
	if speed > HARD_LANDING:
		knock(Vector3(velocity.x * 0.5, 1.5, velocity.z * 0.5), clampf((speed - HARD_LANDING) * 0.35 + 0.9, 0.9, 3.2))


func _push_bodies(before: Vector3, _delta: float) -> void:
	_support = {}
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var other := c.get_collider()
		if c.get_normal().y > 0.6:
			_support[other] = c.get_position()
			continue
		if other is LooseBody and other != carried and absf(c.get_normal().y) < 0.5:
			var body := other as LooseBody
			var dir := -c.get_normal()
			dir.y = 0.0
			dir = dir.normalized()
			var drive := before.dot(dir)
			if drive <= 0.1:
				continue
			var give := clampf(70.0 / body.mass, 0.06, 0.9)
			var missing := drive * give - body.linear_velocity.dot(dir)
			if missing > 0.0:
				body.sleeping = false
				body.apply_impulse(dir * missing * body.mass * 0.5,
						Vector3(c.get_position().x, body.global_position.y, c.get_position().z) - body.global_position)


# --- Climbing -----------------------------------------------------------------------------------

func _try_ladder() -> bool:
	for l: Dictionary in ladders:
		var foot: Vector3 = l["foot"]
		var gap := Vector2(global_position.x - foot.x, global_position.z - foot.z).length()
		if gap < 1.0 and global_position.y < float(l["top"]) - 0.2 and global_position.y > foot.y - 0.5:
			drop()
			_ladder = l
			state = State.CLIMBING
			velocity = Vector3.ZERO
			return true
	return false


func _climb(delta: float) -> void:
	var foot: Vector3 = _ladder["foot"]
	var out: Vector3 = _ladder["out"]
	facing = -out
	global_position.x = lerpf(global_position.x, foot.x, 1.0 - exp(-12.0 * delta))
	global_position.z = lerpf(global_position.z, foot.z, 1.0 - exp(-12.0 * delta))
	_support = {}
	# Any direction climbs up, except pulling away from the ladder or crouching.
	var climb := 0.0
	if input.move.length() > 0.2:
		climb = -1.0 if input.climb_down else 1.0
	elif input.climb_down:
		climb = -1.0
	global_position.y += climb * 3.1 * delta
	if input.jump:
		# Step off through the gap onto whatever floor is level with the climber.
		var level := roundf((global_position.y - 0.2) / 3.0) * 3.0
		state = State.NORMAL
		if level > 1.0 and absf(global_position.y - level) < 1.3:
			_begin_hoist(Vector3(foot.x + -out.x * 1.35, level + 0.05, foot.z))
		else:
			velocity = out * 2.5
		return
	if global_position.y >= float(_ladder["top"]) - 0.05:
		_begin_hoist(Vector3(foot.x - out.x * 1.35, float(_ladder["top"]) + 0.05, foot.z))
	elif global_position.y <= foot.y:
		global_position.y = foot.y + 0.02
		state = State.NORMAL


## Pulls up onto a ledge in front, from furniture to a broken floor edge.
func _try_hoist() -> bool:
	var dir := input.move.normalized() if input.move.length() > 0.2 else facing
	var space := get_world_3d().direct_space_state
	var from := global_position + dir * 0.62 + Vector3(0, HOIST_REACH + 0.1, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, HOIST_REACH - 0.55, 0), collision_mask)
	q.hit_from_inside = true
	var hit := space.intersect_ray(q)
	if hit.is_empty() or hit["normal"].y < 0.75:
		return false
	var top: Vector3 = hit["position"]
	if top.y - global_position.y < 0.6:
		return false
	var target := top + dir * 0.05 + Vector3(0, 0.03, 0)
	var fit := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS * 0.85
	capsule.height = HEIGHT * 0.9
	fit.shape = capsule
	fit.transform = Transform3D(Basis(), target + Vector3(0, HEIGHT * 0.5 + 0.06, 0))
	fit.collision_mask = collision_mask
	if not space.intersect_shape(fit, 1).is_empty():
		return false
	# Head room above the start, so nobody is pulled through a ceiling.
	if test_move(global_transform, Vector3(0, maxf(0.0, target.y - global_position.y), 0)):
		return false
	facing = dir
	_begin_hoist(target)
	return true


func _begin_hoist(target: Vector3) -> void:
	state = State.HOISTING
	_hoist_from = global_position
	_hoist_to = target
	_hoist_t = 0.0
	velocity = Vector3.ZERO


func _hoist(delta: float) -> void:
	_hoist_t = minf(1.0, _hoist_t + delta / 0.42)
	var up := smoothstep(0.0, 0.65, _hoist_t)
	var over := smoothstep(0.45, 1.0, _hoist_t)
	global_position = Vector3(lerpf(_hoist_from.x, _hoist_to.x, over),
			lerpf(_hoist_from.y, _hoist_to.y, up), lerpf(_hoist_from.z, _hoist_to.z, over))
	if _hoist_t >= 1.0:
		state = State.NORMAL


# --- Tools --------------------------------------------------------------------------------------

func _swing(delta: float) -> void:
	if state == State.TUMBLING:
		_swing_clock = 0.0
		return
	if _swing_clock > 0.0:
		_swing_clock -= delta
		var d := Tuning.equipment("hammer")
		if not _swing_hit_done and _swing_clock <= float(d["swing_time"]) - float(d["hit_time"]):
			_swing_hit_done = true
			_strike(d)
		return
	if not input.use or _cooldown > 0.0 or state != State.NORMAL or is_instance_valid(carried):
		return
	_face_aim()
	if input.tool_id == "hammer":
		_swing_clock = Tuning.equipment("hammer")["swing_time"]
		_swing_hit_done = false
		swung.emit(global_position)
	elif use_tool.is_valid() and use_tool.call(self, input.tool_id):
		_cooldown = 0.45
		tool_used.emit(input.tool_id)


func swing_progress() -> float:
	return 1.0 - _swing_clock / float(Tuning.equipment("hammer")["swing_time"]) if _swing_clock > 0.0 else 0.0


func chest() -> Vector3:
	return global_position + Vector3(0, 0.8, 0)


func _face_aim() -> void:
	var to := input.aim_point - global_position
	to.y = 0.0
	if input.aim_valid and to.length() > 0.15:
		facing = to.normalized()


func in_reach(point: Vector3, tool_id: String) -> bool:
	return chest().distance_to(point) <= float(Tuning.equipment(tool_id)["reach"])


## The body the hammer would hit: what is pointed at if in reach, else whatever is in front.
func hammer_target() -> Dictionary:
	if input.aim_valid and is_instance_valid(input.aim_body) \
			and (input.aim_body is MemberBody or input.aim_body is LooseBody) \
			and in_reach(input.aim_point, "hammer"):
		return {"collider": input.aim_body, "position": input.aim_point, "normal": input.aim_normal}
	var space := get_world_3d().direct_space_state
	for height in [0.85, 0.35, 1.3]:
		var from := global_position + Vector3(0, height, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + facing * 1.5, Layers.MEMBER | Layers.LOOSE)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return hit
	return {}


func _strike(d: Dictionary) -> void:
	var hit := hammer_target()
	if hit.is_empty() or building == null:
		return
	var at: Vector3 = hit["position"]
	var body: Node3D = hit["collider"]
	hammer_hit.emit(body, at)
	if body is MemberBody:
		building.damage_member((body as MemberBody).member.id, d["damage"], at, facing * float(d["push"]))
	elif body is LooseBody:
		var loose := body as LooseBody
		building.damage_loose(loose, d["damage"], at,
				(facing + Vector3.UP * 0.25) * float(d["push"]) * minf(loose.mass, 60.0))


# --- Carrying -----------------------------------------------------------------------------------

func grab_candidate() -> LooseBody:
	if building == null:
		return null
	var best: LooseBody
	var best_score := 1e9
	for b in building.loose:
		if b is ClusterBody or b.mass > DRAG_LIMIT_KG:
			continue
		var to := b.global_position - chest()
		var reach := 1.25 + (0.35 if b.mass > LIFT_LIMIT_KG else 0.15)
		var flat := Vector3(to.x, 0, to.z)
		if flat.length() > reach or absf(to.y) > 1.1:
			continue
		var score := flat.length() - flat.normalized().dot(facing) * 0.7
		if b == input.aim_body:
			score -= 2.0
		if score < best_score:
			best_score = score
			best = b
	return best


func grab(body: LooseBody) -> void:
	carried = body
	body.sleeping = false
	body.add_collision_exception_with(self)
	add_collision_exception_with(body)


func drop() -> void:
	if is_instance_valid(carried):
		carried.remove_collision_exception_with(self)
		remove_collision_exception_with(carried)
	carried = null


func _carry(delta: float) -> void:
	if state == State.TUMBLING:
		return
	if carried != null and (not is_instance_valid(carried) or carried.building == null):
		carried = null
	if carried == null:
		if input.grab and state == State.NORMAL:
			var target := grab_candidate()
			if target != null:
				grab(target)
		return
	if input.grab:
		drop()
		return
	if input.throw or input.use:
		_face_aim()
		var body := carried
		var strength := clampf(30.0 / body.mass, 0.12, 1.0)
		drop()
		body.linear_velocity = velocity * 0.6 + (facing * 8.5 + Vector3.UP * 3.6) * strength
		body.angular_velocity = Vector3(facing.z, 0, -facing.x) * 4.0 * strength
		_cooldown = 0.35
		return
	var light := carried.mass <= LIFT_LIMIT_KG
	var half := 0.4
	if carried is PropBody:
		half = maxf((carried as PropBody).size.x, (carried as PropBody).size.z) * 0.5
	var hold := global_position + facing * (0.42 + half)
	var gap := hold - carried.global_position
	if light:
		gap.y = global_position.y + 1.0 - carried.global_position.y
		carried.linear_velocity = (gap * 13.0).limit_length(9.0) + velocity * 0.3
		carried.angular_velocity = carried.angular_velocity.lerp(_upright_spin(carried), 0.35)
	else:
		gap.y = 0.0
		var grip := clampf(190.0 / carried.mass, 0.35, 1.0)
		var want := (gap * 7.0).limit_length(3.6 * grip)
		carried.linear_velocity.x = lerpf(carried.linear_velocity.x, want.x, 1.0 - exp(-14.0 * delta))
		carried.linear_velocity.z = lerpf(carried.linear_velocity.z, want.z, 1.0 - exp(-14.0 * delta))
	carried.sleeping = false
	if (hold - carried.global_position).length() > 1.9:
		drop()


func _upright_spin(b: RigidBody3D) -> Vector3:
	return b.global_basis.y.cross(Vector3.UP) * 9.0


# --- Being flattened ----------------------------------------------------------------------------

func knock(impulse_velocity: Vector3, seconds: float) -> void:
	if state == State.TUMBLING:
		_tumbler.linear_velocity += impulse_velocity * 0.5
		return
	drop()
	state = State.TUMBLING
	_support = {}
	_tumble_total = seconds
	_tumble_left = seconds
	_shape.set_deferred("disabled", true)
	_tumbler = RigidBody3D.new()
	_tumbler.mass = 90.0
	_tumbler.collision_layer = Layers.WORKER
	_tumbler.collision_mask = Layers.GROUND | Layers.MEMBER | Layers.LOOSE | Layers.RUBBLE
	_tumbler.continuous_cd = true
	_tumbler.angular_damp = 1.2
	var cs := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.15
	cs.shape = capsule
	_tumbler.add_child(cs)
	_tumbler.position = global_position + Vector3(0, 0.75, 0)
	get_parent().add_child(_tumbler)
	_tumbler.linear_velocity = velocity * 0.5 + impulse_velocity
	_tumbler.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized() \
			* clampf(impulse_velocity.length(), 2.0, 9.0)
	visual.reparent(_tumbler)
	visual.transform = Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.z)), Vector3(0, -0.62, 0))
	knocked_down.emit(global_position)


func _tumble(delta: float) -> void:
	_tumble_left -= delta
	global_position = _tumbler.global_position - Vector3(0, 0.5, 0)
	velocity = Vector3.ZERO
	if _tumbler.global_position.y < -6.0:
		teleport(Site.spawn_point())
		return
	if _tumble_left > 0.0 or (_tumbler.linear_velocity.length() > 1.2 and _tumble_left > -4.0):
		return
	var spot := _free_spot(_tumbler.global_position - Vector3(0, 0.34, 0))
	_stop_tumbling()
	global_position = spot
	state = State.NORMAL


func _stop_tumbling() -> void:
	if not is_instance_valid(_tumbler):
		return
	visual.reparent(self)
	visual.transform = Transform3D.IDENTITY
	_tumbler.queue_free()
	_tumbler = null
	_shape.set_deferred("disabled", false)


## Somewhere to stand near `from`: upwards out of rubble first, then outside.
func _free_spot(from: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS * 0.9
	capsule.height = HEIGHT * 0.92
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.collision_mask = collision_mask
	q.exclude = [_tumbler.get_rid()]
	for ring in 5:
		for turn in (1 if ring == 0 else 8):
			var side := Vector3(cos(turn * TAU / 8.0), 0, sin(turn * TAU / 8.0)) * ring * 0.45
			for lift in [0.05, 0.3, 0.7, 1.2]:
				var spot: Vector3 = from + side + Vector3(0, lift, 0)
				q.transform = Transform3D(Basis(), spot + Vector3(0, HEIGHT * 0.5 + 0.04, 0))
				if space.intersect_shape(q, 1).is_empty():
					return spot
	return Site.spawn_point()

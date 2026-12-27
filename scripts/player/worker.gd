class_name Worker
extends CharacterBody3D
## A demolition contractor. Reliable character controller first, physics victim second.

signal footstep(at: Vector3)
signal landed(at: Vector3, speed: float)
signal swung(at: Vector3)
signal hammer_hit(target: Node3D, at: Vector3)
signal tool_used(tool_id: String)
signal knocked_down(at: Vector3)
signal threw(at: Vector3, strength: float)
signal grabbed(body: LooseBody)
signal got_up(at: Vector3)

enum State { NORMAL, CLIMBING, HOISTING, HANGING, TUMBLING, RISING }

const WALK_SPEED := 4.2
const RUN_SPEED := 6.8
const ACCELERATION := 30.0
const AIR_ACCELERATION := 10.0
const GRAVITY := 17.0
const JUMP_SPEED := 6.5
const RADIUS := 0.3
const HEIGHT := 1.4
const STEP_HEIGHT := 0.42
const HOIST_REACH := 2.15
## Up to here an object is carried in one hand, then in both, and beyond the lift limit it is dragged.
const ONE_HAND_KG := 25.0
const LIFT_LIMIT_KG := 95.0
const DRAG_LIMIT_KG := 520.0
## What one helping colleague adds to both limits.
const HELP_FACTOR := 1.6
const HARD_LANDING := 9.2
const HANG_DEPTH := 1.62
const RISE_SECONDS := 0.6
## The crew comes in different sizes, and floors can tell.
const BUILD_KG := [88.0, 122.0, 74.0, 98.0]

var team: int = 0
var index: int = 0
var input := WorkerInput.new()
var state: State = State.NORMAL
var facing := Vector3.BACK
var carried: LooseBody
## Object somebody else carries and this worker holds the other end of.
var helping: LooseBody
## Elevator car the worker stands in, set by the car.
var lift: Elevator
## 0 at ease .. 1 terrified. Fed by the world from what the structure nearby is doing.
var fear: float = 0.0
var cheer: float = 0.0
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
var _tumbler: Ragdoll
var _rise: float = 0.0
var _hoist_arc: float = 0.0
var _hold_yaw: float = 0.0
var _charge: float = -1.0
var _was_down: bool = false
var _was_use: bool = false
var _no_ladder: float = 0.0
var _hang_dir := Vector3.ZERO
var _hang_top: float = 0.0
var _slip: float = 0.0
var _tumble_left: float = 0.0
var _tumble_total: float = 0.0
var _home := Vector3.ZERO


func _ready() -> void:
	_home = position
	collision_layer = Layers.WORKER
	collision_mask = Layers.SOLID | Layers.RUBBLE
	# Elevator cars move their riders directly.
	platform_floor_layers = 0xFFFFFFFF & ~Layers.LIFT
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
	var extra := 0.0
	if is_instance_valid(carried) and carried.mass <= lift_limit(carried):
		extra = carried.mass / (1.0 + carried.helpers.size())
	return BUILD_KG[index % BUILD_KG.size()] + extra


func ground_contact() -> Dictionary:
	return _support


func is_down() -> bool:
	return state == State.TUMBLING


func is_carrying() -> bool:
	return is_instance_valid(carried) or is_instance_valid(helping)


## How far a throw is wound up, 0..1, or -1 when nobody is about to throw.
func throw_charge() -> float:
	return _charge


func rise_left() -> float:
	return _rise / RISE_SECONDS if state == State.RISING else 0.0


func ragdoll() -> Ragdoll:
	return _tumbler if is_instance_valid(_tumbler) else null


static func lift_limit(b: LooseBody) -> float:
	return LIFT_LIMIT_KG * (1.0 + b.helpers.size() * HELP_FACTOR)


static func drag_limit(b: LooseBody) -> float:
	return DRAG_LIMIT_KG * (1.0 + b.helpers.size() * HELP_FACTOR)


## Current world position of the body, also while tumbling.
func body_position() -> Vector3:
	return _tumbler.torso.global_position - Vector3(0, 0.4, 0) if is_instance_valid(_tumbler) else global_position


func teleport(to: Vector3) -> void:
	_stop_tumbling()
	drop()
	state = State.NORMAL
	velocity = Vector3.ZERO
	_charge = -1.0
	lift = null
	global_position = to
	_home = to


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_no_ladder = maxf(0.0, _no_ladder - delta)
	cheer = maxf(0.0, cheer - delta)
	match state:
		State.NORMAL:
			_walk(delta)
		State.CLIMBING:
			_climb(delta)
		State.HOISTING:
			_hoist(delta)
		State.HANGING:
			_hang(delta)
		State.TUMBLING:
			_tumble(delta)
		State.RISING:
			_rise -= delta
			if _rise <= 0.0:
				state = State.NORMAL
	_swing(delta)
	_carry(delta)
	if state != State.TUMBLING and global_position.y < -4.0:
		teleport(Site.spawn_point())
	visual.animate(self, delta)
	_was_down = input.climb_down
	_was_use = input.use
	input.clear_presses()


# --- Moving -------------------------------------------------------------------------------------

func _walk(delta: float) -> void:
	var burden := 1.0
	if is_instance_valid(carried):
		burden = clampf(1.0 - carried.mass / (drag_limit(carried) * 1.15), 0.32, 1.0)
	var top := (RUN_SPEED if input.run else WALK_SPEED) * burden
	var want := input.move * top
	if is_instance_valid(helping):
		var gap := helping.helper_spot(self) - global_position
		gap.y = 0.0
		want = (gap * 6.0).limit_length(RUN_SPEED * 1.2)
	var flat := Vector3(velocity.x, 0, velocity.z)
	var grounded := is_on_floor()
	flat = flat.move_toward(want, (ACCELERATION if grounded else AIR_ACCELERATION) * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	var towed := is_instance_valid(carried) and carried.mass > lift_limit(carried)
	if is_instance_valid(helping) or towed:
		# Whoever drags or lends a hand keeps looking at the object and walks around it.
		var look := (carried if towed else helping).global_position - global_position
		facing = Vector3(look.x, 0, look.z).normalized() if Vector2(look.x, look.z).length() > 0.1 else facing
	elif input.move.length() > 0.1 and _swing_clock <= 0.0 and _charge < 0.0:
		var yaw := lerp_angle(atan2(facing.x, facing.z), atan2(input.move.x, input.move.z), 1.0 - exp(-lerpf(4.0, 14.0, burden * burden) * delta))
		facing = Vector3(sin(yaw), 0.0, cos(yaw))
	if grounded:
		_coyote = 0.12
	else:
		_coyote -= delta
		velocity.y -= GRAVITY * delta
	if is_instance_valid(lift) and lift.accepts(self):
		if input.jump:
			lift.step(1)
			input.jump = false
		elif input.climb_down and not _was_down:
			lift.step(-1)
	elif input.climb_down and grounded and not is_carrying() and _try_lower():
		return
	if input.jump:
		if _try_ladder() or (not is_carrying() and _try_hoist()):
			return
		if _coyote > 0.0:
			velocity.y = JUMP_SPEED
			_coyote = 0.0
	elif not grounded and not is_carrying() and velocity.y < 1.5 and input.move.length() > 0.5 and _try_hoist():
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
	if speed > 3.0:
		for s: Variant in _support:
			if s is MemberBody and building != null:
				building.jolt((s as MemberBody).member, weight_kg() * speed * 0.02)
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
			var give := clampf(110.0 / body.mass, 0.05, 0.9)
			var missing := drive * give - body.linear_velocity.dot(dir)
			if missing > 0.0:
				body.sleeping = false
				body.apply_impulse(dir * missing * body.mass * 0.5,
						Vector3(c.get_position().x, body.global_position.y, c.get_position().z) - body.global_position)


# --- Climbing -----------------------------------------------------------------------------------

func _try_ladder() -> bool:
	if _no_ladder > 0.0:
		return false
	for l: Dictionary in ladders:
		if can_climb(l):
			drop()
			_ladder = l
			state = State.CLIMBING
			velocity = Vector3.ZERO
			return true
	return false


func can_climb(l: Dictionary) -> bool:
	var foot: Vector3 = l["foot"]
	var gap := Vector2(global_position.x - foot.x, global_position.z - foot.z).length()
	return gap < 1.1 and global_position.y < float(l["top"]) - 0.2 and global_position.y > foot.y - 0.5 \
			and _holds(l, global_position.y)


## Drainpipes come in sections that can be knocked off the wall.
func _holds(l: Dictionary, y: float) -> bool:
	if not l.has("sections"):
		return true
	var ids: PackedInt32Array = l["sections"]
	var i := clampi(int((y + 0.9) / float(l["step"])), 0, ids.size() - 1)
	return building != null and building.graph.members[ids[i]].is_intact()


func _climb(delta: float) -> void:
	var foot: Vector3 = _ladder["foot"]
	var out: Vector3 = _ladder["out"]
	var pipe := _ladder.has("sections")
	if not _holds(_ladder, global_position.y):
		# The pipe has come off the wall, with the climber on it.
		state = State.NORMAL
		velocity = out * 2.0
		return
	facing = -out
	global_position.x = lerpf(global_position.x, foot.x, 1.0 - exp(-12.0 * delta))
	global_position.z = lerpf(global_position.z, foot.z, 1.0 - exp(-12.0 * delta))
	_support = {}
	var aside := input.move - out * input.move.dot(out)
	# Any direction climbs up, except along the wall from a pipe, or while pressing down.
	var climb := 0.0
	if input.climb_down:
		climb = -1.0
	elif input.move.length() > 0.2 and not (pipe and aside.length() > 0.8):
		climb = 1.0
	global_position.y += climb * (3.4 if pipe else 4.4) * (1.35 if climb < 0.0 else 1.0) * delta
	velocity = Vector3(0, climb, 0)
	if input.jump:
		var step := float(_ladder["step"])
		state = State.NORMAL
		_no_ladder = 0.5
		if pipe:
			# Leap along the wall towards a window or balcony, or simply let go.
			velocity = aside.normalized() * 4.6 + Vector3.UP * 5.2 if aside.length() > 0.3 else out * 2.5
			return
		# Step off through the gap onto whatever floor is level with the climber.
		var level := roundf((global_position.y - 0.2) / step) * step
		if level > 1.0 and absf(global_position.y - level) < 1.6:
			_begin_hoist(Vector3(foot.x + -out.x * 1.35, level + 0.05, foot.z))
		else:
			velocity = out * 2.5
		return
	if global_position.y >= float(_ladder["top"]) - 0.05:
		var over := 2.5 if pipe else 1.35
		_begin_hoist(Vector3(foot.x, float(_ladder["top"]) + 0.05, foot.z) - out * over, 1.2 if pipe else 0.0)
	elif global_position.y <= foot.y:
		global_position.y = foot.y + 0.02
		state = State.NORMAL


## Climbing down over an edge: turn round and hang from it.
func _try_lower() -> bool:
	if input.move.length() < 0.3:
		return false
	var dir := input.move.normalized()
	var space := get_world_3d().direct_space_state
	var ahead := global_position + dir * 0.55
	var q := PhysicsRayQueryParameters3D.create(ahead + Vector3(0, 0.4, 0), ahead - Vector3(0, 2.4, 0), Layers.SOLID)
	if not space.intersect_ray(q).is_empty():
		return false
	var at := global_position + dir * 0.72
	var body := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS * 0.8
	capsule.height = HEIGHT * 0.9
	body.shape = capsule
	body.transform = Transform3D(Basis(), at + Vector3(0, HEIGHT * 0.5 - HANG_DEPTH, 0))
	body.collision_mask = Layers.SOLID
	if not space.intersect_shape(body, 1).is_empty():
		return false
	_start_hanging(-dir, global_position.y, at)
	return true


func _start_hanging(towards: Vector3, top: float, at: Vector3) -> void:
	state = State.HANGING
	velocity = Vector3.ZERO
	_hang_dir = towards
	_hang_top = top
	_slip = 0.35
	facing = towards
	global_position = Vector3(at.x, top - HANG_DEPTH, at.z)
	_support = {}


func _hang(delta: float) -> void:
	_slip = maxf(0.0, _slip - delta)
	facing = _hang_dir
	var along := Vector3(_hang_dir.z, 0, -_hang_dir.x)
	var step := along * input.move.dot(along) * 1.5 * delta
	velocity = step / maxf(delta, 0.0001)
	var next := global_position + step
	if not _ledge_at(next):
		if not _ledge_at(global_position):
			state = State.NORMAL  # The ledge itself has gone.
			return
	elif not test_move(global_transform, step):
		global_position = next
	if input.jump or input.move.dot(_hang_dir) > 0.75 and _slip <= 0.0:
		var target := Vector3(global_position.x, _hang_top + 0.04, global_position.z) + _hang_dir * 0.85
		if _room_at(target):
			_begin_hoist(target)
		elif input.jump:
			state = State.NORMAL
			velocity = -_hang_dir * 3.0 + Vector3.UP * 4.0
	elif input.climb_down and not _was_down and _slip <= 0.0:
		state = State.NORMAL


func _ledge_at(p: Vector3) -> bool:
	var from := Vector3(p.x, _hang_top + 0.3, p.z) + _hang_dir * 0.62
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 0.6, 0), Layers.SOLID)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _room_at(p: Vector3) -> bool:
	var fit := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS * 0.85
	capsule.height = HEIGHT * 0.9
	fit.shape = capsule
	fit.transform = Transform3D(Basis(), p + Vector3(0, HEIGHT * 0.5 + 0.06, 0))
	fit.collision_mask = Layers.SOLID | Layers.RUBBLE
	fit.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(fit, 1).is_empty()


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
	if not _room_at(target):
		# No room to stand, but enough of an edge to hang from.
		if top.y - global_position.y > 1.3 and not is_on_floor() and _no_ladder <= 0.0:
			_start_hanging(dir, top.y, global_position)
			_no_ladder = 0.6
			return true
		return false
	# Head room above the start, so nobody is pulled through a ceiling.
	if test_move(global_transform, Vector3(0, maxf(0.0, target.y - global_position.y), 0)):
		return false
	facing = dir
	_begin_hoist(target)
	return true


func _begin_hoist(target: Vector3, arc := 0.0) -> void:
	state = State.HOISTING
	_hoist_from = global_position
	_hoist_to = target
	_hoist_arc = arc
	_hoist_t = 0.0
	velocity = Vector3.ZERO


func _hoist(delta: float) -> void:
	_hoist_t = minf(1.0, _hoist_t + delta / (0.46 + _hoist_arc * 0.35))
	var up := smoothstep(0.0, 0.62, _hoist_t)
	var over := smoothstep(0.42, 1.0, _hoist_t)
	global_position = Vector3(lerpf(_hoist_from.x, _hoist_to.x, over),
			lerpf(_hoist_from.y, _hoist_to.y, up) + sin(over * PI) * _hoist_arc + (up - over) * _hoist_arc * 0.6,
			lerpf(_hoist_from.z, _hoist_to.z, over))
	if _hoist_t >= 1.0:
		global_position = _hoist_to
		state = State.NORMAL


func hoist_progress() -> float:
	return _hoist_t if state == State.HOISTING else 0.0


# --- Tools --------------------------------------------------------------------------------------

func _swing(delta: float) -> void:
	if state == State.TUMBLING or state == State.RISING:
		_swing_clock = 0.0
		return
	if _swing_clock > 0.0:
		_swing_clock -= delta
		var d := Tuning.equipment("hammer")
		if not _swing_hit_done and _swing_clock <= float(d["swing_time"]) - float(d["hit_time"]):
			_swing_hit_done = true
			_strike(d)
		return
	if not input.use or _cooldown > 0.0 or state != State.NORMAL or is_carrying():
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
				(facing + Vector3.UP * 0.25) * float(d["push"]) * minf(loose.mass, 130.0))


# --- Carrying -----------------------------------------------------------------------------------

## The movable object nearest to hand, preferring what is pointed at and what is in front.
func grab_candidate() -> LooseBody:
	if building == null:
		return null
	var best: LooseBody
	var best_score := 1e9
	for b in building.loose:
		if b is ClusterBody or b.freeze or b.global_position.distance_squared_to(global_position) > 25.0:
			continue
		if b.mass > DRAG_LIMIT_KG * (1.0 + HELP_FACTOR):
			continue
		var near := _nearest_point(b, chest())
		var to := near - chest()
		var flat := Vector3(to.x, 0, to.z)
		if flat.length() > 0.95 or absf(to.y) > 0.95:
			continue
		var centre := b.global_position - global_position
		centre.y = 0.0
		var score := flat.length() - centre.normalized().dot(facing) * 0.7 + (0.25 if b is RubbleBody else 0.0)
		if b == input.aim_body:
			score -= 2.0
		if score < best_score:
			best_score = score
			best = b
	return best


static func _half_size(b: LooseBody) -> Vector3:
	return (b as PropBody).size * 0.5 if b is PropBody else Vector3.ONE * 0.45


static func _nearest_point(b: LooseBody, p: Vector3) -> Vector3:
	var half := _half_size(b)
	return b.global_transform * (b.global_transform.affine_inverse() * p).clamp(-half, half)


## How far a body reaches from its centre in a world direction.
static func reach_of(b: LooseBody, dir: Vector3) -> float:
	var half := _half_size(b)
	var local := b.global_basis.inverse() * dir
	return absf(local.x) * half.x + absf(local.y) * half.y + absf(local.z) * half.z


func grab(body: LooseBody) -> void:
	body.sleeping = false
	body.add_collision_exception_with(self)
	add_collision_exception_with(body)
	if is_instance_valid(body.carrier) and body.carrier != self:
		helping = body
		body.helpers.append(self)
	else:
		carried = body
		body.carrier = self
		_hold_yaw = angle_difference(atan2(facing.x, facing.z), body.global_rotation.y)
	grabbed.emit(body)


func drop() -> void:
	_charge = -1.0
	for b: Variant in [carried, helping]:
		if is_instance_valid(b):
			(b as LooseBody).remove_collision_exception_with(self)
			remove_collision_exception_with(b)
	if is_instance_valid(carried):
		carried.carrier = null
	if is_instance_valid(helping):
		helping.helpers.erase(self)
	carried = null
	helping = null


## Velocity a throw would give the carried object right now.
func throw_velocity(charge: float) -> Vector3:
	var strength := clampf(70.0 * (1.0 + carried.helpers.size()) / carried.mass, 0.1, 1.0)
	return velocity * 0.6 + (facing * 9.0 + Vector3.UP * 4.4) * strength * lerpf(0.45, 1.35, charge)


func _throw(charge: float) -> void:
	_face_aim()
	var body := carried
	var v := throw_velocity(charge)
	for h: Worker in body.helpers.duplicate():
		h.drop()
	drop()
	body.linear_velocity = v
	body.angular_velocity = Vector3(facing.z, 0, -facing.x) * v.length() * 0.35
	body.thrown_by = self
	_cooldown = 0.35
	threw.emit(global_position, charge)


func _carry(delta: float) -> void:
	if state == State.TUMBLING:
		return
	if helping != null and (not is_instance_valid(helping) or helping.building == null or not is_instance_valid(helping.carrier)
			or helping.global_position.distance_to(global_position) > 5.0 or input.grab):
		drop()
		return
	if carried != null and (not is_instance_valid(carried) or carried.building == null or carried.freeze):
		drop()
	if carried == null:
		if input.grab and state == State.NORMAL and helping == null:
			var target := grab_candidate()
			if target != null and (is_instance_valid(target.carrier) or target.mass <= DRAG_LIMIT_KG * (1.0 + HELP_FACTOR)):
				grab(target)
		return
	if input.grab:
		drop()
		return
	# Hold the button to wind up, let go to throw. The right button tosses straight away.
	if input.throw:
		_throw(0.3)
		return
	if input.use:
		_charge = minf(1.0, maxf(_charge, 0.0) + delta / 0.85)
		_face_aim()
	elif _charge >= 0.0:
		_throw(_charge)
		return
	var ahead := reach_of(carried, facing)
	var hold := global_position + facing * (0.36 + ahead)
	var gap := hold - carried.global_position
	var liftable := carried.mass <= lift_limit(carried)
	if liftable:
		var clear := 0.75 if carried.mass <= ONE_HAND_KG else 0.32
		gap.y = global_position.y + clear + reach_of(carried, Vector3.UP) - carried.global_position.y
		carried.linear_velocity = (gap * 12.0).limit_length(9.0) + velocity * 0.4
		var yaw := angle_difference(carried.global_rotation.y, atan2(facing.x, facing.z) + _hold_yaw)
		var spin := _upright_spin(carried)
		spin.y = clampf(yaw * 9.0, -6.0, 6.0)
		carried.angular_velocity = carried.angular_velocity.lerp(spin, 0.35)
	else:
		gap.y = 0.0
		var grip := clampf(drag_limit(carried) * 0.6 / carried.mass, 0.12, 1.0)
		var want := (gap * 7.0).limit_length(3.6 * grip)
		carried.linear_velocity.x = lerpf(carried.linear_velocity.x, want.x, 1.0 - exp(-14.0 * delta))
		carried.linear_velocity.z = lerpf(carried.linear_velocity.z, want.z, 1.0 - exp(-14.0 * delta))
	carried.sleeping = false
	if Vector2(gap.x, gap.z).length() > 2.2 or absf(gap.y) > 2.4:
		drop()


func _upright_spin(b: RigidBody3D) -> Vector3:
	return b.global_basis.y.cross(Vector3.UP) * 9.0


# --- Being flattened ----------------------------------------------------------------------------

func knock(impulse_velocity: Vector3, seconds: float) -> void:
	if state == State.TUMBLING:
		_tumbler.shove(impulse_velocity * 0.5)
		return
	drop()
	state = State.TUMBLING
	_support = {}
	lift = null
	_tumble_total = seconds
	_tumble_left = seconds
	_shape.set_deferred("disabled", true)
	_tumbler = Ragdoll.new()
	_tumbler.setup(BUILD_KG[index % BUILD_KG.size()])
	get_parent().add_child(_tumbler)
	_tumbler.launch(Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.z)), global_position),
			velocity * 0.5 + impulse_velocity)
	knocked_down.emit(global_position)


func _tumble(delta: float) -> void:
	_tumble_left -= delta
	var at := _tumbler.torso.global_position
	global_position = at - Vector3(0, 0.5, 0)
	velocity = Vector3.ZERO
	if at.y < -6.0:
		teleport(Site.spawn_point())
		return
	if _tumble_left > 0.0 or (_tumbler.torso.linear_velocity.length() > 1.2 and _tumble_left > -4.0):
		return
	var spot := _free_spot(at - Vector3(0, 0.25, 0))
	var heading := _tumbler.torso.global_basis.z
	_stop_tumbling()
	if Vector2(heading.x, heading.z).length() > 0.2:
		facing = Vector3(heading.x, 0, heading.z).normalized()
	global_position = spot
	state = State.RISING
	_rise = RISE_SECONDS
	got_up.emit(spot)


func _stop_tumbling() -> void:
	if not is_instance_valid(_tumbler):
		return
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
	q.collision_mask = Layers.SOLID | Layers.RUBBLE
	for ring in 5:
		for turn in (1 if ring == 0 else 8):
			var side := Vector3(cos(turn * TAU / 8.0), 0, sin(turn * TAU / 8.0)) * ring * 0.45
			for up in [0.05, 0.3, 0.7, 1.2]:
				var spot: Vector3 = from + side + Vector3(0, up, 0)
				q.transform = Transform3D(Basis(), spot + Vector3(0, HEIGHT * 0.5 + 0.04, 0))
				if space.intersect_shape(q, 1).is_empty():
					return spot
	return Site.spawn_point()

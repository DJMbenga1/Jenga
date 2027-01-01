class_name Worker
extends CharacterBody3D
## A demolition contractor. Reliable character controller first, physics victim second.

signal footstep(at: Vector3)
signal landed(at: Vector3, speed: float)
signal engine_started(tool_id: String)
signal engine_stopped(at: Vector3)
signal engine_coughed(at: Vector3)
## Thrown off by a running motor, which carries on without its operator.
signal lost_tool(tool_id: String, at: Vector3, dir: Vector3)
signal slipped(at: Vector3)
signal tool_used(tool_id: String)
signal knocked_down(at: Vector3)
signal threw(at: Vector3, strength: float)
signal grabbed(body: LooseBody)
signal got_up(at: Vector3)
## `fresh` is the tool just taken out of the long box, or "".
signal kit_changed(fresh: String)
## Picked up a colleague. Neither of them asked.
signal seized(at: Vector3)

enum State { NORMAL, CLIMBING, HOISTING, HANGING, TUMBLING, RISING, OPERATING, RIDING }
enum Gesture { NONE, SIGN, WIND, SHOVE, BLOCK, HAMMER }

const WALK_SPEED := 4.2
const RUN_SPEED := 6.8
const SLIP_SPEED := 5.0
## Faster than this, running into somebody or something is on purpose.
const BARGE_SPEED := 5.4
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
const RISE_SECONDS := 0.75
## How far those who only watch stay away from the building.
const KEEP_OFF := 1.5
## Presses of the jump button that get somebody out of a colleague's hands.
const WRIGGLES := 4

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
## Ladders and harness lines of the companies.
var routes: TeamRoutes
## Called with (worker, tool id). Decides whether equipment is available and applies its effect.
var use_tool: Callable
var visual: WorkerVisual
## Played by whoever sits at this computer.
var controlled: bool = false
## Played by somebody, here or at another computer, and the name they gave.
var played: bool = false
var called: String = ""
## Their company is not on duty: they may walk about outside, but not touch anything or go in.
var visitor: bool = false
## Another computer decides what becomes of this worker. This one shows it.
var remote: bool = false
## What it says: whether they stand on something, and what they have in hand.
var stands: bool = false
var shown_tool: String = ""
## The colleague in this worker's hands, and whose hands this one is in.
var held: Worker
var held_by: Worker
## Body, skin and hair. The crew comes in different sizes, and floors can tell.
var look: WorkerLook
## The trade this worker has this round: a role of equipment.json.
var role: String = ""
## What this worker carries out of the boxes, besides the kit of their trade.
var pockets: Array[String] = [Tuning.shared_tools()[0]]
## Motor tool that is running, and where it is pointing.
var engine: String = ""
var engine_dir := Vector3.BACK
## Something pulling on this worker right now, in m/s. Set anew every tick by whatever pulls.
var tug := Vector3.ZERO
## Tools that are theirs, but that somebody else has walked off with.
var mislaid: Array[String] = []
## What the hands are doing when they hold no tool. Only protesters have the time for it.
var gesture: Gesture = Gesture.NONE
## The machine this worker drives (crane, forklift, drill tractor), and for how many seconds.
var machine: Node3D
var operating_for: float = 0.0

var _shape: CollisionShape3D
## Seconds in which the feet are only trying to keep up.
var _stagger: float = 0.0
var _support: Dictionary = {}
var _coyote: float = 0.0
var _fall_speed: float = 0.0
var _stride: float = 0.0
var _engine_time: float = 0.0
var _engine_tick: float = 0.0
var _engine_clicks: float = 0.0
var _engine_drag := Vector3.ZERO
var _was_using: bool = false
var _cooldown: float = 0.0
var _hoist_from := Vector3.ZERO
var _hoist_to := Vector3.ZERO
var _hoist_t: float = 0.0
var _ladder: Dictionary = {}
var _line: Dictionary = {}
var _ride: float = 0.0
var _ride_way: float = 1.0
var _tumbler: Ragdoll
var _slips: int = 0
var _rise: float = 0.0
var _hoist_arc: float = 0.0
var _hold_yaw: float = 0.0
var _charge: float = -1.0
var _was_down: bool = false
var _no_ladder: float = 0.0
## The component a running tool last bit into. It carries on with that one when it has made its own hole.
var _biting: MemberBody
var _hang_dir := Vector3.ZERO
var _hang_top: float = 0.0
var _slip: float = 0.0
var _tumble_left: float = 0.0
var _tumble_total: float = 0.0
var _home := Vector3.ZERO
## Seconds in which even gasoline does not get this worker off their feet, so that they can walk out of it.
var _footing: float = 0.0
var _wriggles: int = 0


func _ready() -> void:
	_home = position
	collision_layer = Layers.WORKER
	collision_mask = Layers.SOLID | Layers.RUBBLE | Layers.PICKET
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
	if look == null:
		look = WorkerLook.roster(team * 8 + index, 1)[0]
	visual.setup(team, index, look)
	add_child(visual)


func set_role(id: String) -> void:
	if role != id:
		stop_engine()
		role = id
		# What came out of the box of the old trade stays with the old trade.
		pockets.assign(pockets.filter(func(t: String) -> bool: return Tuning.may_carry(id, t)))
		kit_changed.emit("")


## Everything this worker can use, in the order of the number keys.
func tools() -> Array:
	return (Tuning.role_tools(role) + pockets).filter(func(id: String) -> bool: return not id in mislaid)


func has_tool(id: String) -> bool:
	return not id in mislaid and (id in pockets or id in Tuning.role_tools(role))


func drives() -> bool:
	return Tuning.may_drive(role)


## Somebody has taken it out of their hands.
func mislay(id: String) -> void:
	if engine == id:
		stop_engine()
	if not id in mislaid:
		mislaid.append(id)
	kit_changed.emit("")


func get_back(id: String) -> void:
	mislaid.erase(id)
	kit_changed.emit(id)


## What a new company tool would replace: the one in hand, or else the one carried longest. "" if there is room.
func pocket_for(_id: String) -> String:
	if pockets.size() < int(Tuning.file("equipment")["pockets"]):
		return ""
	return input.tool_id if input.tool_id in pockets else pockets[0]


func pocket(id: String) -> void:
	if id in mislaid:
		get_back(id)  # A new one.
		return
	if has_tool(id) or not Tuning.may_carry(role, id):
		return
	var out := pocket_for(id)
	if engine != "" and engine == out:
		stop_engine()
	pockets.erase(out)
	pockets.append(id)
	kit_changed.emit(id)


func weight_kg() -> float:
	var extra := 0.0
	if is_instance_valid(carried) and carried.mass <= lift_limit(carried):
		extra = carried.mass / (1.0 + carried.helpers.size())
	return look.kg() + extra


func ground_contact() -> Dictionary:
	return _support


func is_down() -> bool:
	return state == State.TUMBLING


func is_carrying() -> bool:
	return is_instance_valid(carried) or is_instance_valid(helping) or is_instance_valid(held)


## Whether the legs do what they are for.
func on_ground() -> bool:
	return stands if remote else is_on_floor()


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
	return _tumbler.center() - Vector3(0, 0.4, 0) if is_instance_valid(_tumbler) else global_position


func teleport(to: Vector3) -> void:
	if is_instance_valid(held_by):
		held_by.let_go()
	_stop_tumbling()
	drop()
	stop_engine()
	if state == State.OPERATING and is_instance_valid(machine):
		machine.leave(self)
	state = State.NORMAL
	velocity = Vector3.ZERO
	_charge = -1.0
	lift = null
	_slip_away()
	global_position = to
	_home = to


## A body that is somewhere else all of a sudden counts as very fast, and would send whatever it touched after itself.
## So for two ticks there is nothing to touch.
func _slip_away() -> void:
	if not is_inside_tree():
		return
	_slips += 1
	var mine := _slips
	collision_layer = 0
	# Whoever is taken out of the world meanwhile has nothing more to wait for.
	var tree := get_tree()
	for k in 3:
		await tree.physics_frame
		if not is_inside_tree():
			break
	if mine == _slips:
		_slips = 0
		collision_layer = _own_layer()


func _own_layer() -> int:
	return Layers.WORKER


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_no_ladder = maxf(0.0, _no_ladder - delta)
	_footing = maxf(0.0, _footing - delta)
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
		State.RIDING:
			_ride_line(delta)
		State.TUMBLING:
			_tumble(delta)
		State.RISING:
			_rise -= delta
			if _rise <= 0.0:
				state = State.NORMAL
				_footing = 1.5
		State.OPERATING:
			_operate(delta)
	_use(delta)
	_carry(delta)
	if state != State.TUMBLING and global_position.y < -4.0:
		teleport(Site.spawn_point())
	visual.animate(self, delta)
	tug = Vector3.ZERO
	_was_down = input.climb_down
	_was_using = input.use
	input.clear_presses()


# --- Moving -------------------------------------------------------------------------------------

## Speed and direction for this tick. Returns whether they stood on something.
func _steer(delta: float) -> bool:
	var burden := 1.0
	if is_instance_valid(held):
		burden = 0.7
	elif is_instance_valid(carried):
		burden = clampf(1.0 - carried.mass / (drag_limit(carried) * 1.15), 0.32, 1.0)
	var top := (RUN_SPEED if input.run else WALK_SPEED) * burden
	var want := input.move * top
	if engine != "":
		want = input.move * WALK_SPEED * 0.62 + _engine_drag
	want += tug
	if is_instance_valid(helping):
		var gap := helping.helper_spot(self) - global_position
		gap.y = 0.0
		want = (gap * 6.0).limit_length(RUN_SPEED * 1.2)
	var flat := Vector3(velocity.x, 0, velocity.z)
	var grounded := is_on_floor()
	var grip := ACCELERATION if grounded else AIR_ACCELERATION
	if _stagger > 0.0:
		_stagger -= delta
		want = Vector3.ZERO
		grip = 11.0
	flat = flat.move_toward(want, grip * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	var towed := is_instance_valid(carried) and carried.mass > lift_limit(carried)
	if is_instance_valid(helping) or towed:
		# Whoever drags or lends a hand keeps looking at the object and walks around it.
		var look := (carried if towed else helping).global_position - global_position
		facing = Vector3(look.x, 0, look.z).normalized() if Vector2(look.x, look.z).length() > 0.1 else facing
	elif input.move.length() > 0.1 and engine == "" and _charge < 0.0:
		var yaw := lerp_angle(atan2(facing.x, facing.z), atan2(input.move.x, input.move.z), 1.0 - exp(-lerpf(4.0, 14.0, burden * burden) * delta))
		facing = Vector3(sin(yaw), 0.0, cos(yaw))
	if grounded:
		_coyote = 0.12
	else:
		_coyote -= delta
		velocity.y -= GRAVITY * delta
	return grounded


func _walk(delta: float) -> void:
	var grounded := _steer(delta)
	var flat := Vector3(velocity.x, 0, velocity.z)
	if is_instance_valid(lift) and lift.accepts(self) and not visitor:
		if input.jump:
			lift.step(1)
			input.jump = false
		elif input.climb_down and not _was_down:
			lift.step(-1)
	elif input.climb_down and grounded and not is_carrying() and not visitor and _try_lower():
		return
	# Walking into a ladder is enough. Nobody has to know a key for it.
	if (controlled or played) and grounded and engine == "" and input.move.length() > 0.5 and not is_carrying() and _walks_into_ladder():
		return
	if input.jump:
		if _try_line() or _try_ladder() or (not is_carrying() and _try_hoist()):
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
	var from := global_position
	move_and_slide()
	_keep_out(from)
	_push_bodies(before, delta)
	if is_on_floor() and not grounded:
		_land(_fall_speed)
	if is_on_floor():
		_stride += flat.length() * delta
		if _stride > 0.95:
			_stride = 0.0
			footstep.emit(global_position)


## Those who only watch walk along the edge of the danger zone, not into it. Whoever is in there may leave.
func _keep_out(from: Vector3) -> void:
	if not visitor or not _off_limits(global_position) or _off_limits(from):
		return
	var r := building.blueprint.footprint.grow(KEEP_OFF)
	var p := global_position
	var gaps := [p.x - r.position.x, r.end.x - p.x, p.z - r.position.y, r.end.y - p.z]
	match gaps.find(gaps.min()):
		0:
			global_position.x = r.position.x
		1:
			global_position.x = r.end.x
		2:
			global_position.z = r.position.y
		3:
			global_position.z = r.end.y


func _off_limits(p: Vector3) -> bool:
	return building != null and building.blueprint.footprint.grow(KEEP_OFF).has_point(Vector2(p.x, p.z))


## Walking worked out ahead of the host, for the player at this computer. The same steps as _walk(), without anything
## that changes the world or that only the host can know. WorldMirror corrects the rest.
func predict(delta: float) -> void:
	if engine != "":
		_engine_drag = _pull_of(engine, _engine_time, engine_heat())
	var grounded := _steer(delta)
	if input.jump and _coyote > 0.0 and not is_instance_valid(lift) and line_near().is_empty() \
			and (visitor or not ladders.any(can_climb)):
		velocity.y = JUMP_SPEED
		_coyote = 0.0
	var flat := Vector3(velocity.x, 0, velocity.z)
	if grounded and flat.length() > 0.2:
		_step_up(flat, delta)
	var from := global_position
	move_and_slide()
	_keep_out(from)
	stands = is_on_floor()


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
	for s: Variant in _support:
		if s is AirCushion and speed > 2.0:
			(s as AirCushion).absorb(global_position, weight_kg() * speed * speed * 0.0005, Vector3.DOWN * speed)
			velocity.y = minf(speed * float(Tuning.equipment("cushion")["bounce"]) + (3.5 if input.jump_held else 0.0), 13.0)
			return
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
		if other is RubbleBody and (other as RubbleBody).slippery and input.run and is_on_floor() \
				and Vector2(before.x, before.z).length() > SLIP_SPEED:
			_skid(other, before)
			return
		if c.get_normal().y > 0.6:
			_support[other] = c.get_position()
			continue
		if other is Worker and Vector2(before.x, before.z).length() > BARGE_SPEED:
			(other as Worker).barged(self, Vector3(before.x, 0, before.z))
			return
		if other is LooseBody and other != carried and not visitor and absf(c.get_normal().y) < 0.5:
			var body := other as LooseBody
			if body.freeze and Vector2(before.x, before.z).length() > BARGE_SPEED and body.name.begins_with("barricade"):
				building.damage_loose(body, float(Tuning.file("protesters")["barge"]), c.get_position())
				building.impact.emit(c.get_position(), 6.0, "wood")
				shove(before * -0.45, 0.3)
				return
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


## Somebody has run into them. Colleagues pass through each other, so this is for protesters.
func barged(_by: Worker, _going: Vector3) -> void:
	pass


## Pushed, and still on their feet, more or less.
func shove(v: Vector3, seconds: float) -> void:
	if state != State.NORMAL:
		return
	drop()
	velocity = Vector3(v.x, maxf(velocity.y, v.y), v.z)
	_stagger = seconds


## Running over a can or a piece of fruit ends the way it always does.
func _skid(on: RubbleBody, going: Vector3) -> void:
	slipped.emit(on.global_position)
	building.throw_debris(on, -going * 0.9 + Vector3.UP * 2.0)
	knock(going * 0.55 + Vector3.UP * 5.0, 1.1)


## Standing in gasoline is fine. Walking in it is not.
func slide_out() -> bool:
	var going := Vector3(velocity.x, 0, velocity.z)
	if not steady() or not is_on_floor() or going.length() < 2.0:
		return false
	slipped.emit(global_position)
	knock(going * 1.35 + Vector3.UP * 3.6, 1.2)
	return true


## On their feet, and not just back on them.
func steady() -> bool:
	return state == State.NORMAL and _footing <= 0.0


## Whoever lies about gets back on their feet at once.
func revive() -> void:
	if state == State.TUMBLING:
		_tumble_left = -10.0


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


func _walks_into_ladder() -> bool:
	for l: Dictionary in ladders:
		if l.has("sections") or not can_climb(l):
			continue
		var foot: Vector3 = l["foot"]
		var to := Vector3(foot.x - global_position.x, 0, foot.z - global_position.z)
		var onto := input.move.normalized().dot(-(l["out"] as Vector3))
		if onto > 0.6 and to.length() < 0.8:
			return _try_ladder()
	return false


func can_climb(l: Dictionary) -> bool:
	if visitor or l.get("team", team) != team:
		return false
	var foot: Vector3 = l["foot"]
	var gap := Vector2(global_position.x - foot.x, global_position.z - foot.z).length()
	return gap < 1.1 and global_position.y < float(l["top"]) - 0.2 and global_position.y > foot.y - 0.5 \
			and _holds(l, global_position.y)


## Drainpipes come in sections that can be knocked off the wall.
func _holds(l: Dictionary, y: float) -> bool:
	if l.get("gone", false):
		return false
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
	# W climbs, S climbs down. Without keys, any direction climbs up, except along the wall from a pipe, or while pressing down.
	var climb := 0.0
	if input.climb_down or input.drive.y < -0.1:
		climb = -1.0
	elif input.drive.y > 0.1:
		climb = 1.0
	elif input.drive == Vector2.ZERO and input.move.length() > 0.2 and not (pipe and aside.length() > 0.8):
		climb = 1.0
	global_position.y += climb * (3.4 if pipe else 4.4) * (1.35 if climb < 0.0 else 1.0) * delta
	velocity = Vector3(0, climb, 0)
	if _ladder.has("team"):
		_climb_own(foot, out)
		return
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


## A ladder one of the crew has put up leans wherever it leans, so there may be a wall where one wants to get off.
func _climb_own(foot: Vector3, out: Vector3) -> void:
	var top := float(_ladder["top"])
	var step := float(_ladder["step"])
	var level := roundf((global_position.y - 0.2) / step) * step
	if global_position.y >= top - 0.05 or input.jump and level > foot.y + 1.0 and absf(global_position.y - level) < 1.6:
		var at := top if global_position.y >= top - 0.05 else level
		var way := routes.way_in(_ladder, at)
		if way.has("to"):
			for id: int in way["glass"]:
				building.damage_member(id, 1000.0, building.graph.members[id].rest.origin, -out * 3.0)
			_no_ladder = 0.5
			_begin_hoist(way["to"], 1.0 if way["over"] else 0.0)
			return
		global_position.y = minf(global_position.y, top)
	if input.jump:
		state = State.NORMAL
		_no_ladder = 0.5
		velocity = out * 2.5
	elif global_position.y <= foot.y:
		global_position.y = foot.y + 0.02
		state = State.NORMAL


## The harness line of their own company they stand at an end of, or {}.
func line_near() -> Dictionary:
	if routes != null and not visitor:
		for l: Dictionary in routes.lines:
			if l["team"] == team and (global_position.distance_to(l["a"]) < 1.5 or global_position.distance_to(l["b"]) < 1.5):
				return l
	return {}


## Clips in and is hauled to the other end.
func _try_line() -> bool:
	var l := line_near()
	if l.is_empty() or _no_ladder > 0.0:
		return false
	drop()
	_line = l
	_ride = 0.0 if global_position.distance_to(l["a"]) < global_position.distance_to(l["b"]) else 1.0
	_ride_way = 1.0 if _ride == 0.0 else -1.0
	state = State.RIDING
	velocity = Vector3.ZERO
	return true


func _ride_line(delta: float) -> void:
	var path: PackedVector3Array = _line["path"]
	var long := TeamRoutes.path_length(path)
	var here := TeamRoutes.along(path, clampf(_ride, 0.0, 1.0) * long)
	var way := TeamRoutes.along(path, clampf(_ride + _ride_way * 0.03, 0.0, 1.0) * long) - here
	facing = way.slide(Vector3.UP).normalized() if way.slide(Vector3.UP).length() > 0.2 else facing
	_ride += _ride_way * float(Tuning.equipment("harness")["speed"]) / long * delta * lerpf(0.35, 1.0, smoothstep(0.0, 0.2, minf(_ride, 1.0 - _ride) * 2.0))
	_support = {}
	var done := _ride <= 0.0 or _ride >= 1.0
	var to := TeamRoutes.along(path, clampf(_ride, 0.0, 1.0) * long) + Vector3(0, 0.2 * sin(clampf(_ride, 0.0, 1.0) * PI), 0)
	velocity = (to - global_position) / maxf(delta, 0.0001)
	# Whatever has come down across the line since stops the ride.
	var q := PhysicsRayQueryParameters3D.create(chest(), chest() + way.normalized() * 0.7, Layers.MEMBER)
	var blocked := not done and minf(_ride, 1.0 - _ride) > 0.08 and not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if _line.get("gone", false) or blocked or input.jump and minf(_ride, 1.0 - _ride) > 0.05:
		state = State.NORMAL
		_no_ladder = 0.6
		velocity = velocity.limit_length(7.0) if not blocked else -way.normalized() * 2.0
		return
	global_position = to
	if done:
		state = State.NORMAL
		_no_ladder = 0.25
		velocity = Vector3.ZERO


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
	if visitor and _off_limits(target):
		return false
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

func _use(delta: float) -> void:
	if state == State.TUMBLING or state == State.RISING:
		return
	if engine != "":
		_run_engine(delta)
		return
	if not input.use or _cooldown > 0.0 or state != State.NORMAL or is_carrying() or not has_tool(input.tool_id):
		return
	_face_aim()
	if not use_tool.is_valid() or not use_tool.call(self, input.tool_id):
		return
	_cooldown = 0.45
	if Tuning.equipment(input.tool_id).has("engine"):
		engine = input.tool_id
		engine_dir = (_aim_dir() + facing).normalized()
		_biting = null
		_engine_time = 0.0
		_engine_tick = 0.1
		_engine_clicks = 0.0
		engine_started.emit(engine)
	tool_used.emit(input.tool_id)


## Motors do not stop when you let go of them. They have to be switched off, which takes several quick
## clicks, and meanwhile they go where they like and take whoever is holding on along.
func _run_engine(delta: float) -> void:
	var d: Dictionary = Tuning.equipment(engine)["engine"]
	if state != State.NORMAL or is_carrying():
		stop_engine()
		return
	_engine_time += delta
	_engine_clicks = maxf(0.0, _engine_clicks - delta * 0.9)
	if input.use and not _was_using and _engine_time > 0.35:
		_engine_clicks += 1.0
		engine_coughed.emit(global_position)
		if _engine_clicks > float(d["clicks"]) - 0.75:
			stop_engine()
			_cooldown = 0.5
			return
	var heat := engine_heat()
	var t := _engine_time
	var stray := (sin(t * 2.3 + index) * 0.6 + sin(t * 4.1 + 1.3) * 0.4) * float(d["wander"]) * lerpf(0.35, 1.0, heat)
	var want := _aim_dir().rotated(Vector3.UP, stray)
	engine_dir = engine_dir.slerp(want, 1.0 - exp(-float(d["obeys"]) * delta)).normalized()
	facing = Vector3(engine_dir.x, 0, engine_dir.z).normalized() if Vector2(engine_dir.x, engine_dir.z).length() > 0.05 else facing
	_engine_drag = _pull_of(engine, t, heat)
	_engine_tick -= delta
	if _engine_tick <= 0.0:
		_engine_tick += 0.1
		if not use_tool.call(self, engine):
			stop_engine()
			return
		tool_used.emit(engine)
	if heat >= 1.0 and engine != "":
		knock(-facing * 5.0 + Vector3.UP * 4.5, 1.5)


## Where a running motor drags whoever holds on to it.
func _pull_of(id: String, t: float, heat: float) -> Vector3:
	var pull: Array = Tuning.equipment(id)["engine"]["pull"]
	return (facing * float(pull[0]) + Vector3(sin(t * 5.3), 0, cos(t * 3.9)) * float(pull[1])) * lerpf(0.6, 1.25, heat)


func stop_engine() -> void:
	if engine != "":
		engine = ""
		_engine_drag = Vector3.ZERO
		engine_stopped.emit(global_position)


## 0 when just started .. 1 when it tears itself loose.
func engine_heat() -> float:
	if engine == "":
		return 0.0
	return clampf(_engine_time / float(Tuning.equipment(engine)["engine"]["limit"]), 0.0, 1.0)


## Clicks still needed to switch the motor off.
func engine_clicks_left() -> int:
	return ceili(float(Tuning.equipment(engine)["engine"]["clicks"]) - 0.75 - _engine_clicks) if engine != "" else 0


## What is in this worker's hands.
func held_tool() -> String:
	if engine != "":
		return engine
	if remote and not controlled:
		return shown_tool
	return input.tool_id if (controlled or played) and has_tool(input.tool_id) else ""


func _aim_dir() -> Vector3:
	var to := input.aim_point - chest() if input.aim_valid else facing
	return to.normalized() if to.length() > 0.3 else facing


## At the controls of a machine, burning engine time. The machine reads the levers itself.
func _operate(_delta: float) -> void:
	operating_for += _delta
	velocity = Vector3.ZERO
	_support = {}
	global_position = machine.seat()
	facing = machine.heading()
	if input.trigger != "" and has_tool(input.trigger) and use_tool.call(self, input.trigger):
		tool_used.emit(input.trigger)
	if (input.interact or input.grab) and operating_for > 0.3:
		stop_operating()
	elif _cooldown <= 0.0:
		_cooldown = 0.1
		if use_tool.call(self, machine.tool_id):
			tool_used.emit(machine.tool_id)
		else:
			stop_operating()


func start_operating(what: Node3D) -> void:
	drop()
	stop_engine()
	machine = what
	state = State.OPERATING
	operating_for = 0.0
	_cooldown = 0.0


func stop_operating() -> void:
	if state == State.OPERATING:
		state = State.NORMAL
		machine.leave(self)
		global_position = _free_spot(machine.step_off())
		_cooldown = 0.4
	input.interact = false
	input.grab = false


func chest() -> Vector3:
	return global_position + Vector3(0, 0.8, 0)


func _face_aim() -> void:
	var to := input.aim_point - global_position
	to.y = 0.0
	if input.aim_valid and to.length() > 0.15:
		facing = to.normalized()


func in_reach(point: Vector3, tool_id: String) -> bool:
	return chest().distance_to(point) <= float(Tuning.equipment(tool_id)["reach"])


## Whatever is in front of a tool pointed along `dir`, with a few tries at other heights.
func tool_target(dir: Vector3, reach: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var debris := {}
	for height in [0.8, 0.35, 1.25]:
		var from := global_position + Vector3(0, height, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, Layers.MEMBER | Layers.LOOSE | Layers.GROUND)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		if hit["collider"] is MemberBody:
			_biting = hit["collider"]
			return hit
		if hit["collider"] is LooseBody and not hit["collider"] is RubbleBody:
			return hit
		# Its own rubble and the ground must not keep a tool from the wall behind them.
		if debris.is_empty():
			debris = hit
	# Nothing dead ahead, so there is a hole already. First what is left of the component pointed at, then of
	# the one it was in, if the tool is anywhere near the right direction.
	var aimed: MemberBody = input.aim_body as MemberBody if input.aim_valid and is_instance_valid(input.aim_body) else null
	for body: MemberBody in [aimed, _biting if is_instance_valid(_biting) else null]:
		if body == null or not body.member.is_intact() or body.member.gone == 0:
			continue
		var m := body.member
		var rest := m.rest * Fracture.nearest_left(m, m.rest.affine_inverse() * chest())
		var to := rest - chest()
		var ahead := Vector3(to.x, 0, to.z).normalized().dot(Vector3(dir.x, 0, dir.z).normalized())
		if to.length() < reach + 1.3 and ahead > (0.6 if body == aimed else 0.0):
			return {"collider": body, "position": rest}
	# Then whatever else stands around it.
	var around := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.95
	around.shape = ball
	around.transform = Transform3D(Basis(), chest() + dir * minf(1.3, reach * 0.55))
	around.collision_mask = Layers.MEMBER
	var best := {}
	var near := 9.0
	for h in space.intersect_shape(around, 12):
		var m := (h["collider"] as MemberBody).member if h["collider"] is MemberBody else null
		if m == null or m.kind == "slab" and dir.y > -0.5:
			continue
		var at := Fracture.nearest_left(m, m.rest.affine_inverse() * around.transform.origin)
		var gap := at.distance_to(m.rest.affine_inverse() * around.transform.origin)
		if gap < near:
			near = gap
			best = {"collider": h["collider"], "position": m.rest * at}
	return best if not best.is_empty() else debris


# --- Carrying -----------------------------------------------------------------------------------

## The movable object nearest to hand, preferring what is pointed at and what is in front.
func grab_candidate() -> LooseBody:
	if building == null or visitor:
		return null
	var best: LooseBody
	var best_score := 1e9
	for b in building.loose:
		if b is ClusterBody or b.is_fixed() or b.global_position.distance_squared_to(global_position) > 25.0:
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
	let_go()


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
	if held != null:
		_hold_colleague(delta)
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
			elif target == null:
				var colleague := colleague_near()
				if colleague != null:
					_seize(colleague)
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


# --- Colleagues ---------------------------------------------------------------------------------

## Somebody within reach who can be picked up. Those on duty and those who only watch leave each other alone.
func colleague_near() -> Worker:
	if building == null:
		return null
	var best: Worker
	var near := 1.45
	for o: Worker in building.workers:
		if o == self or o.visitor != visitor or is_instance_valid(o.held_by) or o._footing > 0.0 \
				or not o.state in [State.NORMAL, State.TUMBLING]:
			continue
		var to := o.body_position() - global_position
		var flat := Vector3(to.x, 0, to.z)
		if absf(to.y) > 1.1 or flat.length() > near or (flat.length() > 0.5 and flat.normalized().dot(facing) < 0.3):
			continue
		near = flat.length()
		best = o
	return best


func _seize(o: Worker) -> void:
	drop()
	o.knock(Vector3.UP * 1.2, 0.8)
	held = o
	o.held_by = self
	o._wriggles = 0
	seized.emit(o.body_position())


func let_go() -> void:
	if is_instance_valid(held):
		held.held_by = null
	held = null


## They dangle from this worker's hands until put down, thrown, or fed up with it.
func _hold_colleague(delta: float) -> void:
	var doll := held.ragdoll() if is_instance_valid(held) else null
	if doll == null or held.held_by != self or input.grab:
		_charge = -1.0
		let_go()
		return
	if input.throw:
		_fling(0.3)
		return
	if input.use:
		_charge = minf(1.0, maxf(_charge, 0.0) + delta / 0.85)
		_face_aim()
	elif _charge >= 0.0:
		_fling(_charge)
		return
	held._tumble_left = maxf(held._tumble_left, 0.35)
	var gap := global_position + facing * 0.62 + Vector3(0, 1.15, 0) - doll.center()
	if gap.length() > 2.6:
		let_go()
		return
	var pull := (gap * 13.0).limit_length(10.0) + velocity
	doll.torso.linear_velocity = pull
	var seat: RigidBody3D = doll.parts["hips"]
	seat.linear_velocity = seat.linear_velocity.lerp(pull, 0.35)


func _fling(charge: float) -> void:
	_face_aim()
	var doll := held.ragdoll()
	var v := velocity * 0.6 + (facing * 9.5 + Vector3.UP * 5.0) * lerpf(0.5, 1.35, charge) * clampf(85.0 / held.look.kg(), 0.6, 1.3)
	for id: String in doll.parts:
		(doll.parts[id] as RigidBody3D).linear_velocity = v
	held._tumble_left = 1.4
	_charge = -1.0
	_cooldown = 0.35
	let_go()
	threw.emit(global_position, charge)


# --- Being flattened ----------------------------------------------------------------------------

## ree is how long nothing gets in the way of it, for those who have to fit through something.
func knock(impulse_velocity: Vector3, seconds: float, free := 0.0) -> void:
	if state == State.TUMBLING:
		_tumbler.shove(impulse_velocity * 0.5)
		return
	if state == State.OPERATING:
		machine.leave(self)
	drop()
	if engine != "":
		if Tuning.equipment(engine)["engine"].get("runs_off", false):
			lost_tool.emit(engine, chest() + facing * 0.7, facing)
		stop_engine()
	state = State.TUMBLING
	_support = {}
	lift = null
	_stagger = 0.0
	_tumble_total = seconds
	_tumble_left = seconds
	_shape.set_deferred("disabled", true)
	_tumbler = Ragdoll.new()
	_tumbler.setup(look.kg(), visual.dims)
	get_parent().add_child(_tumbler)
	_tumbler.launch(visual.pose(), velocity * 0.5 + impulse_velocity)
	if free > 0.0:
		_tumbler.fit_through(free)
	knocked_down.emit(global_position)


func _tumble(delta: float) -> void:
	_tumble_left -= delta
	if is_instance_valid(held_by) and input.jump:
		_wriggles += 1
		_tumbler.shove(Vector3(randf_range(-1.5, 1.5), 2.0, randf_range(-1.5, 1.5)))
		if _wriggles >= WRIGGLES:
			held_by.let_go()
			_tumble_left = 0.0
	var at := _tumbler.center()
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


## A ragdoll that goes where another computer says, or none.
func show_doll(on: bool, with_hat: bool) -> Ragdoll:
	if not on:
		if is_instance_valid(_tumbler):
			_tumbler.queue_free()
		_tumbler = null
		return null
	if not is_instance_valid(_tumbler):
		_tumbler = Ragdoll.new()
		_tumbler.setup(look.kg(), visual.dims)
		get_parent().add_child(_tumbler)
		_tumbler.stand_in(visual.pose())
	if with_hat and _tumbler.hat == null:
		_tumbler.add_hat(visual.pose()["hat"])
	return _tumbler


func _stop_tumbling() -> void:
	if is_instance_valid(held_by):
		held_by.let_go()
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

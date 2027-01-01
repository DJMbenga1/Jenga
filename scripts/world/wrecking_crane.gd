class_name WreckingCrane
extends Node3D
## The tower crane with a wrecking ball. A worker climbs into the cab at its foot and drives the trolley. Nobody
## drives the ball: sixty tonnes hang loose on a cable, lag behind when the trolley sets off, and swing on when
## it stops. Nothing slows the ball down but the cable and what it hits. Its height changes with the length of
## the cable, which only the levers change, and with its own swing.
## A gentle touch knocks a corner off. A bad swing takes the building with it.
##
## The ball ploughs: whatever it has the energy to break gives way before the two touch, and costs it speed in
## proportion. Only what holds stops it.
## While nobody operates it, the crane hoists the ball and parks beside the site.
const BASE := Vector3(18.5, 0, -14.0)
const CAB := Vector3(15.3, 0, -14.0)
const SEAT := Vector3(0, 0.95, 0)
const PARK := Vector3(31.0, 0, 4.0)
const TALL := 66.0
const REACH := Vector2(5.0, 41.0)
## After the operator leaves, a swinging ball stays dangerous for at most this long.
const RUN_OUT := 7.0
const TOP_SPEED := 32.0
## How far ahead the guides look, in seconds.
const FORESIGHT := 3.6
## From the middle of the ball up to the hook.
const HOOK := 4.6
const LINKS := 16

var tool_id := "crane"
var building: Building
var ball: PropBody
## A little to the building's side of the ball: what the camera follows.
var view := Node3D.new()
var pilot: Worker
## Seconds left of somebody unqualified at the controls.
var intern: float = 0.0

var _d: Dictionary = Tuning.equipment("crane")
var _radius: float = _d["radius"]
var _rope_limits := Vector2(6.0, TALL - _radius - 0.05)
var _trolley := PARK
var _speed := Vector3.ZERO
var _rope: float = 6.0
var _goal := Vector3.ZERO
var _goal_rope: float = 30.0
var _goal_left: float = 0.0
var _top: float = 48.0
var _top_wait: float = 0.0
var _run_out: float = 0.0
## Whether the building has been told that something is on its way.
var _announced: bool = false
var _hum: float = 0.0
var _jib: Node3D
var _carriage: MeshInstance3D
var _cable: MultiMeshInstance3D
var _block: MeshInstance3D
var _chain: MeshInstance3D
var _mark: MeshInstance3D
var _plumb: MeshInstance3D
var _target: MeshInstance3D
var _reading: Label3D
var _dots: MultiMeshInstance3D
var _guided: bool = false
var _path: PackedVector3Array = []
var _near := Vector3.ZERO
var _near_normal := Vector3.UP
var _ball_was := PARK
var _ball_now := PARK
var _trolley_was := PARK
var _levers: Array[Node3D] = []
## How fast the ball was going when the last tick was done with it.
var _kept := Vector3.ZERO
var _rush: float = 0.0
var _sag: float = 0.0
var _sag_speed: float = 0.0
## Too much power, briefly. And seconds left of a leaking tank.
var turbo := Turbo.new()
var leak: float = 0.0
## Where the ball will hit if nobody touches the levers from now on: {"at", "normal", "seconds"}, or empty.
var impact: Dictionary = {}
## How the ball hangs on its hook: tilt and twist, and how fast they change. For the eye only.
var _tilt := Vector3.ZERO
var _tilt_speed := Vector3.ZERO
var _ripple: float = 0.0
var _side := Vector3.RIGHT

signal running(at: Vector3)
## The ball broke through something, and how fast it was going.
signal smashed(at: Vector3, speed: float, energy_left: float)
## The ball rushes past, once per swing.
signal rushed(at: Vector3, speed: float)


func setup(b: Building) -> void:
	building = b


func _ready() -> void:
	_build_tower()
	_build_cab()
	add_child(view)
	ball = PropBody.new()
	ball.item = "wrecking_ball"
	ball.name = "wrecking_ball"
	ball.label = "WRECKING BALL"
	ball.size = Vector3.ONE * _radius * 2.0
	ball.mass = _d["mass"]
	ball.max_hp = 0.0
	ball.material_id = "steel"
	ball.setup_physics(0.3, 0.1, 12)
	ball.contact_monitor = true  # _shoulder() asks what it touches.
	ball.can_sleep = false
	# Not even the engine's own air: only gravity, the rope and what it hits may slow it down.
	ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.linear_damp = 0.0
	ball.angular_damp = 0.0
	ball.gravity_scale = 0.0  # _advance() sees to that, so that the guides can do the same sum.
	ball.continuous_cd = true
	ball.crushing = true
	ball.ram = _d["ram"]
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = _radius
	cs.shape = sphere
	ball.add_child(cs)
	ball.mesh = MeshInstance3D.new()
	var k := MeshKit.new()
	k.ball(Vector3.ONE * _radius, Vector3.ZERO, Color("4a4650"), 32)
	k.cylinder(_radius * 1.02, 0.6, Vector3.ZERO, Color.WHITE, MeshKit.Pattern.HAZARD, 32)
	k.cylinder(0.55, 0.6, Vector3(0, _radius, 0), Color("f5b82e"), MeshKit.Pattern.PLAIN, 16)
	ball.mesh.mesh = k.commit()
	ball.add_child(ball.mesh)
	ball.position = PARK + Vector3(0, TALL - _rope, 0)
	add_child(ball)
	ball.building = building
	ball.mesh.top_level = true
	_ball_was = ball.global_position
	_ball_now = _ball_was
	_build_guides()
	_solid(false)


func _exit_tree() -> void:
	_announce(false)


func is_busy() -> bool:
	return intern > 0.0 or is_instance_valid(pilot)


# --- Over the network -----------------------------------------------------------------------------

## What another computer needs to know to draw this. Who sits in it is known from the workers.
func net_state() -> Array:
	return [_trolley, _speed, _rope, ball.global_position, ball.linear_velocity, _tilt, _ripple, _sag, _top,
			intern > 0.0, turbo.is_on(), turbo.is_spent(), leak > 0.0, ball.collision_mask != 0]


## The other way round. Called every tick on a computer that does not simulate this itself.
func net_apply(s: Array) -> void:
	_trolley = s[0]
	_trolley_was = _trolley
	_speed = s[1]
	_rope = s[2]
	_ball_now = s[3]
	_ball_was = _ball_now
	ball.global_position = _ball_now
	_kept = s[4]
	_tilt = s[5]
	_ripple = s[6]
	_sag = s[7]
	_top = s[8]
	intern = 1.0 if s[9] else 0.0
	turbo.left = 1.0 if s[10] else 0.0
	turbo.slump = 1.0 if s[11] else 0.0
	leak = 1.0 if s[12] else 0.0
	if (ball.collision_layer != 0) != bool(s[13]):
		ball.collision_layer = Layers.WEIGHT if s[13] else 0
	_measure()
	if is_instance_valid(pilot) and pilot.controlled:
		var gentle := float(_d["gentle"]) if pilot.input.run else 1.0
		_foresee(pilot.input.move * float(_d["top"]) * gentle * turbo.factor("crane_top", "crane_slump_top"),
				float(_d["pull"]) * turbo.factor("crane_pull", "crane_slump_pull"))


## Somebody else does the sums from now on.
func become_puppet() -> void:
	set_physics_process(false)
	ball.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	ball.freeze = true
	ball.collision_mask = 0
	ball.contact_monitor = false
	ball.report(0)


# --- The cab ------------------------------------------------------------------------------------

func in_reach(w: Worker) -> bool:
	return absf(w.global_position.y) < 1.4 \
			and Vector2(w.global_position.x - CAB.x, w.global_position.z - CAB.z).length() < float(_d["reach"])


func seat() -> Vector3:
	return CAB + SEAT


func step_off() -> Vector3:
	return CAB + Vector3(-1.9, 0.05, 0.4)


func leave(w: Worker) -> void:
	if pilot == w:
		pilot = null


func heading() -> Vector3:
	var to := ball.global_position - CAB
	return Vector3(to.x, 0, to.z).normalized()


## Returns false if somebody else is in the seat.
func board(w: Worker) -> bool:
	if is_busy() or not in_reach(w) or w.state != Worker.State.NORMAL or not Tuning.may_drive(w.role):
		return false
	pilot = w
	w.start_operating(self)
	return true


func go_wild(seconds: float) -> void:
	pilot = null
	intern = seconds
	_goal_left = 0.0


# --- Moving -------------------------------------------------------------------------------------

func _solid(on: bool) -> void:
	ball.collision_layer = Layers.WEIGHT if on else 0
	ball.collision_mask = Layers.ALL_BODIES & ~Layers.RUBBLE if on else 0


## The structure is not at rest while a loose ball may still hit it.
func _announce(on: bool) -> void:
	if on != _announced and is_instance_valid(building):
		_announced = on
		building.incoming += 1 if on else -1


func _physics_process(delta: float) -> void:
	if is_instance_valid(pilot) and (pilot.state != Worker.State.OPERATING or pilot.machine != self):
		pilot = null
	_ball_was = _ball_now
	_ball_now = ball.global_position
	_trolley_was = _trolley
	_top_wait -= delta
	if _top_wait <= 0.0:
		_top_wait = 0.5
		_top = _roof_height()
	turbo.tick(delta)
	var pull := 14.0
	var want := Vector3.ZERO
	var slack := false
	if intern > 0.0:
		intern -= delta
		want = _improvise(delta)
	elif is_instance_valid(pilot):
		var i := pilot.input
		var gentle := float(_d["gentle"]) if i.run else 1.0
		want = i.move * float(_d["top"]) * gentle * turbo.factor("crane_top", "crane_slump_top")
		pull = float(_d["pull"]) * turbo.factor("crane_pull", "crane_slump_pull")
		if i.jump_held:
			_rope -= float(_d["raise_speed"]) * delta
		if i.climb_down:
			_rope += float(_d["lower_speed"]) * delta
		slack = i.use and pilot.operating_for > 0.4
	var on := ball.collision_mask != 0
	if is_busy():
		_run_out = RUN_OUT
		if not on and _is_free():
			_solid(true)
	elif on:
		# Nobody is steering, and nothing brakes the ball. It swings on for a while and is then hauled in, if
		# possible from outside the building.
		_run_out -= delta
		var over := building.blueprint.footprint.grow(_radius).has_point(Vector2(ball.global_position.x, ball.global_position.z))
		if (_run_out <= 0.0 and not over) or _run_out <= -3.0 or ball.linear_velocity.length() < 0.5:
			_solid(false)
	else:
		want = _park(delta)
	on = ball.collision_mask != 0
	_announce(intern > 0.0 or (not is_busy() and on))
	if on:
		_shoulder(delta)
	if slack:
		_rope = maxf(_rope, ball.global_position.distance_to(_trolley + Vector3(0, TALL, 0)) + 1.0)
	_rope = clampf(_rope, _rope_limits.x, _rope_limits.y)
	var now := _advance([_trolley, _speed, ball.global_position, ball.linear_velocity], want, pull, _rope, delta)
	_trolley = now[0]
	_speed = now[1]
	# Hauled home it is out of play, and has to come to rest some time.
	ball.linear_velocity = now[3] if on else (now[3] as Vector3) * exp(-1.5 * delta)
	ball.sleeping = false
	if on:
		_plough(delta)
	_dangle((ball.linear_velocity - _kept) / delta, delta)
	_kept = ball.linear_velocity
	_listen(delta)
	_measure()
	if is_instance_valid(pilot) and pilot.controlled:
		_foresee(want, pull)
	_hum -= delta
	if is_busy() and _hum <= 0.0 and (_speed.length() > 0.5 or want != Vector3.ZERO):
		_hum = 0.55
		running.emit(ball.global_position)


## One step of trolley and ball: [trolley, its velocity, ball, its velocity] in and out. Both the crane and its
## guides use this, so what the guides show is what happens, unless somebody moves a lever or something breaks.
func _advance(s: Array, want: Vector3, pull: float, rope: float, dt: float) -> Array:
	var trolley: Vector3 = s[0]
	var at: Vector3 = s[2]
	var v: Vector3 = s[3]
	var speed := (s[1] as Vector3).move_toward(want, pull * dt)
	# With the cable this far out of plumb, the ball is the stronger of the two.
	var lag := Vector3(at.x - trolley.x, 0, at.z - trolley.z)
	if lag.length() > rope * float(_d["lean"]):
		var n := lag.normalized()
		speed += n * maxf(0.0, Vector3(v.x, 0, v.z).dot(n) - speed.dot(n))
	var to := _clip(trolley, speed * dt, at.y)
	speed = (to - trolley) / dt
	v.y -= 9.81 * float(_d["gravity"]) * dt
	# A cable pulls and never pushes: it matters only where the ball would get further away than it is long.
	var pivot := to + Vector3(0, TALL, 0)
	if (at + v * dt - pivot).length() > rope:
		# Taken off where the ball is now and turned along the arc, so that the sum itself never brakes the swing.
		var out := (at - trolley - Vector3(0, TALL, 0)).normalized()
		var free := v - speed
		free -= out * maxf(0.0, free.dot(out))
		var held := (pivot + (at + (free + speed) * dt - pivot).normalized() * rope - at) / dt - speed
		if absf(held.length() - free.length()) < 0.02 * free.length():
			held *= free.length() / maxf(held.length(), 0.001)
		held += speed
		# Where the ball is wedged, the winch strains at it instead of tearing it out in one go.
		v += (held - v).limit_length(maxf(2.0, v.length() * 0.5))
	v = v.limit_length(TOP_SPEED)
	return [to, speed, at + v * dt, v]


## Where the trolley can actually go.
func _clip(before: Vector3, step: Vector3, height: float) -> Vector3:
	var to := before + step
	# The cable cannot pass through floors, so with the ball low the trolley only rolls in a little way over the
	# wall, and is slowed down on that stretch instead of stopped.
	if height - _radius < _top and is_busy():
		var rect := building.blueprint.footprint
		var inner := rect.grow(-float(_d["overrun"]))
		if rect.grow(1.0).has_point(Vector2(to.x, to.z)) and not inner.has_point(Vector2(before.x, before.z)):
			for axis in [0, 2]:
				var low: float = inner.position.x if axis == 0 else inner.position.y
				var high: float = inner.end.x if axis == 0 else inner.end.y
				var gap: float = maxf(low - before[axis], before[axis] - high)
				var inwards := signf((low + high) * 0.5 - before[axis])
				if gap >= 0.0 and step[axis] * inwards > 0.0:
					to[axis] = before[axis] + step[axis] * clampf(gap / (float(_d["overrun"]) + 1.0), 0.0, 1.0)
	var arm := to - BASE
	var length := clampf(arm.length(), REACH.x, REACH.y)
	return BASE + (arm.normalized() if arm.length() > 0.1 else Vector3.RIGHT) * length

## Breaks what the ball is about to run into, as long as it has the energy, and slows it down by what that took.
func _plough(delta: float) -> void:
	var v := ball.linear_velocity
	var speed := v.length()
	if speed < 2.5:
		return
	var at := ball.global_position
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = _radius + 0.08
	q.shape = s
	q.transform = Transform3D(Basis(), at + v * delta)
	q.collision_mask = Layers.MEMBER
	var power := 0.5 * ball.mass / 1000.0 * Tuning.sim("impact_power") * ball.ram
	var left := power * speed * speed
	var broke := 0
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 16):
		if not hit["collider"] is MemberBody:
			continue
		var m := (hit["collider"] as MemberBody).member
		if not m.is_intact():
			continue  # Fell with something else a moment ago.
		var near := m.rest * (m.rest.affine_inverse() * at).clamp(-m.size * 0.5, m.size * 0.5)
		if m.gone != 0:
			near = m.rest * Fracture.nearest_left(m, m.rest.affine_inverse() * at)
		var towards := (near - at).normalized() if near.distance_to(at) > 0.05 else v.normalized()
		var into := v.dot(towards)
		# Brushing past is left to the ordinary contacts, and so is what it cannot break.
		if into < 2.5:
			continue
		var needed := m.hp * float(Tuning.material(m.material)["impact_kj_per_hp"]) * building._tough
		if needed > left * pow(into / speed, 2.0):
			continue
		building.damage_member(m.id, m.hp + 1.0, near, v * 0.55)
		building.impact.emit(near, minf(needed, 4000.0) / building._tough, m.material)
		left -= needed * float(_d["cost"])
		broke += 1
		if left <= 0.0:
			break
	if broke > 0:
		var after := sqrt(maxf(left, 0.0) / power)
		ball.linear_velocity = v * (after / speed)
		ball.previous_velocity = ball.linear_velocity
		_ripple = minf(1.6, _ripple + 0.1 * (speed - after) + 0.25)
		smashed.emit(at, speed, left)


## Loose debris does not slow the ball down at all. What still stands, and the ground, stop it as usual, and so
## does debris wedged so tightly that the ball did not get anywhere.
func _shoulder(delta: float) -> void:
	var was := _kept.length()
	if was < 1.0 or ball.linear_velocity.length() > was - 0.05 or _ball_now.distance_to(_ball_was) < was * delta * 0.5:
		return
	var bodies := ball.get_colliding_bodies()
	if not bodies.is_empty() and bodies.all(func(b: Node3D) -> bool: return b is LooseBody):
		ball.linear_velocity = _kept


## Air, steel and rope.
func _listen(delta: float) -> void:
	var speed := ball.linear_velocity.length()
	_rush -= delta
	if speed > 8.0 and _rush <= 0.0 and is_busy():
		_rush = 1.5
		rushed.emit(ball.global_position, speed)
	# The jib nods under the load.
	var gap := ball.global_position - (_trolley + Vector3(0, TALL, 0))
	var load := clampf(speed * speed / maxf(gap.length(), 5.0) / 10.0, 0.0, 1.5) if gap.length() > _rope - 0.4 else -0.6
	_sag_speed += ((load * 0.014 - _sag) * 60.0 - _sag_speed * 3.0) * delta
	_sag += _sag_speed * delta


## The ball sits on its hook the way a bell does: everything that pushes it makes it nod and turn.
func _dangle(push: Vector3, delta: float) -> void:
	var up := (_trolley + Vector3(0, TALL, 0) - ball.global_position).normalized()
	var aside := (push - up * push.dot(up)).limit_length(60.0)
	_tilt_speed += (Vector3(aside.z, aside.x * 0.35, -aside.x) * 0.16 - _tilt * Vector3(30, 5, 30) - _tilt_speed * 0.9) * delta
	_tilt = (_tilt + _tilt_speed * delta).clamp(Vector3(-0.6, -2.5, -0.6), Vector3(0.6, 2.5, 0.6))
	_ripple = move_toward(_ripple, 0.0, _ripple * 1.6 * delta)

## Raises the ball where it is, then swings home. It touches nothing on the way.
func _park(delta: float) -> Vector3:
	_rope = move_toward(_rope, _rope_limits.x, 16.0 * delta)
	var home := PARK - _trolley
	if ball.global_position.y < _top + 2.0 and building.blueprint.footprint.grow(3.0).has_point(Vector2(_trolley.x, _trolley.z)):
		home = Vector3.ZERO
	return (home * 1.2).limit_length(13.0)


## What happens when the controls are found by somebody on their first day.
func _improvise(delta: float) -> Vector3:
	_goal_left -= delta
	if _goal_left <= 0.0:
		_goal_left = randf_range(1.2, 2.2)
		_goal = Vector3(randf_range(-17.0, 18.0), 0, randf_range(-14.0, 14.0))
		# Mostly at the building, at whatever height there is some of it left.
		_goal_rope = TALL - randf_range(maxf(_top - 22.0, 4.0), _top + 1.0)
	_rope = move_toward(_rope, _goal_rope, 13.0 * delta)
	return ((_goal - _trolley) * 4.0).limit_length(9.0)


func _roof_height() -> float:
	var y := 0.0
	for m in building.graph.members:
		if m.kind == "slab" and m.rest.origin.y > y and m.is_intact():
			y = m.rest.origin.y
	return y


func _is_free() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = _radius + 0.1
	q.shape = s
	q.transform = ball.global_transform
	q.collision_mask = Layers.SOLID
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# --- Drawing ------------------------------------------------------------------------------------

## The ball moves in physics steps, the picture does not. Everything here is drawn between the last two
## steps, so ball, cable and trolley stay together at any frame rate.
func _process(delta: float) -> void:
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var at := _ball_was.lerp(_ball_now, f)
	var trolley := _trolley_was.lerp(_trolley, f)
	var arm := trolley - BASE
	_jib.rotation.y = atan2(arm.x, arm.z)
	_jib.rotation.x = _sag
	_carriage.position.z = arm.length()
	var from := Vector3(trolley.x, TALL - 0.1, trolley.z)
	_draw_cable(from, at)
	view.global_position = at.lerp(_near, clampf(0.4 - at.distance_to(_near) * 0.006, 0.15, 0.4)) if _guided else at
	var driven := is_instance_valid(pilot)
	for i in _levers.size():
		var push := Vector2.ZERO
		if driven:
			push = Vector2(pilot.input.move.x, pilot.input.move.z) if i == 0 \
					else Vector2(0, float(pilot.input.climb_down) - float(pilot.input.jump_held))
		_levers[i].rotation = _levers[i].rotation.lerp(Vector3(push.y * 0.45, 0, -push.x * 0.45), 1.0 - exp(-12.0 * delta))
	_show_guides(driven and pilot.controlled, at)


## The cable down to the hook, and the ball hanging off that by a short chain. Taut it is straight, with the odd
## shiver running through it. Slack it is not.
func _draw_cable(from: Vector3, at: Vector3) -> void:
	var up := (from - at).normalized()
	var hook := at + up * HOOK
	var lean := Basis(Quaternion(Vector3.UP, up)) if up.y > -0.99 else Basis()
	var hang := lean * Basis.from_euler(_tilt)
	ball.mesh.global_transform = Transform3D(hang, at)
	_block.global_transform = Transform3D(lean * Basis.from_euler(_tilt * 0.35), hook)
	_stretch(_chain, hook - up * 0.3, at + hang.y * (_radius + 0.25))
	var long := from.distance_to(hook)
	var spare := maxf(0.0, _rope - from.distance_to(at) - 0.15)
	var flat := Vector3(-_kept.x, 0, -_kept.z)
	if flat.length() > 1.0:
		_side = _side.slerp(flat.normalized(), 0.1).normalized() if _side.dot(flat) > -0.9 * flat.length() else flat.normalized()
	var belly := minf(sqrt(spare * long) * 0.6, 6.0)
	var shiver := _ripple * sin(Time.get_ticks_msec() * 0.021)
	var last := from
	for i in LINKS:
		var f := (i + 1.0) / LINKS
		var p := from.lerp(hook, f) + _side * (belly * sin(f * PI) + shiver * sin(f * PI * 3.0))
		var d := p - last
		var y := d.normalized() if d.length() > 0.01 else Vector3.UP
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		_cable.multimesh.set_instance_transform(i, Transform3D(Basis(x, d + y * 0.05, x.cross(y)), (p + last) * 0.5))
		last = p


## Lays a line of unit length between two points.
static func _stretch(line: Node3D, from: Vector3, to: Vector3) -> void:
	var d := to - from
	if d.length() < 0.05:
		line.visible = false
		return
	line.visible = true
	var up := d.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	line.global_transform = Transform3D(Basis(side, up * d.length(), side.cross(up)), (from + to) * 0.5)


## Metres between the ball and the building, as last measured. What the gauge shows.
func clearance() -> float:
	return maxf(0.0, _near.distance_to(_ball_now) - _radius)


## Where the ball would touch the building first if it went straight there.
func _measure() -> void:
	var at := ball.global_position
	var rect := building.blueprint.footprint
	var p := Vector3(clampf(at.x, rect.position.x, rect.end.x), clampf(at.y, 0.0, maxf(_top, 0.5)), clampf(at.z, rect.position.y, rect.end.y))
	var dir := (p - at)
	_near = p
	_near_normal = -dir.normalized() if dir.length() > 0.05 else Vector3.UP
	if dir.length() < 0.05:
		return
	var q := PhysicsRayQueryParameters3D.create(at, p + dir.normalized() * 7.0, Layers.MEMBER)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_near = hit["position"]
		_near_normal = hit["normal"]


## Follows the swing until it meets something, with the levers held as they are now.
func _foresee(want: Vector3, pull: float) -> void:
	var step := 1.0 / 60.0
	var s := [_trolley, _speed, ball.global_position, _kept]
	var box := AABB(Vector3(building.blueprint.footprint.position.x, 0, building.blueprint.footprint.position.y),
			Vector3(building.blueprint.footprint.size.x, _top + 1.0, building.blueprint.footprint.size.y)).grow(_radius + 2.5)
	var sphere := SphereShape3D.new()
	sphere.radius = _radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	q.collision_mask = Layers.MEMBER | Layers.GROUND
	var space := get_world_3d().direct_space_state
	_path.clear()
	impact = {}
	var from: Vector3 = s[2]
	for i in int(FORESIGHT / step):
		s = _advance(s, want, pull, _rope, step)
		if i % 4 != 3:
			continue
		var at: Vector3 = s[2]
		if box.has_point(at) or at.y < _radius + 2.0:
			q.transform = Transform3D(Basis(), from)
			q.motion = at - from
			var free := space.cast_motion(q)
			if free[1] < 1.0:
				q.transform.origin = from + q.motion * free[1]
				q.motion = Vector3.ZERO
				var touch := space.get_rest_info(q)
				if not touch.is_empty():
					impact = {"at": touch["point"], "normal": touch["normal"], "seconds": (i - 3 + 4.0 * free[1]) * step}
				_path.append(q.transform.origin)
				return
		from = at
		if i % 8 == 7:
			_path.append(at)


## Where it is and where it is going: a ring straight below the ball, dots along its swing, and a blue target
## where that swing ends, with the seconds until then.
func _show_guides(on: bool, at: Vector3) -> void:
	_guided = on
	for n: Node3D in [_mark, _plumb, _dots]:
		n.visible = on
	_target.visible = on and not impact.is_empty()
	_reading.visible = _target.visible
	if not on:
		return
	var q := PhysicsRayQueryParameters3D.create(at, Vector3(at.x, -1.0, at.z), Layers.GROUND | Layers.MEMBER)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var below: Vector3 = (hit["position"] if not hit.is_empty() else Vector3(at.x, 0, at.z)) + Vector3(0, 0.07, 0)
	_mark.global_position = below
	_stretch(_plumb, at - Vector3(0, _radius, 0), below)
	_dots.multimesh.visible_instance_count = _path.size()
	for i in _path.size():
		var s := lerpf(1.0, 0.5, float(i) / _path.size())
		_dots.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), _path[i]))
	if impact.is_empty():
		return
	var out: Vector3 = impact["normal"]
	var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	var size := 1.5 + 0.25 * sin(Time.get_ticks_msec() * 0.012)
	_target.global_transform = Transform3D(Basis(side * size, out * size, side.cross(out) * size), (impact["at"] as Vector3) + out * 0.12)
	_reading.text = "%.1f s" % float(impact["seconds"])
	_reading.global_position = (impact["at"] as Vector3) + Vector3(0, 3.2, 0)

func _paint(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.albedo_color = color
	return m


func _guide(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level = true
	n.visible = false
	add_child(n)
	return n


func _build_guides() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = _radius - 0.55
	ring.outer_radius = _radius
	_mark = _guide(ring, _paint(Color("ffcf3a", 0.75)))
	_mark.scale = Vector3(1, 0.15, 1)
	var rod := CylinderMesh.new()
	rod.height = 1.0
	rod.top_radius = 0.07
	rod.bottom_radius = 0.07
	_plumb = _guide(rod, _paint(Color("ffcf3a", 0.4)))
	var k := MeshKit.new()
	k.cylinder(0.35, 0.02, Vector3.ZERO, Color.WHITE, 0, 20)
	for i in 4:
		var t := Basis(Vector3.UP, i * PI * 0.5)
		k.box(Vector3(0.16, 0.02, 0.95), t * Vector3(0, 0, 1.25), Color.WHITE, 0, 0.005, t)
	_target = _guide(k.commit(), _paint(Color("2fb4ff", 0.95)))
	_reading = Label3D.new()
	_reading.font = UiTheme.display_font()
	_reading.font_size = 128
	_reading.pixel_size = 0.021
	_reading.outline_size = 40
	_reading.modulate = Color("8fdcff")
	_reading.outline_modulate = Color("241d24")
	_reading.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_reading.no_depth_test = true
	_reading.top_level = true
	add_child(_reading)
	var dot := SphereMesh.new()
	dot.radius = 0.34
	dot.height = 0.68
	dot.radial_segments = 10
	dot.rings = 5
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = dot
	many.instance_count = 32
	_dots = MultiMeshInstance3D.new()
	_dots.multimesh = many
	_dots.material_override = _paint(Color("fff7e0", 0.85))
	_dots.top_level = true
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dots)
	# The ball shows through whatever hides it. A little larger than the ball, so that it never covers it.
	var ghost := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = _radius * 1.05
	sphere.height = _radius * 2.1
	ghost.mesh = sphere
	var glow := _paint(Color(1.0, 0.85, 0.3, 0.6))
	glow.no_depth_test = false
	glow.depth_test = BaseMaterial3D.DEPTH_TEST_INVERTED
	ghost.material_override = glow
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.mesh.add_child(ghost)

## Open to the sky, like a seat at a fairground, so everybody can see who is responsible.
func _build_cab() -> void:
	var k := MeshKit.new()
	var yellow := Site.YELLOW
	k.box(Vector3(2.5, 0.3, 2.3), Vector3(0, 0.15, 0), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.05)
	k.box(Vector3(2.1, 0.6, 1.9), Vector3(0, 0.6, 0), yellow, MeshKit.Pattern.PLAIN, 0.1)
	k.box(Vector3(2.14, 0.2, 1.94), Vector3(0, 0.45, 0), Color.WHITE, MeshKit.Pattern.HAZARD, 0.03)
	k.box(Vector3(0.9, 0.2, 0.6), Vector3(0, 0.2, 1.3), Site.INK, MeshKit.Pattern.PLAIN, 0.04)
	k.box(Vector3(0.22, 1.1, 0.95), Vector3(0.62, 1.35, 0), Site.RED, MeshKit.Pattern.PLAIN, 0.09)
	for z in [-0.88, 0.88]:
		k.box(Vector3(0.1, 2.2, 0.1), Vector3(0.95, 1.95, z), Site.INK, MeshKit.Pattern.PLAIN, 0.02)
	k.box(Vector3(1.0, 0.1, 2.1), Vector3(0.6, 3.05, 0), Site.RED, MeshKit.Pattern.PLAIN, 0.04)
	k.box(Vector3(0.5, 0.5, 1.7), Vector3(-0.82, 1.1, 0), Site.INK, MeshKit.Pattern.PLAIN, 0.07)
	for z in [-0.6, 0.0, 0.6]:
		k.ball(Vector3.ONE * 0.06, Vector3(-0.8, 1.37, z), [Site.RED, yellow, Color("6fe3b4")][int(z / 0.6) + 1], 10)
	k.box(Vector3(1.4, 0.16, 0.3), Vector3(1.7, 0.5, 0), yellow, MeshKit.Pattern.PLAIN, 0.03)
	var m := MeshInstance3D.new()
	m.mesh = k.commit()
	m.position = CAB
	add_child(m)
	for z in [-0.35, 0.35]:
		var lever := Node3D.new()
		lever.position = Vector3(-0.72, 1.35, z)
		m.add_child(lever)
		var stick := MeshInstance3D.new()
		stick.mesh = MeshKit.new().cylinder(0.035, 0.5, Vector3(0, 0.25, 0), Color("d5dde2"), MeshKit.Pattern.PLAIN, 8) \
				.ball(Vector3.ONE * 0.09, Vector3(0, 0.52, 0), Site.RED, 12).commit()
		lever.add_child(stick)
		_levers.append(lever)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.GROUND | Layers.PICK
	body.collision_mask = 0
	body.position = CAB
	add_child(body)
	for spec in [[Vector3(2.1, 0.9, 1.9), Vector3(0, 0.45, 0)], [Vector3(0.22, 1.1, 0.95), Vector3(0.62, 1.35, 0)]]:
		Elevator._add_box(body, spec)
	var sign_ := Label3D.new()
	sign_.text = "QUALIFIED\nOPERATORS ONLY"
	sign_.font = UiTheme.display_font()
	sign_.font_size = 40
	sign_.pixel_size = 0.0058
	sign_.outline_size = 0
	sign_.modulate = Site.INK
	sign_.position = Vector3(0, 0.76, 0.965)
	m.add_child(sign_)


func _build_tower() -> void:
	var yellow := Site.YELLOW
	var k := MeshKit.new()
	k.box(Vector3(4.0, 1.0, 4.0), Vector3(0, 0.5, 0), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.08)
	for x in [-0.8, 0.8]:
		for z in [-0.8, 0.8]:
			k.box(Vector3(0.22, TALL, 0.22), Vector3(x, TALL * 0.5, z), yellow, MeshKit.Pattern.PLAIN, 0.02)
	for i in int(TALL / 2.9) - 1:
		var tilt := Basis(Vector3.BACK, 0.98 if i % 2 else -0.98)
		for z in [-0.8, 0.8]:
			k.box(Vector3(3.0, 0.13, 0.13), Vector3(0, 2.6 + i * 2.9, z), yellow, MeshKit.Pattern.PLAIN, 0.01, tilt)
	var tower := MeshInstance3D.new()
	tower.mesh = k.commit()
	tower.position = BASE
	add_child(tower)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.GROUND
	body.collision_mask = 0
	for spec in [[Vector3(4, 1, 4), Vector3(0, 0.5, 0)], [Vector3(1.8, TALL, 1.8), Vector3(0, TALL * 0.5, 0)]]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[0]
		cs.shape = box
		cs.position = spec[1]
		body.add_child(cs)
	body.position = BASE
	add_child(body)
	_jib = Node3D.new()
	_jib.position = BASE + Vector3(0, TALL, 0)
	add_child(_jib)
	k = MeshKit.new()
	var out := REACH.y + 2.0
	for x in [-0.5, 0.5]:
		k.box(Vector3(0.22, 0.22, out + 10.0), Vector3(x, 0.4, out * 0.5 - 5.0), yellow, MeshKit.Pattern.PLAIN, 0.03)
	k.box(Vector3(0.2, 0.2, out + 6.0), Vector3(0, 1.7, out * 0.5 - 5.0), yellow, MeshKit.Pattern.PLAIN, 0.03)
	for i in int(out / 2.0):
		var tilt := Basis(Vector3.RIGHT, 0.86 if i % 2 else -0.86)
		k.box(Vector3(0.12, 0.12, 1.9), Vector3(0, 1.05, 1.0 + i * 2.0), yellow, MeshKit.Pattern.PLAIN, 0.01, tilt)
	k.box(Vector3(2.4, 2.4, 2.4), Vector3(1.6, -0.6, 0.6), Site.RED, MeshKit.Pattern.PLAIN, 0.2)
	k.box(Vector3(2.0, 1.0, 0.1), Vector3(1.6, -0.4, 1.82), Color("8fd0de"), MeshKit.Pattern.PLAIN, 0.05)
	k.box(Vector3(2.2, 2.4, 3.0), Vector3(0, -0.4, -8.2), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.1)
	k.box(Vector3(0.3, 4.4, 0.3), Vector3(0, 2.4, 0), yellow, MeshKit.Pattern.PLAIN, 0.03)
	var arm := MeshInstance3D.new()
	arm.mesh = k.commit()
	_jib.add_child(arm)
	_carriage = MeshInstance3D.new()
	_carriage.mesh = MeshKit.new().box(Vector3(1.5, 0.5, 1.4), Vector3(0, 0.15, 0), Site.RED, MeshKit.Pattern.PLAIN, 0.08).commit()
	_jib.add_child(_carriage)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = MeshKit.new().cylinder(0.1, 1.0, Vector3.ZERO, Color("2a2530"), MeshKit.Pattern.PLAIN, 8).commit()
	many.instance_count = LINKS
	_cable = MultiMeshInstance3D.new()
	_cable.multimesh = many
	_cable.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 90, 120))
	_cable.top_level = true
	_block = MeshInstance3D.new()
	k = MeshKit.new()
	k.box(Vector3(0.8, 1.0, 0.5), Vector3(0, 0.35, 0), yellow, MeshKit.Pattern.HAZARD, 0.08)
	k.cylinder(0.42, 0.6, Vector3(0, 0.45, 0), Site.INK, MeshKit.Pattern.PLAIN, 16, Basis(Vector3.RIGHT, PI * 0.5))
	k.cylinder(0.2, 0.4, Vector3(0, -0.3, 0), Site.INK, MeshKit.Pattern.PLAIN, 10)
	_block.mesh = k.commit()
	_block.top_level = true
	add_child(_block)
	_chain = MeshInstance3D.new()
	_chain.mesh = MeshKit.new().cylinder(0.16, 1.0, Vector3.ZERO, Color("56616e"), MeshKit.Pattern.PLAIN, 8).commit()
	_chain.top_level = true
	add_child(_chain)
	add_child(_cable)

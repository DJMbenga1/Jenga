class_name LooseBody
extends RigidBody3D
## Anything heavy that moves: falling clusters, furniture, rubble, the bowling ball.
## Reports hard impacts and remembers what it rests on, so its weight reaches the structure.

const IMPACT_SPEED := 1.8
## Loose things grinding against each other in a heap hurt nobody below this.
const GRIND_SPEED := 3.0
const LOOK_EVERY := 8
## Ticks. Anything that can fall asleep does so well before.
const DEAF_AFTER := 60

var building: Building
var hp: float = 1.0
var max_hp: float = 1.0
var label: String = ""
var value: int = 0
var material_id: String = "wood"
var credited: bool = false
## Body -> contact point (world). Survives sleep, unlike the engine's contact list.
var supports: Dictionary = {}

## True for things so heavy that they break everything they touch at once, not just the hardest contact.
var crushing: bool = false
## Vehicles hit harder than their weight says: they have an engine behind them.
var ram: float = 1.0
## Share of its impact energy that reaches what it hits. A sofa gives, a girder does not.
var hard: float = 1.0

## Sent by Corporate Assistance, which takes it back afterwards.
var company: bool = false

## {"radius", "damage", "push", "burst_speed"} for things that explode when they break or hit hard.
var blast: Dictionary = {}

## Who carries this, and who holds the other end.
var carrier: Worker
var helpers: Array[Worker] = []
## Last worker to throw it. Kept so later milestones can credit direct hits.
var thrown_by: Worker

## Network: its number, the same on every computer, and what has been said about it last.
var net_id: int = 0
var net_hp: float = 0.0
var net_left: int = 0
var net_place := Vector3.INF
var net_turn := Quaternion.IDENTITY
## Simulated by another computer: it goes where that says, but can be pointed at and picked up like any other.
var ghost: bool = false
## What it takes to make another one like it: a kind and whatever that needs. Empty for one of a kind.
var recipe: Array = []

var previous_velocity := Vector3.ZERO
var previous_spin := Vector3.ZERO
var _quiet: float = 0.0
var _look: int = randi() % LOOK_EVERY
var _reports: int = 0
var _slow_for: int = 0

static var _skins: Dictionary = {}


## How many contacts to report, except while lying in a heap.
func report(contacts: int) -> void:
	_reports = contacts
	max_contacts_reported = contacts


## About to be thrown: its very next contact counts.
func alert() -> void:
	_slow_for = 0
	if max_contacts_reported < _reports:
		max_contacts_reported = _reports


func setup_physics(friction: float, bounce: float = 0.05, contacts: int = 6) -> void:
	# Contacts are read in _integrate_forces(). `contact_monitor` is a second bookkeeping, for signals, and
	# costs a pile of rubble a third of its time. Whoever listens to body_entered switches it on.
	report(contacts)
	var mat := PhysicsMaterial.new()
	mat.friction = friction
	mat.bounce = bounce
	physics_material_override = mat
	can_sleep = true
	# Stacks of debris should come to rest instead of simmering.
	linear_damp = 0.05
	angular_damp = 0.35


## Something props it up, or it props up something.
func is_fixed() -> bool:
	return freeze and not ghost


func pace() -> Vector3:
	return previous_velocity if ghost else linear_velocity


func become_puppet() -> void:
	ghost = true
	report(0)
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	set_physics_process(false)


## Grip, spring, weight of the blow and air resistance as data/structure.json has them for this material.
func set_material(id: String, contacts: int, bounce := -1.0) -> void:
	var d := Tuning.material(id)
	material_id = id
	hard = d["hard"]
	setup_physics(0.5, 0.0, contacts)
	physics_material_override = skin(d["friction"], bounce if bounce >= 0.0 else float(d["bounce"]))
	linear_damp = d["drag"]
	angular_damp = d["spin_drag"]


static func skin(friction: float, bounce: float) -> PhysicsMaterial:
	var key := Vector2(friction, bounce)
	if not _skins.has(key):
		var mat := PhysicsMaterial.new()
		mat.friction = friction
		mat.bounce = bounce
		_skins[key] = mat
	return _skins[key]


func velocity_at(point: Vector3) -> Vector3:
	return previous_velocity + previous_spin.cross(point - global_position)


## Where a colleague should stand to take the other end.
func helper_spot(w: Worker) -> Vector3:
	var from := carrier if is_instance_valid(carrier) else w
	var away := global_position - from.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else from.facing
	var spot := global_position + away * (Worker.reach_of(self, away) + 0.4)
	spot.y = w.global_position.y
	return spot


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_quiet -= state.step
	_look += 1
	# Contacts are the dearest thing about a pile of debris, already for the engine to collect. Whoever is
	# fast enough to hurt something looks every tick, everybody else now and then to see what they rest on.
	# A piece that has been simmering in a heap for a while knows that and stops reporting until it moves.
	# (Not back and forth: every change of this setting wakes the body up.)
	if not crushing:
		var slow := previous_velocity.length_squared() < 1.5 and previous_spin.length_squared() < 1.5 \
				and state.linear_velocity.length_squared() < 1.5
		_slow_for = _slow_for + 1 if slow else 0
		var deaf := max_contacts_reported < _reports
		if deaf and not slow:
			max_contacts_reported = _reports
		elif slow and not deaf and _slow_for > DEAF_AFTER and not supports.is_empty():
			max_contacts_reported = 0
			deaf = true
		if deaf or (slow and _look % LOOK_EVERY != 0):
			previous_velocity = state.linear_velocity
			previous_spin = state.angular_velocity
			return
	var count := state.get_contact_count()
	if count > 0:
		supports.clear()
		var hardest := IMPACT_SPEED
		var hit := -1
		var small := self is RubbleBody  # Debris hitting debris is only noise.
		var center := state.transform.origin
		for i in count:
			var other := state.get_contact_collider_object(i)
			if other == null:
				continue
			var point := state.get_contact_collider_position(i)
			var normal := state.get_contact_local_normal(i)
			if normal.y > 0.35 or (absf(normal.y) > 0.35 and point.y < center.y):
				supports[other] = point
			if _quiet <= 0.0 and not (small and other is RubbleBody):
				var rel := velocity_at(point)
				if other is RigidBody3D:
					rel -= (other as RigidBody3D).linear_velocity
				var speed := absf(rel.dot(normal))
				if crushing and speed > IMPACT_SPEED and building != null:
					hit = i
					building.queue_impact(self, other, point, speed, state.get_contact_local_shape(i))
				elif speed > hardest and (speed > GRIND_SPEED or not other is LooseBody):
					hardest = speed
					hit = i
		if hit >= 0 and building != null:
			_quiet = 0.0 if crushing else 0.08
			if not crushing:
				building.queue_impact(self, state.get_contact_collider_object(hit),
						state.get_contact_collider_position(hit), hardest,
						state.get_contact_local_shape(hit))
	elif not sleeping:
		supports.clear()
	previous_velocity = state.linear_velocity
	previous_spin = state.angular_velocity

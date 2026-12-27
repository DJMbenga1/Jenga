class_name LooseBody
extends RigidBody3D
## Anything heavy that moves: falling clusters, furniture, rubble, the bowling ball.
## Reports hard impacts and remembers what it rests on, so its weight reaches the structure.

const IMPACT_SPEED := 1.8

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

## Who carries this, and who holds the other end.
var carrier: Worker
var helpers: Array[Worker] = []
## Last worker to throw it. Kept so later milestones can credit direct hits.
var thrown_by: Worker

var previous_velocity := Vector3.ZERO
var previous_spin := Vector3.ZERO
var _quiet: float = 0.0


func setup_physics(friction: float, bounce: float = 0.05, contacts: int = 6) -> void:
	contact_monitor = contacts > 0
	max_contacts_reported = contacts
	var mat := PhysicsMaterial.new()
	mat.friction = friction
	mat.bounce = bounce
	physics_material_override = mat
	can_sleep = true
	# Stacks of debris should come to rest instead of simmering.
	linear_damp = 0.05
	angular_damp = 0.35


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
	var count := state.get_contact_count()
	if count > 0:
		supports.clear()
		var hardest := IMPACT_SPEED
		var hit := -1
		var center := state.transform.origin
		for i in count:
			var other := state.get_contact_collider_object(i)
			if other == null:
				continue
			var point := state.get_contact_collider_position(i)
			var normal := state.get_contact_local_normal(i)
			if normal.y > 0.35 or (absf(normal.y) > 0.35 and point.y < center.y):
				supports[other] = point
			if _quiet <= 0.0:
				var rel := velocity_at(point)
				if other is RigidBody3D:
					rel -= (other as RigidBody3D).linear_velocity
				var speed := absf(rel.dot(normal))
				if crushing and speed > IMPACT_SPEED and building != null:
					hit = i
					building.queue_impact(self, other, point, speed, state.get_contact_local_shape(i))
				elif speed > hardest:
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

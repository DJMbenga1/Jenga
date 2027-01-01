class_name Excavator
extends Vehicle
## Clears up instead of knocking down. The bucket on its long arm swallows debris, fallen sections and furniture,
## which then no longer weigh on the floors, and empties them into a skip. It folds up at a wall instead of going
## through it. Taking things away is not destroying them, so nobody scores for it.

## Something went into the bucket, or out of it into the skip.
signal scooped(at: Vector3, kg: float)
signal tipped(at: Vector3)
signal bit(at: Vector3)

const PIVOT := Vector3(0, 0.75, 0.55)
const BOOM := 4.6
const STICK := 3.9

## Kilograms in the bucket.
var haul: float = 0.0
var skips: Array[DebrisSkip] = []

var _boom: Node3D
var _stick: Node3D
var _bucket: Node3D
var _heap: MeshInstance3D
var _far: float = 4.4
var _curl: float = 0.0


func _fit_out() -> void:
	mesh.mesh = VehicleArt.excavator()
	_boom = Node3D.new()
	_stick = Node3D.new()
	_bucket = Node3D.new()
	for n: Array in [[_boom, VehicleArt.arm(BOOM, 0.34)], [_stick, VehicleArt.arm(STICK, 0.26)], [_bucket, VehicleArt.bucket()]]:
		_front.add_child(n[0])
		(n[0] as Node3D).add_child(_mesh(n[1]))
	_heap = _mesh(VehicleArt.heap())
	_heap.position = Vector3(0, 0.12, 0.45)
	_heap.scale = Vector3.ONE * 0.01
	_bucket.add_child(_heap)


## How far ahead the bucket may be at this height with the arm at full stretch.
func _stretch() -> float:
	var up := lift - ride_height() - PIVOT.y
	var most := BOOM + STICK - 0.35
	return clampf(sqrt(maxf(0.0, most * most - up * up)) + PIVOT.z, 2.2, 5.0)


func _place_front() -> void:
	_reach = _far
	if _bucket == null:
		return
	var goal := Vector3(0, lift - ride_height(), _far)
	var to := goal - PIVOT
	var far := clampf(to.length(), 1.2, BOOM + STICK - 0.05)
	var up := atan2(to.y, to.z)
	var a := acos(clampf((BOOM * BOOM + far * far - STICK * STICK) / (2.0 * BOOM * far), -1.0, 1.0))
	var elbow := PIVOT + Vector3(0, sin(up + a), cos(up + a)) * BOOM
	_boom.position = PIVOT
	_boom.basis = Basis(Vector3.RIGHT, -(up + a))
	_stick.position = elbow
	var down := goal - elbow
	_stick.basis = Basis(Vector3.RIGHT, -atan2(down.y, down.z))
	_bucket.position = goal
	_bucket.basis = Basis(Vector3.RIGHT, 0.35 - _curl)


func net_state() -> Array:
	return super() + [haul, _far, _curl]


func net_apply(s: Array) -> void:
	haul = s[11]
	_far = s[12]
	_curl = s[13]
	var full := clampf(haul / float(_d["load"]), 0.0, 1.0)
	_heap.scale = Vector3(1.0, 0.35 + 0.75 * full, 1.0) if haul > 0.0 else Vector3.ONE * 0.01
	super(s)


func tip() -> Vector3:
	return global_transform * Vector3(0, lift - ride_height() + 0.1, _far + 0.5)


func send_home() -> void:
	haul = 0.0
	_far = 4.4
	super()


func room() -> float:
	return maxf(0.0, float(_d["load"]) - haul)


func is_full() -> bool:
	return room() < 150.0


## The skip the bucket hangs over, or null.
func skip_near() -> DebrisSkip:
	for s in skips:
		if s.takes(tip()):
			return s
	return null


func _work(delta: float) -> void:
	_fold(delta)
	var on := is_busy() and pilot.input.use and pilot.operating_for > 0.4
	spin = 0.0
	var skip := skip_near()
	var dumping := on and haul > 0.0 and skip != null
	_curl = lerpf(_curl, 1.5 if dumping else (-0.55 if haul > 0.0 and not on else 0.0), 1.0 - exp(-7.0 * delta))
	var full := clampf(haul / float(_d["load"]), 0.0, 1.0)
	_heap.scale = _heap.scale.lerp(Vector3(1.0, 0.35 + 0.75 * full, 1.0) if haul > 0.0 else Vector3.ONE * 0.01, 1.0 - exp(-9.0 * delta))
	_tick -= delta
	if not on or _tick > 0.0:
		return
	_tick = 0.1
	if dumping:
		var out := minf(haul, float(_d["dump"]) * 0.1)
		haul -= out
		skip.fill(out)
		tipped.emit(tip() + Vector3(0, -0.6, 0))
	else:
		_scoop()


## The arm gives way to the building, so that clearing up does not add to what has to be cleared up.
func _fold(delta: float) -> void:
	var want := _stretch()
	var from := global_transform * Vector3(0, lift - ride_height() + 0.2, 1.6)
	var ahead := global_basis.z
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + ahead * (want - 0.7), Layers.MEMBER))
	if not hit.is_empty():
		want = clampf(1.6 + from.distance_to(hit["position"]) - 0.9, 2.0, want)
	_far = move_toward(_far, want, 7.0 * delta)
	_place_front()


## Whether the bucket takes this at all, now or in pieces.
func takes(b: LooseBody) -> bool:
	if b == self or b is Vehicle or b.building == null or b.crushing or b.company or b.freeze or is_instance_valid(b.carrier):
		return false
	# The inspector does not go into the skip.
	return not b is ClusterBody or not Array((b as ClusterBody).member_ids).any(func(id: int) -> bool:
			return building.graph.members[id].kind == "platform")


func _scoop() -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = _d["scoop"]
	q.shape = s
	q.transform = Transform3D(Basis(), tip())
	q.collision_mask = Layers.LOOSE | Layers.RUBBLE | Layers.WORKER
	q.exclude = [get_rid()]
	var taken := 0
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 24):
		var other: Object = hit["collider"]
		if other is Worker and other != pilot:
			if (other as Worker).body_position().distance_to(tip()) < 1.3:
				(other as Worker).knock(global_basis.z * 3.0 + Vector3.UP * 7.0, 1.4)
			continue
		if not other is LooseBody or not takes(other) or taken >= 3:
			continue
		var b := other as LooseBody
		if b.mass > float(_d["big"]):
			building.damage_loose(b, float(_d["claw"]), tip())
			bit.emit(tip())
			taken += 1
		elif b.mass <= room():
			_swallow(b)
			taken += 1


func _swallow(b: LooseBody) -> void:
	haul += b.mass
	scooped.emit(b.global_position, b.mass)
	var picture: MeshInstance3D = (b as RubbleBody).mesh if b is RubbleBody else ((b as PropBody).mesh if b is PropBody else null)
	if is_instance_valid(picture):
		picture.reparent(_bucket)
		var t := picture.create_tween().set_parallel()
		t.tween_property(picture, "position", Vector3(0, 0.3, 0.4), 0.22)
		t.tween_property(picture, "scale", picture.scale * 0.25, 0.22)
		t.chain().tween_callback(picture.queue_free)
	building.wake_near(b.global_position, 1.5)
	if b is RubbleBody:
		building.loose.erase(b)
		(b as RubbleBody).retire()
	else:
		building.remove_loose(b)

class_name Slicks
extends Node3D
## Gasoline on the floor. Anybody who walks through it, from either crew, leaves on their back. It stays for the
## other team's turn as well, unless something sets it off.

var world: GameWorld
## {"at", "host", "node", "age" in turns, "fire" seconds until it goes up, or -1}
var puddles: Array[Dictionary] = []

var _d: Dictionary = Tuning.equipment("spill")
var _falling: Array = []
var _look: float = 0.0
static var _mesh: ArrayMesh


func setup(w: GameWorld) -> void:
	world = w
	w.building.exploded.connect(func(at: Vector3, radius: float) -> void:
		for p in puddles:
			if (p["at"] as Vector3).distance_to(at) < radius + 1.0:
				_light(p))


## Lets some go at `from`. It lands on whatever is below.
func pour(from: Vector3, skip: Array[RID]) -> void:
	world.effects.drip(from)
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 90, 0), Layers.GROUND | Layers.MEMBER)
	q.exclude = skip
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.7:
		_falling.append([sqrt((from.y - hit["position"].y) / 7.0), hit["position"], hit["collider"]])


## A flame close by.
func light_near(at: Vector3, radius: float) -> void:
	for p in puddles:
		if (p["at"] as Vector3).distance_to(at) < radius + float(_d["radius"]):
			_light(p)


## Whether a place on some floor is covered.
func covers(p: Vector3, margin := 0.0) -> bool:
	for s in puddles:
		var to: Vector3 = p - s["at"]
		if absf(to.y) < 0.6 and Vector2(to.x, to.z).length() < float(_d["radius"]) + margin:
			return true
	return false


func next_turn() -> void:
	for p in puddles.duplicate():
		p["age"] += 1
		if p["age"] >= int(_d["turns"]):
			_remove(p)


func _physics_process(delta: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		_falling[i][0] -= delta
		if _falling[i][0] <= 0.0:
			var f: Array = _falling.pop_at(i)
			if is_instance_valid(f[2]):
				_land(f[1], f[2])
	if puddles.is_empty():
		return
	_look -= delta
	if _look <= 0.0:
		_look = 0.25
		for p in puddles.duplicate():
			var host: Variant = p["host"]
			if not is_instance_valid(host) or (host is MemberBody and not (host as MemberBody).member.is_intact()):
				_remove(p)
	for p in puddles.duplicate():
		if p["fire"] >= 0.0:
			p["fire"] -= delta
			if p["fire"] < 0.0:
				_burn(p)
	for w in world.everybody:
		if w.steady() and covers(w.global_position):
			w.slide_out()


func _land(at: Vector3, host: Node3D) -> void:
	# On top of an old one it only makes that one fresh.
	for p in puddles:
		if (p["at"] as Vector3).distance_to(at) < float(_d["radius"]) * 0.4:
			p["age"] = 0
			return
	if puddles.size() >= int(_d["most"]):
		_remove(puddles[0])
	var n := MeshInstance3D.new()
	n.mesh = _shape()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	n.global_position = at + Vector3(0, 0.012 + (puddles.size() % 7) * 0.004, 0)
	n.rotation.y = randf() * TAU
	n.scale = Vector3(0.2, 1, 0.2)
	var r := float(_d["radius"])
	n.create_tween().tween_property(n, "scale", Vector3(r, 1, r), 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	puddles.append({"at": at, "host": host, "node": n, "age": 0, "fire": -1.0})
	world.effects.sfx.play("splash", at, -9.0, 0.8, 0.1)


static func _shape() -> ArrayMesh:
	if _mesh == null:
		var k := MeshKit.new()
		for ring in [[1.0, "2b2140"], [0.8, "5b3c86"], [0.62, "2f8c93"], [0.45, "c0568f"], [0.28, "2b2140"]]:
			var size: float = ring[0]
			for i in 3:
				var a := i * TAU / 3.0 + size * 4.0
				k.cylinder(size * 0.72, 0.01, Vector3(cos(a) * size * 0.26, 0.006 * (1.0 - size), sin(a) * size * 0.26), Color(ring[1]), 0, 22)
		_mesh = k.commit()
	return _mesh


func _light(p: Dictionary) -> void:
	if p["fire"] < 0.0:
		p["fire"] = randf_range(0.06, 0.16)


## Burns off in one go: a bright moment for everybody on it, and no harm to the building.
func _burn(p: Dictionary) -> void:
	var at: Vector3 = p["at"]
	var r := float(_d["radius"])
	_remove(p)
	world.effects.fire(at + Vector3(0, 0.3, 0), 9, r * 0.8, 1.3)
	world.effects.sfx.play("explosion", at, -16.0, 1.9, 0.08)
	for other in puddles:
		if (other["at"] as Vector3).distance_to(at) < r * 2.3:
			_light(other)
	for w in world.everybody:
		if w.state == Worker.State.NORMAL and w.global_position.distance_to(at) < r:
			w.knock(w.facing * -2.0 + Vector3.UP * 8.0, 1.4)


func _remove(p: Dictionary) -> void:
	puddles.erase(p)
	(p["node"] as Node3D).queue_free()

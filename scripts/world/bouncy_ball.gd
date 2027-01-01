class_name BouncyBall
extends PropBody
## A ball taller than whoever throws it. It comes off everything as fast as it arrived, or faster, never quite in
## the direction one would expect, and leaves a dent. After a while it runs out of air.

signal bounced(at: Vector3)
signal burst(at: Vector3)

## How far from the middle of the building it gets, along x and z.
const REACH := Vector2(23.0, 25.0)

var _d: Dictionary = Tuning.equipment("bouncer")
var _left: float = 0.0
var _wait: float = 0.0
var _announced: bool = false
var bounces: int = 0


static func make() -> BouncyBall:
	var b := BouncyBall.new()
	var r := float(b._d["radius"])
	b.item = "bouncer"
	b.name = "bouncy_ball"
	b.label = b._d["label"]
	b.size = Vector3.ONE * r * 2.0
	b.mass = b._d["mass"]
	b.max_hp = 0.0
	b._left = b._d["seconds"]
	b.set_material("fabric", 6, 0.95)
	b.collision_layer = Layers.LOOSE | Layers.PICK
	b.collision_mask = Layers.GROUND | Layers.MEMBER | Layers.LOOSE
	b.angular_damp = 0.05
	b.linear_damp = 0.0
	b.continuous_cd = true
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = r
	cs.shape = sphere
	b.add_child(cs)
	b.mesh = MeshInstance3D.new()
	b.mesh.mesh = ball_mesh(r)
	b.add_child(b.mesh)
	return b


static func ball_mesh(r: float) -> ArrayMesh:
	var k := MeshKit.new()
	k.ball(Vector3.ONE * r, Vector3.ZERO, Color("ff5fa2"), 28)
	for i in 3:
		var t := Basis(Vector3.UP, i * PI / 3.0) * Basis(Vector3.RIGHT, PI * 0.5)
		k.cylinder(r * 1.012, r * 0.13, Vector3.ZERO, Color("fff2d6") if i % 2 == 0 else Color("4fc3e0"), 0, 36, t)
	return k.commit()


func _ready() -> void:
	if building != null:
		building.incoming += 1
		_announced = true


func _exit_tree() -> void:
	if _announced and get_parent() is Building:
		(get_parent() as Building).incoming -= 1
	_announced = false


func is_running() -> bool:
	return _left > 0.0


func _physics_process(delta: float) -> void:
	if building == null:
		return
	_left -= delta
	_wait -= delta
	if _left <= 0.0:
		burst.emit(global_position)
		building.remove_loose(self)
		return
	sleeping = false
	alert()
	# Whoever is in the way joins in.
	for w: Worker in building.workers:
		var to := w.body_position() + Vector3(0, 0.7, 0) - global_position
		if to.length() < size.x * 0.5 + 0.55 and not w.is_down() and _left < float(_d["seconds"]) - 0.5:
			w.knock(to.normalized() * 6.0 + linear_velocity * 0.45 + Vector3.UP * 4.0, 1.3)
	_stay_on_site()
	if global_position.y < -4.0:
		_left = 0.0


## The fence is for people. Above it, something like a gust of wind sends the ball back to work.
func _stay_on_site() -> void:
	var out := Vector2(global_position.x / REACH.x, global_position.z / REACH.y)
	if out.length() < 1.0 or linear_velocity.x * out.x + linear_velocity.z * out.y <= 0.0:
		return
	var home := Vector3(-global_position.x, 0, -global_position.z).normalized()
	home = home.rotated(Vector3.UP, randf_range(-0.35, 0.35)) * float(_d["speed"]) * 0.9
	linear_velocity = Vector3(home.x, maxf(linear_velocity.y, 3.0), home.z)
	bounces += 1


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	super(state)
	if building == null or _wait > 0.0 or state.get_contact_count() == 0:
		return
	var normal := Vector3.ZERO
	var hit: Object
	var at := global_position
	for i in state.get_contact_count():
		normal += state.get_contact_local_normal(i)
		if hit == null or state.get_contact_collider_object(i) is MemberBody:
			hit = state.get_contact_collider_object(i)
			at = state.get_contact_collider_position(i)
	normal = normal.normalized() if normal.length() > 0.1 else Vector3.UP
	_wait = 0.09
	bounces += 1
	# Off the surface, and then some way to the side.
	var out := (normal + Vector3(randf() - 0.5, randf() - 0.3, randf() - 0.5) * 1.5).normalized()
	if out.dot(normal) < 0.25:
		out = (out + normal).normalized()
	# The yard is large and the building is what it is for.
	var home := Vector3(-global_position.x, 0, -global_position.z)
	if home.length() > 13.0:
		out = (out + home.normalized() * 1.3).normalized()
	state.linear_velocity = out * float(_d["speed"]) * randf_range(0.85, 1.2)
	state.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 18.0
	_hit.call_deferred(hit, at, -normal)


func _hit(what: Object, at: Vector3, push: Vector3) -> void:
	if building == null or not is_instance_valid(what):
		return
	bounced.emit(at)
	mesh.scale = Vector3(1.2, 0.72, 1.2)
	create_tween().tween_property(mesh, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if what is MemberBody:
		building.damage_member((what as MemberBody).member.id, float(_d["damage"]), at, push * 4.0)
	elif what is LooseBody and (what as LooseBody).building != null:
		building.damage_loose(what, float(_d["damage"]), at, push * minf((what as LooseBody).mass, 400.0) * 5.0)

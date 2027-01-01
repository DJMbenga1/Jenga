class_name GuidedMissile
extends Projectile
## The demolisher's javelin. Climbs, swings round to the side of the building it was sent to and comes down on
## the exact point aimed at. As long as whoever fired it holds the button, it follows their pointer.

var pilot: Worker
var target := Vector3.ZERO
var _d: Dictionary = Tuning.equipment("javelin")
## Corners still to fly round before it goes for the target.
var _way: Array[Vector3] = []
var _dot: MeshInstance3D


static func missile_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	var ahead := Basis(Vector3.RIGHT, PI * 0.5)
	k.cylinder(0.17, 1.3, Vector3.ZERO, Color("6f8f4e"), 0, 16, ahead)
	k.cylinder(0.175, 0.12, Vector3(0, 0, 0.35), Color("f5b82e"), 0, 16, ahead)
	k.cylinder(0.17, 0.3, Vector3(0, 0, 0.8), Color("241d24"), 0, 16, ahead, 0.08)
	k.ball(Vector3.ONE * 0.09, Vector3(0, 0, 0.95), Color("ff5a48"), 10)
	for row in [[-0.5, 0.34], [0.05, 0.24]]:
		for i in 4:
			var t := Basis(Vector3.BACK, i * PI * 0.5 + PI * 0.25)
			k.box(Vector3(0.03, row[1], 0.24), t * Vector3(0, 0.26, 0) + Vector3(0, 0, row[0]), Color("e8502e"), 0, 0.01, t)
	return k.commit()


## `normal` is the way the surface aimed at faces.
func send(w: Worker, from: Vector3, at: Vector3, normal: Vector3) -> void:
	pilot = w
	target = at
	lifetime = 16.0
	blast = _d
	smoke = 1.1
	var roof := building.blueprint.roof_height() + 9.0
	var out := Vector3(normal.x, 0, normal.z)
	out = out.normalized() if out.length() > 0.3 else Vector3.ZERO
	var before := at + out * 11.0 + Vector3(0, 7.0, 0)
	if out == Vector3.ZERO:
		before = Vector3(at.x, maxf(at.y + 9.0, roof), at.z) + (from - at).slide(Vector3.UP).limit_length(4.0)
	# Round the building if it is meant for another side of it.
	if out != Vector3.ZERO and out.dot((from - at).normalized()) < 0.15:
		_way.append(Vector3(from.x, roof, from.z))
		_way.append(Vector3(before.x, roof, before.z))
	elif out == Vector3.ZERO:
		_way.append(Vector3(from.x, roof, from.z))
	_way.append(before)
	var away := (from - building.global_position).slide(Vector3.UP).normalized()
	launch(missile_mesh(), from, (Vector3.UP * 3.0 + away * 0.5).normalized() * float(_d["speed"]) * 0.45)


func _ready() -> void:
	_dot = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.6
	ring.rings = 20
	ring.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ff3b2f")
	mat.no_depth_test = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	ring.material = mat
	_dot.mesh = ring
	_dot.top_level = true
	_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dot)


func _steer(delta: float) -> void:
	if is_instance_valid(pilot) and pilot.input.use and pilot.input.aim_valid and pilot.input.aim_body is MemberBody and _age > 0.4:
		target = pilot.input.aim_point
	_dot.global_position = target
	_dot.scale = Vector3.ONE * (1.0 + 0.25 * sin(_age * 14.0))
	while not _way.is_empty() and global_position.distance_to(_way[0]) < 4.5:
		_way.pop_front()
	var goal := target if _way.is_empty() else _way[0]
	var want := (goal - global_position).normalized()
	var now := velocity.normalized()
	var turn := float(_d["turn"]) * (2.2 if _way.is_empty() else 1.0) * delta
	var gap := now.angle_to(want)
	if gap > 0.001:
		var axis := now.cross(want)
		axis = axis.normalized() if axis.length() > 0.001 else Vector3.RIGHT
		now = now.rotated(axis, minf(gap, turn))
	# It takes the corners slowly and the last stretch flat out.
	var top := float(_d["speed"]) * (1.5 if _way.is_empty() and gap < 0.4 else 0.8)
	velocity = now * move_toward(velocity.length(), top, 40.0 * delta)
	basis = Basis.looking_at(-now, Vector3.UP if absf(now.y) < 0.95 else Vector3.RIGHT)

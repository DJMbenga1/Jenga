class_name StickyBomb
extends Node3D
## An adhesive charge on a short fuse. Rides whatever it is stuck to; if that vanishes it drops and sticks again.

signal beeped(at: Vector3)

static var _mesh: ArrayMesh
static var _lamp_on: StandardMaterial3D

## Seconds until it goes off. A shock nearby cuts it short.
var fuse: float = Tuning.equipment("bomb")["fuse"]
var _host: Node3D
var _local := Transform3D.IDENTITY
var _fall: float = 0.0
var _clock: float = 0.0
var _lamp: MeshInstance3D
var _digits: Label3D


static func build_mesh() -> ArrayMesh:
	if _mesh == null:
		var k := MeshKit.new()
		for x in [-0.09, 0.0, 0.09]:
			k.cylinder(0.05, 0.34, Vector3(x, 0.05, 0), Color("e2452f"), 0, 12, Basis(Vector3.RIGHT, PI * 0.5))
		for z in [-0.09, 0.09]:
			k.box(Vector3(0.31, 0.12, 0.035), Vector3(0, 0.05, z), Color("2a2530"), 0, 0.012)
		k.box(Vector3(0.16, 0.06, 0.16), Vector3(0, 0.125, 0), Color("f5b82e"), 0, 0.02)
		_mesh = k.commit()
	return _mesh


## `normal` is the surface it sticks to.
func stick(host: Node3D, at: Vector3, normal: Vector3) -> void:
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	global_transform = Transform3D(Basis(side, up, side.cross(up)), at)
	_host = host
	_local = host.global_transform.affine_inverse() * global_transform


func _ready() -> void:
	var m := MeshInstance3D.new()
	m.mesh = build_mesh()
	add_child(m)
	if _lamp_on == null:
		_lamp_on = StandardMaterial3D.new()
		_lamp_on.albedo_color = Color("ff5136")
		_lamp_on.emission_enabled = true
		_lamp_on.emission = Color("ff3a20")
		_lamp_on.emission_energy_multiplier = 3.0
	_lamp = MeshInstance3D.new()
	_lamp.mesh = MeshKit.new().ball(Vector3.ONE * 0.04, Vector3(0, 0.17, 0), Color.RED, 10).commit(_lamp_on)
	add_child(_lamp)
	_digits = Label3D.new()
	_digits.font = UiTheme.display_font()
	_digits.font_size = 96
	_digits.pixel_size = 0.0075
	_digits.outline_size = 34
	_digits.outline_modulate = Color("241d24")
	_digits.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_digits.no_depth_test = true
	_digits.top_level = true
	add_child(_digits)


func _physics_process(delta: float) -> void:
	# Beeps faster and faster.
	var period := lerpf(0.12, 0.8, clampf(fuse / 5.0, 0.0, 1.0))
	_clock += delta / period
	_lamp.visible = fmod(_clock, 1.0) < 0.45
	if int(_clock) != int(_clock - delta / period):
		beeped.emit(global_position)
	_digits.text = str(maxi(1, ceili(fuse)))
	_digits.modulate = Color("ffcf3a").lerp(Color("ff4a2e"), clampf(1.4 - fuse * 0.4, 0.0, 1.0))
	_digits.global_position = global_position + Vector3(0, 0.75, 0)
	if is_instance_valid(_host) and not _host.is_queued_for_deletion():
		global_transform = _host.global_transform * _local
		_fall = 0.0
		return
	_fall += 12.0 * delta
	var from := global_position
	var to := from + Vector3(0, -_fall * delta - 0.05, 0)
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 0.1, 0), to, Layers.SOLID | Layers.RUBBLE)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position = to
		if to.y < -8.0:
			queue_free()
	else:
		stick(hit["collider"], hit["position"], hit["normal"])

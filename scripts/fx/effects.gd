class_name Effects
extends Node3D
## Dust, chips, blasts and their sounds. Listens to the building; changes nothing in it.

signal shake(amount: float)

const MAX_BURSTS := 44

var sfx: Sfx
var _live: int = 0
var _puff_mesh: SphereMesh
var _chip_mesh: BoxMesh
var _groan_wait: float = 0.0
var _footprint := Rect2()


func _ready() -> void:
	_puff_mesh = SphereMesh.new()
	_puff_mesh.radial_segments = 10
	_puff_mesh.rings = 6
	var soft := StandardMaterial3D.new()
	soft.vertex_color_use_as_albedo = true
	soft.roughness = 1.0
	soft.metallic_specular = 0.0
	soft.emission_enabled = true
	soft.emission = Color(0.25, 0.23, 0.2)
	_puff_mesh.material = soft
	_chip_mesh = BoxMesh.new()
	_chip_mesh.size = Vector3(0.17, 0.11, 0.14)
	var chip := StandardMaterial3D.new()
	chip.vertex_color_use_as_albedo = true
	chip.vertex_color_is_srgb = true
	chip.roughness = 0.9
	_chip_mesh.material = chip


func watch(b: Building) -> void:
	_footprint = b.blueprint.footprint
	b.impact.connect(_on_impact)
	b.shattered.connect(_on_shattered)
	b.cracked.connect(_on_cracked)
	b.exploded.connect(_on_exploded)


func puff(at: Vector3, amount: int, spread: float, size: float, color := Color("e9dcc4"), life := 1.1) -> void:
	_burst(_puff_mesh, at, amount, spread, size, color, life, 0.35, Vector3(0, 0.5, 0), spread * 1.3)


func chips(at: Vector3, amount: int, color: Color, speed := 3.2) -> void:
	_burst(_chip_mesh, at, amount, 0.25, 1.0, color, 0.9, 1.0, Vector3(0, -11.0, 0), speed)


func _burst(mesh: Mesh, at: Vector3, amount: int, spread: float, size: float, color: Color, life: float,
		end_scale: float, pull: Vector3, speed: float) -> void:
	if _live >= MAX_BURSTS:
		return
	_live += 1
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = maxi(2, amount)
	p.one_shot = true
	p.explosiveness = 0.92
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = spread * 0.5
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.damping_min = 1.2
	p.damping_max = 2.6
	p.gravity = pull
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(0.18, 1.0))
	curve.add_point(Vector2(1.0, 0.0 if end_scale < 1.0 else 0.5))
	p.scale_amount_curve = curve
	p.angular_velocity_max = 300.0
	p.color = color
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.25).timeout.connect(func() -> void:
		_live -= 1
		p.queue_free())


func _on_impact(at: Vector3, energy: float, material: String) -> void:
	if energy > 60.0:
		sfx.play("break_concrete", at, clampf(-14.0 + log(energy) * 2.2, -8.0, 2.0), 0.85, 0.09)
		puff(at, 10, 2.6, 1.8)
		shake.emit(clampf(energy / 1500.0, 0.05, 0.4))
	elif energy > 3.0:
		sfx.play("thud" if material != "wood" else "hit_wood", at, clampf(-16.0 + log(energy) * 3.0, -14.0, -3.0), 1.0, 0.07)
		puff(at, 4, 0.8, 0.65)
	elif energy > 0.15:
		sfx.play("knock", at, clampf(-14.0 + energy * 3.0, -14.0, -6.0), 1.1, 0.08)


func _on_shattered(at: Vector3, size: Vector3, material: String, tint: Color) -> void:
	var big := size.length() > 3.0
	match material:
		"glass":
			sfx.play("break_glass", at, -3.0, 1.0, 0.06)
			chips(at, 22, Color("d4f4fa"), 4.0)
			return
		"wood":
			sfx.play("break_wood", at, -1.0, 1.0, 0.06)
		"steel":
			sfx.play("hit_steel", at, 0.0, 0.8, 0.06)
		_:
			sfx.play("break_concrete", at, -1.0 if big else -6.0, 1.0, 0.06)
	puff(at, 12 if big else 5, maxf(size.length() * 0.35, 0.4), 1.6 if big else 0.6,
			Color("e9dcc4").lerp(tint, 0.25))
	chips(at, 14 if big else 8, tint)


func _on_cracked(at: Vector3, material: String, severity: float) -> void:
	chips(at, 3 + int(severity * 6.0), Color("d8ccb8"), 1.6)
	if severity > 0.25:
		puff(at - Vector3(0, 0.3, 0), 4, 0.5, 0.4, Color("e9dcc4"), 0.9)
		var id: String = {"wood": "creak", "steel": "groan"}.get(material, "crack")
		sfx.play(id, at, lerpf(-12.0, -2.0, severity), 1.0, 0.16)


func _on_exploded(at: Vector3, radius: float) -> void:
	sfx.play("explosion", at, 2.0, 1.0, 0.0)
	sfx.play("debris", at, -4.0, 1.0, 0.5)
	shake.emit(0.75)
	puff(at, 16, radius * 0.7, 2.6, Color("ffb347"), 0.45)
	puff(at, 9, radius * 0.5, 1.8, Color("fff3c4"), 0.28)
	puff(at + Vector3(0, 0.4, 0), 22, radius * 1.2, 2.7, Color("d8cbb6"), 2.0)
	chips(at, 26, Color("8c7a68"), 8.0)
	_vent(at)
	var flash := OmniLight3D.new()
	flash.light_color = Color("ffb35c")
	flash.light_energy = 14.0
	flash.omni_range = radius * 4.0
	flash.position = at
	add_child(flash)
	var t := create_tween()
	t.tween_property(flash, "light_energy", 0.0, 0.35)
	t.tween_callback(flash.queue_free)


## A blast indoors blows dust and fire out through the nearest walls, so it reads from the street.
func _vent(at: Vector3) -> void:
	var f := _footprint
	if not f.has_point(Vector2(at.x, at.z)):
		return
	for side: Vector3 in [Vector3(f.end.x + 0.4, at.y, at.z), Vector3(f.position.x - 0.4, at.y, at.z),
			Vector3(at.x, at.y, f.end.y + 0.4), Vector3(at.x, at.y, f.position.y - 0.4)]:
		var gap := side.distance_to(at)
		if gap < 12.0:
			var size := remap(gap, 0.0, 12.0, 2.9, 1.1)
			puff(side, 7, size, size, Color("ffb347"), 0.5)
			puff(side + Vector3(0, 0.5, 0), 14, size * 1.4, size, Color("d8cbb6"), 2.2)


## The uneasy silence after a blast: the closer the frame is to its limit, the more it talks.
func unease(delta: float, strain: float, near: Vector3) -> void:
	_groan_wait -= delta * smoothstep(0.55, 1.2, strain)
	if _groan_wait <= 0.0 and strain > 0.6:
		_groan_wait = randf_range(1.6, 4.0)
		var at := near + Vector3(randf_range(-9, 9), randf_range(1, 16), randf_range(-7, 7))
		sfx.play(["creak", "groan", "creak", "crack"].pick_random(), at, lerpf(-14.0, -3.0, clampf(strain - 0.5, 0.0, 1.0)), 0.9, 0.5)
		puff(at, 4, 0.5, 0.28, Color("e9dcc4"), 1.4)

class_name Site
extends Node3D
## The demolition site around the building: a miniature diorama on a tabletop, plus sun and sky.
## Everything here is indestructible company property.

const RED := Color("e8502e")
const BLUE := Color("2b74c9")
const YELLOW := Color("f5b82e")
const ASPHALT := Color("4c4f5c")
const PAVING := Color("cdbfa6")
const DIRT := Color("c9a06a")
const GRASS := Color("86b95a")
const INK := Color("2a2530")
const HALF := Vector2(23.0, 19.0)
const SCAFFOLD_X := Vector2(-8.3, -6.45)
const SCAFFOLD_Z := Vector2(-2.6, 2.6)

## Ladders workers can climb: {"foot": Vector3, "top": float, "out": Vector3 facing the climber}.
var ladders: Array = []
var _kit := MeshKit.new()
var _body: StaticBody3D


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.collision_layer = Layers.GROUND | Layers.PICK
	_body.collision_mask = 0
	var mat := PhysicsMaterial.new()
	mat.friction = 0.9
	_body.physics_material_override = mat
	add_child(_body)
	_ground()
	_fence()
	_van(Vector3(-10.5, 0, 14.2), 0.0, RED)
	_van(Vector3(10.5, 0, 14.2), PI, BLUE)
	_scaffold()
	_street_furniture()
	_neighbours()
	_crane()
	var mesh := MeshInstance3D.new()
	mesh.mesh = _kit.commit()
	add_child(mesh)
	_signs()
	_light()


## Where each team waits and starts its turns.
static func team_spot(team: int, index: int) -> Vector3:
	var side := -1.0 if team == 0 else 1.0
	return Vector3(side * (6.6 + index * 1.15), 0.05, 10.9 + (index % 2) * 0.7)


static func spawn_point() -> Vector3:
	return Vector3(0, 0.05, 8.6)


func _solid(size: Vector3, at: Vector3, basis := Basis()) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = Transform3D(basis, at)
	_body.add_child(cs)


func _block(size: Vector3, at: Vector3, color: Color, pattern := MeshKit.Pattern.PLAIN, bevel := 0.04,
		basis := Basis(), solid := true) -> void:
	_kit.box(size, at, color, pattern, bevel, basis)
	if solid:
		_solid(size, at, basis)


func _ground() -> void:
	_solid(Vector3(HALF.x * 2.0, 2.0, HALF.y * 2.0), Vector3(0, -1.0, 0))
	# Layered earth visible at the cut edge of the diorama.
	_kit.box(Vector3(HALF.x * 2, 0.5, HALF.y * 2), Vector3(0, -0.28, 0), GRASS, MeshKit.Pattern.GRASS, 0.12)
	_kit.box(Vector3(HALF.x * 2 - 0.1, 0.9, HALF.y * 2 - 0.1), Vector3(0, -0.95, 0), Color("a5713f"), MeshKit.Pattern.CONCRETE, 0.1)
	_kit.box(Vector3(HALF.x * 2 - 0.2, 0.9, HALF.y * 2 - 0.2), Vector3(0, -1.8, 0), Color("7d5238"), MeshKit.Pattern.CONCRETE, 0.1)
	_kit.box(Vector3(HALF.x * 2 + 0.6, 0.5, HALF.y * 2 + 0.6), Vector3(0, -2.45, 0), Color("f3ead6"), MeshKit.Pattern.PLAIN, 0.14)
	# Table top.
	_kit.box(Vector3(400, 0.4, 400), Vector3(0, -2.9, 0), Color("4fa7a3"), MeshKit.Pattern.PLAIN, 0.01)
	# Site yard, foundation pad, pavement and street.
	_kit.box(Vector3(27.0, 0.1, 21.5), Vector3(0, -0.035, 1.2), DIRT, MeshKit.Pattern.CONCRETE, 0.05)
	_kit.box(Vector3(13.4, 0.12, 10.4), Vector3(0, -0.035, 0), Color("c4b89f"), MeshKit.Pattern.TILE, 0.04)
	_kit.box(Vector3(3.6, 0.1, 6.6), Vector3(0, -0.028, 8.2), PAVING, MeshKit.Pattern.TILE, 0.03)
	_kit.box(Vector3(HALF.x * 2, 0.1, 1.6), Vector3(0, -0.02, 12.7), PAVING, MeshKit.Pattern.TILE, 0.04)
	_kit.box(Vector3(HALF.x * 2 - 0.02, 0.1, 5.4), Vector3(0, -0.045, 16.2), ASPHALT, MeshKit.Pattern.CONCRETE, 0.02)
	for i in 11:
		_kit.box(Vector3(1.8, 0.03, 0.2), Vector3(-20.0 + i * 4.0, 0.012, 16.2), Color("f4ead2"), MeshKit.Pattern.PLAIN, 0.01)


func _fence() -> void:
	var spots: Array = []
	for i in 9:
		spots.append([Vector3(-12.0 + i * 3.0, 0, -9.2), 0.0])
	for i in 6:
		spots.append([Vector3(-13.4, 0, -7.6 + i * 3.0), PI * 0.5])
		spots.append([Vector3(13.4, 0, -7.6 + i * 3.0), PI * 0.5])
	for x in [-12.0, 12.0]:
		spots.append([Vector3(x, 0, 11.4), 0.0])
	for s in spots:
		var b := Basis(Vector3.UP, s[1])
		var at: Vector3 = s[0]
		_block(Vector3(2.85, 1.15, 0.07), at + Vector3(0, 0.85, 0), YELLOW, MeshKit.Pattern.PLAIN, 0.03, b)
		_kit.box(Vector3(2.86, 0.24, 0.085), at + Vector3(0, 1.25, 0), YELLOW, MeshKit.Pattern.HAZARD, 0.01, b)
		for e in [-1.25, 1.25]:
			_kit.box(Vector3(0.09, 1.5, 0.09), at + b * Vector3(e, 0.75, 0), INK, MeshKit.Pattern.PLAIN, 0.02, b)
			_kit.box(Vector3(0.24, 0.14, 0.62), at + b * Vector3(e, 0.07, 0), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.03, b)


func _van(at: Vector3, yaw: float, color: Color) -> void:
	var b := Basis(Vector3.UP, yaw)
	var cream := Color("fbf1dc")
	_solid(Vector3(5.0, 2.5, 2.1), at + Vector3(0, 1.35, 0), b)
	_kit.box(Vector3(3.5, 2.0, 2.1), at + b * Vector3(-0.7, 1.5, 0), color, MeshKit.Pattern.PLAIN, 0.18, b)
	_kit.box(Vector3(3.54, 0.4, 2.14), at + b * Vector3(-0.7, 1.35, 0), cream, MeshKit.Pattern.PLAIN, 0.05, b)
	_kit.box(Vector3(1.5, 1.1, 2.06), at + b * Vector3(1.65, 1.02, 0), color, MeshKit.Pattern.PLAIN, 0.2, b)
	_kit.box(Vector3(0.95, 0.85, 1.9), at + b * Vector3(1.32, 1.8, 0), Color("8fd0de"), MeshKit.Pattern.PLAIN, 0.2, b)
	_kit.box(Vector3(5.0, 0.24, 2.0), at + b * Vector3(-0.02, 0.45, 0), INK, MeshKit.Pattern.PLAIN, 0.06, b)
	for x in [-1.6, 1.5]:
		for z in [-0.95, 0.95]:
			var turn := b * Basis(Vector3.RIGHT, PI * 0.5)
			_kit.cylinder(0.44, 0.3, at + b * Vector3(x, 0.44, z), INK, MeshKit.Pattern.PLAIN, 18, turn)
			_kit.cylinder(0.2, 0.34, at + b * Vector3(x, 0.44, z), cream, MeshKit.Pattern.PLAIN, 14, turn)
	for z in [-0.7, 0.7]:
		_kit.ball(Vector3.ONE * 0.15, at + b * Vector3(2.38, 0.95, z), Color("fff0b0"), 12)
	_kit.cylinder(0.15, 0.2, at + b * Vector3(1.2, 2.32, 0), YELLOW, MeshKit.Pattern.PLAIN, 14)
	# Giant hard hat on the roof: company branding.
	_kit.ball(Vector3(0.7, 0.55, 0.6), at + b * Vector3(-0.9, 2.5, 0), YELLOW, 20, b, 0.0, 1.0)
	_kit.cylinder(0.82, 0.08, at + b * Vector3(-0.9, 2.52, 0), YELLOW, MeshKit.Pattern.PLAIN, 22)


## Independent of the building, so upper floors stay reachable after the stairs are gone.
func _scaffold() -> void:
	var pipe := Color("7a8ea0")
	var cx := (SCAFFOLD_X.x + SCAFFOLD_X.y) * 0.5
	var width := SCAFFOLD_X.y - SCAFFOLD_X.x
	var depth := SCAFFOLD_Z.y - SCAFFOLD_Z.x
	var top := 12.0
	for x in [SCAFFOLD_X.x, SCAFFOLD_X.y]:
		for z in [SCAFFOLD_Z.x, 0.0, SCAFFOLD_Z.y]:
			_block(Vector3(0.09, top + 1.0, 0.09), Vector3(x, (top + 1.0) * 0.5, z), pipe, MeshKit.Pattern.PLAIN, 0.02)
	for level in range(1, 5):
		var y := level * 3.0
		# A gap beside the ladder lets climbers through.
		_block(Vector3(width - 0.55, 0.09, depth), Vector3(cx + 0.275, y - 0.045, 0), Color("d9a35c"), MeshKit.Pattern.BOARDS, 0.02)
		for z in [-1.0, 1.0]:
			_block(Vector3(0.55, 0.09, depth * 0.5 - 0.5),
					Vector3(SCAFFOLD_X.x + 0.275, y - 0.045, z * (depth * 0.25 + 0.25)), Color("d9a35c"), MeshKit.Pattern.BOARDS, 0.02)
			_block(Vector3(width, 0.07, 0.07), Vector3(cx, y + 0.95, z * SCAFFOLD_Z.y), YELLOW, MeshKit.Pattern.PLAIN, 0.02)
			_block(Vector3(0.07, 0.07, depth * 0.5 - 0.5),
					Vector3(SCAFFOLD_X.x, y + 0.95, z * (depth * 0.25 + 0.25)), YELLOW, MeshKit.Pattern.PLAIN, 0.02)
		var brace := Basis(Vector3.RIGHT, atan2(3.0, depth) * (1.0 if level % 2 else -1.0))
		_kit.box(Vector3(0.05, 0.05, sqrt(9.0 + depth * depth)), Vector3(SCAFFOLD_X.x, y - 1.5, 0), pipe, MeshKit.Pattern.PLAIN, 0.01, brace)
	var lx := SCAFFOLD_X.x + 0.28
	for z in [-0.27, 0.27]:
		_kit.box(Vector3(0.06, top + 1.0, 0.06), Vector3(lx, (top + 1.0) * 0.5, z), RED, MeshKit.Pattern.PLAIN, 0.02)
	for i in 41:
		_kit.box(Vector3(0.05, 0.05, 0.54), Vector3(lx, 0.3 + i * 0.31, 0), RED, MeshKit.Pattern.PLAIN, 0.015)
	ladders.append({"foot": Vector3(lx - 0.38, 0, 0), "top": top, "out": Vector3.LEFT})


func _street_furniture() -> void:
	for p in [Vector3(-3.0, 0, 9.4), Vector3(3.0, 0, 9.4), Vector3(-2.6, 0, 11.6), Vector3(2.6, 0, 11.6),
			Vector3(8.8, 0, 6.3), Vector3(9.6, 0, 5.4), Vector3(-9.5, 0, 7.8), Vector3(9.8, 0, -5.6)]:
		_kit.box(Vector3(0.46, 0.06, 0.46), p + Vector3(0, 0.05, 0), INK, MeshKit.Pattern.PLAIN, 0.03)
		_kit.cylinder(0.19, 0.62, p + Vector3(0, 0.38, 0), Color("f26a24"), MeshKit.Pattern.PLAIN, 16, Basis(), 0.05)
		_kit.cylinder(0.145, 0.14, p + Vector3(0, 0.42, 0), Color.WHITE, MeshKit.Pattern.PLAIN, 16, Basis(), 0.115)
	for t in [Vector3(-18.5, 0, 8.5), Vector3(-17.0, 0, -4.0), Vector3(17.5, 0, 7.8), Vector3(19.5, 0, -2.0), Vector3(-19.8, 0, 2.6), Vector3(16.6, 0, 1.6)]:
		var s := 1.0 + fmod(absf(t.x * 7.3 + t.z), 1.0) * 0.4
		_kit.cylinder(0.16 * s, 1.6 * s, t + Vector3(0, 0.8 * s, 0), Color("8a5a3a"), MeshKit.Pattern.PLAIN, 10)
		_solid(Vector3(0.4, 2.0, 0.4), t + Vector3(0, 1, 0))
		_kit.ball(Vector3(1.15, 1.05, 1.15) * s, t + Vector3(0, 2.3 * s, 0), Color("5fa956"), 14)
		_kit.ball(Vector3(0.85, 0.8, 0.85) * s, t + Vector3(0.4, 3.0 * s, 0.25), Color("74bd63"), 14)
	for x in [-16.0, -5.2, 5.2, 16.0]:
		var p := Vector3(x, 0, 12.15)
		_kit.cylinder(0.07, 3.6, p + Vector3(0, 1.8, 0), INK, MeshKit.Pattern.PLAIN, 10)
		_solid(Vector3(0.2, 3.6, 0.2), p + Vector3(0, 1.8, 0))
		_kit.box(Vector3(0.12, 0.1, 0.9), p + Vector3(0, 3.55, 0.35), INK, MeshKit.Pattern.PLAIN, 0.03)
		_kit.ball(Vector3(0.16, 0.12, 0.24), p + Vector3(0, 3.48, 0.7), Color("ffe9a8"), 12)
	# Observation areas: folding chairs, a crate table and a coffee machine for each team.
	for side in [-1.0, 1.0]:
		var color: Color = RED if side < 0.0 else BLUE
		for i in 3:
			var c := Vector3(side * (7.0 + i * 1.1), 0, 9.6)
			_kit.box(Vector3(0.55, 0.06, 0.5), c + Vector3(0, 0.42, 0), color, MeshKit.Pattern.PLAIN, 0.025)
			_kit.box(Vector3(0.55, 0.42, 0.06), c + Vector3(0, 0.72, 0.24), color, MeshKit.Pattern.PLAIN, 0.025, Basis(Vector3.RIGHT, 0.14))
			for lx in [-0.22, 0.22]:
				_kit.box(Vector3(0.04, 0.62, 0.04), c + Vector3(lx, 0.24, 0), INK, MeshKit.Pattern.PLAIN, 0.01, Basis(Vector3.RIGHT, 0.6))
				_kit.box(Vector3(0.04, 0.62, 0.04), c + Vector3(lx, 0.24, 0), INK, MeshKit.Pattern.PLAIN, 0.01, Basis(Vector3.RIGHT, -0.6))
		_block(Vector3(0.9, 0.8, 0.7), Vector3(side * 11.3, 0.4, 9.7), Color("b9803f"), MeshKit.Pattern.PLAIN, 0.04)
		_kit.box(Vector3(0.42, 0.55, 0.38), Vector3(side * 11.3, 1.07, 9.7), INK, MeshKit.Pattern.PLAIN, 0.05)
		_kit.box(Vector3(0.3, 0.12, 0.1), Vector3(side * 11.3, 1.2, 9.92), color, MeshKit.Pattern.PLAIN, 0.02)
	# Skip and pipe stack.
	_block(Vector3(3.2, 1.0, 1.7), Vector3(10.6, 0.5, -3.4), Color("d98a2b"), MeshKit.Pattern.PLAIN, 0.1)
	_kit.box(Vector3(3.0, 0.1, 1.5), Vector3(10.6, 1.0, -3.4), Color("8c7a68"), MeshKit.Pattern.CONCRETE, 0.03)
	for p in [Vector3(-10.8, 0.25, -6.6), Vector3(-10.8, 0.25, -6.05), Vector3(-10.8, 0.72, -6.33)]:
		_kit.cylinder(0.27, 3.4, p, Color("8d9aa6"), MeshKit.Pattern.PLAIN, 16, Basis(Vector3.BACK, PI * 0.5))
	_solid(Vector3(3.4, 0.9, 1.1), Vector3(-10.8, 0.45, -6.33))


func _neighbours() -> void:
	var rows := [
		[Vector3(-16.6, 0, -13.8), Vector3(8.5, 6.4, 6.6), Color("e2b25f")],
		[Vector3(-6.4, 0, -14.6), Vector3(9.4, 4.4, 5.6), Color("7fb2b8")],
		[Vector3(5.0, 0, -14.4), Vector3(10.0, 5.6, 5.8), Color("d98d7a")],
		[Vector3(16.6, 0, -13.8), Vector3(9.0, 7.4, 6.6), Color("b7a3c9")],
	]
	for r in rows:
		var at: Vector3 = r[0]
		var s: Vector3 = r[1]
		var c: Color = r[2]
		_block(s, at + Vector3(0, s.y * 0.5, 0), c, MeshKit.Pattern.PLASTER, 0.12)
		_kit.box(Vector3(s.x + 0.3, 0.35, s.z + 0.3), at + Vector3(0, s.y, 0), c.lightened(0.3), MeshKit.Pattern.PLAIN, 0.08)
		_kit.box(Vector3(1.2, 0.8, 1.0), at + Vector3(s.x * 0.2, s.y + 0.5, 0), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.05)
		var n := int(s.x / 1.7)
		for f in int(s.y / 2.0):
			for i in n:
				var x := (i + 0.5) / n * s.x - s.x * 0.5
				_kit.box(Vector3(0.8, 1.05, 0.12), at + Vector3(x, 1.3 + f * 2.0, s.z * 0.5 + 0.01), Color("fbf1dc"), MeshKit.Pattern.PLAIN, 0.03)
				_kit.box(Vector3(0.62, 0.86, 0.1), at + Vector3(x, 1.3 + f * 2.0, s.z * 0.5 + 0.05), Color("5d8fa3"), MeshKit.Pattern.PLAIN, 0.02)


func _crane() -> void:
	var base := Vector3(19.6, 0, -7.2)
	_block(Vector3(2.0, 0.6, 2.0), base + Vector3(0, 0.3, 0), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.08)
	_solid(Vector3(0.9, 22, 0.9), base + Vector3(0, 11, 0))
	for x in [-0.4, 0.4]:
		for z in [-0.4, 0.4]:
			_kit.box(Vector3(0.12, 21.0, 0.12), base + Vector3(x, 10.8, z), YELLOW, MeshKit.Pattern.PLAIN, 0.02)
	for i in 14:
		var tilt := Basis(Vector3.BACK, 0.98 if i % 2 else -0.98)
		_kit.box(Vector3(1.5, 0.07, 0.07), base + Vector3(0, 1.4 + i * 1.45, 0.4), YELLOW, MeshKit.Pattern.PLAIN, 0.01, tilt)
		_kit.box(Vector3(1.5, 0.07, 0.07), base + Vector3(0, 1.4 + i * 1.45, -0.4), YELLOW, MeshKit.Pattern.PLAIN, 0.01, tilt)
	_kit.box(Vector3(1.5, 1.5, 1.4), base + Vector3(-0.2, 21.6, 0.8), RED, MeshKit.Pattern.PLAIN, 0.12)
	_kit.box(Vector3(15.0, 0.35, 0.5), base + Vector3(-5.4, 22.6, 0), YELLOW, MeshKit.Pattern.PLAIN, 0.06)
	_kit.box(Vector3(1.6, 1.3, 1.0), base + Vector3(2.4, 22.1, 0), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.08)


func _signs() -> void:
	for d in [["SAFETY IS A FEELING", Vector3(-12.0, 1.0, 11.47), RED], ["ALL VISITORS MUST REPORT", Vector3(12.0, 1.0, 11.47), BLUE]]:
		_kit_label(d[0], d[1], 0.0, 0.0052, INK)
	_kit_label("RED & SONS\nDEMOLITION", Vector3(-11.2, 1.95, 15.27), 0.0, 0.0062, Color("fbf1dc"))
	_kit_label("BLUE CHIP\nDEMOLITION", Vector3(11.2, 1.95, 15.27), 0.0, 0.0062, Color("fbf1dc"))


func _kit_label(text: String, at: Vector3, yaw: float, pixel: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.position = at
	l.rotation.y = yaw
	l.pixel_size = pixel
	l.font_size = 48
	l.outline_size = 0
	l.modulate = color
	l.font = UiTheme.display_font()
	l.double_sided = false
	add_child(l)


func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -62, 0)
	sun.light_color = Color("ffe7bf")
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 130.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 130, 0)
	fill.light_color = Color("a9d3ff")
	fill.light_energy = 0.28
	fill.light_specular = 0.0
	add_child(fill)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("4fa7a3")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d3f2")
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 5.0
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 1.7
	env.ssao_power = 1.4
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.03
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

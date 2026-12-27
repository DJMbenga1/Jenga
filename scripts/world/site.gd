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
const HALF := Vector2(42.0, 34.0)
const SCAFFOLD_X := Vector2(-16.7, -13.0)
const SCAFFOLD_Z := Vector2(-5.2, 5.2)
const STOREY := 6.0
const SCAFFOLD_LEVELS := 7
const STREET_Z := 28.0

## Ladders workers can climb: {"foot": Vector3, "top": float, "out": Vector3 facing the climber,
## "step": distance between landings}.
var ladders: Array = []
var sun: DirectionalLight3D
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
	_van(Vector3(-16.0, 0, 26.2), 0.0, RED)
	_van(Vector3(16.0, 0, 26.2), PI, BLUE)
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
	return Vector3(side * (9.0 + index * 1.3), 0.05, 19.6 + (index % 2) * 0.7)


static func spawn_point() -> Vector3:
	return Vector3(0, 0.05, 15.6)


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
	_kit.box(Vector3(49.0, 0.1, 40.0), Vector3(0, -0.035, 2.8), DIRT, MeshKit.Pattern.CONCRETE, 0.05)
	_kit.box(Vector3(26.8, 0.12, 20.8), Vector3(0, -0.035, 0), Color("c4b89f"), MeshKit.Pattern.TILE, 0.04)
	_kit.box(Vector3(5.6, 0.1, 13.0), Vector3(0, -0.028, 16.4), PAVING, MeshKit.Pattern.TILE, 0.03)
	_kit.box(Vector3(HALF.x * 2, 0.1, 2.2), Vector3(0, -0.02, STREET_Z - 4.2), PAVING, MeshKit.Pattern.TILE, 0.04)
	_kit.box(Vector3(HALF.x * 2 - 0.02, 0.1, 6.4), Vector3(0, -0.045, STREET_Z), ASPHALT, MeshKit.Pattern.CONCRETE, 0.02)
	for i in 20:
		_kit.box(Vector3(1.8, 0.03, 0.2), Vector3(-38.0 + i * 4.0, 0.012, STREET_Z), Color("f4ead2"), MeshKit.Pattern.PLAIN, 0.01)


func _fence() -> void:
	var spots: Array = []
	for i in 16:
		spots.append([Vector3(-22.5 + i * 3.0, 0, -16.6), 0.0])
	for i in 13:
		spots.append([Vector3(-24.0, 0, -15.0 + i * 3.0), PI * 0.5])
		spots.append([Vector3(24.0, 0, -15.0 + i * 3.0), PI * 0.5])
	for x in [-22.5, -19.5, 19.5, 22.5]:
		spots.append([Vector3(x, 0, 22.0), 0.0])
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
	var top := STOREY * SCAFFOLD_LEVELS
	for x in [SCAFFOLD_X.x, SCAFFOLD_X.y]:
		for z in [SCAFFOLD_Z.x, SCAFFOLD_Z.x * 0.4, SCAFFOLD_Z.y * 0.4, SCAFFOLD_Z.y]:
			_block(Vector3(0.14, top + 1.0, 0.14), Vector3(x, (top + 1.0) * 0.5, z), pipe, MeshKit.Pattern.PLAIN, 0.02)
	for level in range(1, SCAFFOLD_LEVELS + 1):
		var y := level * STOREY
		# A gap beside the ladder lets climbers through.
		_block(Vector3(width - 0.55, 0.09, depth), Vector3(cx + 0.275, y - 0.045, 0), Color("d9a35c"), MeshKit.Pattern.BOARDS, 0.02)
		for z in [-1.0, 1.0]:
			# Planks to the wall, so breaking in does not take a leap.
			_block(Vector3(0.75, 0.09, 1.7), Vector3(SCAFFOLD_X.y + 0.3, y - 0.045, z * 3.4), Color("e3b06a"), MeshKit.Pattern.BOARDS, 0.02)
			_block(Vector3(0.55, 0.09, depth * 0.5 - 0.5),
					Vector3(SCAFFOLD_X.x + 0.275, y - 0.045, z * (depth * 0.25 + 0.25)), Color("d9a35c"), MeshKit.Pattern.BOARDS, 0.02)
			_block(Vector3(width, 0.07, 0.07), Vector3(cx, y + 0.95, z * SCAFFOLD_Z.y), YELLOW, MeshKit.Pattern.PLAIN, 0.02)
			_block(Vector3(0.07, 0.07, depth * 0.5 - 0.5),
					Vector3(SCAFFOLD_X.x, y + 0.95, z * (depth * 0.25 + 0.25)), YELLOW, MeshKit.Pattern.PLAIN, 0.02)
		var brace := Basis(Vector3.RIGHT, atan2(STOREY, depth) * (1.0 if level % 2 else -1.0))
		_kit.box(Vector3(0.08, 0.08, sqrt(STOREY * STOREY + depth * depth)), Vector3(SCAFFOLD_X.x + 0.1, y - STOREY * 0.5, 0), pipe,
				MeshKit.Pattern.PLAIN, 0.01, brace)
	var lx := SCAFFOLD_X.x + 0.28
	for z in [-0.27, 0.27]:
		_kit.box(Vector3(0.06, top + 1.0, 0.06), Vector3(lx, (top + 1.0) * 0.5, z), RED, MeshKit.Pattern.PLAIN, 0.02)
	for i in int(top / 0.31) + 1:
		_kit.box(Vector3(0.05, 0.05, 0.54), Vector3(lx, 0.3 + i * 0.31, 0), RED, MeshKit.Pattern.PLAIN, 0.015)
	ladders.append({"foot": Vector3(lx - 0.38, 0, 0), "top": top, "out": Vector3.LEFT, "step": STOREY})


func _street_furniture() -> void:
	for p in [Vector3(-4.0, 0, 16.0), Vector3(4.0, 0, 16.0), Vector3(-4.0, 0, 20.6), Vector3(4.0, 0, 20.6),
			Vector3(17.8, 0, 12.3), Vector3(18.6, 0, 11.4), Vector3(-18.5, 0, 14.8), Vector3(18.8, 0, -12.6)]:
		_kit.box(Vector3(0.46, 0.06, 0.46), p + Vector3(0, 0.05, 0), INK, MeshKit.Pattern.PLAIN, 0.03)
		_kit.cylinder(0.19, 0.62, p + Vector3(0, 0.38, 0), Color("f26a24"), MeshKit.Pattern.PLAIN, 16, Basis(), 0.05)
		_kit.cylinder(0.145, 0.14, p + Vector3(0, 0.42, 0), Color.WHITE, MeshKit.Pattern.PLAIN, 16, Basis(), 0.115)
	for t in [Vector3(-33.5, 0, 16.5), Vector3(-29.0, 0, -8.0), Vector3(30.5, 0, 14.8), Vector3(34.5, 0, -2.0), Vector3(-36.8, 0, 4.6), Vector3(29.6, 0, 4.6),
			Vector3(-30.0, 0, 20.5), Vector3(37.0, 0, 20.0)]:
		var s := 2.0 + fmod(absf(t.x * 7.3 + t.z), 1.0) * 0.4
		_kit.cylinder(0.16 * s, 1.6 * s, t + Vector3(0, 0.8 * s, 0), Color("8a5a3a"), MeshKit.Pattern.PLAIN, 10)
		_solid(Vector3(0.8, 4.0, 0.8), t + Vector3(0, 2, 0))
		_kit.ball(Vector3(1.15, 1.05, 1.15) * s, t + Vector3(0, 2.3 * s, 0), Color("5fa956"), 14)
		_kit.ball(Vector3(0.85, 0.8, 0.85) * s, t + Vector3(0.4, 3.0 * s, 0.25), Color("74bd63"), 14)
	for x in [-32.0, -10.5, 10.5, 32.0]:
		var p := Vector3(x, 0, STREET_Z - 4.8)
		_kit.cylinder(0.07, 3.6, p + Vector3(0, 1.8, 0), INK, MeshKit.Pattern.PLAIN, 10)
		_solid(Vector3(0.2, 3.6, 0.2), p + Vector3(0, 1.8, 0))
		_kit.box(Vector3(0.12, 0.1, 0.9), p + Vector3(0, 3.55, 0.35), INK, MeshKit.Pattern.PLAIN, 0.03)
		_kit.ball(Vector3(0.16, 0.12, 0.24), p + Vector3(0, 3.48, 0.7), Color("ffe9a8"), 12)
	# Observation areas: folding chairs, a crate table and a coffee machine for each team.
	for side in [-1.0, 1.0]:
		var color: Color = RED if side < 0.0 else BLUE
		for i in 3:
			var c := Vector3(side * (9.4 + i * 1.2), 0, 18.3)
			_kit.box(Vector3(0.55, 0.06, 0.5), c + Vector3(0, 0.42, 0), color, MeshKit.Pattern.PLAIN, 0.025)
			_kit.box(Vector3(0.55, 0.42, 0.06), c + Vector3(0, 0.72, 0.24), color, MeshKit.Pattern.PLAIN, 0.025, Basis(Vector3.RIGHT, 0.14))
			for lx in [-0.22, 0.22]:
				_kit.box(Vector3(0.04, 0.62, 0.04), c + Vector3(lx, 0.24, 0), INK, MeshKit.Pattern.PLAIN, 0.01, Basis(Vector3.RIGHT, 0.6))
				_kit.box(Vector3(0.04, 0.62, 0.04), c + Vector3(lx, 0.24, 0), INK, MeshKit.Pattern.PLAIN, 0.01, Basis(Vector3.RIGHT, -0.6))
		_block(Vector3(0.9, 0.8, 0.7), Vector3(side * 14.0, 0.4, 18.4), Color("b9803f"), MeshKit.Pattern.PLAIN, 0.04)
		_kit.box(Vector3(0.42, 0.55, 0.38), Vector3(side * 14.0, 1.07, 18.4), INK, MeshKit.Pattern.PLAIN, 0.05)
		_kit.box(Vector3(0.3, 0.12, 0.1), Vector3(side * 14.0, 1.2, 18.62), color, MeshKit.Pattern.PLAIN, 0.02)
	# Skip and pipe stack.
	_block(Vector3(4.6, 1.3, 2.3), Vector3(20.2, 0.65, -8.4), Color("d98a2b"), MeshKit.Pattern.PLAIN, 0.1)
	_kit.box(Vector3(4.3, 0.1, 2.0), Vector3(20.2, 1.3, -8.4), Color("8c7a68"), MeshKit.Pattern.CONCRETE, 0.03)
	for p in [Vector3(-20.8, 0.25, -12.6), Vector3(-20.8, 0.25, -12.05), Vector3(-20.8, 0.72, -12.33)]:
		_kit.cylinder(0.27, 3.4, p, Color("8d9aa6"), MeshKit.Pattern.PLAIN, 16, Basis(Vector3.BACK, PI * 0.5))
	_solid(Vector3(3.4, 0.9, 1.1), Vector3(-20.8, 0.45, -12.33))


func _neighbours() -> void:
	var rows := [
		[Vector3(-31.0, 0, -25.5), Vector3(16.0, 13.0, 12.0), Color("e2b25f")],
		[Vector3(-12.2, 0, -26.4), Vector3(17.5, 9.0, 10.4), Color("7fb2b8")],
		[Vector3(7.8, 0, -26.0), Vector3(18.0, 11.4, 11.0), Color("d98d7a")],
		[Vector3(28.4, 0, -25.5), Vector3(17.0, 15.0, 12.0), Color("b7a3c9")],
	]
	for r in rows:
		var at: Vector3 = r[0]
		var s: Vector3 = r[1]
		var c: Color = r[2]
		_block(s, at + Vector3(0, s.y * 0.5, 0), c, MeshKit.Pattern.PLASTER, 0.12)
		_kit.box(Vector3(s.x + 0.3, 0.35, s.z + 0.3), at + Vector3(0, s.y, 0), c.lightened(0.3), MeshKit.Pattern.PLAIN, 0.08)
		_kit.box(Vector3(1.2, 0.8, 1.0), at + Vector3(s.x * 0.2, s.y + 0.5, 0), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.05)
		var n := int(s.x / 3.4)
		for f in int(s.y / 4.0):
			for i in n:
				var x := (i + 0.5) / n * s.x - s.x * 0.5
				_kit.box(Vector3(1.6, 2.1, 0.2), at + Vector3(x, 2.5 + f * 4.0, s.z * 0.5 + 0.01), Color("fbf1dc"), MeshKit.Pattern.PLAIN, 0.05)
				_kit.box(Vector3(1.24, 1.72, 0.16), at + Vector3(x, 2.5 + f * 4.0, s.z * 0.5 + 0.08), Color("5d8fa3"), MeshKit.Pattern.PLAIN, 0.03)


func _crane() -> void:
	var base := Vector3(33.0, 0, -13.5)
	var tall := 58.0
	_block(Vector3(4.0, 1.0, 4.0), base + Vector3(0, 0.5, 0), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.08)
	_solid(Vector3(1.8, tall, 1.8), base + Vector3(0, tall * 0.5, 0))
	for x in [-0.8, 0.8]:
		for z in [-0.8, 0.8]:
			_kit.box(Vector3(0.22, tall, 0.22), base + Vector3(x, tall * 0.5, z), YELLOW, MeshKit.Pattern.PLAIN, 0.02)
	for i in int(tall / 2.9) - 1:
		var tilt := Basis(Vector3.BACK, 0.98 if i % 2 else -0.98)
		for z in [-0.8, 0.8]:
			_kit.box(Vector3(3.0, 0.13, 0.13), base + Vector3(0, 2.6 + i * 2.9, z), YELLOW, MeshKit.Pattern.PLAIN, 0.01, tilt)
	_kit.box(Vector3(2.6, 2.6, 2.4), base + Vector3(-0.4, tall - 1.0, 1.5), RED, MeshKit.Pattern.PLAIN, 0.2)
	_kit.box(Vector3(25.0, 0.6, 0.9), base + Vector3(-8.0, tall + 0.7, 0), YELLOW, MeshKit.Pattern.PLAIN, 0.1)
	_kit.box(Vector3(2.8, 2.2, 1.8), base + Vector3(3.2, tall, 0), Color("b9ada0"), MeshKit.Pattern.CONCRETE, 0.1)


func _signs() -> void:
	for d in [["SAFETY IS A FEELING", Vector3(-22.5, 1.0, 22.07), RED], ["ALL VISITORS MUST REPORT", Vector3(22.5, 1.0, 22.07), BLUE]]:
		_kit_label(d[0], d[1], 0.0, 0.0052, INK)
	_kit_label("RED & SONS\nDEMOLITION", Vector3(-16.7, 1.95, 27.27), 0.0, 0.0062, Color("fbf1dc"))
	_kit_label("BLUE CHIP\nDEMOLITION", Vector3(16.7, 1.95, 27.27), 0.0, 0.0062, Color("fbf1dc"))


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
	sun = DirectionalLight3D.new()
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

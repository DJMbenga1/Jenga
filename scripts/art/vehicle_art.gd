class_name VehicleArt
extends RefCounted
## Meshes of the site vehicles. The origin is the middle of the chassis, +Z is ahead.

const YELLOW := Color("f5b82e")
const ORANGE := Color("ee7a2b")
const RED := Color("e8502e")
const TEAL := Color("2f8f9d")
const INK := Color("241d24")
const IRON := Color("56616e")
const STEEL := Color("d5dde2")
const CREAM := Color("fff2d6")


static func wheel(radius: float, width: float) -> Mesh:
	var k := MeshKit.new()
	var flat := Basis(Vector3.BACK, PI * 0.5)
	k.cylinder(radius, width, Vector3.ZERO, INK, 0, 22, flat)
	k.cylinder(radius * 0.58, width + 0.04, Vector3.ZERO, CREAM, 0, 18, flat)
	k.cylinder(radius * 0.2, width + 0.09, Vector3.ZERO, RED, 0, 10, flat)
	for i in 14:
		var t := Basis(Vector3.RIGHT, i * TAU / 14.0)
		k.box(Vector3(width * 0.96, 0.07, 0.09), t * Vector3(0, radius, 0), INK, 0, 0.015, t)
	for i in 5:
		var t := Basis(Vector3.RIGHT, i * TAU / 5.0)
		k.box(Vector3(width + 0.06, 0.06, 0.06), t * Vector3(0, radius * 0.38, 0), IRON, 0, 0.012, t)
	return k.commit()


static func _cab(k: MeshKit, color: Color) -> void:
	# Seat, wheel and levers.
	k.box(Vector3(0.62, 0.16, 0.56), Vector3(0, 0.62, -0.5), INK, 0, 0.06)
	k.box(Vector3(0.62, 0.6, 0.15), Vector3(0, 0.95, -0.82), INK, 0, 0.06, Basis(Vector3.RIGHT, -0.12))
	k.cylinder(0.035, 0.6, Vector3(0, 0.75, 0.28), IRON, 0, 8, Basis(Vector3.RIGHT, -0.5))
	k.cylinder(0.2, 0.05, Vector3(0, 1.0, 0.13), INK, 0, 18, Basis(Vector3.RIGHT, -0.5))
	for x in [0.3, 0.4]:
		k.cylinder(0.02, 0.35, Vector3(x, 0.75, 0.2), STEEL, 0, 6)
		k.ball(Vector3.ONE * 0.05, Vector3(x, 0.94, 0.2), RED, 8)
	# Cage.
	for x in [-0.68, 0.68]:
		k.box(Vector3(0.09, 1.75, 0.09), Vector3(x, 1.4, -1.05), color, 0, 0.025)
		k.box(Vector3(0.09, 1.8, 0.09), Vector3(x, 1.4, 0.42), color, 0, 0.025, Basis(Vector3.RIGHT, -0.12))
		k.box(Vector3(0.09, 0.09, 1.35), Vector3(x, 2.27, -0.4), color, 0, 0.025)
	for i in 5:
		k.box(Vector3(1.36, 0.06, 0.1), Vector3(0, 2.3, -1.0 + i * 0.3), color, 0, 0.02)
	k.cylinder(0.11, 0.18, Vector3(0.45, 2.42, -0.95), ORANGE, 0, 14)
	k.cylinder(0.13, 0.05, Vector3(0.45, 2.34, -0.95), INK, 0, 14)


static func forklift() -> Mesh:
	var k := MeshKit.new()
	k.box(Vector3(1.24, 0.75, 1.9), Vector3(0, 0.08, 0.1), YELLOW, 0, 0.12)
	k.box(Vector3(1.5, 0.95, 0.85), Vector3(0, 0.18, -1.05), INK, 0, 0.2)
	k.box(Vector3(1.52, 0.22, 0.87), Vector3(0, 0.3, -1.05), Color.WHITE, MeshKit.Pattern.HAZARD, 0.06)
	for x in [-0.74, 0.74]:
		k.box(Vector3(0.36, 0.12, 0.95), Vector3(x, 0.32, 0.98), YELLOW, 0, 0.05)
		k.box(Vector3(0.36, 0.12, 0.95), Vector3(x, 0.32, -0.98), YELLOW, 0, 0.05)
		k.ball(Vector3(0.12, 0.12, 0.08), Vector3(x * 0.8, 0.62, 1.12), Color("fff0b0"), 12)
		k.box(Vector3(0.05, 0.28, 0.5), Vector3(x * 0.86, 0.1, 0.2), INK, 0, 0.01)
	_cab(k, INK)
	# Mast.
	for x in [-0.42, 0.42]:
		k.box(Vector3(0.13, 3.0, 0.16), Vector3(x, 0.95, 1.3), IRON, 0, 0.025)
		k.cylinder(0.05, 2.3, Vector3(x * 0.55, 0.7, 1.24), STEEL, 0, 10)
	k.box(Vector3(0.98, 0.12, 0.18), Vector3(0, 2.4, 1.3), IRON, 0, 0.03)
	k.box(Vector3(0.98, 0.12, 0.18), Vector3(0, -0.3, 1.3), IRON, 0, 0.03)
	# Exhaust, gas bottle, a number plate nobody applied for.
	k.cylinder(0.06, 0.7, Vector3(-0.55, 0.95, -1.35), STEEL, 0, 10)
	k.cylinder(0.2, 0.85, Vector3(0.1, 0.86, -1.2), TEAL, 0, 16, Basis(Vector3.BACK, PI * 0.5))
	k.box(Vector3(0.5, 0.18, 0.03), Vector3(0, 0.02, -1.49), CREAM, 0, 0.01)
	return k.commit()


static func forks() -> Mesh:
	var k := MeshKit.new()
	k.box(Vector3(1.15, 0.6, 0.08), Vector3(0, 0.36, 1.45), INK, 0, 0.02)
	for y in [0.12, 0.62]:
		k.box(Vector3(1.2, 0.1, 0.12), Vector3(0, y, 1.47), IRON, 0, 0.02)
	for x in [-0.34, 0.34]:
		k.box(Vector3(0.17, 0.75, 0.09), Vector3(x, 0.32, 1.55), STEEL, 0, 0.02)
		k.box(Vector3(0.17, 0.08, 1.25), Vector3(x, 0.0, 2.15), STEEL, 0, 0.025)
		k.box(Vector3(0.18, 0.085, 0.24), Vector3(x, 0.0, 2.66), RED, 0, 0.02)
	return k.commit()


static func digger() -> Mesh:
	var k := MeshKit.new()
	k.box(Vector3(1.05, 0.78, 1.55), Vector3(0, 0.22, 0.65), ORANGE, 0, 0.16)
	k.box(Vector3(1.24, 0.6, 1.3), Vector3(0, 0.05, -0.75), ORANGE, 0, 0.12)
	k.box(Vector3(1.07, 0.18, 1.2), Vector3(0, 0.1, 0.72), Color.WHITE, MeshKit.Pattern.HAZARD, 0.04)
	for y in 4:
		k.box(Vector3(0.7, 0.05, 0.05), Vector3(0, 0.05 + y * 0.13, 1.44), INK, 0, 0.01)
	for x in [-0.74, 0.74]:
		k.box(Vector3(0.38, 0.12, 1.0), Vector3(x, 0.36, -0.98), INK, 0, 0.05)
		k.box(Vector3(0.38, 0.12, 1.0), Vector3(x, 0.36, 0.98), INK, 0, 0.05)
		k.ball(Vector3(0.13, 0.13, 0.09), Vector3(x * 0.55, 0.52, 1.42), Color("fff0b0"), 12)
	_cab(k, TEAL)
	k.cylinder(0.075, 1.1, Vector3(-0.38, 1.0, 0.85), STEEL, 0, 12)
	k.cylinder(0.1, 0.16, Vector3(-0.38, 1.52, 0.85), INK, 0, 12)
	return k.commit()


static func excavator() -> Mesh:
	var k := MeshKit.new()
	k.box(Vector3(1.3, 0.6, 2.5), Vector3(0, 0.0, 0), INK, 0, 0.1)
	k.box(Vector3(1.6, 0.75, 1.0), Vector3(0, 0.36, -0.98), YELLOW, 0, 0.22)
	k.box(Vector3(1.4, 0.4, 1.5), Vector3(0, 0.38, 0.2), YELLOW, 0, 0.1)
	k.box(Vector3(1.62, 0.16, 0.8), Vector3(0, 0.3, -1.05), Color.WHITE, MeshKit.Pattern.HAZARD, 0.05)
	for x in [-0.74, 0.74]:
		k.box(Vector3(0.38, 0.12, 0.98), Vector3(x, 0.36, 0.98), YELLOW, 0, 0.05)
		k.box(Vector3(0.38, 0.12, 0.98), Vector3(x, 0.36, -0.98), YELLOW, 0, 0.05)
		k.ball(Vector3(0.12, 0.12, 0.09), Vector3(x * 0.72, 0.5, 1.02), Color("fff0b0"), 12)
	_cab(k, INK)
	# What the arm turns on.
	for x in [-0.27, 0.27]:
		k.box(Vector3(0.12, 0.6, 0.5), Vector3(x, 0.7, 0.55), IRON, 0, 0.04)
	k.cylinder(0.12, 0.7, Vector3(0, 0.75, 0.55), STEEL, 0, 14, Basis(Vector3.BACK, PI * 0.5))
	k.cylinder(0.07, 0.6, Vector3(-0.55, 1.0, -1.2), STEEL, 0, 10)
	return k.commit()


## One half of the arm, from its joint along +Z.
static func arm(long: float, thick: float) -> Mesh:
	var k := MeshKit.new()
	k.box(Vector3(thick * 0.8, thick * 1.15, long), Vector3(0, 0, long * 0.5), YELLOW, 0, 0.06)
	k.box(Vector3(thick * 0.84, thick * 0.4, long * 0.3), Vector3(0, 0, long * 0.5), INK, 0, 0.02)
	for z in [0.0, long]:
		k.cylinder(thick * 0.6, thick * 1.2, Vector3(0, 0, z), IRON, 0, 16, Basis(Vector3.BACK, PI * 0.5))
	k.cylinder(thick * 0.24, long * 0.6, Vector3(0, thick * 0.85, long * 0.42), STEEL, 0, 10, Basis(Vector3.RIGHT, PI * 0.5))
	k.cylinder(thick * 0.36, long * 0.3, Vector3(0, thick * 0.85, long * 0.25), INK, 0, 12, Basis(Vector3.RIGHT, PI * 0.5))
	return k.commit()


## Open towards +Z and up, with teeth.
static func bucket() -> Mesh:
	var k := MeshKit.new()
	k.box(Vector3(1.6, 0.1, 1.1), Vector3(0, -0.3, 0.45), IRON, 0, 0.03)
	k.box(Vector3(1.6, 0.85, 0.12), Vector3(0, 0.05, -0.08), IRON, 0, 0.04, Basis(Vector3.RIGHT, -0.15))
	for x in [-0.78, 0.78]:
		k.box(Vector3(0.08, 0.6, 1.0), Vector3(x, -0.02, 0.4), YELLOW, 0, 0.03)
	for i in 5:
		k.box(Vector3(0.14, 0.09, 0.3), Vector3(-0.64 + i * 0.32, -0.3, 1.1), STEEL, 0, 0.02)
	return k.commit()


static func heap() -> Mesh:
	var k := MeshKit.new()
	for i in 12:
		var t := Basis(Vector3(sin(i * 1.7), cos(i * 2.3), sin(i * 0.9 + 1.0)).normalized(), i * 1.1)
		k.box(Vector3(0.42, 0.28, 0.34), Vector3(sin(i * 2.4) * 0.5, 0.06 * (i % 4) - 0.1, cos(i * 1.31) * 0.3),
				[Color("b9ada0"), Color("c8553d"), Color("a8a59c"), Color("c98a45")][i % 4], 0, 0.03, t)
	return k.commit()


## Two chevrons on the ground, pointing along +Z.
static func arrow() -> Mesh:
	var k := MeshKit.new()
	for row in 2:
		for x in [-1.0, 1.0]:
			var t := Basis(Vector3.UP, x * -0.8)
			k.box(Vector3(0.24, 0.03, 0.95), Vector3(x * 0.33, 0, row * 0.6), Color.WHITE, 0, 0.005, t)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = Color(1.0, 0.84, 0.25, 0.85)
	return k.commit(mat)


static func drill_arm() -> Mesh:
	var k := MeshKit.new()
	for x in [-0.62, 0.62]:
		k.box(Vector3(0.13, 0.2, 1.7), Vector3(x, 0.0, 0.85), IRON, 0, 0.03)
	k.box(Vector3(1.4, 0.24, 0.24), Vector3(0, 0.0, 1.6), IRON, 0, 0.04)
	k.cylinder(0.3, 0.42, Vector3(0, 0, 1.62), INK, 0, 18, Basis(Vector3.RIGHT, PI * 0.5))
	return k.commit()


## A cone with a thread, like in a cartoon and unlike in the brochure.
static func drill_bit() -> Mesh:
	var k := MeshKit.new()
	var ahead := Basis(Vector3.RIGHT, PI * 0.5)
	k.cylinder(0.5, 1.35, Vector3(0, 0, 0.72), STEEL, 0, 22, ahead, 0.04)
	k.cylinder(0.54, 0.14, Vector3(0, 0, 0.05), RED, 0, 22, ahead)
	for i in 34:
		var f := i / 34.0
		var t := Basis(Vector3.BACK, f * TAU * 3.0)
		var r := lerpf(0.5, 0.06, f)
		k.box(Vector3(0.12, 0.14, 0.1), Vector3(0, 0, 0.1 + f * 1.25) + t * Vector3(0, r, 0), IRON, 0, 0.02, t)
	return k.commit()

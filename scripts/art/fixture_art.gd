class_name FixtureArt
extends RefCounted
## The things people screw onto a building: air conditioners, flower boxes, awnings, dishes, lamps,
## pictures, radiators. Drawn at design size with the wall behind them at -Z.

## Design size and material of every fixture.
const ITEMS := {
	"ac": [Vector3(0.72, 0.5, 0.42), "steel"],
	"flowers": [Vector3(1.05, 0.34, 0.3), "wood"],
	"awning": [Vector3(1.5, 0.5, 0.9), "wood"],
	"dish": [Vector3(0.6, 0.6, 0.45), "steel"],
	"lamp": [Vector3(0.24, 0.42, 0.34), "steel"],
	"vent": [Vector3(0.5, 0.4, 0.14), "steel"],
	"sign": [Vector3(1.5, 0.5, 0.14), "wood"],
	"laundry": [Vector3(1.3, 0.75, 0.5), "wood"],
	"picture": [Vector3(0.62, 0.48, 0.06), "wood"],
	"portrait": [Vector3(0.44, 0.6, 0.06), "wood"],
	"radiator": [Vector3(0.95, 0.52, 0.14), "steel"],
	"cupboard": [Vector3(0.9, 0.55, 0.28), "wood"],
	"clock": [Vector3(0.42, 0.42, 0.08), "wood"],
	"mirror": [Vector3(0.5, 0.7, 0.05), "glass"],
	"extinguisher": [Vector3(0.18, 0.46, 0.18), "steel"],
	"fuses": [Vector3(0.4, 0.56, 0.14), "steel"],
}

const DARK := Color("3a3540")
const CREAM := Color("f1e3c6")
const RED := Color("d8452e")
const PAINTS := ["4c8c9e", "e8a33d", "d8694f", "6f9a62", "a16fa6"]


static func draw(kit: MeshKit, item: String, s: Vector3, variant: int) -> void:
	var paint := Color(PAINTS[variant % PAINTS.size()])
	var plain := MeshKit.Pattern.PLAIN
	match item:
		"ac":
			kit.box(s - Vector3(0, 0, 0.04), Vector3(0, 0, 0.02), Color("ddd8cb"), plain, 0.04)
			var face := Basis(Vector3.RIGHT, PI * 0.5)
			kit.cylinder(0.19, 0.03, Vector3(-0.12, 0, s.z * 0.5 + 0.005), DARK, plain, 18, face)
			for a in 3:
				kit.box(Vector3(0.34, 0.05, 0.02), Vector3(-0.12, 0, s.z * 0.5 + 0.025), Color("a9b3b8"), plain, 0.01, Basis(Vector3.BACK, a * PI / 3.0 + variant))
			for y in 5:
				kit.box(Vector3(0.16, 0.025, 0.02), Vector3(0.24, (y - 2) * 0.075, s.z * 0.5), DARK, plain, 0.005)
			for x in [-0.25, 0.25]:
				kit.box(Vector3(0.05, 0.05, s.z), Vector3(x, -s.y * 0.5 - 0.03, 0), Color("5b6a75"), plain, 0.01)
		"flowers":
			kit.box(Vector3(s.x, 0.2, 0.26), Vector3(0, -0.07, 0), paint, MeshKit.Pattern.GRAIN, 0.03)
			for i in 7:
				var x := (i - 3) * 0.145
				kit.ball(Vector3(0.095, 0.085, 0.1), Vector3(x, 0.07, sin(i * 2.1) * 0.05), Color("5f9a4a").darkened(0.12 * (i % 2)), 8)
				kit.ball(Vector3.ONE * 0.05, Vector3(x + 0.02, 0.15 + 0.03 * (i % 3), 0.03), [Color("f2c14b"), Color("e8604c"), Color("f4ead6")][(i + variant) % 3], 7)
		"awning":
			var tilt := Basis(Vector3.RIGHT, 0.5)
			for i in 6:
				kit.box(Vector3(s.x / 6.0, 0.05, 0.98), Vector3((i - 2.5) * s.x / 6.0, 0, 0), CREAM if i % 2 else paint, plain, 0.012, tilt)
				kit.box(Vector3(s.x / 6.0, 0.16, 0.03), Vector3((i - 2.5) * s.x / 6.0, -0.3, 0.44), CREAM if i % 2 else paint, plain, 0.012)
			for x in [-0.7, 0.7]:
				kit.box(Vector3(0.035, 0.035, 0.86), Vector3(x, -0.24, 0), DARK, plain, 0.008)
		"dish":
			kit.cylinder(0.03, 0.4, Vector3(0, -0.12, -0.08), DARK, plain, 8, Basis(Vector3.RIGHT, 0.9))
			var up := Basis(Vector3.RIGHT, 0.95) * Basis(Vector3.BACK, 0.25)
			kit.lathe(PackedVector2Array([Vector2(0, 0.0), Vector2(0.16, 0.025), Vector2(0.29, 0.1), Vector2(0.3, 0.13), Vector2(0.27, 0.12), Vector2(0.15, 0.055), Vector2(0, 0.03)]),
					Vector3(0, 0.04, 0.02), Color("e9e4d8"), plain, 20, up)
			kit.cylinder(0.015, 0.3, Vector3(0, 0.1, 0.17), DARK, plain, 6, up)
			kit.ball(Vector3.ONE * 0.045, Vector3(0.02, 0.2, 0.28), RED, 8)
		"lamp":
			kit.box(Vector3(0.12, 0.2, 0.04), Vector3(0, 0, -s.z * 0.5 + 0.02), DARK, plain, 0.015)
			kit.box(Vector3(0.04, 0.04, 0.24), Vector3(0, 0.08, -0.03), DARK, plain, 0.01)
			kit.lathe(PackedVector2Array([Vector2(0.05, 0.1), Vector2(0.15, -0.06), Vector2(0.13, -0.06), Vector2(0.0, 0.05)]), Vector3(0, 0.06, 0.07), DARK, plain, 14)
			kit.ball(Vector3.ONE * 0.07, Vector3(0, 0.0, 0.07), Color("ffe9a8"), 10)
		"vent":
			kit.box(s, Vector3.ZERO, Color("a8b0b3"), plain, 0.02)
			for y in 4:
				kit.box(Vector3(s.x - 0.08, 0.05, 0.05), Vector3(0, (y - 1.5) * 0.085, s.z * 0.5), Color("7d878c"), plain, 0.008, Basis(Vector3.RIGHT, 0.6))
		"sign":
			kit.box(s, Vector3.ZERO, paint.darkened(0.25), plain, 0.04)
			kit.box(Vector3(s.x - 0.1, s.y - 0.1, 0.03), Vector3(0, 0, s.z * 0.5), CREAM, plain, 0.02)
			for i in 6:
				kit.box(Vector3(0.12, 0.2 + 0.04 * (i % 2), 0.03), Vector3((i - 2.5) * 0.2, 0, s.z * 0.5 + 0.02), paint.darkened(0.3), plain, 0.015)
		"laundry":
			for x in [-0.62, 0.62]:
				kit.box(Vector3(0.04, 0.04, s.z), Vector3(x, 0.33, 0), DARK, plain, 0.01)
			kit.box(Vector3(s.x, 0.015, 0.015), Vector3(0, 0.34, 0.2), CREAM, plain, 0.004)
			var cloths := ["f4ead6", "d8694f", "8fb4c9", "f2c14b"]
			for i in 4:
				var h := 0.32 + 0.12 * ((i * 7 + variant) % 3)
				kit.box(Vector3(0.24, h, 0.025), Vector3((i - 1.5) * 0.3, 0.33 - h * 0.5, 0.2), Color(cloths[(i + variant) % 4]), plain, 0.01, Basis(Vector3.RIGHT, 0.06 * (i - 1)))
		"picture", "portrait":
			kit.box(s, Vector3.ZERO, Color("9a6a35"), MeshKit.Pattern.GRAIN, 0.02)
			kit.box(Vector3(s.x - 0.1, s.y - 0.1, 0.02), Vector3(0, 0, s.z * 0.5), Color("bfe0e2"), plain, 0.005)
			if item == "picture":
				kit.box(Vector3(s.x - 0.1, 0.13, 0.02), Vector3(0, -s.y * 0.5 + 0.115, s.z * 0.5 + 0.004), Color("7fa85c"), plain, 0.004)
				kit.ball(Vector3(0.05, 0.05, 0.01), Vector3(0.13, 0.08, s.z * 0.5 + 0.012), Color("f2c14b"), 10)
			else:  # Every household owns a portrait of the inspector.
				kit.ball(Vector3(0.12, 0.1, 0.012), Vector3(0, -0.12, s.z * 0.5 + 0.012), Color("f2c14b"), 12)
				kit.ball(Vector3(0.08, 0.08, 0.014), Vector3(0.02, 0.02, s.z * 0.5 + 0.014), Color("f2c14b"), 12)
				kit.ball(Vector3(0.045, 0.018, 0.016), Vector3(0.09, 0.0, s.z * 0.5 + 0.018), Color("e8803a"), 8)
		"radiator":
			for i in 8:
				kit.box(Vector3(0.095, s.y, s.z), Vector3((i - 3.5) * 0.118, 0, 0), Color("ece6d8"), plain, 0.035)
			kit.box(Vector3(s.x + 0.1, 0.05, 0.05), Vector3(0.03, -s.y * 0.38, 0), Color("cfc8b8"), plain, 0.015)
			kit.cylinder(0.05, 0.09, Vector3(s.x * 0.5 + 0.06, -s.y * 0.38, 0), RED, plain, 10, Basis(Vector3.BACK, PI * 0.5))
		"cupboard":
			kit.box(s, Vector3.ZERO, paint, plain, 0.025)
			for x in [-1.0, 1.0]:
				kit.box(Vector3(s.x * 0.46, s.y - 0.08, 0.03), Vector3(x * s.x * 0.24, 0, s.z * 0.5), paint.lightened(0.18), plain, 0.015)
				kit.ball(Vector3.ONE * 0.025, Vector3(x * 0.05, -0.1, s.z * 0.5 + 0.03), Color("f2c14b"), 6)
		"clock":
			var turn := Basis(Vector3.RIGHT, PI * 0.5)
			kit.cylinder(0.21, 0.07, Vector3.ZERO, DARK, plain, 20, turn)
			kit.cylinder(0.175, 0.03, Vector3(0, 0, 0.035), CREAM, plain, 20, turn)
			kit.box(Vector3(0.022, 0.13, 0.012), Vector3(0, 0.055, 0.055), DARK, plain, 0.003)
			kit.box(Vector3(0.1, 0.022, 0.012), Vector3(0.045, 0, 0.055), RED, plain, 0.003)
		"mirror":
			kit.box(s, Vector3.ZERO, Color("cfa24a"), plain, 0.02)
			kit.box(Vector3(s.x - 0.08, s.y - 0.08, 0.015), Vector3(0, 0, s.z * 0.5), Color("d3ecee"), plain, 0.004)
		"extinguisher":
			kit.cylinder(0.075, 0.32, Vector3(0, -0.04, 0), RED, plain, 14)
			kit.cylinder(0.035, 0.06, Vector3(0, 0.15, 0), DARK, plain, 10)
			kit.box(Vector3(0.03, 0.03, 0.13), Vector3(0, 0.2, 0.03), DARK, plain, 0.008)
		"fuses":
			kit.box(s, Vector3.ZERO, Color("8b979c"), plain, 0.02)
			kit.box(Vector3(s.x - 0.08, s.y - 0.08, 0.02), Vector3(0, 0, s.z * 0.5), Color("a9b5ba"), plain, 0.01)
			kit.box(Vector3(0.14, 0.12, 0.02), Vector3(0, 0.1, s.z * 0.5 + 0.012), Color("f2c14b"), plain, 0.006)
			kit.box(Vector3(0.05, 0.26, 0.05), Vector3(0, s.y * 0.5 + 0.12, 0), Color("8b979c"), plain, 0.01)

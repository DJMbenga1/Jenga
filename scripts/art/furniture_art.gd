class_name FurnitureArt
extends RefCounted
## Toy-like furniture meshes. Every mesh is centred on its bounding box, front facing +Z.

const CREAM := Color("fff4dc")
const MINT := Color("8fd3bf")
const CORAL := Color("ef6f5e")
const TEAL := Color("2f8f94")
const MUSTARD := Color("eeb23c")
const NAVY := Color("33476b")
const WALNUT := Color("a5673a")
const OAK := Color("d9a35c")
const INK := Color("2a2530")
const LEAF := Color("5fa956")
const STEEL := Color("c4ccd2")

static var _cache: Dictionary = {}


static func mesh_for(id: String, s: Vector3) -> ArrayMesh:
	if not _cache.has(id):
		var k := MeshKit.new()
		_draw(id, k, s, -s.y * 0.5)
		_cache[id] = k.commit()
	return _cache[id]


static func ball_mesh(radius: float) -> ArrayMesh:
	var key := "ball%f" % radius
	if not _cache.has(key):
		var k := MeshKit.new()
		k.ball(Vector3.ONE * radius, Vector3.ZERO, Color("6b3fa0"), 28)
		for a in [[0.0, 0.0], [0.42, 0.1], [0.2, 0.42]]:
			var dir := Vector3(a[0], a[1], 1.0).normalized()
			k.ball(Vector3.ONE * radius * 0.13, dir * radius * 0.94, INK, 10)
		k.cylinder(radius * 1.004, radius * 0.16, Vector3(0, -radius * 0.05, 0), Color("f2b63d"),
				MeshKit.Pattern.PLAIN, 28)
		_cache[key] = k.commit()
	return _cache[key]


## `f` is the floor height in mesh space.
static func _draw(id: String, k: MeshKit, s: Vector3, f: float) -> void:
	var hx := s.x * 0.5
	var hz := s.z * 0.5
	match id:
		"fridge":
			k.box(Vector3(s.x, s.y - 0.06, s.z - 0.08), Vector3(0, 0.03, -0.04), MINT, 0, 0.09)
			k.box(Vector3(s.x - 0.04, s.y * 0.6, 0.1), Vector3(0, f + s.y * 0.34, hz - 0.05), MINT.lightened(0.18), 0, 0.045)
			k.box(Vector3(s.x - 0.04, s.y * 0.31, 0.1), Vector3(0, f + s.y * 0.81, hz - 0.05), MINT.lightened(0.18), 0, 0.045)
			k.box(Vector3(0.05, 0.42, 0.07), Vector3(-hx + 0.14, f + s.y * 0.46, hz + 0.02), STEEL, 0, 0.02)
			k.box(Vector3(0.05, 0.22, 0.07), Vector3(-hx + 0.14, f + s.y * 0.76, hz + 0.02), STEEL, 0, 0.02)
			k.box(Vector3(0.12, 0.1, 0.02), Vector3(0.12, f + s.y * 0.82, hz + 0.01), CORAL, 0, 0.01)
			k.box(Vector3(0.1, 0.14, 0.02), Vector3(0.2, f + s.y * 0.48, hz + 0.01), MUSTARD, 0, 0.01)
		"stove":
			k.box(Vector3(s.x, s.y - 0.08, s.z), Vector3(0, -0.04, 0), CREAM, 0, 0.05)
			k.box(Vector3(s.x + 0.02, 0.06, s.z + 0.02), Vector3(0, -f - 0.08, 0), INK, 0, 0.02)
			for x in [-0.19, 0.19]:
				for z in [-0.17, 0.17]:
					k.cylinder(0.12, 0.04, Vector3(x, -f - 0.04, z), CORAL.darkened(0.25), 0, 14)
			k.box(Vector3(s.x - 0.16, 0.4, 0.04), Vector3(0, -0.12, hz), INK, 0, 0.03)
			k.box(Vector3(s.x - 0.2, 0.045, 0.06), Vector3(0, 0.13, hz + 0.03), STEEL, 0, 0.02)
			for i in 4:
				k.cylinder(0.04, 0.05, Vector3(-0.24 + i * 0.16, 0.26, hz + 0.01), CORAL, 0, 10, Basis(Vector3.RIGHT, PI * 0.5))
		"counter":
			k.box(Vector3(s.x, s.y - 0.14, s.z - 0.06), Vector3(0, -0.03, -0.03), TEAL, 0, 0.03)
			k.box(Vector3(s.x + 0.03, 0.08, s.z), Vector3(0, -f - 0.04, 0), CREAM, 0, 0.03)
			for x in [-0.29, 0.29]:
				k.box(Vector3(0.52, 0.6, 0.04), Vector3(x, -0.04, hz - 0.05), TEAL.lightened(0.14), 0, 0.025)
				k.ball(Vector3.ONE * 0.035, Vector3(x * 0.3, 0.12, hz), MUSTARD, 8)
		"table", "coffee_table", "desk":
			var top := MUSTARD if id == "coffee_table" else (WALNUT if id == "desk" else OAK)
			k.box(Vector3(s.x, 0.09, s.z), Vector3(0, -f - 0.045, 0), top, MeshKit.Pattern.PLAIN, 0.04)
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					k.cylinder(0.05, s.y - 0.08, Vector3(x * (hx - 0.1), -0.04, z * (hz - 0.1)), top.darkened(0.2), 0, 10, Basis(), 0.065)
			if id == "desk":
				k.box(Vector3(0.42, 0.5, s.z - 0.12), Vector3(hx - 0.28, 0.08, 0), WALNUT.lightened(0.1), 0, 0.03)
				k.box(Vector3(0.36, 0.03, 0.26), Vector3(-0.1, -f + 0.0, 0.0), NAVY, 0, 0.01)
		"chair":
			var seat := f + 0.46
			k.box(Vector3(s.x, 0.09, s.z), Vector3(0, seat, 0), CORAL, 0, 0.04)
			k.box(Vector3(s.x - 0.02, 0.4, 0.07), Vector3(0, seat + 0.29, -hz + 0.04), CORAL, 0, 0.04)
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					k.cylinder(0.03, 0.44, Vector3(x * (hx - 0.06), f + 0.22, z * (hz - 0.06)), WALNUT, 0, 8)
		"toilet":
			k.ball(Vector3(0.25, 0.2, 0.32), Vector3(0, f + 0.34, 0.06), CREAM, 18)
			k.cylinder(0.17, 0.3, Vector3(0, f + 0.15, 0.0), CREAM, 0, 14, Basis(), 0.14)
			k.cylinder(0.27, 0.06, Vector3(0, f + 0.47, 0.07), Color("f7e6bf"), 0, 18)
			k.box(Vector3(s.x - 0.06, 0.42, 0.24), Vector3(0, f + 0.68, -hz + 0.13), CREAM, 0, 0.05)
			k.box(Vector3(s.x, 0.07, 0.28), Vector3(0, f + 0.91, -hz + 0.14), CREAM, 0, 0.03)
			k.ball(Vector3(0.05, 0.03, 0.05), Vector3(0, f + 0.95, -hz + 0.14), STEEL, 8)
		"bathtub":
			k.box(Vector3(s.x, s.y - 0.16, s.z), Vector3(0, 0.04, 0), CREAM, 0, 0.16)
			k.box(Vector3(s.x - 0.22, 0.06, s.z - 0.22), Vector3(0, -f - 0.05, 0), Color("6cc3dc"), 0, 0.03)
			k.box(Vector3(s.x + 0.04, 0.08, 0.13), Vector3(0, -f - 0.05, hz - 0.05), CREAM, 0, 0.04)
			k.box(Vector3(s.x + 0.04, 0.08, 0.13), Vector3(0, -f - 0.05, -hz + 0.05), CREAM, 0, 0.04)
			k.box(Vector3(0.13, 0.08, s.z), Vector3(hx - 0.04, -f - 0.05, 0), CREAM, 0, 0.04)
			k.box(Vector3(0.13, 0.08, s.z), Vector3(-hx + 0.04, -f - 0.05, 0), CREAM, 0, 0.04)
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					k.ball(Vector3.ONE * 0.08, Vector3(x * (hx - 0.2), f + 0.08, z * (hz - 0.12)), MUSTARD, 10)
			k.cylinder(0.035, 0.22, Vector3(-hx + 0.08, -f + 0.05, 0), STEEL, 0, 10)
		"sink":
			k.cylinder(0.1, s.y - 0.2, Vector3(0, -0.1, -0.02), CREAM, 0, 14)
			k.box(Vector3(s.x, 0.2, s.z), Vector3(0, -f - 0.12, 0), CREAM, 0, 0.08)
			k.box(Vector3(s.x - 0.2, 0.03, s.z - 0.2), Vector3(0, -f - 0.015, 0.03), Color("9ad6e4"), 0, 0.01)
			k.cylinder(0.025, 0.16, Vector3(0, -f + 0.03, -hz + 0.08), STEEL, 0, 8)
		"sofa":
			k.box(Vector3(s.x, 0.34, s.z), Vector3(0, f + 0.24, 0), TEAL, 0, 0.09)
			k.box(Vector3(s.x - 0.1, 0.5, 0.26), Vector3(0, f + 0.58, -hz + 0.14), TEAL, 0, 0.11)
			for x in [-1.0, 1.0]:
				k.box(Vector3(0.24, 0.56, s.z), Vector3(x * (hx - 0.12), f + 0.32, 0), TEAL.darkened(0.08), 0, 0.1)
				k.box(Vector3(s.x * 0.36, 0.16, s.z - 0.3), Vector3(x * s.x * 0.185, f + 0.46, 0.1), TEAL.lightened(0.14), 0, 0.07)
				k.box(Vector3(0.09, 0.1, 0.09), Vector3(x * (hx - 0.12), f + 0.04, hz - 0.12), WALNUT, 0, 0.02)
			k.box(Vector3(0.34, 0.32, 0.14), Vector3(-0.5, f + 0.68, -0.06), MUSTARD, 0, 0.06, Basis(Vector3.RIGHT, -0.35))
		"tv":
			k.box(Vector3(s.x, 0.42, s.z), Vector3(0, f + 0.21, 0), WALNUT, 0, 0.04)
			k.box(Vector3(s.x * 0.44, 0.26, 0.03), Vector3(-s.x * 0.23, f + 0.22, hz), OAK, 0, 0.02)
			k.box(Vector3(s.x * 0.44, 0.26, 0.03), Vector3(s.x * 0.23, f + 0.22, hz), OAK, 0, 0.02)
			k.box(Vector3(1.05, 0.7, 0.2), Vector3(0, f + 0.82, 0), INK, 0, 0.06)
			k.box(Vector3(0.88, 0.54, 0.03), Vector3(0, f + 0.83, 0.1), Color("5bb6c9"), 0, 0.02)
			k.box(Vector3(0.3, 0.06, 0.16), Vector3(0, f + 0.45, 0), INK, 0, 0.02)
		"bookshelf":
			k.box(Vector3(s.x, s.y, 0.05), Vector3(0, 0, -hz + 0.03), WALNUT.darkened(0.15), 0, 0.01)
			for x in [-1.0, 1.0]:
				k.box(Vector3(0.07, s.y, s.z), Vector3(x * (hx - 0.035), 0, 0), WALNUT, 0, 0.02)
			var tones := [CORAL, TEAL, MUSTARD, NAVY, CREAM, LEAF]
			for shelf in 5:
				var y := f + 0.04 + shelf * (s.y - 0.08) / 4.0
				k.box(Vector3(s.x, 0.06, s.z), Vector3(0, y, 0), WALNUT, 0, 0.015)
				if shelf == 4:
					break
				var x := -hx + 0.12
				var i := shelf * 3
				while x < hx - 0.14:
					var w := 0.06 + 0.03 * (i * 7 % 3)
					var h := 0.24 + 0.05 * (i * 5 % 3)
					k.box(Vector3(w, h, s.z * 0.62), Vector3(x + w * 0.5, y + 0.03 + h * 0.5, 0.0), tones[i % 6], 0, 0.012)
					x += w + 0.008
					i += 1
					if i % 7 == 0:
						x += 0.12
		"lamp":
			k.cylinder(0.17, 0.05, Vector3(0, f + 0.025, 0), INK, 0, 16)
			k.cylinder(0.022, s.y - 0.3, Vector3(0, -0.12, 0), INK, 0, 8)
			k.cylinder(0.22, 0.34, Vector3(0, -f - 0.18, 0), Color("ffd98a"), 0, 18, Basis(), 0.14)
		"plant":
			k.cylinder(0.16, 0.34, Vector3(0, f + 0.17, 0), CORAL, 0, 16, Basis(), 0.22)
			k.cylinder(0.18, 0.03, Vector3(0, f + 0.33, 0), Color("5a3b28"), 0, 14)
			k.ball(Vector3(0.24, 0.3, 0.24), Vector3(0, f + 0.72, 0), LEAF, 12)
			k.ball(Vector3(0.17, 0.22, 0.17), Vector3(0.13, f + 0.92, 0.06), LEAF.lightened(0.14), 12)
			k.ball(Vector3(0.16, 0.18, 0.16), Vector3(-0.14, f + 0.85, -0.05), LEAF.darkened(0.12), 12)
		"bed":
			k.box(Vector3(s.x, 0.24, s.z), Vector3(0, f + 0.2, 0), WALNUT, 0, 0.04)
			k.box(Vector3(s.x - 0.08, 0.24, s.z - 0.12), Vector3(0, f + 0.4, 0.02), CREAM, 0, 0.09)
			k.box(Vector3(s.x - 0.02, 0.16, s.z * 0.6), Vector3(0, f + 0.47, s.z * 0.18), CORAL, 0, 0.07)
			k.box(Vector3(s.x, 0.8, 0.1), Vector3(0, 0, -hz + 0.05), WALNUT, 0, 0.05)
			for x in [-0.32, 0.32]:
				k.box(Vector3(0.52, 0.16, 0.34), Vector3(x, f + 0.57, -hz + 0.34), Color.WHITE, 0, 0.08)
		"wardrobe":
			k.box(s - Vector3(0, 0.06, 0.04), Vector3(0, 0.03, -0.02), OAK, 0, 0.05)
			for x in [-1.0, 1.0]:
				k.box(Vector3(hx - 0.06, s.y - 0.26, 0.05), Vector3(x * hx * 0.5, 0.04, hz - 0.02), OAK.lightened(0.16), 0, 0.03)
				k.ball(Vector3.ONE * 0.04, Vector3(x * 0.07, 0.0, hz + 0.02), INK, 8)
		"dresser", "nightstand":
			k.box(Vector3(s.x, s.y - 0.06, s.z - 0.04), Vector3(0, 0.03, -0.02), NAVY.lightened(0.18), 0, 0.04)
			var rows := 3 if id == "dresser" else 2
			for i in rows:
				var h := (s.y - 0.18) / rows
				var y := f + 0.12 + h * (i + 0.5)
				k.box(Vector3(s.x - 0.1, h - 0.04, 0.04), Vector3(0, y, hz - 0.02), CREAM, 0, 0.025)
				k.ball(Vector3.ONE * 0.03, Vector3(0, y, hz + 0.01), MUSTARD, 8)
		"washer":
			k.box(s, Vector3.ZERO, CREAM, 0, 0.06)
			k.cylinder(0.25, 0.06, Vector3(0, -0.05, hz), STEEL, 0, 22, Basis(Vector3.RIGHT, PI * 0.5))
			k.cylinder(0.19, 0.08, Vector3(0, -0.05, hz), Color("4fa3c0"), 0, 22, Basis(Vector3.RIGHT, PI * 0.5))
			k.box(Vector3(s.x - 0.08, 0.13, 0.03), Vector3(0, -f - 0.12, hz), TEAL, 0, 0.02)
			k.cylinder(0.04, 0.04, Vector3(0.22, -f - 0.12, hz + 0.02), CORAL, 0, 10, Basis(Vector3.RIGHT, PI * 0.5))
		"crate":
			k.box(s - Vector3.ONE * 0.05, Vector3.ZERO, OAK.darkened(0.12), MeshKit.Pattern.PLAIN, 0.02)
			for a in [-1.0, 1.0]:
				for b in [-1.0, 1.0]:
					k.box(Vector3(s.x, 0.1, 0.1), Vector3(0, a * (hx - 0.05), b * (hz - 0.05)), OAK, 0, 0.02)
					k.box(Vector3(0.1, s.y, 0.1), Vector3(a * (hx - 0.05), 0, b * (hz - 0.05)), OAK, 0, 0.02)
					k.box(Vector3(0.1, 0.1, s.z), Vector3(a * (hx - 0.05), b * (hx - 0.05), 0), OAK, 0, 0.02)
		"vending":
			k.box(s, Vector3.ZERO, CORAL, 0, 0.07)
			k.box(Vector3(s.x * 0.62, s.y * 0.66, 0.04), Vector3(-s.x * 0.13, s.y * 0.1, hz), Color("23303f"), 0, 0.03)
			var tones2 := [MUSTARD, MINT, CREAM, TEAL]
			for r in 4:
				for c in 4:
					k.box(Vector3(0.1, 0.16, 0.05), Vector3(-0.38 + c * 0.16, s.y * 0.32 - r * 0.29, hz + 0.02), tones2[(r + c) % 4], 0, 0.02)
			k.box(Vector3(0.16, 0.34, 0.03), Vector3(hx - 0.15, 0.16, hz + 0.01), CREAM, 0, 0.02)
			k.box(Vector3(s.x * 0.6, 0.18, 0.04), Vector3(-s.x * 0.1, f + 0.28, hz), INK, 0, 0.02)
		"mailboxes":
			k.box(s, Vector3.ZERO, NAVY.lightened(0.1), 0, 0.03)
			for r in 4:
				for c in 3:
					k.box(Vector3(0.34, 0.28, 0.03), Vector3(-0.38 + c * 0.38, 0.48 - r * 0.32, hz), STEEL, 0, 0.02)
					k.box(Vector3(0.18, 0.03, 0.02), Vector3(-0.38 + c * 0.38, 0.54 - r * 0.32, hz + 0.02), INK, 0, 0.005)
		"toaster":
			k.box(s, Vector3.ZERO, CORAL, 0, 0.07)
			for z in [-0.045, 0.045]:
				k.box(Vector3(s.x * 0.66, 0.12, 0.035), Vector3(0, -f, z), Color("c98b4a"), 0, 0.015)
		"bowl":
			k.cylinder(0.1, 0.13, Vector3(0, f + 0.07, 0), TEAL, 0, 16, Basis(), 0.21)
			for p in [[Vector3(-0.07, 0.03, 0.03), CORAL], [Vector3(0.08, 0.03, -0.02), MUSTARD], [Vector3(0.0, 0.05, -0.08), LEAF], [Vector3(0.02, 0.07, 0.06), Color("f08a2c")]]:
				k.ball(Vector3.ONE * 0.08, p[0], p[1], 10)
		"microwave":
			k.box(s, Vector3.ZERO, STEEL, 0, 0.04)
			k.box(Vector3(s.x * 0.64, s.y - 0.1, 0.03), Vector3(-0.08, 0, hz), INK, 0, 0.02)
			for i in 3:
				k.box(Vector3(0.09, 0.05, 0.03), Vector3(hx - 0.09, 0.09 - i * 0.08, hz), MUSTARD, 0, 0.01)
		"clock":
			k.cylinder(0.12, 0.1, Vector3(0, 0.0, 0), CORAL, 0, 18, Basis(Vector3.RIGHT, PI * 0.5))
			k.cylinder(0.095, 0.03, Vector3(0, 0.0, 0.05), CREAM, 0, 18, Basis(Vector3.RIGHT, PI * 0.5))
			for x in [-0.07, 0.07]:
				k.ball(Vector3.ONE * 0.045, Vector3(x, 0.11, 0), MUSTARD, 8)
			k.box(Vector3(0.012, 0.07, 0.02), Vector3(0, 0.03, 0.07), INK, 0, 0.003)
		_:
			k.box(s, Vector3.ZERO, OAK)

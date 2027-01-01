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


## `s` is the design size; the finished mesh is `scale` times larger.
static func mesh_for(id: String, s: Vector3, scale := 1.0) -> ArrayMesh:
	if not _cache.has(id):
		var k := MeshKit.new()
		_draw(id, k, s, -s.y * 0.5)
		_cache[id] = k.enlarge(scale).commit()
	return _cache[id]


## Small things that come out of broken furniture, drawn at full size.
static func content_mesh(id: String, s: Vector3, tint: Color) -> ArrayMesh:
	var key := "%s|%s" % [id, tint.to_html()]
	if not _cache.has(key):
		var k := MeshKit.new()
		match id:
			"can":
				var side := Basis(Vector3.BACK, PI * 0.5)
				k.cylinder(s.y * 0.5, s.x * 0.86, Vector3.ZERO, tint, MeshKit.Pattern.PLAIN, 12, side)
				k.cylinder(s.y * 0.43, s.x, Vector3.ZERO, STEEL, MeshKit.Pattern.PLAIN, 12, side)
			"fruit":
				k.ball(Vector3.ONE * s.x * 0.5, Vector3.ZERO, tint, 12)
				k.cylinder(0.018, 0.1, Vector3(0, s.y * 0.52, 0), WALNUT, MeshKit.Pattern.PLAIN, 6)
			"ball":
				k.ball(Vector3.ONE * s.x * 0.5, Vector3.ZERO, tint, 14)
				k.cylinder(s.x * 0.505, s.x * 0.16, Vector3.ZERO, CREAM, MeshKit.Pattern.PLAIN, 14)
			"duckling":
				var r := s.x * 0.5
				k.ball(Vector3(r, r * 0.8, r * 1.1), Vector3(0, -r * 0.15, 0), tint, 14)
				k.ball(Vector3.ONE * r * 0.62, Vector3(0, r * 0.75, r * 0.45), tint, 14)
				k.ball(Vector3(r * 0.34, r * 0.13, r * 0.34), Vector3(0, r * 0.68, r * 1.05), Color("f47a1f"), 10)
				for x: float in [-1.0, 1.0]:
					k.ball(Vector3.ONE * r * 0.1, Vector3(x * r * 0.27, r * 0.92, r * 0.95), INK, 8)
			"book":
				k.box(s, Vector3.ZERO, tint, MeshKit.Pattern.PLAIN, 0.02)
				k.box(s * Vector3(0.96, 0.66, 1.02), Vector3(0.02, 0, 0), CREAM, MeshKit.Pattern.PLAIN, 0.01)
			"parcel":
				k.box(s, Vector3.ZERO, tint, MeshKit.Pattern.PLAIN, 0.03)
				k.box(s * Vector3(0.16, 1.02, 1.02), Vector3.ZERO, CREAM, MeshKit.Pattern.PLAIN, 0.01)
			_:
				k.box(s, Vector3.ZERO, tint, MeshKit.Pattern.PLAIN, minf(s.y * 0.42, 0.13))
		_cache[key] = k.commit()
	return _cache[key]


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
		"piano":
			k.box(Vector3(s.x, s.y - 0.1, 0.34), Vector3(0, 0.0, -hz + 0.18), INK, 0, 0.04)
			k.box(Vector3(s.x + 0.02, 0.06, 0.4), Vector3(0, -f - 0.05, -hz + 0.2), INK.lightened(0.1), 0, 0.02)
			k.box(Vector3(s.x, 0.12, s.z), Vector3(0, f + 0.62, 0), INK, 0, 0.03)
			k.box(Vector3(s.x - 0.16, 0.05, 0.2), Vector3(0, f + 0.69, hz - 0.12), Color.WHITE, 0, 0.01)
			for i in 14:
				if i % 7 != 2 and i % 7 != 6:
					k.box(Vector3(0.035, 0.05, 0.11), Vector3(-0.58 + i * 0.09, f + 0.72, hz - 0.17), INK, 0, 0.006)
			for x in [-1.0, 1.0]:
				k.cylinder(0.05, 0.6, Vector3(x * (hx - 0.08), f + 0.3, hz - 0.08), INK, 0, 10)
			k.box(Vector3(0.5, 0.28, 0.02), Vector3(0, f + 0.94, -hz + 0.37), CREAM, 0, 0.01, Basis(Vector3.RIGHT, -0.2))
		"aquarium":
			k.box(Vector3(s.x, 0.6, s.z), Vector3(0, f + 0.3, 0), WALNUT, 0, 0.03)
			k.box(Vector3(s.x - 0.04, 0.5, s.z - 0.04), Vector3(0, f + 0.88, 0), Color("4fb4d6"), 0, 0.02)
			k.box(Vector3(s.x, 0.07, s.z), Vector3(0, -f - 0.05, 0), INK, 0, 0.02)
			k.box(Vector3(s.x - 0.02, 0.08, s.z - 0.02), Vector3(0, f + 0.66, 0), Color("e8cf94"), 0, 0.02)
			for p in [[Vector3(-0.28, 0.95, 0.0), CORAL], [Vector3(0.12, 0.84, 0.0), MUSTARD], [Vector3(0.33, 1.0, 0.0), CORAL]]:
				var at: Vector3 = p[0] + Vector3(0, f, hz - 0.01)
				k.ball(Vector3(0.085, 0.055, 0.03), at, p[1], 10)
				k.box(Vector3(0.05, 0.08, 0.02), at - Vector3(0.09, 0, 0), p[1], 0, 0.01)
			for x in [-0.42, 0.44]:
				k.ball(Vector3(0.04, 0.16, 0.03), Vector3(x, f + 0.82, hz - 0.02), LEAF, 8)
		"grandclock":
			k.box(Vector3(s.x, 0.4, s.z), Vector3(0, f + 0.2, 0), WALNUT, 0, 0.04)
			k.box(Vector3(s.x - 0.14, 1.1, s.z - 0.1), Vector3(0, f + 0.92, 0), WALNUT.lightened(0.08), 0, 0.03)
			k.box(Vector3(s.x, 0.55, s.z), Vector3(0, f + 1.68, 0), WALNUT, 0, 0.05)
			k.ball(Vector3(s.x * 0.45, 0.14, s.z * 0.45), Vector3(0, -f - 0.12, 0), WALNUT.darkened(0.15), 14)
			k.cylinder(0.2, 0.04, Vector3(0, f + 1.68, hz), CREAM, 0, 20, Basis(Vector3.RIGHT, PI * 0.5))
			k.box(Vector3(0.02, 0.14, 0.02), Vector3(0, f + 1.74, hz + 0.03), INK, 0, 0.004)
			k.box(Vector3(0.1, 0.02, 0.02), Vector3(0.05, f + 1.68, hz + 0.03), INK, 0, 0.004)
			k.box(Vector3(0.22, 0.85, 0.02), Vector3(0, f + 0.92, hz - 0.05), INK, 0, 0.02)
			k.cylinder(0.075, 0.03, Vector3(0, f + 0.66, hz - 0.03), MUSTARD, 0, 16, Basis(Vector3.RIGHT, PI * 0.5))
		"armchair":
			k.box(Vector3(s.x, 0.34, s.z), Vector3(0, f + 0.25, 0), CORAL, 0, 0.09)
			k.box(Vector3(s.x - 0.08, 0.62, 0.26), Vector3(0, f + 0.64, -hz + 0.14), CORAL, 0, 0.12)
			k.box(Vector3(s.x - 0.42, 0.16, s.z - 0.28), Vector3(0, f + 0.47, 0.1), CORAL.lightened(0.16), 0, 0.07)
			for x in [-1.0, 1.0]:
				k.box(Vector3(0.22, 0.58, s.z), Vector3(x * (hx - 0.11), f + 0.33, 0), CORAL.darkened(0.08), 0, 0.1)
		"arcade":
			k.box(Vector3(s.x, s.y, 0.5), Vector3(0, 0, -hz + 0.25), NAVY, 0, 0.04)
			k.box(Vector3(s.x, 0.85, s.z), Vector3(0, f + 0.42, 0), NAVY, 0, 0.04)
			k.box(Vector3(s.x, 0.3, 0.72), Vector3(0, -f - 0.16, -0.06), MUSTARD, 0, 0.04)
			k.box(Vector3(s.x - 0.14, 0.5, 0.05), Vector3(0, f + 1.24, 0.09), INK, 0, 0.02, Basis(Vector3.RIGHT, -0.18))
			k.box(Vector3(s.x - 0.24, 0.4, 0.05), Vector3(0, f + 1.24, 0.11), Color("6fe3b4"), 0, 0.02, Basis(Vector3.RIGHT, -0.18))
			k.box(Vector3(s.x - 0.04, 0.07, 0.36), Vector3(0, f + 0.89, 0.22), CORAL, 0, 0.02, Basis(Vector3.RIGHT, 0.15))
			k.cylinder(0.014, 0.12, Vector3(-0.18, f + 0.98, 0.24), STEEL, 0, 8)
			k.ball(Vector3.ONE * 0.042, Vector3(-0.18, f + 1.06, 0.24), Color("e8382f"), 10)
			for x in [0.06, 0.18]:
				k.cylinder(0.04, 0.03, Vector3(x, f + 0.94, 0.26), MUSTARD, 0, 10)
			k.box(Vector3(0.34, 0.3, 0.02), Vector3(0, f + 0.4, hz), INK, 0, 0.02)
		"cooler":
			k.box(Vector3(s.x, 0.9, s.z), Vector3(0, f + 0.45, 0), CREAM, 0, 0.05)
			k.cylinder(0.17, 0.4, Vector3(0, f + 1.12, 0), Color("6cc3dc"), 0, 18)
			k.cylinder(0.08, 0.1, Vector3(0, f + 0.93, 0), Color("6cc3dc").darkened(0.1), 0, 12)
			k.box(Vector3(0.24, 0.2, 0.04), Vector3(0, f + 0.66, hz), INK, 0, 0.02)
			for x in [-0.06, 0.06]:
				k.box(Vector3(0.05, 0.06, 0.07), Vector3(x, f + 0.72, hz + 0.02), CORAL if x > 0.0 else TEAL, 0, 0.01)
		"treadmill":
			k.box(Vector3(s.x, 0.18, s.z), Vector3(0, f + 0.12, 0), INK, 0, 0.05)
			k.box(Vector3(s.x - 0.2, 0.03, s.z - 0.24), Vector3(0, f + 0.22, 0.04), Color("565d68"), 0, 0.01)
			for x in [-1.0, 1.0]:
				k.box(Vector3(0.07, 1.05, 0.08), Vector3(x * (hx - 0.05), f + 0.7, -hz + 0.18), STEEL, 0, 0.02, Basis(Vector3.RIGHT, -0.08))
				k.box(Vector3(0.06, 0.06, 0.55), Vector3(x * (hx - 0.05), f + 0.92, -hz + 0.42), STEEL, 0, 0.02)
			k.box(Vector3(s.x, 0.26, 0.12), Vector3(0, -f - 0.12, -hz + 0.12), INK, 0, 0.04, Basis(Vector3.RIGHT, -0.35))
			k.box(Vector3(0.4, 0.14, 0.03), Vector3(0, -f - 0.1, -hz + 0.2), Color("6fe3b4"), 0, 0.01, Basis(Vector3.RIGHT, -0.35))
		"statue":
			k.box(Vector3(s.x, 0.12, s.z), Vector3(0, f + 0.06, 0), CREAM.darkened(0.12), MeshKit.Pattern.CONCRETE, 0.03)
			k.box(Vector3(s.x - 0.14, 0.8, s.z - 0.14), Vector3(0, f + 0.5, 0), CREAM.darkened(0.05), MeshKit.Pattern.CONCRETE, 0.03)
			k.box(Vector3(s.x - 0.02, 0.1, s.z - 0.02), Vector3(0, f + 0.93, 0), CREAM.darkened(0.12), MeshKit.Pattern.CONCRETE, 0.03)
			k.ball(Vector3(0.27, 0.2, 0.18), Vector3(0, f + 1.12, 0), CREAM, 16)
			k.cylinder(0.08, 0.16, Vector3(0, f + 1.26, 0), CREAM, 0, 12)
			k.ball(Vector3(0.16, 0.19, 0.17), Vector3(0, f + 1.44, 0.01), CREAM, 16)
			k.ball(Vector3(0.21, 0.13, 0.22), Vector3(0, f + 1.54, 0), CREAM.darkened(0.06), 18, Basis(), 0.0, 1.0)
			k.cylinder(0.25, 0.03, Vector3(0, f + 1.55, 0.02), CREAM.darkened(0.06), 0, 20)
			k.box(Vector3(0.14, 0.035, 0.05), Vector3(0, f + 1.38, 0.17), CREAM.darkened(0.2), 0, 0.012)
			k.box(Vector3(0.28, 0.12, 0.02), Vector3(0, f + 0.62, hz - 0.06), MUSTARD, 0, 0.01)
		"barbell":
			k.cylinder(0.022, s.x, Vector3.ZERO, STEEL, 0, 10, Basis(Vector3.BACK, PI * 0.5))
			for x in [-1.0, 1.0]:
				k.cylinder(s.y * 0.5, 0.09, Vector3(x * (hx - 0.14), 0, 0), INK, 0, 20, Basis(Vector3.BACK, PI * 0.5))
				k.cylinder(s.y * 0.36, 0.08, Vector3(x * (hx - 0.05), 0, 0), CORAL, 0, 20, Basis(Vector3.BACK, PI * 0.5))
		"gramophone":
			k.box(Vector3(s.x, 0.18, s.z), Vector3(0, f + 0.09, 0), WALNUT, 0, 0.03)
			k.cylinder(0.16, 0.02, Vector3(0, f + 0.2, 0.02), INK, 0, 20)
			k.cylinder(0.02, 0.24, Vector3(0, f + 0.3, -0.15), MUSTARD, 0, 8)
			k.cylinder(0.03, 0.3, Vector3(0, f + 0.47, 0.02), MUSTARD, 0, 18, Basis(Vector3.RIGHT, PI * 0.36), 0.2)
		"vase":
			k.cylinder(0.08, 0.2, Vector3(0, f + 0.1, 0), Color("3f6fb5"), 0, 16, Basis(), 0.15)
			k.ball(Vector3(0.155, 0.13, 0.155), Vector3(0, f + 0.25, 0), Color("3f6fb5"), 16)
			k.cylinder(0.12, 0.18, Vector3(0, f + 0.42, 0), CREAM, 0, 16, Basis(), 0.06)
			k.cylinder(0.06, 0.08, Vector3(0, f + 0.55, 0), Color("3f6fb5"), 0, 16, Basis(), 0.1)
		"beanbag":
			k.ball(Vector3(hx, 0.24, hz), Vector3(0, f + 0.24, 0), Color("b06fd0"), 18)
			k.ball(Vector3(hx * 0.7, 0.24, hz * 0.55), Vector3(0, f + 0.36, -hz * 0.35), Color("b06fd0").lightened(0.06), 16)
		"clock":
			k.cylinder(0.12, 0.1, Vector3(0, 0.0, 0), CORAL, 0, 18, Basis(Vector3.RIGHT, PI * 0.5))
			k.cylinder(0.095, 0.03, Vector3(0, 0.0, 0.05), CREAM, 0, 18, Basis(Vector3.RIGHT, PI * 0.5))
			for x in [-0.07, 0.07]:
				k.ball(Vector3.ONE * 0.045, Vector3(x, 0.11, 0), MUSTARD, 8)
			k.box(Vector3(0.012, 0.07, 0.02), Vector3(0, 0.03, 0.07), INK, 0, 0.003)
		_:
			k.box(s, Vector3.ZERO, OAK)

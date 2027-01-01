class_name ToolArt
extends RefCounted
## Every tool as it looks in somebody's hands. The grip is at the origin, +Z points away from the worker.

const IDS := ["drill", "saw", "bomb", "barrel", "rocket", "big", "winch", "thumper", "gas", "ball",
		"jack", "brace", "tower", "strap", "cushion", "mender", "rebuild", "foam", "turbo", "spill",
		"javelin", "bouncer", "ladder", "harness", "girder"]
const INK := Color("241d24")
const YELLOW := Color("f5b82e")
const RED := Color("e8502e")
const STEEL := Color("d5dde2")
const IRON := Color("56616e")

static var _cache: Dictionary = {}


static func held(id: String, mat: Material) -> Mesh:
	var key := "%s|%d" % [id, mat.get_instance_id()]
	if not _cache.has(key):
		_cache[key] = _draw(id, mat)
	return _cache[key]


static func _draw(id: String, mat: Material) -> Mesh:
	var k := MeshKit.new()
	var ahead := Basis(Vector3.RIGHT, PI * 0.5)
	match id:
		"drill":
			return breaker().commit(mat)
		"saw":
			return saw().commit(mat)
		"bomb":
			return StickyBomb.build_mesh()
		"barrel":
			return PropBody.barrel_mesh(Vector3(0.36, 0.46, 0.36))
		"big":
			big(k, 0.62)
		"gas":
			gas(k, 0.55, Vector3(0, 0.12, 0.12))
		"ball":
			k.ball(Vector3.ONE * 0.22, Vector3(-0.1, 0.12, 0.14), Color("6b3fa0"), 18)
		"thumper":
			thumper(k, Vector3(-0.2, -0.1, 0.16))
		"rocket":
			k.cylinder(0.12, 1.15, Vector3(0, 0.1, 0.12), Color("6f8f4e"), 0, 16, ahead)
			k.cylinder(0.15, 0.12, Vector3(0, 0.1, 0.68), INK, 0, 16, ahead)
			k.cylinder(0.16, 0.16, Vector3(0, 0.1, -0.46), INK, 0, 16, ahead, 0.12)
			k.box(Vector3(0.05, 0.2, 0.07), Vector3(0, -0.06, 0.1), INK, 0, 0.015)
			k.lathe(PackedVector2Array([Vector2(0.1, 0), Vector2(0.09, 0.12), Vector2(0, 0.28)]), Vector3(0, 0.1, 0.72), RED, 0, 14, ahead)
		"winch":
			k.box(Vector3(0.2, 0.24, 0.62), Vector3(0, 0.08, 0.1), YELLOW, 0, 0.04)
			k.cylinder(0.17, 0.2, Vector3(0, 0.26, -0.04), INK, 0, 18, Basis(Vector3.BACK, PI * 0.5))
			k.cylinder(0.13, 0.22, Vector3(0, 0.26, -0.04), IRON, 0, 18, Basis(Vector3.BACK, PI * 0.5))
			k.cylinder(0.05, 0.3, Vector3(0, 0.08, 0.52), IRON, 0, 12, ahead)
			for a in 3:
				var t := Basis(Vector3.BACK, a * TAU / 3.0)
				k.box(Vector3(0.05, 0.16, 0.05), Vector3(0, 0.08, 0.7) + t * Vector3(0, 0.09, 0), STEEL, 0, 0.015, t * Basis(Vector3.RIGHT, -0.6))
		"jack":
			k.cylinder(0.12, 0.3, Vector3(0, 0.15, 0.1), RED, 0, 14)
			k.cylinder(0.07, 0.3, Vector3(0, 0.4, 0.1), STEEL, 0, 12)
			k.box(Vector3(0.24, 0.05, 0.24), Vector3(0, 0.56, 0.1), INK, 0, 0.02)
		"brace":
			k.box(Vector3(0.12, 1.7, 0.12), Vector3(0, 0.15, 0.05), Color("c98a45"), 0, 0.02, Basis(Vector3.BACK, 1.15))
			k.box(Vector3(0.1, 0.26, 0.3), Vector3(0, -0.08, 0.16), YELLOW, 0, 0.03)
			k.box(Vector3(0.06, 0.24, 0.08), Vector3(0, -0.26, 0.1), INK, 0, 0.02)
		"tower":
			for x in [-0.12, 0.12]:
				k.box(Vector3(0.05, 0.75, 0.05), Vector3(x, 0.25, 0.1), RED, 0, 0.01)
			for y in [0.0, 0.25, 0.5]:
				k.box(Vector3(0.28, 0.05, 0.05), Vector3(0, y, 0.1), YELLOW, 0, 0.01)
		"strap":
			for i in 3:
				k.cylinder(0.17 - i * 0.02, 0.05, Vector3(0, 0.08 + i * 0.055, 0.1), YELLOW if i % 2 == 0 else INK, 0, 18)
			k.box(Vector3(0.09, 0.09, 0.24), Vector3(0.16, 0.12, 0.1), IRON, 0, 0.02)
		"mender":
			return mender().commit(mat)
		"foam":
			k.cylinder(0.14, 0.7, Vector3(0, 0.08, 0.2), Color("2f8f9d"), 0, 18, ahead)
			k.cylinder(0.15, 0.2, Vector3(0, 0.08, 0.6), INK, 0, 18, ahead, 0.21)
			k.ball(Vector3(0.18, 0.16, 0.14), Vector3(0, 0.08, 0.72), Color("ffdf8f"), 14)
			k.cylinder(0.17, 0.34, Vector3(0, 0.36, 0.02), Color("ffdf8f"), 0, 18)
			k.cylinder(0.18, 0.06, Vector3(0, 0.55, 0.02), RED, 0, 18)
			k.box(Vector3(0.05, 0.2, 0.07), Vector3(0, -0.12, 0.08), INK, 0, 0.015)
		"turbo":
			turbo(k)
		"spill":
			k.box(Vector3(0.22, 0.46, 0.38), Vector3(-0.06, 0.08, 0.14), RED, 0, 0.05)
			for a in [-0.8, 0.8]:
				k.box(Vector3(0.235, 0.05, 0.42), Vector3(-0.06, 0.08, 0.14), RED.darkened(0.25), 0, 0.01, Basis(Vector3.RIGHT, a))
			k.box(Vector3(0.05, 0.06, 0.26), Vector3(-0.06, 0.37, 0.1), INK, 0, 0.02)
			k.cylinder(0.05, 0.16, Vector3(-0.06, 0.34, 0.31), YELLOW, 0, 12, Basis(Vector3.RIGHT, 0.7))
			k.ball(Vector3(0.05, 0.08, 0.05), Vector3(-0.06, 0.34, 0.46), Color("5b3c86"), 10)
		"javelin":
			k.cylinder(0.15, 1.35, Vector3(0, 0.12, 0.12), Color("4f6a3c"), 0, 16, ahead)
			for z in [-0.5, 0.72]:
				k.cylinder(0.2, 0.16, Vector3(0, 0.12, z), INK, 0, 16, ahead)
			k.box(Vector3(0.26, 0.3, 0.3), Vector3(-0.26, 0.16, 0.1), IRON, 0, 0.04)
			k.cylinder(0.08, 0.06, Vector3(-0.26, 0.18, 0.27), Color("ff5a48"), 0, 14, ahead)
			k.box(Vector3(0.05, 0.2, 0.07), Vector3(0, -0.1, 0.1), INK, 0, 0.015)
			k.cylinder(0.152, 0.08, Vector3(0, 0.12, 0.4), YELLOW, 0, 16, ahead)
		"bouncer":
			k.ball(Vector3.ONE * 0.36, Vector3(-0.1, 0.2, 0.3), Color("ff5fa2"), 22)
			k.cylinder(0.366, 0.07, Vector3(-0.1, 0.2, 0.3), Color("fff2d6"), 0, 28, ahead)
			k.cylinder(0.366, 0.07, Vector3(-0.1, 0.2, 0.3), Color("4fc3e0"), 0, 28, Basis(Vector3.BACK, PI * 0.5))
		"ladder":
			for x in [-0.17, 0.17]:
				k.box(Vector3(0.05, 1.0, 0.06), Vector3(x, 0.15, 0.1), RED, 0, 0.015)
			for i in 5:
				k.box(Vector3(0.32, 0.04, 0.05), Vector3(0, -0.25 + i * 0.2, 0.1), Color("fff2d6"), 0, 0.01)
		"harness":
			for i in 4:
				k.cylinder(0.2 - 0.012 * i, 0.045, Vector3(-0.06, 0.02 + i * 0.05, 0.12), Color("2b9ac9") if i % 2 == 0 else Color("fff2d6"), 0, 20)
			k.box(Vector3(0.08, 0.34, 0.06), Vector3(0.18, 0.1, 0.16), YELLOW, 0, 0.02)
			k.cylinder(0.07, 0.04, Vector3(0.18, 0.32, 0.16), STEEL, 0, 14, ahead)
		"girder":
			for z in [-0.11, 0.11]:
				k.box(Vector3(0.24, 1.1, 0.04), Vector3(0, 0.2, 0.12 + z), RED, 0, 0.01, Basis(Vector3.BACK, 0.35))
			k.box(Vector3(0.05, 1.1, 0.2), Vector3(0, 0.2, 0.12), RED.darkened(0.2), 0, 0.01, Basis(Vector3.BACK, 0.35))
			k.box(Vector3(0.4, 0.12, 0.34), Vector3(0.2, -0.36, 0.12), YELLOW, 0, 0.02)
		"rebuild":
			k.box(Vector3(0.5, 0.62, 0.12), Vector3(-0.12, 0.12, 0.14), Color("c89a63"), 0, 0.02)
			k.box(Vector3(0.51, 0.07, 0.13), Vector3(-0.12, 0.12, 0.14), Color("e9dcc4"), 0, 0.01)
			k.box(Vector3(0.2, 0.16, 0.13), Vector3(-0.02, 0.3, 0.145), RED, 0, 0.01)
		"cushion":
			k.cylinder(0.2, 0.42, Vector3(-0.1, 0.1, 0.16), Color("2b9ac9"), 0, 18, Basis(Vector3.BACK, PI * 0.5))
			for x in [-0.22, 0.02]:
				k.cylinder(0.21, 0.05, Vector3(x, 0.1, 0.16), YELLOW, 0, 18, Basis(Vector3.BACK, PI * 0.5))
	return k.commit(mat)


## The jackhammer, chisel down.
static func breaker() -> MeshKit:
	var k := MeshKit.new()
	k.box(Vector3(0.2, 0.42, 0.2), Vector3(0, 0.02, 0), YELLOW, 0, 0.045)
	k.box(Vector3(0.21, 0.09, 0.21), Vector3(0, 0.1, 0), INK, 0, 0.02)
	k.box(Vector3(0.58, 0.07, 0.08), Vector3(-0.12, 0.26, 0), INK, 0, 0.03)
	for x in [-0.41, 0.17]:
		k.cylinder(0.05, 0.16, Vector3(x, 0.26, 0), RED, 0, 12, Basis(Vector3.BACK, PI * 0.5))
	for y in 4:
		k.cylinder(0.085, 0.035, Vector3(0, -0.23 - y * 0.05, 0), IRON, 0, 14)
	k.cylinder(0.05, 0.24, Vector3(0, -0.44, 0), IRON, 0, 12)
	k.cylinder(0.02, 0.42, Vector3(0, -0.72, 0), STEEL, 0, 10, Basis(), 0.04)
	k.box(Vector3(0.07, 0.12, 0.05), Vector3(0.12, 0.02, 0.1), RED, 0, 0.015)
	return k


## A concrete saw with a blade nobody measured.
static func saw() -> MeshKit:
	var k := MeshKit.new()
	var flat := Basis(Vector3.BACK, PI * 0.5)
	k.box(Vector3(0.24, 0.26, 0.42), Vector3(-0.04, 0.04, 0), RED, 0, 0.05)
	k.box(Vector3(0.16, 0.08, 0.3), Vector3(-0.04, 0.2, 0.02), INK, 0, 0.03)
	k.box(Vector3(0.07, 0.07, 0.62), Vector3(-0.04, 0.02, 0.42), IRON, 0, 0.02)
	k.cylinder(0.33, 0.03, Vector3(0.03, 0.02, 0.78), STEEL, 0, 28, flat)
	k.cylinder(0.1, 0.06, Vector3(0.03, 0.02, 0.78), RED, 0, 16, flat)
	for i in 16:
		var a := i * TAU / 16.0
		k.box(Vector3(0.035, 0.07, 0.07), Vector3(0.03, 0.02 + sin(a) * 0.34, 0.78 + cos(a) * 0.34), IRON, 0, 0.01, Basis(Vector3.RIGHT, -a + 0.5))
	k.ball(Vector3(0.05, 0.36, 0.36), Vector3(-0.0, 0.03, 0.76), YELLOW, 18, Basis(Vector3.RIGHT, -0.9), 0.15, 1.0)
	k.cylinder(0.04, 0.16, Vector3(-0.18, 0.1, -0.12), INK, 0, 10, Basis(Vector3.RIGHT, 0.8))
	return k


## The mending cannon. The tank is labelled as medicine, mostly for the insurance.
static func mender() -> MeshKit:
	var k := MeshKit.new()
	var ahead := Basis(Vector3.RIGHT, PI * 0.5)
	var mint := Color("6fe3b4")
	k.cylinder(0.1, 0.62, Vector3(-0.04, 0.04, 0.26), Color("fff2d6"), 0, 18, ahead)
	k.cylinder(0.11, 0.2, Vector3(-0.04, 0.04, 0.62), mint, 0, 18, ahead, 0.2)
	k.cylinder(0.205, 0.05, Vector3(-0.04, 0.04, 0.73), INK, 0, 18, ahead)
	k.cylinder(0.2, 0.44, Vector3(0.1, -0.02, -0.18), mint, 0, 20, Basis(Vector3.RIGHT, 0.25))
	k.cylinder(0.205, 0.17, Vector3(0.1, -0.02, -0.18), Color("fff2d6"), 0, 20, Basis(Vector3.RIGHT, 0.25))
	for side in [Vector3(0.2, 0.07, 0.07), Vector3(0.07, 0.2, 0.07)]:
		k.box(side, Vector3(-0.04, 0.2, 0.2), RED, 0, 0.015)
	k.box(Vector3(0.05, 0.2, 0.07), Vector3(-0.04, -0.13, 0.12), INK, 0, 0.015)
	return k


static func turbo(k: MeshKit) -> void:
	for x in [-0.2, 0.06]:
		k.lathe(PackedVector2Array([Vector2(0, -0.3), Vector2(0.11, -0.3), Vector2(0.12, -0.24), Vector2(0.12, 0.16), Vector2(0.05, 0.27), Vector2(0.05, 0.32), Vector2(0, 0.32)]),
				Vector3(x, 0.08, 0.14), Color("3f7fe0"), 0, 18)
		k.cylinder(0.125, 0.07, Vector3(x, 0.08, 0.14), Color("fff2d6"), 0, 18)
		k.cylinder(0.055, 0.07, Vector3(x, 0.42, 0.14), RED, 0, 12)
	k.box(Vector3(0.44, 0.06, 0.1), Vector3(-0.07, -0.06, 0.24), INK, 0, 0.02)
	k.box(Vector3(0.44, 0.06, 0.1), Vector3(-0.07, 0.2, 0.24), INK, 0, 0.02)

static func big(k: MeshKit, s: float) -> void:
	k.ball(Vector3.ONE * s * 0.5, Vector3(-0.1, 0.1, 0.24), INK, 22)
	k.cylinder(s * 0.17, s * 0.16, Vector3(-0.1, 0.1 + s * 0.5, 0.24), IRON, 0, 16)
	k.cylinder(0.02, s * 0.3, Vector3(-0.08, 0.1 + s * 0.68, 0.24), Color("e9dcc4"), 0, 8, Basis(Vector3.BACK, -0.3))
	k.ball(Vector3.ONE * 0.045, Vector3(-0.03, 0.1 + s * 0.84, 0.24), Color("ff9a3c"), 8)
	k.box(Vector3(s * 0.5, s * 0.2, 0.05), Vector3(-0.1, 0.12, 0.24 + s * 0.47), Color("fff2d6"), 0, 0.02)


static func gas(k: MeshKit, s: float, at: Vector3) -> void:
	k.lathe(PackedVector2Array([Vector2(0, -0.62), Vector2(0.22, -0.62), Vector2(0.26, -0.55), Vector2(0.26, 0.28), Vector2(0.2, 0.46), Vector2(0.08, 0.54), Vector2(0.08, 0.6), Vector2(0, 0.6)]) * Transform2D(0.0, Vector2(s, s), 0.0, Vector2.ZERO),
			at, Color("4fa6d8"), 0, 20)
	k.cylinder(0.265 * s, 0.14 * s, at + Vector3(0, 0.02, 0), Color("fff2d6"), 0, 20)
	k.cylinder(0.13 * s, 0.05 * s, at + Vector3(0, 0.66 * s, 0), RED, 0, 12)
	k.cylinder(0.05 * s, 0.14 * s, at + Vector3(0, 0.6 * s, 0), YELLOW, 0, 10)


static func thumper(k: MeshKit, at: Vector3) -> void:
	k.box(Vector3(0.5, 0.09, 0.56), at + Vector3(0, -0.4, 0), IRON, 0, 0.03)
	for y in 4:
		k.cylinder(0.12, 0.05, at + Vector3(0, -0.32 + y * 0.06, 0), INK, 0, 16)
	k.box(Vector3(0.32, 0.3, 0.34), at + Vector3(0, 0.06, 0), YELLOW, 0, 0.05)
	k.cylinder(0.07, 0.14, at + Vector3(0.1, 0.26, 0), RED, 0, 12)
	for x in [-0.2, 0.2]:
		k.box(Vector3(0.05, 0.05, 0.36), at + Vector3(x, 0.18, -0.2), INK, 0, 0.015)

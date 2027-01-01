class_name WorkerLook
extends RefCounted
## Who a worker is: one of eight bodies modelled in Blender (tools/make_workers.py), a skin tone and a hair
## colour. Chosen from a seed when somebody joins, so every machine sees the same crew.

const DIR := "res://models/worker_%s.glb"
const BODIES := {
	"foreman": {"kg": 95.0, "name": "THE FOREMAN", "waddle": 1.0},
	"barrel": {"kg": 152.0, "name": "THE BARREL", "waddle": 2.1},
	"beanpole": {"kg": 66.0, "name": "THE BEANPOLE", "waddle": 0.7},
	"peanut": {"kg": 46.0, "name": "THE PEANUT", "waddle": 1.5},
	"wardrobe": {"kg": 138.0, "name": "THE WARDROBE", "waddle": 1.3},
	"pear": {"kg": 118.0, "name": "THE PEAR", "waddle": 1.9},
	"egg": {"kg": 104.0, "name": "THE EGG", "waddle": 1.6},
	"noodle": {"kg": 72.0, "name": "THE NOODLE", "waddle": 0.9},
}
## What people wear who are not at work: one of four for each part that is company issue on the others.
const CIVIL := {
	"vest": ["e8a33d", "4fa66b", "e07a9a", "5aa7c7"], "stripe": ["b8651f", "2f7348", "a84a70", "336f92"],
	"team": ["7b5a9e", "9a4fc4", "6c6fc0", "b0508f"], "team_light": ["9c7bbf", "bb7bdb", "8f92da", "cc78b0"],
	"team_dark": ["5c4278", "74389a", "4f529a", "8a3b6f"],
	"trousers": ["6a5a4a", "4a6076", "7a6a8a", "556b4e"], "trousers_dark": ["54473a", "3a4c5e", "61546e", "43553d"],
	"boot": ["c94f4f", "f0e6d2", "4f7fc9", "3d3a44"], "glove": ["f2c09a", "f2c09a", "f2c09a", "f2c09a"],
}
const SKINS := ["f2c09a", "8d5a3b", "d99a6c", "5f3d2a", "eab08a", "b57a50"]
const HAIRS := ["5a3a26", "241d24", "b5482e", "d9a441", "8c8782", "3b2a20"]
const FIXED := {
	"vest": "d8f23c", "stripe": "f4f6ee", "ink": "241d24", "glove": "fff2d6", "glove_dark": "d9b98a", "trousers": "3f5876",
	"trousers_dark": "33475f", "boot": "6b4a30", "sole": "2c2326", "metal": "c9d0d4", "white": "ffffff", "lens": "8fd8e6", "gold": "f2c14b",
}

var body: String = "foreman"
var skin: int = 0
var hair: int = 0

static var _cache: Dictionary = {}


## A mixed crew: no body twice while there are others left.
static func roster(seed_value: int, count: int) -> Array[WorkerLook]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array[WorkerLook] = []
	var left: Array = []
	for i in count:
		if left.is_empty():
			left = BODIES.keys()
		var l := WorkerLook.new()
		l.body = left.pop_at(rng.randi() % left.size())
		l.skin = rng.randi() % SKINS.size()
		l.hair = rng.randi() % HAIRS.size()
		out.append(l)
	return out


func kg() -> float:
	return BODIES[body]["kg"]


## Part name -> {"at": where its joint is, "mesh": null for markers, "box": AABB}.
func parts(team: int) -> Dictionary:
	var key := "%s|%d|%d|%d" % [body, team, skin, hair]
	if not _cache.has(key):
		_cache[key] = _load(team)
	return _cache[key]


func _color(role: String, team: int) -> Color:
	var c: Color = UiTheme.TEAM_COLORS[team]
	if team == 2 and CIVIL.has(role):
		# Whatever was on the chair that morning.
		return Color(CIVIL[role][(hair + skin * 2) % 4])
	match role:
		"team":
			return c
		"team_light":
			return c.lightened(0.2)
		"team_dark":
			return c.darkened(0.25)
		"skin":
			return Color(SKINS[skin])
		"skin_light":
			return Color(SKINS[skin]).lerp(Color("f0907a"), 0.35)
		"hair":
			return Color(HAIRS[hair])
	return Color(FIXED.get(role, "ff00ff"))


## A hat that protects nobody from anything.
func _beanie(room: AABB) -> ArrayMesh:
	var k := MeshKit.new()
	var wool := _color("team", 2)
	var r := minf(room.size.x, room.size.z) * 0.44
	var low := room.position.y
	var mid := room.get_center()
	k.ball(Vector3.ONE * r, Vector3(mid.x, low + r * 0.28, mid.z), wool)
	k.cylinder(r * 1.05, r * 0.4, Vector3(mid.x, low + r * 0.2, mid.z), wool.lightened(0.25), MeshKit.Pattern.PLAIN, 20)
	k.ball(Vector3.ONE * r * 0.27, Vector3(mid.x, low + r * 1.36, mid.z), Color("fff6e2"))
	return k.commit(WorkerVisual.toy_material(2))


## One mesh per part with the colours baked into the corners, so a part is a single draw.
func _load(team: int) -> Dictionary:
	var out := {}
	var scene: Node = (load(DIR % body) as PackedScene).instantiate()
	for n: Node in scene.find_children("*", "Node3D", true, false):
		var at := (n as Node3D).position
		if not n is MeshInstance3D:
			out[String(n.name)] = {"at": at, "mesh": null, "box": AABB()}
			continue
		var source := (n as MeshInstance3D).mesh
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for s in source.get_surface_count():
			var a := source.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var tint := _color(source.surface_get_material(s).resource_name, team)
			var base := verts.size()
			verts.append_array(v)
			normals.append_array(a[Mesh.ARRAY_NORMAL])
			for i in v.size():
				colors.append(tint)
			for i: int in a[Mesh.ARRAY_INDEX]:
				indices.append(base + i)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, WorkerVisual.toy_material(team))
		out[String(n.name)] = {"at": at, "mesh": mesh, "box": mesh.get_aabb()}
		if team == 2 and n.name == "hat":
			out["hat"]["mesh"] = _beanie(mesh.get_aabb())
			out["hat"]["box"] = out["hat"]["mesh"].get_aabb()
	scene.free()
	return out

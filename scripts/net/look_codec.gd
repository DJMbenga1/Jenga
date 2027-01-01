class_name LookCodec
extends RefCounted
## Describes what something looks like, so that it can be put together again on another computer: meshes and
## labels, where they sit, and what is written on them. Used for everything that is not one of the usual parts of
## a building: rockets, bombs, ladders, puddles, whatever corporate sends.
##
## A mesh travels once and is known by its number after that.

## Sender: mesh -> number, and the description of every mesh sent so far (for whoever joins later).
var numbers: Dictionary = {}
var known: Dictionary = {}
## Descriptions that have not been sent yet.
var fresh: Dictionary = {}
## Receiver: number -> mesh.
var meshes: Dictionary = {}

var _materials: Dictionary = {}


# --- Sending ------------------------------------------------------------------------------------

## The nodes of `root` that can be seen, in a fixed order. Parts that place themselves come along as well.
static func parts_of(root: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n is MeshInstance3D or n is Label3D:
			out.append(n)
		for c in n.get_children():
			if c is Node3D:
				todo.append(c)
	return out


## Everything about the parts that never changes: [["m", mesh number, material or null] or ["l", font size, ...]].
func describe(parts: Array[Node3D]) -> Array:
	var out: Array = []
	for n in parts:
		if n is Label3D:
			var l := n as Label3D
			out.append(["l", l.font_size, l.pixel_size, l.outline_size, l.outline_modulate, l.billboard, l.no_depth_test, l.render_priority])
		else:
			var m := n as MeshInstance3D
			out.append(["m", _number(m.mesh), _material(m.material_override) if m.material_override != null else null, m.cast_shadow])
	return out


## What does change: [transform seen from `from`, shown, text, colour].
static func state_of(n: Node3D, from: Transform3D) -> Array:
	var at := from.affine_inverse() * n.global_transform
	if n is Label3D:
		return [at, n.is_visible_in_tree(), (n as Label3D).text, (n as Label3D).modulate]
	return [at, n.is_visible_in_tree()]


func _number(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	# (The mesh itself is the key, so it stays alive and its number stays its own.)
	if not numbers.has(mesh):
		numbers[mesh] = numbers.size() + 1
		var surfaces: Array = []
		for i in mesh.get_surface_count():
			var a: Array = mesh.surface_get_arrays(i)
			surfaces.append([a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_COLOR], a[Mesh.ARRAY_INDEX], _material(mesh.surface_get_material(i))])
		known[numbers[mesh]] = surfaces
		fresh[numbers[mesh]] = surfaces
	return numbers[mesh]


func take_fresh() -> Dictionary:
	var out := fresh
	fresh = {}
	return out


static func _material(m: Material) -> Array:
	if m is ShaderMaterial:
		return ["s", (m as ShaderMaterial).shader.resource_path]
	if m is StandardMaterial3D:
		var s := m as StandardMaterial3D
		return ["p", s.albedo_color, s.shading_mode, s.transparency, s.no_depth_test, s.vertex_color_use_as_albedo, s.vertex_color_is_srgb,
				s.roughness, s.emission_enabled, s.emission, s.emission_energy_multiplier]
	return []


# --- Receiving ----------------------------------------------------------------------------------

func learn(what: Dictionary) -> void:
	for number: int in what:
		var mesh := ArrayMesh.new()
		for s: Array in what[number]:
			var a: Array = []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = s[0]
			a[Mesh.ARRAY_NORMAL] = s[1]
			a[Mesh.ARRAY_COLOR] = s[2]
			a[Mesh.ARRAY_INDEX] = s[3]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			mesh.surface_set_material(mesh.get_surface_count() - 1, _build_material(s[4]))
		meshes[number] = mesh


func _build_material(d: Array) -> Material:
	if d.is_empty():
		return null
	if _materials.has(d):
		return _materials[d]
	var out: Material
	if d[0] == "s":
		match String(d[1]).get_file():
			"surface.gdshader":
				out = MeshKit.surface_material()
			"surface_holed.gdshader":
				out = MeshKit.holed_material()
			"surface_chunk.gdshader":
				out = MeshKit.chunk_material()
			"glass.gdshader":
				out = MeshKit.glass_material()
			_:
				out = MeshKit.surface_material()
	else:
		var s := StandardMaterial3D.new()
		s.albedo_color = d[1]
		s.shading_mode = d[2]
		s.transparency = d[3]
		s.no_depth_test = d[4]
		s.vertex_color_use_as_albedo = d[5]
		s.vertex_color_is_srgb = d[6]
		s.roughness = d[7]
		s.emission_enabled = d[8]
		if d[8]:
			s.emission = d[9]
			s.emission_energy_multiplier = d[10]
		out = s
	_materials[d] = out
	return out


## Puts the parts under `root`. Returns them in the order they were described in.
func build(root: Node3D, parts: Array) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for d: Array in parts:
		if d[0] == "l":
			var l := Label3D.new()
			l.font = UiTheme.display_font()
			l.font_size = d[1]
			l.pixel_size = d[2]
			l.outline_size = d[3]
			l.outline_modulate = d[4]
			l.billboard = d[5]
			l.no_depth_test = d[6]
			l.render_priority = d[7]
			out.append(l)
		else:
			var m := MeshInstance3D.new()
			m.mesh = meshes.get(int(d[1]))
			if d[2] != null:
				m.material_override = _build_material(d[2])
			m.cast_shadow = d[3]
			out.append(m)
		root.add_child(out[-1])
	return out


static func show_state(n: Node3D, s: Array) -> void:
	n.transform = s[0]
	n.visible = s[1]
	if n is Label3D and s.size() > 3:
		(n as Label3D).text = s[2]
		(n as Label3D).modulate = s[3]

class_name MeshKit
extends RefCounted
## Builds chunky, soft-edged toy meshes from code and merges them into one surface.
##
## Vertex colour rgb is the tint, alpha encodes the surface pattern read by surface.gdshader.

enum Pattern { PLAIN, CONCRETE, BRICK, GRAIN, STEEL, TILE, PLASTER, BOARDS, HAZARD, CARPET, GRASS }

const PATTERN_SCALE := 1.0 / 15.0

static var _surface: ShaderMaterial
static var _glass: StandardMaterial3D

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


static func surface_material() -> ShaderMaterial:
	if _surface == null:
		_surface = ShaderMaterial.new()
		_surface.shader = load("res://shaders/surface.gdshader")
	return _surface


static func glass_material() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.62, 0.9, 0.96, 0.42)
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.08
		_glass.metallic_specular = 0.9
		_glass.emission_enabled = true
		_glass.emission = Color(0.35, 0.6, 0.68)
		_glass.emission_energy_multiplier = 0.25
	return _glass


## A box whose edges are chamfered and shaded smooth, so it reads as moulded plastic.
func box(size: Vector3, at := Vector3.ZERO, color := Color.WHITE, pattern := Pattern.PLAIN,
		bevel := 0.03, basis := Basis()) -> MeshKit:
	var h := size * 0.5
	var c := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.9)
	var tint := Color(color.r, color.g, color.b, pattern * PATTERN_SCALE)
	var base := _verts.size()
	# Vertex index: axis * 8 + (positive ? 4 : 0) + corner bits of the other two axes.
	for ax in 3:
		var a1 := (ax + 1) % 3
		var a2 := (ax + 2) % 3
		for s in 2:
			var n := Vector3.ZERO
			n[ax] = 1.0 if s == 1 else -1.0
			for k in 4:
				var p := Vector3.ZERO
				p[ax] = h[ax] * n[ax]
				p[a1] = (h[a1] - c) * (1.0 if k & 1 else -1.0)
				p[a2] = (h[a2] - c) * (1.0 if k & 2 else -1.0)
				_verts.append(at + basis * p)
				_normals.append((basis * n).normalized())
				_colors.append(tint)
	var center := at
	for ax in 3:
		for s in 2:
			var f := base + ax * 8 + s * 4
			_quad(f, f + 1, f + 3, f + 2, center)
	for ax in 3:
		var a1 := (ax + 1) % 3
		for s in 2:
			for s1 in 2:
				# Edge between face (ax, s) and face (a1, s1), running along the third axis.
				var f0 := base + ax * 8 + s * 4
				var f1 := base + a1 * 8 + s1 * 4
				_quad(f0 + s1, f0 + s1 + 2, f1 + s * 2 + 1, f1 + s * 2, center)
	for sx in 2:
		for sy in 2:
			for sz in 2:
				_tri(base + sx * 4 + sy + sz * 2, base + 8 + sy * 4 + sz + sx * 2,
						base + 16 + sz * 4 + sx + sy * 2, center)
	return self


## Surface of revolution about +Y. `profile` holds (radius, height) from bottom to top.
func lathe(profile: PackedVector2Array, at := Vector3.ZERO, color := Color.WHITE,
		pattern := Pattern.PLAIN, segments := 16, basis := Basis()) -> MeshKit:
	var tint := Color(color.r, color.g, color.b, pattern * PATTERN_SCALE)
	var normals := PackedVector2Array()
	for i in profile.size():
		var a := profile[maxi(i - 1, 0)]
		var b := profile[mini(i + 1, profile.size() - 1)]
		var t := (b - a).normalized()
		normals.append(Vector2(t.y, -t.x))
	var base := _verts.size()
	for i in profile.size():
		for s in segments + 1:
			var ang := TAU * s / segments
			var dir := Vector3(cos(ang), 0, sin(ang))
			_verts.append(at + basis * (dir * profile[i].x + Vector3(0, profile[i].y, 0)))
			_normals.append((basis * (dir * normals[i].x + Vector3(0, normals[i].y, 0))).normalized())
			_colors.append(tint)
	var flip := basis.determinant() < 0.0
	for i in profile.size() - 1:
		for s in segments:
			var p := base + i * (segments + 1) + s
			var q := p + segments + 1
			if flip:
				_indices.append_array([p, q, p + 1, p + 1, q, q + 1])
			else:
				_indices.append_array([p, p + 1, q, p + 1, q + 1, q])
	return self


func cylinder(radius: float, height: float, at := Vector3.ZERO, color := Color.WHITE,
		pattern := Pattern.PLAIN, segments := 16, basis := Basis(), top_radius := -1.0) -> MeshKit:
	var rt := radius if top_radius < 0.0 else top_radius
	var h := height * 0.5
	var c := minf(minf(radius, maxf(rt, 0.02)) * 0.25, height * 0.2)
	return lathe(PackedVector2Array([Vector2(0, -h), Vector2(radius - c, -h), Vector2(radius, -h + c),
			Vector2(rt, h - c), Vector2(maxf(rt - c, 0.0), h), Vector2(0, h)]), at, color, pattern, segments, basis)


func ball(radii: Vector3, at := Vector3.ZERO, color := Color.WHITE, segments := 16,
		basis := Basis(), from := -1.0, to := 1.0) -> MeshKit:
	var profile := PackedVector2Array()
	var rings := maxi(5, segments / 2)
	for i in rings + 1:
		var a := lerpf(from, to, float(i) / rings) * PI * 0.5
		profile.append(Vector2(cos(a), sin(a)))
	var scaled := basis * Basis.from_scale(radii)
	var start := _normals.size()
	lathe(profile, at, color, Pattern.PLAIN, segments, scaled)
	var inv := scaled.inverse().transposed()
	for i in range(start, _normals.size()):
		_normals[i] = (inv * (scaled.inverse() * (_verts[i] - at))).normalized()
	return self


## Appends an existing triangle mesh (used for baked SDF shapes).
func append(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		indices: PackedInt32Array, xf := Transform3D.IDENTITY) -> MeshKit:
	var base := _verts.size()
	for i in verts.size():
		_verts.append(xf * verts[i])
		_normals.append((xf.basis * normals[i]).normalized())
		_colors.append(colors[i])
	for i in indices:
		_indices.append(base + i)
	return self


## Enlarges everything drawn so far.
func enlarge(factor: float) -> MeshKit:
	for i in _verts.size():
		_verts[i] *= factor
	return self


## Splits long edges so the shader has vertices to bend. Shared edges split alike, so no gaps open.
func subdivide(longest: float) -> MeshKit:
	for round_index in 4:
		var middle := {}
		var out := PackedInt32Array()
		for t in range(0, _indices.size(), 3):
			var v := [_indices[t], _indices[t + 1], _indices[t + 2]]
			var mids := [-1, -1, -1]
			var cuts := 0
			for e in 3:
				var a: int = v[e]
				var b: int = v[(e + 1) % 3]
				if _verts[a].distance_to(_verts[b]) > longest:
					mids[e] = _middle(a, b, middle)
					cuts += 1
			if cuts == 0:
				out.append_array(v)
			elif cuts == 3:
				out.append_array([v[0], mids[0], mids[2], mids[0], v[1], mids[1], mids[2], mids[1], v[2], mids[0], mids[1], mids[2]])
			else:
				# Walk round the triangle including the new points, then fan from a new one.
				var ring: Array = []
				var first := 0
				for e in 3:
					ring.append(v[e])
					if mids[e] >= 0:
						first = ring.size()
						ring.append(mids[e])
				for k in range(1, ring.size() - 1):
					out.append_array([ring[first], ring[(first + k) % ring.size()], ring[(first + k + 1) % ring.size()]])
		var done := middle.is_empty()
		_indices = out
		if done:
			break
	return self


func _middle(a: int, b: int, known: Dictionary) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if not known.has(key):
		known[key] = _verts.size()
		_verts.append((_verts[a] + _verts[b]) * 0.5)
		_normals.append((_normals[a] + _normals[b]).normalized())
		_colors.append(_colors[a])
	return known[key]


func commit(material: Material = null) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material if material else surface_material())
	return mesh


func _quad(a: int, b: int, c: int, d: int, center: Vector3) -> void:
	_tri(a, b, c, center)
	_tri(a, c, d, center)


## Orders the triangle so its front (clockwise in Godot) faces away from `center`.
func _tri(a: int, b: int, c: int, center: Vector3) -> void:
	var pa := _verts[a]
	var n := (_verts[b] - pa).cross(_verts[c] - pa)
	if n.dot((pa + _verts[b] + _verts[c]) / 3.0 - center) > 0.0:
		_indices.append_array([a, c, b])
	else:
		_indices.append_array([a, b, c])

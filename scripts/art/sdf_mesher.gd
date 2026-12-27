class_name SdfMesher
extends RefCounted
## Meshes blended blobs with surface nets, for shapes that must look sculpted (duck, workers).
##
## Each blob: {"c": centre, "r": radii, "color": Color, "k": blend radius}. Coloured by nearest blob.

var blobs: Array = []


func add(center: Vector3, radii: Vector3, color: Color, blend := 0.15) -> SdfMesher:
	blobs.append({"c": center, "r": radii, "color": color, "k": blend})
	return self


func distance(p: Vector3) -> float:
	var d := 1e9
	for b in blobs:
		var r: Vector3 = b["r"]
		var q: Vector3 = (p - b["c"])
		var k0 := (q / r).length()
		var k1 := (q / (r * r)).length()
		var e := k0 * (k0 - 1.0) / maxf(k1, 1e-6)
		var k: float = b["k"]
		var h := maxf(k - absf(d - e), 0.0) / k
		d = minf(d, e) - h * h * k * 0.25
	return d


func color_at(p: Vector3) -> Color:
	var best := 1e9
	var color := Color.WHITE
	for b in blobs:
		var k0: float = ((p - b["c"]) / (b["r"] as Vector3)).length()
		if k0 < best:
			best = k0
			color = b["color"]
	return color


## Emits the mesh into `kit`.
func build(kit: MeshKit, bounds: AABB, cell: float, xf := Transform3D.IDENTITY) -> void:
	var n := Vector3i((bounds.size / cell).ceil()) + Vector3i.ONE
	var field := PackedFloat32Array()
	field.resize(n.x * n.y * n.z)
	var i := 0
	for z in n.z:
		for y in n.y:
			for x in n.x:
				field[i] = distance(bounds.position + Vector3(x, y, z) * cell)
				i += 1
	var sx := 1
	var sy := n.x
	var sz := n.x * n.y
	var corners := [0, sx, sy, sx + sy, sz, sz + sx, sz + sy, sz + sx + sy]
	var offsets := [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0),
			Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)]
	var edges := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7],
			[0, 4], [1, 5], [2, 6], [3, 7]]
	var cell_vertex := PackedInt32Array()
	cell_vertex.resize(field.size())
	cell_vertex.fill(-1)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for z in n.z - 1:
		for y in n.y - 1:
			for x in n.x - 1:
				var at := x + y * sy + z * sz
				var inside := 0
				for c in 8:
					if field[at + corners[c]] < 0.0:
						inside += 1
				if inside == 0 or inside == 8:
					continue
				var sum := Vector3.ZERO
				var count := 0
				for e in edges:
					var fa := field[at + corners[e[0]]]
					var fb := field[at + corners[e[1]]]
					if (fa < 0.0) != (fb < 0.0):
						sum += (offsets[e[0]] as Vector3).lerp(offsets[e[1]], fa / (fa - fb))
						count += 1
				var p := bounds.position + (Vector3(x, y, z) + sum / count) * cell
				cell_vertex[at] = verts.size()
				verts.append(p)
				normals.append(_normal(p, cell * 0.4))
				colors.append(_plain(color_at(p)))
	for z in range(1, n.z - 1):
		for y in range(1, n.y - 1):
			for x in range(1, n.x - 1):
				var at := x + y * sy + z * sz
				var solid := field[at] < 0.0
				if solid != (field[at + sx] < 0.0):
					_face(indices, cell_vertex, at, at - sy, at - sy - sz, at - sz, solid)
				if solid != (field[at + sy] < 0.0):
					_face(indices, cell_vertex, at, at - sz, at - sz - sx, at - sx, solid)
				if solid != (field[at + sz] < 0.0):
					_face(indices, cell_vertex, at, at - sx, at - sx - sy, at - sy, solid)
	kit.append(verts, normals, colors, indices, xf)


func _face(indices: PackedInt32Array, cells: PackedInt32Array, a: int, b: int, c: int, d: int,
		solid: bool) -> void:
	var q := [cells[a], cells[b], cells[c], cells[d]]
	if q.has(-1):
		return
	if solid:
		indices.append_array([q[0], q[2], q[1], q[0], q[3], q[2]])
	else:
		indices.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])


func _normal(p: Vector3, e: float) -> Vector3:
	return Vector3(
		distance(p + Vector3(e, 0, 0)) - distance(p - Vector3(e, 0, 0)),
		distance(p + Vector3(0, e, 0)) - distance(p - Vector3(0, e, 0)),
		distance(p + Vector3(0, 0, e)) - distance(p - Vector3(0, 0, e))).normalized()


static func _plain(c: Color) -> Color:
	return Color(c.r, c.g, c.b, 0.0)

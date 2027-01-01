class_name Fracture
extends RefCounted
## How walls, floors and columns come apart. Each is divided into irregular cells (a jittered Voronoi
## grid). Every cell wears on its own: a blow breaks those nearest to it and cracks the ones around them, and
## PanelLoad makes the rest carry each other. The hole, its collision, its ragged rim and the chunks that
## fall out of it all follow from the same pattern.
##
## Which cells are gone is one integer per member (StructuralMember.gone), so it is cheap to send and
## identical everywhere. surface.gdshaderinc repeats cell_at() to leave the same cells out of the picture
## and to draw cracks along the seams that will open next.

const KINDS := ["wall", "bearing", "partition", "slab", "column"]
const CELL := 0.7
const JITTER := 0.62
## One bit each, and two bits each in the shader.
const MAX_CELLS := 60
## Share of a member that has to be damaged before its cells are looked at again.
const LEAST_BITE := 0.008
## A cell this worn falls out.
const BREAK := 0.6
## Share of a blow that goes into cracking the surroundings of the hole instead of enlarging it.
const RING := {"brick": 0.3, "concrete": 0.34, "wood": 0.2, "plaster": 0.14}
## Share of a member that can be knocked out before the rest gives up as well.
const LIMIT := {"column": 0.5, "slab": 0.62, "default": 0.68}

const RUST := Color("8a4a2c")
const CORE_CONCRETE := Color("8f857a")
const CORE_BRICK := Color("a9503a")
const CORE_PLASTER := Color("e9e2d4")
const CORE_WOOD := Color("b57d42")

static var _patterns: Dictionary = {}
static var _meshes: Dictionary = {}
## Panels that differ by a few centimetres (every storey is a little slimmer) share their chunks.
## Stand-ins in the vertex colours of a chunk for the colours of its member.
const OUTSIDE := Color(1, 0, 0)
const INSIDE := Color(0, 1, 0)

static var _wanted: Dictionary = {}
static var _families: Dictionary = {}
static var _block: ArrayMesh


static func applies(m: StructuralMember) -> bool:
	return m.kind in KINDS


## The pattern of a member, shared by all members of the same shape:
## "nx", "ny", "flat", "hu", "hv", "depth", "cells": Array of {"poly", "center", "area"},
## "edges": Array of [cell, cell, from, to], "total": area, "anchors": cells tied to the frame.
static func of(m: StructuralMember) -> Dictionary:
	if m.shards.is_empty():
		var key := "%s|%s|%s|%s" % [m.kind, m.material, m.size.snapped(Vector3.ONE * 0.01), m.style.get("opening", "")]
		if not _patterns.has(key):
			_patterns[key] = _build(m)
			_patterns[key]["key"] = key
			var p: Dictionary = _patterns[key]
			var family := "%s|%s|%d|%d|%s|%s" % [m.kind, m.material, p["nx"], p["ny"], m.size.snapped(Vector3.ONE * 0.5), m.style.get("opening", "")]
			if not _families.has(family):
				_families[family] = p
			p["family"] = family
			var of: Dictionary = _families[family]
			p["like"] = to_space(p, Vector2(p["hu"] / of["hu"], p["hv"] / of["hv"]), p["depth"] / of["depth"])
		m.shards = _patterns[key]
	return m.shards


static func seed_of(i: int, j: int) -> Vector2:
	var s := float(j * 8 + i) + 1.0
	return Vector2(i + 0.5 + (fposmod(s * 0.7548777, 1.0) - 0.5) * JITTER, j + 0.5 + (fposmod(s * 0.5698403, 1.0) - 0.5) * JITTER)


## The cell a point of the member's plane belongs to, as the shader finds it.
static func cell_at(m: StructuralMember, uv: Vector2) -> int:
	var p := of(m)
	var nx: int = p["nx"]
	var ny: int = p["ny"]
	var half := Vector2(p["hu"], p["hv"])
	var cell := half * 2.0 / Vector2(nx, ny)
	var seeds: PackedVector2Array = p["seeds"]
	var at := ((uv + half) / cell).floor()
	var i0 := clampi(int(at.x), 0, nx - 1)
	var j0 := clampi(int(at.y), 0, ny - 1)
	var best := 0
	var near := INF
	# The jitter never moves a seed further than into the next cell.
	for j in range(maxi(0, j0 - 1), mini(ny, j0 + 2)):
		for i in range(maxi(0, i0 - 1), mini(nx, i0 + 2)):
			var k := j * nx + i
			var d := seeds[k].distance_squared_to(uv)
			if d < near:
				near = d
				best = k
	return best

## What the shader needs to find the cells again.
static func grid_vector(m: StructuralMember) -> Vector4:
	var p := of(m)
	return Vector4(p["nx"], -p["ny"] if p["flat"] else p["ny"], p["hu"], p["hv"])


static func to_plane(p: Dictionary, local: Vector3) -> Vector2:
	return Vector2(local.x, local.z if p["flat"] else local.y)


static func to_space(p: Dictionary, uv: Vector2, depth := 0.0) -> Vector3:
	return Vector3(uv.x, depth, uv.y) if p["flat"] else Vector3(uv.x, uv.y, depth)


static func _build(m: StructuralMember) -> Dictionary:
	var flat := m.kind == "slab"
	var hu := m.size.x * 0.5
	var hv := (m.size.z if flat else m.size.y) * 0.5
	var nx := clampi(roundi(hu * 2.0 / CELL), 2, 8)
	var ny := clampi(roundi(hv * 2.0 / CELL), 2, 9)
	while nx * ny > MAX_CELLS:
		# Whichever way the cells are shorter.
		if hu / nx < hv / ny:
			nx -= 1
		else:
			ny -= 1
	var c := Vector2(hu * 2.0 / nx, hv * 2.0 / ny)
	var seeds := PackedVector2Array()
	for j in ny:
		for i in nx:
			seeds.append(seed_of(i, j) * c - Vector2(hu, hv))
	var rects: Array[Rect2] = []
	if m.kind in ["wall", "bearing", "partition"] and not m.boxes.is_empty():
		for b: Dictionary in m.boxes:
			var s: Vector3 = b["size"]
			var o: Vector3 = b["offset"]
			rects.append(Rect2(o.x - s.x * 0.5, o.y - s.y * 0.5, s.x, s.y))
	else:
		rects.append(Rect2(-hu, -hv, hu * 2.0, hv * 2.0))
	var cells: Array = []
	var edges: Array = []
	var total := 0.0
	for k in seeds.size():
		var poly := PackedVector2Array([Vector2(-hu, -hv), Vector2(hu, -hv), Vector2(hu, hv), Vector2(-hu, hv)])
		for o in seeds.size():
			if o != k and seeds[o].distance_to(seeds[k]) < maxf(c.x, c.y) * 3.2:
				poly = _cut(poly, (seeds[k] + seeds[o]) * 0.5, (seeds[o] - seeds[k]).normalized())
		var area := 0.0
		var largest := PackedVector2Array()
		var most := 0.0
		for r in rects:
			var piece := _clip(poly, r)
			var a := _area(piece)
			area += a
			if a > most:
				most = a
				largest = piece
		var center := Vector2.ZERO
		for q in largest:
			center += q / largest.size()
		cells.append({"poly": largest, "center": center if most > 0.0 else seeds[k], "area": area, "body": most})
		total += area
		for e in poly.size():
			var p := poly[e]
			var q := poly[(e + 1) % poly.size()]
			var mid := (p + q) * 0.5
			var other := -1
			var best := 1e9
			for o in seeds.size():
				if o != k and seeds[o].distance_to(mid) < best:
					best = seeds[o].distance_to(mid)
					other = o
			if other <= k or absf(best - seeds[k].distance_to(mid)) > 0.02:
				continue
			for r in rects:
				var s := _clip_segment(p, q, r)
				if s.size() == 2 and s[0].distance_to(s[1]) > 0.06:
					edges.append([k, other, s[0], s[1]])
	var anchors := 0
	for k in cells.size():
		var i := k % nx
		var j := k / nx
		if j == 0 or j == ny - 1 or (flat and (i == 0 or i == nx - 1)):
			anchors |= 1 << k
	return {"nx": nx, "ny": ny, "flat": flat, "hu": hu, "hv": hv, "depth": m.size.y if flat else m.size.z,
			"cells": cells, "edges": edges, "total": total, "anchors": anchors, "rims": {}, "shapes": {}, "seeds": seeds}


## Keeps the part of a convex polygon on the near side of a line.
static func _cut(poly: PackedVector2Array, at: Vector2, away: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for e in poly.size():
		var p := poly[e]
		var q := poly[(e + 1) % poly.size()]
		var dp := (p - at).dot(away)
		var dq := (q - at).dot(away)
		if dp <= 0.0:
			out.append(p)
		if (dp < 0.0 and dq > 0.0) or (dp > 0.0 and dq < 0.0):
			out.append(p.lerp(q, dp / (dp - dq)))
	return out


static func _clip(poly: PackedVector2Array, r: Rect2) -> PackedVector2Array:
	var out := _cut(poly, r.position, Vector2.LEFT)
	out = _cut(out, r.end, Vector2.RIGHT)
	out = _cut(out, r.position, Vector2.UP)
	return _cut(out, r.end, Vector2.DOWN)


static func _clip_segment(p: Vector2, q: Vector2, r: Rect2) -> PackedVector2Array:
	var from := 0.0
	var to := 1.0
	var d := q - p
	for ax in 2:
		var lo := r.position[ax] - p[ax]
		var hi := r.end[ax] - p[ax]
		if absf(d[ax]) < 1e-6:
			if lo > 0.0 or hi < 0.0:
				return PackedVector2Array()
			continue
		var a := lo / d[ax]
		var b := hi / d[ax]
		from = maxf(from, minf(a, b))
		to = minf(to, maxf(a, b))
	return PackedVector2Array([p + d * from, p + d * to]) if from < to else PackedVector2Array()


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for e in poly.size():
		a += poly[e].cross(poly[(e + 1) % poly.size()])
	return absf(a) * 0.5


# --- Breaking -----------------------------------------------------------------------------------

static func lost_share(m: StructuralMember) -> float:
	if m.gone == 0:
		return 0.0
	var p := of(m)
	var lost := 0.0
	for k in (p["cells"] as Array).size():
		if m.gone >> k & 1:
			lost += p["cells"][k]["area"]
	return lost / float(p["total"])


## How much of the material within reach of a point (local) has been knocked out, 0 to 1.
static func lost_around(m: StructuralMember, at: Vector3, reach := 1.5) -> float:
	var p := of(m)
	var spot := to_plane(p, at)
	var all := 0.0
	var lost := 0.0
	for k in (p["cells"] as Array).size():
		var c: Dictionary = p["cells"][k]
		var near := maxf(0.0, 1.0 - spot.distance_to(c["center"]) / (reach + 0.6)) * float(c["area"])
		all += near
		if m.gone >> k & 1:
			lost += near
	return lost / all if all > 0.0 else 0.0


## The point (local) closest to `at` where there is still something left to hit.
static func nearest_left(m: StructuralMember, at: Vector3) -> Vector3:
	var inside := at.clamp(-m.size * 0.5, m.size * 0.5)
	if m.gone == 0 or not applies(m):
		return inside
	var p := of(m)
	var spot := to_plane(p, at)
	var best := inside
	var least := 1e9
	for k in (p["cells"] as Array).size():
		var c: Dictionary = p["cells"][k]
		if m.gone >> k & 1 or float(c["area"]) <= 0.0:
			continue
		var gap := spot.distance_to(c["center"])
		if gap < least:
			least = gap
			best = to_space(p, c["center"], inside.y if p["flat"] else inside.z)
	return best


static func limit_of(m: StructuralMember) -> float:
	return LIMIT.get(m.kind, LIMIT["default"])


## How worn a cell is, 1 once it is gone.
static func wear_of(m: StructuralMember, cell: int) -> float:
	return 1.0 if m.gone >> cell & 1 else (0.0 if m.wear.is_empty() else m.wear[cell])


## Area that damage has been paid for: all of what is gone, and part of what is cracked.
static func worn_area(m: StructuralMember) -> float:
	if m.gone == 0 and m.wear.is_empty():
		return 0.0
	var cells: Array = of(m)["cells"]
	var sum := 0.0
	for k in cells.size():
		sum += float(cells[k]["area"]) * wear_of(m, k)
	return sum


static func _ready_wear(m: StructuralMember) -> void:
	if m.wear.is_empty():
		m.wear.resize((of(m)["cells"] as Array).size())


## As good as new.
static func heal(m: StructuralMember) -> bool:
	var hurt := m.gone != 0 or not m.wear.is_empty()
	m.gone = 0
	m.wear = PackedFloat32Array()
	return hurt


## Spends the damage taken on cells, nearest `at` (local) first. Most of it goes into the hole, the rest
## cracks what is around it, so the next blow finds it weaker. Pieces that no longer hang on anything go
## with them. Damage too small to show is left for the next blow to add to. Returns the cells that were lost just now.
static func bite(m: StructuralMember, at: Vector3, least := LEAST_BITE) -> PackedInt32Array:
	var p := of(m)
	var cells: Array = p["cells"]
	var budget := (1.0 - m.hp / m.max_hp) * limit_of(m) * float(p["total"]) - worn_area(m)
	var out := PackedInt32Array()
	if budget <= float(p["total"]) * least:
		return out
	_ready_wear(m)
	var spot := to_plane(p, at)
	var order: Array = []
	for k in cells.size():
		if not m.gone >> k & 1 and float(cells[k]["area"]) > 0.0:
			order.append([spot.distance_squared_to(cells[k]["center"]), k])
	order.sort()
	var ring := budget * float(RING.get(m.material, 0.25))
	budget -= ring
	var next := 0
	while next < order.size() and budget > 0.0:
		var k: int = order[next][1]
		var area: float = cells[k]["area"]
		var spend := minf(budget, area * (1.0 - m.wear[k]))
		budget -= spend
		m.wear[k] += spend / maxf(area, 0.001)
		if m.wear[k] < BREAK:
			break
		m.wear[k] = 1.0
		m.gone |= 1 << k
		out.append(k)
		next += 1
	# Cracks run on into the neighbours, less and less.
	var around := mini(order.size(), next + 3 + int(sqrt(out.size()) * 4.0))
	for i in range(next, around):
		var k: int = order[i][1]
		var area: float = cells[k]["area"]
		var spend := minf(ring / maxf(1.0, (around - i) * 0.6), area * maxf(0.0, BREAK - 0.08 - m.wear[k]))
		ring -= spend
		m.wear[k] += spend / maxf(area, 0.001)
	if not out.is_empty():
		out.append_array(_drop_islands(m, p, p["anchors"]))
	return out


## The other way round: as the damage is undone, cracks close and cells grow back, nearest `at` (local) first
## and only where they have something to hold on to. Returns true if anything changed.
static func regrow(m: StructuralMember, at: Vector3) -> bool:
	if m.gone == 0 and m.wear.is_empty():
		return false
	if m.hp >= m.max_hp:
		return heal(m)
	var p := of(m)
	var cells: Array = p["cells"]
	var spare := worn_area(m) - (1.0 - m.hp / m.max_hp) * limit_of(m) * float(p["total"])
	if spare <= 0.0:
		return false
	_ready_wear(m)
	var spot := to_plane(p, at)
	var order: Array = []
	for k in cells.size():
		if not m.gone >> k & 1 and m.wear[k] > 0.0:
			order.append([spot.distance_squared_to(cells[k]["center"]), k])
	order.sort()
	var changed := false
	for o: Array in order:
		var area := maxf(float(cells[o[1]]["area"]), 0.001)
		var back := minf(spare, m.wear[o[1]] * area)
		m.wear[o[1]] = maxf(0.0, m.wear[o[1]] - back / area)
		spare -= back
		changed = true
		if spare <= 0.0:
			return true
	while m.gone != 0:
		var held: int = int(p["anchors"])
		for e: Array in p["edges"]:
			if not m.gone >> int(e[0]) & 1:
				held |= 1 << int(e[1])
			if not m.gone >> int(e[1]) & 1:
				held |= 1 << int(e[0])
		var best := -1
		for k in cells.size():
			if m.gone >> k & 1 and held >> k & 1 and (best < 0 \
					or spot.distance_squared_to(cells[k]["center"]) < spot.distance_squared_to(cells[best]["center"])):
				best = k
		if best < 0 or spare < float(cells[best]["area"]) * 0.5:
			break
		spare -= float(cells[best]["area"])
		m.gone &= ~(1 << best)
		m.wear[best] = 0.0
		changed = true
	return changed


## Sorts cells into groups that hang together, `most` at a time: what comes down in one piece.
static func clumps(m: StructuralMember, cells: PackedInt32Array, most: int) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	if most <= 1:
		for k in cells:
			out.append(PackedInt32Array([k]))
		return out
	var left := 0
	for k in cells:
		left |= 1 << k
	var links := PanelLoad.links(m)
	for k in cells:
		if not left >> k & 1:
			continue
		var group := PackedInt32Array([k])
		left &= ~(1 << k)
		var i := 0
		while i < group.size() and group.size() < most:
			for l: Array in links[group[i]]:
				if left >> int(l[0]) & 1 and group.size() < most:
					group.append(l[0])
					left &= ~(1 << int(l[0]))
			i += 1
		out.append(group)
	return out

static func drop_islands(m: StructuralMember, anchors: int) -> PackedInt32Array:
	return _drop_islands(m, of(m), anchors)


static func _drop_islands(m: StructuralMember, p: Dictionary, anchors: int) -> PackedInt32Array:
	var held: int = anchors & ~m.gone
	var grew := true
	while grew:
		grew = false
		for e: Array in p["edges"]:
			var a: int = 1 << int(e[0])
			var b: int = 1 << int(e[1])
			if m.gone & (a | b):
				continue
			if bool(held & a) != bool(held & b):
				held |= a | b
				grew = true
	var out := PackedInt32Array()
	for k in (p["cells"] as Array).size():
		if not (m.gone | held) >> k & 1:
			m.gone |= 1 << k
			out.append(k)
	return out


## True if nothing connects the lower end of an upright member with its upper end any more.
static func severed(m: StructuralMember) -> bool:
	if m.gone == 0:
		return false
	var p := of(m)
	var nx: int = p["nx"]
	var row := (1 << nx) - 1
	var held := row & ~m.gone
	var grew := held != 0
	while grew:
		grew = false
		for e: Array in p["edges"]:
			var a: int = 1 << int(e[0])
			var b: int = 1 << int(e[1])
			if not m.gone & (a | b) and bool(held & a) != bool(held & b):
				held |= a | b
				grew = true
	return held & (row << nx * (int(p["ny"]) - 1)) == 0


## Convex collision shape of one cell, slightly smaller when it is to fall out.
static func shape(m: StructuralMember, cell: int, loose: bool) -> ConvexPolygonShape3D:
	var p := of(m)
	var id := cell * 2 + int(loose)
	var shapes: Dictionary = p["shapes"]
	if not shapes.has(id):
		var c: Dictionary = p["cells"][cell]
		var points := PackedVector3Array()
		var half := float(p["depth"]) * (0.45 if loose else 0.5)
		for q: Vector2 in c["poly"]:
			var at: Vector2 = (q - (c["center"] as Vector2)) * (0.9 if loose else 1.0)
			points.append(to_space(p, at, half))
			points.append(to_space(p, at, -half))
		var s := ConvexPolygonShape3D.new()
		s.points = points
		s.margin = 0.01
		shapes[id] = s
	return shapes[id]


static func cell_center(m: StructuralMember, cell: int) -> Vector3:
	var p := of(m)
	return to_space(p, p["cells"][cell]["center"])


## Whether there is enough of a cell to bump into.
static func is_solid(m: StructuralMember, cell: int) -> bool:
	return float(of(m)["cells"][cell]["body"]) > 0.03


## Collision of what is left: [{"shape", "at"}].
static func remaining_shapes(m: StructuralMember) -> Array:
	var p := of(m)
	var out: Array = []
	for k in (p["cells"] as Array).size():
		if not m.gone >> k & 1 and float(p["cells"][k]["body"]) > 0.03:
			out.append({"shape": shape(m, k, false), "at": cell_center(m, k)})
	return out


## The same for something that has come loose, with neighbouring cells taken together: [{"shape", "at"}].
## A heap of broken walls would otherwise be thousands of shapes that all touch each other.
static func rough_shapes(m: StructuralMember) -> Array:
	var p := of(m)
	var known: Dictionary = p.get_or_add("rough", {})
	if known.has(m.gone):
		return known[m.gone]
	var cells: Array = p["cells"]
	var nx: int = p["nx"]
	var ny: int = p["ny"]
	var left := 0
	for k in cells.size():
		if not m.gone >> k & 1 and is_solid(m, k):
			left |= 1 << k
	var out: Array = []
	for k in cells.size():
		if not left >> k & 1:
			continue
		# As far as it goes sideways, then as many such rows as there are.
		var wide := 1
		while k % nx + wide < nx and left >> (k + wide) & 1:
			wide += 1
		var row := ((1 << wide) - 1) << k
		var high := 1
		while k / nx + high < ny and (left >> (high * nx)) & row == row:
			high += 1
		var points := PackedVector2Array()
		for j in high:
			for i in wide:
				var c := k + j * nx + i
				left &= ~(1 << c)
				points.append_array(cells[c]["poly"])
		var middle := Vector2.ZERO
		points = Geometry2D.convex_hull(points)
		for q in points:
			middle += q / points.size()
		var solid := PackedVector3Array()
		var half := float(p["depth"]) * 0.47
		for q in points:
			for side in [-half, half]:
				solid.append(to_space(p, (q - middle) * 0.96, side))
		var hull := ConvexPolygonShape3D.new()
		hull.points = solid
		out.append({"shape": hull, "at": to_space(p, middle)})
	known[m.gone] = out
	return out


# --- Drawing ------------------------------------------------------------------------------------

## How much larger the chunks of this member are than the meshes they share.
static func chunk_scale(m: StructuralMember) -> Vector3:
	return of(m)["like"]


## Pieces of the same shape share a mesh whatever their colours are, see paint_chunk().
static func _mesh_key(m: StructuralMember, p: Dictionary, cell: int) -> String:
	return "%s|%d|%d" % [p["key"], cell, MemberArt.floor_finish(m)[1] if m.kind == "slab" else 0]


## Gives a chunk the colours of the member it came from.
static func paint_chunk(part: MeshInstance3D, m: StructuralMember) -> void:
	var out := Color.WHITE
	match m.kind:
		"slab":
			out = MemberArt.floor_finish(m)[0]
		"partition":
			out = Color(m.style.get("paint_out", "efe6d2"))
		"wall", "bearing":
			out = Color(m.style.get("tint", "c8553d"))
	part.set_instance_shader_parameter("paint_outside", out)
	part.set_instance_shader_parameter("paint_inside", Color(m.style.get("paint", "efe6d2")))


## Whether the mesh of this chunk has neither been made nor been asked for here yet.
static func wants_mesh(m: StructuralMember, cell: int) -> bool:
	var key := _mesh_key(m, _families[of(m)["family"]], cell)
	if _meshes.has(key) or _wanted.has(key):
		return false
	_wanted[key] = true
	return true


## The mesh of a chunk, about its own centre.
static func chunk_mesh(m: StructuralMember, cell: int) -> ArrayMesh:
	var p: Dictionary = _families[of(m)["family"]]
	if (p["cells"][cell]["poly"] as PackedVector2Array).size() < 3:
		p = of(m)
	var key := _mesh_key(m, p, cell)
	if _meshes.has(key):
		return _meshes[key]
	var c: Dictionary = p["cells"][cell]
	var poly := PackedVector2Array()
	for q: Vector2 in c["poly"]:
		poly.append((q - (c["center"] as Vector2)) * 0.97)
	var kit := MeshKit.new()
	var flat: bool = p["flat"]
	var half := float(p["depth"]) * 0.5
	match m.kind:
		"slab":
			var wood := m.material == "wood"
			var top := MemberArt.floor_finish(m)
			kit.prism(poly, -half, half - 0.14, CORE_WOOD.darkened(0.12) if wood else CORE_CONCRETE,
					MeshKit.Pattern.GRAIN if wood else MeshKit.Pattern.CONCRETE, flat, 0.06)
			kit.prism(poly, half - 0.14, half, OUTSIDE, top[1], flat, 0.03)
		"column":
			kit.prism(poly, -half, half, CORE_CONCRETE, MeshKit.Pattern.CONCRETE, flat, 0.09)
		"partition":
			kit.prism(poly, 0.0, half, OUTSIDE, MeshKit.Pattern.PLASTER, flat, 0.02)
			kit.prism(poly, -half, 0.0, INSIDE, MeshKit.Pattern.PLASTER, flat, 0.02)
		_:
			kit.prism(poly, -half + 0.1, half, OUTSIDE, MeshKit.Pattern.BRICK, flat, 0.04)
			kit.prism(poly, -half, -half + 0.1, INSIDE, MeshKit.Pattern.PLASTER, flat, 0.02)
	if m.material == "concrete":
		# Torn reinforcement.
		var rng := RandomNumberGenerator.new()
		rng.seed = cell * 31 + 7
		for q in poly:
			if rng.randf() < 0.55:
				var dir := to_space(p, q.normalized())
				var at := to_space(p, q * 0.92, rng.randf_range(-0.25, 0.25) * half)
				var turn := Basis(Quaternion(Vector3.UP, dir.rotated(Vector3(1, 0, 0), rng.randf_range(-0.4, 0.4)).normalized()))
				kit.cylinder(0.035, rng.randf_range(0.35, 0.7), at + dir * 0.18, RUST, MeshKit.Pattern.PLAIN, 6, turn)
	_meshes[key] = kit.commit(MeshKit.chunk_material())
	return _meshes[key]


## One bevelled block, coloured per instance.
static func block_mesh() -> ArrayMesh:
	if _block == null:
		_block = MeshKit.new().box(Vector3.ONE, Vector3.ZERO, Color.WHITE, MeshKit.Pattern.CONCRETE, 0.09).commit()
	return _block


## Two bits per cell for the shader: sound, cracked, about to go, gone.
static func picture(m: StructuralMember) -> Vector4i:
	var out := PackedInt64Array([0, 0, 0, 0])
	if m.gone == 0 and m.wear.is_empty():
		return Vector4i.ZERO
	for k in (of(m)["cells"] as Array).size():
		var w := wear_of(m, k)
		var state := 3 if w >= 1.0 else (2 if w > 0.34 else (1 if w > 0.08 else 0))
		out[k >> 4] |= state << ((k & 15) * 2)
	for i in 4:
		if out[i] >= 1 << 31:
			out[i] -= 1 << 32
	return Vector4i(out[0], out[1], out[2], out[3])


## Draws the ragged edge of the holes on `mesh` and tells its shader which cells to leave out.
static func show_on(mesh: MeshInstance3D, m: StructuralMember) -> void:
	m.drawn += 1
	var hurt := m.gone != 0 or not m.wear.is_empty()
	mesh.set_surface_override_material(0, MeshKit.holed_material() if hurt else null)
	mesh.set_instance_shader_parameter("cells", picture(m))
	mesh.set_instance_shader_parameter("gone_grid", grid_vector(m))
	var rim: MultiMeshInstance3D = mesh.get_node_or_null("rim")
	if m.gone == 0:
		if rim:
			rim.free()
		return
	var p := of(m)
	var buffer := PackedFloat32Array()
	var edges: Array = p["edges"]
	for i in edges.size():
		var a := m.gone >> int(edges[i][0]) & 1
		var b := m.gone >> int(edges[i][1]) & 1
		if a != b:
			buffer.append_array(_rim(m, p, i, a == 1))
	if m.kind == "column":
		for k in (p["cells"] as Array).size():
			if m.gone >> k & 1:
				buffer.append_array(_rods(p, k))
	if rim == null:
		rim = MultiMeshInstance3D.new()
		rim.name = "rim"
		mesh.add_child(rim)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = block_mesh()
	many.instance_count = buffer.size() / 16
	if many.instance_count > 0:
		many.buffer = buffer
	rim.multimesh = many


static func _write(to: PackedFloat32Array, basis: Basis, at: Vector3, color: Color) -> void:
	to.append_array([basis.x.x, basis.y.x, basis.z.x, at.x, basis.x.y, basis.y.y, basis.z.y, at.y,
			basis.x.z, basis.y.z, basis.z.z, at.z, color.r, color.g, color.b, 1.0])


static func _core(m: StructuralMember) -> Color:
	return {"brick": CORE_BRICK, "wood": CORE_WOOD, "plaster": CORE_PLASTER}.get(m.material, CORE_CONCRETE)


## Broken bricks, lumps, planks and bars along one edge. `first_gone`: the hole is on the first cell's side.
static func _rim(m: StructuralMember, p: Dictionary, index: int, first_gone: bool) -> PackedFloat32Array:
	var id := index * 2 + int(first_gone)
	var rims: Dictionary = p["rims"]
	if rims.has(id):
		return rims[id]
	var e: Array = p["edges"][index]
	var from: Vector2 = e[2]
	var to: Vector2 = e[3]
	var hole: Vector2 = p["cells"][e[0] if first_gone else e[1]]["center"]
	var side := (to - from).orthogonal().normalized()
	if side.dot(hole - from) < 0.0:
		side = -side
	var rng := RandomNumberGenerator.new()
	rng.seed = id * 977 + 13
	var out := PackedFloat32Array()
	var run := to - from
	var depth: float = p["depth"]
	var tint := _core(m)
	var step := 0.34
	if m.material == "brick":
		step = lerpf(0.42, 0.18, absf(run.normalized().y))
	var n := maxi(1, roundi(run.length() / step))
	for i in n:
		var at := from + run * ((i + 0.5) / n)
		var shade := tint.darkened(rng.randf_range(0.0, 0.28))
		var size := Vector3(rng.randf_range(0.3, 0.5), rng.randf_range(0.28, 0.46), depth * rng.randf_range(0.72, 0.94))
		var turn := Basis()
		match m.material:
			"brick":
				size = Vector3(0.42, 0.155, depth * rng.randf_range(0.8, 0.96))
				at += Vector2(side.x * rng.randf_range(-0.12, 0.16), 0)
				if absf(run.normalized().y) > 0.4:
					at.y = roundf(at.y / 0.17) * 0.17
			"wood":
				size = Vector3(rng.randf_range(0.5, 0.95), 0.2, depth * 0.7)
				at += side * rng.randf_range(-0.2, 0.15)
			"plaster":
				size = Vector3(rng.randf_range(0.2, 0.36), rng.randf_range(0.2, 0.36), depth * 0.9)
				turn = Basis(Vector3.BACK, rng.randf_range(-0.7, 0.7))
			_:
				at += side * rng.randf_range(-0.1, 0.07)
				turn = Basis(Vector3.BACK, rng.randf_range(-0.6, 0.6))
		_put(out, p, turn * Basis.from_scale(size), at, 0.0, shade)
	# Bars in concrete, studs in drywall.
	var bars := 0
	if m.material == "concrete":
		bars = maxi(1, roundi(run.length() / 0.55))
	elif m.material == "plaster" and absf(side.y) > 0.6:
		bars = maxi(1, roundi(run.length() / 0.9))
	for i in bars:
		var at := from + run * ((i + rng.randf_range(0.3, 0.7)) / bars)
		var length := rng.randf_range(0.35, 0.75)
		var thin := 0.055 if m.material == "concrete" else 0.13
		var tilt := Basis(Vector3.BACK, atan2(side.y, side.x) + rng.randf_range(-0.35, 0.35)) \
				* Basis(Vector3.UP, rng.randf_range(-0.35, 0.35) if m.material == "concrete" else 0.0)
		_put(out, p, tilt * Basis.from_scale(Vector3(length, thin, thin)), at + side * length * 0.42,
				rng.randf_range(-0.28, 0.28) * depth if m.material == "concrete" else 0.0,
				RUST if m.material == "concrete" else MemberArt.TIMBER)
	rims[id] = out
	return out


## Upright bars that keep standing where concrete has fallen off a column.
static func _rods(p: Dictionary, cell: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var c: Dictionary = p["cells"][cell]
	var lo := 1e9
	var hi := -1e9
	for q: Vector2 in c["poly"]:
		lo = minf(lo, q.y)
		hi = maxf(hi, q.y)
	var x := signf((c["center"] as Vector2).x) * float(p["hu"]) * 0.62
	for z in [-0.3, 0.3]:
		_put(out, p, Basis.from_scale(Vector3(0.07, hi - lo + 0.3, 0.07)), Vector2(x, (lo + hi) * 0.5), z * float(p["depth"]), RUST)
	for y in [0.3, 0.7]:
		_put(out, p, Basis.from_scale(Vector3(0.05, 0.05, float(p["depth"]) * 0.66)), Vector2(x, lerpf(lo, hi, y)), 0.0, RUST)
	return out


## Places a block given in plane coordinates (u, v, depth).
static func _put(out: PackedFloat32Array, p: Dictionary, basis: Basis, at: Vector2, depth: float, color: Color) -> void:
	if p["flat"]:
		var lay := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
		_write(out, lay * basis, to_space(p, at, depth), color)
	else:
		_write(out, basis, to_space(p, at, depth), color)

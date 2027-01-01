class_name PanelLoad
extends RefCounted
## What holds a damaged wall or floor together from cell to cell. Every cell hands its own weight, and
## whatever lies on it, to the neighbours that are closer to the frame. What sticks out too far, or carries
## too much, cracks and falls, and then its neighbours have to carry more. Holes grow until what is left
## can hold itself: bricks arch over them, floors keep a short ledge.
##
## The frame as a whole is StructureGraph's business. This only looks inside one member at a time.

## How far a panel can stick out before it breaks under its own weight, in metres.
const LEDGE := {"concrete": 2.7, "wood": 2.2, "brick": 1.45, "plaster": 1.7}
## Floors are made to carry things: share of a weight lying on one that bends it like its own weight does.
const CARRIED := {"concrete": 0.085, "wood": 0.15}
## An intact panel is made for this much more than it has to carry.
const SPARE := 1.7
## Crossing into the cell below is what walls are made for, hanging from the one above is not.
const DOWN := 1
const ASIDE := 2
const UP := 3
## Hanging from above pulls the joints open.
const PULL := 0.7


static func applies(m: StructuralMember) -> bool:
	return m.kind != "column" and Fracture.applies(m)


## Per cell: Array of [other cell, length of the shared edge, step sideways, step up].
static func links(m: StructuralMember) -> Array:
	var p := Fracture.of(m)
	if not p.has("links"):
		var cells: Array = p["cells"]
		var out: Array = []
		for k in cells.size():
			out.append([])
		var joined := {}
		for e: Array in p["edges"]:
			var key := int(e[0]) * 64 + int(e[1])
			joined[key] = float(joined.get(key, 0.0)) + (e[2] as Vector2).distance_to(e[3])
		for key: int in joined:
			var a := key / 64
			var b := key % 64
			var d: Vector2 = (cells[b]["center"] as Vector2) - (cells[a]["center"] as Vector2)
			out[a].append([b, joined[key], absf(d.x), d.y])
			out[b].append([a, joined[key], absf(d.x), -d.y])
		p["links"] = out
	return p["links"]


## The cells that are still tied to the frame: only along sides where a connection is left.
static func held(m: StructuralMember, graph: StructureGraph) -> int:
	var p := Fracture.of(m)
	if graph == null or m.joint_ids.is_empty():
		return p["anchors"]
	if not p.has("sides"):
		var nx: int = p["nx"]
		var ny: int = p["ny"]
		var sides := [0, 0, 0, 0]
		for k in nx * ny:
			for s in 4:
				if [k % nx == 0, k % nx == nx - 1, k < nx, k >= nx * (ny - 1)][s]:
					sides[s] |= 1 << k
		p["sides"] = sides
	var back := m.rest.affine_inverse()
	var out := 0
	for jid in m.joint_ids:
		var j := graph.joints[jid]
		if j.broken:
			continue
		var at := Fracture.to_plane(p, back * j.position) / Vector2(p["hu"], p["hv"])
		if absf(at.x) > absf(at.y):
			out |= int(p["sides"][0 if at.x < 0.0 else 1])
		else:
			out |= int(p["sides"][2 if at.y < 0.0 else 3])
	return out & int(p["anchors"])


## Works out how hard every cell is being bent: 1 is what it can just take. `lying`: kN on each cell,
## `anchors`: the cells the frame still holds.
static func strain(m: StructuralMember, lying: PackedFloat32Array, anchors := -1) -> PackedFloat32Array:
	var p := Fracture.of(m)
	if anchors < 0:
		anchors = p["anchors"]
	if not p.has("made_for"):
		p["made_for"] = _moments(p, links(m), 0, PackedFloat32Array(), 1.0, p["anchors"])
	# In units of the panel's own weight per square metre.
	var own := m.mass * 0.00981 / float(p["total"])
	var bend := _moments(p, links(m), m.gone, lying, own / float(CARRIED.get(m.material, 0.1)), anchors)
	var made_for: PackedFloat32Array = p["made_for"]
	var ledge := float(LEDGE.get(m.material, 1.6))
	var least := ledge * ledge * 0.5
	for k in bend.size():
		if bend[k] > 0.0:
			bend[k] /= maxf(least, made_for[k] * SPARE) * (1.0 - 0.5 * Fracture.wear_of(m, k))
	return bend


## Bending moment per metre of edge with which every cell hangs on its neighbours.
static func _moments(p: Dictionary, near: Array, gone: int, lying: PackedFloat32Array, own: float, anchors: int) -> PackedFloat32Array:
	var cells: Array = p["cells"]
	var flat: bool = p["flat"]
	var n := cells.size()
	var nx: int = p["nx"]
	var bend := PackedFloat32Array()
	bend.resize(n)
	# Distance from the frame, in steps that cost more the less they suit the material.
	var far := PackedInt32Array()
	far.resize(n)
	far.fill(999)
	var queue := PackedInt32Array()
	for k in n:
		if anchors >> k & 1 and not gone >> k & 1:
			# Walls stand on their lowest row and hang from their highest.
			far[k] = 0 if flat or k < nx else UP
			queue.append(k)
	var i := 0
	while i < queue.size():
		var k := queue[i]
		i += 1
		for l: Array in near[k]:
			var o: int = l[0]
			if gone >> o & 1:
				continue
			var cost := ASIDE
			if not flat:
				var up: float = l[3]
				if absf(up) > float(l[2]):
					cost = DOWN if up > 0.0 else UP
			if far[k] + cost < far[o]:
				far[o] = far[k] + cost
				queue.append(o)
	# From the outermost cell inwards.
	var order := PackedInt32Array()
	for k in n:
		if far[k] < 999:
			order.append(far[k] * 64 + k)
	order.sort()
	var weight := PackedFloat32Array()
	weight.resize(n)
	var moment := PackedFloat32Array()
	moment.resize(n)
	for at in range(order.size() - 1, -1, -1):
		var k := order[at] % 64
		var w := weight[k] + float(cells[k]["area"])
		if not lying.is_empty():
			w += lying[k] / own
		if far[k] == 0:
			continue
		var width := 0.0
		var contact := 0.0
		for l: Array in near[k]:
			if not gone >> int(l[0]) & 1:
				contact += l[1]
				if far[l[0]] < far[k]:
					width += l[1]
		if width <= 0.0:
			continue  # Hangs straight from the frame.
		var hold := 0.0
		for l: Array in near[k]:
			var o: int = l[0]
			if gone >> o & 1 or far[o] >= far[k]:
				continue
			var part := float(l[1]) / width
			var lever: float = l[2]
			if flat:
				lever = sqrt(lever * lever + float(l[3]) * float(l[3]))
			elif float(l[3]) > lever:
				lever += float(l[3]) * PULL
			var passed := (moment[k] + w * lever) * part
			hold += passed
			weight[o] += w * part
			moment[o] += passed
		# Neighbours that are no closer to the frame still help to keep it from turning.
		bend[k] = hold / maxf(width, contact * 0.5)
	return bend


## One moment of giving way. Overloaded cells wear, and fall once they are through. Returns
## {"worst": strain, "fell": cells lost just now, "changed": whether cracks grew}.
static func give(m: StructuralMember, lying: PackedFloat32Array, delta: float, graph: StructureGraph = null) -> Dictionary:
	var anchors := held(m, graph)
	var bend := strain(m, lying, anchors)
	var worst := 0.0
	var fell := PackedInt32Array()
	var changed := false
	for k in bend.size():
		worst = maxf(worst, bend[k])
		if bend[k] <= 1.0 or m.gone >> k & 1:
			continue
		if m.wear.is_empty():
			m.wear.resize(bend.size())
		m.wear[k] += minf(0.35 + (bend[k] - 1.0) * 1.1, 4.0) * delta
		changed = true
		if m.wear[k] >= Fracture.BREAK:
			m.wear[k] = 1.0
			m.gone |= 1 << k
			fell.append(k)
	if not fell.is_empty():
		fell.append_array(Fracture.drop_islands(m, anchors))
	return {"worst": worst, "fell": fell, "changed": changed}

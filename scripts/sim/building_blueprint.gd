class_name BuildingBlueprint
extends RefCounted
## Turns a building definition (res://data/buildings/*.json) into a StructureGraph.
##
## The layout is a grid of bays. Columns stand on grid points, beams span between them, every bay
## is floored with four slab panels, and walls fill the bays. All connections are created here.

const OPENING_WIDTH := 1.15
const DOOR_HEIGHT := 2.1
const WINDOW_SILL := 0.8
const WINDOW_TOP := 2.0
const WALL_THICKNESS := 0.2
const PARTITION_THICKNESS := 0.12
const BEAM_WIDTH := 0.3
const MAST_GAP := 0.81
const PIPE_GAP := 0.48
## Between the middle of an inner column and the mains next to it.
const RISER_GAP := 0.38

var graph := StructureGraph.new()
var def: Dictionary
var xs := PackedFloat64Array()
var zs := PackedFloat64Array()
var storeys: int
var height: float
var slab_t: float
var beam_d: float
## Outer footprint in the XZ plane.
var footprint := Rect2()
## World size of one design metre.
var scale: float = 1.0
## Elevators on the facade, in world units: {"at", "out", "stops", "masts", "width"}.
var lifts: Array = []
## Climbable drainpipes: {"foot", "top", "out", "sections": member ids from the ground up}.
var pipes: Array = []
## Water and gas mains, supply first: {"id": member, "gas", "parent": index of the section that feeds it or -1 for the
## street, "from": where it is joined on, "to": its other end, "out": towards the room}.
var plumbing: Array = []

var _columns: Dictionary = {}
var _beams_x: Dictionary = {}
var _beams_z: Dictionary = {}
var _panels: Dictionary = {}


static func load_building(id: String) -> BuildingBlueprint:
	var bp := BuildingBlueprint.new()
	bp.def = Tuning.file("buildings/" + id)
	bp._build()
	return bp


func roof_height() -> float:
	return storeys * height


func room_at(level: int, x: float, z: float) -> String:
	if level < 0 or level >= storeys:
		return ""
	var col := "W" if x < xs[1] else ("E" if x > xs[xs.size() - 2] else "C")
	var row := "N" if z < 0.0 else "S"
	return def["floors"][level]["rooms"][row + col]


## Centre and size of a room's clear floor area.
func room_rect(code: String) -> Rect2:
	var x0 := xs[0]
	var x1 := xs[1]
	if code[1] == "C":
		x0 = xs[1]
		x1 = xs[2]
	elif code[1] == "E":
		x0 = xs[2]
		x1 = xs[3]
	var z0 := zs[0] if code[0] == "N" else zs[1]
	var z1 := zs[1] if code[0] == "N" else zs[2]
	return Rect2(x0, z0, x1 - x0, z1 - z0)


func _build() -> void:
	for v in def["grid_x"]:
		xs.append(v)
	for v in def["grid_z"]:
		zs.append(v)
	storeys = int(def["storeys"])
	height = def["storey_height"]
	slab_t = def["slab_thickness"]
	beam_d = def["beam_depth"]
	footprint = Rect2(xs[0], zs[0], xs[-1] - xs[0], zs[-1] - zs[0])
	for level in storeys:
		_add_columns(level)
	for level in range(1, storeys + 1):
		_add_beams(level)
		_add_slabs(level)
	_join_columns_and_beams()
	for level in storeys:
		_add_exterior(level)
		_add_interior(level)
		_add_stair(level)
	_add_lifts()
	_add_pipes()
	_add_roof()
	_add_fixtures()
	_add_plumbing()
	_enlarge()


## Scales the finished design to its real size and prices every component by its storey.
func _enlarge() -> void:
	scale = float(def.get("scale", 1.0))
	graph.scale_up(scale, float(def.get("mass_scale", 1.0)))
	height *= scale
	slab_t *= scale
	beam_d *= scale
	footprint = Rect2(footprint.position * scale, footprint.size * scale)
	for i in xs.size():
		xs[i] *= scale
	for i in zs.size():
		zs[i] *= scale
	for l: Dictionary in lifts:
		l["at"] *= scale
		l["width"] *= scale
		l["stops"] = (l["stops"] as Array).map(func(y: float) -> float: return y * scale)
	for p: Dictionary in pipes:
		p["foot"] *= scale
		p["top"] *= scale
	for p: Dictionary in plumbing:
		p["from"] *= scale
		p["to"] *= scale
	for m in graph.members:
		m.value = Tuning.value_at(m.value, storey_of(m.rest.origin.y))


func storey_of(y: float) -> int:
	return clampi(floori((y + 0.05) / height), 0, storeys)


## The stairwell opening in world units.
func stair_rect() -> Rect2:
	var st: Dictionary = def["stair"]
	return Rect2(Vector2(st["x0"], st["z0"]) * scale, Vector2(st["x1"] - st["x0"], st["z1"] - st["z0"]) * scale)


# --- Frame --------------------------------------------------------------------------------------

func _add_columns(level: int) -> void:
	var w: float = def["column_size"][level]
	for ix in xs.size():
		for iz in zs.size():
			var y := level * height + height * 0.5
			var m := graph.add_member("L%d/column/%d%d" % [level, ix, iz], "column", "concrete", level,
					Vector3(w, height, w), Transform3D(Basis(), Vector3(xs[ix], y, zs[iz])))
			# The slab above laps over the column head, so the collider stops below it.
			m.boxes = [{"size": Vector3(w, height - slab_t - 0.02, w),
					"offset": Vector3(0, -slab_t * 0.5, 0)}]
			_columns[Vector3i(ix, level, iz)] = m.id
			var below := StructuralJoint.GROUND
			if level > 0:
				below = _columns[Vector3i(ix, level - 1, iz)]
			graph.connect_members(below, m.id, "column_base",
					Vector3(xs[ix], level * height, zs[iz]), Vector3.UP, def["column_strength"][level])


func _add_beams(level: int) -> void:
	var y := level * height - slab_t - beam_d * 0.5
	var c: float = def["column_size"][level - 1]
	for iz in zs.size():
		for ix in xs.size() - 1:
			var length := xs[ix + 1] - xs[ix] - c
			var m := graph.add_member("L%d/beam_x/%d%d" % [level, ix, iz], "beam", def["beam_material_x"],
					level, Vector3(length, beam_d, BEAM_WIDTH),
					Transform3D(Basis(), Vector3((xs[ix] + xs[ix + 1]) * 0.5, y, zs[iz])))
			_beams_x[Vector3i(ix, level, iz)] = m.id
	for ix in xs.size():
		for iz in zs.size() - 1:
			var length := zs[iz + 1] - zs[iz] - c
			var m := graph.add_member("L%d/beam_z/%d%d" % [level, ix, iz], "beam", def["beam_material_z"],
					level, Vector3(BEAM_WIDTH, beam_d, length),
					Transform3D(Basis(), Vector3(xs[ix], y, (zs[iz] + zs[iz + 1]) * 0.5)))
			_beams_z[Vector3i(ix, level, iz)] = m.id


func _join_columns_and_beams() -> void:
	for level in range(1, storeys + 1):
		var y := level * height - slab_t - beam_d * 0.5
		var half: float = def["column_size"][level - 1] * 0.5
		for ix in xs.size():
			for iz in zs.size():
				var ends: Array = []
				var node := Vector3(xs[ix], y, zs[iz])
				if ix > 0:
					ends.append([_beams_x[Vector3i(ix - 1, level, iz)], Vector3.LEFT])
				if ix < xs.size() - 1:
					ends.append([_beams_x[Vector3i(ix, level, iz)], Vector3.RIGHT])
				if iz > 0:
					ends.append([_beams_z[Vector3i(ix, level, iz - 1)], Vector3.FORWARD])
				if iz < zs.size() - 1:
					ends.append([_beams_z[Vector3i(ix, level, iz)], Vector3.BACK])
				var below: int = _columns[Vector3i(ix, level - 1, iz)]
				for e in ends:
					var strength := 0.75 if graph.members[e[0]].material == "wood" else 1.0
					var at: Vector3 = node + e[1] * half
					graph.connect_members(below, e[0], "column_beam", at, e[1], strength)
					if level < storeys:
						graph.connect_members(_columns[Vector3i(ix, level, iz)], e[0],
								"column_beam", at, e[1], strength * 0.6)
				if level == storeys:
					for i in ends.size():
						var next: Array = ends[(i + 1) % ends.size()]
						if next[0] != ends[i][0]:
							graph.connect_members(ends[i][0], next[0], "beam_beam", node,
									(next[1] - ends[i][1]) as Vector3, 0.8)


func _add_slabs(level: int) -> void:
	var y := level * height - slab_t * 0.5
	var mat: String = def["slab_material"][level]
	var st: Dictionary = def["stair"]
	for px in (xs.size() - 1) * 2:
		for pz in (zs.size() - 1) * 2:
			var r := _panel_rect(px, pz)
			var c := r.get_center()
			if c.x > st["x0"] and c.x < st["x1"] and c.y > st["z0"] and c.y < st["z1"]:
				continue
			var grown := r
			if px == 0:
				grown = grown.grow_side(SIDE_LEFT, 0.12)
			if px == (xs.size() - 1) * 2 - 1:
				grown = grown.grow_side(SIDE_RIGHT, 0.12)
			if pz == 0:
				grown = grown.grow_side(SIDE_TOP, 0.12)
			if pz == (zs.size() - 1) * 2 - 1:
				grown = grown.grow_side(SIDE_BOTTOM, 0.12)
			var gc := grown.get_center()
			var m := graph.add_member("L%d/slab/%d%d" % [level, px, pz], "slab", mat, level,
					Vector3(grown.size.x, slab_t, grown.size.y),
					Transform3D(Basis(), Vector3(gc.x, y, gc.y)))
			m.style["room"] = room_at(level, c.x, c.y)
			_panels[Vector3i(px, level, pz)] = m.id
			_join_slab(m, px, pz, level, r)


func _panel_rect(px: int, pz: int) -> Rect2:
	var ix := px / 2
	var iz := pz / 2
	var w := (xs[ix + 1] - xs[ix]) * 0.5
	var d := (zs[iz + 1] - zs[iz]) * 0.5
	return Rect2(xs[ix] + w * (px % 2), zs[iz] + d * (pz % 2), w, d)


func _join_slab(m: StructuralMember, px: int, pz: int, level: int, r: Rect2) -> void:
	var c := r.get_center()
	var y := level * height - slab_t
	var strength := 0.6 if m.material == "wood" else 1.0
	var ix := px / 2
	var iz := pz / 2
	var line_z := iz + pz % 2
	var line_x := ix + px % 2
	graph.connect_members(_beams_x[Vector3i(ix, level, line_z)], m.id, "beam_slab",
			Vector3(c.x, y, zs[line_z]), Vector3.UP, strength)
	graph.connect_members(_beams_z[Vector3i(line_x, level, iz)], m.id, "beam_slab",
			Vector3(xs[line_x], y, c.y), Vector3.UP, strength)
	var left := Vector3i(px - 1, level, pz)
	if px % 2 == 1 and _panels.has(left):
		graph.connect_members(_panels[left], m.id, "slab_slab",
				Vector3(r.position.x, y + slab_t * 0.5, c.y), Vector3.RIGHT, strength)
	var back := Vector3i(px, level, pz - 1)
	if pz % 2 == 1 and _panels.has(back):
		graph.connect_members(_panels[back], m.id, "slab_slab",
				Vector3(c.x, y + slab_t * 0.5, r.position.y), Vector3.BACK, strength)


# --- Walls --------------------------------------------------------------------------------------

func _add_exterior(level: int) -> void:
	var f: Dictionary = def["floors"][level]
	for i in 6:
		_exterior_segment(level, "north", f["north"][i], i, true, 0, Vector3.FORWARD)
		_exterior_segment(level, "south", f["south"][i], i, true, zs.size() - 1, Vector3.BACK)
	for i in 4:
		_exterior_segment(level, "west", f["west"][i], i, false, 0, Vector3.LEFT)
		_exterior_segment(level, "east", f["east"][i], i, false, xs.size() - 1, Vector3.RIGHT)


## One half-bay of wall on a grid line. `along_x` tells which way the wall runs.
func _segment(level: int, i: int, along_x: bool, line: int) -> Dictionary:
	var grid := xs if along_x else zs
	var bay := i / 2
	var half: float = def["column_size"][level] * 0.5
	var from := grid[bay] + half
	var length := (grid[bay + 1] - grid[bay] - half * 2.0) * 0.5
	var mid := from + length * (0.5 + i % 2)
	var fixed := zs[line] if along_x else xs[line]
	var pos := Vector3(mid, 0, fixed) if along_x else Vector3(fixed, 0, mid)
	var beams := _beams_x if along_x else _beams_z
	var key := func(l: int) -> Vector3i:
		return Vector3i(bay, l, line) if along_x else Vector3i(line, l, bay)
	return {
		"length": length, "pos": pos,
		"below": beams.get(key.call(level), StructuralJoint.GROUND),
		"above": beams[key.call(level + 1)],
	}


func _exterior_segment(level: int, side: String, code: String, i: int, along_x: bool, line: int,
		outward: Vector3) -> void:
	if code == ".":
		return
	var seg := _segment(level, i, along_x, line)
	var opening := ""
	if code == "O":
		opening = "window"
	elif code in ["D", "B", "E"]:
		opening = "door"
	var m := _wall_member("L%d/wall_%s/%d" % [level, side, i], "wall", "brick", level, seg,
			outward, opening, WALL_THICKNESS)
	m.style["tint"] = def["wall_colors"][level]
	if level == 0:
		m.style["foot"] = true
	m.style["paint"] = _paint_at(level, m.rest.origin - outward * 0.6)
	_join_wall(m, seg, level, (1.0 if opening == "" else 0.7) * _wall_grade(level))
	if opening == "window":
		var h := WINDOW_TOP - WINDOW_SILL
		var glass := graph.add_member(m.key + "/window", "window", "glass", level,
				Vector3(OPENING_WIDTH - 0.04, h - 0.04, 0.05),
				m.rest.translated_local(Vector3(0, (WINDOW_SILL + WINDOW_TOP) * 0.5 - m.size.y * 0.5, 0)))
		graph.host(glass.id, m.id)
	if code == "B":
		_add_balcony(level, m, seg, outward)


func _wall_member(key: String, kind: String, material: String, level: int, seg: Dictionary,
		outward: Vector3, opening: String, thickness: float) -> StructuralMember:
	var h := height - slab_t - beam_d
	var length: float = seg["length"]
	# Local +Z points outward, local X runs along the wall.
	var basis := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
	var pos: Vector3 = seg["pos"] + Vector3(0, level * height + h * 0.5, 0)
	var fill := 1.0
	var m := graph.add_member(key, kind, material, level, Vector3(length, h, thickness),
			Transform3D(basis, pos))
	m.style["opening"] = opening
	if opening != "":
		var side := (length - OPENING_WIDTH) * 0.5
		var top := WINDOW_TOP if opening == "window" else DOOR_HEIGHT
		var x := (OPENING_WIDTH + side) * 0.5
		m.boxes.append({"size": Vector3(side, h, thickness), "offset": Vector3(-x, 0, 0)})
		m.boxes.append({"size": Vector3(side, h, thickness), "offset": Vector3(x, 0, 0)})
		m.boxes.append({"size": Vector3(OPENING_WIDTH, h - top, thickness),
				"offset": Vector3(0, top + (h - top) * 0.5 - h * 0.5, 0)})
		fill = 1.0 - OPENING_WIDTH * top / (length * h)
		if opening == "window":
			m.boxes.append({"size": Vector3(OPENING_WIDTH, WINDOW_SILL, thickness),
					"offset": Vector3(0, WINDOW_SILL * 0.5 - h * 0.5, 0)})
			fill += OPENING_WIDTH * WINDOW_SILL / (length * h)
		m.mass *= fill
	return m


## Lower storeys carry more, so their walls are built stronger too.
func _wall_grade(level: int) -> float:
	return maxf(1.0, float(def["column_strength"][level]))


func _join_wall(m: StructuralMember, seg: Dictionary, level: int, strength: float) -> void:
	var foot := m.rest.origin - Vector3(0, m.size.y * 0.5, 0)
	var head := m.rest.origin + Vector3(0, m.size.y * 0.5, 0)
	graph.connect_members(seg["below"], m.id, "wall_base", foot, Vector3.UP, strength)
	graph.connect_members(m.id, seg["above"], "wall_top", head, Vector3.UP, strength)


func _add_balcony(level: int, wall: StructuralMember, seg: Dictionary, outward: Vector3) -> void:
	var depth := 1.3
	var width: float = float(seg["length"]) + 0.1
	var basis := wall.rest.basis
	var at := Vector3(wall.rest.origin.x, level * height - 0.09, wall.rest.origin.z) \
			+ outward * (0.15 + depth * 0.5)
	var b := graph.add_member("L%d/balcony/%s" % [level, wall.key.get_slice("/", 2)
			+ wall.key.get_slice("/", 1).right(5)], "balcony", "concrete", level,
			Vector3(width, 0.18, depth), Transform3D(basis, at))
	graph.connect_members(seg["below"], b.id, "balcony", at - outward * depth * 0.5, outward)
	_railing(b, "front", Vector3(width, 0.95, 0.07), Vector3(0, 0.56, depth * 0.5 - 0.05))
	_railing(b, "left", Vector3(0.07, 0.95, depth - 0.1), Vector3(-width * 0.5 + 0.05, 0.56, 0))
	_railing(b, "right", Vector3(0.07, 0.95, depth - 0.1), Vector3(width * 0.5 - 0.05, 0.56, 0))


func _railing(on: StructuralMember, suffix: String, size: Vector3, local: Vector3) -> void:
	var r := graph.add_member("%s/railing_%s" % [on.key, suffix], "railing", "steel", on.level, size,
			on.rest.translated_local(local), 0.25)
	graph.host(r.id, on.id)


func _add_interior(level: int) -> void:
	var f: Dictionary = def["floors"][level]
	for i in 4:
		_interior_segment(level, "x-2", f["x-2"][i], i, false, 1, Vector3.RIGHT)
		_interior_segment(level, "x2", f["x2"][i], i, false, 2, Vector3.RIGHT)
	for i in 6:
		_interior_segment(level, "z0", f["z0"][i], i, true, 1, Vector3.BACK)


func _interior_segment(level: int, line_name: String, code: String, i: int, along_x: bool,
		line: int, facing: Vector3) -> void:
	if code == ".":
		return
	var seg := _segment(level, i, along_x, line)
	var bearing := code == "L" or code == "G"
	var opening := "door" if code == "Q" or code == "G" else ""
	var kind := "bearing" if bearing else "partition"
	var m := _wall_member("L%d/%s_%s/%d" % [level, kind, line_name, i], kind,
			"brick" if bearing else "plaster", level, seg, facing, opening,
			WALL_THICKNESS if bearing else PARTITION_THICKNESS)
	m.style["paint"] = _paint_at(level, m.rest.origin - facing * 0.6)
	m.style["paint_out"] = _paint_at(level, m.rest.origin + facing * 0.6)
	if bearing:
		m.style["tint"] = "c9715a"
		_join_wall(m, seg, level, 1.6 * _wall_grade(level))
	elif level == 0:
		graph.connect_members(StructuralJoint.GROUND, m.id, "wall_base",
				m.rest.origin - Vector3(0, m.size.y * 0.5, 0), Vector3.UP)
	else:
		graph.host(m.id, seg["below"])
	if code == "Q":
		var leaf := OPENING_WIDTH - 0.12
		# The leaf stands open into the outer room, so the hall and entrance stay clear.
		var swing := -1.0 if not along_x and line == 1 else 1.0
		var hinge := Vector3(-OPENING_WIDTH * 0.5 - 0.02, DOOR_HEIGHT * 0.5 - m.size.y * 0.5,
				swing * (PARTITION_THICKNESS * 0.5 + 0.04))
		var open := Transform3D(Basis(Vector3.UP, deg_to_rad(-100.0 * swing)), hinge)
		var d := graph.add_member(m.key + "/door", "door", "wood", level,
				Vector3(leaf, DOOR_HEIGHT - 0.06, 0.06),
				m.rest * open * Transform3D(Basis(), Vector3(leaf * 0.5, 0, 0)))
		graph.host(d.id, m.id)


func _paint_at(level: int, p: Vector3) -> String:
	var room := room_at(level, clampf(p.x, xs[0], xs[-1]), clampf(p.z, zs[0], zs[-1]))
	return def["room_walls"].get(room, "efe6d2")


# --- Stairs and roof ----------------------------------------------------------------------------

func _add_stair(level: int) -> void:
	var st: Dictionary = def["stair"]
	var run: float = st["x1"] - st["x0"]
	var angle := atan2(height, run)
	var length := sqrt(run * run + height * height)
	var thickness := 0.22
	var z: float = (st["z0"] + st["z1"]) * 0.5 + 0.1
	var basis := Basis(Vector3.BACK, angle)
	var surface_mid := Vector3((st["x0"] + st["x1"]) * 0.5, level * height + height * 0.5, z)
	var at := surface_mid - basis.y * thickness * 0.5
	var m := graph.add_member("L%d/stair" % level, "stair", "concrete", level,
			Vector3(length, thickness, st["width"]), Transform3D(basis, at), 0.7)
	m.style["run"] = run
	m.style["rise"] = height
	var foot := Vector3(st["x0"], level * height, z)
	var head := Vector3(st["x1"], (level + 1) * height, z)
	var below: int = _beams_z.get(Vector3i(1, level, 0), StructuralJoint.GROUND)
	graph.connect_members(below, m.id, "stair_end", foot, Vector3.UP)
	graph.connect_members(_beams_z[Vector3i(2, level + 1, 0)], m.id, "stair_end", head, Vector3.UP)
	# Guard rails along the stairwell on the floor above.
	for px in [2, 3]:
		var panel: int = _panels[Vector3i(px, level + 1, 1)]
		var p := graph.members[panel]
		_railing(p, "well", Vector3(1.9, 0.95, 0.07),
				Vector3(0, 0.6, -p.size.z * 0.5 + 0.06))


func _add_lifts() -> void:
	var stops: Array = []
	for level in storeys + 1:
		stops.append(level * height)
	if def.has("elevator"):
		var i: int = def["elevator"]["segment"]
		var width: float = def["elevator"]["width"]
		var line := xs.size() - 1
		var masts := PackedInt32Array()
		var at := Vector3(xs[line] + MAST_GAP, 0, _segment(storeys / 2, i, false, line)["pos"].z)
		for level in storeys:
			var m := graph.add_member("L%d/mast" % level, "mast", "steel", level, Vector3(0.14, height, width + 0.24),
					Transform3D(Basis(), at + Vector3(0, (level + 0.5) * height, 0)), 0.2)
			for z in [-1.0, 1.0]:
				m.boxes.append({"size": Vector3(0.14, height, 0.1), "offset": Vector3(0, 0, z * (width * 0.5 + 0.07))})
			graph.host(m.id, _beams_z[Vector3i(line, level + 1, i / 2)])
			masts.append(m.id)
		lifts.append({"kind": "elevator", "at": at, "out": Vector3.RIGHT, "stops": stops.duplicate(),
				"masts": masts, "width": width})
	if def.has("goods_hoist"):
		var pos: Vector3 = _segment(storeys / 2, def["goods_hoist"]["segment"], true, zs.size() - 1)["pos"]
		lifts.append({"kind": "hoist", "at": pos + Vector3(0, 0, 0.95), "out": Vector3.BACK,
				"stops": stops.duplicate(), "masts": PackedInt32Array(), "width": 1.55})


## Drainpipes run down column lines. Each storey is its own section and comes off with its column.
func _add_pipes() -> void:
	for d: Array in def.get("drainpipes", []):
		var ix := int(d[0])
		var iz := int(d[1])
		var out := Vector3(0, 0, float(d[2]))
		var at := Vector3(xs[ix], 0, zs[iz]) + out * PIPE_GAP
		var ids := PackedInt32Array()
		for level in storeys:
			var m := graph.add_member("L%d/pipe/%d%d" % [level, ix, iz], "pipe", "steel", level,
					Vector3(0.12, height, 0.12), Transform3D(Basis(), at + Vector3(0, (level + 0.5) * height, 0)), 0.3)
			graph.host(m.id, _columns[Vector3i(ix, level, iz)])
			ids.append(m.id)
		pipes.append({"foot": at + out * 0.2, "top": storeys * height, "out": out, "sections": ids})


## Water and gas come up along the two inner columns. On every storey branches run over the partitions to the rooms
## that need them, with a tap hanging down where a tool can reach it.
func _add_plumbing() -> void:
	var needs: Dictionary = def.get("plumbing", {})
	for east in [false, true]:
		for kind: String in needs:
			var rooms: Array = []
			var top := -1
			for level in storeys:
				var here: Array = []
				for row in ["N", "S"]:
					if def["floors"][level]["rooms"][row + ("E" if east else "W")] in needs[kind]:
						here.append(row)
						top = level
				rooms.append(here)
			var parent := -1
			for level in top + 1:
				parent = _riser(kind == "gas", east, level, parent)
				for row: String in rooms[level]:
					_branch(kind == "gas", east, level, row, parent)


func _riser(gas: bool, east: bool, level: int, parent: int) -> int:
	var ix := xs.size() - 2 if east else 1
	var foot := Vector3(xs[ix] + (RISER_GAP if east else -RISER_GAP), level * height, 0.23 if gas else -0.23)
	return _pipe_section("riser_%s" % ("e" if east else "w"), gas, level, _columns[Vector3i(ix, level, 1)], parent, foot,
			foot + Vector3(0, height - slab_t - 0.01, 0), 0.1, Vector3(1.0 if east else -1.0, 0, 1.0 if gas else -1.0).normalized())


func _branch(gas: bool, east: bool, level: int, row: String, riser: int) -> void:
	var side := 1.0 if east else -1.0
	var out := Vector3.BACK if row == "S" else Vector3.FORWARD
	var y := level * height + (2.28 if gas else 2.14)
	var z := out.z * (PARTITION_THICKNESS * 0.5 + 0.055)
	var parent := riser
	var from := Vector3(side * (xs[-2] + RISER_GAP), y, z)
	# In a kitchen the two kinds share the wall: water at the near end, gas above it to the far end.
	var both: bool = def["floors"][level]["rooms"][row + ("E" if east else "W")] in def["plumbing"].get("gas", [])
	for far: bool in ([false] if both and not gas else [false, true]):
		var i := (5 if far else 4) if east else (0 if far else 1)
		var wall := graph.find("L%d/partition_z0/%d" % [level, i])
		if wall == null:
			return
		var end := Vector3(wall.rest.origin.x + side * (0.81 if far else wall.size.x * 0.5), y, z)
		parent = _pipe_section("run_%s%d" % [row.to_lower(), i], gas, level, wall.id, parent, from, end, 0.08, out)
		from = end
		if gas and not far:
			continue
		var tap := Vector3(wall.rest.origin.x + side * 0.78, y, z)
		var id := _pipe_section("tap_%s%d" % [row.to_lower(), i], gas, level, wall.id, parent, tap, Vector3(tap.x, level * height + 0.42, z), 0.08, out)
		graph.members[plumbing[id]["id"]].style["tap"] = signf(out.z)


## Returns its index in `plumbing`.
func _pipe_section(what: String, gas: bool, level: int, on: int, parent: int, from: Vector3, to: Vector3, width: float, out: Vector3) -> int:
	var kind := "gas_pipe" if gas else "water_pipe"
	var along := (to - from).normalized()
	var basis := Basis() if absf(along.y) > 0.5 else Basis(Vector3.BACK, -PI * 0.5 * signf(along.x))
	var m := graph.add_member("L%d/%s/%s" % [level, kind, what], kind, "steel", level, Vector3(width, from.distance_to(to), width),
			Transform3D(basis, (from + to) * 0.5), 0.3)
	graph.host(m.id, on)
	plumbing.append({"id": m.id, "gas": gas, "parent": parent, "from": from, "to": to, "out": out})
	return plumbing.size() - 1


func _add_roof() -> void:
	var top := storeys
	var count_x := (xs.size() - 1) * 2
	var count_z := (zs.size() - 1) * 2
	for px in count_x:
		_parapet(Vector3i(px, top, 0), Vector3.FORWARD)
		_parapet(Vector3i(px, top, count_z - 1), Vector3.BACK)
	for pz in count_z:
		_parapet(Vector3i(0, top, pz), Vector3.LEFT)
		_parapet(Vector3i(count_x - 1, top, pz), Vector3.RIGHT)
	var y := top * height
	var platform := graph.add_member("ROOF/duck_platform", "platform", "steel", top,
			Vector3(2.8, 0.22, 2.8), Transform3D(Basis(), Vector3(0, y + 0.45, 0)))
	platform.mass = 1100.0
	# The duck itself is part of the platform's collider, so it lands on things properly.
	platform.boxes = [{"size": platform.size, "offset": Vector3.ZERO},
			{"size": Vector3(1.7, 2.3, 2.1), "offset": Vector3(0, 1.3, 0)}]
	for px in [2, 3]:
		for pz in [1, 2]:
			var panel: int = _panels[Vector3i(px, top, pz)]
			var side := Vector3(signf(px - 2.5) * 1.1, y, signf(pz - 1.5) * 1.1)
			graph.connect_members(panel, platform.id, "platform", side, Vector3.UP)


## Screws small things onto the walls. The choice depends only on the wall, so every machine agrees.
func _add_fixtures() -> void:
	var walls := graph.members.filter(func(m: StructuralMember) -> bool: return m.kind in ["wall", "partition"])
	for m: StructuralMember in walls:
		var pick := (m.id * 7 + m.level * 5) % 11
		var opening: String = m.style.get("opening", "")
		var top := m.size.y * 0.5
		if m.kind == "wall":
			var side := m.key.get_slice("/", 1)
			var i := int(m.key.get_slice("/", 2))
			var hoist: bool = side == "wall_south" and i == int(def["goods_hoist"]["segment"])
			var lift: bool = side == "wall_east" and absi(i - int(def["elevator"]["segment"])) < 1
			if hoist or lift:
				continue
			if m.level == 0 and opening == "door":
				if i % 2 == 1 or side != "wall_south":
					_fixture(m, "awning", Vector3(0, DOOR_HEIGHT + 0.32 - top, 0), 1.0, pick)
				else:
					_fixture(m, "lamp", Vector3(0, DOOR_HEIGHT + 0.1 - top, 0), 1.0, pick)
			elif opening == "window":
				if pick < 4:
					_fixture(m, "flowers", Vector3(0, WINDOW_SILL - 0.17 - top, 0), 1.0, pick)
				elif pick < 7 and m.level > 0:
					_fixture(m, "ac", Vector3(0, WINDOW_SILL - 0.34 - top, 0), 1.0, pick)
				elif pick == 7 and m.level > 1:
					_fixture(m, "laundry", Vector3(0, WINDOW_SILL - 0.5 - top, 0), 1.0, pick)
				if pick % 3 == 0:
					_fixture(m, "radiator", Vector3(0, 0.42 - top, 0), -1.0, pick)
			elif opening == "":
				var item: String = ["dish", "vent", "sign", "lamp", "vent", "dish"][pick % 6]
				if item == "sign" and m.level > 2:
					item = "vent"
				_fixture(m, item, Vector3((pick % 3 - 1) * 0.25, 0.35, 0), 1.0, pick)
		elif opening == "":
			for facing: float in [1.0, -1.0]:
				var roll := (pick + (4 if facing > 0.0 else 0)) % 8
				var at := m.rest.origin + m.rest.basis.z * facing * 0.6
				var room := room_at(m.level, at.x, at.z)
				var item: String = {"kitchen": "cupboard", "bathroom": "mirror", "laundry": "cupboard", "storage": "fuses",
						"lobby": "clock", "gym": "mirror"}.get(room, ["picture", "portrait", "extinguisher" if facing > 0.0 else "picture", "clock" if facing > 0.0 else "extinguisher"][roll % 4])
				if roll < 6:
					_fixture(m, item, Vector3((roll % 3 - 1) * 0.3, 0.3 if item != "extinguisher" else -0.2, 0), facing, pick)


## `facing` 1 puts it on the outside (local +Z) of the wall, -1 on the inside.
func _fixture(on: StructuralMember, item: String, at: Vector3, facing: float, variant: int) -> void:
	var size: Vector3 = FixtureArt.ITEMS[item][0]
	var turn := Basis() if facing > 0.0 else Basis(Vector3.UP, PI)
	var local := Transform3D(turn, at + Vector3(0, 0, facing * (on.size.z + size.z) * 0.5))
	var f := graph.add_member("%s/%s%s" % [on.key, item, "" if facing > 0.0 else "_in"], "fixture", FixtureArt.ITEMS[item][1],
			on.level, size, on.rest * local, 0.1)
	f.style["item"] = item
	f.style["variant"] = variant % 5
	graph.host(f.id, on.id)


## Elevators stop at the roof as well, so the parapet leaves a gap for them.
func _lift_lands_on(k: Vector3i, outward: Vector3) -> bool:
	if outward == Vector3.RIGHT and def.has("elevator"):
		return k.z == int(def["elevator"]["segment"])
	return outward == Vector3.BACK and def.has("goods_hoist") and k.x == int(def["goods_hoist"]["segment"])


func _parapet(panel_key: Vector3i, outward: Vector3) -> void:
	if not _panels.has(panel_key) or _lift_lands_on(panel_key, outward):
		return
	var p := graph.members[_panels[panel_key]]
	var along_x := absf(outward.z) > 0.5
	var length := p.size.x if along_x else p.size.z
	var reach := (p.size.z if along_x else p.size.x) * 0.5 - 0.1
	var basis := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
	var at := p.rest.origin + outward * reach + Vector3(0, slab_t * 0.5 + 0.25, 0)
	var m := graph.add_member("%s/parapet_%s" % [p.key, "x" if along_x else "z"], "parapet", "brick",
			p.level, Vector3(length, 0.5, 0.2), Transform3D(basis, at))
	m.style["tint"] = def["wall_colors"][-1]
	graph.host(m.id, p.id)

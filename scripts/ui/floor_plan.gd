class_name FloorPlan
extends Control
## The blueprint in the corner: a true-to-scale plan of the storey the worker is on, drawn from the
## components themselves, so it shows exactly what stands, what is damaged and what is gone.

const SHEET := Color("1c3f6e")
const PAPER_BLUE := Color("2f5f99")
const INK := Color("e9f3ff")
const HURT := Color("ffb52e")
const LOST := Color("ff5a48")
const HOLE := Color("0c1b31")
const PROP := Color("7be08c")
## Metres of yard shown around the building.
const YARD := 3.4
const MAP := Rect2(10, 36, 286, 246)
const STACK := Rect2(306, 36, 34, 246)
const SIZE := Vector2(350, 318)
const WALLS := ["wall", "bearing", "partition"]
const DRAWN := ["slab", "column", "wall", "bearing", "partition", "window", "door", "stair", "balcony", "parapet"]
## From here on a component is shown as damaged.
const DAMAGE_SHOWN := 0.12

enum Condition { STANDING, DAMAGED, DESTROYED }

var world: GameWorld
var cutaway: Cutaway
var camera: IsoCamera
var worker: Worker
var player: PlayerController
## Storey on the sheet. The roof counts as one.
var level: int = 0
## Quarter turns of the sheet, so that it lies the way the player looks at the building.
var turn: int = 0

var _ids: Array = []
var _known: int = -1
var _seen: int = 0
var _wait: float = 0.0
var _time: float = 0.0
var _next_floor: int = 0
var _losses := PackedFloat32Array()
var _sheet := Control.new()
var _marks := Control.new()
var _title: Label
var _where: Label


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	for layer: Control in [_sheet, _marks]:
		layer.position = MAP.position
		layer.size = MAP.size
		layer.clip_contents = true
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
	_sheet.draw.connect(_draw_sheet)
	_marks.draw.connect(_draw_marks)
	_title = UiTheme.label("", 21, INK)
	_title.position = Vector2(12, 5)
	add_child(_title)
	_where = UiTheme.label("", 15, Color(INK, 0.75), false)
	_where.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_where.position = Vector2(140, 9)
	_where.size = Vector2(SIZE.x - 152, 20)
	add_child(_where)


func bind(w: GameWorld, c: Cutaway, p: PlayerController) -> void:
	world = w
	cutaway = c
	player = p
	camera = p.camera
	_known = -1
	_losses.resize(w.building.blueprint.storeys)


# --- What to show -------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(world) or world.building == null or world.building.graph == null:
		return
	_time += delta
	_wait -= delta
	var was := Vector2i(level, turn)
	if is_instance_valid(worker):
		level = level_of(_eye_height())
	turn = posmod(camera.quarter, 4)
	if _wait <= 0.0 or was != Vector2i(level, turn):
		_wait = 0.15
		_count_floor()
		var now := _signature()
		if now != _seen or was != Vector2i(level, turn):
			_seen = now
			_sheet.queue_redraw()
		_name()
	_marks.queue_redraw()


## In the crane the ball decides which storey matters.
func _eye_height() -> float:
	if _at_laser():
		return world.laser.target.y
	return world.crane.ball.global_position.y if _at_crane() else worker.body_position().y


func _at_laser() -> bool:
	return is_instance_valid(worker) and worker.state == Worker.State.OPERATING and worker.machine == world.laser


func _at_crane() -> bool:
	return is_instance_valid(worker) and worker.state == Worker.State.OPERATING and worker.machine == world.crane


func level_of(y: float) -> int:
	var bp := world.building.blueprint
	if y > bp.roof_height() - 0.6:
		return bp.storeys
	if _at_crane() or _at_laser():
		return clampi(int(y / bp.height), 0, bp.storeys - 1)
	return cutaway.level if cutaway.level >= 0 else clampi(int(y / bp.height + 0.15), 0, bp.storeys - 1)


func _name() -> void:
	var bp := world.building.blueprint
	_title.text = "ROOF" if level == bp.storeys else "FLOOR %d OF %d" % [level + 1, bp.storeys]
	var p := worker.body_position() if is_instance_valid(worker) else Vector3.ZERO
	if _at_crane():
		_where.text = "height of the ball"
	elif _at_laser():
		_where.text = "height of the beam"
	elif not bp.footprint.grow(0.35).has_point(Vector2(p.x, p.z)):
		_where.text = "you are outside"
	else:
		_where.text = "you are here"


## The original components of the storey, and the props put up on it since.
func _members() -> Array:
	var g := world.building.graph
	if _known != g.members.size() * 16 + level:
		_known = g.members.size() * 16 + level
		_ids.clear()
		for m in g.members:
			if m.level == level and not m.rebuilt and (m.kind in DRAWN or m.temporary and m.kind != "girder"):
				_ids.append(m.id)
	return _ids


## The component that stands in this place now: the original or whatever replaced it. -1 if nothing does.
func condition(id: int) -> Condition:
	var g := world.building.graph
	var now := g.standing_at(id)
	if now < 0:
		return Condition.DESTROYED
	var m := g.members[now]
	return Condition.DAMAGED if m.gone != 0 or m.damage_ratio() > DAMAGE_SHOWN else Condition.STANDING


func _signature() -> int:
	var g := world.building.graph
	var all := PackedInt64Array()
	for id: int in _members():
		var now := g.standing_at(id)
		all.append(now)
		if now >= 0:
			all.append(g.members[now].gone)
			all.append(int(condition(id)))
	for v in _losses:
		all.append(int(v * 50.0))
	return hash(all)


## One storey per call for the little elevation at the side.
func _count_floor() -> void:
	var g := world.building.graph
	_next_floor = (_next_floor + 1) % _losses.size()
	var all := 0
	var lost := 0
	for m in g.members:
		if m.level == _next_floor and not m.rebuilt and not m.temporary and m.kind in ["slab", "column", "wall", "bearing", "partition"]:
			all += 1
			lost += int(g.standing_at(m.id) < 0)
	var share := float(lost) / maxi(all, 1)
	if not is_equal_approx(share, _losses[_next_floor]):
		_losses[_next_floor] = share
	queue_redraw()


# --- Drawing ------------------------------------------------------------------------------------

## Metres on the ground to pixels on the sheet.
func plan() -> Transform2D:
	var f := world.building.blueprint.footprint.grow(YARD)
	var span := f.size if turn % 2 == 0 else Vector2(f.size.y, f.size.x)
	var k := minf(MAP.size.x / span.x, MAP.size.y / span.y)
	# The camera goes round one way, so the sheet turns the other.
	return Transform2D(turn * PI * 0.5, Vector2(k, k), 0.0, MAP.size * 0.5) * Transform2D(0.0, -f.get_center())


func at(p: Vector3) -> Vector2:
	return plan() * Vector2(p.x, p.z)


func _draw() -> void:
	draw_style_box(UiTheme.box(SHEET, 6, 3, UiTheme.CHARCOAL, 0), Rect2(Vector2.ZERO, SIZE))
	if not is_instance_valid(world):
		return
	var font := UiTheme.body_font()
	# Every storey of the building, the one on the sheet pointed out.
	var n := _losses.size()
	var h := STACK.size.y / (n + 0.5)
	for i in n:
		var r := Rect2(STACK.position.x + 12, STACK.end.y - (i + 1) * h + 2, 20, h - 4)
		draw_rect(r, PAPER_BLUE)
		var gone := Rect2(r.position, Vector2(r.size.x, r.size.y * _losses[i]))
		draw_rect(gone, LOST)
		draw_rect(r, INK if i == level else Color(INK, 0.35), false, 2.0 if i == level else 1.0)
		draw_string(font, Vector2(STACK.position.x - 2, r.get_center().y + 5), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 12, 13,
				HURT if i == level else Color(INK, 0.6))
	draw_line(Vector2(STACK.position.x + 10, STACK.position.y + h * 0.4), Vector2(STACK.end.x, STACK.position.y + h * 0.4),
			HURT if level == n else Color(INK, 0.5), 3.0)
	var x := 14.0
	var y := SIZE.y - 21.0
	for entry: Array in [["STANDING", 0], ["DAMAGED", 1], ["DESTROYED", 2], ["PROP", 3]]:
		var box := Rect2(x, y, 14, 10)
		match entry[1]:
			0: draw_rect(box, INK)
			1: draw_rect(box, HURT)
			2:
				draw_rect(box, HOLE)
				draw_rect(box, LOST, false, 1.5)
				draw_line(box.position, box.end, LOST, 1.5)
				draw_line(Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), LOST, 1.5)
			3: draw_rect(box, PROP)
		draw_string(font, Vector2(x + 18, y + 10), entry[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
		x += 26.0 + font.get_string_size(entry[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8.0


func _draw_sheet() -> void:
	if not is_instance_valid(world) or world.building.graph == null:
		return
	var g := world.building.graph
	var bp := world.building.blueprint
	var c := _sheet
	c.draw_rect(Rect2(Vector2.ZERO, MAP.size), Color("173558"))
	var xf := plan()
	c.draw_set_transform_matrix(xf)
	var px := 1.0 / xf.get_scale().x
	var f := bp.footprint
	c.draw_rect(f, PAPER_BLUE if level == 0 else HOLE)
	var all := {}
	for id: int in _members():
		var m := g.members[id]
		var group: String = "prop" if m.temporary else m.kind
		if not all.has(group):
			all[group] = []
		all[group].append(id)
	for id: int in all.get("balcony", []):
		_plate(c, id, px, 0.7)
	for id: int in all.get("slab", []):
		_plate(c, id, px, 1.0)
	for id: int in all.get("stair", []):
		_stair(c, id, px)
	for kind: String in ["partition", "bearing", "wall", "parapet"]:
		for id: int in all.get(kind, []):
			_wall(c, id, px)
	for id: int in all.get("window", []):
		_pane(c, id, px)
	for id: int in all.get("door", []):
		_pane(c, id, px)
	for id: int in all.get("column", []):
		var m := g.members[id]
		var r := _rect_of(m, 0.12)
		match condition(id):
			Condition.DESTROYED: _cross(c, r, px)
			Condition.DAMAGED: c.draw_rect(r, HURT)
			_: c.draw_rect(r, INK)
	for l: Dictionary in bp.lifts:
		var middle := Vector2(l["at"].x, l["at"].z) + Vector2(l["out"].x, l["out"].z) * 0.6
		var r := Rect2(middle - Vector2.ONE * 0.75, Vector2.ONE * 1.5)
		c.draw_rect(r, Color(INK, 0.8), false, px * 1.5)
		c.draw_line(r.position, r.end, Color(INK, 0.5), px)
		c.draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), Color(INK, 0.5), px)
	for id: int in all.get("prop", []):
		var m := g.members[id]
		if m.is_intact():
			var r := _rect_of(m, 0.2)
			c.draw_rect(r, PROP)
			c.draw_rect(r, HOLE, false, px)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _rect_of(m: StructuralMember, more := 0.0) -> Rect2:
	var half := (m.rest.basis * (m.size * 0.5)).abs()
	var r := Rect2(m.rest.origin.x - half.x, m.rest.origin.z - half.z, half.x * 2.0, half.z * 2.0)
	return r.grow(more)


## Red crossed-out outline: there was something here.
func _cross(c: Control, r: Rect2, px: float) -> void:
	c.draw_rect(r, HOLE)
	c.draw_rect(r, LOST, false, px * 1.5)
	c.draw_line(r.position, r.end, LOST, px * 1.5)
	c.draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), LOST, px * 1.5)


## Floors: filled where they carry, dark and hatched where one would fall through, hole by hole.
func _plate(c: Control, id: int, px: float, alpha: float) -> void:
	var g := world.building.graph
	var now := g.standing_at(id)
	var r := _rect_of(g.members[id])
	if now < 0:
		c.draw_rect(r, HOLE)
		_hatch(c, r, px)
		c.draw_rect(r, Color(LOST, 0.7), false, px)
		return
	var m := g.members[now]
	var tint := PAPER_BLUE
	if m.damage_ratio() > DAMAGE_SHOWN:
		tint = PAPER_BLUE.lerp(HURT, 0.25 + 0.4 * m.damage_ratio())
	c.draw_rect(r, Color(tint, alpha))
	c.draw_rect(r, Color(INK, 0.13), false, px)
	if m.gone == 0 or m.kind != "slab":
		return
	var p := Fracture.of(m)
	for k in p["cells"].size():
		var poly: PackedVector2Array = p["cells"][k]["poly"]
		if (m.gone >> k) & 1 == 0 or poly.size() < 3:
			continue
		var out := PackedVector2Array()
		for q in poly:
			var w := m.rest * Fracture.to_space(p, q)
			out.append(Vector2(w.x, w.z))
		c.draw_colored_polygon(out, HOLE)
		out.append(out[0])
		c.draw_polyline(out, LOST, px * 1.2)


func _hatch(c: Control, r: Rect2, px: float) -> void:
	var step := 0.9
	var t := step
	while t < r.size.x + r.size.y:
		var a := Vector2(minf(t, r.size.x), maxf(0.0, t - r.size.x))
		var b := Vector2(maxf(0.0, t - r.size.y), minf(t, r.size.y))
		c.draw_line(r.position + a, r.position + b, Color(LOST, 0.45), px)
		t += step


## Walls with their doors and windows, piece by piece: what one can walk through is open on the plan too.
func _wall(c: Control, id: int, px: float) -> void:
	var g := world.building.graph
	var was := g.members[id]
	var now := g.standing_at(id)
	var along := Vector2(was.rest.basis.x.x, was.rest.basis.x.z)
	var middle := Vector2(was.rest.origin.x, was.rest.origin.z)
	var width := maxf(was.size.z, 2.6 * px) if was.kind != "partition" else maxf(was.size.z, 1.8 * px)
	if now < 0:
		var from := middle - along * was.size.x * 0.5
		var to := middle + along * was.size.x * 0.5
		c.draw_dashed_line(from, to, LOST, px * 2.0, 4.0 * px)
		return
	var m := g.members[now]
	var ink := HURT if condition(id) == Condition.DAMAGED else (Color(INK, 0.55) if m.kind == "parapet" else INK)
	var steps := maxi(2, roundi(m.size.x / 0.25))
	var part := m.size.x / steps
	for i in steps:
		var u := (i + 0.5) * part - m.size.x * 0.5
		var a := middle + along * (u - part * 0.52)
		var b := middle + along * (u + part * 0.52)
		match _cut_at(m, u):
			0: c.draw_line(a, b, ink, width)
			2: c.draw_dashed_line(a, b, LOST, px * 1.6, 2.5 * px)


## What a cut through the wall at walking height meets: 0 masonry, 1 a door or window, 2 a hole.
static func _cut_at(m: StructuralMember, u: float) -> int:
	var open := 0
	var knocked := 0
	for h in [0.4, 1.0, 1.6]:
		var v: float = h - m.size.y * 0.5
		if m.gone != 0 and Fracture.applies(m) and (m.gone >> Fracture.cell_at(m, Vector2(u, v))) & 1 == 1:
			knocked += 1
		elif not m.boxes.is_empty() and not m.boxes.any(func(b: Dictionary) -> bool:
				return absf(u - b["offset"].x) <= b["size"].x * 0.5 and absf(v - b["offset"].y) <= b["size"].y * 0.5):
			open += 1
	return 2 if knocked >= 2 or knocked == 1 and open == 2 else (1 if open >= 1 else 0)


## Window panes and door leaves: a thin line, or nothing but a red dash when they are gone.
func _pane(c: Control, id: int, px: float) -> void:
	var m := world.building.graph.members[id]
	var along := Vector2(m.rest.basis.x.x, m.rest.basis.x.z) * m.size.x * 0.5
	var middle := Vector2(m.rest.origin.x, m.rest.origin.z)
	match condition(id):
		Condition.DESTROYED:
			if m.kind == "window":
				c.draw_dashed_line(middle - along, middle + along, Color(LOST, 0.8), px, 3.0 * px)
		Condition.DAMAGED: c.draw_line(middle - along, middle + along, HURT, px * 1.5)
		_: c.draw_line(middle - along, middle + along, Color("8fd8ff"), px * 1.5)


func _stair(c: Control, id: int, px: float) -> void:
	var m := world.building.graph.members[id]
	var r := _rect_of(m)
	var state := condition(id)
	if state == Condition.DESTROYED:
		_cross(c, r, px)
		return
	var ink := HURT if state == Condition.DAMAGED else INK
	c.draw_rect(r, PAPER_BLUE)
	c.draw_rect(r, ink, false, px)
	var treads := 9
	for i in range(1, treads):
		var x := r.position.x + r.size.x * i / treads
		c.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(ink, 0.7), px)
	# The arrow points up the flight.
	var up := signf(m.rest.basis.x.y)
	var y := r.get_center().y
	var tip := Vector2(r.get_center().x + up * r.size.x * 0.38, y)
	c.draw_line(Vector2(r.get_center().x - up * r.size.x * 0.38, y), tip, ink, px * 1.6)
	c.draw_line(tip, tip + Vector2(-up, -0.8) * 0.6, ink, px * 1.6)
	c.draw_line(tip, tip + Vector2(-up, 0.8) * 0.6, ink, px * 1.6)


## Everything that moves: the people on this storey, the ball, and what the tool points at.
func _draw_marks() -> void:
	if not is_instance_valid(world) or not is_instance_valid(worker) or world.building.graph == null:
		return
	var c := _marks
	var body: Variant = player.target.get("body") if player != null else null
	if is_instance_valid(body) and body is MemberBody and player.target.get("in_reach", false):
		var m := (body as MemberBody).member
		if m.level == level:
			c.draw_set_transform_matrix(plan())
			c.draw_rect(_rect_of(m, 0.15), HURT, false, 2.0 / plan().get_scale().x)
			c.draw_set_transform_matrix(Transform2D.IDENTITY)
	for w in world.everybody:
		if w != worker and w.visible and level_near(w.body_position().y) == level:
			var p := at(w.body_position())
			c.draw_circle(p, 5.0, HOLE)
			c.draw_circle(p, 3.8, UiTheme.TEAM_COLORS[w.team].lightened(0.15))
	_draw_company_gear(c)
	if _at_laser():
		var from := at(world.laser.muzzle())
		c.draw_line(from, from + plan().basis_xform(Vector2(world.laser.aim().x, world.laser.aim().z)) * LaserStation.LONG, LOST, 2.5)
		for h: Dictionary in world.laser.line_up:
			c.draw_circle(at(h["at"]), 4.0, HURT)
	if _at_crane():
		var ball := world.crane.ball.global_position
		var on := at(ball)
		c.draw_circle(on, world.crane._radius * plan().get_scale().x, Color(HOLE, 0.85))
		c.draw_arc(on, world.crane._radius * plan().get_scale().x, 0.0, TAU, 28, HURT, 2.0)
		if not world.crane.impact.is_empty():
			var hit := at(world.crane.impact["at"])
			c.draw_arc(hit, 8.0, 0.0, TAU, 20, Color("58c7ff"), 2.5)
			c.draw_line(hit - Vector2(12, 0), hit + Vector2(12, 0), Color("58c7ff"), 1.5)
			c.draw_line(hit - Vector2(0, 12), hit + Vector2(0, 12), Color("58c7ff"), 1.5)
		return
	# Who is far out in the yard is shown at the edge of the sheet.
	var here := at(worker.body_position())
	var edge := here.clamp(Vector2.ONE * 11.0, MAP.size - Vector2.ONE * 11.0)
	var pulse := fmod(_time, 1.4) / 1.4
	c.draw_arc(edge, 9.0 + 9.0 * pulse, 0.0, TAU, 24, Color(HURT, 0.8 * (1.0 - pulse)), 2.0)
	var dir := plan().basis_xform(Vector2(worker.facing.x, worker.facing.z)).normalized()
	var side := dir.orthogonal()
	var arrow := PackedVector2Array([edge + dir * 14.0, edge + side * 6.5 + dir * 4.0, edge - side * 6.5 + dir * 4.0])
	c.draw_colored_polygon(arrow, HOLE)
	c.draw_circle(edge, 9.0, HOLE)
	c.draw_circle(edge, 7.0, UiTheme.TEAM_COLORS[worker.team].lightened(0.1))
	c.draw_circle(edge, 3.8, UiTheme.YELLOW)
	c.draw_colored_polygon(PackedVector2Array([edge + dir * 12.0, edge + side * 4.0 + dir * 6.5, edge - side * 4.0 + dir * 6.5]), UiTheme.YELLOW)


## Ladders, harness lines and the beams in the yard. Those of the other company are only there to look at.
func _draw_company_gear(c: Control) -> void:
	var height := world.building.blueprint.height
	for l: Dictionary in world.ladders:
		if l.has("team") and level >= level_near((l["foot"] as Vector3).y) and level * height <= float(l["top"]) + 0.5:
			var p := at(l["foot"])
			var paint: Color = (UiTheme.TEAM_COLORS[l["team"]] as Color).lightened(0.2)
			for i in 3:
				c.draw_line(p + Vector2(-5, -4 + i * 4), p + Vector2(5, -4 + i * 4), paint, 2.0)
			c.draw_line(p + Vector2(-5, -6), p + Vector2(-5, 6), paint, 2.0)
			c.draw_line(p + Vector2(5, -6), p + Vector2(5, 6), paint, 2.0)
	for l: Dictionary in world.routes.lines:
		var ends := [level_near((l["a"] as Vector3).y), level_near((l["b"] as Vector3).y)]
		if level in ends:
			var paint: Color = (UiTheme.TEAM_COLORS[l["team"]] as Color).lightened(0.2)
			c.draw_dashed_line(at(l["a"]), at(l["b"]), paint, 2.0, 5.0)
			for i in 2:
				if ends[i] == level:
					c.draw_circle(at(l[["a", "b"][i]]), 4.0, paint)
	for m in world.building.graph.members:
		if m.kind == "girder" and m.is_intact():
			var half := m.rest.basis.y * m.size.y * 0.5
			if (m.rest.origin + half).y > level * height:
				c.draw_line(at(m.rest.origin - half), at(m.rest.origin + half), HOLE, 7.0)
				c.draw_line(at(m.rest.origin - half), at(m.rest.origin + half), PROP, 4.0)


func level_near(y: float) -> int:
	var bp := world.building.blueprint
	return bp.storeys if y > bp.roof_height() - 0.6 else clampi(int(y / bp.height + 0.15), 0, bp.storeys - 1)

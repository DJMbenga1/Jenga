class_name MemberArt
extends RefCounted
## Meshes for structural members. Identical members share one mesh, so the renderer can batch them.

const CONCRETE := Color("b9ada0")
const CONCRETE_DARK := Color("9c9187")
const STEEL := Color("4d8199")
const TIMBER := Color("c98a45")
const TRIM := Color("f1e3c6")

const ROOM_PATTERN := {
	"kitchen": MeshKit.Pattern.TILE, "bathroom": MeshKit.Pattern.TILE, "laundry": MeshKit.Pattern.TILE,
	"living": MeshKit.Pattern.BOARDS, "study": MeshKit.Pattern.CARPET, "bedroom": MeshKit.Pattern.CARPET,
	"hall": MeshKit.Pattern.BOARDS, "lobby": MeshKit.Pattern.TILE, "storage": MeshKit.Pattern.CONCRETE,
}

## Members soft enough to visibly bend, bow and buckle under load.
const BENDING := ["column", "beam", "slab", "wall", "bearing", "balcony", "jack", "brace"]

static var _cache: Dictionary = {}


static func mesh_for(m: StructuralMember, room_floors: Dictionary) -> ArrayMesh:
	var s := m.size.snapped(Vector3.ONE * 0.001)
	var key := "%s|%s|%s|%s" % [m.kind, m.material, s, m.style]
	if not _cache.has(key):
		_cache[key] = _build(m, room_floors)
	return _cache[key]


## Draws at design size, then enlarges.
static func _build(real: StructuralMember, room_floors: Dictionary) -> ArrayMesh:
	var kit := MeshKit.new()
	var m := StructuralMember.new()
	m.kind = real.kind
	m.material = real.material
	m.style = real.style
	m.size = real.size / real.art_scale
	m.boxes = real.boxes.map(func(b: Dictionary) -> Dictionary:
		return {"size": b["size"] / real.art_scale, "offset": b["offset"] / real.art_scale})
	var s := m.size
	match m.kind:
		"column":
			kit.box(Vector3(s.x, s.y, s.z), Vector3.ZERO, CONCRETE, MeshKit.Pattern.CONCRETE, 0.05)
			kit.box(Vector3(s.x + 0.1, 0.16, s.z + 0.1), Vector3(0, -s.y * 0.5 + 0.08, 0),
					CONCRETE_DARK, MeshKit.Pattern.CONCRETE, 0.03)
			kit.box(Vector3(s.x + 0.1, 0.12, s.z + 0.1), Vector3(0, s.y * 0.5 - 0.67, 0),
					CONCRETE_DARK, MeshKit.Pattern.CONCRETE, 0.03)
			# Steel collar bolted on where the beams come in.
			for y in [0.0, 0.2]:
				kit.box(Vector3(s.x + 0.05, 0.05, s.z + 0.05), Vector3(0, s.y * 0.5 - 0.5 + y, 0), STEEL.darkened(0.15), MeshKit.Pattern.PLAIN, 0.015)
		"beam":
			_beam(kit, m)
		"slab":
			_slab(kit, m, room_floors)
		"wall", "bearing", "partition":
			_wall(kit, m)
		"stair":
			_stair(kit, m)
		"balcony":
			kit.box(s, Vector3.ZERO, CONCRETE, MeshKit.Pattern.CONCRETE, 0.04)
			kit.box(Vector3(s.x - 0.12, 0.03, s.z - 0.12), Vector3(0, s.y * 0.5, 0),
					Color("d8a77a"), MeshKit.Pattern.BOARDS, 0.01)
		"parapet":
			kit.box(Vector3(s.x, s.y - 0.1, s.z), Vector3(0, -0.05, 0), Color(m.style["tint"]),
					MeshKit.Pattern.BRICK, 0.02)
			kit.box(Vector3(s.x, 0.12, s.z + 0.1), Vector3(0, s.y * 0.5 - 0.05, 0), TRIM,
					MeshKit.Pattern.CONCRETE, 0.03)
		"railing":
			_railing(kit, s)
		"door":
			kit.box(s, Vector3.ZERO, Color("5fa39a"), MeshKit.Pattern.PLAIN, 0.02)
			for y in [-0.45, 0.45]:
				kit.box(Vector3(s.x * 0.62, s.y * 0.32, s.z + 0.03), Vector3(0, y, 0), Color("74bab0"),
						MeshKit.Pattern.PLAIN, 0.02)
			kit.ball(Vector3.ONE * 0.055, Vector3(s.x * 0.38, -0.05, s.z * 0.5 + 0.04), Color("f2c14b"), 8)
			kit.ball(Vector3.ONE * 0.055, Vector3(s.x * 0.38, -0.05, -s.z * 0.5 - 0.04), Color("f2c14b"), 8)
		"window":
			kit.box(s, Vector3.ZERO, Color.WHITE, MeshKit.Pattern.PLAIN, 0.01)
			return kit.enlarge(real.art_scale).commit(MeshKit.glass_material())
		"fixture":
			FixtureArt.draw(kit, m.style["item"], s, m.style["variant"])
		"mast":
			_mast(kit, m)
		"pipe":
			_pipe(kit, s)
		"water_pipe", "gas_pipe":
			_main(kit, m)
		"jack":
			_jack(kit, s)
		"brace":
			_brace(kit, s)
		"tower":
			_tower(kit, s)
		"foam":
			_foam(kit, s)
		"girder":
			_girder(kit, s)
		"platform":
			kit.box(s, Vector3.ZERO, Color("e8a21c"), MeshKit.Pattern.HAZARD, 0.04)
			kit.box(Vector3(s.x - 0.2, 0.06, s.z - 0.2), Vector3(0, s.y * 0.5, 0), Color("d9d2c4"),
					MeshKit.Pattern.CONCRETE, 0.02)
			for x in [-1.1, 1.1]:
				for z in [-1.1, 1.1]:
					kit.box(Vector3(0.26, 0.34, 0.26), Vector3(x, -s.y * 0.5 - 0.17, z), STEEL,
							MeshKit.Pattern.STEEL, 0.03)
		_:
			kit.box(s)
	kit.enlarge(real.art_scale)
	if m.kind in BENDING:
		kit.subdivide(1.25)
	return kit.commit()


static func _mast(kit: MeshKit, m: StructuralMember) -> void:
	var s := m.size
	var paint := Color("e8502e")
	for b in m.boxes:
		kit.box(b["size"], b["offset"], paint, MeshKit.Pattern.PLAIN, 0.02)
	for y in [-1.0, 0.0, 1.0]:
		kit.box(Vector3(0.07, 0.09, s.z), Vector3(0.62, y * s.y * 0.33, 0), STEEL, MeshKit.Pattern.PLAIN, 0.02)
		for z in [-1.0, 1.0]:
			kit.box(Vector3(0.68, 0.07, 0.07), Vector3(0.3, y * s.y * 0.33, z * (s.z * 0.5 - 0.05)), STEEL, MeshKit.Pattern.PLAIN, 0.02)
			kit.box(Vector3(0.62, 0.07, 0.07), Vector3(-0.34, s.y * 0.36, z * (s.z * 0.5 - 0.05)), STEEL, MeshKit.Pattern.PLAIN, 0.02)


static func _pipe(kit: MeshKit, s: Vector3) -> void:
	var paint := Color("4c8c7d")
	kit.cylinder(0.065, s.y, Vector3.ZERO, paint, MeshKit.Pattern.PLAIN, 12)
	for y in [-0.42, -0.1, 0.22, 0.46]:
		kit.cylinder(0.085, 0.07, Vector3(0, y * s.y, 0), paint.lightened(0.2), MeshKit.Pattern.PLAIN, 12)


## Water is blue and gas is yellow, as everywhere. Taps end in a wheel that has not been turned since it was painted.
static func _main(kit: MeshKit, m: StructuralMember) -> void:
	var s := m.size
	var gas := m.kind == "gas_pipe"
	var paint := Color("f2bd1d") if gas else Color("2f86d6")
	var r := s.x * 0.5
	kit.cylinder(r * 0.8, s.y, Vector3.ZERO, paint, MeshKit.Pattern.PLAIN, 12)
	for end in [-1.0, 1.0]:
		kit.cylinder(r * 1.25, 0.07, Vector3(0, end * (s.y * 0.5 - 0.04), 0), paint.darkened(0.3), MeshKit.Pattern.PLAIN, 12)
	for i in int(s.y / 0.8):
		kit.cylinder(r * 0.84, 0.05, Vector3(0, (i + 1) * 0.8 - s.y * 0.5, 0), Color("2a2530") if gas else Color("eaf6ff"), MeshKit.Pattern.PLAIN, 12)
	if m.style.has("tap"):
		var out: float = m.style["tap"]
		var turn := Basis(Vector3.RIGHT, PI * 0.5)
		var at := Vector3(0, -s.y * 0.5 + 0.16, out * 0.07)
		kit.cylinder(0.02, 0.1, at, Color("8d99a6"), MeshKit.Pattern.STEEL, 8, turn)
		kit.cylinder(0.09, 0.025, at + Vector3(0, 0, out * 0.05), Color("d8352a"), MeshKit.Pattern.PLAIN, 14, turn)
		kit.cylinder(0.03, 0.035, at + Vector3(0, 0, out * 0.055), Color("fbf1dc"), MeshKit.Pattern.PLAIN, 10, turn)
		kit.cylinder(r * 1.1, 0.09, Vector3(0, -s.y * 0.5, 0), Color("8d99a6"), MeshKit.Pattern.STEEL, 12)


static func _jack(kit: MeshKit, s: Vector3) -> void:
	var h := s.y * 0.5
	kit.box(Vector3(s.x * 1.7, 0.12, s.z * 1.7), Vector3(0, -h + 0.06, 0), Color("3a3540"), MeshKit.Pattern.PLAIN, 0.03)
	kit.cylinder(s.x * 0.5, s.y * 0.48, Vector3(0, -h + s.y * 0.25, 0), Color("e8502e"), MeshKit.Pattern.PLAIN, 18)
	kit.cylinder(s.x * 0.53, 0.16, Vector3(0, -h + s.y * 0.48, 0), Color("f5b82e"), MeshKit.Pattern.PLAIN, 18)
	kit.cylinder(s.x * 0.3, s.y * 0.52, Vector3(0, h - s.y * 0.27, 0), Color("d5dde2"), MeshKit.Pattern.PLAIN, 16)
	kit.box(Vector3(s.x * 1.5, 0.14, s.z * 1.5), Vector3(0, h - 0.07, 0), Color.WHITE, MeshKit.Pattern.HAZARD, 0.03)
	kit.box(Vector3(0.07, 0.07, 0.9), Vector3(0, -h + 0.5, 0.55), Color("3a3540"), MeshKit.Pattern.PLAIN, 0.02, Basis(Vector3.RIGHT, -0.5))


static func _brace(kit: MeshKit, s: Vector3) -> void:
	var h := s.y * 0.5
	kit.box(Vector3(s.x * 0.8, s.y - 0.2, s.z * 0.8), Vector3.ZERO, TIMBER, MeshKit.Pattern.GRAIN, 0.03)
	for e in [-1.0, 1.0]:
		kit.box(Vector3(s.x * 2.4, 0.12, s.z * 1.5), Vector3(0, e * (h - 0.06), 0), TIMBER.darkened(0.2), MeshKit.Pattern.GRAIN, 0.03)
	kit.box(Vector3(s.x * 0.86, 0.3, s.z * 0.86), Vector3(0, -h * 0.3, 0), Color.WHITE, MeshKit.Pattern.HAZARD, 0.02)


## Set in the order it came out of the nozzle.
static func _foam(kit: MeshKit, s: Vector3) -> void:
	var paint := Color("ffdf8f")
	var r := s.x * 0.5
	var n := maxi(2, ceili(s.y / (r * 1.05)))
	for i in n:
		var y := lerpf(-s.y * 0.5 + r * 0.55, s.y * 0.5 - r * 0.55, i / (n - 1.0))
		var fat := 1.12 + 0.14 * sin(i * 2.7)
		kit.ball(Vector3(r * fat, r * 0.95, r * (2.24 - fat)), Vector3(sin(i * 1.9) * r * 0.12, y, cos(i * 2.3) * r * 0.12), paint.darkened(0.04 * (i % 3)), 14)
	for e in [-1.0, 1.0]:
		kit.ball(Vector3(r * 1.5, r * 0.34, r * 1.5), Vector3(0, e * (s.y * 0.5 - r * 0.12), 0), paint.lightened(0.15), 16)


## An I-beam nobody would call discreet, with a shoe at the bottom and a claw at the top.
static func _girder(kit: MeshKit, s: Vector3) -> void:
	var h := s.y * 0.5
	var paint := Color("e8502e")
	for z in [-1.0, 1.0]:
		kit.box(Vector3(s.x, s.y - 0.5, 0.14), Vector3(0, 0, z * (s.z * 0.5 - 0.07)), paint, MeshKit.Pattern.PLAIN, 0.02)
	kit.box(Vector3(0.18, s.y - 0.5, s.z - 0.2), Vector3.ZERO, paint.darkened(0.18), MeshKit.Pattern.STEEL, 0.01)
	var ribs := int(s.y / 2.2)
	for i in ribs:
		kit.box(Vector3(s.x * 0.92, 0.09, s.z - 0.16), Vector3(0, -h + (i + 1) * s.y / (ribs + 1.0), 0), Color("f5b82e"), MeshKit.Pattern.PLAIN, 0.01)
	kit.box(Vector3(s.x * 1.9, 0.5, s.z * 1.9), Vector3(0, -h + 0.25, 0), Color.WHITE, MeshKit.Pattern.HAZARD, 0.06)
	kit.box(Vector3(s.x * 1.5, 0.45, s.z * 1.5), Vector3(0, h - 0.22, 0), Color("3a3540"), MeshKit.Pattern.PLAIN, 0.06)
	for x in [-1.0, 1.0]:
		kit.box(Vector3(0.16, 0.8, s.z), Vector3(x * s.x * 0.68, h - 0.1, 0), Color("3a3540"), MeshKit.Pattern.PLAIN, 0.03)


static func _tower(kit: MeshKit, s: Vector3) -> void:
	var h := s.y * 0.5
	var w := s.x * 0.5 - 0.09
	for x in [-w, w]:
		for z in [-w, w]:
			kit.box(Vector3(0.17, s.y, 0.17), Vector3(x, 0, z), Color("e8502e"), MeshKit.Pattern.PLAIN, 0.03)
	for e in [-1.0, 1.0]:
		kit.box(Vector3(s.x * 1.15, 0.16, s.z * 1.15), Vector3(0, e * (h - 0.08), 0), Color.WHITE, MeshKit.Pattern.HAZARD, 0.03)
	var bays := maxi(1, roundi(s.y / 1.6))
	var bay := s.y / bays
	for i in bays:
		var y := -h + (i + 0.5) * bay
		var tilt := atan2(bay, w * 2.0) * (1.0 if i % 2 else -1.0)
		var length := Vector2(bay, w * 2.0).length()
		for side in [-w, w]:
			kit.box(Vector3(length, 0.08, 0.06), Vector3(0, y, side), Color("f5b82e"), MeshKit.Pattern.PLAIN, 0.01, Basis(Vector3.BACK, tilt))
			kit.box(Vector3(0.06, 0.08, length), Vector3(side, y, 0), Color("f5b82e"), MeshKit.Pattern.PLAIN, 0.01, Basis(Vector3.RIGHT, tilt))


static func _beam(kit: MeshKit, m: StructuralMember) -> void:
	var s := m.size
	if m.material == "wood":
		kit.box(s, Vector3.ZERO, TIMBER, MeshKit.Pattern.GRAIN, 0.03)
		return
	var along_x := s.x > s.z
	var length := s.x if along_x else s.z
	var width := s.z if along_x else s.x
	var turn := Basis() if along_x else Basis(Vector3.UP, PI * 0.5)
	kit.box(Vector3(length, 0.07, width), Vector3(0, s.y * 0.5 - 0.035, 0), STEEL, MeshKit.Pattern.PLAIN, 0.02, turn)
	kit.box(Vector3(length, 0.07, width), Vector3(0, -s.y * 0.5 + 0.035, 0), STEEL, MeshKit.Pattern.PLAIN, 0.02, turn)
	kit.box(Vector3(length, s.y - 0.1, 0.12), Vector3.ZERO, STEEL.darkened(0.12), MeshKit.Pattern.STEEL, 0.01, turn)
	for e in [-1.0, 1.0]:
		kit.box(Vector3(0.12, s.y, width + 0.04), turn * Vector3(e * (length * 0.5 - 0.06), 0, 0),
				STEEL.darkened(0.25), MeshKit.Pattern.PLAIN, 0.02, turn)
	# Stiffeners between the flanges.
	for i in 3:
		kit.box(Vector3(0.035, s.y - 0.12, width * 0.86), turn * Vector3((i - 1) * length * 0.25, 0, 0), STEEL.darkened(0.05), MeshKit.Pattern.PLAIN, 0.008, turn)


## Colour and pattern of the finish on top of a floor.
static func floor_finish(m: StructuralMember) -> Array:
	var room: String = m.style.get("room", "")
	if room == "":
		return [Color("a8a59c"), MeshKit.Pattern.CONCRETE]
	var colors: Dictionary = Tuning.file("buildings/apartment")["room_floors"]
	return [Color(colors.get(room, "c9c2b4")), ROOM_PATTERN.get(room, MeshKit.Pattern.PLAIN)]


static func _slab(kit: MeshKit, m: StructuralMember, room_floors: Dictionary) -> void:
	var s := m.size
	var room: String = m.style.get("room", "")
	var finish := 0.07
	var base := TIMBER.darkened(0.15) if m.material == "wood" else CONCRETE_DARK
	kit.box(Vector3(s.x, s.y - finish, s.z), Vector3(0, -finish * 0.5, 0), base,
			MeshKit.Pattern.GRAIN if m.material == "wood" else MeshKit.Pattern.CONCRETE, 0.02)
	var top := Color("a8a59c")
	var pattern := MeshKit.Pattern.CONCRETE
	if room != "":
		top = Color(room_floors.get(room, "c9c2b4"))
		pattern = ROOM_PATTERN.get(room, MeshKit.Pattern.PLAIN)
	kit.box(Vector3(s.x, finish, s.z), Vector3(0, s.y * 0.5 - finish * 0.5, 0), top, pattern, 0.012)


static func _wall(kit: MeshKit, m: StructuralMember) -> void:
	var s := m.size
	var brick := m.material == "brick"
	var paint := Color(m.style.get("paint", "efe6d2"))
	var outer := Color(m.style.get("tint", "c8553d")) if brick else Color(m.style.get("paint_out", "efe6d2"))
	var plaster := 0.05
	var boxes: Array = m.boxes if not m.boxes.is_empty() else [{"size": s, "offset": Vector3.ZERO}]
	for b in boxes:
		var bs: Vector3 = b["size"]
		var o: Vector3 = b["offset"]
		var both := m.kind == "partition"
		var skin := s.z * 0.5 if both else plaster
		kit.box(Vector3(bs.x, bs.y, s.z - skin), o + Vector3(0, 0, skin * 0.5), outer,
				MeshKit.Pattern.BRICK if brick else MeshKit.Pattern.PLASTER, 0.008)
		kit.box(Vector3(bs.x, bs.y, skin), o + Vector3(0, 0, -(s.z - skin) * 0.5), paint,
				MeshKit.Pattern.PLASTER, 0.008)
	# Skirting board on the room side.
	if m.style.get("opening", "") != "door":
		kit.box(Vector3(s.x, 0.12, 0.03), Vector3(0, -s.y * 0.5 + 0.06, -s.z * 0.5 - 0.01), TRIM,
				MeshKit.Pattern.PLAIN, 0.01)
	var opening: String = m.style.get("opening", "")
	if m.kind == "wall":
		# A projecting course of bricks under every floor, and a stone foot at street level.
		kit.box(Vector3(s.x, 0.09, 0.07), Vector3(0, s.y * 0.5 - 0.09, s.z * 0.5 + 0.025), outer.lightened(0.1), MeshKit.Pattern.BRICK, 0.012)
		kit.box(Vector3(s.x, 0.06, 0.12), Vector3(0, s.y * 0.5 - 0.015, s.z * 0.5 + 0.045), TRIM.darkened(0.08), MeshKit.Pattern.CONCRETE, 0.015)
		if m.style.get("foot", false) and opening != "door":
			kit.box(Vector3(s.x, 0.34, 0.08), Vector3(0, -s.y * 0.5 + 0.17, s.z * 0.5 + 0.03), CONCRETE_DARK, MeshKit.Pattern.CONCRETE, 0.025)
	if opening == "":
		return
	var w := BuildingBlueprint.OPENING_WIDTH
	var frame := TRIM if brick else Color("fff6e2")
	var bottom := 0.0
	var top := BuildingBlueprint.DOOR_HEIGHT
	if opening == "window":
		bottom = BuildingBlueprint.WINDOW_SILL
		top = BuildingBlueprint.WINDOW_TOP
	var mid := (bottom + top) * 0.5 - s.y * 0.5
	var h := top - bottom
	var depth := s.z + 0.08
	for x in [-1.0, 1.0]:
		kit.box(Vector3(0.09, h, depth), Vector3(x * (w * 0.5 - 0.02), mid, 0), frame, MeshKit.Pattern.PLAIN, 0.02)
	kit.box(Vector3(w + 0.1, 0.1, depth), Vector3(0, top - s.y * 0.5, 0), frame, MeshKit.Pattern.PLAIN, 0.02)
	if brick and m.kind == "wall":
		# Stone lintel with a keystone.
		kit.box(Vector3(w + 0.34, 0.17, 0.08), Vector3(0, top + 0.13 - s.y * 0.5, s.z * 0.5 + 0.03), TRIM.darkened(0.06), MeshKit.Pattern.CONCRETE, 0.02)
		kit.box(Vector3(0.17, 0.25, 0.1), Vector3(0, top + 0.15 - s.y * 0.5, s.z * 0.5 + 0.045), TRIM.lightened(0.15), MeshKit.Pattern.CONCRETE, 0.02)
	if opening == "window":
		kit.box(Vector3(w + 0.2, 0.09, depth + 0.12), Vector3(0, bottom - s.y * 0.5, 0.02), frame,
				MeshKit.Pattern.PLAIN, 0.025)
		kit.box(Vector3(0.05, h, 0.07), Vector3(0, mid, 0), frame, MeshKit.Pattern.PLAIN, 0.01)
		kit.box(Vector3(w, 0.05, 0.07), Vector3(0, mid + 0.1, 0), frame, MeshKit.Pattern.PLAIN, 0.01)


static func _stair(kit: MeshKit, m: StructuralMember) -> void:
	var run: float = m.style["run"]
	var rise: float = m.style["rise"]
	var steps := 24
	# Undo the member's slope so treads are level.
	var level := Basis(Vector3.BACK, atan2(rise, run)).inverse()
	var surface := Vector3(0, m.size.y * 0.5, 0)
	var tread := Vector3(run / steps, rise / steps, 0)
	for i in steps:
		var t := (i + 0.5) / steps - 0.5
		var p := Vector3(run * t, rise * t - 0.07, 0)
		kit.box(Vector3(tread.x + 0.05, 0.16, m.size.z), surface + level * p, Color("cfc4b2"),
				MeshKit.Pattern.CONCRETE, 0.02, level)
		kit.box(Vector3(tread.x * 0.9, 0.03, m.size.z * 0.66), surface + level * (p + Vector3(0, 0.085, 0)),
				Color("c8473c"), MeshKit.Pattern.PLAIN, 0.008, level)
	for z in [-1.0, 1.0]:
		kit.box(Vector3(m.size.x * 0.99, 0.2, 0.1), Vector3(0, -0.02, z * (m.size.z * 0.5 - 0.05)),
				CONCRETE_DARK, MeshKit.Pattern.CONCRETE, 0.02)


static func _railing(kit: MeshKit, s: Vector3) -> void:
	var along_x := s.x > s.z
	var length := maxf(s.x, s.z)
	var turn := Basis() if along_x else Basis(Vector3.UP, PI * 0.5)
	var paint := Color("3d5a73")
	kit.box(Vector3(length, 0.07, 0.08), Vector3(0, s.y * 0.5, 0), Color("e7b13a"), MeshKit.Pattern.PLAIN, 0.02, turn)
	kit.box(Vector3(length, 0.04, 0.04), Vector3(0, -s.y * 0.5 + 0.12, 0), paint, MeshKit.Pattern.PLAIN, 0.01, turn)
	var bars := maxi(2, int(length / 0.22))
	for i in bars + 1:
		var x := (float(i) / bars - 0.5) * (length - 0.06)
		kit.box(Vector3(0.035, s.y, 0.035), turn * Vector3(x, 0, 0), paint, MeshKit.Pattern.PLAIN, 0.008, turn)

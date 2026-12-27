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

static var _cache: Dictionary = {}


static func mesh_for(m: StructuralMember, room_floors: Dictionary) -> ArrayMesh:
	var s := m.size.snapped(Vector3.ONE * 0.001)
	var key := "%s|%s|%s|%s" % [m.kind, m.material, s, m.style]
	if not _cache.has(key):
		_cache[key] = _build(m, room_floors)
	return _cache[key]


static func _build(m: StructuralMember, room_floors: Dictionary) -> ArrayMesh:
	var kit := MeshKit.new()
	var s := m.size
	match m.kind:
		"column":
			kit.box(Vector3(s.x, s.y, s.z), Vector3.ZERO, CONCRETE, MeshKit.Pattern.CONCRETE, 0.05)
			kit.box(Vector3(s.x + 0.1, 0.16, s.z + 0.1), Vector3(0, -s.y * 0.5 + 0.08, 0),
					CONCRETE_DARK, MeshKit.Pattern.CONCRETE, 0.03)
			kit.box(Vector3(s.x + 0.1, 0.12, s.z + 0.1), Vector3(0, s.y * 0.5 - 0.67, 0),
					CONCRETE_DARK, MeshKit.Pattern.CONCRETE, 0.03)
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
			return kit.commit(MeshKit.glass_material())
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
	return kit.commit()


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
	if opening == "window":
		kit.box(Vector3(w + 0.2, 0.09, depth + 0.12), Vector3(0, bottom - s.y * 0.5, 0.02), frame,
				MeshKit.Pattern.PLAIN, 0.025)
		kit.box(Vector3(0.05, h, 0.07), Vector3(0, mid, 0), frame, MeshKit.Pattern.PLAIN, 0.01)
		kit.box(Vector3(w, 0.05, 0.07), Vector3(0, mid + 0.1, 0), frame, MeshKit.Pattern.PLAIN, 0.01)


static func _stair(kit: MeshKit, m: StructuralMember) -> void:
	var run: float = m.style["run"]
	var rise: float = m.style["rise"]
	var steps := 12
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

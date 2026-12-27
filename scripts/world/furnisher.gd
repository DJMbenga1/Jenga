class_name Furnisher
extends RefCounted
## Places furniture from data/furniture.json, keeping doorways and the stairwell clear.

var _bp: BuildingBlueprint
var _taken: Array[Rect2] = []


static func furnish(building: Building) -> int:
	var f := Furnisher.new()
	f._bp = building.blueprint
	var count := 0
	for level in f._bp.storeys:
		f._reserve_paths(level)
		var rooms: Dictionary = f._bp.def["floors"][level]["rooms"]
		for code: String in rooms:
			count += f._furnish_room(building, level, code, rooms[code])
	return count


func _reserve_paths(level: int) -> void:
	_taken.clear()
	for m in _bp.graph.members:
		if m.level == level and m.style.get("opening", "") == "door":
			var facing := m.rest.basis.z.abs()
			var half := (Vector2(0.65, 0.65) + Vector2(facing.x, facing.z) * 0.35) * _bp.scale
			var c := Vector2(m.rest.origin.x, m.rest.origin.z)
			_taken.append(Rect2(c - half, half * 2.0))
		if m.level == level and m.kind == "door":
			var half2 := Vector2(m.rest.basis.x.x, m.rest.basis.x.z).abs() * m.size.x * 0.5 + Vector2.ONE * 0.08
			_taken.append(Rect2(Vector2(m.rest.origin.x, m.rest.origin.z) - half2, half2 * 2.0))
	# Foot and head of the stairs, plus the whole flight.
	_taken.append(_bp.stair_rect().grow_individual(1.3 * _bp.scale, 0, 1.3 * _bp.scale, 0))


func _furnish_room(building: Building, level: int, code: String, room: String) -> int:
	var rect := _bp.room_rect(code)
	var center := rect.get_center()
	var inner := rect.grow(-0.16 * _bp.scale)
	var placed := 0
	for entry: Array in Tuning.file("furniture")["rooms"].get(room, []):
		for flip in 4:
			var fx := -1.0 if flip & 1 else 1.0
			var fz := -1.0 if flip & 2 else 1.0
			var yaw := deg_to_rad(entry[3])
			var facing := Vector2(sin(yaw) * fx, cos(yaw) * fz)
			var prop := PropBody.create(entry[0])
			var turned := absf(facing.x) > 0.7
			var foot := Vector2(prop.size.z, prop.size.x) if turned else Vector2(prop.size.x, prop.size.z)
			var at := center + Vector2(entry[1] * fx, entry[2] * fz) * _bp.scale
			at = at.clamp(inner.position + foot * 0.5, inner.end - foot * 0.5)
			var area := Rect2(at - foot * 0.5, foot)
			if _blocked(area):
				prop.free()
				continue
			_taken.append(area)
			var y := level * _bp.height + prop.size.y * 0.5 + 0.005
			prop.transform = Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(at.x, y, at.y))
			prop.value = Tuning.value_at(prop.value, level)
			building.add_loose(prop)
			placed += 1
			if entry.size() > 4:
				var small := PropBody.create(entry[4])
				small.transform = prop.transform.translated(
						Vector3(0, (prop.size.y + small.size.y) * 0.5 + 0.02, 0))
				small.value = Tuning.value_at(small.value, level)
				building.add_loose(small)
				placed += 1
			break
	return placed


func _blocked(area: Rect2) -> bool:
	for r in _taken:
		if r.intersects(area.grow(-0.02)):
			return true
	return false

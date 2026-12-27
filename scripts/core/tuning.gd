class_name Tuning
extends RefCounted
## Read-only access to the JSON files in res://data. Every balance number lives there.

static var _cache: Dictionary = {}


static func file(file_name: String) -> Dictionary:
	if not _cache.has(file_name):
		var path := "res://data/%s.json" % file_name
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			push_error("Tuning: could not parse %s" % path)
			parsed = {}
		_cache[file_name] = parsed
	return _cache[file_name]


static func material(id: String) -> Dictionary:
	return file("structure")["materials"][id]


static func component(id: String) -> Dictionary:
	return file("structure")["components"][id]


static func joint(id: String) -> Dictionary:
	return file("structure")["joints"][id]


static func sim(key: String) -> float:
	return float(file("structure")["sim"][key])


static func rules() -> Dictionary:
	return file("match_rules")


static func equipment(id: String) -> Dictionary:
	return file("equipment")["tools"][id]

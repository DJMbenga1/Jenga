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


## Share of its value a component keeps on a given storey (0 is the ground floor).
static func height_factor(storey: int) -> float:
	var r := rules()
	return maxf(float(r["height_value_min"]), 1.0 - float(r["height_value_per_storey"]) * maxi(0, storey))


## A value on a given storey, rounded so that price tags stay readable.
static func value_at(value: int, storey: int) -> int:
	if value <= 0:
		return 0
	var v := value * height_factor(storey)
	return maxi(1, roundi(v / 5.0) * 5 if v >= 20.0 else roundi(v))


static func equipment(id: String) -> Dictionary:
	return file("equipment")["tools"][id]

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


static func role(id: String) -> Dictionary:
	return file("equipment")["roles"][id]


static func role_tools(id: String) -> Array:
	return role(id)["tools"]


## Tools from the long box in the yard, which anybody may carry.
static func shared_tools() -> Array:
	return file("equipment")["shared"]


## What lies in the box of a trade, for nobody else.
static func box_tools(role_id: String) -> Array:
	return role(role_id)["box"]


## Whether somebody of this trade may take a tool out of a box.
static func may_carry(role_id: String, tool_id: String) -> bool:
	return tool_id in shared_tools() or tool_id in box_tools(role_id)


## The trades there are, in the order they are handed out.
static func trades() -> Array:
	return file("equipment")["roles"].keys().filter(func(id: String) -> bool: return id != "")


## Something to sit in instead of carry.
static func is_machine(id: String) -> bool:
	return equipment(id).get("machine", false)


## The crane, the vehicles and the laser are for people who have a licence, or at least the trade.
static func may_drive(role_id: String) -> bool:
	return role(role_id).get("machines", false)


## The role that comes with a tool, or whose box it lies in.
static func role_for(tool_id: String) -> String:
	var roles: Dictionary = file("equipment")["roles"]
	for id: String in roles:
		if id != "" and (tool_id in roles[id]["tools"] or tool_id in roles[id]["box"]):
			return id
	return ""

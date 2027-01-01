class_name DemolitionLedger
extends RefCounted
## Keeps score of what each team destroyed. Pure logic: fed by Building.component_lost.

var quota: int = 0
var structural_points: int = 0
var loose_points: int = 0
var totals := [0, 0]
var components := [0, 0]
var furniture := [0, 0]
var biggest_turn := {"team": 0, "points": 0}
var _team: int = 0
var _approved := {"totals": [0, 0], "components": [0, 0], "furniture": [0, 0]}


## Quota for a round, never more than a fixed share of what still stands.
## Returns {"quota": int, "reduced": bool}.
static func quota_for(round_index: int, standing_value: int, factor := 1.0) -> Dictionary:
	var rules := Tuning.rules()
	var table: Array = rules["quotas"]
	var wanted := int(table[mini(round_index, table.size() - 1)])
	wanted += maxi(0, round_index - table.size() + 1) * int(rules["quota_growth_after"])
	wanted = roundi(wanted * factor / 5.0) * 5 if factor != 1.0 else wanted
	var most := int(standing_value * float(rules["quota_share_of_standing_max"]))
	if wanted > most:
		return {"quota": maxi(5, most / 5 * 5), "reduced": true}
	return {"quota": wanted, "reduced": false}


func begin_turn(new_quota: int) -> void:
	if turn_points() > int(biggest_turn["points"]):
		biggest_turn = {"team": _team, "points": turn_points()}
	_approved = {"totals": totals.duplicate(), "components": components.duplicate(),
			"furniture": furniture.duplicate()}
	quota = new_quota
	structural_points = 0
	loose_points = 0


## Figures of the turns that passed inspection. The turn that lost the building is not among them.
func approved() -> Dictionary:
	return _approved


func record(team: int, value: int, structural: bool) -> void:
	_team = team
	totals[team] += value
	components[team] += 1
	if structural:
		structural_points += value
	else:
		loose_points += value
		furniture[team] += 1


## Something that fell after the turn was over, before the next crew had touched anything.
func record_late(team: int, value: int, structural: bool) -> void:
	totals[team] += value
	components[team] += 1
	if not structural:
		furniture[team] += 1


func turn_points() -> int:
	return structural_points + loose_points


## Points that count towards the quota: loose objects can only fill part of it.
func progress() -> int:
	var cap := int(quota * float(Tuning.rules()["nonstructural_share_max"]))
	return structural_points + mini(loose_points, cap)


func is_met() -> bool:
	return progress() >= quota


func loose_capped() -> bool:
	return loose_points > int(quota * float(Tuning.rules()["nonstructural_share_max"])) and not is_met()

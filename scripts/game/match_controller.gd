class_name MatchController
extends Node
## The rules: phases, turns, quotas, responsibility and the loss condition.
## Knows the world through GameWorld and tells the presentation what happened through signals.

signal phase_changed(phase: Phase)
signal turn_started(team: int, round_index: int, quota: int, reduced: bool)
signal progress_changed(progress: int, quota: int, last_label: String, last_value: int)
signal quota_met()
signal equipment_changed(counts: Dictionary)
signal announced(text: String, urgent: bool)
signal match_ended(result: Dictionary)

enum Phase { IDLE, PLANNING, SABOTAGE, EVACUATION, DETONATION, SETTLING, ASSISTANCE, RESOLUTION, COLLAPSE, OVER, SANDBOX }

var world: GameWorld
var phase: Phase = Phase.IDLE
var ledger := DemolitionLedger.new()
var team: int = 0
var round_index: int = 0
var turn_index: int = 0
var time_left: float = 0.0
var equipment: Dictionary = {}
var active_worker: Worker
var crew_size: int = 2
var assistance_at := Vector3.ZERO
## The colleague of the active worker: lends a hand until Milestone 3 gives everyone a player.
var mate: CrewMate

var _elapsed: float = 0.0
var _quiet: float = 0.0
var _fuse: float = 0.0
var _met_announced: bool = false
var _assisted: bool = false
var _weight: PropBody
var _started_ms: int = 0
var _closest := {"strain": 0.0, "team": 0, "round": 0}


func start(w: GameWorld, sandbox: bool) -> void:
	world = w
	crew_size = w.workers.size() / 2
	world.allow_tool = _allow_tool
	world.building.component_lost.connect(_on_component_lost)
	_started_ms = Time.get_ticks_msec()
	mate = CrewMate.new()
	add_child(mate)
	if sandbox:
		_refill(true)
		_activate(world.workers[0])
		active_worker.teleport(Site.spawn_point())
		_call_mate()
		_enter(Phase.SANDBOX, INF)
		announced.emit("Unsupervised practice has been approved.", false)
	else:
		_begin_turn()


func rules(key: String) -> float:
	return float(Tuning.rules()[key])


# --- Turn flow ----------------------------------------------------------------------------------

func _begin_turn() -> void:
	team = turn_index % 2
	round_index = turn_index / 2
	var q := DemolitionLedger.quota_for(round_index, world.building.graph.standing_value())
	ledger.begin_turn(q["quota"])
	_met_announced = false
	_assisted = false
	_refill(false)
	mate.dismiss()
	for l in world.lifts:
		l.go_to(0)
	for w in world.workers:
		if w.team != team or w != _next_worker():
			w.controlled = false
			w.input = WorkerInput.new()
			w.teleport(Site.team_spot(w.team, w.index))
			w.facing = Vector3.FORWARD
	_activate(_next_worker())
	active_worker.teleport(Site.spawn_point())
	active_worker.facing = Vector3.FORWARD
	_enter(Phase.PLANNING, rules("planning_seconds"))
	turn_started.emit(team, round_index, q["quota"], q["reduced"])
	progress_changed.emit(0, ledger.quota, "", 0)
	announced.emit("Final inspection. Your quota has been adjusted to what remains." if q["reduced"]
			else "Your demolition quota has been approved.", false)


func _next_worker() -> Worker:
	return world.workers[team * crew_size + round_index % crew_size]


func _activate(w: Worker) -> void:
	for other in world.workers:
		other.controlled = false
	active_worker = w
	w.controlled = true
	w.input = WorkerInput.new()


func _call_mate() -> void:
	for w in world.workers:
		if w.team == active_worker.team and w != active_worker:
			mate.worker = w
			w.input = WorkerInput.new()
			w.teleport(active_worker.global_position + Vector3(1.4, 0.05, 0.6))
			mate.call_over(active_worker)
			return


## Sends the colleague off duty, or calls them back.
func toggle_mate() -> void:
	if not can_act() or mate.worker == null:
		return
	if mate.following:
		mate.dismiss()
		announced.emit("Your colleague is taking a break.", false)
	else:
		mate.call_over(active_worker)
		announced.emit("Your colleague is on the way.", false)


func _refill(unlimited: bool) -> void:
	equipment = {}
	for id: String in Tuning.file("equipment")["order"]:
		equipment[id] = -1 if unlimited else int(Tuning.equipment(id)["count"])
	equipment_changed.emit(equipment)


func _enter(p: Phase, seconds: float) -> void:
	phase = p
	time_left = seconds
	_elapsed = 0.0
	_quiet = 0.0
	phase_changed.emit(p)


## Player asked to move on: skip planning, or clock out of the sabotage early.
func advance() -> void:
	match phase:
		Phase.PLANNING:
			time_left = 0.0
		Phase.SABOTAGE:
			if ledger.is_met() or world.live_bombs() > 0:
				time_left = 0.0
			else:
				announced.emit("Your quota has not been fulfilled. Please continue.", true)
		Phase.EVACUATION:
			if _everyone_out():
				time_left = 0.0


func can_act() -> bool:
	return phase in [Phase.SABOTAGE, Phase.EVACUATION, Phase.SANDBOX]


func _physics_process(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.OVER:
		return
	_elapsed += delta
	time_left -= delta
	world.effects.unease(delta, world.building.graph.max_strain(), Vector3(0, 3.0, 0))
	if phase != Phase.SANDBOX and phase != Phase.COLLAPSE \
			and world.duck_height_ratio() < rules("duck_loss_height_ratio"):
		_lose()
		return
	match phase:
		Phase.PLANNING:
			if time_left <= 0.0:
				_enter(Phase.SABOTAGE, rules("sabotage_seconds"))
				_call_mate()
				announced.emit("Please proceed to the designated work area.", false)
		Phase.SABOTAGE:
			if time_left <= 0.0:
				_enter(Phase.EVACUATION, rules("evacuation_seconds") if not _everyone_out() else 1.2)
				world.arm_bombs()
				world.effects.sfx.ui("alarm", -9.0)
				announced.emit("All personnel are requested to return to ground level.", true)
		Phase.EVACUATION:
			if _everyone_out():
				time_left = minf(time_left, 1.0)
			if time_left <= 0.0:
				if world.live_bombs() > 0:
					_fuse = 1.3
					_enter(Phase.DETONATION, rules("detonation_seconds"))
				else:
					_enter(Phase.SETTLING, rules("settle_max_seconds"))
		Phase.DETONATION:
			_fuse -= delta
			if _fuse <= 0.0:
				_fuse = rules("fuse_stagger_seconds")
				if not world.detonate_next() and time_left <= 0.0:
					_enter(Phase.SETTLING, rules("settle_max_seconds"))
		Phase.SETTLING:
			if _settled(delta):
				_after_settling()
		Phase.ASSISTANCE:
			if _weight == null and time_left <= 0.0:
				_weight = world.drop_weight(Vector3(assistance_at.x, rules("assistance_height"), assistance_at.z),
						1.0 + rules("assistance_growth_per_round") * round_index)
				time_left = 3.0
			elif _weight != null and time_left <= 0.0:
				_enter(Phase.SETTLING, rules("settle_max_seconds"))
		Phase.RESOLUTION:
			if time_left <= 0.0:
				turn_index += 1
				_begin_turn()
		Phase.COLLAPSE:
			if time_left <= 0.0:
				_finish()


func _after_settling() -> void:
	# The duck decides matches. Only if it came to rest on top of a heap that used to be the
	# building does the heap itself count as the end.
	if world.standing_share() < rules("standing_share_min"):
		_lose()
		return
	if not ledger.is_met() and not _assisted:
		_assisted = true
		_weight = null
		assistance_at = world.drop_spot(turn_index)
		_enter(Phase.ASSISTANCE, rules("assistance_telegraph_seconds"))
		world.mark_drop(assistance_at + Vector3(0, 0.08, 0), rules("assistance_telegraph_seconds") + 1.5)
		world.effects.sfx.ui("alarm", -9.0)
		announced.emit("Quota not fulfilled. Corporate assistance has been dispatched.", true)
		return
	var strain := world.building.graph.max_strain()
	if strain > float(_closest["strain"]):
		_closest = {"strain": strain, "team": team, "round": round_index + 1}
	_enter(Phase.RESOLUTION, rules("resolution_seconds"))
	announced.emit("%s has passed inspection. The building remains standing." % UiTheme.TEAM_NAMES[team], false)
	world.effects.sfx.ui("stamp", -2.0)


## Settled means nothing overloaded, no pending redistribution and nothing heavy in motion.
## Small debris can never hold the match, and a hard limit guarantees progress.
func _settled(delta: float) -> bool:
	var b := world.building
	var calm := b.graph.is_settled() and not b.has_major_motion()
	_quiet = _quiet + delta if calm else 0.0
	if _elapsed < rules("settle_min_seconds"):
		return false
	if _quiet >= rules("settle_quiet_seconds"):
		return true
	if _elapsed > rules("settle_max_seconds") and not b.graph.has_overload():
		return true
	return _elapsed > rules("settle_hard_limit_seconds")


func _everyone_out() -> bool:
	var p := active_worker.body_position()
	return not world.building.blueprint.footprint.grow(3.8).has_point(Vector2(p.x, p.z)) and p.y < 2.0


func _lose() -> void:
	_enter(Phase.COLLAPSE, 6.0)
	world.effects.sfx.play("collapse", Vector3(0, 12, 0), 2.0)
	world.effects.sfx.play("squeak_final", world.duck.global_position, 0.0, 1.0, 0.0)
	announced.emit("Your team's contract has been terminated.", true)


func _finish() -> void:
	_enter(Phase.OVER, INF)
	var tallest := world.duck.global_position.y
	var done := ledger.approved()
	match_ended.emit({
		"loser": team, "winner": 1 - team, "rounds": round_index + 1, "turns": turn_index + 1,
		"totals": done["totals"], "components": done["components"], "furniture": done["furniture"],
		"unapproved": ledger.turn_points(),
		"biggest_turn": ledger.biggest_turn, "floors": world.floors_standing(), "storeys": world.building.blueprint.storeys,
		"duck_height": tallest, "closest": _closest,
		"seconds": (Time.get_ticks_msec() - _started_ms) / 1000,
	})


# --- Scoring and equipment ----------------------------------------------------------------------

func _on_component_lost(label: String, value: int, structural: bool, _at: Vector3, _kind: String) -> void:
	if phase == Phase.OVER or value <= 0:
		return
	ledger.record(team, value, structural)
	progress_changed.emit(ledger.progress(), ledger.quota, label, value)
	if phase != Phase.SANDBOX and not _met_announced and ledger.is_met():
		_met_announced = true
		quota_met.emit()
		_applaud(team)


func _applaud(who: int) -> void:
	for w in world.workers:
		if w.team == who and w != active_worker:
			w.cheer = 2.4


func _allow_tool(w: Worker, id: String) -> bool:
	if not can_act() or w != active_worker:
		return false
	var left: int = equipment.get(id, 0)
	if left == 0:
		return false
	# Spend on the next frame's confirmation: the world reports success through tool_used.
	if left > 0 and not w.tool_used.is_connected(_spend):
		w.tool_used.connect(_spend)
	return true


func _spend(id: String) -> void:
	if int(equipment.get(id, 0)) > 0:
		equipment[id] = int(equipment[id]) - 1
		equipment_changed.emit(equipment)

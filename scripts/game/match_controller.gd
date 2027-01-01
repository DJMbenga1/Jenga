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
## The same for everybody taking part, with the company it is meant for, or -1 for both.
signal said(text: String, urgent: bool, to: int)
signal match_ended(result: Dictionary)
## Another member of the crew is being played.
signal worker_changed(w: Worker)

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
var crew_size: int = 3
## Help from above for whoever misses a quota, and how often each team has needed it.
var assistance := CorporateAssistance.new()
var misses := [0, 0]
## The colleagues of the active worker: they lend a hand until Milestone 3 gives everyone a player.
var mates: Array[CrewMate] = []
var mate: CrewMate:
	get:
		return mates[0] if not mates.is_empty() else null

## Everybody has a computer of their own. `active_worker` is then the one played here, on duty or not.
var shared: bool = false
## Somebody else hosts. The rules are kept there, and this only repeats them.
var remote: bool = false
## Where charges are still ticking, as told by the host, or null.
var fuse: Variant = null
var shift_factor: float = 1.0
var quota_factor: float = 1.0

## Seconds one of the companies has been without anybody.
var _vacant: float = 0.0
var _result: Dictionary = {}
var _reduced: bool = false
var _elapsed: float = 0.0
var _quiet: float = 0.0
## Seconds this turn has spent settling, over all its settling phases.
var _settling: float = 0.0
var _met_announced: bool = false
var _warned: bool = false
var _assisted: bool = false
var _collected: bool = false
var _started_ms: int = 0
var _paying: Dictionary = {}
var _told_window: float = -99.0
## What each team earned in its last round, as a multiple of its quota.
var _earned := [0.0, 0.0]
## tool id -> how many of the things that come once per match each team has used.
var _gone := [{}, {}]
var _closest := {"strain": 0.0, "team": 0, "round": 0}


func start(w: GameWorld, sandbox: bool) -> void:
	_prepare(w)
	if sandbox:
		_refill(true)
		world.laser.deliver(true, true)
		_activate(world.workers[0])
		active_worker.teleport(Site.spawn_point())
		_call_mate()
		_enter(Phase.SANDBOX, INF)
		_say("Unsupervised practice has been approved.", false)
	else:
		_begin_turn()


func _prepare(w: GameWorld) -> void:
	world = w
	crew_size = w.workers.size() / 2
	_started_ms = Time.get_ticks_msec()
	add_child(assistance)
	if remote:
		return
	world.allow_tool = _allow_tool
	world.building.component_lost.connect(_on_component_lost)
	world.plumbing.noticed.connect(func(what: String, _at: Vector3) -> void:
		if is_working():
			_say({"water": "A water pipe has been damaged. Please mind the wet floor.",
					"gas": "A gas pipe has been damaged. Personnel are asked not to create flames or sparks.",
					"fire": "The gas supply is on fire. Water is known to help.",
					"bang": "A room has been cleared by gas. This counts towards your quota."}[what], what != "water", team))
	world.protests.acted.connect(_on_protest)
	for i in crew_size - 1:
		var m := CrewMate.new()
		add_child(m)
		mates.append(m)
	assign_trades()


func _on_protest(what: String, who: Protester, _whom: Worker) -> void:
	var line: String = {"window": "A resident has shown you to the window.",
			"block": "A doorway has been closed by the residents. It is made of wood.",
			"steal": "A resident has borrowed your %s. It will be returned." % (Tuning.equipment(who.loot)["label"].to_lower() if who.loot != "" else "equipment"),
			"return": "Your equipment has been returned.",
			"eject": "The operator has been relieved of duty by a resident.",
			"hijack": "A resident has borrowed a company vehicle."}.get(what, "")
	if line != "" and (what != "window" or _elapsed - _told_window > 20.0 or _elapsed < _told_window):
		_say(line, what in ["steal", "hijack"], team if phase != Phase.SANDBOX else -1)
		if what == "window":
			_told_window = _elapsed


## A match between several computers. On the host it begins with begin(), once everybody is there.
func start_shared(w: GameWorld, shift: float, quota: float, elsewhere: bool) -> void:
	shared = true
	remote = elsewhere
	shift_factor = shift
	quota_factor = quota
	_prepare(w)
	for v in w.workers:
		v.teleport(Site.team_spot(v.team, v.index))
		v.visitor = true


func begin() -> void:
	if shared and not remote and phase == Phase.IDLE:
		_begin_turn()


## To everybody, or only to one of the companies.
func _say(text: String, urgent: bool, to := -1) -> void:
	said.emit(text, urgent, to)
	if to < 0 or not shared or active_worker.team == to:
		announced.emit(text, urgent)


func rules(key: String) -> float:
	return float(Tuning.rules()[key])


# --- Turn flow ----------------------------------------------------------------------------------

func _begin_turn() -> void:
	team = turn_index % 2
	round_index = turn_index / 2
	var q := DemolitionLedger.quota_for(round_index, world.building.graph.standing_value(), quota_factor)
	_reduced = q["reduced"]
	ledger.begin_turn(q["quota"])
	_met_announced = false
	_warned = false
	_assisted = false
	_collected = false
	_settling = 0.0
	world.building.graph.haste = 1.0
	assign_trades()
	_refill(false)
	world.laser.deliver(laser_due(team))
	world.collect_company_property()
	dismiss_mates()
	world.send_vehicles_home()
	world.slicks.next_turn()
	world.plumbing.next_turn()
	world.protests.duty = -1
	world.protests.next_turn()
	for l in world.lifts:
		l.go_to(0)
	if shared:
		_line_up()
	else:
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
	_say("Final inspection. Your quota has been adjusted to what remains." if q["reduced"]
			else "Your demolition quota has been approved.", false, team)
	if shared:
		_say("%s is on duty. Please observe from outside the building." % UiTheme.TEAM_NAMES[team], false, 1 - team)


## Those on duty in front of the door, the others beside the yard.
func _line_up() -> void:
	for w in world.workers:
		w.input = WorkerInput.new()
		w.visitor = w.team != team
		w.teleport(Site.team_spot(w.team, w.index) if w.visitor
				else Site.spawn_point() + Vector3((w.index - (crew_size - 1) * 0.5) * 1.5, 0, 0))
		w.facing = Vector3.FORWARD


## Who plays whom: worker index -> name. `own` is the one played at this computer.
func seat(names: Dictionary, own: int) -> void:
	for i in world.workers.size():
		var w := world.workers[i]
		var here := names.has(i)
		if here != w.played and not remote:
			w.input = WorkerInput.new()
			# Nobody stays at the controls without a player.
			w.input.grab = not here and w.state == Worker.State.OPERATING
		w.played = here
		w.called = str(names.get(i, ""))
		w.visual.show_name(w.called if i != own else "")
	if own >= 0 and own < world.workers.size() and active_worker != world.workers[own]:
		_activate(world.workers[own])
		worker_changed.emit(active_worker)
	if not remote and is_working():
		_assign_mates()


## Another worker of the same crew that nobody plays, or -1.
func free_seat(from: int) -> int:
	for step in range(1, crew_size):
		var i := from / crew_size * crew_size + (from % crew_size + step) % crew_size
		if not world.workers[i].played:
			return i
	return -1


## Whoever is not played helps somebody who is.
func _assign_mates() -> void:
	var leaders := world.workers.filter(func(w: Worker) -> bool: return w.team == team and w.played)
	var idle := world.workers.filter(func(w: Worker) -> bool: return w.team == team and not w.played)
	for i in mates.size():
		var m := mates[i]
		if not is_instance_valid(m.worker) or not m.worker.played:
			m.dismiss()
		m.following = false
		m.worker = idle[i] if i < idle.size() and not leaders.is_empty() else null
		if m.worker != null:
			m.call_over(leaders[i % leaders.size()])


## Three people, three trades, and everybody gets another one next round.
func assign_trades() -> void:
	var trades := Tuning.trades()
	for w in world.workers:
		w.set_role(trades[(w.index + round_index) % trades.size()])


## Whether corporate lends this team its laser for the coming round.
func laser_due(who: int) -> bool:
	var need := rules("laser_quota_multiple")
	return need <= 0.0 or float(_earned[who]) > need


func _next_worker() -> Worker:
	return world.workers[team * crew_size + round_index % crew_size]


func _activate(w: Worker) -> void:
	for other in world.workers:
		other.controlled = false
	active_worker = w
	w.controlled = true
	w.input = WorkerInput.new()


## The rest of the crew gathers around whoever is being played.
func _call_mate() -> void:
	if shared:
		_assign_mates()
		return
	var n := 0
	for m in mates:
		m.worker = _others()[n]
		m.worker.input = WorkerInput.new()
		m.worker.teleport(active_worker.global_position + Vector3(1.4 if n % 2 == 0 else -1.4, 0.05, 0.6 + (n / 2) * 0.9))
		m.call_over(active_worker)
		n += 1


func _others() -> Array[Worker]:
	var out: Array[Worker] = []
	for w in world.workers:
		if w.team == active_worker.team and w != active_worker:
			out.append(w)
	return out


## Sends the colleagues off duty, or calls them over.
func toggle_mate() -> void:
	if not is_working() or mate == null or mate.worker == null:
		return
	if mates.any(func(m: CrewMate) -> bool: return m.following):
		dismiss_mates()
		_say("Your colleagues are taking a break.", false, team)
	else:
		if shared:
			_assign_mates()
		else:
			for m in mates:
				m.call_over(active_worker)
		_say("Your colleagues are on the way.", false, team)


func dismiss_mates() -> void:
	for m in mates:
		m.dismiss()


## Plays the next member of the same crew. Everybody else stays where they are, along with whatever they
## have left running.
func switch_worker() -> void:
	if shared or not can_act() or crew_size < 2:
		return
	var next := world.workers[active_worker.team * crew_size + (active_worker.index + 1) % crew_size]
	dismiss_mates()
	active_worker.input = WorkerInput.new()
	_activate(next)
	var rest := _others()
	for i in mates.size():
		mates[i].worker = rest[i]
	worker_changed.emit(next)

func _refill(unlimited: bool) -> void:
	equipment = {}
	for id: String in Tuning.file("equipment")["tools"]:
		equipment[id] = -1 if unlimited else int(Tuning.equipment(id)["count"]) - int(_gone[team].get(id, 0))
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
			# Not while the inspector is still on the way down on the last crew's account.
			if not _falling():
				time_left = 0.0
		Phase.SABOTAGE:
			if ledger.is_met():
				time_left = 0.0
			else:
				_say("Your quota has not been fulfilled. Please continue.", true, team)
		Phase.EVACUATION:
			if _everyone_out():
				time_left = 0.0


## A crew is at work.
func is_working() -> bool:
	return phase in [Phase.SABOTAGE, Phase.EVACUATION, Phase.SANDBOX]


## The player at this computer is at work.
func can_act() -> bool:
	return is_working() and (not shared or active_worker != null and active_worker.team == team)


## The player at this computer may move, if only to watch from outside.
func can_walk() -> bool:
	if not shared or active_worker == null or active_worker.team == team:
		return can_act()
	return phase in [Phase.PLANNING, Phase.SABOTAGE, Phase.EVACUATION]


func _physics_process(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.OVER:
		return
	if remote:
		time_left -= delta
		return
	if shared and _is_deserted(delta):
		return
	_elapsed += delta
	time_left -= delta
	world.protests.duty = active_worker.team if phase == Phase.SANDBOX else (team if is_working() else -1)
	world.effects.unease(delta, world.building.graph.recent_strain(), Vector3(0, 3.0, 0))
	if phase != Phase.SANDBOX and phase != Phase.COLLAPSE \
			and world.duck_height_ratio() < rules("duck_loss_height_ratio"):
		_lose()
		return
	match phase:
		Phase.PLANNING:
			if time_left <= 0.0 and not (_falling() and _elapsed < rules("planning_seconds") + 10.0):
				_enter(Phase.SABOTAGE, rules("sabotage_seconds") * shift_factor)
				_call_mate()
				_say("Please proceed to the designated work area.", false, team)
		Phase.SABOTAGE:
			if time_left < 25.0 and not _warned and not ledger.is_met():
				_warned = true
				_say("Corporate has noticed your quota and is ready to assist.", true, team)
			if time_left <= 0.0:
				_enter(Phase.EVACUATION, rules("evacuation_seconds") if not _everyone_out() else 1.2)
				world.effects.bell("alarm", -9.0)
				_say("All personnel are requested to return to ground level.", true)
		Phase.EVACUATION:
			if _everyone_out():
				time_left = minf(time_left, 1.0)
			if time_left <= 0.0:
				if world.live_bombs() > 0:
					_enter(Phase.DETONATION, rules("detonation_seconds"))
				else:
					_settle()
		Phase.DETONATION:
			# The last charges were planted seconds ago. Their fuses finish the job.
			if world.live_bombs() == 0 and _elapsed > 0.5:
				_settle()
		Phase.SETTLING:
			if _settled(delta):
				if _assisted and not _collected:
					# Something may have been resting on it, so everything has to settle once more.
					_collected = true
					world.collect_company_property()
					_settle()
				else:
					_after_settling()
		Phase.ASSISTANCE:
			if time_left <= 0.0:
				assistance.run(delta)
				# Three more seconds for the last item to arrive.
				if assistance.is_done() and time_left <= -3.0:
					_say(assistance.farewell(), false)
					_settle()
				elif not assistance.is_done():
					time_left = 0.0
		Phase.RESOLUTION:
			# What still gives way after this belongs to the team that caused it until the next one starts work.
			if time_left <= 0.0:
				_earned[team] = ledger.progress() / maxf(1.0, ledger.quota)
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
		misses[team] += 1
		var line := assistance.prepare(world, misses[team], turn_index)
		_enter(Phase.ASSISTANCE, float(CorporateAssistance.data()["telegraph_seconds"]))
		world.effects.bell("alarm", -9.0)
		_say("Quota not fulfilled. " + line, true)
		return
	var strain := world.building.graph.max_strain()
	if strain > float(_closest["strain"]):
		_closest = {"strain": strain, "team": team, "round": round_index + 1}
	_enter(Phase.RESOLUTION, rules("resolution_seconds"))
	_say("%s has passed inspection. The building remains standing." % UiTheme.TEAM_NAMES[team], false)
	world.effects.bell("stamp", -2.0)


func _settle() -> void:
	_enter(Phase.SETTLING, rules("settle_limit_seconds") - _settling)


## The inspector has lost the roof and has not landed yet.
func _falling() -> bool:
	return turn_index > 0 and world.duck_is_loose() and world.building.has_major_motion()


## Settled means nothing overloaded, no pending redistribution and nothing heavy in motion.
## Small debris can never hold the match, and the time limit guarantees progress.
func _settled(delta: float) -> bool:
	var b := world.building
	var calm := b.graph.is_settled() and not b.has_major_motion()
	_quiet = _quiet + delta if calm else 0.0
	_settling += delta
	b.graph.haste = lerpf(1.0, rules("settle_haste_max"), clampf((_settling - rules("settle_haste_after")) / 12.0, 0.0, 1.0))
	if _settling >= rules("settle_limit_seconds"):
		return true
	if _elapsed < rules("settle_min_seconds") * (0.4 if _collected else 1.0):
		return false
	if _quiet >= rules("settle_quiet_seconds"):
		return true
	return not ledger.is_met() and not _assisted and _settling >= rules("settle_before_help_seconds")


func _everyone_out() -> bool:
	if shared:
		return world.workers.all(func(w: Worker) -> bool: return w.team != team or not w.played or _is_out(w))
	return _is_out(active_worker)


func _is_out(w: Worker) -> bool:
	var p := w.body_position()
	return not world.building.blueprint.footprint.grow(3.8).has_point(Vector2(p.x, p.z)) and p.y < 2.0


## A company nobody plays for any more loses the contract, unless somebody comes back in time.
func _is_deserted(delta: float) -> bool:
	if phase == Phase.COLLAPSE:
		return false
	var empty := -1
	for t in 2:
		if not world.workers.any(func(w: Worker) -> bool: return w.team == t and w.played):
			empty = t
	if empty < 0:
		_vacant = 0.0
		return false
	if _vacant == 0.0:
		_say("%s has no personnel on site. The contract will be withdrawn in %d seconds." % [UiTheme.TEAM_NAMES[empty], roundi(rules("vacant_seconds"))], true)
	_vacant += delta
	if _vacant < rules("vacant_seconds"):
		return false
	team = empty
	_finish(true)
	return true


func _lose() -> void:
	if phase == Phase.PLANNING and turn_index > 0:
		# The new crew has not touched anything yet.
		turn_index -= 1
		team = turn_index % 2
		round_index = turn_index / 2
	_enter(Phase.COLLAPSE, 6.0)
	world.effects.sfx.play("collapse", Vector3(0, 12, 0), 2.0)
	world.effects.sfx.play("squeak_final", world.duck.global_position, 0.0, 1.0, 0.0)
	_say("The contract of %s has been terminated." % UiTheme.TEAM_NAMES[team], true)


func _finish(forfeit := false) -> void:
	var tallest := world.duck.global_position.y
	var done := ledger.approved()
	_result = {
		"forfeit": forfeit,
		"loser": team, "winner": 1 - team, "rounds": round_index + 1, "turns": turn_index + 1,
		"totals": done["totals"], "components": done["components"], "furniture": done["furniture"],
		"unapproved": ledger.turn_points(), "assistance": misses,
		"biggest_turn": ledger.biggest_turn, "floors": world.floors_standing(), "storeys": world.building.blueprint.storeys,
		"duck_height": tallest, "closest": _closest,
		"seconds": (Time.get_ticks_msec() - _started_ms) / 1000,
	}
	_enter(Phase.OVER, INF)
	match_ended.emit(_result)


# --- Between computers --------------------------------------------------------------------------

## Everything the screens of the others need to know.
func state() -> Dictionary:
	return {"phase": phase, "team": team, "round": round_index, "turn": turn_index, "equipment": equipment.duplicate(),
			"quota": ledger.quota, "hard": ledger.structural_points, "loose": ledger.loose_points, "reduced": _reduced,
			"misses": misses.duplicate(), "kinds": Array(assistance.kinds), "result": _result,
			"fuse": world.bomb_center().snappedf(0.5) if phase == Phase.DETONATION and world.live_bombs() > 0 else null}


## The same on the other side. `all`: this computer has only just come in.
func hear(d: Dictionary, left: float, all: bool) -> void:
	var was := phase
	phase = d["phase"]
	team = d["team"]
	round_index = d["round"]
	turn_index = d["turn"]
	ledger.quota = d["quota"]
	ledger.structural_points = d["hard"]
	ledger.loose_points = d["loose"]
	misses.assign(d["misses"])
	fuse = d["fuse"]
	assistance.kinds.assign(d["kinds"])
	if all or phase != was or absf(left - time_left) > 0.4:
		time_left = left
	if equipment != d["equipment"]:
		equipment = d["equipment"]
		equipment_changed.emit(equipment)
	if all and phase != Phase.IDLE:
		turn_started.emit(team, round_index, ledger.quota, d["reduced"])
		phase_changed.emit(phase)
		progress_changed.emit(ledger.progress(), ledger.quota, "", 0)
		if phase == Phase.OVER:
			match_ended.emit(d["result"])


func hear_event(what: String, a: Array) -> void:
	match what:
		"phase":
			phase = a[0]
			phase_changed.emit(phase)
		"turn":
			turn_started.emit(a[0], a[1], a[2], a[3])
		"progress":
			progress_changed.emit(a[0], a[1], a[2], a[3])
		"met":
			quota_met.emit()
		"said":
			if int(a[2]) < 0 or active_worker == null or active_worker.team == a[2]:
				announced.emit(a[0], a[1])
		"over":
			match_ended.emit(a[0])


# --- Scoring and equipment ----------------------------------------------------------------------

func _on_component_lost(label: String, value: int, structural: bool, _at: Vector3, _kind: String) -> void:
	if phase == Phase.OVER or value <= 0:
		return
	if phase == Phase.PLANNING and turn_index > 0:
		ledger.record_late(1 - team, value, structural)
		return
	ledger.record(team, value, structural)
	progress_changed.emit(ledger.progress(), ledger.quota, label, value)
	if phase != Phase.SANDBOX and not _met_announced and ledger.is_met():
		_met_announced = true
		quota_met.emit()
		_applaud(team)


func _applaud(who: int) -> void:
	for w in world.workers:
		if w.team == who and not _is_played(w):
			w.cheer = 2.4


func _is_played(w: Worker) -> bool:
	return w.played or w.controlled


func _allow_tool(w: Worker, id: String) -> bool:
	if not is_working() or w.team != team:
		return false
	# A motor that somebody left running, or a seat somebody still sits in, does not ask for a player.
	var machine := Tuning.is_machine(id)
	if not _is_played(w) and w.engine != id and not machine:
		return false
	if not (Tuning.may_drive(w.role) if machine else w.has_tool(id)):
		return false
	var left: int = equipment.get(id, 0)
	if left == 0:
		return false
	# Spend on the next frame's confirmation: the world reports success through tool_used.
	if left > 0 and not _paying.has(w):
		_paying[w] = true
		w.tool_used.connect(_spend.bind(w))
	return true


func _spend(id: String, w: Worker) -> void:
	if int(equipment.get(id, 0)) <= 0:
		return
	if Tuning.equipment(id).has("per_second") and w.engine != id and not _is_played(w):
		return  # Idling with nobody at the controls.
	equipment[id] = int(equipment[id]) - 1
	if Tuning.equipment(id).has("per_match"):
		_gone[w.team][id] = int(_gone[w.team].get(id, 0)) + 1
	equipment_changed.emit(equipment)
class_name Protester
extends Worker
## Somebody who lives here, or says so. They have the same body and the same bad luck as everybody else, but nobody at
## the controls: think() presses the keys. They push people out of windows and down stairs, stand in doorways and nail
## them shut, walk off with tools, and drive away in whatever has a seat. Knocking one over ends all of that at once.

enum Job { PICKET, SHOVE, BLOCK, STEAL, FLEE, HIJACK }

const JOBS := {"picket": Job.PICKET, "shove": Job.SHOVE, "block": Job.BLOCK, "steal": Job.STEAL, "hijack": Job.HIJACK}
## From the parking spaces to the street.
const ROAD := [Vector3(1.5, 0, 18.0), Vector3(1.5, 0, 25.0)]

var protests: Protests
var level: int = 0
var job: Job = Job.PICKET
var whom: Worker
## The doorway they are in, of Protests._posts.
var post: Dictionary = {}
## A tool that is not theirs, and whose it is.
var loot: String = ""
var loot_from: Worker

var _job_left: float = 0.0
var _goal := Vector3.INF
var _path := PackedVector3Array()
var _step: int = 0
## Where the path leads.
var _path_to := Vector3.INF
var _look_again: float = 0.0
var _still: float = 0.0
var _last_at := Vector3.ZERO
var _rest: float = 0.0
## Counts down while they draw back for a push.
var _wind: float = 0.0
var _busy: float = 0.0
var _loot_left: float = 0.0
var _stood: float = 0.0
var _car: Vehicle
var _leg: int = 0
var _back_up: float = 0.0
var _onward: float = 0.0
var _side: float = 1.0
var _grace: Dictionary = {}
## How much longer they wait for a chance to do it properly.
var _patience: float = 2.0
var _sign: Node3D
var _d: Dictionary


func _ready() -> void:
	team = 2
	called = "A PROTESTER"
	pockets.clear()
	use_tool = func(_w: Worker, _id: String) -> bool: return true
	_d = protests.data
	super()
	collision_layer = Layers.WORKER | Layers.PICKET
	for n in visual.find_children("*", "Label3D", true, false):
		n.queue_free()  # They have no number.
	_make_sign()
	knocked_down.connect(func(_at: Vector3) -> void: _lose_it())


func tools() -> Array:
	return []


func has_tool(_id: String) -> bool:
	return false


func drives() -> bool:
	return true


func held_tool() -> String:
	return shown_tool if remote else loot


## Everybody goes home, and has forgotten about it in the morning.
func start_over() -> void:
	_give_back(false)
	input = WorkerInput.new()
	job = Job.PICKET
	_job_left = randf_range(2.0, 5.0)
	whom = null
	post = {}
	_car = null
	_wind = 0.0
	_busy = 0.0
	_rest = 0.0
	_grace.clear()
	_goal = Vector3.INF
	_path_to = Vector3.INF
	gesture = Gesture.SIGN
	var at := protests.home(level, index)
	var m := protests.map_of(level)
	teleport(m.spot(at) + Vector3(0, 0.05, 0) if m != null else at)
	facing = Vector3.BACK


func _physics_process(delta: float) -> void:
	think(delta)
	super(delta)
	# Whoever lies about is not in anybody's way.
	if _slips == 0:
		collision_layer = _own_layer()


func _own_layer() -> int:
	return Layers.WORKER | (Layers.PICKET if state == State.NORMAL else 0)


func _process(_delta: float) -> void:
	_hold_sign()


# --- Making up their mind -----------------------------------------------------------------------

func think(delta: float) -> void:
	_patience = minf(2.0, _patience + delta * 0.25)
	_rest = maxf(0.0, _rest - delta)
	for w: Worker in _grace.keys():
		_grace[w] -= delta
		if _grace[w] <= 0.0:
			_grace.erase(w)
	if loot != "":
		_loot_left -= delta
		if _loot_left <= 0.0 or protests.duty < 0 or not is_instance_valid(loot_from) or not loot in loot_from.mislaid:
			_give_back(true)
	if state == State.OPERATING:
		_drive(delta)
		return
	input.move = Vector3.ZERO
	input.run = false
	if state != State.NORMAL:
		_wind = 0.0
		return
	if _wind > 0.0:
		_draw_back(delta)
		return
	gesture = Gesture.SIGN
	if protests.duty < 0:
		post = {}
		_car = null
		return
	_job_left -= delta
	if _job_left <= 0.0:
		_next_idea()
	var close := _somebody_in_reach()
	if close != null and job != Job.FLEE:
		_wind_up(close)
		return
	match job:
		Job.PICKET:
			_picket()
		Job.SHOVE:
			_hunt()
		Job.BLOCK:
			_block(delta)
		Job.STEAL:
			_steal(delta)
		Job.FLEE:
			_flee()
		Job.HIJACK:
			_hijack(delta)
	_walk_on(delta)


func take_up(what: Job, seconds: float) -> void:
	job = what
	_job_left = seconds
	_goal = Vector3.INF
	_busy = 0.0
	_stood = 0.0
	post = {}
	_car = null


func _next_idea() -> void:
	whom = protests.victim_for(self)
	var chances := {}
	for id: String in JOBS:
		chances[id] = float(_d["jobs"][id][0])
	if whom == null:
		chances.erase("shove")
		chances.erase("steal")
	elif whom.held_tool() == "" or whom.state != State.NORMAL:
		chances.erase("steal")
	if protests.no_theft > 0.0:
		chances.erase("steal")
	if protests.no_hijack > 0.0 or level != 0 or protests.car_for(self) == null:
		chances.erase("hijack")
	# One after the other: two of them with the same idea are half as much trouble.
	for o in protests.people:
		if o != self and o.job in [Job.STEAL, Job.FLEE]:
			chances.erase("steal")
		elif o != self and o.job == Job.HIJACK:
			chances.erase("hijack")
	var sum := 0.0
	for id: String in chances:
		sum += chances[id]
	var at := randf() * sum
	for id: String in chances:
		at -= chances[id]
		if at <= 0.0:
			take_up(JOBS[id], float(_d["jobs"][id][1]) * randf_range(0.8, 1.2))
			return
	take_up(Job.PICKET, 3.0)


# --- Pushing ------------------------------------------------------------------------------------

func _may_push(w: Worker) -> bool:
	return is_instance_valid(w) and w.team == protests.duty and not w.visitor and w.steady() and not _grace.has(w) and not is_instance_valid(w.held_by)


func _somebody_in_reach() -> Worker:
	if _rest > 0.0:
		return null
	for w in protests.world.workers:
		if _may_push(w) and absf(w.global_position.y - global_position.y) < 1.3 \
				and Vector2(w.global_position.x - global_position.x, w.global_position.z - global_position.z).length() < 1.25 \
				and (job != Job.STEAL or w != whom):
			if _patience > 0.0 and job == Job.SHOVE and window_for(w).is_empty() and not window_for(w, false).is_empty():
				_patience -= get_physics_process_delta_time()  # Round to the other side of them first.
				whom = w
				continue
			_patience = 2.0
			return w
	return null


## One can see it coming, just.
func _wind_up(w: Worker) -> void:
	whom = w
	_wind = float(_d["wind_up"])
	gesture = Gesture.WIND
	protests.world.effects.sfx.play("squeak", chest(), -10.0, 0.7, 0.2)


func _draw_back(delta: float) -> void:
	_wind -= delta
	if not is_instance_valid(whom):
		_wind = 0.0
		return
	var to := whom.global_position - global_position
	to.y = 0.0
	if to.length() > 0.05:
		facing = to.normalized()
	if to.length() > 0.9:
		input.move = to.normalized() * 0.7
	if _wind > 0.0:
		return
	gesture = Gesture.SHOVE
	_rest = float(_d["rest"])
	if to.length() < float(_d["reach"]) and _may_push(whom):
		push(whom)
	else:
		# With all that weight and nobody there to stop it.
		shove(facing * 5.5, 0.5)
		protests.world.effects.sfx.play("swing", chest(), -8.0, 1.0)


## Out of the window if there is one, else down the stairs or over the edge, else just out of the way.
func push(w: Worker) -> void:
	_grace[w] = float(_d["grace"])
	for o in protests.people:
		o._grace[w] = float(_d["grace"])
	var fx := protests.world.effects
	fx.sfx.play("thud", w.chest(), -2.0, 1.3)
	fx.puff(w.chest(), 5, 0.5, 0.4)
	var out := window_for(w)
	if not out.is_empty():
		var glass: int = out["id"]
		building.damage_member(glass, 1000.0, out["at"], out["out"] * 4.0)
		w.knock(out["velocity"], 2.2, out["flight"] + 0.15)
		protests.acted.emit("window", self, w)
		return
	var down := drop_for(w)
	if down != Vector3.ZERO:
		w.knock(down * float(_d["stairs"]) + Vector3.UP * 3.0, 1.9)
		protests.acted.emit("stairs", self, w)
		return
	var dir := (w.global_position - global_position).slide(Vector3.UP).normalized()
	if dir == Vector3.ZERO:
		dir = facing
	if randf() < float(_d["down"]):
		w.knock(dir * float(_d["push"]) * 0.8 + Vector3.UP * 3.5, 1.1)
	else:
		w.shove(dir * float(_d["push"]), 0.55)
	protests.acted.emit("shove", self, w)


## A window close enough for `w`, and what it takes to get them through the middle of it: {"id", "at", "out", "velocity", "flight": seconds}
func window_for(w: Worker, from_here := true) -> Dictionary:
	var from := w.global_position + Vector3(0, 0.75, 0)
	var best := {}
	var near := float(_d["window"])
	for m in building.graph.members:
		if m.kind != "window" or m.host_id < 0 or not building.graph.members[m.host_id].is_intact():
			continue
		var to := m.rest.origin - from
		if absf(m.rest.origin.y - w.global_position.y - 2.8) > 1.0:
			continue
		var out := m.rest.basis.z
		var ahead := to.dot(out)
		var aside := (to - out * ahead).slide(Vector3.UP).length()
		if ahead < 0.35 or ahead > near or aside > ahead * 0.8 + 0.7:
			continue
		# Not towards themselves.
		if from_here and (w.global_position - global_position).normalized().dot(to.slide(Vector3.UP).normalized()) < -0.5:
			continue
		near = ahead
		best = {"id": m.id, "at": m.rest.origin, "out": out}
	if best.is_empty():
		return {}
	var flat := ((best["at"] as Vector3) + (best["out"] as Vector3) * 0.4 - from).slide(Vector3.UP)
	var t := clampf(flat.length() / 9.5, 0.22, 0.6)
	var up := ((best["at"] as Vector3).y + 0.15 - from.y + 4.9 * t * t) / t
	best["flight"] = t
	best["velocity"] = flat / t + Vector3.UP * up - w.velocity * 0.5
	return best


## Which way is down from where `w` stands: the stairs, or the edge of what is left of the floor.
func drop_for(w: Worker) -> Vector3:
	var space := get_world_3d().direct_space_state
	var best := Vector3.ZERO
	var most := 0.45
	for i in 8:
		var dir := Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0))
		if dir.dot((w.global_position - global_position).slide(Vector3.UP).normalized()) < -0.8:
			continue
		var from := w.global_position + Vector3(0, 0.9, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 1.3, Layers.SOLID)
		if not space.intersect_ray(q).is_empty():
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + dir * 1.3, from + dir * 1.3 - Vector3(0, 8, 0), Layers.SOLID))
		var deep := 8.0 if hit.is_empty() else w.global_position.y - (hit["position"] as Vector3).y
		if deep > most:
			most = deep
			best = dir
	return best


func _hunt() -> void:
	if not is_instance_valid(whom) or not protests.on_floor(whom, level):
		_job_left = 0.0
		return
	# On the far side of them, seen from the window.
	var at := whom.global_position
	var out := window_for(whom, false)
	if not out.is_empty():
		at -= (out["out"] as Vector3) * 0.8
	_goal = at
	input.run = _gap(whom) > 3.0


func _gap(w: Node3D) -> float:
	return Vector2(w.global_position.x - global_position.x, w.global_position.z - global_position.z).length()


## Somebody has run into them.
func barged(by: Worker, going: Vector3) -> void:
	if gesture == Gesture.BLOCK:
		# Braced. It costs both of them their footing.
		by.shove(going * -0.7, 0.35)
		shove(going * 0.5, 0.9)
		gesture = Gesture.SIGN
		_rest = 1.2
		protests.world.effects.sfx.play("thud", chest(), -3.0, 1.1)
		return
	knock(going * 0.8 + Vector3.UP * 3.5, 1.4)
	by.velocity *= 0.5


# --- In the way ---------------------------------------------------------------------------------

func _picket() -> void:
	if _goal == Vector3.INF or global_position.distance_to(_goal) < 0.8 and randf() < 0.01:
		var r := building.blueprint.footprint.grow(-2.0)
		_goal = Vector3(randf_range(r.position.x, r.end.x), level * building.blueprint.height, randf_range(r.position.y, r.end.y))


func _block(delta: float) -> void:
	if post.is_empty():
		post = protests.post_for(self, whom if is_instance_valid(whom) else null)
		if post.is_empty():
			_job_left = 0.0
			return
	var at: Vector3 = post["at"]
	var wall: int = post["wall"]
	if wall >= 0 and not building.graph.members[wall].is_intact():
		_job_left = 0.0
		return
	_goal = at
	if global_position.distance_to(at) > 0.9:
		input.run = global_position.distance_to(at) > 5.0
		_stood = 0.0
		return
	_goal = Vector3.INF
	var out: Vector3 = post["out"]
	var other := whom if is_instance_valid(whom) else null
	var to := (other.global_position - global_position).slide(Vector3.UP) if other != null else Vector3.BACK
	facing = (out * signf(to.dot(out) + 0.001) if out != Vector3.ZERO else to).normalized()
	_stood += delta
	gesture = Gesture.BLOCK
	if wall < 0 or not protests.may_nail() or _stood < float(_d["stand"]) or (other != null and _gap(other) < 2.5):
		return
	gesture = Gesture.HAMMER
	_busy += delta
	if fmod(_busy, 0.36) < delta:
		protests.world.effects.sfx.play("hit_wood", chest(), -5.0, randf_range(1.0, 1.25), 0.1)
	if _busy > float(_d["nail"]):
		# On the inside of it, naturally.
		var in_ := global_position - facing * 1.0
		var free := protests.map_of(level).spot(in_)
		if Vector2(free.x - at.x, free.z - at.z).length() > 0.7:
			global_position = Vector3(free.x, global_position.y, free.z)
		protests.nail_up(post)
		protests.acted.emit("block", self, other)
		_job_left = 0.0


# --- Borrowing ----------------------------------------------------------------------------------

func _steal(delta: float) -> void:
	if not is_instance_valid(whom) or not protests.on_floor(whom, level) or whom.held_tool() == "" or whom.state != State.NORMAL:
		_job_left = 0.0
		return
	_goal = whom.global_position
	input.run = true
	if _gap(whom) > 1.15 or absf(whom.global_position.y - global_position.y) > 1.2:
		_busy = 0.0
		return
	gesture = Gesture.SHOVE
	_busy += delta
	if _busy > 0.25:
		take(whom, whom.held_tool())


func take(w: Worker, id: String) -> void:
	w.mislay(id)
	loot = id
	loot_from = w
	_loot_left = float(_d["keep"])
	protests.no_theft = float(_d["steal_again"])
	protests.world.effects.sfx.play("swing", chest(), 0.0, 1.4)
	protests.world.effects.sfx.play("squeak", chest(), -4.0, 0.8)
	take_up(Job.FLEE, _loot_left)
	protests.acted.emit("steal", self, w)


func _give_back(told: bool) -> void:
	if loot == "":
		return
	if is_instance_valid(loot_from) and loot in loot_from.mislaid:
		loot_from.get_back(loot)
		if told:
			protests.world.effects.sfx.play("ding", loot_from.chest(), -6.0, 1.3)
			protests.acted.emit("return", self, loot_from)
	loot = ""
	loot_from = null
	if job == Job.FLEE:
		_job_left = 0.0


## Off their feet, out of their hands.
func _lose_it() -> void:
	_give_back(true)
	_wind = 0.0
	_rest = 2.5
	_job_left = minf(_job_left, 1.0)
	gesture = Gesture.NONE


func _flee() -> void:
	input.run = true
	if not is_instance_valid(loot_from):
		return
	var from := loot_from.body_position()
	if _goal != Vector3.INF and global_position.distance_to(_goal) > 1.2 and _goal.distance_to(from) > 5.0:
		return
	var best := -INF
	for i in 10:
		var r := building.blueprint.footprint.grow(4.0 if level == 0 else -1.0)
		var p := Vector3(randf_range(r.position.x, r.end.x), global_position.y, randf_range(r.position.y, r.end.y))
		# Far from them, and not past them.
		var past := Geometry3D.get_closest_point_to_segment(from, global_position, p).distance_to(from)
		var score := minf(p.distance_to(from), 14.0) + minf(past, 4.0) * 2.5
		if score > best:
			best = score
			_goal = p


# --- Other people's vehicles --------------------------------------------------------------------

func _hijack(delta: float) -> void:
	if not is_instance_valid(_car) or _car.is_busy() and (_car.pilot is Protester or absf(_car.speed()) > 4.0):
		_car = protests.car_for(self)
		if _car == null:
			_job_left = 0.0
			return
	_goal = _car.global_position + _car.global_basis.x * 1.7 * signf(_car.global_basis.x.dot(global_position - _car.global_position) + 0.001)
	_goal.y = 0.0
	input.run = true
	if not _car.in_reach(self) or _gap(_car) > 2.4:
		_busy = 0.0
		return
	if _car.is_busy():
		gesture = Gesture.SHOVE
		_busy += delta
		if _busy < float(_d["pull_out"]):
			return
		var out := _car.pilot
		out.knock((global_position - _car.global_position).slide(Vector3.UP).normalized() * 5.0 + Vector3.UP * 4.5, 1.6)
		_grace[out] = float(_d["grace"])
		protests.acted.emit("eject", self, out)
	if _car.board(self):
		protests.world.effects.sfx.play("engine", global_position, -2.0, 0.8)
		protests.no_hijack = float(_d["hijack_again"])
		_job_left = float(_d["drive"])
		_leg = 0
		_back_up = 0.0
		_onward = 0.0
		_still = 0.0
		_side = -1.0 if randf() < 0.5 else 1.0
		protests.acted.emit("hijack", self, null)
	else:
		_job_left = 0.0


## Out of the parking space in as many goes as it takes, through the gate, and off down the road.
func _drive(delta: float) -> void:
	var v := machine as Vehicle
	input.move = Vector3.ZERO
	_job_left -= delta
	gesture = Gesture.NONE
	if v == null or protests.duty < 0 or _job_left <= 0.0:
		_get_out()
		return
	var at := v.global_position
	while _leg < 2 and (at.z > ROAD[_leg].z - 2.0 and absf(at.x) < 4.0 or at.z > 22.5):
		_leg += 1
	if _leg == 2 and at.x * _side > 7.0:
		_leg = 3
	# (Past the vans, which are parked on this side of the street.)
	var to: Vector3 = (ROAD[_leg] if _leg < 2 else Vector3(_side * (9.0 if _leg == 2 else 35.0), 0, 30.5)) - at
	to.y = 0.0
	if _leg == 3 and at.x * _side > 28.0:
		# Parked, and not left to roll.
		input.run = false
		input.drive = Vector2(0, -1.0 if v.speed() > 2.0 else 0.0)
		if absf(v.speed()) < 1.0:
			_get_out()
		return
	var angle := v.heading().signed_angle_to(to.normalized(), Vector3.UP)
	_onward -= delta
	_back_up -= delta
	if _back_up <= 0.0 and _onward <= 0.0 and absf(angle) > 1.2:
		_back_up = 1.1
		_onward = 2.6
	if _back_up > 0.0:
		input.drive = Vector2(signf(angle), -1.0)
	else:
		input.drive = Vector2(-clampf(angle * 1.6, -1.0, 1.0), 1.0 if absf(angle) < 0.8 else 0.5)
	input.run = _leg == 3 and absf(angle) < 0.3
	_still = _still + delta if absf(v.speed()) < 0.5 else 0.0
	if _still > 0.9:
		# Whatever that is, it is not going to move.
		_still = 0.0
		_back_up = 1.1 if _back_up <= 0.0 else 0.0
		_onward = 2.2

func _get_out() -> void:
	input.drive = Vector2.ZERO
	input.run = false
	stop_operating()
	_car = null
	_rest = 1.0
	take_up(Job.PICKET, 5.0)


# --- Getting there ------------------------------------------------------------------------------

func _walk_on(delta: float) -> void:
	if _goal == Vector3.INF:
		return
	var map := protests.map_of(level)
	if map == null:
		return
	_look_again -= delta
	# (Somewhere else altogether: not another step on the old one.)
	if _look_again <= 0.0 or _path_to.distance_squared_to(_goal) > 2.25:
		_look_again = 0.4 + randf() * 0.15
		_path_to = _goal
		_path = map.path(global_position, _goal)
		_step = 0
	while _step < _path.size() and Vector2(_path[_step].x - global_position.x, _path[_step].z - global_position.z).length() < 0.45:
		_step += 1
	# The last bit straight on: the map only knows every half metre.
	var next := _path[_step] if _step < _path.size() else _goal
	var to := (next - global_position).slide(Vector3.UP)
	if to.length() < 0.15 or _step >= _path.size() and to.length() > 2.0:
		# As far as one gets.
		if job == Job.PICKET or job == Job.FLEE:
			_goal = Vector3.INF
		return
	input.move = to.normalized() * clampf(to.length() * 3.0, 0.4, 1.0)
	if input.run and job != Job.FLEE:
		input.move *= 0.88
	_still += delta
	if _still > 0.6:
		input.jump = global_position.distance_to(_last_at) < 0.3
		_still = 0.0
		_last_at = global_position


# --- The sign -----------------------------------------------------------------------------------

func _make_sign() -> void:
	var words: Array = _d["slogans"]
	_sign = Node3D.new()
	var kit := MeshKit.new()
	kit.cylinder(0.022, 1.7, Vector3(0, 0.5, 0), Color("c79a5e"), MeshKit.Pattern.GRAIN, 8)
	kit.box(Vector3(1.2, 0.68, 0.035), Vector3(0, 1.45, 0), Color("fff6e2"), 0, 0.02)
	kit.box(Vector3(1.27, 0.75, 0.02), Vector3(0, 1.45, 0), UiTheme.TEAM_COLORS[2], 0, 0.01)
	var board := MeshInstance3D.new()
	board.mesh = kit.commit(WorkerVisual.toy_material(2))
	_sign.add_child(board)
	for side in [0.0, PI]:
		var text := Label3D.new()
		text.text = _in_two(words[index % words.size()])
		text.font = UiTheme.display_font()
		text.font_size = 78
		text.pixel_size = 0.0031
		text.line_spacing = -14.0
		text.outline_size = 0
		text.modulate = WorkerVisual.INK
		text.basis = Basis(Vector3.UP, side)
		text.position = Vector3(0, 1.45, 0.02 if side == 0.0 else -0.02)
		_sign.add_child(text)
	visual.add_child(_sign)
	_sign.top_level = true


static func _in_two(words: String) -> String:
	var parts := words.split(" ")
	return "%s\n%s" % [" ".join(parts.slice(0, parts.size() / 2)), " ".join(parts.slice(parts.size() / 2))]


func _hold_sign() -> void:
	if _sign == null:
		return
	_sign.visible = held_tool() == "" and state != State.OPERATING and visible
	if not _sign.visible:
		return
	var hand := (visual.nodes["hand_1"] as Node3D).global_transform
	if state == State.TUMBLING:
		_sign.global_transform = hand.orthonormalized()
		return
	var lean := 0.0
	match gesture:
		Gesture.WIND:
			lean = -0.5
		Gesture.SHOVE:
			lean = 0.7
	# Held so that it can be read, which is what it is for.
	var way := facing
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		way = (facing * 0.35 + (camera.global_basis.z * Vector3(1, 0, 1)).normalized()).normalized()
	var turn := Basis(Vector3.UP, atan2(way.x, way.z)) * Basis(Vector3.RIGHT, lean) * Basis(Vector3.BACK, sin(Time.get_ticks_msec() * 0.006 + index * 2.0) * 0.12)
	_sign.global_transform = Transform3D(turn, hand.origin)
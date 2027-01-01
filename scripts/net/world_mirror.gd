class_name WorldMirror
extends Node
## Every computer but the host: shows the world as the host has it. The building, the furniture and the crews are all
## here, but nothing in them falls or breaks by itself. WorldSender says what has happened, and this does the same to
## the copy.
##
## Everything is shown a tenth of a second late, so that there is always a next place to move towards. Only the
## player's own worker walks at once. Where the host disagrees, the difference is made up on the way.

## Milliseconds between the newest message and what is on the screen: at least, and at most on a bad connection.
const LEAST := 80.0
const MOST := 280.0
## Whatever has not been mentioned for this long (ms) was at rest until just before the next message.
const PAUSE := 380.0
## Metres between what this computer thought and what the host says: less is not worth correcting, more is put right
## at once.
const CLOSE := 0.05
const LOST := 1.6
const DOLL := ["torso", "hips", "head", "upper_0", "fore_0", "thigh_0", "shin_0", "upper_1", "fore_1", "thigh_1", "shin_1"]

var world: GameWorld
var game: MatchController
var net: NetSession
## The worker played at this computer, and the keyboard that steers it.
var mine: Worker
## False until the host has said how things stand.
var ready_: bool = false
## Number -> loose body.
var loose: Dictionary = {}
## For the curious and for tests: how far off the guesses were, and how late everything is shown (ms).
var off: float = 0.0
var late: float = LEAST

var _codec := LookCodec.new()
var _input := InputCodec.new()
var _tick: int = 0
var _machines: Array = []
var _things: Dictionary = {}
var _parts: Dictionary = {}
## Component -> its picture, once it no longer stands.
var _meshes: Dictionary = {}
var _tracks: Dictionary = {}
var _moving: Dictionary = {}
var _machine_tracks: Dictionary = {}
var _people: Array = []
var _waiting: Array = []
var _play: float = 0.0
var _newest: float = 0.0
var _seen: int = 0
var _wobble: float = 0.0
var _gap_was: float = 0.0
## Tick -> where the player's worker stood after it.
var _steps: Dictionary = {}
var _error := Vector3.ZERO
## How far the player's worker is drawn from where the host has it, on the way there.
var _shift := Vector3.ZERO
var _walking: bool = false
var _was: int = 0


func setup(w: GameWorld, g: MatchController, n: NetSession) -> void:
	world = w
	game = g
	net = n
	process_physics_priority = 50
	var mark := WorldSender.mark_of(w)
	w.puppet = true
	WorldSender.number(w.building)
	for b in w.building.loose:
		loose[b.net_id] = b
		b.become_puppet()
	w.building.set_physics_process(false)
	for p: Node in [w.arsenal, w.routes, w.slicks]:
		p.set_physics_process(false)
	_machines = WorldSender.machines_of(w)
	for m: Node in _machines:
		m.become_puppet()
	for v in w.everybody:
		v.remote = true
		v.set_physics_process(false)
	net.full_received.connect(_on_full)
	net.tick_received.connect(func(d: Dictionary) -> void:
		if ready_:
			_waiting.append(d))
	net.snap_received.connect(_on_snap)
	net.say_loaded(mark)


func play(w: Worker) -> void:
	if mine == w:
		return
	if is_instance_valid(mine) and is_instance_valid(mine.carried):
		mine.remove_collision_exception_with(mine.carried)
	mine = w
	_walking = false
	_shift = Vector3.ZERO


# --- Taking delivery ----------------------------------------------------------------------------

func _on_full(d: Dictionary) -> void:
	_waiting.clear()
	_newest = d["t"]
	_play = _newest - late
	_seen = Time.get_ticks_msec()
	var there := {}
	var b := Wire.reader(d["places"])
	while Wire.left(b) >= 13:
		var id := WorldSender.get_number(b)
		var at := Transform3D(Basis(Wire.get_turn_after_place(b)), Wire.last_place)
		there[id] = true
		if loose.has(id):
			(loose[id] as LooseBody).global_transform = at
	for id: int in loose.keys():
		if not there.has(id):
			_remove(id)
	_apply(d, true)
	ready_ = true


func _on_snap(bytes: PackedByteArray) -> void:
	if not ready_ or bytes.size() < 6:
		return
	var b := Wire.reader(bytes)
	var kind := b.get_u8()
	var t := float(b.get_u32())
	if kind == 1:
		while Wire.left(b) >= 13:
			var id := WorldSender.get_number(b)
			var turn := Wire.get_turn_after_place(b)
			if not _tracks.has(id):
				_tracks[id] = []
			(_tracks[id] as Array).append([t, Wire.last_place, turn])
			_moving[id] = true
		return
	if kind == 2:
		_note_machines(t, bytes.slice(b.get_position()))
		return
	if t <= _newest and not _people.is_empty():
		return
	_keep_time(t)
	var s := {"sway": Vector2(Wire.get_small(b, 0.4), Wire.get_small(b, 0.4)), "worry": Wire.get_share(b), "workers": []}
	for i in b.get_u8():
		s["workers"].append(_read_worker(b))
	_people.append([t, s])
	if Wire.left(b) > 0:
		_note_machines(t, bytes.slice(b.get_position()))
	_check(s)


func _note_machines(t: float, bytes: PackedByteArray) -> void:
	var said: Variant = bytes_to_var(bytes)
	if not said is Array:
		return
	for e: Array in said:
		var track: Array = _machine_tracks.get_or_add(e[0], [])
		if track.is_empty() or t > float(track[-1][0]):
			track.append([t, e[1]])


## The host's clock, as far as it can be told from here. The more unevenly messages come in, the later they are shown.
func _keep_time(t: float) -> void:
	var now := Time.get_ticks_msec()
	var gap := now - t
	_wobble = maxf(absf(gap - _gap_was) if _newest > 0.0 else 0.0, _wobble * 0.985)
	_gap_was = gap
	_newest = t
	late = lerpf(late, clampf(LEAST + _wobble * 1.5, LEAST, MOST), 0.05)


func _read_worker(b: StreamPeerBuffer) -> Dictionary:
	var s := {"state": b.get_u8()}
	var flags := b.get_u8()
	s["floor"] = bool(flags & 1)
	s["engine"] = bool(flags >> 3 & 1)
	s["gesture"] = flags >> 4 & 7
	s["tick"] = b.get_u32()
	s["place"] = Wire.get_place(b)
	s["velocity"] = Wire.get_vec(b, 24.0)
	s["yaw"] = Wire.get_small(b, PI)
	s["move"] = Vector3(Wire.get_small(b, 1.0), 0, Wire.get_small(b, 1.0))
	s["fear"] = Wire.get_share(b)
	s["cheer"] = Wire.get_share(b) * 2.5
	s["heat"] = Wire.get_share(b)
	s["clicks"] = b.get_u8()
	s["charge"] = b.get_u8()
	s["hoist"] = Wire.get_share(b)
	s["rise"] = Wire.get_share(b)
	s["tool"] = InputCodec.tool_name(b.get_u8())
	s["way"] = Wire.get_vec(b, 1.0)
	s["carried"] = WorldSender.get_number(b)
	s["helping"] = WorldSender.get_number(b)
	s["held"] = b.get_u8() - 1
	s["machine"] = b.get_u8() - 1
	s["lift"] = b.get_u8() - 1
	s["hat"] = bool(flags >> 2 & 1)
	if flags >> 1 & 1:
		var parts: Array = []
		for i in DOLL.size() + int(s["hat"]):
			var turn := Wire.get_turn_after_place(b)
			parts.append([Wire.last_place, turn])
		s["doll"] = parts
	return s


# --- Sixty times a second -----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not ready_:
		return
	var now := Time.get_ticks_msec()
	var goal := _newest - late + minf(now - _seen_at(), 150.0)
	# By the clock on the wall: a computer that cannot keep up must not fall behind as well.
	_play += minf(now - _was, 500.0)
	_was = now
	# A little faster or slower until it fits, unless it has got completely out of step.
	_play = goal if absf(goal - _play) > 600.0 else _play + clampf((goal - _play) * 0.06, -4.0, 6.0)
	while not _waiting.is_empty() and float(_waiting[0]["t"]) <= _play:
		_apply(_waiting.pop_front(), false)
	_move_bodies()
	_move_machines()
	_move_people(delta)
	world.building._animate_deflection(delta)
	_step_mine(delta)
	for w in world.everybody:
		w.visual.animate(w, delta)


## When the newest message came in, by this computer's clock.
func _seen_at() -> float:
	return _newest + _gap_was


## The two samples around `now` and how far it is from the one to the other: [older, newer, share].
static func between(track: Array, now: float) -> Array:
	while track.size() > 1 and float(track[1][0]) <= now:
		track.pop_front()
	var a: Array = track[0]
	if track.size() == 1 or float(a[0]) >= now:
		return [a, a, 0.0]
	var b: Array = track[1]
	var from := float(a[0]) if float(b[0]) - float(a[0]) < PAUSE else float(b[0]) - 60.0
	return [a, b, clampf((now - from) / maxf(1.0, float(b[0]) - from), 0.0, 1.0)]


func _move_bodies() -> void:
	for id: int in _moving.keys():
		var track: Array = _tracks[id]
		var body: LooseBody = loose.get(id)
		if body == null:
			# Not here yet, or gone already.
			if float(track[-1][0]) < _play - 3000.0:
				_moving.erase(id)
				_tracks.erase(id)
			continue
		var m := between(track, _play)
		var a: Array = m[0]
		var b: Array = m[1]
		var f: float = m[2]
		body.global_transform = Transform3D(Basis((a[2] as Quaternion).slerp(b[2], f)), (a[1] as Vector3).lerp(b[1], f))
		if a != b:
			body.previous_velocity = ((b[1] as Vector3) - (a[1] as Vector3)) / clampf((float(b[0]) - float(a[0])) * 0.001, 0.02, 0.4)
		elif track.size() == 1:
			body.previous_velocity = Vector3.ZERO
			_moving.erase(id)


func _move_machines() -> void:
	for i: int in _machine_tracks:
		var m := between(_machine_tracks[i], _play)
		var state := _blend(m[0][1], m[1][1], m[2])
		if _machines[i] is Elevator:
			(_machines[i] as Elevator).net_apply(state, mine if _walking else null)
		else:
			_machines[i].net_apply(state)


static func _blend(a: Array, b: Array, f: float) -> Array:
	if f <= 0.0 or a.size() != b.size():
		return a
	var out := a.duplicate()
	for i in a.size():
		if a[i] is float:
			out[i] = lerpf(a[i], b[i], f)
		elif a[i] is Vector3:
			out[i] = (a[i] as Vector3).lerp(b[i], f)
	return out


# --- People -------------------------------------------------------------------------------------

func _move_people(delta: float) -> void:
	if _people.is_empty():
		return
	var latest: Dictionary = _people[-1][1]
	var m := between(_people, _play)
	var a: Dictionary = m[0][1]
	var b: Dictionary = m[1][1]
	var f: float = m[2]
	var sway := (a["sway"] as Vector2).lerp(b["sway"], f)
	if sway != world.building.sway:
		world.building.sway = sway
		var bp := world.building.blueprint
		RenderingServer.global_shader_parameter_set("sway", Vector4(sway.x, sway.y, bp.roof_height(), bp.footprint.end.x))
	world.duck.worry = lerpf(a["worry"], b["worry"], f)
	for i in mini(world.everybody.size(), (a["workers"] as Array).size()):
		var w := world.everybody[i]
		var s: Dictionary = a["workers"][i]
		var t: Dictionary = b["workers"][i]
		if w == mine:
			# What the player's own worker is doing is not kept waiting.
			_tell(w, latest["workers"][i], delta)
			if w.state == Worker.State.NORMAL:
				continue
			_walking = false
			if w.state != latest["workers"][i]["state"] or s["state"] == Worker.State.NORMAL:
				s = latest["workers"][i]
				t = s
		else:
			_tell(w, s, delta)
			w.input.move = s["move"]
		var place: Vector3 = s["place"]
		var next: Vector3 = t["place"]
		var at := place.lerp(next, f) if place.distance_to(next) < 5.0 else place
		if w == mine:
			if _shift == Vector3.INF:
				_shift = w.global_position - at
			_shift = (_shift if _shift.length() < 3.0 else Vector3.ZERO) * exp(-9.0 * delta)
			at += _shift
		w.global_position = at
		w.velocity = s["velocity"]
		w.stands = s["floor"]
		var yaw := lerp_angle(s["yaw"], t["yaw"], f)
		w.facing = Vector3(sin(yaw), 0, cos(yaw))
		if w.state == Worker.State.OPERATING and is_instance_valid(w.machine):
			w.global_position = w.machine.seat()
			w.facing = w.machine.heading()
			w.velocity = Vector3.ZERO
		_pose_doll(w, s, t, f)


func _pose_doll(w: Worker, s: Dictionary, t: Dictionary, f: float) -> void:
	var doll := w.show_doll(s.has("doll"), s["hat"])
	if doll == null:
		return
	var from: Array = s["doll"]
	var to: Array = t["doll"] if t.has("doll") else from
	for k in from.size():
		var n: Node3D = doll.parts[DOLL[k]] if k < DOLL.size() else doll.hat
		var p: Array = from[k]
		var q: Array = to[k] if k < to.size() else p
		n.global_transform = Transform3D(Basis((p[1] as Quaternion).slerp(q[1], f)), (p[0] as Vector3).lerp(q[0], f))


## Everything about a worker except where they are.
func _tell(w: Worker, s: Dictionary, delta: float) -> void:
	var machine: Node3D = _machines[s["machine"]] if int(s["machine"]) >= 0 and int(s["machine"]) < _machines.size() else null
	if is_instance_valid(w.machine) and w.machine != machine and w.machine.pilot == w:
		w.machine.pilot = null
	if machine != null:
		if machine != w.machine or w.state != Worker.State.OPERATING:
			w.operating_for = 0.0
		w.operating_for += delta
		w.machine = machine
		machine.pilot = w
	if s["state"] == Worker.State.CLIMBING and w.state != Worker.State.CLIMBING:
		w._ladder = _ladder_at(s["place"], w.team)
	if w == mine and s["state"] != Worker.State.NORMAL and w.state == Worker.State.NORMAL:
		_shift = Vector3.INF  # From wherever it has got to on this screen.
	w.state = s["state"]
	w.gesture = s["gesture"]
	if w is Protester:
		w.collision_layer = Layers.WORKER | (Layers.PICKET if w.state == Worker.State.NORMAL else 0)
	w.fear = s["fear"]
	w.cheer = s["cheer"]
	w.engine = s["tool"] if s["engine"] else ""
	w.shown_tool = s["tool"]
	if w.engine != "":
		var e: Dictionary = Tuning.equipment(w.engine)["engine"]
		w._engine_time = float(s["heat"]) * float(e["limit"])
		w._engine_clicks = float(e["clicks"]) - 0.75 - float(s["clicks"])
		w.engine_dir = (s["way"] as Vector3).normalized() if (s["way"] as Vector3).length() > 0.1 else w.facing
	else:
		w._engine_drag = Vector3.ZERO
	w._charge = -1.0 if s["charge"] == 0 else (float(s["charge"]) - 1.0) / 254.0
	w._hoist_t = s["hoist"]
	w._rise = float(s["rise"]) * Worker.RISE_SECONDS
	w.lift = world.lifts[s["lift"]] if int(s["lift"]) >= 0 and int(s["lift"]) < world.lifts.size() else null
	var held: Worker = world.everybody[s["held"]] if int(s["held"]) >= 0 and int(s["held"]) < world.everybody.size() else null
	if w.held != held:
		w.let_go()
		w.held = held
	if held != null:
		held.held_by = w
	_hand(w, "carried", s["carried"])
	_hand(w, "helping", s["helping"])


func _hand(w: Worker, which: String, number: int) -> void:
	var was: Variant = w.get(which)
	var now: LooseBody = loose.get(number)
	if is_instance_valid(was) and was == now:
		return
	if is_instance_valid(was):
		if which == "carried" and (was as LooseBody).carrier == w:
			(was as LooseBody).carrier = null
		(was as LooseBody).helpers.erase(w)
		w.remove_collision_exception_with(was)
	w.set(which, now)
	if now != null:
		w.add_collision_exception_with(now)
		if which == "carried":
			now.carrier = w
		elif not w in now.helpers:
			now.helpers.append(w)


func _ladder_at(at: Vector3, team: int) -> Dictionary:
	var best := {}
	var near := 2.5
	for l: Dictionary in world.ladders:
		var foot: Vector3 = l["foot"]
		var gap := Vector2(at.x - foot.x, at.z - foot.z).length()
		if gap < near and l.get("team", team) == team and at.y > foot.y - 1.0 and at.y < float(l["top"]) + 1.0:
			near = gap
			best = l
	return best if not best.is_empty() else {"foot": at, "top": at.y + 1.0, "out": Vector3.BACK, "step": 6.0}


# --- The player at this computer ----------------------------------------------------------------

## Says what is pressed, and does it here already.
func _step_mine(delta: float) -> void:
	if not is_instance_valid(mine):
		return
	_tick += 1
	net.send_quick(1, NetSession.Msg.INPUT, _input.write(mine.input, _tick))
	if mine.state == Worker.State.NORMAL and not _people.is_empty():
		if not _walking:
			_walking = true
			_steps.clear()
			_error = Vector3.ZERO
			mine.show_doll(false, false)
			mine.velocity = Vector3.ZERO
		mine.predict(delta)
		var part := _error * (1.0 - exp(-7.0 * delta))
		if part.length() > 0.0005:
			_push(part)
			_error -= part
		_steps[_tick] = mine.global_position
	mine.input.clear_presses()


func _push(by: Vector3) -> void:
	mine.global_position += by
	for t: int in _steps:
		_steps[t] += by


## The host has got as far as one of the ticks sent earlier. Was that worked out correctly here?
func _check(s: Dictionary) -> void:
	var i := world.workers.find(mine)
	if i < 0 or not _walking or i >= (s["workers"] as Array).size():
		return
	var me: Dictionary = s["workers"][i]
	if me["state"] != Worker.State.NORMAL or not _steps.has(me["tick"]):
		return
	var gap: Vector3 = (me["place"] as Vector3) - (_steps[me["tick"]] as Vector3)
	for t: int in _steps.keys():
		if t < int(me["tick"]):
			_steps.erase(t)
	if int(me["lift"]) >= 0 and absf(gap.y) < 5.0:
		gap.y = 0.0  # The car brings them there.
	off = gap.length()
	if off > LOST:
		_push(gap)
		_error = Vector3.ZERO
		mine.velocity = me["velocity"]
	else:
		_error = gap if off > CLOSE else Vector3.ZERO
		if off > 0.6:
			mine.velocity = me["velocity"]


# --- What has happened --------------------------------------------------------------------------

## `all`: everything since the start of the match, for somebody who has only just come.
func _apply(d: Dictionary, all: bool) -> void:
	var b := world.building
	if d.has("meshes"):
		_codec.learn(d["meshes"])
	for a: Array in d.get("added", []):
		_put_up(a)
	if d.has("members"):
		_change_members(d["members"])
	if d.has("sags"):
		_sag(d["sags"], all)
	for e: Array in d.get("came", []):
		_make(e, d["t"], all)
	for e: Array in d.get("hurt", []):
		if loose.has(e[0]):
			(loose[e[0]] as LooseBody).hp = e[1]
	if d.has("rested"):
		var r := Wire.reader(d["rested"])
		while Wire.left(r) >= 13:
			var id := WorldSender.get_number(r)
			var turn := Wire.get_turn_after_place(r)
			var track: Array = _tracks.get_or_add(id, [])
			if track.is_empty() or float(track[-1][0]) <= float(d["t"]):
				track.append([d["t"], Wire.last_place, turn])
				_moving[id] = true
	for id: int in d.get("went", []):
		_remove(id)
	for id: int in d.get("shrank", []):
		var r: LooseBody = loose.get(id)
		_forget(id)
		if r is RubbleBody:
			b.loose.erase(r)
			(r as RubbleBody).retire()
	for e: Array in d.get("redrawn", []):
		if _parts.has(e[0]) and is_instance_valid(_parts[e[0]][e[1]]):
			LookCodec.show_state(_parts[e[0]][e[1]], e[2])
	for e: Array in d.get("things", []):
		var n := Node3D.new()
		world.add_child(n)
		var parts := _codec.build(n, e[1])
		for i in parts.size():
			LookCodec.show_state(parts[i], e[2][i])
		_things[e[0]] = [n, parts]
	for id: int in d.get("things_gone", []):
		if _things.has(id):
			(_things[id][0] as Node3D).queue_free()
			_things.erase(id)
	for e: Array in d.get("things_moved", []):
		if _things.has(e[0]):
			LookCodec.show_state(_things[e[0]][1][e[1]], e[2])
	if d.has("ways"):
		_lay_ways(d["ways"])
	if d.has("kits"):
		_hand_out(d["kits"])
	if d.has("rules"):
		game.hear(d["rules"], d["left"], all)
	for e: Array in d.get("events", []):
		_happen(e[0], e[1])
	b._fraying.clear()


## Jacks, props, foam, beams and whatever comes out of the bag. Everybody numbers them the same way.
func _put_up(a: Array) -> void:
	var b := world.building
	var m: StructuralMember
	match a[0]:
		"support":
			m = b.graph.callv("add_support", a.slice(1))
		"rake":
			m = b.graph.callv("add_rake", a.slice(1))
		"rebuild":
			m = b.graph.rebuild(a[1], a[2])
	var body := MemberBody.create(m, b._room_floors)
	b.add_child(body)
	b.bodies[m.id] = body


func _change_members(d: Array) -> void:
	var b := world.building
	var drawn := 0
	var ids: PackedInt32Array = d[0]
	for i in ids.size():
		var m := b.graph.members[ids[i]]
		var flags: int = d[1][i]
		m.hp = d[2][i]
		m.max_hp = d[3][i]
		m.creep = d[6][i]
		m.gone = d[4][i]
		var holes := bool(flags >> 3 & 1)
		if holes:
			m.wear = _wear_from(m, Vector4i(d[5][drawn], d[5][drawn + 1], d[5][drawn + 2], d[5][drawn + 3]))
			drawn += 4
		var body: MemberBody = b.bodies.get(m.id)
		if flags >> 2 & 1 and not m.reinforced:
			m.reinforced = true
			if body != null:
				body.add_straps()
		m.state = (flags & 3) as StructuralMember.State
		if body != null and m.is_intact():
			if holes:
				body.refresh_cells()
			continue
		var mesh: Variant = _meshes.get(m.id)
		if body != null:
			var at := body.global_transform
			mesh = b._drop_body(m.id, false)
			b.add_child(mesh)
			(mesh as MeshInstance3D).global_transform = at
			_meshes[m.id] = mesh
			for jid in m.joint_ids:
				b.graph.joints[jid].broken = true
		if not is_instance_valid(mesh):
			continue
		if m.state == StructuralMember.State.DESTROYED:
			_meshes.erase(m.id)
			if (mesh as Node).get_parent() is ClusterBody:
				(mesh as Node3D).visible = false  # It goes with the rest of that piece.
			else:
				(mesh as Node).queue_free()
			continue
		(mesh as MeshInstance3D).set_instance_shader_parameter("damage", m.damage_ratio())
		if holes:
			Fracture.show_on(mesh, m)


static func _wear_from(m: StructuralMember, p: Vector4i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if p == Vector4i.ZERO:
		return out
	var count := (Fracture.of(m)["cells"] as Array).size()
	for k in count:
		out.append([0.0, 0.2, 0.6, 1.0][p[k >> 4] >> (k & 15) * 2 & 3])
	return out


func _sag(bytes: PackedByteArray, at_once: bool) -> void:
	var r := Wire.reader(bytes)
	while Wire.left(r) >= 12:
		var body: MemberBody = world.building.bodies.get(r.get_u16())
		var origin := Wire.get_vec(r, WorldSender.SAG)
		var turn := Wire.get_vec(r, WorldSender.TURN)
		var bend := Wire.get_vec(r, WorldSender.BEND)
		var damage := Wire.get_share(r)
		if body == null:
			continue
		# What hangs on something else has no sag of its own. It goes where that goes (Building._animate_deflection()).
		if body.member.host_id < 0:
			body.set_deflection(Transform3D(Basis.from_euler(turn), origin))
			if at_once:
				body._blend = 0.99
		body._bend_target = bend
		body.set_damage(damage)
		world.building._moving[body.member.id] = true


func _make(e: Array, t: float, at_once: bool) -> void:
	var b := world.building
	var at: Transform3D = e[1]
	var body: LooseBody
	match e[3]:
		"cluster":
			body = _make_cluster(e[4], e[5], at, at_once)
		"cells":
			body = RubbleBody.from_cells(b.graph.members[e[4]], e[5])
		"chunk":
			body = RubbleBody.like(e[4], e[5], e[6], e[7], e[8], e[9])
		"content":
			body = RubbleBody.content(e[4], e[5])
		"item":
			body = PropBody.create(e[4])
		"thing":
			body = _make_thing(e[4], e[5], e[6], e[0])
	if body == null:
		return
	body.transform = at
	body.hp = e[2]
	body.net_id = e[0]
	body.become_puppet()
	b.add_loose(body)
	loose[e[0]] = body
	if not _tracks.has(e[0]):
		_tracks[e[0]] = []
	(_tracks[e[0]] as Array).push_front([t, at.origin, at.basis.get_rotation_quaternion()])


func _make_cluster(ids: PackedInt32Array, poses: PackedFloat32Array, at: Transform3D, at_once: bool) -> ClusterBody:
	var g := world.building.graph
	var where := {}
	var pictures := {}
	var shown := {}
	var back := at.affine_inverse()
	for i in ids.size():
		var n := i * 7
		var id := ids[i]
		where[id] = Transform3D(Basis(Quaternion(poses[n + 3], poses[n + 4], poses[n + 5], poses[n + 6]).normalized()), Vector3(poses[n], poses[n + 1], poses[n + 2]))
		var mesh: Variant = _meshes.get(id)
		if not is_instance_valid(mesh):
			mesh = MeshInstance3D.new()
			(mesh as MeshInstance3D).mesh = MemberArt.mesh_for(g.members[id], world.building._room_floors)
			if g.members[id].drawn > 0:
				Fracture.show_on(mesh, g.members[id])
			_meshes[id] = mesh
		elif not at_once and (mesh as Node3D).is_inside_tree():
			shown[id] = back * (mesh as Node3D).global_transform
		pictures[id] = mesh
	return ClusterBody.create(g, ids, PackedInt32Array(), where, pictures, shown)


func _make_thing(d: Dictionary, parts: Array, states: Array, number: int) -> PropBody:
	var p := PropBody.new()
	p.item = d["item"]
	p.label = d["label"]
	p.value = d["value"]
	p.mass = maxf(0.1, d["mass"])
	p.max_hp = d["max_hp"]
	p.material_id = d["material"]
	p.size = d["size"]
	p.collision_layer = Layers.LOOSE | Layers.PICK
	p.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = p.size
	cs.shape = box
	p.add_child(cs)
	var nodes := _codec.build(p, parts)
	for i in nodes.size():
		LookCodec.show_state(nodes[i], states[i])
		if p.mesh == null and nodes[i] is MeshInstance3D:
			p.mesh = nodes[i]
	_parts[number] = nodes
	return p


func _remove(id: int) -> void:
	var body: LooseBody = loose.get(id)
	_forget(id)
	if body != null:
		world.building.remove_loose(body)


func _forget(id: int) -> void:
	loose.erase(id)
	_tracks.erase(id)
	_moving.erase(id)
	_parts.erase(id)


func _lay_ways(d: Array) -> void:
	for l: Dictionary in world.ladders.filter(func(e: Dictionary) -> bool: return e.has("team")):
		world.ladders.erase(l)
	world.ladders.append_array(d[0])
	world.routes.lines.assign(d[1])


func _hand_out(kits: Array) -> void:
	for i in mini(kits.size(), world.workers.size()):
		var w := world.workers[i]
		var k: Array = kits[i]
		w.visitor = k[3]
		w.set_role(k[0])
		var fresh := ""
		for id: String in k[1]:
			if not id in w.pockets:
				fresh = id
		for id: String in w.mislaid:
			if not id in k[4]:
				fresh = id
		if w.pockets != k[1] or w.mislaid != k[4]:
			w.pockets.assign(k[1])
			w.mislaid.assign(k[4])
			w.kit_changed.emit(fresh)


## Moments. The building says them itself, as if it had happened here, and whoever listens to that does what they do.
func _happen(what: String, a: Array) -> void:
	var b := world.building
	match what:
		"impact":
			b.impact.emit(a[0], a[1], a[2])
		"shattered":
			b.shattered.emit(a[0], a[1], a[2], a[3])
		"chipped":
			b.chipped.emit(a[0], b.graph.members[a[1]], a[2])
		"cracked":
			b.cracked.emit(a[0], a[1], a[2])
		"exploded":
			b.exploded.emit(a[0], a[1])
		"collapsed":
			b.collapsed.emit(a[0], a[1])
		"gushed":
			b.gushed.emit(a[0], a[1])
		"lost":
			b.component_lost.emit("", a[0], a[1], a[2], a[3])
		"fx":
			world.effects.repeat(a[0], a[1])
		"sound":
			world.effects.sfx.play(a[0], a[1], a[2], a[3], a[4])
		"laser":
			world.laser._flash(a[0], a[1])
		"kick":
			world.workers[a[0]].visual.kick()
		_:
			game.hear_event(what, a)

class_name WorldSender
extends Node
## Host: tells the other players what has become of the world, twenty times a second. Only the host simulates, so
## there is only one collapse and everybody sees that one.
##
## Two kinds of message. A TICK arrives for certain and in order: what broke, what came loose, what was built, what
## the rules say. A SNAP says where everything that moves is right now, and it does not matter if one gets lost.
##
## Nothing in the game has to report to this. It looks at the world, compares it with what it said last, and sends
## the difference. full() says the same things to somebody who has only just built the world.

## Physics ticks between two messages.
const EVERY := 3
## A place that has stopped changing is repeated this often. After that it goes into the next TICK, because a SNAP can
## get lost, and a slow computer loses many.
const REPEAT := 3
## One machine after the other is mentioned anyway, for the same reason.
const REMIND := 5
## Loose bodies per SNAP. If more are on the move they take turns.
const MOST_BODIES := 320
const BODIES_PER_PACKET := 84
## Bytes that get through in one piece everywhere.
const PACKET := 1300
## Sagging and cracking components passed on per tick.
const MOST_SAGS := 90
## Per tick and kind. Past that nobody could tell them apart anyway.
const MOST_EVENTS := {"impact": 6, "shattered": 12, "chipped": 8, "cracked": 8, "fx": 30, "sound": 24}
## The furthest a component can be drawn from its place, how far it can turn and how much it can bend.
const SAG := 1.2
const TURN := 0.17
const BEND := 1.0

var world: GameWorld
var game: MatchController
var net: NetSession
## Number -> loose body.
var loose: Dictionary = {}
## What the messages cost to put together, in milliseconds.
var cost: float = 0.0

var _codec := LookCodec.new()
var _clock: int = 0
var _next: int = 1
## How many bodies there were before anything happened. Everybody has those.
var _first: int = 0
var _events: Array = []
var _counts: Dictionary = {}
var _progress: Array = []
## What was said last about each component.
var _state := PackedByteArray()
var _hp := PackedFloat64Array()
var _drawn := PackedInt32Array()
var _creep := PackedFloat64Array()
var _sagged := PackedInt32Array()
var _additions: int = 0
## Number -> [parts, their last states], for loose bodies that are described part by part.
var _looks: Dictionary = {}
## Things that are neither: instance id -> [number, node, parts, states].
var _extras: Dictionary = {}
var _next_extra: int = 1
var _always: Dictionary = {}
var _places: Array[Node] = []
var _kits: Array = []
var _ways: Array = [[], []]
var _rules: Dictionary = {}
var _since_rules: int = 0
var _machines: Array = []
var _machine_said: Array = []
var _machine_left: Array[int] = []
var _turn: int = 0
var _remind: int = 0
## Loose bodies that have come to rest since the last tick.
var _rested: Array[LooseBody] = []


## Gives everything that stands about at the start its number. The same everywhere.
static func number(building: Building) -> int:
	for i in building.loose.size():
		building.loose[i].net_id = i + 1
	return building.loose.size()


## Everything with a state of its own that is not a loose body or a worker, in a fixed order.
static func machines_of(w: GameWorld) -> Array:
	return [w.crane, w.laser] + w.vehicles + w.lifts + w.skips + [w.plumbing]


## A sum over the world as it is built. Two computers that do not get the same one play different versions.
static func mark_of(w: GameWorld) -> int:
	var g := w.building.graph
	var sum := hash([g.members.size(), g.joints.size(), w.building.loose.size(), w.everybody.size()])
	for m in g.members:
		sum = hash([sum, m.key, m.host_id, roundi(m.rest.origin.x * 20.0), roundi(m.rest.origin.y * 20.0), roundi(m.rest.origin.z * 20.0)])
	for b in w.building.loose:
		sum = hash([sum, b.label, roundi(b.position.x * 20.0), roundi(b.position.z * 20.0)])
	for v in w.everybody:
		sum = hash([sum, v.look.body])
	return sum


func setup(w: GameWorld, g: MatchController, n: NetSession) -> void:
	world = w
	game = g
	net = n
	process_physics_priority = 100
	_first = number(w.building)
	_next = _first + 1
	for b in w.building.loose:
		loose[b.net_id] = b
	_machines = machines_of(w)
	for m in _machines:
		_machine_said.append([])
		_machine_left.append(REPEAT)
	_places = [w, w.arsenal, w.routes, w.slicks]
	for p in _places:
		for c in p.get_children():
			_always[c.get_instance_id()] = true
	for m in w.building.graph.members:
		_state.append(m.state)
		_hp.append(m.hp)
		_drawn.append(m.drawn)
		_creep.append(m.creep)
		_sagged.append(0)
	_listen()
	net.feed(w, loose)
	net.peer_ready.connect(_bring_up_to_date)


func _exit_tree() -> void:
	if net.peer_ready.is_connected(_bring_up_to_date):
		net.peer_ready.disconnect(_bring_up_to_date)
	if is_instance_valid(world):
		world.effects.relay = Callable()
		world.effects.sfx.relay = Callable()


# --- Moments ------------------------------------------------------------------------------------

## What happens in a moment and leaves nothing behind to compare: blows, bangs and announcements.
func _listen() -> void:
	var b := world.building
	b.impact.connect(func(at: Vector3, energy: float, material: String) -> void:
		if energy > 0.15:
			_event("impact", [at, energy, material]))
	b.shattered.connect(func(at: Vector3, size: Vector3, material: String, tint: Color) -> void: _event("shattered", [at, size, material, tint]))
	b.chipped.connect(func(at: Vector3, m: StructuralMember, pieces: int) -> void: _event("chipped", [at, m.id, pieces]))
	b.cracked.connect(func(at: Vector3, material: String, severity: float) -> void: _event("cracked", [at, material, severity]))
	b.exploded.connect(func(at: Vector3, radius: float) -> void: _event("exploded", [at, radius]))
	b.collapsed.connect(func(at: Vector3, count: int) -> void: _event("collapsed", [at, count]))
	b.gushed.connect(func(at: Vector3, kind: String) -> void: _event("gushed", [at, kind]))
	b.component_lost.connect(func(_label: String, value: int, structural: bool, at: Vector3, kind: String) -> void:
		_event("lost", [value, structural, at, kind]))
	# (What Effects does of its own accord when it hears one of those, it does on every computer.)
	world.effects.relay = func(what: String, args: Array) -> void: _event("fx", [what, args])
	world.effects.sfx.relay = func(args: Array) -> void:
		if world.effects.inside == 0:
			_event("sound", args)
	world.effects.shake.connect(func(amount: float) -> void:
		if world.effects.inside == 0:
			_event("fx", ["shake", [amount]]))
	world.laser.fired.connect(func(from: Vector3, to: Vector3, _hits: Array) -> void: _event("laser", [from, (to - from).normalized()]))
	for w in world.workers:
		w.tool_used.connect(func(_id: String) -> void:
			if w.engine == "" and w.state == Worker.State.NORMAL:
				_event("kick", [world.workers.find(w)]))
	game.phase_changed.connect(func(p: MatchController.Phase) -> void: _event("phase", [p]))
	game.turn_started.connect(func(team: int, round_index: int, quota: int, reduced: bool) -> void: _event("turn", [team, round_index, quota, reduced]))
	game.progress_changed.connect(func(progress: int, quota: int, label: String, value: int) -> void: _progress = [progress, quota, label, value])
	game.quota_met.connect(func() -> void: _event("met", []))
	game.said.connect(func(text: String, urgent: bool, to: int) -> void: _event("said", [text, urgent, to]))
	game.match_ended.connect(func(result: Dictionary) -> void: _event("over", [result]))


func _event(kind: String, args: Array) -> void:
	if not _anybody():
		return
	if MOST_EVENTS.has(kind):
		var n := int(_counts.get(kind, 0))
		if n >= int(MOST_EVENTS[kind]):
			return
		_counts[kind] = n + 1
	_events.append([kind, args])


func _anybody() -> bool:
	for peer: int in net.players:
		if peer != 1 and net.players[peer]["loaded"]:
			return true
	return false


# --- Twenty times a second ----------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	_clock += 1
	if not net.is_host() or not _anybody():
		return
	if _clock % EVERY == 1:
		# On a tick of its own, so that not everything falls to the same one.
		_lap_at = Time.get_ticks_usec()
		_snap()
		_lap("snap")
	if _clock % EVERY != 0:
		return
	var t0 := Time.get_ticks_usec()
	var d := _difference()
	if d.size() > 1:
		net.to_players(NetSession.Msg.TICK, Wire.pack(d))
	_lap("rest and packing")
	cost = lerpf(cost, (Time.get_ticks_usec() - t0) / 1000.0, 0.05)


## For measuring: microseconds each part of the last message took.
var laps: Dictionary = {}
var _lap_at: int = 0


func _lap(what: String) -> void:
	var now := Time.get_ticks_usec()
	laps[what] = now - _lap_at
	_lap_at = now


func _difference() -> Dictionary:
	_lap_at = Time.get_ticks_usec()
	var d := {"t": Time.get_ticks_msec()}
	_compare_structure(d)
	_lap("structure")
	_compare_loose(d)
	if not _rested.is_empty():
		var w := Wire.writer()
		for b: Variant in _rested:
			if is_instance_valid(b) and (b as LooseBody).building != null:
				_write_body(w, b)
		d["rested"] = w.data_array
		_rested.clear()
	_lap("loose")
	_compare_extras(d)
	_lap("extras")
	var ways := _ways_now()
	if ways != _ways:
		_ways = ways
		d["ways"] = ways
	var meshes := _codec.take_fresh()
	if not meshes.is_empty():
		d["meshes"] = meshes
	var kits := _kits_now()
	if kits != _kits:
		_kits = kits
		d["kits"] = kits
	_since_rules += 1
	var rules := game.state()
	if rules != _rules or _since_rules >= 20:
		_since_rules = 0
		_rules = rules
		d["rules"] = rules
		d["left"] = game.time_left
	if not _progress.is_empty():
		_events.append(["progress", _progress])
		_progress = []
	if not _events.is_empty():
		d["events"] = _events
		_events = []
		_counts.clear()
	return d


## Ladders and lines the companies have put up. What they look like travels with everything else.
func _ways_now() -> Array:
	var out := [[], []]
	for l: Dictionary in world.ladders:
		if l.has("team"):
			out[0].append({"foot": l["foot"], "top": l["top"], "out": l["out"], "step": l["step"], "team": l["team"], "long": l["long"], "hosts": l["hosts"]})
	for l: Dictionary in world.routes.lines:
		out[1].append({"a": l["a"], "b": l["b"], "path": l["path"], "team": l["team"], "hosts": l["hosts"]})
	return out


func _kits_now() -> Array:
	return world.workers.map(func(w: Worker) -> Array: return [w.role, w.pockets.duplicate(), w.played, w.visitor, w.mislaid.duplicate()])


# --- The building -------------------------------------------------------------------------------

func _compare_structure(d: Dictionary) -> void:
	var g := world.building.graph
	if g.additions.size() > _additions:
		d["added"] = g.additions.slice(_additions)
		_additions = g.additions.size()
	while _state.size() < g.members.size():
		_state.append(255)
		_hp.append(-1.0)
		_drawn.append(0)
		_creep.append(0.0)
		_sagged.append(0)
	var changed := PackedInt32Array()
	var sags := Wire.writer()
	var bodies := world.building.bodies
	var news := g.news.duplicate()
	g.news.clear()
	news.sort()
	var n := 0
	for i: int in news:
		var m := g.members[i]
		m.in_news = false
		var body: MemberBody = bodies.get(i)
		if body != null and body.changes != _sagged[i]:
			if n < MOST_SAGS:
				_sagged[i] = body.changes
				_write_sag(sags, body)
				n += 1
			else:
				m.mark()  # Next time.
		if m.hp != _hp[i] or m.state != _state[i] or m.drawn != _drawn[i] or absf(m.creep - _creep[i]) > 0.06:
			changed.append(i)
			_hp[i] = m.hp
			_state[i] = m.state
			_drawn[i] = m.drawn
			_creep[i] = m.creep
	if not changed.is_empty():
		d["members"] = _describe_members(changed)
	if n > 0:
		d["sags"] = sags.data_array


## [ids, states, hit points, most hit points, holes, drawing, wear from overload]. The drawing only for those that have one.
func _describe_members(ids: PackedInt32Array) -> Array:
	var states := PackedByteArray()
	var hp := PackedFloat32Array()
	var most := PackedFloat32Array()
	var gone := PackedInt64Array()
	var drawing := PackedInt32Array()
	var creep := PackedFloat32Array()
	for id in ids:
		var m := world.building.graph.members[id]
		states.append(m.state | int(m.reinforced) << 2 | int(m.drawn > 0) << 3)
		hp.append(m.hp)
		most.append(m.max_hp)
		gone.append(m.gone)
		creep.append(m.creep)
		if m.drawn > 0:
			var p := Fracture.picture(m)
			drawing.append_array(PackedInt32Array([p.x, p.y, p.z, p.w]))
	return [ids, states, hp, most, gone, drawing, creep]


func _write_sag(b: StreamPeerBuffer, body: MemberBody) -> void:
	b.put_u16(body.member.id)
	Wire.put_vec(b, body._target.origin, SAG)
	Wire.put_vec(b, body._target.basis.get_euler(), TURN)
	Wire.put_vec(b, body._bend_target, BEND)
	Wire.put_share(b, body.shown_damage)


# --- Loose bodies -------------------------------------------------------------------------------

func _compare_loose(d: Dictionary) -> void:
	var came: Array = []
	var hurt: Array = []
	for b in world.building.loose:
		if b.net_id == 0:
			b.net_id = _next
			_next += 1
			loose[b.net_id] = b
			b.net_hp = b.hp
			came.append(_describe(b))
		elif b.hp != b.net_hp:
			b.net_hp = b.hp
			hurt.append([b.net_id, b.hp])
	var went := PackedInt32Array()
	var shrank := PackedInt32Array()
	for id: int in loose.keys():
		var b: Variant = loose[id]
		if not is_instance_valid(b) or (b as LooseBody).building == null:
			# Too much debris shrinks away, the rest is simply not there any more.
			(shrank if is_instance_valid(b) and b is RubbleBody and not (b as Node).is_queued_for_deletion() else went).append(id)
			loose.erase(id)
			_looks.erase(id)
	var redrawn: Array = []
	for id: int in _looks:
		var l: Array = _looks[id]
		_compare_parts(id, l[0], l[1], (loose[id] as LooseBody).global_transform, redrawn)
	if not came.is_empty():
		d["came"] = came
	if not hurt.is_empty():
		d["hurt"] = hurt
	if not went.is_empty():
		d["went"] = went
	if not shrank.is_empty():
		d["shrank"] = shrank
	if not redrawn.is_empty():
		d["redrawn"] = redrawn


## [number, transform, hit points, kind, whatever it takes to make one].
func _describe(b: LooseBody) -> Array:
	var out := [b.net_id, b.global_transform.orthonormalized(), b.hp]
	if b is ClusterBody:
		var c := b as ClusterBody
		var poses := PackedFloat32Array()
		for id in c.member_ids:
			var at: Transform3D = c._seats[id]
			var q := at.basis.get_rotation_quaternion()
			poses.append_array(PackedFloat32Array([at.origin.x, at.origin.y, at.origin.z, q.x, q.y, q.z, q.w]))
		return out + ["cluster", c.member_ids, poses]
	if b is RubbleBody and (b as RubbleBody).source != null:
		return out + ["cells", (b as RubbleBody).source.id, (b as RubbleBody).cells]
	if not b.recipe.is_empty():
		return out + b.recipe
	var p := b as PropBody
	var parts := LookCodec.parts_of(b)
	if p != null and p.mesh != null and not p.is_ancestor_of(p.mesh):
		parts.append(p.mesh)
	var states: Array = []
	for n in parts:
		states.append(LookCodec.state_of(n, b.global_transform))
	_looks[b.net_id] = [parts, states]
	return out + ["thing", {"item": p.item if p else "", "label": b.label, "value": b.value, "mass": b.mass, "max_hp": b.max_hp,
			"material": b.material_id, "size": p.size if p else Vector3.ONE}, _codec.describe(parts), states.duplicate(true)]


## Adds [number, part, state] for every part that has changed.
func _compare_parts(id: int, parts: Array, states: Array, from: Transform3D, out: Array) -> void:
	for i in parts.size():
		if not is_instance_valid(parts[i]) or not (parts[i] as Node3D).is_inside_tree():
			continue
		var now := LookCodec.state_of(parts[i], from)
		var was: Array = states[i]
		if now[1] != was[1] or not (now[0] as Transform3D).is_equal_approx(was[0]) or (now.size() > 2 and (now[2] != was[2] or now[3] != was[3])):
			states[i] = now
			out.append([id, i, now])


# --- Everything else that comes and goes --------------------------------------------------------

func _compare_extras(d: Dictionary) -> void:
	var came: Array = []
	for p in _places:
		for c in p.get_children():
			var key := c.get_instance_id()
			if _always.has(key) or _extras.has(key) or not c is Node3D or c is Ragdoll or c.is_queued_for_deletion():
				continue
			var parts := LookCodec.parts_of(c)
			if parts.is_empty():
				continue
			var states: Array = []
			for n in parts:
				states.append(LookCodec.state_of(n, Transform3D.IDENTITY))
			_extras[key] = [_next_extra, c, parts, states]
			came.append([_next_extra, _codec.describe(parts), states.duplicate(true)])
			_next_extra += 1
	var went := PackedInt32Array()
	var moved: Array = []
	for key: int in _extras.keys():
		var e: Array = _extras[key]
		if not is_instance_valid(e[1]) or (e[1] as Node).is_queued_for_deletion() or not (e[1] as Node).is_inside_tree():
			went.append(e[0])
			_extras.erase(key)
		else:
			_compare_parts(e[0], e[2], e[3], Transform3D.IDENTITY, moved)
	if not came.is_empty():
		d["things"] = came
	if not went.is_empty():
		d["things_gone"] = went
	if not moved.is_empty():
		d["things_moved"] = moved


# --- Where everything is ------------------------------------------------------------------------

func _snap() -> void:
	for bytes in _people():
		net.to_players(NetSession.Msg.SNAP, bytes, false)
	var list := world.building.loose
	var out: Array[LooseBody] = []
	var count := list.size()
	for step in count:
		var b := list[(_turn + step) % count]
		var p := b.global_position
		# (An empty vehicle in moving rubble is asleep whenever this looks, and creeps along all the same.)
		if b.sleeping and b.net_left <= 0 and p.distance_squared_to(b.net_place) < 0.0004:
			continue
		var q := b.global_basis.get_rotation_quaternion()
		if p.distance_squared_to(b.net_place) > 0.00002 or absf(q.dot(b.net_turn)) < 0.99998:
			b.net_left = REPEAT
		else:
			b.net_left -= 1
			if b.net_left == 0:
				_rested.append(b)
			if b.net_left < 0:
				continue
		b.net_place = p
		b.net_turn = q
		out.append(b)
		if out.size() >= MOST_BODIES:
			_turn = (_turn + step + 1) % count
			break
	for i in range(0, out.size(), BODIES_PER_PACKET):
		var w := Wire.writer()
		w.put_u8(1)
		w.put_u32(Time.get_ticks_msec())
		for b in out.slice(i, i + BODIES_PER_PACKET):
			_write_body(w, b)
		net.to_players(NetSession.Msg.SNAP, w.data_array, false)


func _write_body(w: StreamPeerBuffer, b: LooseBody) -> void:
	put_number(w, b.net_id)
	Wire.put_place(w, b.net_place)
	Wire.put_turn(w, b.net_turn)


static func put_number(w: StreamPeerBuffer, id: int) -> void:
	w.put_u8(id >> 16 & 255)
	w.put_u16(id & 65535)


static func get_number(b: StreamPeerBuffer) -> int:
	var high := b.get_u8()
	return high << 16 | b.get_u16()


## Workers, machines, how far the building sways and how the inspector feels. The machines travel separately when all of
## it would not fit into one packet, since larger ones are cut up and get lost more often.
func _people() -> Array[PackedByteArray]:
	var b := Wire.writer()
	b.put_u8(0)
	b.put_u32(Time.get_ticks_msec())
	Wire.put_small(b, world.building.sway.x, 0.4)
	Wire.put_small(b, world.building.sway.y, 0.4)
	Wire.put_share(b, world.duck.worry)
	b.put_u8(world.everybody.size())
	for i in world.everybody.size():
		_write_worker(b, i)
	var said: Array = []
	_remind += 1
	for i in _machines.size():
		if _remind % REMIND == 0 and _remind / REMIND % _machines.size() == i:
			_machine_left[i] = maxi(_machine_left[i], 1)
		var now: Array = _machines[i].net_state()
		if now != _machine_said[i]:
			_machine_said[i] = now
			_machine_left[i] = REPEAT
		elif _machine_left[i] <= 0:
			continue
		_machine_left[i] -= 1
		said.append([i, now])
	var rest := var_to_bytes(said)
	if b.get_size() + rest.size() <= PACKET:
		b.put_data(rest)
		return [b.data_array]
	var apart := Wire.writer()
	apart.put_u8(2)
	apart.put_u32(Time.get_ticks_msec())
	apart.put_data(rest)
	return [b.data_array, apart.data_array]


func _write_worker(b: StreamPeerBuffer, i: int) -> void:
	var w := world.everybody[i]
	var doll := w.ragdoll()
	b.put_u8(w.state)
	b.put_u8(int(w.on_ground()) | int(doll != null) << 1 | int(doll != null and doll.hat != null) << 2 | int(w.engine != "") << 3 | w.gesture << 4)
	b.put_u32(int(net.acknowledged.get(i, 0)))
	Wire.put_place(b, w.global_position)
	Wire.put_vec(b, w.velocity, 24.0)
	Wire.put_small(b, atan2(w.facing.x, w.facing.z), PI)
	Wire.put_small(b, w.input.move.x, 1.0)
	Wire.put_small(b, w.input.move.z, 1.0)
	Wire.put_share(b, w.fear)
	Wire.put_share(b, w.cheer / 2.5)
	Wire.put_share(b, w.engine_heat())
	b.put_u8(w.engine_clicks_left())
	b.put_u8(0 if w.throw_charge() < 0.0 else 1 + int(w.throw_charge() * 254.0))
	Wire.put_share(b, w.hoist_progress())
	Wire.put_share(b, w.rise_left())
	b.put_u8(InputCodec.tool_number(w.held_tool()))
	Wire.put_vec(b, w.engine_dir, 1.0)
	put_number(b, w.carried.net_id if is_instance_valid(w.carried) else 0)
	put_number(b, w.helping.net_id if is_instance_valid(w.helping) else 0)
	b.put_u8(world.everybody.find(w.held) + 1)
	b.put_u8(_machines.find(w.machine) + 1 if w.state == Worker.State.OPERATING else 0)
	b.put_u8(world.lifts.find(w.lift) + 1 if is_instance_valid(w.lift) else 0)
	if doll != null:
		for id: String in doll.parts:
			_write_part(b, doll.parts[id])
		if doll.hat != null:
			_write_part(b, doll.hat)


func _write_part(b: StreamPeerBuffer, n: Node3D) -> void:
	Wire.put_place(b, n.global_position)
	Wire.put_turn(b, n.global_basis.get_rotation_quaternion())


# --- For whoever has only just arrived ----------------------------------------------------------

func _bring_up_to_date(peer: int) -> void:
	# What has changed since the last tick goes to the others now, so that everybody goes on from the same point.
	var d := _difference()
	if _anybody() and d.size() > 1:
		net.to_players(NetSession.Msg.TICK, Wire.pack(d))
	net._send(peer, NetSession.Msg.FULL, full())
	for i in _machines.size():
		_machine_left[i] = REPEAT
	for b in world.building.loose:
		b.net_left = maxi(b.net_left, 1)


func full() -> Dictionary:
	var g := world.building.graph
	var d := {"t": Time.get_ticks_msec(), "added": g.additions, "meshes": _codec.known, "kits": _kits_now(), "ways": _ways_now(), "rules": game.state(), "left": game.time_left}
	var ids := PackedInt32Array()
	for m in g.members:
		if m.state != StructuralMember.State.INTACT or m.hp != m.max_hp or m.drawn > 0 or m.reinforced or m.creep > 0.05:
			ids.append(m.id)
	d["members"] = _describe_members(ids)
	var sags := Wire.writer()
	for id: int in world.building.bodies:
		var body: MemberBody = world.building.bodies[id]
		if body.changes > 0:
			_write_sag(sags, body)
	d["sags"] = sags.data_array
	var came: Array = []
	var places := Wire.writer()
	var hurt: Array = []
	for b in world.building.loose:
		if b.net_id > _first:
			came.append(_describe(b))
			continue
		put_number(places, b.net_id)
		Wire.put_place(places, b.global_position)
		Wire.put_turn(places, b.global_basis.get_rotation_quaternion())
		if b.hp != b.max_hp:
			hurt.append([b.net_id, b.hp])
	d["came"] = came
	d["hurt"] = hurt
	d["places"] = places.data_array
	d["things"] = _extras.values().map(func(e: Array) -> Array: return [e[0], _codec.describe(e[2]), (e[3] as Array).duplicate(true)])
	return d

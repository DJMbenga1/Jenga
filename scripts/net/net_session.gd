class_name NetSession
extends Node
## Who is taking part and how to reach them: hosting, joining, the lobby, seats, and people coming and going.
## Knows nothing about buildings. WorldSender and WorldMirror give it bytes to carry and take delivery of them.
##
## One computer hosts and everybody else is connected to that one only. Nothing that arrives from outside is
## believed: a stranger who finds the port learns nothing without the site code, and all a player can send
## afterwards is what they press, whether they are ready, and which side they want to be on.

## Somebody came, left, got ready, or the host changed a rule.
signal lobby_changed()
## This computer has been let in.
signal joined()
## Hosting or joining did not work out.
signal failed(reason: String)
## The session is over for this computer.
signal closed(reason: String)
## Build the world of this match. See config_for().
signal load_requested(config: Dictionary)
## Host: this one has built the same world and needs to be told what has happened to it.
signal peer_ready(peer: int)
## Host: everybody has built the world, or has had long enough to.
signal everybody_in()
## Who plays which worker: worker index -> name.
signal seats_changed()
signal back_to_lobby()
signal note(text: String)
## Client: from the host.
signal full_received(data: Dictionary)
signal tick_received(data: Dictionary)
signal snap_received(bytes: PackedByteArray)
## Host: a player asks for something: "advance", "switch" or "mates".
signal asked(peer: int, what: String)

enum State { OFF, JOINING, LOBBY, PLAYING }
enum Msg { HELLO, REFUSED, LOBBY, ME, LOAD, LOADED, FULL, TICK, SEATS, ASK, RETURN, NOTE, INPUT, SNAP }

## Goes up whenever two versions of the game would no longer understand each other.
const PROTOCOL := 1
const PORT := 24875
const MOST_PLAYERS := 8
const NAME_LENGTH := 16
const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const HELLO_SECONDS := 6.0
const LOAD_SECONDS := 30.0
## In a match everybody says something many times a second. After this many seconds of silence they are gone.
const SILENCE_SECONDS := 10.0
## Ticks of input the host keeps waiting per player. Enough to hide that they do not arrive evenly.
const QUEUE := 4
## What the host may choose from.
const CREWS := [1, 2, 3, 4]
const SHIFTS := [["SHORT", 0.65], ["NORMAL", 1.0], ["LONG", 1.5]]
const QUOTAS := [["LIGHT", 0.65], ["NORMAL", 1.0], ["HEAVY", 1.4]]

var state: State = State.OFF
## peer -> {"name", "team", "ready", "seat" (index of the worker, or -1), "loaded"}. The host is number 1.
var players: Dictionary = {}
var settings := {"crew": 3, "shift": 1, "quota": 1}
var code: String = ""
var port: int = PORT
## The match being played.
var config: Dictionary = {}
var my_name: String = ""

## For tests: how much worse than it is the connection should seem. Milliseconds each way, and share lost.
var lag: float = 0.0
var jitter: float = 0.0
var loss: float = 0.0
## For tests: only listen to this computer.
var only_here: bool = false
## Bytes sent since the start, by kind of message.
var sent: Dictionary = {}

var _token: String = ""
var _tokens: Dictionary = {}
var _strangers: Dictionary = {}
var _left: Dictionary = {}
var _hello: Dictionary = {}
var _late: Array = []
## peer -> when it was last heard from, in milliseconds.
var _heard: Dictionary = {}
var _last_due: float = 0.0
var _inputs: Dictionary = {}
var _codecs: Dictionary = {}
## Host: worker index -> number of the last input used, so that its player can tell what has been taken into account.
var acknowledged: Dictionary = {}
var _loading: float = -1.0
var _world: GameWorld
var _loose: Dictionary = {}


func _ready() -> void:
	process_physics_priority = -100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var api := multiplayer as SceneMultiplayer
	api.server_relay = false
	api.allow_object_decoding = false
	multiplayer.peer_connected.connect(_on_connected)
	multiplayer.peer_disconnected.connect(_on_disconnected)
	multiplayer.connected_to_server.connect(func() -> void: _send(1, Msg.HELLO, _hello))
	multiplayer.connection_failed.connect(_fail.bind("Nobody answers at that address."))
	multiplayer.server_disconnected.connect(func() -> void: _close("The connection to the host has been lost."))
	var file := ConfigFile.new()
	file.load("user://player.cfg")
	my_name = clean_name(file.get_value("player", "name", "Contractor %d" % randi_range(100, 999)))
	_token = str(file.get_value("player", "token", ""))
	if _token.length() != 32:
		_token = Crypto.new().generate_random_bytes(16).hex_encode()
		_remember()


func _remember() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "name", my_name)
	file.set_value("player", "token", _token)
	file.save("user://player.cfg")


func rename(to: String) -> void:
	my_name = clean_name(to)
	_remember()


static func clean_name(raw: Variant) -> String:
	var out := ""
	for c in str(raw).strip_edges():
		if c.unicode_at(0) >= 32 and out.length() < NAME_LENGTH:
			out += c
	return out if out != "" else "Contractor"


func is_on() -> bool:
	return state != State.OFF


func is_host() -> bool:
	return state != State.OFF and state != State.JOINING and multiplayer.is_server()


func is_client() -> bool:
	return state != State.OFF and not is_host()


func me() -> int:
	return multiplayer.get_unique_id() if is_on() else 0


func my_seat() -> int:
	return players[me()]["seat"] if players.has(me()) else -1


# --- Opening and closing ------------------------------------------------------------------------

func host(at_port := PORT) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if only_here:
		peer.set_bind_ip("127.0.0.1")
	# A few more than can play, so that whoever is too many can be told so.
	if peer.create_server(at_port, MOST_PLAYERS + 2, 3) != OK:
		failed.emit("Port %d is taken. Is another site open on this computer?" % at_port)
		return false
	port = at_port
	code = ""
	for i in Crypto.new().generate_random_bytes(5):
		code += LETTERS[i % LETTERS.length()]
	multiplayer.multiplayer_peer = peer
	state = State.LOBBY
	players = {1: _player(my_name, 0)}
	players[1]["ready"] = true
	joined.emit()
	lobby_changed.emit()
	return true


## `invitation` is what the host's lobby shows: address:port/CODE.
func join(invitation: String) -> bool:
	leave()
	var to := read_invitation(invitation)
	if to.is_empty():
		failed.emit("That is not an invitation. It looks like 192.168.1.20:%d/ABCDE." % PORT)
		return false
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(to["address"], to["port"], 3) != OK:
		failed.emit("That address does not work.")
		return false
	_hello = {"v": PROTOCOL, "game": version(), "name": my_name, "code": to["code"], "token": _token}
	state = State.JOINING
	multiplayer.multiplayer_peer = peer
	return true


static func read_invitation(text: String) -> Dictionary:
	var parts := text.strip_edges().split("/")
	if parts.size() != 2 or parts[1].strip_edges().length() != 5:
		return {}
	var where := parts[0].strip_edges()
	var number := PORT
	if where.count(":") == 1:
		if not where.get_slice(":", 1).is_valid_int():
			return {}
		number = where.get_slice(":", 1).to_int()
		where = where.get_slice(":", 0)
	if where == "" or number < 1 or number > 65535:
		return {}
	return {"address": where, "port": number, "code": parts[1].strip_edges().to_upper()}


## One for each network this computer is in. Friends elsewhere need the address of the router instead.
func invitations() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and a.get_slice(".", 1).to_int() in range(16, 32)):
			out.append("%s:%d/%s" % [a, port, code])
	if out.is_empty():
		out.append("127.0.0.1:%d/%s" % [port, code])
	return out


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version"))


func leave() -> void:
	if state == State.OFF:
		return
	state = State.OFF
	var peer := multiplayer.multiplayer_peer
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if peer != null:
		peer.close()
	players = {}
	config = {}
	_tokens.clear()
	_strangers.clear()
	_left.clear()
	_late.clear()
	_heard.clear()
	_last_due = 0.0
	_inputs.clear()
	_codecs.clear()
	acknowledged.clear()
	_loading = -1.0
	_world = null


func _fail(reason: String) -> void:
	leave()
	failed.emit(reason)


func _close(reason: String) -> void:
	var was := state
	leave()
	if was == State.JOINING:
		failed.emit(reason)
	elif was != State.OFF:
		closed.emit(reason)


# --- Carrying -----------------------------------------------------------------------------------

func _send(peer: int, kind: Msg, what: Variant) -> void:
	send_bytes(peer, kind, Wire.pack(what))


## Somebody may have gone a moment ago without that having been announced yet.
func _reaches(peer: int) -> bool:
	var line := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if line == null or not peer in multiplayer.get_peers():
		return false
	var end := line.get_peer(peer)
	return end != null and end.get_state() == ENetPacketPeer.STATE_CONNECTED


## Arrives, and in order.
func send_bytes(peer: int, kind: Msg, bytes: PackedByteArray) -> void:
	if not _reaches(peer):
		return
	sent[kind] = int(sent.get(kind, 0)) + bytes.size()
	_sure.rpc_id(peer, kind, bytes)


## Arrives soon or never.
func send_quick(peer: int, kind: Msg, bytes: PackedByteArray) -> void:
	if not _reaches(peer):
		return
	sent[kind] = int(sent.get(kind, 0)) + bytes.size()
	_quick.rpc_id(peer, kind, bytes)


## Host: to everybody who has the world in front of them.
func to_players(kind: Msg, bytes: PackedByteArray, sure := true) -> void:
	for peer: int in players:
		if peer != 1 and players[peer]["loaded"]:
			if sure:
				send_bytes(peer, kind, bytes)
			else:
				send_quick(peer, kind, bytes)


@rpc("any_peer", "call_remote", "reliable", 1)
func _sure(kind: int, bytes: PackedByteArray) -> void:
	var from := multiplayer.get_remote_sender_id()
	if lag > 0.0 or jitter > 0.0:
		# (Never before the one in front of it, and never at the same moment.)
		_last_due = maxf(_last_due + 0.001, Time.get_ticks_msec() + lag + randf() * jitter)
		_late.append([_last_due, from, kind, bytes])
	else:
		_take(from, kind, bytes)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _quick(kind: int, bytes: PackedByteArray) -> void:
	if randf() < loss:
		return
	var from := multiplayer.get_remote_sender_id()
	if lag > 0.0 or jitter > 0.0:
		_late.append([Time.get_ticks_msec() + lag + randf() * jitter, from, kind, bytes])
	else:
		_take(from, kind, bytes)


func _process(_delta: float) -> void:
	if not _late.is_empty():
		var now := Time.get_ticks_msec()
		var due := _late.filter(func(m: Array) -> bool: return m[0] <= now)
		_late = _late.filter(func(m: Array) -> bool: return m[0] > now)
		due.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		for m: Array in due:
			if state != State.OFF:
				_take(m[1], m[2], m[3])
	if state == State.OFF:
		return
	if state == State.PLAYING:
		_listen_for_silence()
	if not multiplayer.is_server():
		return
	for peer: int in _strangers.keys():
		if Time.get_ticks_msec() * 0.001 - float(_strangers[peer]) > HELLO_SECONDS:
			_strangers.erase(peer)
			_throw_out(peer)
	if _loading >= 0.0:
		_loading += _delta
		if _loading > LOAD_SECONDS or players.values().all(func(p: Dictionary) -> bool: return p["loaded"]):
			_loading = -1.0
			everybody_in.emit()


func _listen_for_silence() -> void:
	var now := Time.get_ticks_msec()
	if not multiplayer.is_server():
		# (The host may be busy putting up the next building.)
		if _heard.has(1) and now - int(_heard[1]) > SILENCE_SECONDS * 2000.0:
			_close("The host no longer answers.")
		return
	for peer: int in players.keys():
		if peer != 1 and players[peer]["loaded"] and now - int(_heard.get(peer, now)) > SILENCE_SECONDS * 1000.0:
			_throw_out(peer)
			_on_disconnected(peer)


func _throw_out(peer: int) -> void:
	if peer in multiplayer.get_peers():
		multiplayer.multiplayer_peer.disconnect_peer(peer)


## One message from outside. The host takes some kinds from players, players take the others from the host.
func _take(from: int, kind: int, bytes: PackedByteArray) -> void:
	_heard[from] = Time.get_ticks_msec()
	if not multiplayer.is_server():
		if from == 1:
			_take_from_host(kind, bytes)
		return
	if kind == Msg.INPUT:
		if players.has(from) and state == State.PLAYING:
			_queue_input(from, bytes)
		return
	if bytes.size() > 4096:
		return
	var data: Variant = Wire.unpack(bytes, 1 << 16)
	if not data is Dictionary:
		return
	if kind == Msg.HELLO and _strangers.has(from):
		_greet(from, data)
	elif players.has(from):
		match kind:
			Msg.ME:
				_change(from, data)
			Msg.LOADED:
				if state == State.PLAYING and not players[from]["loaded"]:
					_check_in(from, data)
			Msg.ASK:
				if state == State.PLAYING and players[from]["loaded"] and data.get("what") is String:
					asked.emit(from, data["what"])


func _take_from_host(kind: int, bytes: PackedByteArray) -> void:
	if kind == Msg.SNAP:
		snap_received.emit(bytes)
		return
	var data: Variant = Wire.unpack(bytes)
	if not data is Dictionary:
		return
	match kind:
		Msg.REFUSED:
			_fail(str(data.get("why", "The host has turned you away.")))
		Msg.LOBBY:
			players = data["players"]
			settings = data["settings"]
			if state == State.JOINING:
				state = State.LOBBY
				joined.emit()
			lobby_changed.emit()
		Msg.LOAD:
			state = State.PLAYING
			config = data
			load_requested.emit(config)
		Msg.FULL:
			full_received.emit(data)
		Msg.TICK:
			tick_received.emit(data)
		Msg.SEATS:
			players = data["players"]
			config["names"] = data["names"]
			seats_changed.emit()
		Msg.RETURN:
			state = State.LOBBY
			back_to_lobby.emit()
		Msg.NOTE:
			note.emit(str(data.get("text", "")))


# --- The lobby ----------------------------------------------------------------------------------

func _player(called: String, team: int) -> Dictionary:
	return {"name": called, "team": team, "ready": false, "seat": -1, "loaded": false}


func _on_connected(peer: int) -> void:
	if multiplayer.is_server():
		_strangers[peer] = Time.get_ticks_msec() * 0.001
		var line := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer)
		if line != null:
			# Loading a building takes a slow computer a while, and it does not answer meanwhile.
			line.set_timeout(32, 9000, 25000)
			# Do not hold back on places because somebody's computer answers slowly.
			line.throttle_configure(5000, 32, 0)


func _greet(peer: int, d: Dictionary) -> void:
	_strangers.erase(peer)
	var why := ""
	if d.get("v") != PROTOCOL or d.get("game") != version():
		why = "The host plays version %s of the game, and you have a different one." % version()
	elif not d.get("code") is String or d["code"] != code:
		why = "The site code is wrong."
	elif players.size() >= mini(MOST_PLAYERS, int(settings["crew"]) * 2):
		why = "Everybody on this site already has a colleague for every job. It is full."
	if why != "":
		_send(peer, Msg.REFUSED, {"why": why})
		# (Once that has got there.)
		get_tree().create_timer(1.0).timeout.connect(_throw_out.bind(peer))
		return
	_tokens[peer] = str(d.get("token", ""))
	players[peer] = _player(_unused_name(clean_name(d.get("name"))), 0 if team_size(0) < team_size(1) else 1)
	_tell_lobby()
	if state == State.PLAYING:
		_seat_late(peer)


func _unused_name(wanted: String) -> String:
	var out := wanted
	var n := 2
	while players.values().any(func(p: Dictionary) -> bool: return p["name"] == out):
		out = "%s %d" % [wanted.left(NAME_LENGTH - 2), n]
		n += 1
	return out


func team_size(team: int) -> int:
	return players.values().filter(func(p: Dictionary) -> bool: return p["team"] == team).size()


## Something this player has changed about themselves.
func change_me(what: Dictionary) -> void:
	if is_host():
		_change(1, what)
	elif is_client():
		_send(1, Msg.ME, what)


func _change(peer: int, what: Dictionary) -> void:
	if state != State.LOBBY:
		return
	var p: Dictionary = players[peer]
	if what.get("ready") is bool and peer != 1:
		p["ready"] = what["ready"]
	if what.get("team") is int and what["team"] in [0, 1] and what["team"] != p["team"] and team_size(what["team"]) < int(settings["crew"]):
		p["team"] = what["team"]
	_tell_lobby()


## Host: the next choice for one of the rules.
func next_setting(key: String) -> void:
	if not is_host() or state != State.LOBBY:
		return
	if key == "crew":
		var n: int = settings["crew"] % CREWS[-1] + 1
		while n < maxi(team_size(0), team_size(1)):
			n += 1
		settings["crew"] = n
	else:
		settings[key] = (int(settings[key]) + 1) % SHIFTS.size()
	_tell_lobby()


func _tell_lobby() -> void:
	for peer: int in players:
		if peer != 1:
			_send(peer, Msg.LOBBY, {"players": players, "settings": settings})
	lobby_changed.emit()


## Why the host cannot start yet, or "".
func waiting_for() -> String:
	if team_size(0) == 0 or team_size(1) == 0:
		return "Both companies need somebody."
	for peer: int in players:
		if peer != 1 and not players[peer]["ready"]:
			return "%s is not ready." % players[peer]["name"]
	return ""


# --- A match ------------------------------------------------------------------------------------

## Host: everybody gets a worker, and builds the same world.
func start_match(seed_ := randi()) -> bool:
	if not is_host() or waiting_for() != "" and state == State.LOBBY:
		return false
	var next := [0, 0]
	for peer: int in players:
		var p: Dictionary = players[peer]
		p["seat"] = int(p["team"]) * int(settings["crew"]) + int(next[p["team"]])
		next[p["team"]] += 1
		p["loaded"] = peer == 1
	_left.clear()
	_inputs.clear()
	_codecs.clear()
	acknowledged.clear()
	config = {"seed": seed_, "settings": settings.duplicate(), "names": _names()}
	state = State.PLAYING
	_loading = 0.0
	_tell_seats()
	for peer: int in players:
		if peer != 1:
			_send(peer, Msg.LOAD, config)
	load_requested.emit(config)
	return true


func _names() -> Dictionary:
	var out := {}
	for peer: int in players:
		if int(players[peer]["seat"]) >= 0:
			out[players[peer]["seat"]] = players[peer]["name"]
	return out


func _tell_seats() -> void:
	config["names"] = _names()
	for peer: int in players:
		if peer != 1:
			_send(peer, Msg.SEATS, {"players": players, "names": config["names"]})
	seats_changed.emit()


## Client: the world stands. `mark` is a sum over it, to be compared with the host's.
func say_loaded(mark: int) -> void:
	_send(1, Msg.LOADED, {"mark": mark})


func _check_in(peer: int, d: Dictionary) -> void:
	if d.get("mark") != config.get("mark"):
		_send(peer, Msg.REFUSED, {"why": "Your building is not the same as the host's. Both need the same version of the game."})
		get_tree().create_timer(1.0).timeout.connect(_throw_out.bind(peer))
		return
	# First everything that has happened so far, then whatever happens from now on.
	peer_ready.emit(peer)
	players[peer]["loaded"] = true


## Host: a free worker for somebody who comes in the middle of a match. Whoever was here before gets their own back.
func _seat_late(peer: int) -> void:
	var p: Dictionary = players[peer]
	var crew := int(config["settings"]["crew"])
	var before: Dictionary = _left.get(_tokens[peer], {})
	_left.erase(_tokens[peer])
	if not before.is_empty() and not _names().has(before["seat"]):
		p["seat"] = before["seat"]
		p["team"] = before["team"]
	else:
		for i in crew:
			if not _names().has(int(p["team"]) * crew + i):
				p["seat"] = int(p["team"]) * crew + i
				break
	_tell_seats()
	_send(peer, Msg.LOAD, config)
	tell(str(p["name"]) + " has clocked in.")


## Host: this player now plays another worker of the same crew.
func reseat(peer: int, seat: int) -> void:
	if players.has(peer):
		acknowledged.erase(seat)
		players[peer]["seat"] = seat
		_tell_seats()


func _on_disconnected(peer: int) -> void:
	if not multiplayer.is_server():
		return
	_strangers.erase(peer)
	_inputs.erase(peer)
	_codecs.erase(peer)
	_heard.erase(peer)
	if not players.has(peer):
		return
	var p: Dictionary = players[peer]
	players.erase(peer)
	if state == State.PLAYING:
		_left[_tokens.get(peer, "")] = {"seat": p["seat"], "team": p["team"]}
		_tell_seats()
		tell(str(p["name"]) + " has left the site.")
	_tokens.erase(peer)
	_tell_lobby()


## Host: a line for everybody to read.
func tell(text: String) -> void:
	for peer: int in players:
		if peer != 1:
			_send(peer, Msg.NOTE, {"text": text})
	note.emit(text)


## Host: ends the match for everybody and goes back to choosing sides.
func return_to_lobby() -> void:
	if not is_host():
		return
	state = State.LOBBY
	for peer: int in players:
		players[peer]["ready"] = peer == 1
		players[peer]["loaded"] = false
		if peer != 1:
			_send(peer, Msg.RETURN, {})
	_tell_lobby()
	back_to_lobby.emit()


## Client: asks the host for something that only the host can do.
func ask(what: String) -> void:
	if is_host():
		asked.emit(1, what)
	else:
		_send(1, Msg.ASK, {"what": what})


# --- What players press -------------------------------------------------------------------------

## Host: the world the inputs are for. `loose` is kept up to date by the sender: number -> loose body.
func feed(world: GameWorld, loose: Dictionary) -> void:
	_world = world
	_loose = loose


func _queue_input(peer: int, bytes: PackedByteArray) -> void:
	var tick := InputCodec.tick_of(bytes)
	var q: Array = _inputs.get_or_add(peer, [])
	if tick < 0 or (not q.is_empty() and tick <= InputCodec.tick_of(q[-1])):
		return
	q.append(bytes)
	if q.size() > QUEUE * 4:
		q.pop_front()


## One per tick, as they were made. If they pile up, two.
func _physics_process(_delta: float) -> void:
	if state != State.PLAYING or not is_instance_valid(_world) or not multiplayer.is_server():
		return
	for peer: int in _inputs:
		var q: Array = _inputs[peer]
		var seat: int = players[peer]["seat"] if players.has(peer) else -1
		if seat < 0 or seat >= _world.workers.size():
			q.clear()
			continue
		var codec: InputCodec = _codecs.get_or_add(peer, InputCodec.new())
		for i in 2 if q.size() > QUEUE else 1:
			if not q.is_empty():
				var bytes: PackedByteArray = q.pop_front()
				codec.read(bytes, _world.workers[seat].input, _world.building, _loose)
				acknowledged[seat] = InputCodec.tick_of(bytes)

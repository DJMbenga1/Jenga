class_name Sfx
extends Node
## Plays named sounds. "hit_wood" picks one of hit_wood_0..2 and varies pitch slightly.

const VOICES := 28

## Set on a host: relay.call([id, at, volume_db, pitch, gap]) for every sound with a place.
var relay: Callable

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _next: int = 0
var _next_flat: int = 0
var _last: Dictionary = {}
var _ambience: AudioStreamPlayer


func _ready() -> void:
	for f in ResourceLoader.list_directory("res://audio"):
		if f.ends_with(".wav"):
			var id := f.get_basename()
			var stream: AudioStream = load("res://audio/" + f)
			var base := id
			var tail := id.right(2)
			if tail.begins_with("_") and tail.right(1).is_valid_int():
				base = id.left(-2)
			(_streams.get_or_add(base, []) as Array).append(stream)
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.panning_strength = 0.6
		p.max_polyphony = 1
		add_child(p)
		_voices.append(p)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)
	_ambience = AudioStreamPlayer.new()
	if _streams.has("ambience"):
		_ambience.stream = _streams["ambience"][0]
		_ambience.volume_db = -20.0
		_ambience.finished.connect(_ambience.play)
		add_child(_ambience)
		_ambience.play()


## `gap` is the shortest time between two plays of the same sound, so a collapse stays readable.
func play(id: String, at: Vector3, volume_db := 0.0, pitch := 1.0, gap := 0.05) -> void:
	if not _allowed(id, gap):
		return
	if relay.is_valid():
		relay.call([id, at, volume_db, pitch, gap])
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = (_streams[id] as Array).pick_random()
	p.global_position = at
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()


func ui(id: String, volume_db := -4.0, pitch := 1.0) -> void:
	if not _allowed(id, 0.02):
		return
	var p := _flat[_next_flat]
	_next_flat = (_next_flat + 1) % _flat.size()
	p.stream = (_streams[id] as Array).pick_random()
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func _allowed(id: String, gap: float) -> bool:
	if not _streams.has(id):
		return false
	var now := Time.get_ticks_msec() * 0.001
	if now - float(_last.get(id, -10.0)) < gap:
		return false
	_last[id] = now
	return true

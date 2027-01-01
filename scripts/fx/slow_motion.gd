class_name SlowMotion
extends Node
## A held breath at the best moments: a blink when a charge goes off, a slow second when a whole section
## lets go. Only slows the clock everything runs on; nothing in the simulation depends on it.

const REST := 7.0

var enabled: bool = true
var _left: float = 0.0
var _depth: float = 1.0
var _rest: float = 0.0
var _last: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last = Time.get_ticks_msec()
	# Automatic tests count seconds.
	if DisplayServer.get_name() == "headless":
		enabled = false


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func watch(b: Building) -> void:
	b.exploded.connect(func(_at: Vector3, radius: float) -> void: hold(0.09 if radius < 6.0 else 0.14, 0.12, false))
	b.collapsed.connect(func(_at: Vector3, count: int) -> void:
		if count >= 14:
			hold(1.0, 0.3, true))


func hold(seconds: float, depth: float, long: bool) -> void:
	if not enabled or _left > 0.0 or (long and _rest > 0.0):
		return
	_left = seconds
	_depth = depth
	if long:
		_rest = REST


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var real := minf((now - _last) / 1000.0, 0.1)
	_last = now
	_rest -= real
	if get_tree().paused:
		return
	if _left > 0.0:
		_left -= real
		Engine.time_scale = _depth
	elif Engine.time_scale < 1.0:
		Engine.time_scale = minf(1.0, Engine.time_scale + real * 2.6)

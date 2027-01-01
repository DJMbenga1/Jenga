class_name IsoCamera
extends Camera3D
## Orthographic isometric camera: 90 degree turns, zoom, smooth follow, exterior and cinematic views.

enum Mode { FOLLOW, EXTERIOR, CINEMATIC }

const ZOOM_MIN := 7.0
const ZOOM_MAX := 46.0
const OVERVIEW_SIZE := 68.0
const OVERVIEW_HEIGHT := 25.0

var mode: Mode = Mode.EXTERIOR
var follow: Node3D
## Which quarter turn we are on. The building is viewed corner-on from each.
var quarter: int = 0
var zoom: float = 14.0
## Follow mode never shows less than this, however far the player zooms in.
var least_size: float = 0.0
## Looks down more, over the walls of a floor without its roof.
var steep: bool = false
var focus := Vector3(0, OVERVIEW_HEIGHT, 0)
var cinematic_focus := Vector3(0, OVERVIEW_HEIGHT, 0)
## Its shadow range follows the view, so close-ups keep crisp shadows.
var sun: DirectionalLight3D
var cinematic_size: float = 26.0
## Quarter turn that faces what the camera looks at, or -1 to keep the player's own.
var cinematic_quarter: int = -1

## The player has turned the view during this cinematic.
var hands_on: bool = false

var _yaw: float = PI * 0.25
var _pitch: float = deg_to_rad(33.0)
var _shake: float = 0.0


func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	near = 1.0
	far = 340.0
	size = OVERVIEW_SIZE
	_place()


func rotate_quarter(direction: int) -> void:
	if mode == Mode.CINEMATIC and cinematic_quarter >= 0:
		# Whoever turns the view by hand knows better.
		quarter = cinematic_quarter
		cinematic_quarter = -1
		hands_on = true
	quarter += direction


## The quarter turn from which a spot on the building's outside is seen best.
static func quarter_facing(out: Vector3, now: int) -> int:
	var best := posmod(now, 4)
	var most := Vector3(sin(PI * 0.25 + best * PI * 0.5), 0, cos(PI * 0.25 + best * PI * 0.5)).dot(out) + 0.2 * out.length()
	for q in 4:
		var seen := Vector3(sin(PI * 0.25 + q * PI * 0.5), 0, cos(PI * 0.25 + q * PI * 0.5)).dot(out)
		if seen > most:
			most = seen
			best = q
	return best


func zoom_by(steps: float) -> void:
	zoom = clampf(zoom * pow(1.12, steps), ZOOM_MIN, ZOOM_MAX)


func shake(amount: float) -> void:
	_shake = minf(1.0, _shake + amount)


## Horizontal direction from the scene towards the camera.
func toward_camera() -> Vector3:
	return Vector3(sin(_yaw), 0, cos(_yaw))


## Turns stick or WASD input (y up on screen) into a world direction.
func to_world(input: Vector2) -> Vector3:
	var back := toward_camera()
	var right := Vector3(back.z, 0, -back.x)
	return (right * input.x - back * input.y).limit_length(1.0)


func jump_to_target() -> void:
	_step(1000.0)


func _process(delta: float) -> void:
	_step(delta)


func _step(delta: float) -> void:
	var want_focus := Vector3(0, OVERVIEW_HEIGHT, 0)
	var want_size := OVERVIEW_SIZE
	var want_pitch := deg_to_rad(30.0)
	match mode:
		Mode.FOLLOW:
			if is_instance_valid(follow):
				want_focus = follow.global_position + Vector3(0, 0.9, 0)
			want_size = maxf(zoom, least_size)
			want_pitch = deg_to_rad(58.0 if steep else 38.0)
		Mode.EXTERIOR:
			want_size = maxf(zoom * 1.5, OVERVIEW_SIZE)
		Mode.CINEMATIC:
			want_focus = cinematic_focus
			want_size = cinematic_size
	var ease_move := 1.0 - exp(-(7.0 if mode == Mode.FOLLOW else 2.6) * delta)
	var directed := mode == Mode.CINEMATIC and cinematic_quarter >= 0
	var ease_turn := 1.0 - exp(-(2.2 if directed else 8.0) * delta)
	focus = focus.lerp(want_focus, ease_move)
	size = lerpf(size, want_size, 1.0 - exp(-(1.8 if directed else 5.0) * delta))
	_pitch = lerpf(_pitch, want_pitch, ease_turn)
	_yaw = lerp_angle(_yaw, PI * 0.25 + (cinematic_quarter if directed else quarter) * PI * 0.5, ease_turn)
	_shake = maxf(0.0, _shake - delta * 1.5)
	_place()


func _place() -> void:
	var back := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	var away := clampf(size * 1.1 + 45.0, 60.0, 150.0)
	global_position = focus + back * away
	if is_instance_valid(sun):
		sun.directional_shadow_max_distance = away + 30.0 + size * 0.9
	look_at(focus, Vector3.UP)
	if _shake > 0.0:
		var t := Time.get_ticks_msec() * 0.001
		var a := _shake * _shake * 0.3
		h_offset = sin(t * 61.0) * a
		v_offset = sin(t * 47.0 + 1.3) * a
	else:
		h_offset = 0.0
		v_offset = 0.0

class_name CrewMate
extends Node
## Steers an off-duty colleague while nobody plays them: follows the active worker's trail, takes the
## other end of heavy things and otherwise waits. Writes a WorkerInput like any other player would.

const STEP := 0.7
const KEEP := 1.9

var worker: Worker
var leader: Worker
var following: bool = false

var _trail: PackedVector3Array = []
var _stuck: float = 0.0
var _last := Vector3.ZERO


func call_over(to: Worker) -> void:
	leader = to
	following = true
	_trail.clear()
	_stuck = 0.0


func dismiss() -> void:
	following = false
	if is_instance_valid(worker):
		worker.input.move = Vector3.ZERO
		if is_instance_valid(worker.helping):
			worker.drop()


func _physics_process(delta: float) -> void:
	if not following or not is_instance_valid(leader) or not is_instance_valid(worker) or worker.controlled or worker.played:
		return
	var i := worker.input
	i.move = Vector3.ZERO
	i.run = false
	if worker.state in [Worker.State.TUMBLING, Worker.State.RISING, Worker.State.HOISTING, Worker.State.OPERATING] or leader.is_down() or worker.engine != "":
		return
	var lead := leader.global_position
	if leader.is_on_floor() and (_trail.is_empty() or _trail[-1].distance_to(lead) > STEP):
		_trail.append(lead)
		if _trail.size() > 220:
			_trail.remove_at(0)
	if is_instance_valid(worker.helping):
		return  # Held in place by the object until the leader puts it down.
	var load := leader.carried
	if is_instance_valid(load) and load.mass > Worker.LIFT_LIMIT_KG and load.helpers.is_empty() \
			and absf(lead.y - worker.global_position.y) < 1.5:
		var spot := load.helper_spot(worker)
		if _walk_towards(spot, 0.7, true):
			worker.facing = (load.global_position - worker.global_position).slide(Vector3.UP).normalized()
			worker.grab(load)
		_watch(delta)
		return
	var gap := lead - worker.global_position
	if Vector2(gap.x, gap.z).length() < KEEP and absf(gap.y) < 1.2:
		_trail.clear()
		_stuck = 0.0
		return
	while _trail.size() > 1 and _close(_trail[0]):
		_trail.remove_at(0)
	_walk_towards(_trail[0] if not _trail.is_empty() else lead, 0.35, gap.length() > 5.0)
	_watch(delta)


func _close(p: Vector3) -> bool:
	var d := p - worker.global_position
	return Vector2(d.x, d.z).length() < 0.55 and absf(d.y) < 1.1


func _walk_towards(p: Vector3, near: float, hurry: bool) -> bool:
	var to := p - worker.global_position
	to.y = 0.0
	if to.length() < near:
		return true
	worker.input.move = to.normalized()
	worker.input.run = hurry
	return false


## Hops over small obstacles. A colleague who cannot follow (elevators, ladders, leaps) takes the
## service entrance and turns up beside the leader.
func _watch(delta: float) -> void:
	if worker.global_position.distance_to(_last) > 0.5:
		_last = worker.global_position
		_stuck = 0.0
		return
	_stuck += delta
	if fmod(_stuck, 0.9) < delta and _stuck > 0.5:
		worker.input.jump = worker.lift == null
	if _stuck > 3.2 and leader.is_on_floor():
		for turn in 8:
			var spot := leader.global_position + Vector3(cos(turn * TAU / 8.0), 0, sin(turn * TAU / 8.0)) * 1.1 + Vector3(0, 0.1, 0)
			if worker._room_at(spot):
				worker.teleport(spot)
				worker.landed.emit(spot, 7.0)
				break
		_trail.clear()
		_stuck = 0.0

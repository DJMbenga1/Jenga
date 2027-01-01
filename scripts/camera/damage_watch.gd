class_name DamageWatch
extends Node
## Knows where it hurts. Collects what breaks during a turn, so that the camera can turn to the worst of it when
## the turn is over, and follow whatever comes down after that.

## How far apart two losses may lie to count as the same hole.
const SPAN := 8.0
const MEMORY := 2.2

var building: Building

## [position, weight, seconds] of everything lost this turn.
var _lost: Array = []
var _clock: float = 0.0
var _worst := {}
var _stale: bool = true


func setup(b: Building) -> void:
	building = b
	b.component_lost.connect(func(_l: String, value: int, structural: bool, at: Vector3, _k: String) -> void:
		note(at, value * (2.0 if structural else 0.4)))


func note(at: Vector3, weight: float) -> void:
	_lost.append([at, weight, _clock])
	_stale = true


func clear() -> void:
	_lost.clear()
	_stale = true


func _physics_process(delta: float) -> void:
	_clock += delta


## The heaviest cluster of damage of this turn: {"at", "size"}, or empty if nothing worth looking at broke.
func worst() -> Dictionary:
	if not _stale:
		return _worst
	_stale = false
	_worst = {}
	var top := _lost.duplicate()
	top.sort_custom(func(p: Array, q: Array) -> bool: return p[1] > q[1])
	top = top.slice(0, 120)
	var best := 60.0
	for a: Array in top:
		var sum := 0.0
		var at := Vector3.ZERO
		for b: Array in top:
			if (a[0] as Vector3).distance_to(b[0]) < SPAN:
				sum += b[1]
				at += (b[0] as Vector3) * float(b[1])
		if sum > best:
			best = sum
			var middle := at / sum
			var reach := 4.0
			for b: Array in top:
				if (a[0] as Vector3).distance_to(b[0]) < SPAN:
					reach = maxf(reach, middle.distance_to(b[0]))
			_worst = {"at": middle, "size": clampf(reach * 2.0 + 16.0, 26.0, 44.0)}
	return _worst


## What is coming down right now: {"at", "size"}, or empty while things are quiet.
func live() -> Dictionary:
	var sum := 0.0
	var at := Vector3.ZERO
	var low := Vector3.INF
	var high := -Vector3.INF
	for e: Array in _lost:
		if _clock - float(e[2]) < MEMORY:
			var w := float(e[1])
			sum += w
			at += (e[0] as Vector3) * w
			low = low.min(e[0])
			high = high.max(e[0])
	for b in building.loose:
		if b.sleeping or b is RubbleBody or b is Vehicle or b.mass < 1500.0 or b.pace().length() < 2.0:
			continue
		var w := minf(b.mass / 100.0, 200.0)
		sum += w
		at += b.global_position * w
		low = low.min(b.global_position)
		high = high.max(b.global_position)
	if sum < 80.0:
		return {}
	return {"at": at / sum, "size": clampf((high - low).length() * 0.9 + 18.0, 28.0, 66.0)}
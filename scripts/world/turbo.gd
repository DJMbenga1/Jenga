class_name Turbo
extends RefCounted
## A few seconds of far too much power, and then a few of far too little. Every machine has one.

var left: float = 0.0
var slump: float = 0.0

var _d: Dictionary = Tuning.equipment("turbo")


## False while it is burning or the engine has not got its breath back.
func fire() -> bool:
	if is_on() or is_spent():
		return false
	left = _d["seconds"]
	return true


func tick(delta: float) -> void:
	if left > 0.0:
		left -= delta
		if left <= 0.0:
			left = 0.0
			slump = _d["slump"]
	else:
		slump = maxf(0.0, slump - delta)


func is_on() -> bool:
	return left > 0.0


func is_spent() -> bool:
	return slump > 0.0


func reset() -> void:
	left = 0.0
	slump = 0.0


## `on` while it burns, `spent` while the engine recovers, otherwise 1.
func factor(on: String, spent: String) -> float:
	return float(_d[on]) if is_on() else (float(_d[spent]) if is_spent() else 1.0)

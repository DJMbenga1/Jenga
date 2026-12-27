class_name WorkerInput
extends RefCounted
## Everything a worker can be told to do in one physics tick. Produced by a keyboard, a test bot,
## or later a network peer. The worker never reads devices itself.

## World-space horizontal direction, length 0..1.
var move := Vector3.ZERO
var run: bool = false
var jump: bool = false
var climb_down: bool = false
var use: bool = false
var grab: bool = false
var throw: bool = false
## Press the button of whatever is at hand: calls an elevator.
var interact: bool = false
var tool_id: String = "hammer"
## What the player points at.
var aim_point := Vector3.ZERO
var aim_body: Node3D
var aim_normal := Vector3.UP
var aim_valid: bool = false


func clear_presses() -> void:
	jump = false
	grab = false
	throw = false
	interact = false

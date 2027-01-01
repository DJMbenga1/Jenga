class_name WinchLine
extends Node3D
## A hook, a cable, and a motor that does not know which end is going to move.

signal strained(at: Vector3)
signal snapped(at: Vector3)

var building: Building
var worker: Worker

var _d: Dictionary = Tuning.equipment("winch")
var _body: Node3D
var _local := Vector3.ZERO
var _left: float = 0.0
var _tick: float = 0.0
var _cable: MeshInstance3D
var _hook: MeshInstance3D
var _announced: bool = false


func hook(w: Worker, target: Node3D, at: Vector3) -> void:
	worker = w
	building = w.building
	_body = target
	_local = target.global_transform.affine_inverse() * at
	_left = _d["seconds"]
	building.incoming += 1
	_announced = true
	_cable = MeshInstance3D.new()
	_cable.mesh = MeshKit.new().cylinder(0.035, 1.0, Vector3.ZERO, Color("2a2530"), 0, 8).commit()
	add_child(_cable)
	_hook = MeshInstance3D.new()
	_hook.mesh = MeshKit.new().ball(Vector3.ONE * 0.16, Vector3.ZERO, Color("f5b82e"), 12).commit()
	add_child(_hook)


func _exit_tree() -> void:
	if _announced and is_instance_valid(building):
		building.incoming -= 1
	_announced = false


func anchor() -> Vector3:
	return _body.global_transform * _local


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	if not is_instance_valid(worker) or worker.state != Worker.State.NORMAL:
		queue_free()
		return
	if not is_instance_valid(_body) or _body.is_queued_for_deletion():
		_let_go()
		return
	_left -= delta
	_tick -= delta
	var at := anchor()
	var to := worker.chest() - at
	var pull := to.normalized()
	worker.facing = Vector3(-to.x, 0, -to.z).normalized() if Vector2(to.x, to.z).length() > 0.3 else worker.facing
	if _body is LooseBody:
		var b := _body as LooseBody
		var give := clampf(1400.0 / b.mass, 0.02, 1.0)
		b.sleeping = false
		b.apply_impulse((pull * float(_d["pull"]) * 2.4 + Vector3.UP * 5.0) * b.mass * give * delta, at - b.global_position)
		worker.tug = -pull * lerpf(5.5, 0.6, give)
		if to.length() < 2.2 or _left <= 0.0:
			queue_free()
			return
	else:
		worker.tug = -pull * 3.2 * clampf(to.length() - 1.6, 0.0, 1.0)
		if _tick <= 0.0:
			var m := (_body as MemberBody).member
			# The first bricks drop out beside the wall. Only what finally tears off comes flying.
			var last: bool = m.hp <= float(_d["damage"])
			if building.damage_member(m.id, _d["damage"], at, pull * (5.0 if last else 1.0)):
				_let_go()
				return
	if _tick <= 0.0:
		_tick = 0.1
		strained.emit(at)
	if _left <= 0.0:
		# Neither end moved. The cable did.
		snapped.emit(at)
		worker.knock(pull * 6.0 + Vector3.UP * 3.0, 1.3)
		queue_free()


## The far end came off: whoever was leaning on it sits down.
func _let_go() -> void:
	snapped.emit(_hook.global_position)
	worker.velocity += -worker.facing * 6.0 + Vector3.UP * 1.5
	queue_free()


func _process(_delta: float) -> void:
	if not is_instance_valid(_body) or not is_instance_valid(worker) or worker.visual == null:
		return
	var a := worker.visual.grip()
	var b := anchor()
	var line := b - a
	if line.length() < 0.1:
		return
	var up := line.normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	_cable.global_transform = Transform3D(Basis(side, up * line.length(), side.cross(up)), (a + b) * 0.5)
	_hook.global_position = b

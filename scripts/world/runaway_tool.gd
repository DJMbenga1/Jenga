class_name RunawayTool
extends PropBody
## A motor tool that has thrown its operator and carries on without. Picking it up switches it off.

signal rattled(at: Vector3)

const LIFE := 6.5

var _damage: float = 10.0
var _left: float = LIFE
var _tick: float = 0.0
var _hop: float = 0.0
var _ahead := Vector3.BACK
var _announced: bool = false


static func make(id: String, team: int, dir: Vector3) -> RunawayTool:
	var p := RunawayTool.new()
	var d := Tuning.equipment(id)
	p.item = "runaway"
	p.name = "runaway_" + id
	p.label = "RUNAWAY " + String(d["label"])
	p.size = Vector3(0.55, 0.9, 0.55)
	p.mass = 48.0
	p.max_hp = 0.0
	p.material_id = "steel"
	p._damage = float(d["damage"]) * (0.25 if id == "thumper" else 0.75)
	p._ahead = dir
	p._build(ToolArt.held(id, WorkerVisual.toy_material(team)))
	return p


func _ready() -> void:
	if building != null:
		building.incoming += 1
		_announced = true


func _exit_tree() -> void:
	_calm()


func _calm() -> void:
	if _announced and get_parent() is Building:
		(get_parent() as Building).incoming -= 1
	_announced = false


func is_running() -> bool:
	return _left > 0.0


func _physics_process(delta: float) -> void:
	if building == null:
		return
	_left -= delta
	if _left <= 0.0 or is_instance_valid(carrier):
		_left = minf(_left, 0.0)
		_calm()
		if _left < -5.0 and not is_instance_valid(carrier):
			building.remove_loose(self)
		return
	sleeping = false
	_tick -= delta
	_hop -= delta
	if _hop <= 0.0:
		_hop = randf_range(0.12, 0.24)
		_ahead = _ahead.rotated(Vector3.UP, randf_range(-0.9, 0.9))
		linear_velocity = Vector3(_ahead.x * 3.4, minf(linear_velocity.y + 2.6, 3.6), _ahead.z * 3.4)
		angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 9.0
	if _tick <= 0.0:
		_tick = 0.1
		rattled.emit(global_position)
		for s: Variant in supports.keys():
			if is_instance_valid(s) and s is MemberBody:
				building.damage_member((s as MemberBody).member.id, _damage, supports[s], _ahead)
		supports.clear()
		for w in building.workers:
			if w.global_position.distance_to(global_position) < 1.0 and _left < LIFE - 0.7:
				(w as Worker).knock(_ahead * 4.0 + Vector3.UP * 4.0, 1.1)

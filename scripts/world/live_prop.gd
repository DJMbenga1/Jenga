class_name LiveProp
extends PropBody
## Things with a mind of their own: a gas cylinder that has lost its valve, and THE BIG ONE.
## Both can be picked up, which is rarely the right decision.

signal hissing(at: Vector3)
signal ticking(at: Vector3, left: float)

var fuse: float = 6.0

var _d: Dictionary
var _age: float = 0.0
var _beat: float = 0.0
var _turn := Vector3.ZERO
var _count: Label3D
var _announced: bool = false


static func make(id: String, d := {}) -> LiveProp:
	var p := LiveProp.new()
	p._d = d if not d.is_empty() else Tuning.equipment(id)
	p.item = id
	p.name = id
	p.mass = p._d["mass"]
	p.max_hp = p._d["hp"]
	p.hp = p.max_hp
	p.label = p._d["label"]
	p.material_id = "steel"
	if p._d.has("radius"):
		p.blast = p._d
	p.fuse = p._d["fuse"]
	var k := MeshKit.new()
	if id == "gas":
		p.size = Vector3(0.62, 1.4, 0.62)
		ToolArt.gas(k, 1.12, Vector3.ZERO)
	elif id == "extinguisher":
		p.size = Vector3(0.36, 0.92, 0.36)
		FixtureArt.draw(k, id, p.size * 0.5, 0)
		k.enlarge(2.0)
	else:
		p.size = Vector3(1.25, 1.25, 1.25)
		k.ball(Vector3.ONE * 0.64, Vector3.ZERO, Color("241d24"), 28)
		k.cylinder(0.22, 0.2, Vector3(0, 0.66, 0), Color("56616e"), 0, 16)
		k.cylinder(0.035, 0.36, Vector3(0.04, 0.88, 0), Color("e9dcc4"), 0, 8, Basis(Vector3.BACK, -0.25))
		k.cylinder(0.655, 0.2, Vector3.ZERO, Color.WHITE, MeshKit.Pattern.HAZARD, 28)
	p._build(k.commit(), "" if id == "big" else "cylinder")
	p.angular_damp = 0.8
	if id == "big":
		p._count = Label3D.new()
		p._count.font = UiTheme.display_font()
		p._count.font_size = 120
		p._count.pixel_size = 0.008
		p._count.outline_size = 34
		p._count.outline_modulate = Color("241d24")
		p._count.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		p._count.no_depth_test = true
		p._count.top_level = true
		p.add_child(p._count)
	return p


func _ready() -> void:
	if building != null:
		_announced = true
		building.incoming += 1


func _exit_tree() -> void:
	if _announced and is_instance_valid(building):
		building.incoming -= 1
	elif _announced and get_parent() is Building:
		(get_parent() as Building).incoming -= 1
	_announced = false


func time_left() -> float:
	return maxf(0.0, fuse - _age)


func _physics_process(delta: float) -> void:
	if building == null:
		return
	_age += delta
	_beat -= delta
	if _age >= fuse:
		building.break_prop(self)
		return
	if item != "big":
		_jet()
		return
	var left := time_left()
	_count.text = str(ceili(left))
	_count.global_position = global_position + Vector3(0, 1.7, 0)
	_count.modulate = Color("fff2d6") if left > 3.0 else Color("ff5136")
	_count.scale = Vector3.ONE * (1.0 + 0.4 * fmod(left, 1.0))
	if _beat <= 0.0:
		_beat = clampf(left * 0.14, 0.12, 1.0)
		ticking.emit(global_position, left)


## Straight ahead at first. It loses interest in that quickly.
func _jet() -> void:
	if _age < float(_d["hiss"]):
		if _beat <= 0.0:
			_beat = 0.2
			hissing.emit(global_position)
		return
	sleeping = false
	if _beat <= 0.0:
		_beat = 0.16
		_turn = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 5.5
		hissing.emit(global_position - global_basis.y * 0.7)
	if is_instance_valid(carrier):
		# Holding on to it means going along.
		var w := carrier
		w.drop()
		w.knock(global_basis.y * 7.0 + Vector3.UP * 4.0, 1.6)
	apply_central_force((global_basis.y * float(_d["thrust"]) + Vector3.UP * 5.0) * mass)
	angular_velocity = angular_velocity.lerp(_turn, 0.12)
	linear_velocity = linear_velocity.limit_length(17.0)
	for w in building.workers:
		if w.global_position.distance_to(global_position) < 1.2 and linear_velocity.length() > 3.0:
			(w as Worker).knock(linear_velocity * 0.7 + Vector3.UP * 3.0, 1.4)

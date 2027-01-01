class_name CorporateAssistance
extends Node
## What the company sends when a team misses its quota. Everything here is announced first and then does
## its damage through ordinary physics; nothing decides beforehand what falls down.
## Texts and numbers are in data/assistance.json. To add a kind: an entry there and a branch in _deliver().

var world: GameWorld
var kinds: Array[String] = []
var level: int = 0
## Set to a kind to send that instead of drawing one (tests).
var forced: String = ""

var _growth: float = 1.0
## Things still to be sent: [seconds from now, Callable].
var _queue: Array = []
var _clock: float = 0.0
var _last: String = ""


static func data() -> Dictionary:
	return Tuning.file("assistance")


static func highest_level() -> int:
	var top := 0
	for k: String in data()["kinds"]:
		top = maxi(top, int(data()["kinds"][k]["level"]))
	return top


## Kinds a team may get at its `miss`-th missed quota.
static func kinds_at(miss: int) -> Array[String]:
	var out: Array[String] = []
	var want := mini(miss, highest_level())
	for k: String in data()["kinds"]:
		# Past the end of the list anything from the top two levels will do.
		var at := int(data()["kinds"][k]["level"])
		if at == want or (miss > highest_level() and at == want - 1):
			out.append(k)
	return out


## Chooses and marks. Returns the announcement.
func prepare(w: GameWorld, miss: int, turn: int) -> String:
	world = w
	level = miss
	world.collect_company_property()
	var extra := maxi(0, miss - highest_level())
	_growth = 1.0 + float(data()["growth_per_extra_level"]) * extra
	kinds = []
	if forced != "":
		kinds.append(forced)
	else:
		var choice := kinds_at(miss)
		choice.shuffle()
		if choice.size() > 1 and choice[0] == _last:
			choice.append(choice.pop_front())
		kinds.assign(choice.slice(0, 2 if extra > 0 else 1))
	_last = kinds[0]
	_queue = []
	_clock = 0.0
	for k in kinds:
		_deliver(k, data()["kinds"][k], turn)
	var line: String = data()["kinds"][kinds[0]]["line"]
	var reminders: Array = data()["reminders"]
	var nag: String = reminders[mini(miss - 1, reminders.size() - 1)]
	return "%s%s" % [line, "" if nag == "" else "\n" + nag]


func title() -> String:
	return " AND ".join(kinds.map(func(k: String) -> String: return data()["kinds"][k]["title"]))


## What the camera should show: [height it looks at, how much of the world it shows].
func framing() -> Vector2:
	return Vector2(14.0, 58.0) if kinds[0] == "bowling" else Vector2(33.0, 86.0)


func farewell() -> String:
	return data()["kinds"][kinds[0]]["after"]


## Everything has been sent. Whether it has landed is for the building to say.
func is_done() -> bool:
	return _queue.is_empty() and world.crane.intern <= 0.0


## Called every tick once the warning is over.
func run(delta: float) -> void:
	_clock += delta
	while not _queue.is_empty() and _queue[0][0] <= _clock:
		(_queue.pop_front()[1] as Callable).call()


func _send(at: float, what: Callable) -> void:
	_queue.append([at, what])
	_queue.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])


func _deliver(kind: String, d: Dictionary, turn: int) -> void:
	var warn := float(data()["telegraph_seconds"])
	var count := int(d.get("count", 1))
	var gap := float(d.get("interval", 0.5))
	match kind:
		"weight", "recital", "manager":
			for i in count:
				var at := world.drop_spot(turn + i * 3)
				world.mark_drop(at + Vector3(0, 0.08, 0), warn + 1.5 + i * gap, 1.0 if kind != "recital" else 0.6)
				var from := Vector3(at.x, float(d["height"]), at.z)
				_send(i * gap, _drop.bind(kind, from, d))
		"memo", "returns", "satellite":
			for i in count:
				var at := world.drop_spot(turn + i * 5)
				# Down through the roof, from over the street where everybody can see it coming.
				var way := Vector3(randf_range(-0.5, 0.5), -1.0, randf_range(-1.1, -0.7)).normalized()
				if kind == "memo":
					way = Vector3(0.75, -0.62, -0.45).normalized()
				elif kind == "satellite":
					way = Vector3(-0.55, -1.0, -0.4).normalized()
				world.mark_drop(at + Vector3(0, 0.08, 0), warn + 2.5 + i * gap, 1.0 if kind == "satellite" else 0.8)
				_send(i * gap, _launch.bind(kind, at, way, d))
		"intern":
			_send(0.0, func() -> void: world.crane.go_wild(float(d["seconds"]) * minf(_growth, 1.8)))
		"bowling":
			_set_up_bowling(d, turn)


func _own(p: PropBody) -> void:
	p.company = true
	world.building.add_loose(p)


# --- From above ---------------------------------------------------------------------------------

func _drop(kind: String, from: Vector3, d: Dictionary) -> void:
	match kind:
		"weight":
			world.drop_weight(from, _growth)
		"recital":
			_drop_piano(from, d)
		"manager":
			_drop_duck(from, d)


func _drop_piano(from: Vector3, d: Dictionary) -> void:
	var p := PropBody.new()
	p.item = "grand_piano"
	p.name = "grand_piano"
	p.label = "CONCERT GRAND"
	p.size = Vector3(3.0, 1.5, 3.6)
	p.mass = float(d["mass"]) * _growth
	p.max_hp = 900.0
	p.hp = 900.0
	p.material_id = "wood"
	p._build(piano_mesh())
	p.position = from
	p.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))
	_own(p)
	p.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.8
	var plays := [true]
	p.contact_monitor = true
	p.body_entered.connect(func(_b: Node) -> void:
		if plays[0]:
			plays[0] = false
			for note in 5:
				world.effects.sfx.play("ding", p.global_position, -3.0, [0.4, 0.5, 0.59, 0.67, 0.31][note], 0.0))


static func piano_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	var black := Color("2a2530")
	var red := Color("b3322a")
	k.box(Vector3(3.0, 0.55, 1.6), Vector3(0, 0.1, 0.9), black, MeshKit.Pattern.PLAIN, 0.1)
	k.box(Vector3(2.0, 0.55, 2.4), Vector3(-0.5, 0.1, -0.5), black, MeshKit.Pattern.PLAIN, 0.3)
	k.cylinder(0.95, 0.55, Vector3(-0.35, 0.1, -0.85), black, MeshKit.Pattern.PLAIN, 24)
	k.box(Vector3(2.5, 0.06, 2.3), Vector3(-0.1, 0.4, -0.3), Color("c98a45"), MeshKit.Pattern.PLAIN, 0.05)
	k.box(Vector3(2.7, 0.08, 2.7), Vector3(0.1, 1.0, -0.4), black, MeshKit.Pattern.PLAIN, 0.06, Basis(Vector3.BACK, 0.5))
	k.box(Vector3(0.07, 0.9, 0.07), Vector3(0.85, 0.8, 0.3), Color("f2c14b"), MeshKit.Pattern.PLAIN, 0.02, Basis(Vector3.BACK, 0.2))
	k.box(Vector3(2.7, 0.12, 0.42), Vector3(0, 0.32, 1.75), Color("fbf1dc"), MeshKit.Pattern.PLAIN, 0.02)
	for i in 14:
		if i % 7 not in [2, 6]:
			k.box(Vector3(0.09, 0.09, 0.26), Vector3(-1.2 + i * 0.187, 0.4, 1.66), black, MeshKit.Pattern.PLAIN, 0.01)
	k.box(Vector3(2.72, 0.05, 0.05), Vector3(0, 0.4, 1.5), red, MeshKit.Pattern.PLAIN, 0.01)
	k.box(Vector3(1.4, 0.7, 0.06), Vector3(0, 0.72, 1.2), black, MeshKit.Pattern.PLAIN, 0.03, Basis(Vector3.RIGHT, -0.25))
	k.box(Vector3(0.9, 0.5, 0.03), Vector3(0, 0.74, 1.26), Color("fbf1dc"), MeshKit.Pattern.PLAIN, 0.01, Basis(Vector3.RIGHT, -0.25))
	for at in [Vector3(-1.25, -0.45, 1.3), Vector3(1.25, -0.45, 1.3), Vector3(-0.35, -0.45, -1.2)]:
		k.cylinder(0.14, 0.7, at, black, MeshKit.Pattern.PLAIN, 12, Basis(), 0.09)
		k.ball(Vector3.ONE * 0.09, at - Vector3(0, 0.33, 0), Color("f2c14b"), 10)
	return k.commit()


## The inspector's superior: larger, heavier, and rubber all the same.
func _drop_duck(from: Vector3, d: Dictionary) -> void:
	var p := PropBody.new()
	var radius := 3.1
	p.item = "regional_inspector"
	p.name = "regional_inspector"
	p.label = "REGIONAL INSPECTOR"
	p.size = Vector3.ONE * radius * 2.0
	p.mass = float(d["mass"]) * _growth
	p.max_hp = 0.0
	p.material_id = "steel"
	_make_round(p, radius)
	p.setup_physics(0.5, 0.62, 16)
	p.angular_damp = 1.2
	# Heavy at the bottom, so it lands on its feet more often than not.
	p.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	p.center_of_mass = Vector3(0, -radius * 0.45, 0)
	p.crushing = true
	p.position = from
	p.rotation.y = randf() * TAU
	p.mesh = MeshInstance3D.new()
	p.add_child(p.mesh)
	var duck := Duck.new()
	duck.scale = Vector3.ONE * 4.6
	duck.position.y = -radius
	p.mesh.add_child(duck)
	duck.squeaked.connect(func(_x: float) -> void: world.effects.sfx.play("squeak", p.global_position, 3.0, 0.45, 0.1))
	p.contact_monitor = true
	p.body_entered.connect(func(_b: Node) -> void:
		if p.linear_velocity.length() > 3.0:
			world.effects.sfx.play("squeak", p.global_position, 4.0, 0.45, 0.35))
	_own(p)


static func _make_round(p: PropBody, radius: float) -> void:
	var cs := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = radius
	cs.shape = ball
	p.add_child(cs)
	p.collision_layer = Layers.WEIGHT | Layers.PICK
	p.collision_mask = Layers.ALL_BODIES & ~Layers.RUBBLE
	p.continuous_cd = true


# --- By air mail --------------------------------------------------------------------------------

func _launch(kind: String, at: Vector3, way: Vector3, d: Dictionary) -> void:
	var speed := float(d["speed"])
	var blast := {"radius": float(d["radius"]) * sqrt(_growth), "damage": float(d["damage"]) * _growth, "push": d["push"]}
	var from := at - way * speed * (2.6 if kind != "satellite" else 2.9)
	match kind:
		"memo":
			world.shoot(memo_mesh(), from, way * speed, blast, Vector3.ZERO, 1.6)
		"returns":
			world.shoot(copier_mesh(), from, way * speed, blast, Vector3(5.0, 3.0, 0), 0.5)
		"satellite":
			world.shoot(satellite_mesh(), from, way * speed, blast, Vector3(0.0, 2.2, 0), 3.0)
	world.effects.sfx.play("swing", at, 4.0, 0.35, 0.1)


## A cruise missile with a letter taped to it.
static func memo_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	var ahead := Basis(Vector3.RIGHT, PI * 0.5)
	k.cylinder(0.55, 4.2, Vector3.ZERO, Color("fbf1dc"), MeshKit.Pattern.PLAIN, 24, ahead)
	k.cylinder(0.55, 1.3, Vector3(0, 0, 2.7), Color("e8502e"), MeshKit.Pattern.PLAIN, 24, ahead, 0.06)
	k.cylinder(0.57, 0.3, Vector3(0, 0, 1.6), Color.WHITE, MeshKit.Pattern.HAZARD, 24, ahead)
	k.cylinder(0.5, 0.5, Vector3(0, 0, -2.3), Color("2a2530"), MeshKit.Pattern.PLAIN, 20, ahead, 0.36)
	for i in 4:
		var turn := Basis(Vector3.BACK, i * PI * 0.5 + PI * 0.25)
		k.box(Vector3(0.1, 1.1, 0.9), turn * Vector3(0, 0.85, 0) + Vector3(0, 0, -1.6), Color("e8502e"), MeshKit.Pattern.PLAIN, 0.03, turn)
	for side in [-1.0, 1.0]:
		k.box(Vector3(0.05, 0.85, 1.4), Vector3(side * 0.56, 0, 0.2), Color("f7e3a1"), MeshKit.Pattern.PLAIN, 0.01)
		k.ball(Vector3(0.04, 0.13, 0.13), Vector3(side * 0.6, 0, 0.2), Color("b3322a"), 10)
	return k.commit()


static func copier_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	var body := Color("e4dccb")
	k.box(Vector3(1.9, 1.7, 1.5), Vector3(0, -0.2, 0), body, MeshKit.Pattern.PLAIN, 0.12)
	k.box(Vector3(2.0, 0.24, 1.6), Vector3(0, 0.78, 0), Color("56616e"), MeshKit.Pattern.PLAIN, 0.06)
	k.box(Vector3(1.8, 0.1, 1.4), Vector3(0, 1.12, -0.25), body, MeshKit.Pattern.PLAIN, 0.04, Basis(Vector3.RIGHT, -0.5))
	for y in [-0.7, -0.25]:
		k.box(Vector3(1.6, 0.36, 0.08), Vector3(0, y, 0.76), Color("c9bfaa"), MeshKit.Pattern.PLAIN, 0.03)
		k.box(Vector3(0.5, 0.07, 0.08), Vector3(0, y, 0.82), Color("2a2530"), MeshKit.Pattern.PLAIN, 0.02)
	k.box(Vector3(0.7, 0.05, 1.0), Vector3(1.25, 0.35, 0), Color("fffaf0"), MeshKit.Pattern.PLAIN, 0.01)
	k.box(Vector3(0.5, 0.06, 0.3), Vector3(0.6, 0.93, 0.62), Color("6fe3b4"), MeshKit.Pattern.PLAIN, 0.02)
	k.ball(Vector3.ONE * 0.08, Vector3(0.15, 0.93, 0.65), Color("e8382f"), 10)
	return k.commit()


static func satellite_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	k.box(Vector3(2.2, 2.2, 2.8), Vector3.ZERO, Color("f2c14b"), MeshKit.Pattern.STEEL, 0.12)
	for side in [-1.0, 1.0]:
		k.box(Vector3(0.9, 0.14, 0.14), Vector3(side * 1.5, 0, 0), Color("8d9aa6"), MeshKit.Pattern.PLAIN, 0.02)
		for i in 3:
			k.box(Vector3(1.6, 0.08, 2.2), Vector3(side * (2.8 + i * 1.7), 0, 0), Color("2b5fae"), MeshKit.Pattern.TILE, 0.03)
	var ahead := Basis(Vector3.RIGHT, -PI * 0.5)
	k.cylinder(0.3, 0.7, Vector3(0, 0, -1.8), Color("fbf1dc"), MeshKit.Pattern.PLAIN, 24, ahead, 1.3)
	k.cylinder(0.05, 1.0, Vector3(0, 0, -2.3), Color("2a2530"), MeshKit.Pattern.PLAIN, 8, ahead)
	k.ball(Vector3.ONE * 0.14, Vector3(0, 0, -2.8), Color("e8382f"), 10)
	k.ball(Vector3(1.0, 1.0, 0.8), Vector3(0, 0, 1.6), Color("ff8a3c"), 18)
	return k.commit()


# --- Team building ------------------------------------------------------------------------------

## The pins go up during the warning; the ball comes over the street and in through the front wall.
func _set_up_bowling(d: Dictionary, turn: int) -> void:
	var r := float(d["radius"])
	# Between the street lamps, and clear of the goods hoist: both are bolted down and would stop anything.
	var lanes := [6.5, -6.5, 3.5, -3.5, 0.0].filter(func(x: float) -> bool:
		return world.lifts.all(func(l: Elevator) -> bool: return l.kind != "hoist" or absf(l.global_position.x - x) > r + 2.2))
	var lane: float = lanes[turn % lanes.size()]
	for i in 6:
		var row := 0 if i == 0 else (1 if i < 3 else 2)
		var slot: float = [0.0, -0.5, 0.5, -1.0, 0.0, 1.0][i]
		_stand_pin(Vector3(lane + slot * 2.3, 1.7, 18.6 - row * 1.6))
	world.mark_drop(Vector3(lane, 0.08, 22.5), 6.0, 1.0)
	_send(0.0, func() -> void:
		var p := PropBody.new()
		p.item = "team_builder"
		p.name = "team_builder"
		p.label = "TEAM BUILDER"
		p.size = Vector3.ONE * r * 2.0
		p.mass = float(d["mass"]) * _growth
		p.max_hp = 0.0
		p.material_id = "steel"
		_make_round(p, r)
		p.setup_physics(0.7, 0.05, 16)
		p.angular_damp = 0.05
		p.crushing = true
		p.mesh = MeshInstance3D.new()
		p.mesh.mesh = FurnitureArt.ball_mesh(r)
		p.add_child(p.mesh)
		# Lands in the yard, just short of the pins.
		p.position = Vector3(lane, 9.0, 52.0)
		_own(p)
		# A pin that has been hit flies off. Wedged underneath, it would stop the ball like a door stop.
		p.contact_monitor = true
		p.body_entered.connect(func(b: Node) -> void:
			if b is PropBody and b.item == "pin":
				p.add_collision_exception_with(b)
				var off: Vector3 = b.global_position - p.global_position
				b.linear_velocity = Vector3(off.x * 5.0 + randf_range(-3, 3), randf_range(7, 13), float(d["speed"]) * -0.5)
				b.angular_velocity = Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)))
		var speed := float(d["speed"]) * sqrt(_growth)
		p.linear_velocity = Vector3(0, -6.0, -speed)
		p.angular_velocity = Vector3(-speed / r, 0, 0)
		world.effects.sfx.play("groan", p.position, 4.0, 0.7))


func _stand_pin(at: Vector3) -> void:
	var p := PropBody.new()
	p.item = "pin"
	p.name = "pin"
	p.label = "PARTICIPANT"
	p.size = Vector3(1.0, 3.4, 1.0)
	p.mass = 160.0
	p.max_hp = 0.0
	p.material_id = "wood"
	var k := MeshKit.new()
	var white := Color("fbf1dc")
	k.cylinder(0.36, 0.7, Vector3(0, -1.35, 0), white, MeshKit.Pattern.PLAIN, 20, Basis(), 0.55)
	k.ball(Vector3(0.58, 0.95, 0.58), Vector3(0, -0.65, 0), white, 22)
	k.cylinder(0.42, 0.9, Vector3(0, 0.35, 0), white, MeshKit.Pattern.PLAIN, 20, Basis(), 0.24)
	k.cylinder(0.33, 0.1, Vector3(0, 0.45, 0), Color("e8382f"), MeshKit.Pattern.PLAIN, 20)
	k.cylinder(0.3, 0.1, Vector3(0, 0.65, 0), Color("e8382f"), MeshKit.Pattern.PLAIN, 20)
	k.ball(Vector3(0.36, 0.45, 0.36), Vector3(0, 1.2, 0), white, 20)
	p._build(k.commit())
	p.position = at
	_own(p)

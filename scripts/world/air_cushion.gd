class_name AirCushion
extends PropBody
## The site airbag. Whatever lands on it bounces: debris, furniture, colleagues. It takes a limited amount
## of that and then goes off itself.

signal bounced(at: Vector3, strength: float)
signal popped(at: Vector3)

var _limit: float = 1000.0
var _taken: float = 0.0
var _swell: float = 0.0
var _wobble: float = 0.0


static func make() -> AirCushion:
	var d := Tuning.equipment("cushion")
	var p := AirCushion.new()
	p.item = "cushion"
	p.name = "cushion"
	p.label = d["label"]
	p.size = Vector3(d["size"][0], d["size"][1], d["size"][2])
	p.mass = d["mass"]
	p.max_hp = 0.0
	p.material_id = "plaster"
	p._limit = d["limit"]
	var k := MeshKit.new()
	var s := p.size
	k.box(s, Vector3.ZERO, Color("2b9ac9"), 0, 0.42)
	k.box(Vector3(s.x * 0.62, 0.05, s.z * 0.62), Vector3(0, s.y * 0.5, 0), Color("fff2d6"), 0, 0.02)
	k.box(Vector3(s.x * 0.44, 0.06, 0.34), Vector3(0, s.y * 0.5 + 0.01, 0), Color("e8502e"), 0, 0.02)
	k.box(Vector3(0.34, 0.06, s.z * 0.44), Vector3(0, s.y * 0.5 + 0.01, 0), Color("e8502e"), 0, 0.02)
	for x in [-1.0, 1.0]:
		k.box(Vector3(0.1, s.y * 0.3, s.z * 0.8), Vector3(x * s.x * 0.5, 0, 0), Color("f5b82e"), 0, 0.04)
	p._build(k.commit())
	p.physics_material_override.bounce = 0.8
	p.angular_damp = 4.0
	return p


func _physics_process(delta: float) -> void:
	if _swell < 1.0:
		_swell = minf(1.0, _swell + delta * 2.6)
	_wobble = maxf(0.0, _wobble - delta * 1.8)
	var t := Time.get_ticks_msec() * 0.02
	var wide := lerpf(0.3, 1.0, ease(_swell, 0.3)) * (1.0 + sin(t) * 0.07 * _wobble)
	mesh.scale = Vector3(wide, lerpf(0.15, 1.0, _swell) * (1.0 - sin(t) * 0.16 * _wobble), wide)


## Returns the velocity something leaves with that arrived with `velocity`.
func absorb(at: Vector3, energy: float, velocity: Vector3) -> Vector3:
	_wobble = 1.0
	_taken += energy
	bounced.emit(at, velocity.length())
	if _taken > _limit and building != null:
		var b := building
		popped.emit(global_position)
		b.remove_loose(self)
	return Vector3(velocity.x * 0.8, absf(velocity.y) * 0.5, velocity.z * 0.8)

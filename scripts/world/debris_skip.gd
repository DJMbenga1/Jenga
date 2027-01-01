class_name DebrisSkip
extends StaticBody3D
## Where the excavator leaves what it has cleared away. Never quite full: somebody comes at night.

const SIZE := Vector3(2.5, 1.35, 4.8)

var kg: float = 0.0
var _heap: MeshInstance3D


func _ready() -> void:
	collision_layer = Layers.GROUND | Layers.PICK
	collision_mask = 0
	Elevator._add_box(self, [SIZE, Vector3(0, SIZE.y * 0.5, 0)])
	var k := MeshKit.new()
	var paint := Color("d98a2b")
	k.box(Vector3(SIZE.x, 0.12, SIZE.z), Vector3(0, 0.2, 0), paint.darkened(0.3), 0, 0.03)
	for x in [-1.0, 1.0]:
		k.box(Vector3(0.12, 1.2, SIZE.z), Vector3(x * (SIZE.x * 0.5 - 0.06), 0.75, 0), paint, 0, 0.04)
		for z in 4:
			k.box(Vector3(0.12, 1.1, 0.14), Vector3(x * (SIZE.x * 0.5 + 0.03), 0.72, -1.8 + z * 1.2), paint.darkened(0.15), 0, 0.02)
	for z in [-1.0, 1.0]:
		k.box(Vector3(SIZE.x, 1.2, 0.12), Vector3(0, 0.75, z * (SIZE.z * 0.5 - 0.06)), paint, 0, 0.04)
		k.box(Vector3(SIZE.x * 0.9, 0.24, 0.05), Vector3(0, 0.9, z * (SIZE.z * 0.5 + 0.01)), Color.WHITE, MeshKit.Pattern.HAZARD, 0.01)
	var m := MeshInstance3D.new()
	m.mesh = k.commit()
	add_child(m)
	_heap = MeshInstance3D.new()
	var h := MeshKit.new()
	for i in 26:
		var t := Basis(Vector3(sin(i * 1.7), cos(i * 2.3), sin(i * 0.9 + 1.0)).normalized(), i * 1.1)
		h.box(Vector3(0.7, 0.4, 0.55) * (0.7 + 0.12 * (i % 5)), Vector3(sin(i * 2.4) * 0.72, 0.1 * (i % 3), cos(i * 1.31) * 1.75),
				[Color("b9ada0"), Color("c8553d"), Color("a8a59c"), Color("c98a45")][i % 4], 0, 0.04, t)
	_heap.mesh = h.commit()
	_heap.position.y = 0.25
	add_child(_heap)
	for side in [-1.0, 1.0]:
		Toolbox.sign_on(self, "DEBRIS ONLY", Vector3(0, 0.62, side * (SIZE.z * 0.5 + 0.03)), 34, Site.INK, 0.0)
		var l := get_child(get_child_count() - 1) as Label3D
		l.rotation.y = 0.0 if side > 0.0 else PI


func takes(p: Vector3) -> bool:
	var local := to_local(p)
	return absf(local.x) < SIZE.x * 0.5 + 1.0 and absf(local.z) < SIZE.z * 0.5 + 1.0 and local.y > 0.2 and local.y < 6.0


func net_state() -> Array:
	return [kg]


func net_apply(s: Array) -> void:
	if kg != float(s[0]):
		fill(float(s[0]) - kg)


func become_puppet() -> void:
	pass


func fill(more: float) -> void:
	kg += more
	_heap.position.y = 0.25 + 0.85 * (1.0 - exp(-kg / 25000.0))

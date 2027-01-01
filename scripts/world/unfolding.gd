class_name Unfolding
extends Node
## A building in a bag, coming out of the bag. Puts back a whole section, a few pieces at a time and from the bottom up,
## each as soon as there is something to fasten it to. Then it touches up the cracks in the rest.

var world: GameWorld
## As GameWorld.section_spot() returns it.
var section: Dictionary

var _d: Dictionary = Tuning.equipment("rebuild")
var _todo: Array = []
var _wait: float = 0.0
var _placed: int = 0


func _ready() -> void:
	_todo = section["lost"].duplicate()
	var g := world.building.graph
	var from: Vector3 = section["center"]
	_todo.sort_custom(func(a: int, b: int) -> bool:
		var p := g.members[a].rest.origin
		var q := g.members[b].rest.origin
		return p.y + p.distance_to(from) * 0.1 < q.y + q.distance_to(from) * 0.1)
	world.building.incoming += 1


func _exit_tree() -> void:
	if is_instance_valid(world) and is_instance_valid(world.building):
		world.building.incoming -= 1


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or is_queued_for_deletion():
		return
	_wait = _d["every"]
	var g := world.building.graph
	var now := 0
	for id: int in _todo.duplicate():
		if now >= int(_d["pieces"]):
			return
		if g.can_rebuild(id):
			_todo.erase(id)
			_place(g.members[id])
			now += 1
	if now > 0:
		return
	for id: int in section["hurt"]:
		world.building.repair_member(id)
	world.effects.sfx.play("ding", section["center"], -2.0, 0.8)
	world.effects.mending(section["center"], 4.0)
	queue_free()


func _place(m: StructuralMember) -> void:
	# Rubble in the way becomes part of the mixture, and so do small pieces of building. Anything larger is
	# simply built around.
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = m.size
	q.shape = box
	q.transform = m.rest
	q.collision_mask = Layers.RUBBLE | Layers.LOOSE
	for hit in world.get_world_3d().direct_space_state.intersect_shape(q, 32):
		var other: Object = hit["collider"]
		if other is RubbleBody and (other as RubbleBody).building != null:
			world.building.grind(other)
		elif other is ClusterBody and (other as ClusterBody).building != null and (other as ClusterBody).member_ids.size() <= 2 \
				and not world.building._carries_platform(other):
			world.building.remove_loose(other)
	var body := world.building.rebuild_member(m.id)
	_let_out(m)
	_placed += 1
	body.mesh.scale = Vector3.ONE * 0.2
	body.mesh.create_tween().tween_property(body.mesh, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	world.effects.sfx.play("place", m.rest.origin, -3.0, 0.6 + minf(_placed * 0.025, 0.7), 0.03)
	world.effects.puff(m.rest.origin, 6, m.size.length() * 0.3, 1.0, Color("d9cdb8"))


## Nobody gets built in.
func _let_out(m: StructuralMember) -> void:
	for w in world.everybody:
		var local := m.rest.affine_inverse() * (w.global_position + Vector3(0, 0.7, 0))
		var half := m.size * 0.5 + Vector3(0.32, 0.6, 0.32)
		if absf(local.x) >= half.x or absf(local.y) >= half.y or absf(local.z) >= half.z:
			continue
		if m.kind in ["slab", "stair", "balcony"]:
			w.global_position.y = m.rest.origin.y + m.size.y * 0.5 + 0.04
			w.velocity.y = 4.0
			continue
		var side := Vector3.RIGHT if half.x - absf(local.x) < half.z - absf(local.z) else Vector3.BACK
		local += side * (signf(local.dot(side)) if local.dot(side) != 0.0 else 1.0) * (half.dot(side) - absf(local.dot(side)) + 0.03)
		w.global_position = m.rest * local - Vector3(0, 0.7, 0)

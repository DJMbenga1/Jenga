class_name SteelBeams
extends RefCounted
## The fixer's giant beams: raking shores from the yard up to the columns of one side of the building. They are
## components like any other, so the side they stand on really cannot lean over them while they hold.


## Which side of the building somebody in the yard stands on, as the way it faces. ZERO if they are not outside.
static func side_of(b: Building, p: Vector3) -> Vector3:
	var f := b.blueprint.footprint
	if p.y > 2.0 or f.has_point(Vector2(p.x, p.z)):
		return Vector3.ZERO
	var x := maxf(f.position.x - p.x, p.x - f.end.x)
	var z := maxf(f.position.y - p.z, p.z - f.end.y)
	return Vector3(signf(p.x), 0, 0) if x > z else Vector3(0, 0, signf(p.z))


## {"beams": [{"foot", "head", "column"}]}, or {"why": text}.
static func spot(world: GameWorld, w: Worker) -> Dictionary:
	var b := world.building
	var d := Tuning.equipment("girder")
	var out := side_of(b, w.global_position)
	if out == Vector3.ZERO:
		return {"why": "The beams stand in the yard. Go outside, to the side that needs them."}
	var f := b.blueprint.footprint
	var across := Vector3(out.z, 0, out.x).abs()
	var face := (f.end.x if out.x > 0 else -f.position.x) if out.x != 0.0 else (f.end.y if out.z > 0 else -f.position.y)
	for storey in range(int(d["storey"]), 0, -1):
		var columns: Array = b.graph.members.filter(func(m: StructuralMember) -> bool:
			return m.kind == "column" and m.level == storey and m.is_intact() and m.rest.origin.dot(out) > face - 1.2)
		columns.sort_custom(func(p: StructuralMember, q: StructuralMember) -> bool:
			return absf((p.rest.origin - w.global_position).dot(across)) < absf((q.rest.origin - w.global_position).dot(across)))
		var beams: Array = []
		for m: StructuralMember in columns:
			var head := m.rest.origin + Vector3(0, m.size.y * 0.3, 0) + out * (maxf(m.size.x, m.size.z) * 0.5 + 0.1)
			for far: float in d["out"]:
				var foot := Vector3(m.rest.origin.x, 0, m.rest.origin.z) - out * m.rest.origin.dot(out) + out * (face + far)
				if _free(world, foot, float(d["width"])):
					beams.append({"foot": foot, "head": head, "column": m.id})
					break
			if beams.size() >= int(d["beams"]):
				break
		if beams.size() >= mini(2, columns.size()) and not beams.is_empty():
			return {"beams": beams}
	return {"why": "There are no columns left on this side to hold up."}


static func _free(world: GameWorld, foot: Vector3, width: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = width * 0.6
	q.shape = ball
	q.transform = Transform3D(Basis(), foot + Vector3(0, width * 0.6 + 0.1, 0))
	q.collision_mask = Layers.GROUND
	return world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


static func set_up(world: GameWorld, w: Worker) -> bool:
	var where := spot(world, w)
	if where.has("why"):
		return false
	var d := Tuning.equipment("girder")
	var n := 0
	for beam: Dictionary in where["beams"]:
		var body := world.building.add_rake("girder", beam["column"], beam["foot"], beam["head"], d["width"], d["material"])
		body.mesh.position.y = 26.0
		var t := body.mesh.create_tween()
		t.tween_interval(n * 0.28)
		t.tween_property(body.mesh, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		var foot: Vector3 = beam["foot"]
		t.tween_callback(func() -> void:
			world.effects.sfx.play("hit_steel", foot, 3.0, 0.45)
			world.effects.puff(foot, 14, 1.8, 1.2)
			world.effects.shake.emit(0.45))
		for other in world.everybody:
			var to := other.body_position() - foot
			if to.length() < 1.6:
				other.knock(to.slide(Vector3.UP).normalized() * 5.0 + Vector3.UP * 4.0, 1.2)
		n += 1
	return true

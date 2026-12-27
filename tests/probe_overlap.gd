extends SceneTree
## Lists which kinds of member overlap in the intact layout. Overlaps deeper than the 0.1 m shrink of
## falling pieces make those pieces jam against each other.
## godot --headless --path . -s res://tests/probe_overlap.gd


func _init() -> void:
	var bp := BuildingBlueprint.load_building("apartment")
	var boxes: Array = []
	for m in bp.graph.members:
		for spec in MemberBody.shape_boxes(m):
			var xf := m.rest * Transform3D(Basis(), spec["offset"])
			boxes.append([m, xf * AABB(-(spec["size"] as Vector3) * 0.5, spec["size"])])
	var seen := {}
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			var a: StructuralMember = boxes[i][0]
			var b: StructuralMember = boxes[j][0]
			if a == b or a.host_id == b.id or b.host_id == a.id:
				continue
			var s: Vector3 = (boxes[i][1] as AABB).intersection(boxes[j][1]).size
			var depth := minf(s.x, minf(s.y, s.z))
			if depth > 0.02:
				var kinds := [a.kind, b.kind]
				kinds.sort()
				var key := "%s / %s" % kinds
				var e: Array = seen.get_or_add(key, [0, 0.0, "", Vector3.ZERO])
				e[0] += 1
				if depth > e[1]:
					e[1] = depth
					e[2] = "%s with %s" % [a.key, b.key]
					e[3] = s
	for key: String in seen:
		print("%-22s %4d pairs, deepest %.2f m  %s  %s" % [key, seen[key][0], seen[key][1], seen[key][2], seen[key][3]])
	print("done, %d boxes" % boxes.size())
	quit()

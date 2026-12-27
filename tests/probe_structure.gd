extends SceneTree
## Developer probe: prints utilisation of the intact apartment and after removing chosen members.
## godot --headless --path . -s res://tests/probe_structure.gd


func _init() -> void:
	var g := BuildingBlueprint.load_building("apartment").graph
	g.synchronous = true
	g.solve_now()
	var nodes := g.intact_count(true)
	print("members=%d solver_nodes=%d joints=%d" % [g.members.size(), nodes, g.joints.size()])
	print("standing value=%d" % g.standing_value())
	_report(g, "intact")
	for scenario in [
		["L0/column/11"], ["L0/column/00"], ["L0/column/10"],
		["L0/column/11", "L0/column/21"], ["L0/column/00", "L0/column/10"],
		["L2/column/11"], ["L2/column/00", "L2/column/01"],
		["L0/wall_south/0", "L0/wall_south/1", "L0/wall_west/2", "L0/wall_west/3"],
	]:
		var h := BuildingBlueprint.load_building("apartment").graph
		h.synchronous = true
		h.solve_now()
		var lost := [0]
		h.island_detached.connect(func(ids: PackedInt32Array) -> void: lost[0] += ids.size())
		for key in scenario:
			h.remove(h.find(key).id, StructuralMember.State.DESTROYED)
		h.solve_now()
		_report(h, "removed " + ", ".join(scenario))
		var steps := 0
		while not h.is_settled() and steps < 1200:
			h.tick(1.0 / 20.0)
			steps += 1
		print("    -> settled after %.1fs, detached=%d, overload failures=%d, intact=%d, duck up=%s" % [
				steps / 20.0, lost[0], h.failures_total, h.intact_count(),
				h.find("ROOF/duck_platform").is_intact()])
	quit()


func _report(g: StructureGraph, title: String) -> void:
	print("\n== %s  (%d iterations, %.1f ms, residual %.4f)" % [title, g.last_iterations,
			g.last_solve_ms, g.last_residual])
	var by_type: Dictionary = {}
	for j in g.joints:
		if j.broken:
			continue
		var level := g.members[j.b].level
		var k := "%s L%d" % [j.type, level]
		if not by_type.has(k) or by_type[k].utilisation < j.utilisation:
			by_type[k] = j
	var worst: Array = by_type.values()
	worst.sort_custom(func(p: StructuralJoint, q: StructuralJoint) -> bool:
		return p.utilisation > q.utilisation)
	for j: StructuralJoint in worst.slice(0, 9):
		print("  %.2f %-12s %-22s N=%7.1f V=%6.1f M=%6.1f" % [j.utilisation, j.type,
				g.members[j.b].key, j.axial, j.shear, j.moment])
	var top := g.find("ROOF/duck_platform")
	print("  duck moved %s" % ((top.displacement - top.rest_displacement) * 1000.0).snapped(Vector3.ONE * 0.1))

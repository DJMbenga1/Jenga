extends SceneTree
## Plays simulated matches on the structural graph alone (no falling-debris impacts, so real matches
## end sooner) and prints how many turns the duck survives.
## godot --headless --path . -s res://tests/balance_sweep.gd -- <strength,strength,...> <matches> [bombs]

const QUOTAS := [100, 150, 225, 325, 450, 600, 800, 800, 800, 800, 800, 800]
const FRAME := ["column_base", "column_beam", "beam_beam", "beam_slab", "slab_slab", "wall_base", "wall_top"]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var bombs := int(args[2]) if args.size() > 2 else 2
	for s in args[0].split(","):
		var turns := PackedInt32Array()
		var detail := ""
		for i in int(args[1]):
			seed(1000 + i)
			var r := _match(float(s), bombs)
			turns.append(r[0])
			detail += " %d(%d%%)" % [r[0], r[1]]
		var total := 0
		for t in turns:
			total += t
		print("strength %s: mean %.1f turns |%s" % [s, total / float(turns.size()), detail])
	quit()


func _match(strength: float, bombs: int) -> Array:
	var g := BuildingBlueprint.load_building("apartment").graph
	g.synchronous = true
	for j in g.joints:
		if FRAME.has(j.type):
			j.cap_compression *= strength
			j.cap_tension *= strength
			j.cap_shear *= strength
			j.cap_moment *= strength
	g.solve_now()
	var duck := g.find("ROOF/duck_platform")
	var start := g.intact_count(true)
	for turn in 24:
		var before := g.standing_value()
		for b in bombs:
			_bomb(g)
		var quota: int = QUOTAS[mini(turn / 2, QUOTAS.size() - 1)]
		var guard := 0
		while before - g.standing_value() < quota and guard < 40:
			guard += 1
			_smash(g)
		var steps := 0
		while not g.is_settled() and steps < 1500:
			g.tick(0.1)
			steps += 1
		if not duck.is_intact() and _duck_level(g) <= 2:
			return [turn + 1, 100 * g.intact_count(true) / start]
	return [24, 100 * g.intact_count(true) / start]


func _pick(g: StructureGraph) -> StructuralMember:
	while true:
		var m := g.members[randi() % g.members.size()]
		if m.is_intact() and m.host_id < 0 and m.kind != "platform":
			return m
	return null


func _bomb(g: StructureGraph) -> void:
	var c := _pick(g).rest.origin
	for m in g.members:
		if m.is_intact() and m.kind != "platform" and m.rest.origin.distance_to(c) < 1.5:
			g.remove(m.id, StructuralMember.State.DESTROYED)


func _smash(g: StructureGraph) -> void:
	for attempt in 30:
		var m := _pick(g)
		if m.kind in ["wall", "bearing", "partition"] or attempt > 25:
			g.remove(m.id, StructuralMember.State.DESTROYED)
			return


## Highest intact floor that would catch the duck platform.
func _duck_level(g: StructureGraph) -> int:
	for level in range(5, 0, -1):
		for key in ["21", "31", "22", "32"]:
			if g.find("L%d/slab/%s" % [level, key]).is_intact():
				return level
	return 0
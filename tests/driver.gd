class_name TestDriver
extends RefCounted
## Plays the real Main scene through WorkerInput, exactly as the keyboard would.

var tree: SceneTree
var main: Main
var shots: String = ""


func _init(t: SceneTree) -> void:
	tree = t


func boot() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	await frames(5)


func begin(sandbox: bool) -> void:
	main.start(sandbox)
	take_over()
	await frames(5)


## Stops the keyboard from overwriting scripted input.
func take_over() -> void:
	main.player.set_physics_process(false)
	main.player.set_process(false)


func worker() -> Worker:
	return main.game.active_worker


func frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func seconds(s: float) -> void:
	await frames(int(s * 60.0))


## Walks to a point. Returns false if it was not reached in time.
func walk_to(p: Vector3, limit := 7.0, run := false, near := 0.3) -> bool:
	var w := worker()
	var last := w.global_position
	for i in int(limit * 60.0):
		if i % 30 == 29:
			# Stuck on something: hop over it, as a player would.
			w.input.jump = w.global_position.distance_to(last) < 0.25
			last = w.global_position
		var to := p - w.global_position
		to.y = 0.0
		if to.length() < near:
			w.input.move = Vector3.ZERO
			return true
		w.input.move = to.normalized() * clampf(to.length() * 2.0, 0.35, 1.0)
		w.input.run = run
		await tree.physics_frame
	w.input.move = Vector3.ZERO
	return false


## From the yard, up the stairs to `level`. Returns the highest storey reached.
func climb_to(level: int) -> int:
	for p in [Vector3(-0.875, 0, 6.2), Vector3(-0.875, 0, 3.6), Vector3(0, 0, -1.2)]:
		if not await walk_to(p):
			return -1
	var reached := 0
	for l in level:
		if not await up_one():
			break
		reached += 1
	return reached


## From the hall of one floor to the hall of the next.
func up_one() -> bool:
	var start := worker().global_position.y
	for p in [Vector3(-2.75, 0, -1.2), Vector3(-2.75, 0, -3.27), Vector3(2.75, 0, -3.27), Vector3(2.75, 0, -1.2), Vector3(0, 0, -1.2)]:
		if not await walk_to(p):
			return false
	return worker().global_position.y > start + 2.5


## Aims at a member and swings until it breaks. Returns the number of blows, or -1.
func hammer(key: String, limit := 14.0) -> int:
	var b := main.world.building
	var m := b.graph.find(key)
	var w := worker()
	var start := m.hp
	w.input.tool_id = "hammer"
	for i in int(limit * 60.0):
		if not m.is_intact():
			w.input.use = false
			return roundi(start / 42.0)
		aim(b.body_of(m.id), w.chest())
		w.input.use = true
		await tree.physics_frame
	w.input.use = false
	return -1


## Points the worker's aim at the nearest spot of `body` seen from `from`.
func aim(body: Node3D, from: Vector3) -> void:
	var size := Vector3.ONE
	if body is MemberBody:
		size = (body as MemberBody).member.size
	elif body is PropBody:
		size = (body as PropBody).size
	var xf := body.global_transform
	var local := (xf.affine_inverse() * from).clamp(-size * 0.5, size * 0.5)
	var i := worker().input
	i.aim_body = body
	i.aim_point = xf * local
	i.aim_normal = (from - i.aim_point).normalized()
	i.aim_valid = true


func use(tool_id: String) -> void:
	var w := worker()
	w.input.tool_id = tool_id
	w.input.use = true
	await frames(2)
	w.input.use = false
	w.input.tool_id = "hammer"
	await frames(32)


func shot(title: String) -> void:
	if shots == "":
		return
	await tree.process_frame
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png("%s/%s.png" % [shots, title])

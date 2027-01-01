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
	for p in [Vector3(-1.75, 0, 12.4), Vector3(-1.75, 0, 7.2), Vector3(0, 0, -2.4)]:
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
	for p in [Vector3(-5.5, 0, -2.4), Vector3(-5.5, 0, -6.54), Vector3(5.5, 0, -6.54), Vector3(5.5, 0, -2.4), Vector3(0, 0, -2.4)]:
		if not await walk_to(p):
			return false
	return worker().global_position.y > start + 5.0


## From the yard into the goods hoist and up to `level`, then in through the door. Returns the storey reached.
func ride_to(level: int) -> int:
	var car: Elevator
	for l in main.world.lifts:
		if l.kind == "hoist":
			car = l
	var at := car.global_position
	if not await walk_to(Vector3(at.x - car.half - 1.0, 0, at.z - 0.8), 8.0):
		return -1
	for i in 120:
		if car.global_position.y < 0.05:
			break
		worker().input.interact = true
		await seconds(0.2)
	if not await walk_to(Vector3(at.x, 0, at.z - 0.8), 4.0) or worker().lift != car:
		return -1
	for i in level:
		worker().input.jump = true
		await seconds(0.1)
	for i in 90:
		if absf(car.global_position.y - level * 6.0) < 0.03:
			break
		await seconds(0.2)
	await walk_to(Vector3(at.x, 0, 7.0), 4.0)
	return roundi(worker().global_position.y / 6.0)


## Distance from the worker's chest to the nearest point of a member.
func gap_to(m: StructuralMember) -> float:
	var local := m.rest.affine_inverse() * worker().chest()
	return local.distance_to(local.clamp(-m.size * 0.5, m.size * 0.5))


## The intact member of the given kinds closest to the worker, or "" if none on this storey is within `reach`.
func nearest(kinds: Array, reach := 2.3) -> String:
	var best := reach
	var key := ""
	for m in main.world.building.graph.members:
		if m.is_intact() and m.kind in kinds and absf(m.rest.origin.y - worker().global_position.y - 3.0) < 2.0 and gap_to(m) < best:
			best = gap_to(m)
			key = m.key
	return key


## Hands the worker the crate a tool comes from, or the tool itself if anybody may carry it.
func equip(tool_id: String) -> void:
	if tool_id != "" and not worker().has_tool(tool_id):
		if not Tuning.may_carry(worker().role, tool_id):
			worker().set_role(Tuning.role_for(tool_id))
		worker().pocket(tool_id)
	worker().input.tool_id = tool_id


## Runs a motor tool at a member until it breaks. Returns the seconds it took, or -1.
func drill(key: String, limit := 14.0, tool_id := "drill") -> float:
	var b := main.world.building
	var m := b.graph.find(key)
	var w := worker()
	equip(tool_id)
	for i in int(limit * 60.0):
		if not m.is_intact():
			w.input.use = false
			w.input.move = Vector3.ZERO
			w.stop_engine()
			return i / 60.0
		aim(b.body_of(m.id), w.chest())
		# Lets the motor cool down in time, as a careful player would.
		if w.engine_heat() > 0.85:
			w.stop_engine()
		w.input.use = w.engine == ""
		# Leans against the pull of the motor.
		var to := w.input.aim_point - w.chest()
		to.y = 0.0
		w.input.move = to.normalized() * clampf((to.length() - 1.3) * 2.0, -1.0, 1.0)
		await tree.physics_frame
	w.input.use = false
	w.input.move = Vector3.ZERO
	w.stop_engine()
	return -1.0

## Points the worker's aim at the nearest spot of `body` seen from `from`.
func aim(body: Node3D, from: Vector3) -> void:
	var size := Vector3.ONE
	if body is MemberBody:
		size = (body as MemberBody).member.size
	elif body is PropBody:
		size = (body as PropBody).size
	var xf := body.global_transform
	var local := (xf.affine_inverse() * from).clamp(-size * 0.5, size * 0.5)
	if body is MemberBody:
		local = Fracture.nearest_left((body as MemberBody).member, xf.affine_inverse() * from)
	var i := worker().input
	i.aim_body = body
	i.aim_point = xf * local
	i.aim_normal = (from - i.aim_point).normalized()
	i.aim_valid = true


## Quick presses of the button.
func click(times: int) -> void:
	for i in times:
		worker().input.use = true
		await frames(3)
		worker().input.use = false
		await frames(4)


func use(tool_id: String) -> void:
	var w := worker()
	equip(tool_id)
	w.input.use = true
	await frames(2)
	w.input.use = false
	await frames(32)


func shot(title: String) -> void:
	if shots == "":
		return
	await tree.process_frame
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png("%s/%s.png" % [shots, title])

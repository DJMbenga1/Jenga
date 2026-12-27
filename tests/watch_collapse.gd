extends SceneTree
## Removes the given members in the sandbox and logs what the building does about it.
## godot --path . -s res://tests/watch_collapse.gd -- <output folder> <seconds> L0/column/00 L0/column/01 ...


func _init() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var d := TestDriver.new(self)
	d.shots = args[0]
	await d.boot()
	await d.begin(true)
	d.main.wide_view = true
	d.main._apply_view()
	await d.seconds(3.0)
	var world := d.main.world
	var b := world.building
	for key in args.slice(2):
		var m := b.graph.find(key)
		b.damage_member(m.id, 9999.0, m.rest.origin)
	var t0 := Time.get_ticks_msec()
	for s in int(args[1]):
		await d.seconds(1.0)
		print("game %2d s, real %4.1f s | standing %.2f strain %5.2f failures %3d solve %3.0f ms (%d it) | awake %3d loose %3d | duck %.2f settled %s motion %s" % [
				s + 1, (Time.get_ticks_msec() - t0) / 1000.0, world.standing_share(), b.graph.max_strain(),
				b.graph.failures_total, b.graph.last_solve_ms, b.graph.last_iterations, b.awake_count(), b.loose.size(),
				world.duck_height_ratio(), b.graph.is_settled(), b.has_major_motion()])
		if s % 3 == 0:
			await d.shot("c%02d" % s)
	quit()

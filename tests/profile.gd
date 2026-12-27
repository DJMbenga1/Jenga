extends SceneTree
## Measures frame times on this machine while the real game runs. Needs a window (no --headless).
## godot --path . -s res://tests/profile.gd

var d: TestDriver


func _init() -> void:
	_run()


## Samples `seconds` of play and prints average, 95th percentile and worst frame. The engine reports
## physics and process as the peak of the last second, so those two are not averages.
func sample(title: String, seconds: float) -> void:
	var frames := PackedFloat32Array()
	var physics := 0.0
	var process := 0.0
	var tick := 0.0
	var tick_worst := 0.0
	var gpu := 0.0
	var awake := 0
	var left := seconds
	var last := Time.get_ticks_usec()
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	while left > 0.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		left -= ms / 1000.0
		frames.append(ms)
		physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		process += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		var b := d.main.world.building
		tick += b.stats["tick_ms"]
		tick_worst = maxf(tick_worst, b.stats["tick_ms"])
		awake = maxi(awake, b.awake_count())
	var n := frames.size()
	var total := 0.0
	for f in frames:
		total += f
	frames.sort()
	print("%-26s avg %5.1f ms  p95 %5.1f  worst %6.1f | gpu %4.1f  peak physics %4.1f  peak process %4.1f  building tick %4.2f (worst %5.1f) | awake %d, loose %d, draws %d" % [
			title, total / n, frames[int(n * 0.95)], frames[-1], gpu / n, physics / n, process / n, tick / n, tick_worst,
			awake, d.main.world.building.loose.size(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	d = TestDriver.new(self)
	await d.boot()
	await d.seconds(2.0)
	await sample("title view", 3.0)
	await d.begin(true)
	await d.seconds(2.0)
	await sample("standing in the yard", 3.0)
	d.main.wide_view = true
	d.main._apply_view()
	await d.seconds(2.0)
	await sample("whole building in view", 3.0)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	await d.seconds(1.0)
	await sample("the same, maximised", 3.0)
	print("  maximised window is %s, 3D scale %.2f" % [root.size, root.scaling_3d_scale])
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	d.main.wide_view = false
	d.main._apply_view()
	await d.climb_to(2)
	await d.seconds(1.0)
	await sample("inside, floor 3", 3.0)
	var b := d.main.world.building
	b.explode(Vector3(-8.0, 8.0, 4.4), 3.6, 400.0, 9.0)
	await sample("one charge", 5.0)
	for key in ["L0/column/00", "L0/column/01", "L0/column/02", "L0/column/10", "L0/column/11", "L0/column/12"]:
		var m := b.graph.find(key)
		if m and m.is_intact():
			b.damage_member(m.id, 9999.0, m.rest.origin)
	await sample("collapse, first 4 s", 4.0)
	await sample("collapse, next 6 s", 6.0)
	print("standing %.2f, solve %.0f ms, failures %d, splits %d" % [d.main.world.standing_share(),
			b.graph.last_solve_ms, b.graph.failures_total, b.stats["splits"]])
	quit()

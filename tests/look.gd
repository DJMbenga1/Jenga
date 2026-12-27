extends SceneTree
## Renders the site and building to PNG without gameplay, for judging the art.
## godot --path . -s res://tests/look.gd -- <output folder>


func _init() -> void:
	_run()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var t0 := Time.get_ticks_msec()
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Site.new())
	var b := Building.new()
	world.add_child(b)
	b.setup(BuildingBlueprint.load_building("apartment"))
	var props := Furnisher.furnish(b)
	var duck := Duck.new()
	duck.position.y = 0.28
	duck.scale = Vector3.ONE * 2.0
	b.body_of(b.graph.find("ROOF/duck_platform").id).mesh.add_child(duck)
	var cam := IsoCamera.new()
	world.add_child(cam)
	cam.make_current()
	print("setup %d ms, props %d" % [Time.get_ticks_msec() - t0, props])
	for i in 90:
		await process_frame
	await _shot(out, "exterior")
	print("draw calls %d, fps %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), Engine.get_frames_per_second()])
	print("awake after settle: %d of %d, moved strain %.2f" % [b.awake_count(), b.loose.size(), b.graph.max_strain()])
	cam.mode = IsoCamera.Mode.CINEMATIC
	cam.cinematic_focus = Vector3(0, 50.6, 0)
	cam.cinematic_size = 12.0
	cam.jump_to_target()
	await _shot(out, "duck")
	for level in b.blueprint.storeys:
		for m in b.graph.members:
			var body := b.body_of(m.id)
			body.mesh.visible = m.level <= level
			if m.level == level and m.kind in ["wall", "bearing", "partition", "column", "window"]:
				if m.rest.origin.dot(cam.toward_camera()) > 0.5:
					body.mesh.visible = m.kind != "window"
					body.mesh.set_instance_shader_parameter("cut_y", level * 6.0 + 0.95)
				else:
					body.mesh.set_instance_shader_parameter("cut_y", 1000.0)
		for p in b.loose:
			p.visible = p.position.y < level * 6.0 + 5.4
		cam.cinematic_focus = Vector3(0, level * 6.0 + 1.0, 0)
		cam.cinematic_size = 26.0
		cam.jump_to_target()
		await _shot(out, "floor%d" % level)
	quit()


func _shot(folder: String, title: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, title])

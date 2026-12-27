class_name StructureDebug
extends CanvasLayer
## Development view (F3): strain colours, joints, foundation anchors, the inspected member's numbers
## and simulation cost. Never shown in normal play.

var world: GameWorld
var player: PlayerController
var active: bool = false

var _text: Label
var _lines: MeshInstance3D
var _clock: float = 0.0


func _ready() -> void:
	layer = 4
	visible = false
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.09, 0.12, 0.82), 4, 0, UiTheme.CHARCOAL, 10))
	panel.position = Vector2(22, 170)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	_text = UiTheme.label("", 15, UiTheme.PAPER, false)
	panel.add_child(_text)
	_lines = MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	_lines.material_override = mat
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func toggle() -> void:
	active = not active
	visible = active
	if active:
		if _lines.get_parent() == null:
			world.add_child(_lines)
	else:
		if _lines.get_parent():
			_lines.get_parent().remove_child(_lines)
		for id: int in world.building.bodies:
			(world.building.bodies[id] as MemberBody).mesh.set_instance_shader_parameter("overlay", Vector4.ZERO)
		for b in world.building.loose:
			if b is ClusterBody:
				_tint_cluster(b, Vector4.ZERO)


static func strain_color(s: float) -> Color:
	if s < 0.5:
		return Color("45b36b")
	if s < 0.75:
		return Color("f2d43c")
	if s < 0.95:
		return Color("f08a2c")
	return Color("e02c25")


func _process(delta: float) -> void:
	if not active or not is_instance_valid(world):
		return
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = 0.2
	for id: int in world.building.bodies:
		var body: MemberBody = world.building.bodies[id]
		if body.member.host_id < 0:
			var c := strain_color(body.member.strain)
			body.mesh.set_instance_shader_parameter("overlay", Vector4(c.r, c.g, c.b, 0.62))
	for b in world.building.loose:
		if b is ClusterBody:
			_tint_cluster(b, Vector4(0.6, 0.25, 0.85, 0.62))
	_draw_joints()
	_text.text = _describe()


func _tint_cluster(c: ClusterBody, tint: Vector4) -> void:
	for id: int in c.meshes:
		(c.meshes[id] as MeshInstance3D).set_instance_shader_parameter("overlay", tint)


func _draw_joints() -> void:
	var g := world.building.graph
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for j in g.joints:
		if j.broken:
			continue
		var color := strain_color(j.utilisation)
		var b := g.members[j.b].rest.origin
		if j.a == StructuralJoint.GROUND:
			color = Color("3aa0ff")
			for d: Vector3 in [Vector3(0.35, 0, 0), Vector3(0, 0, 0.35)]:
				im.surface_set_color(color)
				im.surface_add_vertex(j.position - d)
				im.surface_set_color(color)
				im.surface_add_vertex(j.position + d)
		else:
			im.surface_set_color(color)
			im.surface_add_vertex(g.members[j.a].rest.origin.lerp(j.position, 0.6))
			im.surface_set_color(color)
			im.surface_add_vertex(j.position)
		im.surface_set_color(color)
		im.surface_add_vertex(j.position)
		im.surface_set_color(color)
		im.surface_add_vertex(b.lerp(j.position, 0.6))
	im.surface_end()
	_lines.mesh = im


func _describe() -> String:
	var b := world.building
	var g := b.graph
	var out := "members %d   joints solved in %.0f ms (%d iterations, residual %.4f)\n" % [
			g.intact_count(), g.last_solve_ms, g.last_iterations, g.last_residual]
	out += "solves %d   overload failures %d   worst strain %.2f\n" % [g.solve_count, g.failures_total, g.max_strain()]
	out += "loose bodies %d   awake %d   rubble %d\n" % [b.loose.size(), b.awake_count(), b.stats["rubble"]]
	out += "building tick %.2f ms   load survey %.2f ms\n" % [b.stats["tick_ms"], b.stats["survey_ms"]]
	out += "physics frame %.1f ms   %d fps   draw calls %d\n" % [
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Engine.get_frames_per_second(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
	out += "green calm, yellow and orange strained, red failing, purple falling, blue foundation"
	if player.target.is_empty():
		return out
	var body: Variant = player.target.get("body")
	if is_instance_valid(body) and body is MemberBody:
		var m := (body as MemberBody).member
		out += "\n\n#%d  %s\n%s   %.0f kg   value %d\nhit points %.0f / %.0f   creep %.2f   strain %.2f\nresting load %.1f kN   deflection %.1f mm" % [
				m.id, m.key, m.label(), m.mass, m.value, m.hp, m.max_hp, m.creep, m.strain, m.live_force.length(),
				(m.displacement - m.rest_displacement).length() * 1000.0]
		for jid in m.joint_ids:
			var j := g.joints[jid]
			if not j.broken:
				var other := j.other(m.id)
				out += "\n  %.2f  %s  ->  %s   N %.0f  V %.0f kN  M %.0f kNm" % [j.utilisation, j.type,
						"FOUNDATION" if other < 0 else g.members[other].key, j.axial, j.shear, j.moment]
	return out

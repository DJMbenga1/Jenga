class_name PlayerController
extends Node
## Translates keyboard and mouse into WorkerInput and works out what the cursor points at.
## A network peer or a test bot can fill the same WorkerInput instead.

signal tool_selected(id: String)

var camera: IsoCamera
var cutaway: Cutaway
var worker: Worker
var enabled: bool = true
var tool_id: String = "hammer"
## {"body", "label", "value", "in_reach"} for the HUD, or empty.
var target: Dictionary = {}

var _highlighted: MeshInstance3D


func select_tool(id: String) -> void:
	if tool_id != id:
		tool_id = id
		tool_selected.emit(id)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.zoom_by(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.zoom_by(1.0)
		elif event.button_index == MOUSE_BUTTON_RIGHT and _ready_to_act():
			worker.input.throw = true
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_Q:
				camera.rotate_quarter(-1)
			KEY_E:
				camera.rotate_quarter(1)
			KEY_1:
				select_tool("hammer")
			KEY_2:
				select_tool("bomb")
			KEY_3:
				select_tool("ball")
			KEY_4:
				select_tool("jack")
			KEY_5:
				select_tool("brace")
			KEY_6:
				select_tool("strap")
			KEY_X:
				if _ready_to_act():
					worker.input.interact = true
			KEY_F:
				if _ready_to_act():
					worker.input.grab = true
			KEY_SPACE:
				if _ready_to_act():
					worker.input.jump = true


func _ready_to_act() -> bool:
	return enabled and is_instance_valid(worker)


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(worker):
		return
	var i := worker.input
	if not enabled:
		i.move = Vector3.ZERO
		i.use = false
		return
	var axis := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
	i.move = camera.to_world(axis.limit_length(1.0))
	i.run = Input.is_physical_key_pressed(KEY_SHIFT)
	i.climb_down = Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C)
	i.use = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and get_viewport().gui_get_hovered_control() == null
	i.tool_id = tool_id


func _process(_delta: float) -> void:
	if is_instance_valid(worker) and enabled:
		_aim()
	else:
		target = {}
	_highlight()


func _aim() -> void:
	var mouse := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	var space := camera.get_world_3d().direct_space_state
	var skip: Array[RID] = []
	var i := worker.input
	i.aim_valid = false
	i.aim_body = null
	target = {}
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 320.0, Layers.PICK)
	for attempt in 40:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var body: Node3D = hit["collider"]
		if cutaway.is_visible_at(body, hit["position"]):
			i.aim_valid = true
			i.aim_body = body
			i.aim_point = hit["position"]
			i.aim_normal = hit["normal"]
			break
		skip.append(hit["rid"])
	if not i.aim_valid:
		return
	target = describe(i.aim_body)
	if not target.is_empty():
		target["in_reach"] = worker.in_reach(i.aim_point, tool_id)


static func describe(body: Node3D) -> Dictionary:
	if body is MemberBody:
		var m := (body as MemberBody).member
		return {"body": body, "label": m.label(), "value": m.value, "mesh": (body as MemberBody).mesh}
	if body is PropBody:
		var p := body as PropBody
		return {"body": body, "label": p.label, "value": p.value, "mesh": p.mesh}
	if body is ClusterBody:
		var c := body as ClusterBody
		return {"body": body, "label": c.label, "value": 0, "mesh": c.meshes[c.member_ids[0]]}
	return {}


func _highlight() -> void:
	var want: MeshInstance3D = null
	if not target.is_empty() and target.get("in_reach", false) and is_instance_valid(target["mesh"]):
		want = target["mesh"]
	if want == _highlighted:
		return
	if is_instance_valid(_highlighted):
		_highlighted.set_instance_shader_parameter("overlay", Vector4.ZERO)
	_highlighted = want
	if want:
		want.set_instance_shader_parameter("overlay", Vector4(1.0, 0.86, 0.35, 0.22))

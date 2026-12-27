class_name Cutaway
extends Node
## Opens the building like a dollhouse around the viewed worker. Purely visual: colliders are
## untouched, only shader parameters and render layers change.

const HIDDEN_LAYER := 1 << 1
const NORMAL_LAYER := 1
const OPEN_SKY := 90.0
const STUB := 0.95
const FRONT_KINDS := ["wall", "bearing", "partition", "column", "window", "door"]

var building: Building
var camera: IsoCamera
var viewer: Worker
var lifts: Array[Elevator] = []
## Set false to show the whole exterior (detonation, inspection view).
var enabled: bool = true
## Storey the viewer is on, or -1 outside.
var level: int = -1

var _slice: float = OPEN_SKY
var _cuts: Dictionary = {}
var _hidden_loose: Dictionary = {}


## False where the picture has been cut away, so aiming passes through.
func is_visible_at(body: Node3D, point: Vector3) -> bool:
	if body is MemberBody:
		return point.y <= float(_cuts.get((body as MemberBody).member.id, 1000.0)) + 0.02 \
				and body.position.y < _slice + 1.6
	return not _hidden_loose.has(body)


func _process(delta: float) -> void:
	if building == null or building.graph == null:
		return
	_track_level()
	var h := building.blueprint.height
	var target := OPEN_SKY
	if enabled and level >= 0:
		target = level * h + h - building.blueprint.slab_t - building.blueprint.beam_d + 0.02
	var start := minf(_slice, building.blueprint.roof_height() + 6.0) if target < _slice else _slice
	_slice = lerpf(start, target, 1.0 - exp(-11.0 * delta))
	if absf(_slice - target) < 0.02:
		_slice = target
	_apply_members(delta)
	_apply_loose()
	_apply_lifts()


func _track_level() -> void:
	if viewer == null:
		level = -1
		return
	var p := viewer.body_position()
	var bp := building.blueprint
	if not bp.footprint.grow(0.35).has_point(Vector2(p.x, p.z)) or p.y > bp.roof_height() - 0.6:
		level = -1
		return
	var floor_y := p.y / bp.height
	if level < 0:
		level = clampi(int(floor_y + 0.15), 0, bp.storeys - 1)
	elif floor_y > level + 0.72:
		level = mini(level + 1, bp.storeys - 1)
	elif floor_y < level - 0.35:
		level = maxi(level - 1, 0)


func _apply_members(delta: float) -> void:
	var bp := building.blueprint
	var base := level * bp.height
	var toward := camera.toward_camera()
	var from := viewer.body_position() if viewer else Vector3.ZERO
	var active := enabled and level >= 0
	var center := Vector3.ZERO
	for id: int in building.bodies:
		var body: MemberBody = building.bodies[id]
		var m := body.member
		var bottom := m.rest.origin.y - m.size.y * 0.5
		var hide := bottom > _slice - 0.03 and m.kind != "stair"
		if m.kind == "stair":
			hide = active and m.level > level
		var want := 1000.0
		if not hide and active and m.level == level and m.kind in FRONT_KINDS:
			var o := m.rest.origin
			var ahead := (o - from).dot(toward) > -0.1
			var facade := (o - center).dot(toward) > 0.0 and _on_facade(o)
			if ahead or facade:
				want = base + STUB
				if m.kind == "window" or m.kind == "door":
					hide = true
		var cut := minf(want, _slice)
		var now: float = _cuts.get(id, 1000.0)
		if now < -50.0:
			# Was hidden: walls grow back from the floor, everything else is simply there again.
			now = bottom if m.kind in FRONT_KINDS else 1000.0
			_cuts[id] = now
		if want < 900.0 and now > base + bp.height:
			now = base + bp.height
		if want < 900.0:
			cut = maxf(cut, move_toward(now, cut, delta * 26.0))
		elif now < base + bp.height and active and m.level == level:
			cut = minf(cut, now + delta * 26.0)
		if cut > OPEN_SKY - 1.0:
			cut = 1000.0
		if m.kind == "stair" and not hide:
			cut = 1000.0
		if hide:
			_set_hidden(body.mesh, true)
			_cuts[id] = -100.0
			continue
		_set_hidden(body.mesh, false)
		if absf(cut - now) > 0.001 or cut < 900.0 and now >= 900.0:
			_cuts[id] = cut
			body.mesh.set_instance_shader_parameter("cut_y", cut)


## Rails and cars in front of the opened floor would stand in the picture, so they are cut as well.
func _apply_lifts() -> void:
	var active := enabled and level >= 0
	for l in lifts:
		if l.tower != null:
			var cut := 1000.0
			if active:
				cut = level * building.blueprint.height + STUB if l.out.dot(camera.toward_camera()) > 0.0 else _slice
			l.tower.set_instance_shader_parameter("cut_y", cut)
			l.tower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if not l.broken:
			l.visible = not active or l.global_position.y < level * building.blueprint.height + 1.0 or viewer.lift == l


func _on_facade(o: Vector3) -> bool:
	var f := building.blueprint.footprint
	return absf(o.x) > f.end.x - 0.8 or absf(o.z) > f.end.y - 0.8


func _set_hidden(node: MeshInstance3D, hidden: bool) -> void:
	var want := HIDDEN_LAYER if hidden else NORMAL_LAYER
	if node.layers == want:
		return
	node.layers = want
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if hidden \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if hidden:
		node.set_instance_shader_parameter("cut_y", 1000.0)
	for child in node.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).layers = want
		(child as MeshInstance3D).cast_shadow = node.cast_shadow


func _apply_loose() -> void:
	var f := building.blueprint.footprint.grow(2.0)
	for b in building.loose:
		var p := b.global_position
		var bottom := p.y - 0.4
		var hide := bottom > _slice - 0.4 and f.has_point(Vector2(p.x, p.z))
		if hide == _hidden_loose.has(b):
			continue
		if hide:
			_hidden_loose[b] = true
		else:
			_hidden_loose.erase(b)
		for child in b.get_children():
			if child is MeshInstance3D:
				_set_hidden(child, hide)
	for b: Variant in _hidden_loose.keys():
		if not is_instance_valid(b):
			_hidden_loose.erase(b)

class_name Cutaway
extends Node
## Takes the roof off the whole floor the viewed worker is on, and everything above it. The walls stay at full height, and
## nothing changes while walking about on one floor.
## Purely visual, done in shaders/see_through.gdshaderinc. Things stay where they are and go on carrying.
## The cut goes right over the tops of the walls.
const OVER := 0.03
## On the stairs it stays this far above their feet.
const HEAD := 2.3

var building: Building
var camera: IsoCamera
var viewer: Worker
## Set false to show the whole exterior (detonation, inspection view).
var enabled: bool = true
## Storey the viewer is on, or -1 outside.
var level: int = -1
## Stays true on a balcony or in a doorway.
var indoors: bool = false

var _away: float = 0.0
var _is_cut: bool = false
var _cut: float = 0.0
var _goal: float = 0.0
## Which height the pieces that are left out were chosen for.
var _skipped: float = -1.0
var _wait: float = 0.0


## Whether something is there to be seen, or has been taken away.
func is_visible_at(p: Vector3) -> bool:
	return not _is_cut or p.y <= _cut or not _bounds().has_point(Vector2(p.x, p.z))


func _bounds() -> Rect2:
	return building.blueprint.footprint.grow(3.3)


## Where pointing starts: on the cut, if the line from the camera crosses it over the building.
func start_of(from: Vector3, dir: Vector3) -> Vector3:
	if not _is_cut or from.y < _cut or dir.y > -0.01:
		return from
	var at := from + dir * ((from.y - _cut) / -dir.y)
	return at if _bounds().has_point(Vector2(at.x, at.z)) else from


func _on_stairs(at: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.5, 0), at - Vector3(0, 1.4, 0), Layers.MEMBER)
	var hit := building.get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and hit["collider"] is MemberBody and (hit["collider"] as MemberBody).member.kind == "stair"


## The roof is off, or on its way off.
func is_open() -> bool:
	return enabled and indoors and is_instance_valid(viewer) and viewer.state != Worker.State.OPERATING


func _take_off(wanted: bool, delta: float) -> void:
	var bp := building.blueprint
	var top := bp.roof_height() + 4.0
	if wanted:
		if level >= 0:
			var p := viewer.body_position()
			_goal = level * bp.height + bp.height - bp.slab_t - bp.beam_d + OVER
			if _on_stairs(p):
				_goal = maxf(_goal, p.y + HEAD)
		if not _is_cut:
			_is_cut = true
			_cut = top
		_cut = lerpf(_cut, _goal, 1.0 - exp(-8.0 * delta))
		if absf(_cut - _goal) < 0.01:
			_cut = _goal
	elif _is_cut:
		_cut = lerpf(_cut, top + 3.0, 1.0 - exp(-8.0 * delta))
		if _cut > top:
			_is_cut = false
	# What is wholly above only casts its shadow. Drawing it to throw every pixel away takes long.
	_wait -= delta
	var now := _cut if _is_cut else INF
	if now != _skipped and (_wait <= 0.0 or now > _skipped):
		_wait = 0.1
		_skipped = now
		_skip_above(now)


func _skip_above(height: float) -> void:
	var over := _bounds()
	for id: int in building.bodies:
		var b: MemberBody = building.bodies[id]
		var mesh := b.mesh
		if not is_instance_valid(mesh):
			continue
		var o := b.member.rest.origin
		var h := b.member.size * 0.5
		var r := b.member.rest.basis
		var tall := absf(r.x.y) * h.x + absf(r.y.y) * h.y + absf(r.z.y) * h.z + 0.12
		if b.member.kind == "beam":
			tall = 0.0  # Goes with the ceiling it carries.
		var gone := o.y - tall > height and over.has_point(Vector2(o.x, o.z))
		if gone and not mesh.has_meta("shadow"):
			mesh.set_meta("shadow", mesh.cast_shadow)
			if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				mesh.visible = false
			else:
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif not gone and mesh.has_meta("shadow"):
			mesh.cast_shadow = mesh.get_meta("shadow")
			mesh.visible = true
			mesh.remove_meta("shadow")


func _process(delta: float) -> void:
	if building == null or building.graph == null:
		return
	_track_level()
	# In at once, out only when they have really left, so a doorway or a balcony does not make it flap.
	if is_instance_valid(viewer):
		var p := viewer.body_position()
		var fp := building.blueprint.footprint
		if level >= 0:
			indoors = true
			_away = 0.0
		elif not fp.grow(2.2 if p.y > 3.0 else 0.8).has_point(Vector2(p.x, p.z)) or p.y > building.blueprint.roof_height() - 0.6:
			_away += delta
			if _away > 0.25:
				indoors = false
	_take_off(is_open(), delta)
	for w in building.workers:
		# Whoever stands on what has been taken away is away, too.
		w.visual.visible = w == viewer or is_visible_at(w.body_position() + Vector3(0, 0.3, 0))
	var b := _bounds()
	RenderingServer.global_shader_parameter_set("see_room_min", Vector4(b.position.x, 0, b.position.y, 1.0 if _is_cut else 0.0))
	RenderingServer.global_shader_parameter_set("see_room_max", Vector4(b.end.x, _cut, b.end.y, 0))
	RenderingServer.global_shader_parameter_set("see_dir", camera.global_basis.z)


## Underside of the floor above the viewer, or far away outside.
func ceiling() -> float:
	return (level + 1) * building.blueprint.height - building.blueprint.slab_t if level >= 0 else 1000.0


func _track_level() -> void:
	if not is_instance_valid(viewer):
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

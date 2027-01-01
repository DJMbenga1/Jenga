class_name FloorMap
extends RefCounted
## Where one can walk on a storey and in the yard, worked out from what stands there right now. A few places are looked
## at again every tick, and those where something has just changed come first.

const CELL := 0.5
const YARD := Rect2(-20.0, -12.0, 40.0, 36.0)
const INSIDE_ONLY := 1.0
## What one can step up or down between two cells.
const STEP := 0.55

var level: int = 0

var _star := AStar3D.new()
var _area: Rect2
var _w: int
var _h: int
var _base: float
var _space: PhysicsDirectSpaceState3D
var _next: int = 0
var _urgent: Dictionary = {}
var _ray := PhysicsRayQueryParameters3D.new()
var _fit := PhysicsShapeQueryParameters3D.new()
## 0 no, 1 floor, 2 stairs.
var _kind := PackedByteArray()


func setup(world: GameWorld, on: int) -> void:
	level = on
	var bp := world.building.blueprint
	_base = level * bp.height
	_area = YARD if level == 0 else bp.footprint.grow(INSIDE_ONLY)
	_space = world.get_world_3d().direct_space_state
	_w = int(_area.size.x / CELL) + 1
	_h = int(_area.size.y / CELL) + 1
	_kind.resize(_w * _h)
	_star.reserve_space(_w * _h)
	for i in _w * _h:
		_star.add_point(i, _flat(i))
		_star.set_point_disabled(i, true)
	_ray.collision_mask = Layers.SOLID
	var body := CapsuleShape3D.new()
	body.radius = Worker.RADIUS * 0.9
	body.height = Worker.HEIGHT * 0.9
	_fit.shape = body
	_fit.collision_mask = Layers.SOLID


func _flat(i: int) -> Vector3:
	return Vector3(_area.position.x + (i % _w) * CELL, _base, _area.position.y + (i / _w) * CELL)


## Looks at `n` more cells.
func refresh(n: int) -> void:
	for i: int in _urgent.keys():
		_look(i)
		_urgent.erase(i)
		n -= 1
		if n <= 0:
			return
	for k in n:
		_look(_next)
		_next = (_next + 1) % (_w * _h)


## Something has happened here.
func stir(at: Vector3, radius: float) -> void:
	if at.y < _base - 1.0 or at.y > _base + 7.0:
		return
	var c := _cell(at)
	var r := int(radius / CELL)
	for z in range(maxi(0, c.y - r), mini(_h, c.y + r + 1)):
		for x in range(maxi(0, c.x - r), mini(_w, c.x + r + 1)):
			_urgent[z * _w + x] = true


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(roundi((p.x - _area.position.x) / CELL), 0, _w - 1), clampi(roundi((p.z - _area.position.y) / CELL), 0, _h - 1))


func _look(i: int) -> void:
	var p := _flat(i)
	_ray.from = p + Vector3(0, 4.6, 0)
	_ray.to = p - Vector3(0, 0.6, 0)
	var hit := _space.intersect_ray(_ray)
	var kind := 0
	if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.5:
		var y: float = hit["position"].y
		var on: Variant = hit["collider"]
		var stairs: bool = on is MemberBody and (on as MemberBody).member.kind == "stair"
		if stairs or y < _base + 0.6:
			p.y = y
			_fit.transform = Transform3D(Basis(), p + Vector3(0, Worker.STEP_HEIGHT + Worker.HEIGHT * 0.5, 0))
			if _space.intersect_shape(_fit, 1).is_empty():
				kind = 2 if stairs else 1
	_kind[i] = kind
	_star.set_point_disabled(i, kind == 0)
	if kind == 0:
		return
	_star.set_point_position(i, p)
	var x := i % _w
	var z := i / _w
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if (dx == 0 and dz == 0) or x + dx < 0 or x + dx >= _w or z + dz < 0 or z + dz >= _h:
				continue
			var n: int = i + dx + dz * _w
			var open := _kind[n] > 0 and absf(_star.get_point_position(n).y - p.y) < STEP
			if open and dx != 0 and dz != 0:
				open = _kind[i + dx] > 0 and _kind[i + dz * _w] > 0  # Not through corners.
			if open != _star.are_points_connected(i, n):
				if open:
					_star.connect_points(i, n)
				else:
					_star.disconnect_points(i, n)


## The cell to stand on closest to a place, or -1.
func _near(p: Vector3) -> int:
	var c := _cell(p)
	for r in 7:
		var best := -1
		var gap := INF
		for z in range(maxi(0, c.y - r), mini(_h, c.y + r + 1)):
			for x in range(maxi(0, c.x - r), mini(_w, c.x + r + 1)):
				if maxi(absi(x - c.x), absi(z - c.y)) != r:
					continue
				var i := z * _w + x
				if _kind[i] > 0:
					var d := _star.get_point_position(i).distance_squared_to(p)
					if d < gap:
						gap = d
						best = i
		if best >= 0:
			return best
	return -1


func holds(p: Vector3) -> bool:
	return _area.has_point(Vector2(p.x, p.z))


## A place to stand near `p`, or `p` itself when there is none.
func spot(p: Vector3) -> Vector3:
	var i := _near(p)
	return _star.get_point_position(i) if i >= 0 else p


## The way there, as far as one gets. Empty when there is none.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := _near(from)
	var b := _near(to)
	if a < 0 or b < 0:
		return PackedVector3Array()
	return _star.get_point_path(a, b, true)


## The middle of the stairs, about `up` metres above the floor, or INF.
func on_stairs(up: float) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for i in _kind.size():
		if _kind[i] == 2 and absf(_star.get_point_position(i).y - _base - up) < 0.35:
			sum += _star.get_point_position(i)
			n += 1
	return sum / n if n > 0 else Vector3.INF
class_name TeamRoutes
extends Node3D
## Ways up and across that a fixer puts in: ladders, and harness lines to be hauled along. They carry only the
## company that paid for them, stay from round to round, and come down with whatever they are fastened to.

const LADDER_OUT := 0.42
## How far in from the ladder one lands.
const STEP_IN := 1.35

var world: GameWorld
## Harness lines: {"a", "b": where one stands at either end, "team", "hosts", "node"}. Shared with every worker.
var lines: Array = []
var _wait: float = 0.0


func setup(w: GameWorld) -> void:
	world = w


# --- Ladders ------------------------------------------------------------------------------------

## Where a ladder would go: {"foot", "top", "out", "hosts"}, or {"why": text}.
func ladder_spot(w: Worker) -> Dictionary:
	var dir := _towards(w)
	var hit := _ray(w.chest(), w.chest() + dir * 2.4, Layers.MEMBER | Layers.GROUND)
	var foot := w.global_position + dir * 1.0
	var out := -dir
	if not hit.is_empty() and absf((hit["normal"] as Vector3).y) < 0.3:
		out = (hit["normal"] as Vector3).slide(Vector3.UP).normalized()
		foot = Vector3(hit["position"].x, foot.y, hit["position"].z) + out * LADDER_OUT
	var ground := _ray(foot + Vector3(0, 0.6, 0), foot - Vector3(0, 1.4, 0), Layers.MEMBER | Layers.GROUND)
	if ground.is_empty() or ground["normal"].y < 0.8:
		return {"why": "There is nothing here to stand a ladder on."}
	foot = ground["position"]
	var height := world.building.blueprint.height
	var storeys := int(Tuning.equipment("ladder")["storeys"])
	var above := _ray(foot + Vector3(0, 0.3, 0), foot + Vector3(0, storeys * height + 1.5, 0), Layers.SOLID)
	var clear: float = 1000.0 if above.is_empty() else above["position"].y - foot.y
	var here := roundi(foot.y / height)
	for n in range(storeys, 0, -1):
		var top := (here + n) * height
		if top - foot.y + 1.2 > clear:
			continue
		var step := Vector3(foot.x, top, foot.z) - out * STEP_IN
		var landing := _ray(step + Vector3(0, 0.5, 0), step - Vector3(0, 0.5, 0), Layers.MEMBER | Layers.GROUND)
		if not landing.is_empty() and landing["normal"].y > 0.8:
			return {"foot": foot, "top": top, "out": out, "hosts": _hosts([ground["collider"], landing["collider"]])}
	if clear < height + 1.2:
		return {"why": "The ceiling is in the way. A ladder needs a hole or an outside wall."}
	return {"why": "There is no floor up there to climb to."}


func place_ladder(w: Worker) -> bool:
	var spot := ladder_spot(w)
	if spot.has("why"):
		return false
	spot["step"] = world.building.blueprint.height
	spot["team"] = w.team
	var long := float(spot["top"]) - (spot["foot"] as Vector3).y + 1.0
	var n := MeshInstance3D.new()
	n.mesh = ladder_mesh(long, UiTheme.TEAM_COLORS[w.team])
	add_child(n)
	var out: Vector3 = spot["out"]
	n.global_transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), (spot["foot"] as Vector3) - out * 0.3 + Vector3(0, long * 0.5, 0))
	# It telescopes, with a rattle.
	n.scale.y = 0.1
	n.create_tween().tween_property(n, "scale:y", 1.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	spot["node"] = n
	spot["long"] = long
	world.ladders.append(spot)
	world.effects.sfx.play("ratchet", spot["foot"], -2.0, 1.4)
	return true


static func ladder_mesh(long: float, color: Color) -> ArrayMesh:
	var k := MeshKit.new()
	for x in [-0.3, 0.3]:
		k.box(Vector3(0.08, long, 0.1), Vector3(x, 0, 0), color, 0, 0.02)
		k.box(Vector3(0.14, 0.1, 0.2), Vector3(x, -long * 0.5 + 0.05, 0), Site.INK, 0, 0.02)
	for i in int(long / 0.34):
		k.box(Vector3(0.56, 0.055, 0.07), Vector3(0, -long * 0.5 + 0.3 + i * 0.34, 0), Color("fff2d6"), 0, 0.015)
	return k.commit()


## What keeps somebody on a ladder at height `y` from stepping in there: "" if nothing does. Windows do not count.
func way_in(l: Dictionary, y: float) -> Dictionary:
	var foot: Vector3 = l["foot"]
	var to := Vector3(foot.x, y, foot.z) - (l["out"] as Vector3) * STEP_IN
	var floor_ := _ray(to + Vector3(0, 0.5, 0), to - Vector3(0, 0.6, 0), Layers.MEMBER | Layers.GROUND)
	if floor_.is_empty():
		return {"why": "no floor"}
	var glass: Array[int] = []
	var sill := false
	for h in [0.35, 1.7]:
		var from := Vector3(foot.x, y + h, foot.z)
		var skip: Array[RID] = []
		for attempt in 3:
			var q := PhysicsRayQueryParameters3D.create(from, to + Vector3(0, h, 0), Layers.MEMBER)
			q.exclude = skip
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty():
				break
			var m := (hit["collider"] as MemberBody).member if hit["collider"] is MemberBody else null
			if m != null and m.kind in ["window", "door", "railing"]:
				glass.append(m.id)
				skip.append(hit["rid"])
				continue
			if h < 1.0:
				sill = true  # Low enough to climb over.
				break
			return {"why": "wall"}
	return {"to": to + Vector3(0, 0.05, 0), "glass": glass, "over": sill}


# --- Harness lines ------------------------------------------------------------------------------

## Where a line would run: {"a", "b", "hosts"}, or {"why": text}.
func line_spot(w: Worker) -> Dictionary:
	var i := w.input
	if not i.aim_valid:
		return {"why": "Point at where the line should end."}
	var d := Tuning.equipment("harness")
	var under := _ray(w.global_position + Vector3(0, 0.4, 0), w.global_position - Vector3(0, 0.7, 0), Layers.MEMBER | Layers.GROUND)
	if under.is_empty():
		return {"why": "Stand on something first."}
	var b := i.aim_point + i.aim_normal.slide(Vector3.UP).normalized() * 0.7 if i.aim_normal.y < 0.7 else i.aim_point
	var ground := _ray(b + Vector3(0, 0.4, 0), b - Vector3(0, 5.8, 0), Layers.MEMBER | Layers.GROUND)
	if ground.is_empty() or ground["normal"].y < 0.7:
		return {"why": "There is nothing to stand on over there."}
	b = (ground["position"] as Vector3) + Vector3(0, 0.05, 0)
	var a := w.global_position
	if a.distance_to(b) < 3.0:
		return {"why": "That is close enough to walk."}
	if a.distance_to(b) > float(d["reach"]):
		return {"why": "The line is only %d metres long." % int(d["reach"])}
	var path := _over_the_edge(a, b)
	for n in path.size() - 1:
		for up: float in [0.35, 1.75]:
			if not _ray(path[n] + Vector3(0, up, 0), path[n + 1] + Vector3(0, up, 0), Layers.MEMBER | Layers.GROUND).is_empty():
				return {"why": "Something is in the way of the line."}
	return {"a": a, "b": b, "path": path, "hosts": _hosts([under["collider"], ground["collider"]])}


## Riders hang below the line, so it has to be level with the upper floor before it gets to its edge.
func _over_the_edge(a: Vector3, b: Vector3) -> PackedVector3Array:
	if absf(a.y - b.y) < 1.0:
		return PackedVector3Array([a, b])
	var high := a if a.y > b.y else b
	var out := ((a if a.y < b.y else b) - high).slide(Vector3.UP)
	var far := out.length()
	out = out.normalized()
	var s := 0.0
	while s < far and not _ray(high + out * s + Vector3(0, 0.4, 0), high + out * s - Vector3(0, 0.7, 0), Layers.MEMBER | Layers.GROUND).is_empty():
		s += 0.25
	return PackedVector3Array([a, high + out * minf(s + 0.5, far) + Vector3(0, 0.12, 0), b])


static func path_length(path: PackedVector3Array) -> float:
	var sum := 0.0
	for i in path.size() - 1:
		sum += path[i].distance_to(path[i + 1])
	return sum


## The point `s` metres along a line.
static func along(path: PackedVector3Array, s: float) -> Vector3:
	for i in path.size() - 1:
		var part := path[i].distance_to(path[i + 1])
		if s <= part and part > 0.0:
			return path[i].lerp(path[i + 1], maxf(0.0, s) / part)
		s -= part
	return path[-1]


func place_line(w: Worker) -> bool:
	var spot := line_spot(w)
	if spot.has("why"):
		return false
	spot["team"] = w.team
	var color: Color = UiTheme.TEAM_COLORS[w.team]
	var n := Node3D.new()
	add_child(n)
	var k := MeshKit.new()
	var from: Vector3 = spot["a"]
	var to: Vector3 = spot["b"]
	for end: Vector3 in [from, to]:
		k.cylinder(0.05, 2.1, end + Vector3(0, 1.05, 0), Site.INK, 0, 10)
		k.cylinder(0.26, 0.08, end + Vector3(0, 0.04, 0), color, 0, 16)
		k.ball(Vector3.ONE * 0.13, end + Vector3(0, 2.12, 0), Color("f5b82e"), 12)
	var path: PackedVector3Array = spot["path"]
	for i in path.size() - 1:
		var way := path[i + 1] - path[i]
		if way.length() > 0.05:
			k.cylinder(0.035, way.length(), (path[i] + path[i + 1]) * 0.5 + Vector3(0, 2.05, 0), color, 0, 8, Basis(Quaternion(Vector3.UP, way.normalized())))
	var m := MeshInstance3D.new()
	m.mesh = k.commit()
	n.add_child(m)
	spot["node"] = n
	lines.append(spot)
	world.effects.sfx.play("swing", from, 0.0, 1.5)
	world.effects.sfx.play("hit_steel", to, -4.0, 1.5)
	return true


# --- Coming down --------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.2
	for l: Dictionary in world.ladders.filter(func(e: Dictionary) -> bool: return e.has("team")):
		if not _held(l):
			l["gone"] = true
			world.ladders.erase(l)
			_drop_ladder(l)
	for l: Dictionary in lines.duplicate():
		if not _held(l):
			l["gone"] = true
			lines.erase(l)
			(l["node"] as Node3D).queue_free()
			world.effects.sfx.play("swing", l["a"], -2.0, 1.8)
			world.effects.chips((l["a"] as Vector3).lerp(l["b"], 0.5), 6, UiTheme.TEAM_COLORS[l["team"]])


func _held(l: Dictionary) -> bool:
	for id: int in l["hosts"]:
		if not world.building.graph.members[id].is_intact():
			return false
	return true


func _drop_ladder(l: Dictionary) -> void:
	var n: MeshInstance3D = l["node"]
	var p := PropBody.new()
	p.item = "ladder"
	p.name = "ladder"
	p.label = "LADDER"
	p.size = Vector3(0.7, l["long"], 0.14)
	p.mass = Tuning.equipment("ladder")["mass"]
	p.max_hp = 25.0
	p.hp = p.max_hp
	p.material_id = "steel"
	p._build(n.mesh as ArrayMesh)
	p.transform = n.global_transform.orthonormalized()
	n.queue_free()
	world.building.add_loose(p)
	p.angular_velocity = p.basis.x * 0.8


# --- Helpers ------------------------------------------------------------------------------------

func _towards(w: Worker) -> Vector3:
	var to := (w.input.aim_point - w.global_position).slide(Vector3.UP)
	return to.normalized() if w.input.aim_valid and to.length() > 0.3 else w.facing


func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


static func _hosts(bodies: Array) -> Array[int]:
	var out: Array[int] = []
	for b: Object in bodies:
		if b is MemberBody:
			out.append((b as MemberBody).member.id)
	return out

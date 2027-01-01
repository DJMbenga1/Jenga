class_name Effects
extends Node3D
## Dust, chips, fire, sparks, burst cables and their sounds. Listens to the building; changes nothing in it.

signal shake(amount: float)
## Something hot enough to light gas. `electric`: sparks from a cable or from steel on steel.
signal flared(at: Vector3, electric: bool)

const MAX_BURSTS := 80
const DUST := Color("e2d3b8")
const WET_ROOMS := ["kitchen", "bathroom", "laundry"]

var sfx: Sfx
## Set on a host: relay.call(what, args) for everything somebody asks for here, so that others see it too.
var relay: Callable
## Above zero while this only reacts to what the building did. That happens on every computer by itself.
var inside: int = 0
var _live: int = 0
var _puff_mesh: SphereMesh
var _fire_mesh: SphereMesh
var _chip_mesh: BoxMesh
var _spark_mesh: BoxMesh
var _drop_mesh: SphereMesh
var _sheet_mesh: BoxMesh
var _groan_wait: float = 0.0
var _trickle_wait: float = 0.0
var _utilities: int = 0
var _footprint := Rect2()
var _building: Building


func _ready() -> void:
	var shader: Shader = load("res://shaders/dust.gdshader")
	_puff_mesh = _cloud(shader, 0.0)
	_fire_mesh = _cloud(shader, 1.0)
	_chip_mesh = _bit(Vector3(0.19, 0.12, 0.15), 0.0)
	_spark_mesh = _bit(Vector3(0.05, 0.05, 0.22), 5.0)
	_sheet_mesh = _bit(Vector3(0.34, 0.015, 0.24), 0.0)
	_drop_mesh = SphereMesh.new()
	_drop_mesh.radius = 0.09
	_drop_mesh.height = 0.26
	_drop_mesh.radial_segments = 6
	_drop_mesh.rings = 3
	var wet := StandardMaterial3D.new()
	wet.vertex_color_use_as_albedo = true
	wet.vertex_color_is_srgb = true
	wet.roughness = 0.1
	wet.emission_enabled = true
	wet.emission = Color(0.1, 0.22, 0.28)
	_drop_mesh.material = wet


func _cloud(shader: Shader, glow: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radial_segments = 14
	m.rings = 8
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("glow", glow)
	m.material = mat
	return m


func _bit(size: Vector3, glow: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.62, 0.2)
		mat.emission_energy_multiplier = glow
	m.material = mat
	return m


func watch(b: Building) -> void:
	_building = b
	_footprint = b.blueprint.footprint
	b.impact.connect(within(_on_impact))
	b.shattered.connect(within(_on_shattered))
	b.chipped.connect(within(_on_chipped))
	b.cracked.connect(within(_on_cracked))
	b.exploded.connect(within(_on_exploded))
	b.component_lost.connect(within(_on_lost))
	b.collapsed.connect(within(_on_collapsed))
	b.gushed.connect(within(_on_gushed))


## `what`, without passing it on.
func within(what: Callable) -> Callable:
	return func(...args: Array) -> void:
		inside += 1
		what.callv(args)
		inside -= 1


func _pass_on(what: String, args: Array) -> void:
	if inside == 0 and relay.is_valid():
		relay.call(what, args)


## The same on another computer.
func repeat(what: String, args: Array) -> void:
	if what == "shake":
		shake.emit(args[0])
	elif what in ["puff", "fire", "chips", "sparks", "beam", "mending", "exhaust", "drip", "trickle", "bell"]:
		callv(what, args)


## A sound without a place, for everybody.
func bell(id: String, db: float) -> void:
	_pass_on("bell", [id, db])
	sfx.ui(id, db)


# --- Building blocks ----------------------------------------------------------------------------

func puff(at: Vector3, amount: int, spread: float, size: float, color := DUST, life := 1.1) -> void:
	_pass_on("puff", [at, amount, spread, size, color, life])
	_burst(_puff_mesh, at, amount, spread, size, color, life, 0.35, Vector3(0, 0.5, 0), spread * 1.3)


func fire(at: Vector3, amount: int, spread: float, size: float, color := Color("ff9a3c"), life := 0.4) -> void:
	_pass_on("fire", [at, amount, spread, size, color, life])
	flared.emit(at, false)
	_burst(_fire_mesh, at, amount, spread, size, color, life, 0.2, Vector3(0, 2.0, 0), spread * 2.2)


func chips(at: Vector3, amount: int, color: Color, speed := 3.2) -> void:
	_pass_on("chips", [at, amount, color, speed])
	_burst(_chip_mesh, at, amount, 0.25, 1.0, color, 0.9, 1.0, Vector3(0, -11.0, 0), speed)


func sparks(at: Vector3, amount: int, speed := 6.0) -> void:
	_pass_on("sparks", [at, amount, speed])
	flared.emit(at, true)
	var p := _burst(_spark_mesh, at, amount, 0.1, 1.0, Color("ffdf8a"), 0.55, 1.0, Vector3(0, -9.0, 0), speed)
	if p:
		p.particle_flag_align_y = false


## Dust rolling outwards over the floor from where something heavy came down.
func ring(at: Vector3, radius: float, amount := 18) -> void:
	var p := _burst(_puff_mesh, at + Vector3(0, 0.25, 0), amount, radius * 0.5, clampf(radius * 0.55, 0.6, 2.6), DUST, 1.5, 0.35, Vector3(0, 0.25, 0), radius * 2.6)
	if p:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = radius * 0.6
		p.emission_ring_inner_radius = radius * 0.3
		p.emission_ring_height = 0.2
		p.direction = Vector3.RIGHT
		p.spread = 180.0
		p.flatness = 0.92
		p.damping_min = radius * 1.4
		p.damping_max = radius * 2.0


func _burst(mesh: Mesh, at: Vector3, amount: int, spread: float, size: float, color: Color, life: float,
		end_scale: float, pull: Vector3, speed: float) -> CPUParticles3D:
	if _live >= MAX_BURSTS:
		return null
	_live += 1
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = maxi(2, amount)
	p.one_shot = true
	p.explosiveness = 0.92
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = spread * 0.5
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.damping_min = 1.2
	p.damping_max = 2.6
	p.gravity = pull
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(0.18, 1.0))
	curve.add_point(Vector2(1.0, 0.0 if end_scale >= 1.0 else 1.35))
	p.scale_amount_curve = curve
	if mesh == _puff_mesh or mesh == _fire_mesh:
		var fade := Gradient.new()
		fade.set_color(0, Color.WHITE)
		fade.set_color(1, Color(1, 1, 1, 0))
		fade.add_point(0.35, Color(1, 1, 1, 0.8))
		if mesh == _fire_mesh:
			fade.set_color(fade.get_point_count() - 1, Color(0.35, 0.25, 0.22, 0))
		p.color_ramp = fade
		p.angle_max = 180.0
	else:
		p.particle_flag_rotate_y = true
		p.angle_max = 360.0
	p.angular_velocity_max = 300.0 if end_scale >= 1.0 else 40.0
	p.color = color
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.25).timeout.connect(_end.bind(p))
	return p


## What comes out of the mending cannon, all the way to where it lands.
func beam(at: Vector3, dir: Vector3, reach: float) -> void:
	_pass_on("beam", [at, dir, reach])
	for mint in [true, false]:
		var p := _burst(_fire_mesh, at, 6, 0.1, 0.5 if mint else 0.26, Color("7dffc4") if mint else Color("fffbe0"), 0.3, 0.3, Vector3(0, -1.5, 0), reach * 3.4)
		if p:
			p.direction = dir
			p.spread = 4.0
			p.explosiveness = 0.2
			p.damping_max = 0.0
			p.damping_min = 0.0


## Things getting better, visibly.
func mending(at: Vector3, radius: float) -> void:
	_pass_on("mending", [at, radius])
	var p := _burst(_fire_mesh, at, 7, radius * 1.3, 0.34, Color("8dffc9"), 0.7, 0.35, Vector3(0, 2.2, 0), 1.4)
	if p:
		p.explosiveness = 0.4


## The back end of a machine in a hurry.
func exhaust(at: Vector3, dir: Vector3) -> void:
	_pass_on("exhaust", [at, dir])
	flared.emit(at, false)
	for flame in [true, false]:
		var p := _burst(_fire_mesh if flame else _puff_mesh, at, 5, 0.25, 0.7 if flame else 0.9,
				Color("7fc8ff") if flame and randf() < 0.4 else (Color("ffb14a") if flame else Color("5b534f")), 0.22 if flame else 0.9, 0.35, Vector3(0, 0.6, 0), 7.0)
		if p:
			p.direction = dir
			p.spread = 11.0


## Fuel on its way down.
func drip(at: Vector3) -> void:
	_pass_on("drip", [at])
	_burst(_drop_mesh, at, 9, 0.5, 1.0, Color("6a4f7d"), 0.6, 1.0, Vector3(0, -14.0, 0), 1.6)


## Something that goes on until somebody takes it away again: water, gas or a flame out of a broken pipe.
func jet(kind: String, share: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var speed := 9.0
	match kind:
		"water":
			p.mesh = _drop_mesh
			p.amount = int(90 * share) + 10
			p.lifetime = 1.0
			p.gravity = Vector3(0, -11.0, 0)
			p.spread = 9.0
			p.scale_amount_min = 0.7
			p.scale_amount_max = 1.7
			p.color = Color("a8e2f2")
		"gas":
			p.mesh = _puff_mesh
			p.amount = int(20 * share) + 6
			p.lifetime = 1.1
			speed = 4.5
			p.gravity = Vector3(0, 0.6, 0)
			p.spread = 12.0
			p.scale_amount_min = 0.25
			p.scale_amount_max = 0.6
			p.color = Color(0.8, 0.86, 0.42, 0.55)
		"flame":
			p.mesh = _fire_mesh
			p.amount = int(34 * share) + 10
			p.lifetime = 0.42
			speed = 7.5
			p.gravity = Vector3(0, 5.0, 0)
			p.spread = 9.0
			p.scale_amount_min = 0.45
			p.scale_amount_max = 0.95
			var glow := Gradient.new()
			glow.set_color(0, Color("9fd4ff"))
			glow.set_color(1, Color(0.75, 0.2, 0.08, 0.0))
			glow.add_point(0.22, Color("ffe27a"))
			glow.add_point(0.6, Color("ff8a2e"))
			p.color_ramp = glow
	if kind != "water":
		var grow := Curve.new()
		grow.add_point(Vector2(0.0, 0.35))
		grow.add_point(Vector2(0.55, 1.0))
		grow.add_point(Vector2(1.0, 0.5 if kind == "flame" else 1.5))
		p.scale_amount_curve = grow
		if kind == "gas":
			var fade := Gradient.new()
			fade.set_color(0, Color(1, 1, 1, 0.9))
			fade.set_color(1, Color(1, 1, 1, 0.0))
			p.color_ramp = fade
	p.direction = Vector3.UP
	p.initial_velocity_min = speed * (0.6 + 0.2 * share)
	p.initial_velocity_max = speed * (0.7 + 0.4 * share)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _end(p: CPUParticles3D) -> void:
	_live -= 1
	p.queue_free()


## A steady stream for a while: water, cable sparks, trickling plaster.
func _stream(mesh: Mesh, at: Vector3, dir: Vector3, amount: int, color: Color, speed: float, seconds: float, life := 0.8, wide := 14.0) -> void:
	if _live >= MAX_BURSTS:
		return
	_live += 1
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.direction = dir
	p.spread = wide
	p.initial_velocity_min = speed * 0.8
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -11.0, 0)
	p.scale_amount_min = 0.5
	p.color = color
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	get_tree().create_timer(seconds).timeout.connect(p.set_emitting.bind(false))
	get_tree().create_timer(seconds + life + 0.1).timeout.connect(_end.bind(p))


# --- What the building does ---------------------------------------------------------------------

func _on_impact(at: Vector3, energy: float, material: String) -> void:
	if energy > 60.0:
		sfx.play("break_concrete", at, clampf(-14.0 + log(energy) * 2.2, -8.0, 2.0), 0.85, 0.09)
		ring(at, clampf(pow(energy, 0.33) * 0.45, 1.4, 5.0))
		chips(at, 10, Color("a99b88"), 6.0)
		shake.emit(clampf(energy / 1100.0, 0.06, 0.5))
	elif energy > 3.0:
		sfx.play({"wood": "hit_wood", "steel": "hit_steel", "fabric": "boing", "foam": "boing", "rubber": "squeak"}.get(material, "thud"), at,
				clampf(-16.0 + log(energy) * 3.0, -14.0, -3.0), 1.0, 0.07)
		puff(at, 4, 0.8, 0.65)
		if material == "steel":
			sparks(at, 6, 4.0)
	elif material in ["fabric", "foam"] and energy > 0.25:
		sfx.play("boing", at, clampf(-17.0 + energy * 2.0, -17.0, -8.0), 1.35, 0.12)
	elif material == "rubber" and energy > 0.02:
		sfx.play("squeak", at, -15.0, 1.7, 0.12)
	elif energy > 0.15:
		sfx.play("knock", at, clampf(-14.0 + energy * 3.0, -14.0, -6.0), 1.1, 0.08)


func _on_collapsed(at: Vector3, count: int) -> void:
	sfx.play("collapse", at, clampf(-6.0 + count * 0.2, -6.0, 3.0), 1.0, 0.8)
	shake.emit(clampf(count * 0.03, 0.25, 1.0))
	puff(at, 20, 6.0, 3.0, DUST, 3.2)


func _on_chipped(at: Vector3, m: StructuralMember, pieces: int) -> void:
	var tint := RubbleBody.tint_for(m)
	chips(at, 6 + pieces * 4, tint, 4.2)
	chips(at, 4 + pieces * 2, Color("e6dcc8"), 2.6)
	puff(at, 4 + pieces * 2, 0.7 + pieces * 0.25, 1.0 + pieces * 0.12, DUST.lerp(tint, 0.3), 1.5)
	shake.emit(minf(0.05 + pieces * 0.03, 0.22))
	var id := "break_wood" if m.material == "wood" else ("hit_plaster" if m.material == "plaster" else "break_concrete")
	sfx.play(id, at, clampf(-9.0 + pieces * 1.6, -9.0, -2.0), 1.25, 0.05)
	if randf() < 0.3:
		_burst_utility(at, m)


func _on_shattered(at: Vector3, size: Vector3, material: String, tint: Color) -> void:
	var big := size.length() > 3.0
	match material:
		"glass":
			sfx.play("break_glass", at, -3.0, 1.0, 0.06)
			chips(at, 26, Color("d4f4fa"), 5.0)
			return
		"wood":
			sfx.play("break_wood", at, -1.0, 1.0, 0.06)
		"steel":
			sfx.play("hit_steel", at, 0.0, 0.8, 0.06)
			sparks(at, 18, 7.0)
		"ceramic":
			sfx.play("ceramic", at, -2.0, 1.0, 0.06)
			chips(at, 24, Color("fbf6ea"), 5.5)
			return
		"fabric", "foam":
			sfx.play("boing", at, -5.0, 0.8, 0.08)
		_:
			sfx.play("break_concrete", at, -1.0 if big else -6.0, 1.0, 0.06)
	puff(at, 12 if big else 5, maxf(size.length() * 0.35, 0.4), 1.9 if big else 0.7, DUST.lerp(tint, 0.25), 2.0 if big else 1.1)
	chips(at, 18 if big else 8, tint, 4.6 if big else 3.2)


## Whatever ran through a component comes out when it goes.
func _on_lost(_label: String, _value: int, _structural: bool, at: Vector3, kind: String) -> void:
	if kind in ["wall", "bearing", "partition", "slab"] and randf() < 0.45:
		_burst_utility(at, null, _building.blueprint.room_at(int(at.y / _building.blueprint.height), at.x, at.z))


## What comes out of a broken item besides its pieces.
func _on_gushed(at: Vector3, kind: String) -> void:
	match kind:
		"water":
			sfx.play("splash", at, -4.0, 1.0, 0.15)
			_burst(_drop_mesh, at, 26, 0.7, 1.3, Color("a8e2f2"), 1.0, 1.0, Vector3(0, -11.0, 0), 7.0)
			if _utilities < 5:
				_utilities += 1
				_stream(_drop_mesh, at, Vector3.UP, 54, Color("a8e2f2"), 9.0, 5.0, 1.3, 8.0)
				get_tree().create_timer(5.0).timeout.connect(_utility_done)
		"feathers":
			_flutter(at, 30, Color("fffaf0"))
		"paper":
			_flutter(at, 24, Color("fdf6e3"))
			sfx.play("paper", at, -8.0, 1.0, 0.2)
		"sparks":
			sparks(at, 24, 7.0)
			get_tree().create_timer(0.35).timeout.connect(_crackle.bind(at))
			get_tree().create_timer(0.9).timeout.connect(_crackle.bind(at))
		"foam":
			sfx.play("hiss", at, -7.0, 1.3, 0.1)
			puff(at, 4, 0.35, 0.75, Color("f7fbfc"), 1.3)
		"chord", "bell":
			sfx.play(kind, at, -1.0, 1.0, 0.25)


func _flutter(at: Vector3, amount: int, color: Color) -> void:
	var p := _burst(_sheet_mesh, at + Vector3(0, 0.4, 0), amount, 1.2, 0.8, color, 2.8, 1.0, Vector3(0, -1.3, 0), 3.8)
	if p:
		p.angular_velocity_max = 500.0


func _burst_utility(at: Vector3, m: StructuralMember, room := "") -> void:
	if _utilities >= 5:
		return
	if m != null:
		room = m.style.get("room", "")
		if room == "" and m.kind != "slab":
			room = _building.blueprint.room_at(m.level, m.rest.origin.x * 0.97, m.rest.origin.z * 0.97)
	if room in WET_ROOMS:
		return  # What runs through the walls there is in the pipes: see Plumbing.
	_utilities += 1
	var length := randf_range(4.0, 8.0)
	for i in int(length / 1.1):
		get_tree().create_timer(i * 1.1 + randf() * 0.7).timeout.connect(_crackle.bind(at))
	get_tree().create_timer(length).timeout.connect(_utility_done)


func _crackle(at: Vector3) -> void:
	inside += 1
	sparks(at, 12, 5.0)
	sfx.play("knock", at, -14.0, 2.2, 0.1)
	inside -= 1


func _utility_done() -> void:
	_utilities -= 1


func _on_cracked(at: Vector3, material: String, severity: float) -> void:
	chips(at, 3 + int(severity * 6.0), Color("d8ccb8"), 1.6)
	if severity > 0.25:
		puff(at - Vector3(0, 0.3, 0), 4, 0.5, 0.5, DUST, 0.9)
		var id: String = {"wood": "creak", "steel": "groan"}.get(material, "crack")
		sfx.play(id, at, lerpf(-12.0, -2.0, severity), 1.0, 0.16)


func _on_exploded(at: Vector3, radius: float) -> void:
	sfx.play("explosion", at, 2.0, clampf(remap(radius, 3.0, 12.0, 1.15, 0.7), 0.7, 1.2), 0.0)
	sfx.play("debris", at, -4.0, 1.0, 0.5)
	shake.emit(clampf(radius / 6.0, 0.5, 1.0))
	fire(at, 7, radius * 0.3, radius * 0.42, Color("fff0b8"), 0.2)
	fire(at, 16, radius * 0.7, radius * 0.4, Color("ff9a3c"), 0.5)
	puff(at + Vector3(0, 0.4, 0), 20, radius * 1.1, radius * 0.44, Color("6e6259"), 1.7)
	puff(at + Vector3(0, 0.8, 0), 16, radius * 1.7, radius * 0.5, DUST, 3.0)
	ring(at, radius, 22)
	chips(at, 40, Color("8c7a68"), 13.0)
	sparks(at, 26, 15.0)
	_vent(at)
	var flash := OmniLight3D.new()
	flash.light_color = Color("ffb35c")
	flash.light_energy = 18.0
	flash.omni_range = radius * 4.0
	flash.position = at
	add_child(flash)
	var t := create_tween()
	t.tween_property(flash, "light_energy", 0.0, 0.4)
	t.tween_callback(flash.queue_free)


## A blast indoors blows dust and fire out through the nearest walls, so it reads from the street.
func _vent(at: Vector3) -> void:
	var f := _footprint
	if not f.has_point(Vector2(at.x, at.z)):
		return
	for side: Vector3 in [Vector3(f.end.x + 0.4, at.y, at.z), Vector3(f.position.x - 0.4, at.y, at.z),
			Vector3(at.x, at.y, f.end.y + 0.4), Vector3(at.x, at.y, f.position.y - 0.4)]:
		var gap := side.distance_to(at)
		if gap < 12.0:
			var size := remap(gap, 0.0, 12.0, 2.9, 1.1)
			fire(side, 7, size, size * 0.8)
			puff(side + Vector3(0, 0.5, 0), 14, size * 1.4, size, DUST, 2.4)


## The uneasy silence after a blast: the closer the frame is to its limit, the more it talks, and
## plaster trickles from the ceilings that carry too much.
func unease(delta: float, strain: float, near: Vector3) -> void:
	_groan_wait -= delta * smoothstep(0.55, 1.2, strain)
	if _groan_wait <= 0.0 and strain > 0.6:
		_groan_wait = randf_range(1.6, 4.0)
		var at := near + Vector3(randf_range(-9, 9), randf_range(1, 16), randf_range(-7, 7))
		sfx.play(["creak", "groan", "creak", "crack"].pick_random(), at, lerpf(-14.0, -3.0, clampf(strain - 0.5, 0.0, 1.0)), 0.9, 0.5)
		puff(at, 4, 0.5, 0.4, DUST, 1.4)
	_trickle_wait -= delta
	if _trickle_wait <= 0.0 and strain > 0.82:
		_trickle_wait = 0.35
		for attempt in 12:
			var m: StructuralMember = _building.graph.members.pick_random()
			if m.is_intact() and m.kind in ["slab", "beam"] and m.strain > 0.82:
				var spot := m.rest * (Vector3(randf() - 0.5, -0.52, randf() - 0.5) * m.size)
				trickle(spot)
				break


func trickle(at: Vector3) -> void:
	_pass_on("trickle", [at])
	_stream(_chip_mesh, at, Vector3.DOWN, 9, Color("ddd0b8"), 0.8, 0.7, 0.95, 6.0)

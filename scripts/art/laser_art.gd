class_name LaserArt
extends RefCounted
## Meshes of the precision laser. White, spotless, and clearly more expensive than everything else on the site.

const MAST := 10.0
const WHITE := Color("f4f1ea")
const INK := Color("241d24")
const RED := Color("e8502e")
const YELLOW := Color("f5b82e")
const STEEL := Color("c3ccd3")


static func base() -> Mesh:
	var k := MeshKit.new()
	k.box(Vector3(1.9, 0.8, 1.9), Vector3(0, 0.42, 0), WHITE, 0, 0.1)
	k.box(Vector3(1.94, 0.14, 1.94), Vector3(0, 0.16, 0), Color.WHITE, MeshKit.Pattern.HAZARD, 0.03)
	k.box(Vector3(1.6, 0.42, 0.04), Vector3(0, 0.52, 0.94), INK, 0, 0.02)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			k.box(Vector3(0.9, 0.12, 0.2), Vector3(x * 1.15, 0.2, z * 0.75), INK, 0, 0.03, Basis(Vector3.UP, -x * z * 0.5))
			k.cylinder(0.2, 0.08, Vector3(x * 1.5, 0.05, z * 0.95), INK, 0, 14)
	k.cylinder(0.42, 0.3, Vector3(0, 0.95, 0), INK, 0, 20)
	# The desk: a screen, two sticks, one large button.
	k.box(Vector3(0.55, 0.8, 1.2), Vector3(0, 0.5, 1.5), WHITE, 0, 0.06)
	k.box(Vector3(0.5, 0.08, 1.24), Vector3(-0.06, 0.94, 1.5), INK, 0, 0.02, Basis(Vector3.BACK, 0.3))
	k.box(Vector3(0.08, 0.6, 0.95), Vector3(0.22, 1.3, 1.5), INK, 0, 0.03, Basis(Vector3.BACK, -0.15))
	k.box(Vector3(0.02, 0.48, 0.82), Vector3(0.17, 1.3, 1.5), Color("7fe0c8"), 0, 0.0, Basis(Vector3.BACK, -0.15))
	k.cylinder(0.12, 0.1, Vector3(-0.1, 1.0, 1.5), RED, 0, 18)
	for z in [1.1, 1.9]:
		k.cylinder(0.025, 0.26, Vector3(-0.1, 1.08, z), STEEL, 0, 8)
		k.ball(Vector3.ONE * 0.06, Vector3(-0.1, 1.24, z), YELLOW, 10)
	# The chair is the only thing here made for a person.
	k.box(Vector3(0.6, 0.12, 0.6), Vector3(-1.15, 0.62, 1.5), RED, 0, 0.05)
	k.box(Vector3(0.12, 0.7, 0.6), Vector3(-1.45, 1.0, 1.5), RED, 0, 0.05, Basis(Vector3.BACK, 0.12))
	k.cylinder(0.05, 0.5, Vector3(-1.15, 0.32, 1.5), STEEL, 0, 10)
	k.cylinder(0.32, 0.06, Vector3(-1.15, 0.05, 1.5), INK, 0, 16)
	return k.commit()


## Ten metres of lattice, stretched to the height it is needed at.
static func mast() -> Mesh:
	var k := MeshKit.new()
	for x in [-0.24, 0.24]:
		for z in [-0.24, 0.24]:
			k.box(Vector3(0.09, MAST, 0.09), Vector3(x, MAST * 0.5, z), STEEL, 0, 0.01)
	var bays := 9
	for i in bays:
		var y := (i + 0.5) * MAST / bays
		var tilt := atan2(MAST / bays, 0.48) * (1.0 if i % 2 else -1.0)
		var long := Vector2(MAST / bays, 0.48).length()
		for side in [-0.24, 0.24]:
			k.box(Vector3(long, 0.05, 0.04), Vector3(0, y, side), RED, 0, 0.0, Basis(Vector3.BACK, tilt))
			k.box(Vector3(0.04, 0.05, long), Vector3(side, y, 0), RED, 0, 0.0, Basis(Vector3.RIGHT, tilt))
	return k.commit()


static func head() -> Mesh:
	var k := MeshKit.new()
	var ahead := Basis(Vector3.RIGHT, PI * 0.5)
	k.box(Vector3(0.75, 0.62, 1.1), Vector3(0, 0, -0.1), WHITE, 0, 0.12)
	k.box(Vector3(0.78, 0.14, 0.7), Vector3(0, 0.1, -0.15), RED, 0, 0.03)
	for i in 3:
		k.cylinder(0.27 - i * 0.05, 0.16, Vector3(0, 0, 0.5 + i * 0.15), INK if i % 2 == 0 else STEEL, 0, 20, ahead)
	for x in [-0.42, 0.42]:
		k.cylinder(0.12, 0.8, Vector3(x, -0.12, -0.15), YELLOW, 0, 14, ahead)
	return k.commit()


static func lens() -> Mesh:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ff4a3a")
	return MeshKit.new().ball(Vector3(0.15, 0.15, 0.08), Vector3(0, 0, 0.92), Color("ff4a3a"), 14).commit(mat)

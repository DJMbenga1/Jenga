class_name StructuralJoint
extends RefCounted
## An elastic connection between two members, or between a member and the ground (a == GROUND).

const GROUND := -1
## Joints of the main frame share one global strength dial: sim.frame_strength.
const FRAME_TYPES := ["column_base", "column_beam", "beam_beam", "beam_slab", "slab_slab",
		"wall_base", "wall_top"]

var id: int = -1
var type: String = ""
var a: int = GROUND
var b: int = -1
var position := Vector3.ZERO
## Unit vector from a towards b. Force along it is axial, the rest is shear.
var axis := Vector3.UP

var kn: float = 0.0
var ks: float = 0.0
var kr: float = 0.0
var cap_compression: float = 1.0
var cap_tension: float = 1.0
var cap_shear: float = 1.0
var cap_moment: float = 1.0
## Energy (kJ) needed to snap this joint inside a falling cluster.
var fracture_energy: float = 10.0

var broken: bool = false
var damage: float = 0.0
## Counts up with every connection that gives way, so the last hold of a falling piece is known.
var snapped_at: int = 0
## Load over capacity. 1.0 is the limit. The steady part follows from equilibrium; the surge is the
## shock of a load that arrived all at once, and dies away.
var utilisation: float = 0.0
var steady: float = 0.0
var surge: float = 0.0
## Force the joint exerts on its member a. Member b feels the opposite.
var force := Vector3.ZERO
## Signed axial force from the last solve: negative is compression.
var axial: float = 0.0
var shear: float = 0.0
var moment: float = 0.0


func configure(joint_type: String, strength: float = 1.0) -> void:
	type = joint_type
	var d := Tuning.joint(joint_type)
	if joint_type in FRAME_TYPES:
		strength *= Tuning.sim("frame_strength")
	kn = d["kn"]
	ks = d["ks"]
	kr = d["kr"]
	cap_compression = d["comp"] * strength
	cap_tension = d["tens"] * strength
	cap_shear = d["shear"] * strength
	cap_moment = d["moment"] * strength
	fracture_energy = d["fracture"]


## Turns a joint of the design into one of a building `length` times larger and `force` times heavier.
func scale_by(force: float, length: float) -> void:
	position *= length
	kn *= force / length
	ks *= force / length
	kr *= force * length
	cap_compression *= force
	cap_tension *= force
	cap_shear *= force
	cap_moment *= force * length
	fracture_energy *= force * length


## Takes over the strength of another joint, at its original condition.
func copy_from(o: StructuralJoint) -> void:
	for key in ["kn", "ks", "kr", "cap_compression", "cap_tension", "cap_shear", "cap_moment", "fracture_energy"]:
		set(key, o.get(key))


## Steel straps: heals the joint and raises its limits.
func reinforce(factor: float) -> void:
	damage = 0.0
	cap_compression *= factor
	cap_tension *= factor
	cap_shear *= factor
	cap_moment *= factor


func other(member_id: int) -> int:
	return b if a == member_id else a

class_name StructuralMember
extends RefCounted
## One physical component of a building. Pure data: knows nothing about nodes or rendering.

enum State { INTACT, LOOSE, DESTROYED }

var id: int = -1
## Human-readable stable identifier, e.g. "L2/column/B1". Identical on every machine.
var key: String = ""
var kind: String = ""
var material: String = ""
## Storey the member belongs to. A floor slab and the beams under it share the storey they carry.
var level: int = 0
var size := Vector3.ONE
var mass: float = 0.0
var rest := Transform3D.IDENTITY

var max_hp: float = 100.0
var hp: float = 100.0
var value: int = 0
var structural: bool = true
var vertical: bool = false
var state: State = State.INTACT
var credited: bool = false

## Structural joints touching this member (ids into StructureGraph.joints).
var joint_ids: PackedInt32Array = []
## Hosted members (windows, doors, partitions) hang off a host instead of entering the solver.
var host_id: int = -1
var hosted_ids: PackedInt32Array = []

## Load from things resting on the member (kN, kNm about its centre).
var live_force := Vector3.ZERO
var live_torque := Vector3.ZERO

## Permanent damage from sustained overload, 0..1. At 1 the member gives way.
var creep: float = 0.0
## Highest utilisation over its joints from the last solve. 1.0 is the limit.
var strain: float = 0.0
var displacement := Vector3.ZERO
var rotation := Vector3.ZERO
var rest_displacement := Vector3.ZERO
var rest_rotation := Vector3.ZERO

## Presentation hints written by the building definition, ignored by the simulation.
var style: Dictionary = {}
## Collision boxes: Array of {"size": Vector3, "offset": Vector3}. Empty means one box of `size`.
var boxes: Array = []


func damage_ratio() -> float:
	return clampf(maxf(1.0 - hp / max_hp, creep), 0.0, 1.0)


func is_intact() -> bool:
	return state == State.INTACT


func label() -> String:
	return "%s %s" % [Tuning.material(material)["label"], Tuning.component(kind)["label"]]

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
var hp: float = 100.0:
	set(to):
		hp = to
		mark()
var value: int = 0
var structural: bool = true
var vertical: bool = false
var state: State = State.INTACT:
	set(to):
		state = to
		mark()
var credited: bool = false
## Which cells have been knocked out of a wall, floor or column, one bit each (see Fracture).
var gone: int = 0
## How far each cell is from falling out, 0 to 1. Empty while all of them are sound.
var wear := PackedFloat32Array()
## How often its holes and cracks have been drawn anew. Whoever passes them on compares this.
var drawn: int = 0:
	set(to):
		drawn = to
		mark()
## The break-up pattern, filled in by Fracture on first use.
var shards: Dictionary = {}

## Structural joints touching this member (ids into StructureGraph.joints).
var joint_ids: PackedInt32Array = []
## Hosted members (windows, doors, partitions) hang off a host instead of entering the solver.
var host_id: int = -1
var hosted_ids: PackedInt32Array = []

## Load from things resting on the member (kN, kNm about its centre).
var live_force := Vector3.ZERO
var live_torque := Vector3.ZERO

## Permanent damage from sustained overload, 0..1. At 1 the member gives way.
var creep: float = 0.0:
	set(to):
		creep = to
		mark()
## Highest utilisation over its joints from the last solve. 1.0 is the limit.
var strain: float = 0.0
## The same while a solve is still being read.
var strain_next: float = 0.0
var displacement := Vector3.ZERO
var rotation := Vector3.ZERO
var rest_displacement := Vector3.ZERO
var rest_rotation := Vector3.ZERO

## Tilt (radians) with which the weight on it was last taken to push it further over.
var lean := Vector3.ZERO
## Share of its capacity left with the bracing it still has.
var bracing: float = 1.0

## How much larger the member is than its design. Meshes are drawn at design size and enlarged.
var art_scale: float = 1.0
## Added after construction. Its first solved pose counts as undeflected.
var fresh: bool = false
## Upward push (kN) a jack exerts between the members at its foot and head.
var preload_force: float = 0.0
## Supports: how much of the sag above them they were not made to take back, in metres.
var slack: float = 0.0
var reinforced: bool = false
## Someone set it up on purpose: jacks and props are never worth points.
var temporary: bool = false

## The copy that took this member's place after it was lost, or -1.
var replaced_by: int = -1
var rebuilt: bool = false

## Presentation hints written by the building definition, ignored by the simulation.
var style: Dictionary = {}
## Collision boxes: Array of {"size": Vector3, "offset": Vector3}. Empty means one box of `size`.
var boxes: Array = []


## Members something has changed about since somebody last emptied the list. Shared by the whole graph.
var news: Array[int]
var in_news: bool = false


func mark() -> void:
	if not in_news:
		in_news = true
		news.append(id)


func damage_ratio() -> float:
	return clampf(maxf(1.0 - hp / max_hp, creep), 0.0, 1.0)


func is_intact() -> bool:
	return state == State.INTACT


func label() -> String:
	if kind == "fixture":
		return {"ac": "AIR CONDITIONER", "flowers": "FLOWER BOX", "dish": "SATELLITE DISH", "lamp": "WALL LAMP", "laundry": "SOMEONE'S LAUNDRY",
				"portrait": "PORTRAIT OF THE INSPECTOR", "fuses": "FUSE BOX", "extinguisher": "FIRE EXTINGUISHER"}.get(style["item"], String(style["item"]).to_upper())
	if temporary or kind in ["water_pipe", "gas_pipe"]:
		return Tuning.component(kind)["label"]
	return ("REINFORCED " if reinforced else ("REPLACEMENT " if rebuilt else "")) + "%s %s" % [Tuning.material(material)["label"], Tuning.component(kind)["label"]]

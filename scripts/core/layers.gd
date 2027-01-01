class_name Layers
extends RefCounted
## Physics layer bits.

const GROUND := 1
const MEMBER := 2
const LOOSE := 4
const RUBBLE := 8
const WORKER := 16
## Set only on things currently visible to the player, so aiming never hits hidden floors.
const PICK := 32
## Elevator cars. They carry their riders themselves instead of through the physics engine.
const LIFT := 64
## Corporate Assistance. Rubble ignores it, or crumbs in the hole it makes would hold up the weight.
const WEIGHT := 128

## People who stand in the way on purpose. Crews walk through each other, but not through these.
const PICKET := 256

const SOLID := GROUND | MEMBER | LOOSE | LIFT | WEIGHT
const ALL_BODIES := GROUND | MEMBER | LOOSE | RUBBLE | WORKER | LIFT | WEIGHT

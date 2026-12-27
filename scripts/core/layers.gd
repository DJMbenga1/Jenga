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

const SOLID := GROUND | MEMBER | LOOSE
const ALL_BODIES := GROUND | MEMBER | LOOSE | RUBBLE | WORKER

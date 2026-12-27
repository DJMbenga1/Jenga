# How the game is put together

Godot 4.8, typed GDScript, Jolt physics, Forward+ renderer. No plugins.

```
Main                       menus, camera, keyboard; loads a fresh GameWorld per match
├─ GameWorld               one demolition site: what exists and what can be done to it
│  ├─ Site                 diorama, vans, scaffold, light
│  ├─ Building             scene side of the structure (colliders, falling pieces, impacts)
│  │   └─ StructureGraph   the structural truth, no scene nodes at all
│  │        └─ FrameSolver static equilibrium, runs on a worker thread
│  ├─ Duck, Worker x4, StickyBomb, Effects
├─ MatchController         phases, turns, quotas, loss; no visuals
│  └─ DemolitionLedger     points, pure logic
├─ PlayerController        keyboard and mouse -> WorkerInput
├─ Cutaway                 opens the building around the player, visual only
├─ Hud, Menus, StructureDebug
```

Three separations are deliberate and worth keeping:

- **Simulation and picture.** `StructureGraph` emits signals and never touches the scene tree.
- **Input and action.** A `Worker` acts only on its `WorkerInput`. The keyboard fills it today, the
  test bots fill it too, and a network peer can later.
- **Rules and world.** `GameWorld` knows how to place a charge. `MatchController` knows whether you may.

## The structural simulation

**Members** (`StructuralMember`) are rigid blocks: columns, beams, floor sections, walls, stairs,
balconies, the duck's platform. **Joints** (`StructuralJoint`) are elastic connections between two members
or a member and the ground, each with a capacity in compression, tension, shear and bending.

Whenever something changes, the graph:

1. **Floods** from the foundation. Anything it cannot reach has lost its support and is released.
2. **Solves** static equilibrium. `FrameSolver` finds the small movement of every block at which all
   forces balance, using preconditioned conjugate gradient started from the previous answer. That gives
   the real force and moment in every joint, so cantilevers, leverage, uneven support and load moving to
   the neighbours need no special rules.
3. **Rates** each joint: `axial/capacity + shear/capacity + moment/capacity`. Above 1.0 is overload. Hit
   points lost to hammers or blasts reduce both capacity and stiffness.
4. **Creeps.** An overloaded joint or column accumulates damage at a speed set by the overload, then
   fails. A slight overload groans for seconds, a gross one goes at once. Each failure returns to step 1.

There is no health bar and no timer anywhere. Collapse is whatever steps 1 to 4 produce.

*Hosted* members (windows, doors, upper-floor partitions, railings, parapets) hang on another member. They
add weight and fall with their host, but stay out of the solver.

**What the player sees** is the solved movement, exaggerated 40 times and limited, so sagging floors warn
honestly. Cracks follow damage and high strain.

## From graph to physics (`Building`)

| State | Scene object |
| --- | --- |
| Intact | `MemberBody`, a static collider |
| Released | `ClusterBody`, one rigid body made of the still-connected members |
| Destroyed | `RubbleBody` chunks |
| Furniture, ball, weight | `PropBody` |

- A **large release** first loses its overloaded lowest supports, then separates along its most strained
  joints into pieces of at most `max_cluster_members`. Pieces that still hang motionless in the air keep
  breaking up.
- **Impacts** are energy: half mass times speed squared, in kJ, against hit points times the material's
  toughness. Breaking through costs energy and what is left keeps falling, which is how floors pancake.
- **Resting weight** is surveyed every 0.4 s and passed down through piles to whatever carries them. It
  loads the graph, and it crushes debris, furniture and fallen walls that carry too much.

## Turn resolution

The structure counts as settled when the current topology is solved, nothing is overloaded, nothing
heavier than 90 kg is moving (rubble never counts) and nothing is being crushed, for 1.6 s without a
break. After 22 s only an actual overload can prolong the wait, and 45 s is the hard limit.

The team loses when the duck is below 45% of its original height. As a backstop, a team also loses if the
duck ends up resting on a heap with under 12% of the structure still standing.

## Data files

| File | Holds |
| --- | --- |
| `data/structure.json` | materials, member types, joint capacities, simulation settings |
| `data/buildings/apartment.json` | the building: grid, wall codes per storey, rooms, colours |
| `data/furniture.json` | items and which rooms they stand in |
| `data/equipment.json` | hammer, charge, bowling ball |
| `data/match_rules.json` | quotas, times, loss threshold, Corporate Assistance |

`sim.frame_strength` in `structure.json` is the one dial for how sturdy the building is.

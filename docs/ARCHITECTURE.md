# How the game is put together

Godot 4.8, typed GDScript, Jolt physics, Forward+ renderer. No plugins.

```
Main                       menus, camera, keyboard; loads a fresh GameWorld per match
├─ GameWorld               one demolition site: what exists and what can be done to it
│  ├─ Site                 diorama, vans, scaffold, light
│  ├─ Building             scene side of the structure (colliders, falling pieces, impacts)
│  │   └─ StructureGraph   the structural truth, no scene nodes at all
│  │        └─ FrameSolver static equilibrium, runs on a worker thread
│  ├─ Elevator x2          passenger elevator and goods hoist
│  ├─ Duck, Worker x4, StickyBomb, Effects
│  │        └─ Ragdoll     six jointed bodies, only while a worker is knocked down
├─ MatchController         phases, turns, quotas, loss; no visuals
│  ├─ DemolitionLedger     points, pure logic
│  └─ CrewMate             fills the WorkerInput of the active worker's colleague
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
honestly. Beams, floors and stairs also bend along their length, in `surface.gdshader`. Cracks follow damage
and high strain, and badly damaged concrete sheds its surface and shows the steel bars.

## Scale

The layout in `apartment.json` is written at the original size. `"scale": 2.0` doubles every length and
`"mass_scale": 4.0` multiplies weights. `StructureGraph.scale_up()` scales joint stiffness and capacity to
match, so every joint is exactly as strained as in the original. Meshes are drawn at the original size and
enlarged, so mouldings and rivets keep their proportions. Furniture has its own pair in `furniture.json`.

The world is now 24 x 18 m with 6 m storeys and a roof at 48 m. Impact energies are scaled in `Building`
(`_heavy`, `_tough`), so a falling floor does the same relative damage as before.

## Value by height

`Tuning.height_factor(storey)` is the only place that knows the rule. Members get their value when they are
built, furniture when it is placed. Carrying things downstairs therefore does not raise their value.

## Temporary supports

`StructureGraph.add_support()` adds a jack or prop as a normal member with two joints that are strong in
compression and weak in tension. A new support counts as unstrained in the position it was placed in. A jack
also pushes both ends apart with `lift_kn`. Supports score nothing, for anyone.

A prop standing on furniture freezes it. `Building._check_improvised()` compares the prop's load with the
furniture's hit points, and whichever goes first takes the other along.

`reinforce()` heals a member and multiplies the capacity of all its joints, once.

## Workers

`Worker` is a small state machine: `NORMAL, CLIMBING, HOISTING, HANGING, TUMBLING, RISING`.

- **Hands.** Up to 25 kg takes one hand, up to 95 kg two. Heavier things drag, up to 520 kg. A second pair of
  hands (`LooseBody.helpers`) raises both limits to 2.6 times that.
- **Weight.** Workers weigh 74 to 122 kg. They are part of the live load of a floor, and a hard landing goes
  through `Building.jolt()`, which only harms floors that are already close to their limit.
- **Ragdoll.** A strong hit or fall replaces the capsule with `Ragdoll`. The visual follows its parts, then
  blends back while getting up.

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

Corporate Assistance starts at 16 t and grows by 12 t per round. It aims at whatever roof is left. The weight is
on its own collision layer, because rubble used to jam it in the hole it had just made, and the previous weight
is taken away first, because it used to shield the building from the next one.

The team loses when the duck is below 45% of its original height. As a backstop, a team also loses if the
duck ends up resting on a heap with under 12% of the structure still standing.

## Data files

| File | Holds |
| --- | --- |
| `data/structure.json` | materials, member types, joint capacities, simulation settings |
| `data/buildings/apartment.json` | the building: grid, wall codes per storey, rooms, colours |
| `data/furniture.json` | items and which rooms they stand in |
| `data/equipment.json` | hammer, charge, bowling ball, jack, prop, straps |
| `data/match_rules.json` | quotas, value by height, times, loss threshold, Corporate Assistance |

`sim.frame_strength` in `structure.json` is the one dial for how sturdy the building is.

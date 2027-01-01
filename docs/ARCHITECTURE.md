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
│  ├─ Duck, Worker x6, StickyBomb, Projectile, Effects
│  │        └─ Ragdoll     eleven jointed bodies and a hat, only while a worker is knocked down
│  ├─ WreckingCrane, Vehicle x3 (one an Excavator), LaserStation, DebrisSkip x2, Toolbox, ToolRack, Slicks, TeamRoutes
│  ├─ Arsenal              what the unruly equipment does
│  ├─ Plumbing             leaks, puddles, gas per room, flames
│  ├─ Protests             the residents: Protester x2, a FloorMap per floor they live on, barricades
├─ MatchController         phases, turns, quotas, loss; no visuals
│  ├─ DemolitionLedger     points, pure logic
│  └─ CrewMate             one per colleague of the active worker, fills their WorkerInput
├─ NetSession              hosting, joining, lobby, who plays whom; only does something with several computers
├─ WorldSender or WorldMirror   on the host: tells the others what happened. On the others: does the same here
├─ PlayerController        keyboard and mouse -> WorkerInput
├─ Cutaway                 takes the roof off the player's floor, visual only
├─ Hud (with FloorPlan), Menus, StructureDebug
```

Three separations are deliberate and worth keeping:

- **Simulation and picture.** `StructureGraph` emits signals and never touches the scene tree.
- **Input and action.** A `Worker` acts only on its `WorkerInput`. The keyboard fills it today, the
  test bots fill it too, and for players at other computers the network does.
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
   the neighbours need no special rules. The preconditioner inverts each member's own block and also balances
   whole storeys against each other, which takes about 30 rounds where simple scaling took 150 to 260.
3. **Rates** each joint: `axial/capacity + shear/capacity + moment/capacity`. Above 1.0 is overload. Hit
   points lost to tools or blasts reduce both capacity and stiffness.
4. **Creeps.** An overloaded joint or column accumulates damage at a speed set by the overload, then
   fails. A slight overload groans for seconds, a gross one goes at once. Each failure returns to step 1.

There is no health bar and no timer anywhere. Collapse is whatever steps 1 to 4 produce.

Four effects come on top, all set in `sim` in `data/structure.json`:

- **Lean.** A column or wall that is out of plumb turns its load into a moment (`_overturning()`), which pushes it further.
  Each solve uses the lean of the one before, and up to eight follow each other until it stops changing.
- **Bracing.** A column without its beams, or a wall without its top, carries less (`_brace()`).
- **Surge.** Load that arrives because something was lost counts extra for a moment (`surge`), and so do blasts (`shock()`).
- **Tipping.** A section that lets go starts out turning the way it leaned (`Building._tipping()`).

A solve is spread over several ticks: gather members, gather joints, solve on a worker thread, read members, read
forces (`StructureGraph._advance()`). If something is lost while gathering, the solve still finishes with the
frame as it was when it began, like one that is already on the worker thread. (It used to start over, so a cascade hardly ever got an
answer.) **Unsupported pieces have to be
released before anything is gathered.** A piece that hangs on nothing has no balance, and one of them in the
equations brings the whole building down. Test `u09` guards this.

*Hosted* members (windows, doors, upper-floor partitions, railings, parapets) hang on another member. They
add weight and fall with their host, but stay out of the solver.

**What the player sees** is the solved movement, exaggerated 40 times and limited, so sagging floors warn
honestly. Beams, floors and stairs also bend along their length, in `surface.gdshader`. Cracks follow damage
and high strain, and badly damaged concrete sheds its surface and shows the steel bars.

## Seeing the worker

While the viewed worker is inside, `Cutaway` takes the ceiling of their floor off, and everything above it. The cut lies right over
the tops of the walls (`_cut`), stays put while they walk about on that floor, and moves up with them on the stairs. Whom it follows is `Main.subject()`, which is somebody else while you watch from off duty. Two things do it:

- Members wholly above the cut only cast their shadow (`_skip_above()`). That is much cheaper than drawing them to throw every pixel
  away. The old setting waits in the mesh's meta `shadow`; `Building._drop_body()` puts it back when such a member breaks loose.
- `shaders/see_through.gdshaderinc` drops the pixels above the cut of everything else: columns, loose things, rubble. Only for the
  player's camera, not for shadows or the duck monitor. It works from `VERTEX`, because one more varying costs 2 ms a frame.

Workers above the cut are not drawn either. Nothing is removed: collision, load and scoring do not notice. With the roof off the camera
looks down at 58 degrees instead of 38 (`IsoCamera.steep`); F6 (`Main.steep_indoors`) keeps it at 38. While a worker operates a machine
the building stays whole.

Behind a wall, `shaders/silhouette.gdshader` draws workers in the colour of their company. Their own material marks in the stencil
buffer where they can be seen, so an arm behind a body is not drawn twice.

`PlayerController._aim()` starts its ray on the cut (`Cutaway.start_of()`) and prefers what is on the worker's own floor and near them.

## Blueprint

`FloorPlan` draws the storey the worker is on straight from the `StructuralMember`s: their sizes, boxes, damage and
`gone` cells. `condition()` follows `replaced_by`, so what was rebuilt stands. It compares a hash of all that six times a
second and only redraws the sheet when it changed. People, ball and target are a second layer drawn every frame.
The little elevation counts one storey per tick.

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
compression and weak in tension. A new support takes back part of the sag above it (`take_up` in
`equipment.json`) and then carries whatever comes on top. Under a column that lost its footing it is wedged
tight and takes over the whole load. Supports score nothing, for anyone.

A prop standing on furniture freezes it. `Building._check_improvised()` compares the prop's load with the
furniture's hit points, and whichever goes first takes the other along.

`reinforce()` heals a member and multiplies the capacity of all its joints, once. `repair()` only heals.

`rebuild()` adds a copy of a lost member and connects it to whatever still stands on the other side of its old
joints. The copy has value 0, so nobody can build and destroy for points.

## Fracture

`Fracture` divides walls, floors and columns into irregular cells about 0.7 m across, 35 to 42 in a wall or floor, the same pattern
for every member of the same shape. Which cells are gone is one integer per member (`StructuralMember.gone`, so never more than 60
cells), cheap to send and identical everywhere. How worn the others are is in `StructuralMember.wear`, 0 to 1.

`Fracture.bite()` spends the damage a member has taken on the cells nearest the blow. A cell falls out at `BREAK`. Part of every blow
(`RING`, by material) goes into cracks around the hole, so the next one finds it weaker. Cells that no longer touch the frame go with
them. The collider, the ragged rim, the chunks and the shader all read the same state; the shader gets two bits per cell
(`Fracture.picture()`) and draws the cracks along the seams that will open next. `regrow()` runs it all backwards for repairs.

**What is left has to hold itself.** `PanelLoad` hands the weight of every cell, and whatever lies on it, to its neighbours towards the
frame, and works out how hard each is bent. Walls are made for standing on the cell below, not for hanging from the one above. What
sticks out too far (`LEDGE`, by material) or carries too much cracks and falls, and then its neighbours carry more. A side whose
connections are broken holds nothing. `Building._process_fraying()` runs this ten times a second, only for panels that have just
changed, with a time limit per tick, and the match waits for it. The weight survey notes on which cells of a floor things lie, so
a heap breaks through where it lies.

**What falls** falls in clumps (`Fracture.clumps()`, `RubbleBody.from_cells()`) that hold together in the air and come apart along their
seams where they land. Bricks tip out of a wall at `TIP_OUT`, otherwise they stay wedged in their own hole. Something fast that hits a panel needs only a hole of its own size (`Building._through()`) and keeps the
rest of its speed. A hard blow near the edge of a component is felt by walls and floors next to it, also across a beam (`_pass_on()`).

Only members with holes use `surface_holed.gdshader` (the same code as `surface.gdshader` plus a lookup per pixel),
because that lookup on everything costs 2 to 3 ms a frame. Chunk meshes are shared: members that differ by a few centimetres
use the same ones a little stretched (`_families`), and their two colours come with the instance (`surface_chunk.gdshader`), so about
1050 meshes serve 15800 possible chunks. They are built a few a frame while nothing is
happening (`Building._process()`), so the first big hit does not stall.

A hole next to a joint weakens that joint (`StructureGraph.loosen()`) and lets go of what hung there. A column worn
through at any height is destroyed. Fixtures (pipes, lamps, flower boxes and so on) are hosted members of their own.

## Explosions, projectiles and the crane

Everything that explodes ends in `Building.explode()`. `sim.blast_share` in `structure.json` lets the main frame
shrug off part of a blast. A `LooseBody` with a `blast` goes off when it breaks or is hit hard, through a short
queue, so barrels go off one after another.

`Projectile` flies on its own and explodes on contact. `Building.incoming` counts everything still on its way, and
the structure does not count as settled before it is zero.

`WreckingCrane` holds a 60 t rigid body on a rope under a trolley. The levers only move the trolley. `_advance()` is one
step of trolley and ball together: gravity, and a cable that takes away only the part of the speed that would stretch
it, so a free swing keeps its height. Test `v09` guards this. The engine's own damping and gravity are off for the ball.
`_plough()` breaks what the ball is about to touch if it has the energy, and takes that energy from
its speed, because a contact with a static body would stop it dead first. `_shoulder()` gives back the speed that
loose debris took. `_clip()` lets the trolley roll a few metres in over the wall. A worker in the cab is in state
`OPERATING`, and the crane reads that worker's `WorkerInput`. After the operator leaves, the ball stays dangerous for 7 s,
up to 10 s while it is inside the building. Then it loses its collision, is damped and parks.

`_foresee()` runs the same `_advance()` ahead with the keys held as they are, and tests the way against the building. The
first contact is `impact`, with the place and the seconds. Test `v10` compares it with what then happens.

The ball, cable and trolley are drawn between the last two physics steps, so they stay together at any frame rate.
The slack and the shiver of the cable are only drawn. `LooseBody.ram` multiplies the impact energy of the ball and the vehicles.

## Vehicles

`Vehicle` is one rigid body on four suspension rays. It has the same interface as the crane (`board`, `leave`, `seat`,
`heading`, `step_off`, `tool_id`), which is all `Worker` knows about machines. A sudden stop throws the driver out,
unless the wall gave way. Empty vehicles sleep, so that they never delay settling.
Drivers and climbers use `WorkerInput.drive`, the bare keys, instead of `move`, which depends on the camera.

`Excavator` extends `Vehicle` and overrides `_fit_out`, `_place_front` and `_work`. `takes()` decides what the bucket may have.
What it swallows is removed from the world without going through the ledger, so nobody scores. The arm has no collision: a ray
shortens it in front of a component.

`LaserStation` has the same machine interface but no engine, so `_machine_tool()` refuses turbo and fuel there. `pierced()` walks the
components along the beam and is used for the list on screen, the blueprint and the shot itself, so they cannot disagree.
`MatchController.laser_due()` decides whether it is delivered.

## Motor tools

A tool with an `engine` block in `equipment.json` keeps running in `Worker._run_engine()` after the button is released:
the aim strays and lags, the tool pulls, and quick clicks stop it. At the time limit the worker is thrown and, if the
tool `runs_off`, `RunawayTool` carries on alone. `Building.incoming` counts it until it stops.

`Worker.tool_target()` picks what a tool bites: whatever is dead ahead, then what is left of the component pointed at,
then the component it was already in, then what stands around it. Rubble and the ground come last.

## Crews and boxes

`MatchController` has crews of `Main.CREW` workers. `switch_worker()` changes who the player controls. The rest are
driven by a `CrewMate` each. `Worker.role` is the trade. `MatchController.assign_trades()` deals them out at the start of
every turn, one of each per crew, shifted by one per round. `Worker.pockets` holds what was taken from the boxes (`Toolbox` for the
trade, `ToolRack` for everybody), two at most, and `Tuning.may_carry()` says what may go in. `Worker.tools()` is both together, and `has_tool()` decides what may be used.
`Tuning.may_drive()` decides who gets into a machine. Supplies are per crew and turn, not per person.

- `Turbo` is shared by the crane and the vehicles: faster for a while, then slower.
- `Slicks` keeps the gasoline. It lasts for two turns, slips workers of both teams and burns off near an explosion.
- `Unfolding` puts back what `GameWorld.section_spot()` found, bottom first, a few components per tick.
- `TeamRoutes` keeps crew ladders (entries in `GameWorld.ladders` with a `team`) and harness lines, and takes them down when what
  they hang on is gone. Riders are in state `RIDING`.
- `SteelBeams` adds temporary `girder` members with `StructureGraph.add_rake()`. They are real members of the frame, so the solver
  decides what they carry. Test `x07` removes the four front columns with and without them.
- `GuidedMissile` and `BouncyBall` count as `Building.incoming` until they are done. The ball never punches through a panel (it is
  supposed to bounce), and is turned back at the edge of the site (`BouncyBall.REACH`).
- `FoamBlob` becomes a support (`building.add_support`) under a ceiling and a `PropBody` anywhere else.

## Workers

`Worker` is a small state machine: `NORMAL, CLIMBING, HOISTING, HANGING, TUMBLING, RISING, OPERATING, RIDING`.

- **Hands.** Up to 25 kg takes one hand, up to 95 kg two. Heavier things drag, up to 520 kg. A second pair of
  hands (`LooseBody.helpers`) raises both limits to 2.6 times that.
- **Body.** `WorkerLook.roster(seed)` draws from eight bodies modelled in Blender (`tools/make_workers.py`), none twice
  while there are others left. `WorkerVisual` fits the same poses to each by moving hands and feet to where they
  should be and bending elbows and knees to match.
- **Weight.** Workers weigh 46 to 152 kg. They are part of the live load of a floor, and a hard landing goes
  through `Building.jolt()`, which only harms floors that are already close to their limit.
- **Ragdoll.** A strong hit or fall replaces the capsule with `Ragdoll`. The visual follows its parts, then
  blends back while getting up. Input has no effect until the worker stands.

## Water and gas

- **Pipes are ordinary components** (`water_pipe`, `gas_pipe`), laid out by `BuildingBlueprint._add_plumbing()` from `plumbing` in the
  building file and hosted by the walls and columns they hang on. They carry no load.
- **`Plumbing` works out the rest four times a second.** Each section knows which one feeds it. Whatever is fed and broken, or whose next
  section is missing, is a leak. At most five run at a time.
- **Gas is one number per room**, with a loss that follows from how much of the room's shell is missing. `gas_at(p)` tells anybody.
- **Anything hot lights it.** `Effects.flared` is emitted by fire, sparks and exhausts, and explosions count as well. New equipment that uses those effects
  needs nothing else.
- A room with enough gas goes off through `Building.blast_soon()`, an ordinary explosion, credited like any other.

## The residents

- `Protester` extends `Worker` and fills its own `WorkerInput`, so being thrown, falling, driving and slipping work as for everybody. `team` is 2.
- `GameWorld.workers` are the crews. **`GameWorld.everybody` includes the residents.** Use the second for anything that physically happens to people.
- `Protests` holds what they share: whose turn it is (`duty`), doorways, barricades, who may steal or drive next.
- `FloorMap` is a grid of half a metre for finding a way. `stir()` looks again at a place where something broke; the rest comes round every quarter of a minute or so.
- A borrowed tool is in `Worker.mislaid`. It stays in the pockets or the kit, and `tools()` leaves it out.
- `Protests.stay_away` keeps them out of tests about something else.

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
- **Blasts** work outwards from the centre, so a wall protects what is behind it until it breaks. What breaks is thrown
  (`throw_debris()`). A chunk above 5.5 m/s is a projectile: it hits workers and does more damage, until it lands.
- **Materials** set friction, bounce, air resistance, hardness, the speed at which something shatters, and its splinters.
- **Impacts** are energy: half mass times speed squared, in kJ, against hit points times the material's
  toughness. Breaking through costs energy and what is left keeps falling, which is how floors pancake.
- **Resting weight** is surveyed every 0.4 s and passed down through piles to whatever carries them. It
  loads the graph, and it crushes debris, furniture and fallen walls that carry too much.

## What keeps it fast

- **Nothing brakes wreckage.** It comes to rest by friction and a little air resistance, and then sleeps. Whatever is placed anew every tick
  wakes everything it touches, and with it the whole heap. So elevators write their position only while moving.
- **Contacts** are read in `LooseBody._integrate_forces()`: every tick by what is fast, every eighth by what is slow, and not
  at all by a piece that has been simmering in a heap for a second. `contact_monitor` is off unless somebody uses
  `body_entered`. Changing the number of reported contacts wakes a body, so it must not go back and forth.
- **Loose things are limited** (`max_loose_bodies`). When a jammed piece has to break up and there is no room left,
  `_make_room()` turns the smallest crumbs to dust. Without that, storeys stayed hanging halfway. Test `u10` guards this.
- **The weight survey** is reused as long as everything sleeps and nothing is lost, and otherwise spread over several ticks
  (`SURVEY_PER_TICK`).
- **A wing that lets go** becomes loose bodies over a few ticks, lowest first (`Building._let_go()`), and what rested on it is woken once,
  not once per component.
- **Loose panels have rough collision.** Neighbouring cells are merged into a few shapes (`Fracture.rough_shapes()`). Only what still
  stands has every cell. Neither uses a node per shape.
- **Loose things grinding against each other** below 3 m/s (`GRIND_SPEED`) do no damage. In a heap that was nearly half of all impacts.
- **Score labels** are written once a frame, however many parts fell.
- **No ambient occlusion.** It cost 4 of 20 ms and made no visible difference.

## Turn resolution

The structure counts as settled when the current topology is solved, nothing is overloaded, nothing
heavier than 90 kg is moving (rubble never counts) and nothing is being crushed, for 1.6 s without a
break. All settling phases of a turn share `settle_limit_seconds` (30). A missed
quota gets its Assistance after `settle_before_help_seconds` at the latest. From `settle_haste_after` on,
`StructureGraph.haste` makes overloaded parts give way faster. If the building comes down during the next team's
planning, `MatchController` books it to the team before (`DemolitionLedger.record_late`, `_lose`).

`DamageWatch` adds up what broke and where. When a turn is over, `Main._direct()` points the camera at what is falling, or
else at the heaviest cluster of damage, and turns it to the side of the building the hole is on. Q and E overrule it.

`CorporateAssistance` picks a kind from `data/assistance.json` by how often the team has missed its quota, marks
where it will land, waits, and sends it. The damage is ordinary physics. Heavy items are on their own collision
layer, because rubble used to jam them in the hole they had just made. Before the inspection ends, everything
the company sent is taken away and the building settles once more, still at the risk of the team that stalled.

The team loses when the duck is below 45% of its original height. As a backstop, a team also loses if the
duck ends up resting on a heap with under 12% of the structure still standing.

## Several computers

One computer hosts. **Only the host simulates.** Everybody else builds the same world from the same seed, switches its
physics off and is told what has become of it. So there is one collapse, one duck and one set of points, and two computers
never have to work out the same physics. Files in `scripts/net/`:

| File | What it does |
| --- | --- |
| `net_session.gd` | Hosting, joining, lobby, seats, people coming and going. Knows nothing about buildings |
| `world_sender.gd` | Host: compares the world with what it said last and sends the difference |
| `world_mirror.gd` | Everybody else: does the same to their copy |
| `input_codec.gd`, `look_codec.gd`, `wire.gd` | How a `WorkerInput`, the look of a thing, and numbers travel |

- **Up:** a `WorkerInput` 60 times a second, 37 bytes. Presses are counted, so a lost packet does not lose a jump. Nothing else
  a player sends can change the match, apart from asking to begin, to clock out, to play a free colleague, or to send colleagues away.
- **Down, 20 times a second:** a *tick*, which arrives for certain and in order (what broke, what came loose, what was built, points,
  phases, sounds), and a *snap*, which may get lost (where everything is that moves). `full()` says all of it at once to somebody who
  has only just built the world. Coming late, coming back and starting are therefore the same thing.
- **Gameplay code does not report to the network.** The sender looks at the world and compares. Members put
  themselves on a list when something about them changes (`StructuralMember.mark()`), so a quiet building costs next to nothing.
  Moments that leave nothing behind (blows, sounds, announcements) are the exception: they come from the signals that were there
  before, and from `relay` in `Effects` and `Sfx`.
- **Same numbers everywhere.** Component ids follow from the blueprint, additions are replayed in order, and loose bodies are
  numbered by the host. `WorldSender.mark_of()` is a sum over the fresh world. Whoever gets a different one is turned away.
- **Shown a little late.** The mirror plays everything 80 to 280 ms behind the host, depending on how unevenly messages arrive, and
  glides between the places it knows. Breaks wait in the same queue, so a floor does not vanish before the ball gets there.
- **The player's own worker does not wait.** `Worker.predict()` walks at once. Each snap says which input the host has got to, and if
  it has the worker somewhere else, the difference is made up over the next steps. Climbing, tumbling and driving are shown as the host has them.
- **Rules:** `MatchController` runs on the host. With `remote` set it only repeats what `state()` said on the other side. `shared`
  means everybody has a worker of their own: `active_worker` is then the one at this computer, on duty or not.

**Resting places arrive for certain.** A snap can get lost, and a computer that draws slowly loses many. So whatever has come to rest is
said again in the next tick (`rested`). The mirror's clock follows the wall clock, not the frames, or a slow computer would fall behind.
Both sides say something many times a second in every phase, so the host lets go of anybody who has been silent for `SILENCE_SECONDS`.

A new thing in the world needs nothing if it is made of meshes and stands in `GameWorld`, `Arsenal`, `TeamRoutes` or `Slicks`: its looks
and movements are described part by part. A new machine needs `net_state()`, `net_apply()` and `become_puppet()`.

What travels is plain numbers, texts and lists, never objects. The host checks lengths and ranges of everything it gets, and a
stranger without the site code is turned away before learning anything. Nothing is encrypted.

## Data files

| File | Holds |
| --- | --- |
| `data/structure.json` | materials, member types, joint capacities, simulation settings |
| `data/buildings/apartment.json` | the building: grid, wall codes per storey, rooms, colours |
| `data/furniture.json` | items and which rooms they stand in |
| `data/equipment.json` | trades, boxes, all equipment, the machines |
| `data/assistance.json` | what Corporate Assistance sends, and what it says about it |
| `data/plumbing.json` | leaks, gas, fire, puddles |
| `data/protesters.json` | how many residents on which floor, what they do and how often |
| `data/match_rules.json` | quotas, value by height, times, loss threshold |

`sim.frame_strength` in `structure.json` is the one dial for how sturdy the building is.

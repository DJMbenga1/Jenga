# Adding things, debugging and testing

## A new kind of building component

1. Add it to `components` in `data/structure.json`: label, hit points, value, whether it is structural
   (counts fully towards quotas) and vertical (can be crushed as a support).
2. If it connects in a new way, add a joint type under `joints`. Capacities are in kN and kNm.
3. Create it in `scripts/sim/building_blueprint.gd` with `graph.add_member(...)`, then either
   `graph.connect_members(...)` if it carries load, or `graph.host(...)` if it only hangs on something.
4. Give it a mesh in `scripts/art/member_art.gd`.
5. Run `tests/probe_overlap.gd`. Components that overlap by more than 10 cm jam when they fall.

## A new building

Copy `data/buildings/apartment.json`. The grid lines, storeys, wall codes and room codes describe the whole
layout, at original size: `scale` and `mass_scale` enlarge it. `elevator`, `goods_hoist` and `drainpipes` name
the wall segments they run along. An elevator needs the wall code `E` on each floor it should serve. `BuildingBlueprint.load_building("name")` loads it, and `GameWorld.build()` picks which one.

## A new worker body

Add it to `BODIES` in `tools/make_workers.py` and in `scripts/player/worker_look.gd`, then run
`blender --background --python tools/make_workers.py`. Part names and joints have to stay the same. Test `r01` throws every
body across the yard.

## New furniture

Add it to `items` in `data/furniture.json`, place it in a room layout in the same file, and draw it in
`scripts/art/furniture_art.gd`, all at original size. Mass and hit points decide how it behaves: above
38 kg (95 kg once enlarged) one worker can only drag it.

`material` decides how it slides, bounces and breaks. `spill` lists what falls out (ids under `contents`), `gush` what runs out, `shape` can be
`cylinder` or `axle` for things that roll, and `loft` is how readily a blast lifts it. An id under `jets` flies off under its own
power when damaged.

## A new material

Add it to `materials` in `data/structure.json`: `friction`, `bounce`, `drag` and `spin_drag`, `hard` (share of its energy that
reaches what it hits), `shatter` (m/s at which it breaks), `shards` and `tint`. Its sounds are chosen in
`scripts/fx/effects.gd`.

## New equipment

1. Add an entry under `tools` in `data/equipment.json` and its id either to the
   `tools` (the kit) or the `box` of one of the `roles`, or to `shared`, the company tools everybody may take. A `count` of -1 means
   unlimited. With `per_second` the count is running time, and with `per_match` it is not refilled.
2. Handle its id in `GameWorld._use_tool()`. Return `true` only if it was really used, because that is
   what spends it.
3. Draw it in `scripts/ui/tool_icon.gd` and its held mesh in `scripts/art/tool_art.gd` (also its id in `IDS`). Number keys follow
   the order of the kit, then the company tools. A tool with `"seat": true` is used from the crane or a vehicle and goes through
   `GameWorld._machine_tool()`.
4. A motor needs an `engine` block and a branch in `Arsenal.run()`, called ten times a second. Recoil goes into
   `Arsenal.recoil()`.

Something that holds the building up goes through `building.add_support` or `building.reinforce_member`.

Damage should go through `building.damage_member`, `damage_loose` or `explode`, so that credit, cracks and
sound follow by themselves. `GameWorld.shoot()` sends anything that should explode on contact.

## More residents, or a new idea for them

`floors` in `data/protesters.json` says how many live on each floor, `jobs` how likely each idea is and how long they stick to it. A new idea
is an entry in `Protester.Job`, a weight in `jobs` and a branch in `think()`. If it shows, add a `Worker.Gesture`, which also
reaches the other computers. Floors above the first have not been tried.

## A new kind of Corporate Assistance

Add an entry to `data/assistance.json` with its level, title, announcement and farewell, and a branch in
`CorporateAssistance._deliver()`. Bodies go through `_own()`, so that they are collected afterwards. Test `q11`
checks every kind against an intact building.

## Debugging

**F3** in any match shows the structure: green is calm, yellow and orange strained, red failing, purple
falling, blue marks foundations. Point at a component for its id, load, hit points, deflection and the
force in each of its joints. The panel also shows solver time, loose and awake bodies and frame times.

The sandbox has unlimited equipment. **G** detonates, **R** rebuilds.

## Tests

From the folder that contains `load-bearing-idiots`, with `godot` standing for the console executable:

| Command | What it does |
| --- | --- |
| `godot --headless --fixed-fps 60 --path load-bearing-idiots -s res://tests/run_tests.gd` | All tests: structure (`s`), match rules (`m`), Milestone 2 (`p`), crane, equipment and assistance (`q`), crews, unruly tools and vehicles (`r`), the third round of feedback (`t`), materials, debris and stability (`u`), kits, company tools and the loose ball (`v`), the blueprint (`w`), trades per round, their boxes, the excavator and the laser (`x`), tiles that wear, carry and fall (`y`), water and gas (`z`), the residents (`a`). Add `-- s09` to run only matching ones. |
| `godot --headless --fixed-fps 60 --path load-bearing-idiots -s res://tests/input_test.gd` | Menus, keyboard and mouse, with simulated presses and clicks |
| `godot --headless --path load-bearing-idiots -s res://tests/net_test.gd -- lag=150 jitter=40 loss=0.05` | Several copies of the game connected to each other on this computer, over a connection as bad as asked for, compared with each other. Without `--fixed-fps`: the network runs on real time. |
| `godot --headless --fixed-fps 60 --path load-bearing-idiots -s res://tests/bot_match.gd -- 3` | Bots play three complete matches. Add `- 11` for another random seed. |
| `godot --path load-bearing-idiots -s res://tests/play_tour.gd -- <folder>` | Walks all floors, uses every tool, saves screenshots |
| `godot --path load-bearing-idiots -s res://tests/watch_collapse.gd -- <folder> 25 L0/column/00 L0/column/01` | Removes components and logs what follows |
| `godot --path load-bearing-idiots -s res://tests/profile.gd` | Measures frame times on this computer |
| `godot --headless --path load-bearing-idiots -s res://tests/balance_sweep.gd -- 0.8,1.0,1.2 8` | Match length at different frame strengths, graph only |

After adding a script with a `class_name`, or a sound, run
`godot --headless --path load-bearing-idiots --import --quit` once.

Godot prints a few "leaked at exit" lines after test runs. They come from stopping the engine mid-scene.

## Sounds

`audio/` is generated by `tools/make_sfx.py` from free recordings (sources in `audio/CREDITS.md`).
Playing the game does not need that script.

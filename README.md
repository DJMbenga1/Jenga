# Load Bearing Idiots

Two demolition companies take turns wrecking the same furnished apartment building. Whoever is in charge
when the inspector, a giant rubber duck, comes down with it loses the contract.

This is Milestone 2: an eight-storey building at double size, six tools, two teams passing one keyboard and
mouse, a computer-controlled colleague, and a sandbox.

## Running it

Get [Godot 4.8](https://godotengine.org/download) (the standard version, not .NET), import `project.godot` and
press F5. The first start takes a little longer while Godot imports the sounds.

## A turn

1. **Planning**, 10 s: see your quota and the building. Enter skips ahead.
2. **Sabotage**, 110 s: destroy enough to meet the quota. Furniture, windows and doors fill at most 40% of it.
   Everything is worth less the higher it stands: full value on floor 1, 10% less per floor, 30% on floor 8.
   The screen shows the rate of the floor you are on.
3. **Evacuation**, 20 s: get out. Being caught inside costs dignity, not the match.
4. **Detonation and settling**: charges go off, and the building decides.
5. If it still stands, the other team inherits what you left.

Miss the quota and Corporate Assistance drops a large weight on the roof, on your responsibility. It gets
heavier every round.
If the duck falls below 45% of its original height during your turn, you lose.

## Controls

| Key | Action |
| --- | --- |
| W A S D, Shift | Walk, run |
| Space | Jump, pull up onto a ledge, grab a ladder or drainpipe. On one: leap off |
| Ctrl or C | Climb down, let go, lower yourself over an edge |
| Left mouse | Use equipment. With something in your hands: hold to wind up a throw |
| Right mouse | Quick toss |
| F | Pick up, drag, put down |
| 1 2 3 | Hammer, sticky charge, bowling ball |
| 4 5 6 | Hydraulic jack, timber prop, steel straps |
| X | Call an elevator. Inside: Space up, Ctrl down |
| T | Send your colleague on a break, or back to work |
| Q E, mouse wheel | Turn the view, zoom |
| V | Look at the whole building |
| Enter | Begin early, clock out |
| G, R | Sandbox: detonate, rebuild |
| F3 | Structural strain view |
| Esc | Pause |

## Getting up

| Way | Reaches | Can it be lost? |
| --- | --- | --- |
| Stairs, inside | Every floor and the roof | Yes, flight by flight |
| Elevator, east side | Every floor | Yes. It hangs on the building: lose a mast section and the car cannot pass it, or falls |
| Goods hoist, south side | Every floor and the roof | No, it has its own tower |
| Two drainpipes, south and north | Every floor, on the outside | Yes, section by section |
| Scaffold, west side | Floors 2 to 8, then through the wall | No |

Workers can also pull themselves up onto ledges, hang from them and shuffle along.

## Holding it together

- **Hydraulic jack**: pushes a floor and a ceiling apart. Near a column that lost its footing it snaps
  underneath, which is where it helps most.
- **Timber prop**: the cheap version. It can stand on furniture, until the furniture gives in.
- **Steel straps**: repair one cracked component and make it stronger, once.
- Heavy things need two people. Grab a sofa and your colleague takes the other end.

## Known limitations

- **Balance is only tested by bots.** Three matches on the current rules lasted 3, 5 and 17 turns, 4 to 27
  minutes. Early quotas are easy with charges, from about the fifth round teams start to miss them. Bots break
  things at random, so people will probably play quite differently.
- **Settling often takes 20 to 35 seconds** once the building is badly damaged, longer than the 8 to 15 s in the
  design.
- **Sound was checked by measurement only.** Nobody has listened to the mix yet.
- **Leaning is approximate.** The solver finds static balance at the original geometry. Walls do not buckle
  gradually as they tilt, and collapses begin when joints give way.
- **A solve takes up to about half a second** when the building is close to failing, so damage spreads in
  visible steps. It runs in the background and does not stop the picture.
- **Big collapses slow down.** On a GTX 1050 and i7-7700HQ at 1600 x 900 a frame takes 11 to 13 ms in normal
  play and 20 to 24 ms during a large collapse, with single frames up to 75 ms. When physics cannot keep up,
  the game runs in slow motion instead of skipping.
- **Large windows draw the 3D scene at no more than 1.6 million pixels** and scale it up. On a 4K screen that
  cut a frame from 41 to 19 ms. The limit is `MAX_PIXELS` in `scripts/main.gd`.
- **Debris is limited** to about 110 chunks. Older pieces shrink away.
- **Wreckage can block doorways and stairs.** Hammer it, drag it, jump it, or take another way up.
- **Workers kept their size** when the building doubled, so doors, stairs and furniture are large for them.
- **Your colleague only follows and carries.** They do not demolish anything by themselves.
- **A jack beside a lost column can overload the beam** it lifts. That is how the forces really run: put it
  straight underneath.
- Two test runs with a visible window ended early for a reason that could not be found. Seven identical runs
  afterwards finished normally and Windows recorded no crash.
- No online play, controller support, settings menu or key remapping yet.

## Next milestones

3. **Real multiplayer**: hosted sessions and lobbies for 2 to 8 players, with several workers per team at once.
4. **Strategic depth and content**: more tools, materials, buildings, objectives and game modes.
5. **Presentation and polish**: final art, music, options, accessibility, controller support, release builds.

Playtesting Milestone 2 with people comes first. The code already keeps stable component ids, separates input
from action and keeps the simulation free of scene nodes, with online play in mind.

## More

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how the simulation and the game fit together
- [docs/EXTENDING.md](docs/EXTENDING.md): adding components, buildings, furniture, equipment; debugging; tests
- [docs/DESIGN.md](docs/DESIGN.md): the design in short
- [audio/CREDITS.md](audio/CREDITS.md): sound sources

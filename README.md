# Load Bearing Idiots

Two demolition companies take turns wrecking the same furnished apartment building. Whoever is in charge
when the inspector, a giant rubber duck, comes down with it loses the contract.

This is Milestone 1: one building, three tools, two teams passing one keyboard and mouse, and a sandbox.

## Running it

Get [Godot 4.8](https://godotengine.org/download) (the standard version, not .NET), import `project.godot` and
press F5. The first start takes a little longer while Godot imports the sounds.

## A turn

1. **Planning**, 10 s: see your quota and the building. Enter skips ahead.
2. **Sabotage**, 80 s: destroy enough to meet the quota. Furniture, windows and doors fill at most 40% of it.
3. **Evacuation**, 10 s: get out. Being caught inside costs dignity, not the match.
4. **Detonation and settling**: charges go off, and the building decides.
5. If it still stands, the other team inherits what you left.

Miss the quota and Corporate Assistance drops a large weight on the roof, on your responsibility.
If the duck falls below 45% of its original height during your turn, you lose.

## Controls

| Key | Action |
| --- | --- |
| W A S D, Shift | Walk, run |
| Space | Jump, pull up onto a ledge, grab a ladder. On a ladder: step off |
| Ctrl or C | Climb down |
| Left mouse | Use equipment, or throw what you hold |
| Right mouse | Throw what you hold |
| F | Pick up, drag, put down |
| 1 2 3 | Hammer, sticky charge, bowling ball |
| Q E, mouse wheel | Turn the view, zoom |
| V | Look at the whole building |
| Enter | Begin early, clock out |
| G, R | Sandbox: detonate, rebuild |
| F3 | Structural strain view |
| Esc | Pause |

Stairs gone? The scaffold on the west side has a ladder to every floor. The way in from there is through the wall.

## Known limitations

- **Balance is only tested by bots.** Their matches lasted 6 to 9 turns. One charge usually scores several
  times the quota, so quotas mostly pressure teams that avoid explosives.
- **Sound was checked by measurement only.** Nobody has listened to the mix yet.
- **Leaning is approximate.** The solver finds static balance at the original geometry. Walls do not buckle
  gradually as they tilt, and collapses begin when joints give way.
- **A solve takes up to about a third of a second** when the building is close to failing, so damage spreads
  in visible steps. It runs in the background and does not stop the picture.
- **Debris is limited** to about 110 chunks. Older pieces shrink away.
- **Wreckage can block doorways.** Hammer it, drag it, jump it, or use the scaffold.
- Knocked-over workers tumble as one piece, without loose arms and legs.
- Two test runs with a visible window ended early for a reason that could not be found. Seven identical runs
  afterwards finished normally and Windows recorded no crash.
- No online play, controller support, settings menu or key remapping yet.

## Next milestones

2. **Physical comedy and structural depth**: ragdolls, two-handed and cooperative carrying, better climbing,
   worker weight, hydraulic jacks and improvised supports, visible cracking and deformation, more furniture.
3. **Real multiplayer**: hosted sessions and lobbies for 2 to 8 players, with several workers per team at once.
4. **Strategic depth and content**: more tools, materials, buildings, objectives and game modes.
5. **Presentation and polish**: final art, music, options, accessibility, controller support, release builds.

Playtesting Milestone 1 with people comes first. The code already keeps stable component ids, separates input
from action and keeps the simulation free of scene nodes, with online play in mind.
## More

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how the simulation and the game fit together
- [docs/EXTENDING.md](docs/EXTENDING.md): adding components, buildings, furniture, equipment; debugging; tests
- [docs/DESIGN.md](docs/DESIGN.md): the design in short
- [audio/CREDITS.md](audio/CREDITS.md): sound sources

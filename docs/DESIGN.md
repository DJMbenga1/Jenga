# LOAD BEARING IDIOTS: design document

Working title. This condenses the creative brief into the version the project is built against.

## The one principle

**Players spend the first half of every match laughing at how much destruction they can cause, and the second half terrified of touching anything.**

The moment everything serves: the explosion is over, a corner is missing, the structure leans at an
uncomfortable angle, dust settles, nobody speaks, a beam creaks, the duck wobbles, and the building
is somehow still standing. Now it is the other team's turn to go inside.

## Pitch

Reverse Jenga inside a fully furnished, physically simulated building. Two demolition companies take
turns entering the same building and destroying a mandatory quota of it. Damage persists. The team
that brings it down loses. 2-8 players, teams of 1-4, 10-20 minute matches.

## Rules

1. One shared structure, alternating turns, all damage persists.
2. A team may not pass. Each turn has a demolition quota that grows every round.
3. A component scores once. Moving is not destroying. Chain reactions count for the active team.
4. The higher a component stands, the less it scores: full value on floor 1, 10% less per floor. The safe
   points are high up, the valuable ones hold up the building.
5. Nonstructural loot (furniture, windows, doors) can fill only part of a quota.
6. The structure must settle before responsibility passes to the other team.
7. If the platform under the giant rubber duck drops below about 45% of its original height, the
   active team loses.
8. Missing the quota triggers **Corporate Assistance**: a clearly telegraphed, reckless intervention
   that is attributed to the team that stalled. It escalates with every miss, and the next one is shown in advance,
   so that meeting the quota is always the better idea.
9. Quotas are never impossible. When too little remains, the quota shrinks and the turn is announced
   as a final inspection.

## Turn

Planning (10 s) -> Sabotage (110 s) -> Evacuation (20 s) -> Detonation -> Settling -> Resolution.
The building is twice the original size, so sabotage and evacuation are longer than first planned.

## Pillars

| Pillar | Meaning |
|---|---|
| Honest physics | Failures emerge from load, support and connection. No global health bar, no scripted collapses, no collapse timers. |
| Readable danger | Cracks, sag, dust, groans, sliding furniture and the duck. Never an exact percentage. |
| Reliable hands | Walking, stairs, doors and grabbing just work. Comedy comes from consequences. |
| Straight-faced world | Two sincere, professional, spectacularly incompetent companies. Corporate language, no winking. |
| Expensive dollhouse | Miniature diorama, chunky vinyl-toy workers, warm sun, saturated colour. |

## Tone samples

"Your demolition quota has been approved." / "Structural movement has been detected." /
"Corporate assistance has been dispatched." / "Your team's contract has been terminated."

## Later scope

- **Equipment:** (done: charges, jackhammer, saw, rocket launcher, barrels, winch, thumper, gas cylinder, The Big One,
  airbag, wrecking crane, forklift, drill tractor, expanding foam, turbo charge, leaking fuel tank, mending cannon, guided javelin, bouncy ball,
  excavator, precision laser, crew ladders, harness lines, steel beams) magnet, giant
  spring, leaf blower, portable black hole. Randomised shared
  loadouts with one guaranteed reliable tool.
- **Reinforcement:** counterweights as real load paths.
- **Inactive team:** (done: walking about outside, watching the others) blueprint marking, one nuisance ability per match that can
  never cause a collapse.
- **Modes:** Free-for-all, Cooperative, Double Trouble, Sandbox.
- **Maps:** Apartment, Office, Hotel, Mall, Construction Site, Museum, Hospital, Water Tower, Castle,
  Mansion, Parking Garage, Cruise Ship. None start until the apartment is fun and stable.
- **Modifiers:** Low Gravity, Budget Cuts, Earthquake Season, Extremely Windy, Heavy Machinery,
  Termites, Insurance Fraud, Night Shift, Slippery When Wet, One Big Bomb, Bad Foundation.
- **Progression:** cosmetics only. No gameplay unlocks.

## Milestones

1. Playable structural prototype. Done.
2. Physical comedy and structural depth: ragdolls, two hands, throwing, player weight, jacks, and a
   building of eight storeys at double size with elevators. Then, after playing it: stronger demolition, a
   wrecking crane, more ways to repair, escalating assistance and a dithered view. Then piecewise fracture, unruly
   motor tools, vehicles, a toolbox with three jobs, crews of three and eight bodies. Then three separate
   trades and a box of company tools, a loose wrecking ball and a live blueprint. Then trades dealt out every
   round, a locked box for each, an excavator and a precision laser. Done.
3. Real multiplayer: two to eight players at their own computers, one of them hosting. Lobby with invitations, free choice of sides,
   crews of 1 to 4, coming late and coming back, watching, picking up colleagues, rematches (this build). Direct connections only:
   Steam, a relay for players whose router cannot be set up, and voice chat are left for later.
4. Strategic depth and content.
5. Presentation and commercial polish.

**Being tried:** pipes that leak water and gas, and residents who get in the way (two on the first floor). If they work, there are to be
more of them the higher the floor.

**Noted for later:** the laser is meant as a reward for beating three times the quota. It is always there for now
(`laser_quota_multiple`).

**Noted for later:** colleagues who are not played by a person only follow and carry. They should get work of their own
that suits their trade: demolish, drive, repair.

## Risks watched from day one

Too easy (safe points never run out), too random (unexplained collapses), one dominant strategy, bored
inactive team, frustrating physics, inaccessible building, expensive simulation, unreadable interiors,
fun to watch but dull to play.

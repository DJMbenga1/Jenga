# Load Bearing Idiots

Two demolition companies take turns wrecking the same furnished apartment building. Whoever is in charge
when the inspector, a giant rubber duck, comes down with it loses the contract.

This is Milestone 3: two to eight players, each at their own computer, or two teams passing one keyboard and mouse. The
building has eight storeys and breaks apart piece by piece. Crews have random bodies and three trades that change hands every
round, each with its own kit and its own locked box. There are company tools for everybody, a wrecking crane, a forklift, a drill
tractor, an excavator, a precision laser, and a sandbox. Water and gas run through the walls, and two residents on the first floor
would rather keep the building.

## Running it

Get [Godot 4.8](https://godotengine.org/download) (the standard version, not .NET), import `project.godot` and
press F5. The first start takes a little longer while Godot imports the sounds.

## Playing together

One player hosts, the others join. Everybody needs the same version of the game.

1. **The host** picks SEVERAL COMPUTERS, then OPEN A SITE. The lobby shows an invitation such as `192.168.1.20:24875/ABCDE`.
   Click it to copy it, and send it to the others. The five letters are the site code: nobody gets in without them.
2. **The others** pick SEVERAL COMPUTERS, paste the invitation and press JOIN.
3. Everybody picks a side and says they are ready. The host sets the size of the crews (1 to 4), the length of the shifts and the
   size of the quotas, and begins. Workers without a player follow the others around.

**In the same network** the invitation works as it is. Windows may ask on the host's computer whether the game may use the network.
**Over the internet** the host's router has to pass on **UDP port 24875** to the host's computer, and the friends need the host's
public address in place of the one in the invitation. The game does not set up the router. There is no relay server, and nothing that
travels is encrypted, so only play with people you trust with your address.

- **Your own camera.** Everybody looks where they like, whoever is on duty.
- **Off duty** you can walk about outside, but not go in or touch anything. Tab watches the others at work.
- **Colleagues can be picked up** with F, carried and thrown, if you are both on duty or both off duty. If it happens to you, press
  Space repeatedly. Two players can carry one heavy thing.
- **Clocking out** with Enter ends the shift for the whole crew.
- **If somebody drops out** their worker goes on as a colleague without a player, and they can come back to it with the same
  invitation. New players can join a running match as long as there is a free worker. A company with nobody left loses the contract after 30 s.
- **If the host leaves**, the match is over for everybody.
- After the report the host can start a rematch, or take everybody back to the lobby.
- Esc does not stop the work of the others.

## A turn

1. **Planning**, 10 s: see your quota and the building. Enter skips ahead.
2. **Sabotage**, 110 s: destroy enough to meet the quota. Furniture, windows and doors fill at most 40% of it.
   Everything is worth less the higher it stands: full value on floor 1, 10% less per floor, 30% on floor 8.
   The screen shows the rate of the floor you are on.
3. **Evacuation**, 20 s: get out. Being caught inside costs dignity, not the match.
4. **Settling**, 30 s at most: the last charges go off and the building decides. The camera turns to the worst of the
   damage and follows whatever comes down.
5. If it still stands, the other team inherits what you left. Should it come down before they have started
   work, it is still yours.

Miss the quota and Corporate Assistance helps, on your responsibility. Every miss brings something worse:

| Miss | Corporate sends |
| --- | --- |
| 1st | a paperweight (26 t), a piano recital, or an urgent memo by cruise missile |
| 2nd | your returned photocopiers, or an intern who gets the crane |
| 3rd | the regional inspector, a 60 t duck, or the company satellite |
| 4th | a team building exercise: bowling, through the ground floor |
| 5th on | two of the worst at once, larger every time |

The work order at the start of your turn shows what comes next.

If the duck falls below 45% of its original height during your turn, you lose.

## Controls

| Key | Action |
| --- | --- |
| W A S D, Shift | Walk, run |
| Space | Get out of a colleague's hands, if you press it often enough. Otherwise: jump, pull up onto a ledge, grab a drainpipe. On a ladder or pipe: step or leap off. At the end of a harness line: clip in |
| W, S on a ladder or pipe | Climb up, climb down. Walking into a ladder is enough to get on |
| Ctrl or C | Let go, lower yourself over an edge |
| Left mouse | Use equipment. With something in your hands: hold to wind up a throw |
| Right mouse | Quick toss |
| F | Pick up, drag, put down, colleagues included. At your own box or the long teal one: take a tool. At the crane, a vehicle or the laser: climb in, and out again |
| 1 to 6 | Pick a tool. In a seat: 1 turbo, 2 leaking fuel tank |
| Tab | Play the next member of your crew whom nobody else plays. Off duty: watch the next one at work |
| X | Call an elevator. Inside: Space up, Ctrl down |
| T | Send your colleagues on a break, or back to work |
| Q E, mouse wheel | Turn the view, zoom |
| V | Look at the whole building |
| Enter | Begin early, clock out |
| G, R | Sandbox: detonate, rebuild |
| F6 | Indoors: camera from above, or at its usual angle |
| F3 | Structural strain view |
| Esc | Pause. With several computers: a menu, while the work goes on |

When you go inside, the ceiling of your floor and everything above it disappears. The walls keep their full height, and nothing
changes while you walk around on that floor. The camera looks down more, to see over the walls; F6 keeps it at its usual angle instead.
Workers of both companies who are behind something show as an outlined shape in their company's colour.
**The blueprint** in the bottom right corner is a true-to-scale plan of the floor you are on, drawn from the building
itself. It turns with the view. White stands, orange is damaged, red dashes and crosses are gone, and holes in floors
and walls have the shape they really have. Green marks what your crew put up. The dot with the arrow is you, small dots
are the others on your floor, and the outlined component is the one you are pointing at. The strip beside it shows
all eight floors, with the share of each that is gone in red. In the crane the plan follows the height of the ball and
shows where it will hit. At the laser it follows the beam and marks what is in its way. Ladders, harness lines and steel beams are
drawn in as well.

## Three trades

A crew has three members, and at the start of every round each of them is given one of the three trades. The next round they
move on by one, so everybody gets to do everything. The card before the round says who is what. The three kits have
nothing in common, and **only operators can use the crane, the vehicles and the laser**. Tab moves you to the next
member of the crew whom nobody else plays. Those without a player follow the others around. With several computers a crew can
also have one, two or four members.

Nothing in the kits is entirely safe. **Motor tools keep running when you let go of the button.** They wander, they
drag you along, and switching them off takes several quick clicks. Wait too long and they tear loose, throw
you, and carry on alone.

| Demolisher | Per turn | What it does | What can go wrong |
| --- | --- | --- | --- |
| Concrete saw | 18 s | cuts three times as fast as a jackhammer | pulls you forward, tears loose after 7 s |
| Rocket launcher | 3 | floors you cannot reach | throws you as well, and does not fly straight |
| The Big One | 1 | takes a corner off the building | 8 s to leave |

| Fixer | Per turn | What it does | What can go wrong |
| --- | --- | --- | --- |
| Mending cannon | 20 s | repairs everything near where it lands: walls, floors, windows, furniture. Gets colleagues back on their feet | runs on, wanders, and pushes you about |
| Building in a bag | 2 | puts a whole section back up, from the bottom. Tearing it down again scores nothing | whoever stands in the way is moved |
| Expanding foam | 6 | sets as a pillar under a ceiling, anywhere else as a block to climb on | throws whoever stands there into the air |

| Operator | Per turn | What it does | What can go wrong |
| --- | --- | --- | --- |
| Turbo charge | 3 | from the seat: crane or vehicle go much faster for 2.6 s | then they crawl for 3.2 s |
| Leaking fuel tank | 3 | from the seat: leaves a trail of gasoline for two turns. Whoever walks in it slips and falls, either team | an explosion sets it off |
| Ground thumper | 16 s | breaks the floor | you are standing on it |

### The three boxes

In front of the building stand a red, a yellow and a green box, one per trade. Each opens only for its own trade. What you take
from it counts as one of the **two** extra tools you can carry.

| Box | Tool | Supply | What it does | What can go wrong |
| --- | --- | --- | --- | --- |
| Demolisher | Guided javelin | 1 per round | climbs, then comes down on the point you clicked on the outside of the building. Hold the button and it follows your pointer | cannot be fired indoors |
| Demolisher | Giant bouncy ball | 1 per round | 2.5 m across, never slows down, breaks things for about ten seconds, then bursts | goes wherever it likes, you included |
| Operator | Tow winch | 5 per round | tears out a wall from 15 m away, or fetches furniture | it comes towards you |
| Operator | Oversized bowling ball | 2 per round | nine tonnes, straight ahead | recoil |
| Fixer | Crew ladder | 3 per round | two floors, wherever you lean it. Only your crew can climb it | comes down with the floor it leads to. You need a window or a hole to get in |
| Fixer | Harness line | 2 per round | a line of up to 28 m between two places to stand. Only your crew can ride it, both ways | goes with the floor it hangs on, and does not avoid what is parked below |
| Fixer | Giant steel beams | **1 per match** | props up one side of the building with three beams, so that it cannot lean over that way | they stay for the other company too |

### Company tools

The long teal box next to them is for everybody. You can carry **two** extra tools besides your kit. Everybody turns
up with the jackhammer. Taking a third one puts one back.

| Tool | Per turn | What it does | What can go wrong |
| --- | --- | --- | --- |
| Jackhammer | unlimited | anything, also columns | runs on, wanders, tears loose after 9 s |
| Sticky charge | 3 | walls and floors. It takes two for a column | goes off five seconds after it is planted, or when something explodes nearby |
| Volatile barrel | 2 | can be carried and thrown | goes off when hit, and sets off the next one |
| Loose gas cylinder | 3 | flies through whatever is in front, then explodes | it decides where the front is |
| Hydraulic jack | 2 | pushes a floor and a ceiling apart. Wedged under a column that lost its footing it helps most | shoots out when overloaded |
| Timber prop | 4 | the cheap version. Can stand on furniture | the furniture gives in |
| Shoring tower | 1 | carries far more than a jack | springs open |
| Steel straps | 3 | repair a cracked component and make it stronger, once | the loose end whips back after a second |
| Site airbag | 2 | catches people, furniture and falling pieces | throws people back up, and bursts |

## Machines

**The crane** stands at the north-east corner. Its ball weighs 60 tonnes and hangs loosely on a cable. W A S D drive the
trolley it hangs from, not the ball: the ball lags behind, then overtakes, and swings on for as long as nothing is in its
way. Let go of the keys and the trolley stops, which flings the ball. Shift drives gently. Space and Ctrl raise and
lower it, and holding the mouse button lets it drop. Its height changes only by those keys and by the swing itself.

Drive away first and then towards the building for a really hard hit. A gentle one nicks a corner. The ball goes through
whatever it has the energy to break and only loses the speed that took. The yellow ring marks the spot below the ball.
The blue target marks where it will hit if you hold the keys as you do now, and in how many seconds.

**The forklift**, **the drill tractor** and **the excavator** stand in front of the building. W drives forward, S brakes and then
reverses, A and D steer, whichever way the camera looks. The arrow on the ground shows where forward is. Shift is
faster than is wise, Space and Ctrl move forks, drill or arm up and down.

- The forklift goes through brick at speed. Its forks pick up furniture and rubble with a click, and fling them off
  with another. A wall that does not give way throws the driver out.
- The drill tractor drills while you hold the mouse button, and for some seconds after that. It goes through a wall
  without stopping.
- The excavator clears up. Hold the mouse button and the bucket swallows debris, fallen sections and furniture, up to 14 tonnes,
  which then no longer weigh on the floors. Hold it again over one of the two orange skips to empty it. The arm folds up
  at a wall instead of breaking it. Clearing up scores nothing.

All of them can tip over. Climbing in again puts them back on their wheels. They are parked again for the next team.

**The precision laser** stands on the left of the building. It fires once per round: a level beam, a hand's breadth wide, in one
side and out of the other. W A S D move the point it goes in at, Shift does so finely. Before you fire, the screen lists everything it
will go through. Columns are cut in two, walls get a hole. For now it is there every round. To have
corporate send it only to a company that beat three times its quota the round before, set `laser_quota_multiple` in
`data/match_rules.json` to 3.

## Getting up

Signs float over every way up from the floor you are on, and tell you what to press once you are close enough.

| Way | Reaches | Can it be lost? |
| --- | --- | --- |
| Stairs, inside | Every floor and the roof | Yes, flight by flight |
| Elevator, east side | Every floor | Yes. It hangs on the building: lose a mast section and the car cannot pass it, or falls |
| Goods hoist, south side | Every floor and the roof | No, it has its own tower |
| Two drainpipes, south and north | Every floor, on the outside | Yes, section by section |
| Scaffold, west side | Floors 2 to 8, then through the wall | No |
| Crew ladders and harness lines | Wherever the fixer puts them | Yes, and only the crew that put them up can use them |

Workers can also pull themselves up onto ledges, hang from them and shuffle along.

## How things break

Walls, floors and columns consist of irregular pieces. Damage knocks out the pieces nearest the blow, so holes
have the shape of whatever made them, and what is left can be seen, walked through and shot through. A hole next to a beam costs that
beam its support. Small pieces hang by their last connection for a moment before they fall.

**Debris does damage.** Whatever a blast breaks is thrown away from it and hits what is in the way: walls, furniture,
windows, workers. A standing wall shelters what is behind it, for as long as it stands.

**Everything behaves like what it is made of.** Rubber bounces, cushions give, ceramic and glass shatter, steel hits hard
and rings, barrels and balls roll. Furniture spills what was in it: cans, fruit, books, ducklings. Washing
machines, baths and toilets leave water, and a damaged fire extinguisher leaves the wall under its own power. **Running over
cans, fruit or balls ends on your back.**

**Walls and floors break tile by tile.** Each consists of about forty pieces that crack before they fall. A hole weakens what is
around it: loose bricks hang on for a moment and then drop, a floor keeps a short ledge, a heavy heap breaks through where it lies.
Pieces fall in lumps that burst where they land, and something fast punches a hole of its own size and flies on.

**The building leans before it goes.** A tall frame swings after a blast near the top. Columns that are out of plumb are
pushed further by the weight on them, columns that lost their beams buckle sooner, and a load that shifts all at once
hits harder than the same load at rest. What finally lets go falls the way it was leaning.

## Water and gas

Blue pipes carry water and yellow ones gas. They run along the walls of kitchens, bathrooms and laundries, and up beside two of the
columns. What breaks a wall breaks its pipes as well, and whatever is still fed from below runs out at the break.

- **Water** pushes people over, and leaves a puddle that is safe to walk through but not to run through. It puts out flames. Sparks in a
  puddle, from a saw for instance, give a shock to everybody who stands in it.
- **Gas** collects in the room and drifts next door, or out through holes in the walls. The corner of the screen shows how much there is where
  you stand. Any flame, spark or explosion lights it. A little only flashes. A room that has been filling for a while takes its walls with it.
- **A burning leak** goes on burning for a while. It eats plaster and wood, sets off barrels, and lights spilled gasoline. It hardly
  harms a column.
- Between two turns somebody shuts the valves. What is broken stays shut.

## The residents

Two people in purple hats live on the first floor. They belong to neither company, carry signs, and bother whoever is on duty:

- **They shove.** You can see them draw back first. Near a window you leave through it, and on the stairs you go down.
- **They stand in doorways**, and nail them shut if nobody stops them. Two or three runs at the planks (Shift) bring them down, and so
  does any tool.
- **They borrow a tool** and run off with it. Knock them over to get it back at once. Otherwise they return it after 18 seconds.
- **They take a vehicle** and drive it off down the street. They pull the driver out if there is one. Anybody can pull them out again with F, and a
  crash throws them out like everybody else.

Running into one knocks them over. They go home between turns, and tools, doors and vehicles are put right.
How many live on each floor is set by `floors` in `data/protesters.json`. The idea is to have more of them the higher you get. For
now there are only two, to see how they play.

## Known limitations

- **Residents have only been tried on the first floor**, and only against tests and bots. Whether they are fun or just annoying, nobody knows yet.
- **An intern at the crane can end a match.** In about one of twenty tries on an undamaged building, corporate assistance brought the
  inspector down on its own. That was so before there were pipes and residents.
- **Gas makes matches less predictable.** A burning or exploding room can finish off a building that was already close to its limit. How much
  shorter that makes a match has not been measured.

- **The match lengths below have not been measured again** since charges got a fuse, settling was
  cut short, the trades and the crane were rebuilt, and walls and floors started breaking tile by tile.
- **Balance is only tested by bots.** Three matches on the current rules lasted 7, 8 and 13 turns, about 13, 12
  and 22 minutes. That was just before the jackhammer stopped getting stuck on its own rubble, so it is a little
  stronger now. Bots break things at random, so people will probably play quite differently. A skilled crane operator
  has not been tested at all.
- **Settling is cut off after 30 seconds** per turn. From the tenth second on, overloaded parts give way up to six times
  faster, so that most of what will fall has fallen by then. A building that is still moving after that is handed
  over as it is.
- **Sound was checked by measurement only.** Nobody has listened to the mix yet.
- **Leaning is approximate.** The extra push of a leaning column is worked out at the original geometry and limited, and
  what you see is exaggerated. Members lose strength when they lose their bracing, but do not bend out sideways.
- **Swaying is only shown.** It does not add load and does not move the colliders.
- **A solve takes roughly 0.15 s** in the background. Overloaded parts go on failing meanwhile, a little
  more slowly. How quickly a collapse runs therefore still depends somewhat on the computer.
- **Big collapses slow down.** On a GTX 1050 and i7-7700HQ at 1600 x 900: about 10 to 14 ms a frame outside,
  13 ms inside, and 16 ms in the five seconds after a charge. A complete collapse takes 37 to 48 ms a frame for the ten seconds measured, the
  first four of them about 5 ms more than before there were pipes and residents. When physics cannot keep up, the game runs in slow motion instead of skipping. The
  moment it lets go costs single frames of up to 0.4 s.
- **Unexplained freezes.** For about half an hour of testing, single frames of 0.2 to 0.45 s turned up every few seconds during
  collapses, in this version and the previous one alike, mostly while the engine was drawing. Then they were gone. An earlier test run
  once stood still for 3.5 s and 2.2 s. The cause is not known.
- **A heap stays awake while a worker stands in it**, which costs a few milliseconds.
- **Large windows draw the 3D scene at no more than 1.6 million pixels** and scale it up. On a 4K screen a
  frame takes about 20 ms. The limit is `MAX_PIXELS` in `scripts/main.gd`.
- **Debris is limited** to about 170 chunks and 480 loose things in all. Older pieces shrink away, and the smallest turn to
  dust when something big needs to break.
- **Wreckage can block doorways and stairs.** Drill it, drag it, jump it, or take another way up.
- **Workers kept their size** when the building doubled, so doors, stairs and furniture are large for them.
- **Your colleagues only follow and carry.** They do not demolish or repair anything by themselves. Tab puts you in
  their boots. Giving them work of their own is on the list for later.
- **A jack beside a lost column can overload the beam** it lifts. That is how the forces really run: put it
  straight underneath.
- **Several computers were only tested on one computer**: a host and three more copies of the game, with up to 250 ms of artificial
  delay and 10% of the packets lost. Nobody has played it between two homes yet, and not with eight people.
- **The host's computer does all the work.** If it is slow, the match is slow for everybody. The others see everything 80 to 280 ms
  late, except their own walking. Driving and the crane therefore answer with a delay for everybody but the host.
- **A computer that says nothing for 10 seconds** counts as gone. The same invitation gets it back in.
- **No voice chat**, and no joining without an address, as through Steam.
- Two test runs with a visible window ended early for a reason that could not be found. Seven identical runs
  afterwards finished normally and Windows recorded no crash.
- No controller support, settings menu or key remapping yet.

## Next milestones

4. **Strategic depth and content**: more tools, materials, buildings, objectives and game modes.
5. **Presentation and polish**: final art, music, options, accessibility, controller support, release builds.

Playtesting with people comes first, now also with several at once.

## More

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how the simulation and the game fit together
- [docs/EXTENDING.md](docs/EXTENDING.md): adding components, buildings, furniture, equipment; debugging; tests
- [docs/DESIGN.md](docs/DESIGN.md): the design in short
- [audio/CREDITS.md](audio/CREDITS.md): sound sources

# Throwing Wood on Apple Vision Pro

> **Frozen (Jamie, 2026-12-21).** No further visionOS work and no visionOS builds: `scripts/testflight.sh --visionos` refuses, `--all` covers iOS and tvOS, and PR CI builds no
> `ThrowingWoodVision` target. The code stays as it is, unbuilt, so shared kit changes are not
> checked against it. Lifting the freeze is Jamie's call: revert the freeze PR and build the scheme once
> before anything else. This page describes the app as it was at the freeze.

The **ThrowingWoodVision** scheme in the iPhone Xcode project builds the headset app (visionOS 26, bundle
`com.throwingwood.app`, the same kit and the same engine as the iPhone). The game is the engine's session: every
rule, throw, raise, verdict and the computer's play come from the vendored kubb-engine through `PitchSession`. The
headset app draws it in RealityKit and turns a hand's pull, or three presses of the board's THROW, into the same
touch throw the iPhone's timed throw sends. Nothing in the app decides a rule or a throw.

## What a player sees

The shared opening (docs/RENDER.md) fades into the Home window on a cold start.
If a kept match can resume, Home appears immediately.

**Home** is one window: the **Scene** choice, always in view, beside a few large choices that act on it.

- **Scene**: the scenes as swatches with their names, in the web's labelled rows (Everyday, Demanding, Unreal;
  `SceneWords.groups`), the chosen one marked and its one line under the grid. A scene is a
  unit: its ground, its set and its sounds; there is no other picker. The choice is kept on the device
  (`vision.scene`).
- **Resume your match on Camping**, when a kept match is not over, naming its scene. A kept Kid
  match (from before Kid mode left the apps) is not offered.
- **Play the computer**: on the chosen scene; the one further step is the opponent (the engine's Beginner, Club,
  Pro).
- **Practice**: throw on the chosen scene.
- **Inspect a set**: the chosen scene's set stands at true size in a volume beside Home, so Home stays pressable.

A kept match too old for this build is refused once with the one sentence, not every time Home appears (the refused
file's digest is remembered; the file stays until a new match replaces it).

The player's name is the generated one the iPhone keeps (`PlayerName`); nothing is typed.

A match or practice opens at **life size**: a mixed immersive space with the pitch in true metres (5 m by 8 m inside
the stakes) on the room's floor, the thrower's spot at the person's feet and the room visible round it. Camping and
Techno dim the room. **Tabletop** (the board's button) puts the same match on a table in a volume, for playing seated
and for watching the computer. Either switches to the other at any time; it is one session.

### Throwing

The wood (a baton, or a kubb on an inkast) waits by the throwing hand at hip height. A person throws with the
**timed throw**, the iPhone's and the web's one throw (`TimedThrow` in the kit, its numbers unchanged):

1. **Pinch the wood and pull the hand back.** Hand tracking (`HandTrackingProvider`) follows the pinch point at the
   headset's rate; the hand's travel back along the throw winds the arm back. A comfortable 0.30 m pull reaches the
   full backswing (175°, `SpatialPull.life`); a pull short of 20° is let down, not swung.
2. **Open the fingers** to start the swing. The arm sweeps forward at the phone's tempo for the device's throw
   (400° a second, 240 on Easy; `SpatialPull.stroke(at:level:)`, as the board's THROW).
3. **Pinch again on the solid mark** to release. Any pinch, of either hand, or a tap, counts; it is judged on the
   event's own timestamp, never a display frame. Past twelve o'clock the throw is let down (too late).

The stroke shows on the **throw's heads-up display** (`TimedHud`, `ThrowDisplayView`; the owner, 2026-12-04: the
phone's panel was tiny in the headset, "it should be a more comprehensive HUD"). It is one light, see-through plate,
a thin dark tint and a fine edge, never a solid card, layered in depth: the iPhone's light bar (`ThrowHud`, through
`DialState.timed`) drawn 1.7 times its size a little in front of the plate, and in front of that what is thrown and
how far ("BATON", "8 M"), the words of what to do now in large type ("PULL BACK", "LET GO TO SWING!", "PINCH ON THE
SOLID MARK!", then "12 MS LATE" and the like), and the throw's three steps with the one to do lit and the ones done
ticked (pinch and pull back, open your fingers, pinch on the mark; on the table pull toward you and let go; with
THROW, press, press, press). After a release a **timing strip** shows the solid mark's width round its middle and a
tick where the release came, early to the left and late to the right. While the player's throw waits it stands
quietly (60%): the bands, READY, the steps and the distance; it is gone while nothing is theirs to throw. At life
size it stands ahead of the wood and toward the person's middle at chest height (0.62 m ahead of the spot, 0.32 m
over the hip), turned to the eyes and leaning back toward them; on the table it stands up from the near edge beside
the wood, leaning back. VoiceOver reads it as one element: the words, what is thrown, the distance and the step. The wood follows the arm through the swing. Gaze keeps aiming throughout. The throw goes to the engine as the
iPhone's does (`PitchSession.applyTimedThrow`), so the release's error is the player's timing alone.

While the aim's line from the stance to the target meets the king on its way to a field kubb (engine 1.13.0's
`aim.kingInLine`, `PitchSession.kingWarning`), the line by the wood says "The king is in the way", at life size and on
the table, first, with the rest of the line (a stroke's hint, the swing being off, how to throw) under it; it goes the moment the target or the stance moves off the line,
and VoiceOver says it once each time it comes (`Game.kingWarning`). The target ring and the stance are the engine's
(`aim.marker`, `aim.thrower`), so a stance it offers off the target's axis to keep the king out of the line is drawn
where the engine puts it.

For a player's first three throws a line by the wood says how ("Pinch the baton, pull back, open your fingers,
pinch on the solid mark"; on the table "pull it toward you, let go"), and a stroke that was not a throw says why
there ("Pull back further, then open your fingers", "Too late: pinch sooner"). A hand near the
wood makes it grow a little, to say a pinch will take it (within 30 cm).

**Without hand tracking** (the person tapped Don't Allow, or turned it off later; a device without it, as the
simulator; a provider that would not start or stopped, which is started again; or no hand seen for 10 s with the
throw waiting) the hand's pull cannot be followed. `HandTracker.access` says which (`HandAccess` in the kit), and on every throw
while it lasts the coach line and the board say that swinging needs hand tracking, where to allow it when it was
refused ("Settings, Apps, Throwing Wood"), that THROW on the board works without it and how, and, where no tracking runs, that
the wood can be pinched, pulled back, let go, and pinched again on the solid mark: the system pinch and drag makes
the same three moments (`SpatialPull.lifeDrag`, 0.25 m for the full pull, back or down). Without tracking the
release pinch must land on something in the scene (the pitch, a piece), as every system pinch does.
The game always plays on.

Aim comes from where the person looks: a look and a pinch on the pitch (or a kubb, which highlights under the gaze)
moves the target ring there, snapped as the engine snaps it. Looking at the target while pinching the wood sets the
target and takes the wood in one motion. While the wood is pulled back a faint dotted arc shows the flight that pull
would make. The same pull and the same release always make the same throw: nothing random is added.

On the **table**, pinch the wood at the near edge, pull it toward you (or down), let go, and pinch anywhere in the
volume on the solid mark: the same throw at table scale (`SpatialPull.table`, 0.15 m for the full pull, a forearm's
easy draw toward the chest while seated; the life-size 0.30 m would take the hand out of the volume).

**THROW on the board** is the web's timed backswing on three presses (Jamie, 2026-12-14; the press throw that
wound back by time, the web's One key, is gone with it): THROW drops the ring on its own (the display shows the knob
reach the stripes), POWER in the stripes starts the swing from there, RELEASE on the solid mark throws, each judged
on the press's time, at the device's throw's speeds (`TimedThrow`, as on the iPhone); a pinch anywhere releases the
swing too. The button carries the word for the next press. It is there whenever the player may throw, for anyone who
cannot pull and pinch in space, without hand tracking, and for VoiceOver and Switch Control, whose activate is a
press (read "Throw", its value the next step: THROW, POWER, RELEASE). The hand's pull and pinch stay as they are. It
replaced **Throw by holding** (the owner, 2026-12-04), whose kept switch (`vision.holdToThrow`) is removed at launch.
Nothing a press throw does is perfect for free: its release is the player's timing, as every client's is.

### A match

The opening throw to the king, field kubbs, inkasting thrown kubbs, raising, the advantage line, punishment kubbs,
the king shot and the winner are all the engine's. The headset adds:

- **Raising**: numbered pads stand at the two ends of the lying kubb; pinch the number of a legal end. A refused end
  is dimmed. Pinch another lying kubb to raise it first.
- **Punishment**: a ring shows where the kubb would go; look and pinch the ground to move it, then **Place kubb**.
- **The computer's turn** plays by itself at the iPhone's pace, its throws flying toward you at life size. **Skip**
  on the board plays the rest of it at once (the engine's `skipComputer`).
- **The board** stands beside the pitch, just outside the sideline nearer the player and about 3 m up it, facing
  them, so it never stands over their own half or covers a kubb being raised: the scene, the turn and baton, both
  teams with their base kubbs standing, and one line saying what happens now. Along its top, always: **Move board
  here** (life size: it comes in front of where the player looks and stays there until they walk off) and **Home**
  (the match is kept, as the Digital Crown keeps it). Life size has no window bar, so these are the way out and the
  way to bring the board back within reach. Under it: Replay, Inspect, Tabletop or Life-size, and More: in a match
  **New match…** (one confirmation, then Home with the scene choice; the kept match stays until a new one starts),
  score sheet and resign; in practice **Change scene** (switches in place). Under the board's lines, **THROW** while
  the player may throw.
- **The table** is a volume with the system's window bar and close button; closing it, or Home on its board, comes
  back to the home window. Home is the app's default scene and opens at launch; the table and set volumes are never
  restored on their own, so the app is never left with no window.
- The match is kept after every action and **Resume your match on <scene>** carries it on after a relaunch.
- The computer is named by its level, as on the web: **Club Bot** (`SeatWords.shown`), on the board and in the
  winner's line.

**Changing ends without walking**: at each of the person's own throws the pitch comes to them. If the thrower's spot
moved (the advantage line, a punishment stance) or the person walked off to look at the far end, the pitch fades
out, moves so the spot is at their feet, and fades back in (0.6 s). It never turns: the yaw is the way the person
faced when the space opened (`PitchAnchor`). It never moves while they watch the computer.

**No watch camera.** Engine 1.13.2's TV camera for the other side's throws (docs/MATCH.md) is the iPhone's and the
Apple TV's, never the headset's (the owner, 2026-12-04: "Vision Pro is a wait and see... it could be jarring in there.
I think in there your view is just where you are"): `Game` sets its `PitchSession.watchCamera` to nil, so a `setView`
would carry no `watch`.

### Replay

**Replay** on the board plays the last throw again on its own clock (never the match's): quarter speed by default,
**Slow** off for full speed, **Pause**, **Again**. At life size **From the line** stands the person behind where it
was thrown and **By the targets** beside where it landed, each with the same fade.

### Inspecting

**Inspect a set**: the scene's corner stake, kubb, king and baton at true size in a volume. Pinch one to pick it
up, turn it, bring it close (`ManipulationComponent`). Its size and mass are the engine's own numbers, read from a
throwaway Lua state of the vendored engine with the pointer tune applied (`PieceSpecs` in `KubbEngine`), so the
weighed pieces, the 7 mm bevels and the baton's rimmed ends show as the engine plays them.

Every piece the headset draws is one block of wood, and the model is the engine's (kubb-engine `core/wood`,
`kubbCall("wood.piece")` since 1.13.5; Jamie, 2026-12-04: "the models themselves should be in the engine").
`KubbRenderer/WoodShape.swift` reads it from an engine of its own, turns it into the spatial frame and fills the
paint's pictures; `WoodModel.swift` makes the RealityKit model. A kubb and the king are one mesh with the engine's 7 mm chamfer on the four long edges and their ends
eased 1.5 mm, a baton one turned mesh with the engine's rounded 7 mm rims. A set's bands, the king's crown and a
scene's edge lines (Techno's light, Black & White's ink, down the middle of each chamfer) are painted on as
textures, never laid over as a second solid: two solids' faces in one plane flicker, and their edges stand proud.
The crown is paint at the four top corners; the king's top stays flat, as the engine's box is.

**Inspect** on the board (or during a replay) freezes the moment: the match stops, and at life size you can walk
round it. On the table, the turn buttons turn it. Overlays, each switchable:

- **Shapes**: each piece's collision shape from the engine's numbers (the bevel is drawn as a rounded edge).
- **Contacts**: where each piece meets the ground under it (green within 6 mm, orange otherwise) and the last throw's
  piece-to-piece contacts up to that moment, drawn between the two pieces' centres (the engine records which pieces
  met and when, not the point).
- **Path**: the thrown piece's path and its hard ground impacts.

Under them, the pitch's surface as the engine treats wood on it: its friction, bounce and rolling resistance and
the rest of its parameter set, read by name from the engine's `world.surfaces` (`PieceSpecs.surfaces`), so a new
engine's surfaces show without a change here. Pinch a piece to read its pose exactly as the engine has it:
position in metres and the quaternion, with the frame.

### Scenes

All nine scenes come from the engine's scene catalogue. The ground is drawn from the engine's `ground` answer,
which from engine 1.11 is flat on every pitch (the owner's decision of 2026-12-01: a ground shape a player cannot
learn goes, and Real Pitch is how each surface treats wood); no wear, craters or footprints are drawn. Each scene
uses its own set's paint (Classic, USA at the Tournament, Minnesota in Snow, NASA on Mars), and Mars's rocks and
the Court's fixtures stand where the engine has them.

At life size Camping stands in its clearing of pines under the moon, by a campfire, and the Tournament has its
numbered neighbouring pitches playing their own matches round yours (their own engine on their own queue, quiet and
far), both from the kit's scenery (`SpatialScenery`). Snow falls in Snow. Techno is a set of light: dark pieces
with glowing edges in team colours, a pink king, a light trail behind the thrown piece and a ring where a piece hits
the floor. Its sounds are the kit's own (`SceneSounds`): synthesized hits, floor tones and the king's fall, calmer
under Reduce Motion; on the Court wood lands with the foam mat's thud. Every other scene uses the iPhone's recorded
wood knocks, and every sound is spatial, from where the throw is. Reduce Motion drops the trail and the
falling snow, keeps the rings from growing and stands the Tournament's neighbours still.

Online play is not in this build. The prototype's path could not be carried into this app with little effort, so it
was left out; the iPhone and the web keep online play. So there are no emotes (3.0) on the headset either: they
are sent and seen only on a pitch (docs/ONLINE.md "Emotes").

## Five-minute headset playtest

1. **Home**: is the Scene choice obvious? Pick Park, then Play the computer, Club. The pitch appears on the floor with your feet on the near
   baseline. Walk onto it, look round, then come back. Is the floor where the pitch is? Is the board readable?
2. **The throw to go**: the baton waits by your right hand. Look at the king, pinch the baton, pull back until the
   knob sits in the power band, open your fingers, and pinch again as the knob crosses the solid mark. Then throw a
   few batons at the far kubbs. Is the wood where your hand expects it? Is the display readable where it stands, ahead of the wood, without turning your head? Does a
   comfortable pull reach the band? Do the release words ("12 MS LATE") match what you felt?
3. **The computer's turn**: watch its batons come toward you. Press Skip once. Raise a kubb by pinching an end's
   number. If one of your thrown kubbs is a punishment, place it.
4. **Tabletop**: press Tabletop on the board and play a throw seated: pinch, pull toward you, let go, pinch on the
   mark. Press
   Life-size to come back.
5. **Replay and inspect**: press Replay, switch to By the targets, pause near a hit, press Inspect, turn on
   Contacts, and walk round the frozen pitch. Pinch a kubb to read its pose; read the surface's numbers.
6. **Inspect a set** from Home in Techno: does it open beside Home? Pick up the king and bring it close.
7. **Moving and leaving**: in a match, look away from the board and press Move board here (or find the board beside
   the pitch): does it come in front of you at a comfortable reach? Press Home on the board: the home window, with
   Resume naming the scene. In practice, More, Change scene, Snow: does the pitch change in place? On the table, close
   the volume with its window bar's close: does Home come back?

Report back: whether the pull and the release pinch felt natural, whether the display was easy to read and where it should stand, where the wood should wait, the board's
distance and size, any discomfort when the pitch moved, and anything that looked wrong in a scene.

## What only a headset can verify

The simulator has no hand tracking and no floor, so these are guesses until someone wears it:

- **The pull's reach**: `SpatialPull.lifePull` (0.30 m for the full backswing), `tablePull` (0.15 m) and
  `dragPull` (0.25 m, without tracking). Single constants in `SpatialPlay.swift`.
- **The release's timing**: that a pinch's timestamp (hand tracking's anchor time, or the system gesture's) lands
  on the clock the swing runs on, so "RIGHT ON TIME" is right on time. A headset may add a constant lag; if every
  release reads late by the same amount, that lag wants a correction like the TV's.
- **Pinch thresholds**: closed under 2 cm between thumb and index tips, open over 4.5 cm. The release pinch is fast:
  whether it is seen at once, and whether the opening that starts the swing is clean.
- **The display's place and size**: ahead of the wood at life size (0.62 m ahead of the spot, at chest height, scale
  0.55) and
  at the table's near edge; both seated and standing.
- **Where the wood waits**: 24 cm to the throwing side, 8 cm ahead of the spot, at hip height (56% of eye height),
  taken by a pinch within 30 cm of it.
- **Gaze plus pinch**: whether looking at the target while pinching the wood both aims and takes it reliably, or the
  two fight.
- **Comfort**: the fade when the pitch comes to you, the board's place (ahead left, about 1.6 m) and size, the
  height of the raise numbers.
- **Floor placement**: the space's origin is taken as the floor under the person when it opens. World tracking
  starts with the space, apart from the hand tracking permission; if no head pose comes in 4 s the origin stands
  in, and the first real pose places the pitch again.
- **Spatial audio**: that knocks sound from where they happen, and the Techno and Court sounds.

## Building and testing

Kit tests (the hand-to-pull mapping, the timed throw through it, the press throw, placing a life-size pitch, a throw through the engine, the piece numbers):

```sh
swift test --package-path ThrowingWoodKit --filter "SpatialPlayTests|PieceSpecsTests|SurfaceSpecsTests"
```

The app, and its UI tests on the existing **Apple Vision Pro** simulator (one at a time; shut it down after):

```sh
xcodebuild -project ThrowingWood.xcodeproj -scheme ThrowingWoodVision \
  -destination 'generic/platform=visionOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild test -project ThrowingWood.xcodeproj -scheme ThrowingWoodVision \
  -destination 'platform=visionOS Simulator,name=Apple Vision Pro' -parallel-testing-enabled NO
xcrun simctl shutdown "Apple Vision Pro"
```

The UI tests (`ThrowingWoodVisionUITests/VisionTests.swift`) play a whole solo turn at life size through the board's
THROW (`VISION_PRESS_ON_PLAN`, Debug only: XCUITest's taps cannot time a swing, so each press is taken as made on the
plan, POWER at the plan's backswing and RELEASE on the solid mark's middle; the kit's `SpatialPlayTests`
time the real presses); press a throw without hand tracking and step the display through waiting, the descent and the
timing strip; feed the tracked-hand path one synthetic timed throw (`VISION_FAKE_SWING`, Debug only: a pinch at the wood, a pull
to the middle of the power band, the fingers opened, and a pinch timed on the middle of the release band); switch to the table
and back; open the last throw's replay and inspect it with contacts and the surface readout; relaunch and resume;
resign a match against the Beginner computer at the throw to go, throw the baton to go the engine holds the resignation for, and play again; practise in every scene and in Techno; show the wood on the table; open a
set; pick Camping on Home, start a match on it and see Resume name it after Home on the board; use New match… and,
in practice, Change scene from More, then Home on the table's board; and open two sets from Home in turn. With
`TEST_RUNNER_KING_BEHIND` and `TEST_RUNNER_KING_CLEAR` set to the text of the kit's `Fixtures/king/behind.json` and
`clear.json`, `testTheKingInTheWayByTheWood` resumes each (`VISION_TEST_KEPT`, Debug) and checks "The king is in the
way" by the wood at life size and on the table, and none on a clear line. Just after launch visionOS is still bringing
Home's window in and a tap on a scene button finds no hit point and is lost, so the tests pick a scene with `pickScene`,
which waits until the button can be hit and sees it chosen; the match loop's raise, place and skip taps let a button that
went on its own before the tap go (`tapUnlessGone`). `XCUIScreen` returns no picture of a visionOS simulator, so for review pictures run a watcher that answers the
tests' requests with `simctl io screenshot`, and pass its folder:

```sh
dir=$(mktemp -d); udid=<the simulator's id>
bash -c 'shopt -s nullglob; while true; do for f in "$1"/*.request; do xcrun simctl io "$2" screenshot "${f%.request}.png"; rm "$f"; done; sleep 0.25; done' _ $dir $udid &
TEST_RUNNER_VISION_SHOTS=$dir xcodebuild test ...
```

## Preparing a TestFlight build

From a clean commit on main, `scripts/testflight.sh --visionos --archive-only` runs the full Mac release suite,
archives the headset target and checks its signature; `scripts/testflight.sh --visionos` uploads. The iPhone and
headset apps share `com.throwingwood.app`. App Store Connect, tester groups and review are Jamie's.

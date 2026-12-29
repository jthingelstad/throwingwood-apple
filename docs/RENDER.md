# The iPhone pitch

Practice opens on grass, in Park; the practice menu picks a scene, which brings its own surface and set (engine 1.10.0: no surface picker). Tap the pitch to put the circle there (a tap on or beside a standing kubb aims at it), or drag anywhere to place it exactly. On iPhone and iPad a baton drag keeps its final point on lift. The circular lens looks down at 65° from the player’s side, showing 45 cm across at the selected ground point, with a line from the stance. On 3.2 an amber ! marks a fallen kubb the previous miss struck first if it remains in the approach. The symbol stays inside the rim when the obstruction is outside the view. Walk sideways or change ARC to try another angle. A slow drag over standing wood moves 2 mm per point, easing to 10 mm per point at full speed or on open ground. Inkasts keep their usual movement. To throw, pull down anywhere for distance, let go to start the swing and tap on the solid mark (the timed throw, "The meter" below). The striped band is the backswing and the solid band the release (each with ink end-marks, so they read apart without their colours). Practice takes batons and the engine's `pointer` tune.

## Screen language on 4.x

The phone, iPad, Mac Catalyst and Apple TV observe the active account or guest
language. A second display shares that choice. Changing it redraws the labels
in place without restarting the current game. Keep an observed label computed.
A static stored string would keep whatever language it first saw.

Use `gameText("Move \(name) up")` for authored copy. The template key is
`Move {0} up`. Values stay separate so even a name matching a key or containing
braces is preserved. For a label from an engine or art catalog, translate it
at presentation with `ScreenWords.shared.label`. Keep raw IDs, event codes,
network payloads, review inputs, names and text from other players out of
lookups. A missing data label displays its own text. The OS picks the
language of the iPhone, iPad and Mac location request from the app
bundle’s localized `InfoPlist.strings`, independent of the account.

The app uses native tables generated from the [4.x web phrases](https://github.com/jthingelstad/throwingwood-web/pull/801)
and `scripts/apple-phrases.json` for Apple copy and context. A standalone
check verifies all seven bundled tables, source templates and arguments.
With a 4.x web checkout, compare against the shared dictionary as well.

```sh
python3 scripts/screen-words.py "$WEB_SOURCE"
python3 scripts/screen-words.py "$WEB_SOURCE" --check
python3 scripts/screen-words.py --check
swift test --package-path ThrowingWoodKit --filter ScreenWordsTests
```

One English word that other languages say in two ways takes a sense:
`gameText("Throw", sense: "heading")` reads the key `heading.Throw`, a noun, and
`gameText("Throw")` the verb. Its words are in `scripts/apple-phrases.json`.

Danish, French and Dutch went live with 4.0 without native readers, so Settings asks a
player in any language but English whether a translation sounds wrong. What they type goes
as `feedback` with `mode: "settings"` and the language; every other report names the
language too.

## Hand control for 4.x

The normal 4.0 application starts on 4.1. Every player has every mode, signed in or not,
online or offline (`ModeAccess`, the web's docs/MODES.md): only one that the last good
`GET modes` named in `disabled` is held back, and that answer is kept on the device. A
paused mode starts no new game or rematch. A save resumes, and the pitch server lets a
player who has a seat finish the match. A brand-new player's Home shows the other modes
locked, each with "Finish a game of Kubb to open this mode.", until a finished match of any
mode, a throw made before 4.0, or games on their account (the web's docs/MODES.md "Who may
open one"). A throw or a lesson with 4.0's hand opens nothing; a link or an invitation does. The local API can pause modes
with KUBB_DEV_DISABLED_MODES=power. The TV watches shared modes and
plays local games. A player may invite a friend or resume from Games
on iPhone, iPad or Mac, with an account: a guest joins by link and is asked to sign in to host (Jamie,
2026-12-27). A seat is this device's member id and key
(`BaseballPlayer`, a guest's kept apart from an account's), and Games lists what this device
played (`GuestModeGames`). An observer never advances a turn. For a test run:

- Launch the normal scheme against the local services. Finish or resign an
  ordinary game, then return Home. Try the guided hand, automatic language
  and explicit English, Swedish, German or Spanish. Resume a previous 3.2 or 3.3
  save before starting a new game to verify the older input is preserved.
- In Speed Kubb race to the king locally or with a friend, or play Kubb 99
  with seven bots. In Power Kubb (Beta), buy a move on your turn. Close
  and reopen each game. Finish it and play the last solo recording.
- In the lobby or at a confirmed finish, choose Play something else as host.
  Check the player and spectator enter the same new pitch in their old roles.
  The original pitch keeps its history and its own game rules.
- With emotes enabled, open the picker while aiming or watching. The first
  page shows favorites and later pages show the remaining owned emotes.
  A local match shows a bubble here only. A pitch broadcasts to the other
  joined players and watchers, including the receive-only TV display.
  DevelopmentGameTests/testOwnedModeEmotes also sends from the second page
  when TEST_RUNNER_MODE_EMOTES_PORT points to the local web catalog.
- Signed mode results appear under Your games after server verification.
  The server checks each game before awarding chips. Guest saves and
  recordings stay local and separate from every signed-in account.
- Run ModeGameTests and the simulator DevelopmentGameTests.testModesFromHome.
  The latter exercises the actual Home while offline, including the public
  cache, Speed, Kubb 99, Power and the ordinary Practice hand.

For isolated fixture work, Debug also accepts -TW4 on iPhone, iPad,
Mac Catalyst and Apple TV. It opens a local test board, offline unless
[shared Baseball](#shared-baseball-on-loopback) is enabled. Release
builds omit this launch shortcut.

1. Choose Baseball Kubb, six to nine innings, your throw level and a bot.
   Start the game. The first throw waits at white and gold, then the same
   field kubb is set up for a live throw. Skip starts the game immediately.
   How to throw repeats the lesson before opening regular practice.
2. Aim on the pitch. Use the throw button, Space, Return, a controller's
   A or right trigger, or Select on the Siri Remote. Press at white and
   again at gold. TV uses the saved latency measurement. Left and right
   step between targets. On TV use Play/Pause to skip the lesson and
   Menu to pause. The winner of the opening throw picks a batting
   order. Speed and skip are available on a bot turn.
3. Pause and choose Close. Relaunch with the same argument and choose
   the same mode, then Resume. Baseball and Kubb have independent local
   saves and action logs under `development-solo`. A lesson or Practice
   cannot replace either save. tvOS keeps these in its purgeable caches.

The kit owns the session, hand and input. The shipped 3.x views keep their
existing throw. A caller can create a `HandThrow` only when the dial supplies `timing`.
Use one value per aim and pass the TV's measured lag in seconds at creation.

- Feed button-down events to `press` with the input timestamp in uptime seconds.
  Use the THROW hit test for the first touch. Send every up edge to `lift`.
  While `aimLocked`, the entire touch surface and the entire remote pad count.
  A pause, focus loss, second finger or turn change calls `interrupt`.
- Read `frame(at:)` for the display, make a `HandPose` of it (or of the last release: the
  empty hand shows a quarter of a second more) and draw it with `HandOverlay.draw` at
  `HandOverlay.place`, grown by a `HandGrowth` the view keeps. The drawing is the web's
  `throw-hand.js`. Its colours, outlines and fingers are data: `Places.json` "hand", which
  `scripts/vendor-places.sh sync` writes from the web, with the faces of THROW and POWER.
  Pass `HandWords.button` and `cue` to the button and its spoken hint. The
  lesson waits at both marks. The display clock never advances the input.
- Once queued presses through a time have been delivered, `expire(through:)`
  lets down a missed swing. A let-down keeps the baton. Only a `release`
  event carries the measured `hand` for the engine. Send it once.
- In Kubb and its Practice `ThrowTeacher` says over the pitch what the web's hand.js
  does: what to press, why a throw was let down, and after a miss what to change, with a
  dot where it first touched, until the piece, the target or the place changes. Hard
  hears only why a throw was let down. `CuePlace` has the web's places for the words.

The native tests also use the [4.1 checkpoints](https://github.com/jthingelstad/throwingwood-web/pull/798).
`HandGameTests` plays the measured inputs through the development engine,
checks each action hash and reloads the snapshot in a new engine. To test the
private preview recording on the same host, set `TW_BASEBALL_40_DIR` to
an exported tree of the engine tag v4.0.18. That engine is never bundled.

The reference is the [web Baseball fixture and messages](https://github.com/jthingelstad/throwingwood-web/pull/797)
for engine 4.0.18. With that web checkout in `$WEB_SOURCE`, refresh the
fixture and generate the Apple String Catalog together on a Mac with Xcode.
Commit both the source catalog and the native tables the Apple compiler
writes to `Localization`. This also supports SwiftPM versions that copy a
raw catalog into the bundle without compiling it.

```sh
cp "$WEB_SOURCE/tests/fixtures/baseball-hand-4.3.json" ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/
cp "$WEB_SOURCE/tests/fixtures/baseball-hand.json" ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/
python3 scripts/hand-catalog.py "$WEB_SOURCE"
python3 scripts/hand-catalog.py "$WEB_SOURCE" --check
swift test --package-path ThrowingWoodKit --filter HandThrowTests
```

Set `SCENE_LOOKS_OUT` to a directory to save pictures of the hand over a
practice pitch. These tests use the reference dial and expected angles.
The paired 4.x engine and the app views remain separate integration work.

## Picture and clock

`KubbRenderer.PitchRenderer.draw(in:size:camera:scene:)` takes a top-left-origin canvas (`PitchCanvas`: the GPU's, or a Core Graphics context; "The GPU draws the pitch"). Size is in points. The renderer saves and restores the caller's graphics state. The model retains the seeded ground texture, the default stakes and the committed ground mesh between frames. A render never calls Lua.

- The camera is the engine's eye, orthonormal basis, focal length and principal point. In eye space, depth clips at 0.05 m. Projection divides right and up by depth, inverts screen y and applies the principal point. Landscape centres the 400 × 240 reference frame at `min(width/400, height/240)`. The portrait fit is described below. Sky and ground extend to every edge. The same transform casts drag points back onto z = 0.
- The scene accepts surface, set, posed items, advantage line, target, arc, thrower, raise footprints and punishment keep-out circles. The local z axis runs along each piece. Kubb, king, baton and stake extents, six stake positions, paint and team bands (a set's colours, its head band's detail and the king's emblem are the engine's `wood.sets` since 1.13.5, read once; only the drawing of a star, cross, wave or cheese is here), the ground's colours (pitch, rough, speck, sky, haze, lines, the Tournament's stripes: the engine's `wood.palette` since 1.13.7, the web's values for every scene, read once in ScenePalette.swift; the Swift tables keep only what it does not answer; Beach's lines rope brown since 1.13.8), the pitch's lines (the engine's `wood.field` since 1.13.8, PitchField.swift: the outline, the centre line's dashes, the advantage and Kid lines; the Court's mat keeps its centre line whole), the king's crown notches `kingNotch` (measured from the engine's king, `wood.crownCut` 0.073 of its height since 1.13.8), light direction, hard shadows and near-plane clipping follow the web renderer. Nearby overlapping boxes use separating planes to correct depth order. The arc stops 0.45 m short of its target so the kubb stays visible.
- Every piece is drawn at the quaternion the engine gives, never stood up in Swift. From engine 1.0.0 a kubb standing plumb sits in its seat in the turf, leaning up to 2 degrees on grass, 3 on sand and 1.5 on snow, plumb on the Techno grid (kubb-engine docs/notes/physics.md "The seat"): the session's items and every recording already carry the lean, so the aim, a throw's first frame, the other side's throw, the minimap and the wide view need nothing of their own. The engine's own watched raises end on their entry's `seat` (docs/MATCH.md); a raise drawn from a need's plain poses (by hand, AUTO, another member's) ends plumb and takes its seat with the next throw's items.
- `PitchSession` owns the main-actor engine for practice and solo. A tap or target drag calls `setTarget` (`AimDrag`). Native meter touches feed the pointer dial on the touch clock, alongside the display clock used for playback and scenery. The meter converts timestamped finger positions to forward degrees from six and delivers arm, stop and lift frames to the same session used by the scripted `ThrowInput`. The display link sleeps on a still, unattended pitch and stops outside the active scene.
- The release frame already contains the applied throw (engine 1.7.0 computes it a slice a frame instead: "Sliced throws" below). Decode its tracks, index moving bodies by id once, and retain static poses. Between samples, interpolate position and normalize the shortest-path quaternion blend. The session's one `showAt` call per moving frame supplies the camera, speed and dial. The typed playback response skips its redundant items array. The release tick can make both calls. Reaching rest holds the last picture for 0.8 s, then one `view` loads the next aim. The verdict stays `Pacing.verdictShown`, 3.5 s from the throw coming to rest, or goes at the first press of the aim (docs/MATCH.md).
- Timeline bursts follow world anchors. Flash, pop, the second KLAK, king crown and wood chips run on elapsed display time while the session can slow flight time. The engine supplies the flag and verdicts. Off-target words go first. The display face is Londrina Solid Black, with its OFL in the app bundle.
- **Baseball's ballpark** (`Ballpark.swift`): the web's `modes/baseball/ballpark.js`, shape for
  shape: the field, wall, dugouts, seats and crowd, scoreboard, lights, roof, net and poles, in
  the home frame, drawn through the opposite-end camera when home is at the far end. The colours
  are `Places.json`, written from the web by `scripts/vendor-places.sh sync` at the commit it
  names; none is typed in Swift. The crowd jumps for 1.4 s when a moment cheers, never under
  Reduce Motion.
- **Baseball's moments** (`BaseballMoments`, `BaseballCards`; the web's `src/modes/baseball/moments.js`, `words.js` and `style.css`): what a throw did, from the engine's `view.events`, said big over the pitch one after another (Run!, King!, Strike 2, Walk-off!), then between halves a card with what ended it, the runs, who bats next and the box score. The game stands still for them: `PitchSession.saying` stops the aim, the computer, the raise and, online, what the others have sent. Each goes by itself (1.1 to 2.4 s, the card 3.8 or 6.5 s) or on a tap, Space, Return, Escape or A; the card stays while the box score is read. "Play ball!" stands over the first aim and nothing waits for it. A game opened part way says nothing it said before, and the end card waits for the last word. Reduce Motion: no movement.
- **Toppling the king** (web 3.1.29, `KingMoment`; the web's src/game/king-moment.js): when playback reaches a king burst not taken back, outside the throw to go, `PitchSession.kingMoments` counts it, and a board showing it (the iPhone and iPad's match, practice and replay; the Apple TV's own match; the pitch display's live throws, not its instant replay) plays the moment: the picture (the pitch and its bursts, never the controls drawn over it) shakes for 320 ms through (0, 0), (6, −4), (−5, 3), (4, 3), (−3, −2), (2, 1), (0, 0) pt, grown 1.03 so no edge shows, and KING! (`KingWordView`, PitchDisplay/KingWord.swift: an ink box, paper letters, Londrina Solid at 13% of the width between 56 and 112 pt, tilted 3°) stands centred 38% down for 1000 ms: from half size and unseen it springs to 1.12 by 14%, settles by 24% and fades growing to 1.04 from 80%. A second king replaces the first; a king reached off the screen is passed over. Reduce Motion: no shake, KING! still for the second. The haptic is FEEL.md's King down. The Vision Pro plays its throws in 3D and has no moment.

## Sliced throws

A throw is not computed whole in the frame that releases it (engine feature `slices`; kubb-engine docs/SESSION.md "Sliced throws" and docs/CLIENTS.md "1.7.0: sliced throws"): the engine runs it in slices of `Engine.sliceBudgetMs` (4 ms, a quarter of a 60 Hz frame; the one number to change), and the picture plays from the release while the tail is worked out (`Flight.swift`, `PitchSession.flight`). Slicing changes when the work is done, never what is computed: the recording, the need, the snapshot and the hash are the whole call's (`SliceTests`, and `SliceGoldenTests`, which plays the golden corpus with every throw sliced one physics step a slice and at random budgets, hash for hash). An engine without `slices` (a carried 1.4 or 1.0) computes every throw whole; `PitchSession.slicing` turns it off for a test that compares the two.

- **The release** (`frame` with `slice`, the person's and the computer's alike) comes back at once with its action and dial, and no recording. The board begins the playback from a pending recording; each frame `advance {budgetMs}` runs the next slice before `showAt`, whose `items` and camera are drawn (the recording has no poses yet); the shown time moves by the frame at the throw's pace but never past the engine's `computed`, so it holds (`held`) rather than run ahead, and `pending` keeps the last picture. Reduce Motion holds the first frame's end camera as before.
- **The complete answer** is the release's own (recording, need, aim, camera, dial): the playback takes the recording from the shown time on (a knock or a burst whose moment has already been shown starts then), and only then is the action committed (the trail, the save, the pitch), since `snapshot` and `hash` are refused in flight. A baton to go shows nothing in flight, as before, and is committed once complete.
- **SKIP of the computer's turn** (`cpuPlay` with `slice`) is computed the same way; the pitch stands where it is until the whole turn is made. So is the computer's turn a RESIGN against the computer plays out before the engine takes it (`resignOn`, `Flight.Job.resign`): nothing of it is watched or heard, and the winner card comes once it is made.
- **In flight** nothing else is sent to the engine that it would refuse: no aim, no second release, no `setControl` (OnlinePitch waits), no snapshot. SKIP finishes the throw first (`finishFlight`, the engine's `finish`), then skips its playback; RESIGN, a new practice, a new or restored match and moving to another engine finish it first too, so its action is kept. The app finishes it when the scene leaves `.active` (`GameModel.finishFlights`), before anything is saved.
- **The cost** with engine 1.7.0's faithful pieces, on an Apple-silicon Mac, optimized (`swift test -c release`, and the iPhone 17 simulator's Release build, which runs on the same Mac; a phone is slower), the longest frame whole and sliced at the app's 4 ms: a baton into a group of five kubbs (`SliceTests.aBatonIntoAGroup`, the web's advantage position with a fifth kubb moved in) 38.8 ms whole and 5.6 ms sliced on macOS, 40.2 and 6.8 ms on the simulator, the longest slice 4.4 ms; a solo match against the computer (`aSlicedMatchIsTheWholeOne`, a 1 ms budget so every throw is surely in flight) 22.8 and 4.9 ms on macOS, 33.5 and 6.1 ms on the simulator. Whole, a release reached 77 ms, SKIP's `cpuPlay` 142 ms and a rebuild of a 16-action match 209 ms (`WholeCostTests`, `KUBB_WHOLE_COST=1`), which is why each of those is sliced. A single physics step cannot be split, so a slice can run past its budget by up to one step (the islands' substeps of a struck pile are the dearest).

## Portrait framing

When height exceeds 1.05 times width, the scale is `1.3 × width / 400`. The far baseline sits at 41% of screen height (`PitchProjection.anchorAt`, the web's layout.js anchorAt; the owner, 2026-11-22: "I wonder if our camera view should be a touch lower so the kubbs we are aiming at are a little lower on the screen"): its frame y in each throw's aim camera (`PitchProjection.farFrame`, held to 40 to 180, 96 without one) is taken at the throw's adopt (`PitchScene.farFrameY`) and kept through its flight, so it is 41% from the baseline, from a Kid match's line and from a stance up to the advantage line alike. Before, frame y 112 sat at 33%, which put the far baseline at 31% from the baseline. The king now stands at about 64% and the near baseline below the screen; the clock, the tray and the near field kubbs keep their places and nothing aimed at goes under the clock (a close field kubb's ring is above its outer reach). The band under the header holds the minimap and the verdict (`WideLayout.verdictBand`), which stops 8 pt above the target (docs/MATCH.md). The projected target gets 40 reference pixels of horizontal room; the pan is bounded by the cropped reference frame. The current pan applies immediately and survives release. The same fit projects the wood, target circle, burst anchors and plan, and casts touch points back onto the pitch. Human placement uses the web's separate still framing at 42% height, with 1.8× magnification for raising and 1× for punishment. These are host presentation transforms on the same cameras. The raise camera (`RaiseCamera`, the web's scenes.js numbers) stands twice as far back as it first did (the owner, 2026-11-22: "When raising kubbs the camera view is too close. We need to see about twice as much to know how to raise them."): 2.3 m back across the kubb's length and 2.1 m up (1.15 and 1.05 before), looking at a point 0.24 m toward it (0.12), f 520, so the angle down is the same and twice the ground shows each way round the kubb (`RaiseFramingTests.theRaiseShowsTwiceAsMuch`: within 5% on every screen), its neighbours, the lines near it and often the king. The kubb is drawn half as big, about 44 pt long on the 16e upright; its touch target (the outline and the 24 pt press margin round it) stays at least 44 pt across every way and the ends' numbers keep their 17 pt circles, apart and on the screen, in a crowded raise of seven and beside the sideline too. From engine 1.4.0 a raise by hand has one held camera of the engine's instead (`need.camera`, kind "raise", fitted to `SideView.box` in the letterbox fit, `PitchScene.heldRaise`), never moving from kubb to kubb, as on the web. In 1.4.0 it stood at (0, -2.2, 3.4) and kept the whole near baseline and the king, f about 250, which drew a kubb about 3 to 20 pt long (the owner of build 284, 2026-11-27: "This POV doesn't work for raising the Kubbs"). From 1.4.1 it stands over the lying group from the raiser's side, 1.9 m up and 1.6 m back from the group's near edge, and keeps only the lying kubbs and their ends with at least half a metre of ground round them: a kubb is drawn about 40 to 70 pt long on a phone. On a short wide screen the box stops over the measured bar (`SideView.box(floor:)`, `overBar`: the clearance and a drag's room), and the engine fits the camera again when the bar's height changes (`PitchSession.stillFloor`). A press on a number's own circle is that end's; then a press on the drawn kubb is its nearer end; then the nearest number within reach. Its press margin (24 pt) makes the target, the numbers are pushed at least 38.5 pt apart along it (`RaiseTouch.apart`) and a tap takes the nearest number; the other lying kubbs carry a dashed outline (`PracticeHUD.pickOutline`) and a tap on one picks it. A number that would cover another lying kubb moves, with its partner, square to the kubb (up the screen first) until both clear it by 25 pt (`RaiseTouch.clear`), so the next kubb stays in sight and their order along the kubb stays; a press on a number is that end's, never a pick. On a wide phone a drag needs only past half its 90 pt travel to stand the kubb, which `StillBarTests` hold above the bar. The watched raises (`RaiseShow`, `StoodShow`) and a 1.0 match keep `RaiseCamera`. The view from the player's side (`setView`, docs/MATCH.md) uses the same box for the other side's throws (kind "end", or from engine 1.13.2 the TV camera's kind "watch"). The punishment scene is unchanged: it already shows the whole half a punishment kubb may go on. The centred far base kubb on fresh grass measures **15.84 pt** on the 390 pt iPhone 16e and **17.87 pt** on the 440 pt iPhone 17 Pro Max, toe to top before the ink outline (the scale did not change with the lower placement).

The dark stripe next to the former flight dial is the airborne baton's hard ground shadow. The renderer projects its shadow by (+0.55z, −0.30z) onto the ground. At tick 22 of the engine 0.5.0 practice throw, its centre in the original 390 × 844 framing is (317.44, 684.96) pt. A raster regression removes only the baton and measures the changed foreground pixels around that projection. The shadow stays, the dial and plan controls disappear during flight, and the pitch extends to the bottom.

## The match screen upright (the 3.1 look)

The web's 3.1 look (web #473 and #484; layout.js `layoutFor` with `barParts` and `linearBox`, hud.js, look-parts.jsx, game.css), number for number. `MatchLook.tall` (KubbRenderer) gives the frames and `MatchLookTests` hold them to the web's; the app places its views on them.

- **The score strip** (`ScoreStrip`, the web's GScore board) is 10 pt under the safe top, 12 in: one paper plate (64 tall, at most 312 wide, 3 pt ink line, radius 10, a 3 pt hard shadow) with your face (40, a 3 pt marigold ring), your name (Londrina 17) and your kubbs standing as pips (10 pt squares, radius 2, 7 wide when more than five; white where a kubb is down), "vs", the other side's (violet), then MENU round beside it (48, three bars), and under them the status pill: the scene's ink, radius 14, Londrina 15 in its paper (a light pill at Night and in Neon, as the web's `.strip-pill`), the thrower's name and the turn's line ("Mighty Maple · TURN 1 · BATON 1 OF 2"). Your side is always at the left; a side of several is "Us" or "Them". VoiceOver reads the counts as numbers, then the pill, then Menu. Practice shows your face and "Practice" alone, its pill "Practice · BATONS · 5 BASE KUBBS" (KUBBS while drilling), and the corner row under it at the left (BATONS | KUBBS, RESET; "Practice" under "On its side: the rail"). At a match's end the strip stays without its pill, MENU live above the end card; on its side the strip stands beside the minimap ("On its side: the rail", below).
- **The steps** (`ThrowSteps`): 1 THROW, 2 POWER, 3 RELEASE, chips 30 tall and 6 apart, 8 pt under the pill at the left, at most 150 wide and short of the minimap; the one now marigold, the ones done ticked. Shown for the older throw alone (`PitchSession.showsSteps`: the 4.x hand's own marks say the steps, as on the web, and VoiceOver hears each from the THROW button and as it comes), while this player aims, nothing flies, and no verdict or slider is up. While they show, the words under the pill (the throw to go's, the wind, the king's warning) stand under them, not beside them (`WideLayout.verdictBand(_:under:)`, the web's 3.2.2).
- **The minimap** stays under the pill's right end (`WideLayout.uprightMinimap`), in practice too.
- **The throw tray** is the bottom 80 pt over the safe bottom, with no ground of its own: the pitch runs to the screen's edge and each control carries its own plate (`SceneSkin.lookPlate`, ink #16130f at 0.82 by day, the scene's paper at 0.85 at Night and in Neon, black in Black & White; words in `lookPlateInk`; at Night and in Neon the hint gets a 2 pt `lookHintEdge`). It is not shown over a raise or punishment, a hand-off or the end. In it, centred in its top 72: ARC and TILT (or SPIN) as two closed plates of 58 x 48, 8 apart, 12 in from the left (paper outline 2 pt, radius 8; the word Inter bold 11, the value Londrina 19, the slide's arrows in paper); the hint, which is the THROW button (44 tall, radius 22, paper, marigold for POWER and RELEASE, Londrina 18, WATCH while watching), from the plates to the emote button; the emote button (56, round paper) at the right, dimmed during the swing. An open plate grows up from its own place to under the strip, ARC 86 wide and TILT or SPIN 200, moved in to stay 12 pt inside the screen (`TrayFrames.row`, the web's plateRow and keepOn). A press on the tray's empty ground does nothing (`lookBand`). SKIP and the bot's speed stand 12 pt over the tray. Meter side Left mirrors it all (`MatchLook.Tall.mirror`); the iPhone keeps the bar at the right, so it is for the layout's tests only.
- **The bar's home** is the web's linearBox: 0.2 of the width (64 to 96), 0.47 of the height (at least 390 where there is the room, at most 450), from 9.8 under the minimap to 7 over the band, its body's outer edge in line with the minimap's.

## On its side: the rail (the 3.1 look)

A screen on its side or an iPad wide (`WideLayout.isWide`) takes the web's 3.1 rail (web #484; layout.js `railParts`, `railFit`, `headerBox`, `minimapBox`, `plateRow`, `skipPlace`, `verdictBox`; hud.js `placeCaption`). `MatchLook.wide` (KubbRenderer) gives the frames and `MatchLookWideTests` hold them to numbers the web's own layout.js gives for the same screens.

- **The rail** is a column with no ground of its own (the controls on their plates, as in the tray) down the meter's edge (always the right on the iPhone and iPad; `MatchLook.wide` mirrors it for a left side, kept for the tests): 236 wide on a phone (min side under 520), 280 on a wider screen, padded 12 (18). In it: the steps as a row at the top (`ThrowSteps(row:)`, where the screen is at least 480 tall), the bar's home over the plates, the hint (the THROW button, 44 tall, Londrina 19) over ARC and TILT (or SPIN) closed plates in a row (48 tall on a phone, 52 wide), the emote button (56) at the foot. A press on the rail's empty ground does nothing.
- **The world** is framed in the room beside the rail (`PitchSession.railRoom`, `PitchProjection(room:)`, the web's railFit): the 400 × 240 frame fitted whole into the width left of the rail and centred in it. The watcher's wide view and the scenery keep the whole screen.
- **The minimap** is at the pitch's top left, the score strip beside it (under it where the room is narrower than 372, `stripW`), MENU in the strip. The distance words stand right-aligned 14 pt in from the pitch's right edge, 24 over its foot.
- **An open plate** grows from its place toward the pitch beside the rail (`TrayFrames.beside`), never wider than the room the rail leaves. A held slider's or STAND's caption stands beside the open plate, toward the pitch, its top level with the plate's but never over the strip and its turn pill where they are above it (on the 16e on its side the open ARC plate's top was level with the pill), 160 to 330 wide (beside the rail where none is open).
- **SKIP** and the bot's speed stand in the pitch's top right corner beside the rail, under the strip where it reaches there (`Wide.skip`). **The captions and the verdict** are centred on the pitch beside the strip (`Wide.verdict`), at the pitch's foot on a phone, the verdict as a row (flag beside its words) where the room is 300 wide.
- **Practice** shows the same rail, strip ("Practice") and minimap, its MENU in the strip, and the corner row (`CornerRow`, the web's practice tray): BATONS and KUBBS joined, the one practice throws pressed (ink, paper words), then RESET, small buttons (Londrina 17, 44 tall), 232 by 46 (`cornerW`, `cornerH`). On its side it stands at the pitch's top right, 12 short of the rail, the strip keeping short of it; where that leaves the strip under its least (a phone on its side) it goes under the strip at the strip's left (`Wide.corner`, `cornerUnder`, the web's cornerRow). Upright it stands under the strip at the left, the verdict and the steps under it (`MatchLook.tall`'s `cornerFoot`). KUBBS calls the engine's `setDrill`, BATONS turns it off, RESET calls `reset` (`PitchSession.practiceDrill`, `practiceReset`): each is an op in a report's trail and takes the verdict away, and a press while a throw plays skips the throw, then is made (the web's practiceDo). The pill says the pressed word: "Practice · KUBBS".

The paragraphs under "A phone on its side" and "An iPad" below describe the header rail and tray column before 3.1 (`WideLayout.plan`, `rail`, `caption`), which the tests still sweep; the raise and punishment bar, the meter's box, the camera and the cards there still hold.

## A phone on its side

Jamie, 2026-11-19: "Given we have a widescreen view for web, can we extend that to support iPhone rotated display?" Since app 1.10 there is no Meter or Meter side setting: the meter's box is always at the right (`MeterPlace`), the linear bar's where it has the room, else the clock's, and it is layout only (the throw's bar is summoned beside the finger, "The meter"). Where the paragraphs below speak of Meter side Left or of a meter chosen, they describe layouts the tests still sweep and their history. The app turns to landscape left and right as well as portrait (never upside down). A screen that is not tall (height at most 1.05 times width, the projection's rule) lays the match out as the web's wide screen, its numbers from `src/game/layout.js`, in `KubbRenderer/WideLayout.swift`. Every frame is in whole-screen points with the safe area (the sensor housing's inset on both sides, the home indicator's at the bottom):

- The header (the turn rail) is top left (62 tall, 10 in from the safe area; its width as the tray's paragraph below says, 300 before stage 3) with MENU, a word, inside its plate at the right end (the 1.0 design: "MENU never leaves it"; `WideLayout.menu` is its frame there). A slider's caption, the verdict and SLOW MOTION sit at the top between the header and the right, and online the corner kept for the emote button at the top right. With the linear meter at that corner's edge, what is there (the online corner with Meter side Right, the header with Left) moves inward, 10 pt off the meter's body and shadow, wherever it would otherwise meet the meter (`WideLayout.corner`, `rail`, `caption`, given the meter); on the 16e the header goes from 57 to 160.6 (Left). Online that corner (88 × 50, `WideLayout.cornerSize`) is at the top right, and the caption gives up 96 pt for it: at its narrowest, the SE beside a linear meter, the strip is 112.6 pt, so the verdict's flag (HELICOPTER) shrinks to fit rather than truncate. `WideLayoutTests` check the corner with the rest on every iPhone, both sides, both meters. The strip never goes under 112 pt (`WideLayout.captionMin`), and it stops 10 pt short of a linear meter's body and shadow where MENU does not move. Where the strip beside the corner cannot give 112 pt (Codex on PR #25: a 480 × 400 iPad window online left 0.4 pt beside the linear meter, and 102 pt beside the clock), the captions take a line of their own under the header row instead: 10 pt under the lower of the rail and MENU, the rail's height, across the safe width less the meter's box, the tray (all an open plate may take), the prompt tab and the coach line where they reach that height (`WideLayout.caption`, `captionHasItsOwnLine`). In that 480 × 400 window (10 pt insets) the line is 358.4 pt wide beside the linear meter and 460 beside the clock; a stacked minimap goes under it or is not drawn. The caption is the line the layout places the rest by; the stack under it (the wind or a held slider's words over the verdict: about 128 pt with a flag and a rest line, more with a larger text size) is framed to `WideLayout.captionRoom`, the caption's x and width from its top down to 6 pt above the first frame under it (the meter's box, the tray, the minimap, the tab, the coach line), never shorter than the caption's 62 pt, and clipped there (Codex on PR #25: in the 480 × 400 window the verdict reached under ARC). Where all of it does not fit, the stack gives way in order: with a slider held (or SLOW MOTION), the verdict's rest, then the verdict, and the slider's words stay, widened to the room if they still need it; otherwise the wind goes, then (in a room 300 pt or wider) the flag moves beside the words and the rest, then the rest goes, then the words where there is a flag. In that window the verdict shows as one row, the flag beside the words. On the phones the room is 106 to 213 pt. No iPhone needs the line; the meter is never swapped for the clock to make room. The nudge's flick is kept under the captions (under the practice header in practice), so the ghost fingertip never strokes over them (`LinearMeter.nudgePath`, `ceiling`). `WideLayoutTests` sweep iPad windows from 480 × 380 to 1400 × 1040 (by 20) and 480 to 620 × 360 to 480 (by 10), solo and online, both sides, both meters, three sets of insets: the rail, MENU, captions (at least 112 pt), the online corner, the meter, the tray, the minimap, the prompt tab and the coach line each inside the safe area and clear of one another, the nudge's whole sweep clear of them all, and the practice header clear of the meter, tab, coach line and nudge. Two allowances: in windows under about 600 pt wide the meter's half is too narrow for the fingertip to miss the tab's words, so the nudge may pass over the tab there; the nudge and the coach line are never shown together.
- The clock is low in the Meter side corner: S = min(0.28 W, 0.5 H, 380), a box 1.2 S tall, 14 in from the side, its foot 7 over the bottom safe area, the ring placed as the web's dialGeometry (radius 84.6 pt on the 16e, about the upright 16e's 86).
- The set-up tray (the 1.0 design, stage 3) is one column at the other edge, for the other hand (Jamie, 2026-11-19: "in landscape the tilt, arc, stand controls should be pushed to the left hand side of the screen so the user can control those with the left hand and the throw with the right hand"): ARC, TILT and STAND, three plates of 104 x 70 pt 8 apart (226 tall), 12 pt inside the safe area (the left with the meter right, the right with Meter side Left), its foot 10 pt above the meter box's foot (`WideLayout.plan`, the web's trayAt). An open plate grows up from its place, the column's foot staying put: ARC up to 300, TILT to 84 and STAND to 180, the last two also in toward the middle to 240 (short of the throwing line, the minimap and the meter), as far as the room under the header row (its foot + 8) leaves with the other two showing; where that is under 100 it covers them up to that line (`TrayFrames.open`). On the 16e (844 x 390, insets 47 and 20) the column is at 59, 127 with the meter right and 681, 127 with it left; ARC opens to 117 there, TILT to 240 x 84. The minimap (max(56, min(118, 0.085 W, 0.16 H)) wide, 1.65 of that tall) hangs 8 pt under the header's right end, which takes the web's width (0.4 W, at least min(300, 0.4 W), at most 400, short of the throwing line where it can): the header 337.6 wide on the 16e, the minimap at 332.2, 80, 62.4 x 103. Where the header has moved in beside a linear meter at the left and its right end stands over the throwing line, the minimap hangs under the header `planClear` (24 pt) short of the line instead, so it never covers the target in the pitch's middle (the 2026-11-22 review pictures: it covered the far middle kubb on the 16e and the Pro Max); on the narrowest phones (SE, the minis, 11 Pro) that place meets the meter's tab and it stays under the header's right end. On an iPad on its side and in big windows the minimap stands at the tray's edge instead (the owner, 2026-11-27, from an 11-inch iPad on its side: "The map of the pitch should be all the way to the left and under the other control. It is in the way in landscape on iPad."): at the edge away from the meter, its outer side in line with the tray column's, 8 pt (`mapGap`) under the header row (under the header where the header is over it, the captions' strip and the online corner where they are), above the tray (`WideLayout.edgeMap`). The tray's ceiling is then under the map, and the captions' strip stops 10 pt short of it where it is under the strip (the meter at the left). It takes that place only where the tray keeps its full plates on its own foot, ARC opens to its whole 300 with the other two showing, the strip keeps 112 pt beside it and it meets nothing: the 11-inch iPad Pro (1194 x 834) and the 13-inch, not the iPad mini on its side (744 tall: under the map ARC would have 400 of its 456 pt), nor any iPhone on its side or a short window, which keep the place under the header's right end exactly (`WideLayoutTests.theReviewPhonesMinimapsDoNotMove` pins the review phones' frames). With Meter side Left the map is at the right edge under the online corner and clear of it; the window's controls are in the top left corner, inside the safe area the layout already keeps. The web's layout.js is to follow. It never moves while a control is held. It is a picture, never a control: where it would meet the meter, the tray or the bottom it is not drawn. Before stage 3 the block (TILT over STAND beside ARC over SIDE VIEW, 206 x 212) stood 8 pt in, the minimap 12 pt on its inner side, and a window too narrow sent the block back beside the clock; that fallback went (the column is narrow enough). The clock does not move.
- The held slider's or STAND's caption stays in the top strip between the rail and MENU, grown from the block's side (leading with the block at the left, trailing at the right). The web puts it over the block; on a phone that would cover the far baseline's kubbs. The coach line stays over the clock. SKIP stays in the clock's corner.
- The raise and punishment panel is a bar along the bottom on a wide screen 460 pt high or less (the web's game.css `.panel`, `WideLayout.bar`): 12 pt inside the safe area at the sides and 8 above its bottom, at most 760 wide and centred. The kicker (RAISE 1 OF 2, PUNISHMENT KUBB 1 OF 1) is on its first row with a refused spot's or end's reason beside it in a red chip, so the reason never adds height; the words are under it and the buttons in one row at the right across both rows, 8 pt apart (AUTO and AUTO ALL; BY HAND and REST OF GAME; PLACE IT). The app measures the bar and gives its top to the scene (`PitchSession.stillFloor`): 53 pt with one line of words and 65.3 with two (raising by hand) on both phones, so its top is at y 309 or 296.7 on the 16e and 359 or 346.7 on the Pro Max, 726 and 760 pt wide. The scenes keep the projection's wide framing unless their lowest working point would come within 8 pt of the bar's top; then they move up by just the shortfall at the same scale (`WideLayout.stillLift`, the web's `stillFit`), so a third line from a larger text size still holds. The punishment scene's lowest point is its near baseline (frame y 164.0, level across the screen: y 266.5 on the 16e and 300.7 on the Pro Max); the raise scene's is the lying kubb's lowest corner, footprint or number with the 24 pt press margin round the kubb below it (with the raise camera twice as far back, 2026-11-22, it stands nearer the middle of the frame than before). Neither phone needs the lift. Taller screens keep the panel in the clock's corner, and upright is unchanged. `StillBarTests` check the bar in the safe area, the baseline, the kubb, both numbers and a whole drag on it against bars of one, two and three lines and a far taller one.
- The meter's box on a wide screen is the linear meter's at its edge with the whole safe height: 0.2 W wide (64 to 96 pt), 7 pt in from the side's safe edge, from 10 pt under the safe area's top (MENU's top, `WideLayout.edge`) to 7 pt over its bottom, at most 450 pt (`LinearMeter.layout`), where its track has at least 260 pt (`LinearMeter.Tune.wideMinTravel`; upright it is 320), else the clock's. Every iPhone on its side has that room (track 265.3 pt on the 375 pt tall phones with a home indicator, 331.3 on the 17 Pro Max).
- A linear meter on its side stands over the far baseline's outer kubb on its side (on the 13 mini at the right, the kubb's middle is at x 678, y 141, in the lane 9 pt short of the knob's channel and 34 pt above home; on the 17 Pro Max in the lane too). So on a wide screen a tap on the body aims, as a tap in the throw zone does, at the kubb behind it, and a drag on the body strokes from the press as a grab does; only the knob's channel grabs at once (step 2 of Touches).
- The camera is the thrower's view as ever, the 400 × 240 frame fitted whole, never a wide camera.

Where the web has the room and the phone does not, the phone differs, knowingly: the practice hint sits level with the ring's foot on the screen's inner side, not under the ring, and the coach's SLOW FLICK lead sits beside its line, not over it, which would reach MENU. Cards that are taller than the 390 pt screen (the options, the menus, a lobby) scroll from their titles, and say so (`MoreBelow` in Design.swift): the scroll indicator flashes as the card opens and, while rows are still below the cut, the last 36 pt (`TW.moreBelowFade`) fade into the paper, so a cut row reads as more to come. A card's go and leave buttons are its `CardScreen` button row, pinned under the scrolling rows, never a row of their own: Send feedback (SEND, CANCEL) and the share card (NOT NOW, then SHARE AND MAKE THE REEL, now GET THE LINK) lost theirs below the cut on a phone on its side until 2026-11-23. The raise and punishment bar's floor (`PitchSession.stillFloor`) is measured as the safe bottom plus the bar, so a turn that moves only the safe area moves it too. Turning the screen while a finger is down lets go cleanly: the dial or aim drag is cancelled with no throw, a held slider or STAND lets go where it was and the rest of that drag is ignored (`PitchSession.cancelHeld`), so nothing is stranded or mapped through the old layout.

## An iPad

Jamie: "Please take a moment to consider if now would be an okay time for us to build out an iPad version. We have our iPhone version, and I would definitely like to make one that is sized for iPad as well. I believe that our plate controls are well established and how the various landscape and portrait modes work. The idea of an iPad version would just be to give us a little bit bigger screen." So the app is universal and an iPad plays the same game on a bigger screen: no new controls, no split views. Since 4.0 its aim is drawn through the web's camera for a large screen (next).

- **The whole pitch while you aim** (`WholePitch.swift`, the web's `pitch-view.js`; the Mac too). The thrower's own aim and throw (an engine camera with no `kind`) are drawn from behind the thrower's baseline with the whole pitch in view, in every mode, fitted once in the room the rail and the system's bars leave, so the picture stays still. A phone keeps the close camera, and so does the Apple TV. The engine's `end`, `raise` and watching cameras are drawn as they come. ARC and TILT swing to the engine's side view and back in 0.4 s. It is drawing only: the engine is not told, and a throw is the same throw. Everything that reads a touch or places a thing on the pitch goes through `PitchSession.shownCamera`, never `camera` (`PitchViewTests`).
- **Orientations.** An iPad turns all four ways; an iPhone keeps portrait and landscape left and right. iPadOS 26 resizes every app's window (`UIRequiresFullScreen` is deprecated and ignored), so the app takes any window size and one scene (`UIApplicationSupportsMultipleScenes` false).
- **The same two rules.** A window taller than 1.05 times its width is laid out as the upright phone; any other is the web's wide arrangement above (`WideLayout`), both from the window's own size, never the device's. Upright the clock reaches its cap (radius 114) and the linear meter its 450 pt. On its side the clock is the web's S = min(0.28 W, 0.46 H, 380) (radius 137.7 pt on the iPad mini, 164.9 on the iPad Pro 13-inch) and the linear meter goes at its edge at 450 pt (track 378.3), standing on the bottom margin as before, so the rail and MENU keep their corners. The tray is at the far edge, mirrored for Meter side Left, in every window; ARC opens to its whole 300 pt on an iPad on its side; a window too short for the column under the header row brings its foot down toward the safe bottom, then shortens its plates (never under 48), as on the web. The raise and punishment bar is shown only in a wide window 460 pt high or less; taller windows keep the panel. Controls, plates and type keep their phone sizes; the pitch alone grows.
- **The minimap on its side** stands at the tray's edge, under the header row and above the column, where the tray keeps its whole room under it (the owner, 2026-11-27: "The map of the pitch should be all the way to the left and under the other control. It is in the way in landscape on iPad."): the 11-inch and the 13-inch iPad Pro full screen and big windows; the iPad mini on its side and smaller windows keep it under the header's right end, as a phone does ("A phone on its side" above). Upright it does not move.
- **A window's controls.** In a window smaller than the screen iPadOS 26 puts close, minimise and full screen at the top leading corner and gives an app built for it no safe area for them. The app reads the safe area adapted to the window's corners (`UIView.edgeInsets(for: .safeArea(cornerAdaptation: .vertical))`) and adds its extra at the top to the root view controller's safe area (`WindowControls.swift`), so the rail and the cards sit clear of them (safe top 10 to 53 pt in a 700 × 486 window). Full screen and every iPhone add nothing.
- **Cards.** They keep the web's widths and stay centred: the score sheet min(640, 100%) (the web's `.sheet`), the tall raise and punishment panel 520 (`.panel`), Send feedback 560 (`.report`), the rest 330 as before. A phone keeps its sheet and feedback at full width, as before. A card taller than the window scrolls from its title (`FitOrScroll`), and the score sheet's notation starts at the top left of its box, not in its middle.
- **Turning or resizing mid-gesture** lets go as on a phone (`BoardView.layoutSubviews`, `PitchSession.cancelHeld`).

`WideLayoutTests` check both review iPads full screen, upright and on their side, both meters and both sides, and sweep window sizes (480 to 1400 pt wide and 380 to 1040 high, three sets of insets) for frames inside the safe area, nothing overlapping and the linear meter's room; `StillBarTests` and `ControlsTests` hold the bar and the raise touch on the iPads.

### Wide windows: the web's desktop layouts (2.1.2)

A window at least 1100 × 600 pt (`WideColumns.on`, from the window's size, never the
device's: every iPad full screen on its side, the iPad mini too at 1133 × 744) lays out four
screens as the web's desktop does (the web's `WIDE_QUERY`, its 2.1.2 pull requests 362, 364,
366 and 367 and their "Against the board" notes). An upright iPad, Split View, Slide Over, a
smaller window and every phone (`WideColumnsTests.noPhoneSpreads`) keep the one column
exactly. `ScreenGeometry.columns` is the switch; `ColumnsCard` (Design.swift) is the one
two-column card: a title across the top, two columns each scrolling on its own with a 2 pt
hairline between them, and the buttons across the foot. Its widths are the web's grid tracks
(`WideColumns.Split`): a card up to 1120 pt, home up to 1180.

- **The home** (`HomeShell`, 3.1): a window as wide as the web's `WIDE_QUERY` (1100 by 600
  or more: an iPad on its side) has one bar at the top with the tabs in an ink pill and no
  game bar; a page is one paper panel under it. Pitches is one column, at most 640 pt wide,
  centred; its pages (the pitch card, a tag's page, Settings, Your games) push over the
  tabs in the same column, as the web's do.
- **The Backyard** (`BackyardLobby`, 3.0 polish): the head across the top, the two teams at
  the left, SIDES and This game's rows open at the right (the web's `.by-wide`), PLAY at the
  foot. CHANGE SCENE opens the same 3 by 3 picker as on a phone.
- **The lobby** (`LobbyCard`, 3.1, a host's or a player's lobby, never a watcher's or the
  welcome): the web's tablet sizes (its `min-width: 1100px` and `min-height: 600px`): the
  seats' box 760 pt wide with two seats to a row, the foot 420 and the centred cards 440,
  round buttons 52. No columns: the web's 3.1 lobby has none.

What the boards draw and the app does not, after the web: no third "you" column, no top-bar
HOW TO THROW or CHANGELOG, no head-to-head line, no hover preview, no keyboard 1 2 3. The
cards stand at the top edge (`WideLayout.edge`), as every card in the app, where the web
centres them.

Review hooks for them (simulator only): `MATCH_REVIEW=home|scenes|settings`,
`ONLINE_REVIEW=share` (the lobby), `ONLINE_REVIEW=games` (YOUR ONLINE GAMES), and
`REVIEW_ACCOUNT=<an invented name>` with `SOCIAL=accounts` for a signed-in account (Snow
king, an invented city; no api asked). `ONLINE_REVIEW=make` is the making card (3.0;
a guest's asks to sign in; with `REVIEW_ACCOUNT` and `SOCIAL=accounts,pitches` a lasting
pitch's), and `ONLINE_REVIEW=makenearby` the same with Open, nearby and a PIN typed.

## Scenes

A scene (`PitchScene.look`) is one of the engine's catalogue (core/scenes, engine 0.14; `SceneID.catalogue`, held to the vendored engine's `scenes()` by `SceneTests.theCatalogueIsTheEnginesOwn`): Park (`day`), Beach, Camping (`night`), Tournament, Court, Snow, Black & White (`bw`), Techno (`neon`) and Mars. The engine decides a match's surface and set through it (Beach sand, Snow snow and the Minnesota set, the Tournament the USA set, Court foam, Techno the grid, Mars regolith and the NASA set, Black & White grass alone: from engine 1.10.0 a scene, its surface and its set are one unit); the app draws what the view says. Five fixed snapshots cover Park, the practice surfaces and their camera views. `SceneRenderer.swift` draws Camping and Techno in the order of the web's `drawWorld` (sky, ground, lines, pieces, effects) with the web's numbers and colours, `SceneWorlds.swift` the daylight scenes and Black & White, and `SceneID.shown` turns any id it does not know into the day (`SceneID.drawn` lists the scenes drawn).

The scenery stands off the pitch (outside |x| 3.5 m, or past y 10.5 m) and is drawn before the pieces, so it never hides a piece or where a throw lands. Like the rough's texture and the light, it is fixed in the frame drawn, the thrower's: the sea is always ahead of whoever throws, as Camping's moon always is.

- **Beach**: a uniform loose-sand pitch on pale dry sand (engine 1.10.0: no footprints, craters or packed patches, the water ignored by the physics), its lines a navy rope (5.2:1 on the sand; white on sand is 1.4:1), the sea from 14.5 m (6.5 m past the far baseline) with a wet strip, a scalloped foam edge that rolls a little and pale swell lines, a summer sky with flat clouds, umbrellas, towels and a ball off the sides. Sand puffs where a piece comes down hard.
- **Minnesota**: packed snow on drifted snow, blue lines (4.9:1), snowy pines and bare birches round the clearing and drifts at its edge, an overcast winter sky, snow falling over the picture (none under Reduce Motion). The Minnesota set. Snow sprays where a piece comes down hard.
- **Tournament**: the engine's mown grass, 8% deeper than the park's since 1.13.8 (its white lines at 3:1 or better on its stripes) in four-metre mowing squares, small numbered cards at the pitch corners, tents, and neighbouring matches. The player's pitch is 1. Each neighbour keeps its engine ID plus one, on a low card outside the same corner as the view turns. `Painter.neighbours` draws the lines, stakes and pieces from each neighbour's data (`NeighbourPitch`), live from engine 0.15.1 ("The Tournament's neighbours" below), and the four fixed pitches at x ±8 and ±16 under Reduce Motion or until the live field answers. The USA set. No championship's name or logo.
- **Black & White**: the Playdate's look (throwingwood-playdate's render/world.lua), on grass alone from engine 1.10.0 (the drawing still knows sand and snow): white sky and pitch, the rough's 8 × 8 pattern by surface (grass dashes, sand stipple, snow sprinkle) under the far edge but the pitch's footprint, its phase on the far baseline's middle, lines two Playdate pixels wide (`projection.k` is a Playdate pixel), and the day's pieces made 1-bit by the painter (`Painter.mono`: every paint pure black or white by lightness, a faint one left out), with no team bands and no antialiasing. `SceneLooksTests.blackAndWhiteIsOneBit` checks every pixel on all three surfaces. Its skin (`SceneSkin.mono`) is black and white: go inverted, Team A white with black type, Team B black with white type; the dimming behind a card is a checker (`SkinDim`), never grey.
- **Techno's grid** (engine 0.14's `grid` surface, the web's NEON grid): near-black and glossy under the horizon with a sheen 22% of the height deep where it meets the haze, a faint grid a metre apart (0.55 of the other surfaces' grid), the pitch a pane a shade lighter, cyan lines, and a mirror of what stands on it (each piece turned over the ground, drawn at 0.26, no shadow, no spin).

- **Night**: a sky graded from 0x02040b to 0x16264a, a milky band, 5,200 steady and twinkling stars, a full moon with its halo, a moonlit clearing on the pitch in seven tones, the lines' glow and pieces lit from the moon with a glow round each. A low fire beside Team A’s left sideline warms the clearing with a fixed, baked wash. The fire is decoration (Jamie, 2026-12-04): it casts no shadows and its light never moves (`campfireLight`); only the flame sways (`campfire(time:)`), held steady under Reduce Motion. A throw leaves stardust behind the thrown piece (`SceneEffects`, the web's Stage.fx).
- **Neon**: black, a grid of light on the ground, a horizon band, pieces edged in light with coloured bands, a ribbon behind the thrown piece and sparks on a hit.
- **The skin**: `SceneSkin` holds the web's NIGHT.skin and NEON.skin for the plates, cards, sliders, STAND, both meters, the bursts and the HUD's plaques; the app reads it through `SkinStore`. `SceneSkinTests` checks every pair of words and ground at 7:1 or better. The day is the 1.0 system's tokens (AGENTS.md "The 1.0 design"); its meters, bursts and STAND keep the app's colours from before scenes.
- **Ground impacts** (`Impacts.swift`, the web's impacts.js): the session asks for them once per Lua state (`setImpacts`), and each recording's `timeline.impacts` lists where pieces met the ground hard. Techno rings: a circle on the ground growing from 0.06 m to 0.22 + 0.17 × speed m (at most 0.95) over 0.75 s of the throw's clock (slow motion included), in the piece's side's light (the king his own, the baton white), with a bloom of 7 and 3.5 pt, none nearer the camera than 2.2 m; each ring of a tenth of the strength or more taps lightly (`PitchHaptic.impact`), but where the baton's own landing already does. Beach and Minnesota puff a small cartoon cloud (three discs of sand or snow with the ink line, swelling, rising 0.12 m and shrinking away over 0.55 s, never over 11 pt across) where a piece comes down faster than 1.4 m/s.
- **Reduce Motion**: no stardust trail and no ribbon, fewer and shorter puffs, no hit flash, rings that hold 45% of their size and fade where they struck, puffs that only shrink, no falling snow.
- **The Kid line** (a Kid match, engine 0.15's `aim.kidY`; since 2.1 only a 2.0 host's Kid pitch on engine 1.13): short dots across the pitch (0.05 m on, 0.09 off, the web's), never drawn over the advantage line itself, with a traffic cone 0.3 m tall just off each sideline (x ±2.85: orange with a white band, Black & White's white with a black band, Techno's lit), in every scene and on the minimap (dots). The thrower stands on it, so the aim's own view is past it; the side view, the wide view, the minimap and STAND show it.
- **A spin the frames cannot show** (`Spin.swift`, the web's spinAmount and drawSpin; a close drive, engine 0.16, does not turn and is never drawn as one): each shown frame measures each piece's turn since the frame before, split into the twist about its long axis and the swing. Past 30 degrees a frame of twist (fully at 50; a square section repeats every quarter turn, so an eighth a frame reads backwards; a baton's twist never shows) or 60 of swing (fully at 100: end over end a half turn repeats), a kubb keeps its current solid silhouette and four intermediate rotations soften its faces inside that outline. Batons and kings retain the four intermediate poses along their motion, each at 0.42 at full blur, with their own pose at 0.45. Each translucent sample composites only within the projected piece’s bounds. SPIN at its most launches a kubb at about 69 rad/s, 66 degrees a frame at 60 Hz: a full spin; at 120 Hz the turn a frame halves to 33 degrees, a touch of blur; slow motion shows none. Black & White draws the poses solid. The physics is never touched (`SpinTests`).
- **Glows** are the web's glow.js: one round sprite per colour, drawn once and stamped (`Glow.swift`). The geometry, colours and effect counts follow the web's code; the stars' exact pixels and the antialiasing are Core Graphics' own.

**Making it fast enough** (written when Core Graphics drew the app's pitch; it still draws with `TW_CG=1`). Core Graphics on iOS rasterizes on the CPU, after `draw(_:)` returns (`CABackingStoreUpdate` on the main thread), so the app's FrameTiming "update+draw" does not include it; the display callback's spacing does. Two things keep it fast: instead of CG shading a linear gradient pixel by pixel, the night sky and the neon's horizon band are filled as runs of whole device rows of one 8-bit colour (`rowGradient`); and instead of thousands of tiny antialiased squares, the steady stars are whole device pixels of about their own area, filled without antialiasing in one call. The picture is the same to the eye.

`PITCH_SCENE_TIMING=1 swift test -c release -Xswiftc -enable-testing --package-path ThrowingWoodKit --filter sceneDrawTiming` draws a practice throw at 3× (1170 × 2532) in each scene and prints the draw's p50, p95 and max. On the Mac (2026-11-20, ms, a busy machine):

| Scene | Before | After |
| --- | ---: | ---: |
| Day | 2.9 / 4.0 / 7 | 2.9 / 4.4 / 5.8 |
| Night | 38 / 48 / 52 | 16.5 / 25 / 39 |
| Neon | 13.2 / 25 / 30 | 11 / 20 / 24 |

On the iPhone 17 simulator (iOS 26.2, Debug, about 60 Hz, `PITCH_REVIEW=timing`) a throw had 154 display callbacks 16.67 ms apart at the median in the day, 128 to 141 at 17.2 to 17.8 ms in the night (p95 23 to 33; 79 to 85 at 29 to 33 ms before), and 143 to 145 at 16.67 ms in the neon (p95 about 32). What the night still spends is its look: the milky band's 28 big glows (about 4.5 ms, up to 9 looking up), the moon's halo (1 to 4), the clearing's seven tones (about 5) and the lines' glow (about 2.7). Each could be thinned (fewer or smaller glows, a smaller halo, fewer tones, a lower-resolution sky); none has been. A physical phone's numbers are still to measure.

The review tools take `--scene` with any scene's id (a fixture shown in a scene takes its ground and set, as a match started in it would), and the solo tool's `--only` adds `ring` (with `--scene neon`: a throw played until a ring is part way grown) and `spin` (the practice pitch drilling a kubb at SPIN's most, frozen while it spins). The Kit's `SCENE_LOOKS_OUT=<dir>` writes each scene's thrower, side and wide views from `SceneLooksTests`, `KidTests` and `SpinTests`. Earlier: `--scene night` or `neon` (solo: `REVIEW_SCENE` picks the options' Scene; online: the host picks it in the lobby) and name the pictures `<phone>-<scene>[-landscape]-<shot>.png`, e.g. [night, aim](review/iphone-16e-night-aim.png), [night on its side](review/iphone-17-pro-max-night-landscape-flight.png), [neon, the winner](review/iphone-17-pro-max-neon-winner.png), [neon on an iPad](review/ipad-pro-13-neon-aim.png), [the night lobby as host](review/online/iphone-16e-night-host.png) and [the options' Scene row](review/iphone-16e-options.png).

### Sampled pitches and fixed fixtures

On an engine advertising `ground`, the native renderer reads the pitch's height and material grid through `Engine.pitchGround()`, once a match: from engine 1.10.0 the pitch does not change during a match (no wear, craters, footprints, `groundRevision` or `groundDelta`; kubb-engine docs/CLIENTS.md "1.10.0"). The engine bridge clears its cache on a new match or practice, a practice-surface change, restore, rebuild or replay load, and the next read fetches it again. The engine publishes heights in millimetres, ordered along x then y in Team A’s frame. Ground paint, shadows, raise previews and touch picking use bilinear interpolation with the edge held constant. The light and dark patches follow contours of the published hardness, thickness and slopes. Recorded wood supplies its own absolute height. Both the engine's six stake items and the fallback stakes carry their centre height above the local ground. A seated player's Team B view turns (x, y) to (−x, 8 − y). The observer's world view and the close raise camera follow the existing neighbour-frame rule.

Tournament alone has mowing stripes on its grass and neighbouring pitches. Park, Camping, Beach and Snow use the ground's natural texture; every pitch is exactly flat from engine 1.11.0 (heights and slopes all 0), the patches of harder and softer ground and thicker and thinner turf alone varying it. Court keeps its two halves and boundary markings.

A watched automatic raise or punishment ends at the engine's `setup.settled` seat and absolute centre height, `restZ`. That piece stays at the same height during later placements. Older engines give only the seat and the renderer computes the height above the plane.

Court's floor is a foam mat (engine 1.10.0, surface `foam`, shown as Foam; it replaced the hard `acrylic`): a soft 25 mm EVA mat drawn matte in the court's two colours, a half each, laid in 1 m tiles whose seams show a shade darker, with no sheen (`Painter.courtPaint`). Court draws the two halves, six stake items and all four board boxes, including boards crossing the camera's near plane. Mars draws the five seeded rock boxes in depth order with the wood, along with the NASA-painted set, a distant rim and the rover outside the pitch. Its sun and shadows turn with the field. The rover points both lenses at the thrown piece from its current displayed pose, or at the midpoint of the two opening batons. It faces the centre of the pitch between throws and under Reduce Motion. Each recorded impact lifts dust that falls back to the terrain in Martian gravity. Reduce Motion holds it at the point of contact. The fixtures follow the engine’s collision boxes, and the six ordinary stake items remain in its piece list. The existing pinned engine continues to supply its original scenes and plane.

`PitchGroundTests` uses the engine’s local development JSON at commit `181ca99`, pointer tune, match seed 77, `togo=false`. The Court and Mars fixtures take the items, surface, set and camera from `new({mode:"match", scene, seed:77, first, togo:false})` with `first="A"` and `"B"`, and the pitch from `ground({step:0.5})`. Live rendering requests the default 0.25 m spacing. Run the focused simulator tests from `ThrowingWoodKit` with `xcodebuild test -scheme ThrowingWoodKit-Package -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.2' -parallel-testing-enabled NO -only-testing:KubbRendererTests/PitchGroundTests CODE_SIGNING_ALLOWED=NO`. The result bundle contains a picture of each pitch from each side.

Each recording plays over the match's one pitch, including on the Home screen. The Beach
fixture is a sand pitch from match seed 77 on an engine before 1.10 (its fine `detail`
grids are ignored). `PitchGroundTests` check both player frames and every interior
mesh edge, `SceneTests.beachSeed77RenderedFromBothEnds` writes both pictures when
`PITCH_RENDER_OUT` points to an existing directory on macOS, and `BeachMatchTests` checks
that a throw leaves the ground as it was through a cold save, a replay and an online
restore. Run its opt-in six-throw frame-cost measurement with the following command.

```sh
BEACH_FRAME_TIMING=1 swift test -c release -Xswiftc -enable-testing \
  --package-path ThrowingWoodKit --filter BeachMatchTests/beachFrameTiming
```

## The Tournament's neighbours

From engine 0.15.1 the pitches round the player's play computer-against-computer matches of their own, as scenery (kubb-engine docs/SESSION.md "Neighbours", docs/CLIENTS.md "0.15.1 on top", docs/notes/tournament.md). `TournamentNeighbours` (Neighbours.swift) runs them on an engine of their own, `Engine.neighbours()`: a second Lua state from the same bundle with the host's clock `__kubbClock` (monotonic milliseconds, `CLOCK_UPTIME_RAW`, a C function of the Swift target, so CLua and CMusl and their flags are untouched) set before the boot chunk, and no `useTune` or `setClient`. It never shares a state with the player's engine, and every call on it is made on a serial queue of its own, never the player's engine's and never waited on by the main thread.

- **When.** `GameModel.syncNeighbours` (on every screen change, the app's phase, a Reduce Motion change, and each frame) asks `TournamentNeighbours.want`: only a match, practice or watched match in the Tournament scene, on the screen or paused under its menu, sheet, how to throw, a throw report or settings from inside it. It opens with the match's seed (its snapshot's `opts.seed`, `PitchSession.neighbourSeed`; a practice has a seed of its session's), `scene: "tournament"` and the grid in every layout, upright, on its side and in the watcher's wide view (the owner: "a grid of pitches that are all live"; the engine's `row` for a phone held sideways leaves every neighbour outside this thrower's camera, so the app never asks for it). Leaving (home, the options card, a sealed match) or a new seed closes it; coming back reopens it with the same seed, so the same tournament starts again. The app in the background (the phone locked, another app) does not: the board's frames stop, and with them the neighbours' clock, so on return they go on from where they were, as the web's do in a hidden tab (the owner, 2026-12-04: the phone may lock during a match). The Court opens its own row of two the same way ("The other six scenes' scenery"); another scene never opens it, and under Reduce Motion the second engine is never made.
- **Each frame.** The board's display link moves the match clock on (it stops while the board does: a menu over the match pauses the neighbours) and asks for `advance({ now, budgetMs: 2 })` unless the one before is still running; answers are taken in at the next frame. A failed call leaves the neighbours standing as they were and the match untouched. The match's own hash is unchanged with the neighbours running (`NeighbourTests.thePlayersMatchIsUntouched`).
- **The model.** `NeighbourField` keeps each pitch's items, replaced by a beat that carries them, and plays a `throw`'s recording through the session's own `Playback`: `NeighbourRecording.recording(items:)` makes a `Recording` of the pitch's current items (the thrown piece, not among them, added at its first pose), no timeline (so no sound or haptics), and at its end the last poses are the new items, which equal the engine's `view` to the millimetre (`NeighbourTests.theFieldOpensPlaysAThrowAndCloses`).
- **Drawing.** Each pitch at its `offset`, the whole field turned half round about (0, 4) while the board draws in Team B's frame (`PitchScene.frameSide`, from one function, `PitchSession.viewFrame(of:)`, at every adopt: the need's side for an aim, a throw, a raise or a punishment kubb (the defender's, whose poses the engine gives in its frame), and for a finished match, live, resumed, reopened or adopted from a pitch, the frame the engine holds the match in, its snapshot's `side`; a practice is Team A's; a throw's recording plays in its thrower's until the next adopt; the watcher's wide view is the world frame and unturned, but for a raise or punishment scene, which keeps its close camera on the need's poses in the defender's frame for a watcher too: the engine's wide view re-frames items and playback, never a need; `NeighbourFrameTests`), its pieces at a far pitch's detail (no shadows), the USA set, the six stakes and its numbered corner card. No people (2026-11-22; before, up to three a team walked, threw and cheered) and no names. A pitch wholly off the screen is left out, and the board draws again for the neighbours only when something on the screen changes (`needsDraw`); while only the neighbours move it asks for 30 frames a second (`BoardView.calmRate`).
- **Kept calm** (`Calm`, Neighbours.swift; the web's neighbours.js numbers). With no one to hold it, a thrown piece is drawn only once it is 0.3 m from where it left (`Calm.airborne`; the web draws it from its release pose), so it never hangs at an empty hand; the kubbs a `raise` beat stands up rise from where they lay over 0.6 s each, eased, 0.15 s apart, and on a `setup` beat (a fresh pitch set out) every kubb and the king rise from lying where they stand over 0.5 s, 0.07 s apart; batons gathered on a walk just go. Nothing else moves between throws. The tents stand beyond the live grid's far row. Upright, the far baseline sits at 41% and the pitch ahead shows beyond the targets.
- **Heard** (`NeighbourSounds`): a knock where a kubb goes over, louder for the king, a softer, lower one where a thrown piece lands, quiet and far, panned, three at once at most, never round the player's own knock; docs/FEEL.md "The other pitches".
- **What the thrower sees.** The thrower's camera frames the player's own pitch, so in the aim the field shows at the edges: upright and on its side, the pitch straight ahead in play (its baseline along the top of a phone on its side; the corner pitches and the tents stay outside the aim's frame there, so nothing beside looms over the targets); during a throw the flight camera brings in more, and the watcher's wide view shows the most (the grid there too: the pitches ahead and behind at the ends of the frame, those beside along its far side).
- **Cost** (simulator, iOS 26.2, which renders at 60 Hz; release build, 600-frame windows): the field adds 0.8 to 1.0 ms a frame to the drawing upright (16e 0.82 to 0.90 mean, p95 1.01; 17 Pro Max 0.97 to 1.04, p95 1.21; a debug build 1.2 to 1.8), 0.7 to 0.9 on its side with the grid (16e 0.70 to 0.74, p95 0.96; 17 Pro Max 0.79 to 0.86, p95 1.04), and 1.75 to 1.9 on the iPad Pro 13-inch upright (p95 2.35 to 2.7, the largest canvas, where the simulator's own frame is about 6 ms); `advance` takes 0.09 to 0.11 ms on average on its queue (p99 1.9, the budget), with no frame left out. At 120 Hz that is about 0.1 to 0.12 s of drawing a second while the field moves on the screen, at the calm 30 Hz about 0.03. `MATCH_REVIEW=neighbourstiming` prints these (`NeighbourTiming`, FrameTiming.swift).
- Review pictures (and for the watched raise and the verdict: `--only raisetip` with `SIMCTL_CHILD_RAISE_AT=<s>`, an automatic raise frozen that far in, and `--only verdictaim`, the verdict still up over the next aim): `--scene tournament --only neighbours,neighbourswide,neighboursflight` (a neighbour's throw half way and in view in the thrower's view, the watcher's wide view, and the player's own flight); `NeighbourLooksTests` keeps pictures under `SCENE_LOOKS_OUT` and prints the drawing's cost.

## Park, Techno and Camping's scenery

The web's fuller scenes (its web 1.36.0, src/render/park.js, arena.js and woods.js; the
owner, 2026-12-04: "Park is too empty. Techno really needs more scenery to go with the
look."), number for number in `FullerScenes.swift`, their variety from `woodHash` (the
web's `hash`; `sceneryHash` truncates a fraction as JavaScript does):

- **Park** (the day): a summer sky over the horizon with seven flat clouds drifting 0.35
  degrees a second, a kite, a few birds every 46 s; a tree line of round-canopy trees 65 to
  140 m off (drawn in four fills, `oaks`), four big shade trees nearer, and outside the
  sidelines two benches, a bin, a lamp post, a picnic blanket with a cooler and an open kubb
  box, and a worn path across the far left corner. No people.
- **Techno**: a wireframe ridge on a ring 260 m out (before the floor), a wall of light
  0.42 m high round the floor, red along Team A's half and blue along Team B's (turned with
  `neighboursTurned`), a pylon of light at each corner, light trails on the far grid; all
  light is two strokes added (`plusLighter`), no shadow blur.
- **Camping**: three rows of pine silhouettes past the clearing's rim on a dark floor, the
  nearest row lit warm on the fire's side within 8 m of it; a pine taller than 200 frame
  units on the screen is left out, so a low camera by the rim sees the wood, not a trunk.

Scenery nearer the camera than the pitch's middle is left out (`middleDepth`; the wall
only within 3 m), so the TV director's low angles and the flight camera never look
through it. Reduce Motion holds the clouds, kite and pylons still and drops the birds
and trails. It is drawn only where `PitchRenderer.draw` is asked for it (`scenery: true`:
the board, the options backdrop, the scene tiles, home, the iPad and Apple TV displays);
with it off the day is the bare picture the snapshot tests and the app icons pin.
`FullerScenesTests` holds the tables to the web's and draws each with and without.

## The other six scenes' scenery

The web's 1.40.0 (court.js, tournament.js, beach.js, minnesota.js, mars.js and mono.js;
the owner, 2026-12-04: "do them all. I love the idea of court having a pitch on either
side… both live just like in tournament… it has the feel of an indoor Kubb court then."),
number for number in `MoreScenery.swift`, with the same rules as Park's: drawn only with
`scenery: true`, left out nearer than the pitch's middle, outside the player's field.

- **Court**: the hall is the web's wider one (walls at x ±15.5, y -11 to 19, with pillars,
  roof trusses and strip lights; drawn either way). With the scenery, a court either side
  at x ±8, each with its mat, halves, boxes, lines and boards (0.3 m, the faces toward the
  camera; the boards between the camera and a court are drawn after its pieces), a low net
  1.1 m tall between courts (the one on the camera's own side left out), benches with kit
  bags and a bottle along the side walls and club banners on both end walls. The courts
  play live in a match, the engine's row of two (`TournamentNeighbours.want` opens
  `{"scene":"court","layout":"row","count":2}`, engine 1.13.3: each plays inside its own
  boards); still stand-ins (`Court.neighbours`, the web's `standardPieces`) under Reduce
  Motion, on the TV and wherever the field is not open. The pieces are drawn with the
  court's own light, not the web's flat far-piece wood.
- **Tournament**: three more canopies in club colours outside the grid and a line of ten
  club flags 30 m out past the far row, waving.
- **Beach**: a lifeguard's chair past the far left corner, a sandcastle by the right
  sideline, four gulls wheeling over the water. Drawn from the coast's own end, as the sea.
- **Snow**: a warming hut with chimney smoke and an ice-fishing house far off, a red sled
  by the right sideline; the far row of trees 3 m farther back (y 17 to 26; the bare
  picture, the Minnesota app icon, keeps the old row).
- **Mars**: a small pale Earth low over Team B's end, a lander and a habitat dome far out
  on the plain and a dust devil walking along the horizon, all turned with the pitch as
  the mesas are.
- **Black & White**: low hills on a ring 110 m out, dithered 50% under a black ridge line,
  and seven clouds as an ink line round white. Still, 1-bit.

The flags, gulls, smoke and dust devil move (`PitchRenderer.sceneryMoves`) and hold still
under Reduce Motion. The umbrellas, towels and trees round the pitch are the older port's,
not yet the web's positions. `MoreSceneryTests` holds the tables to the web's
`tests/fixtures/scenery.json` (copied to the test fixtures) and draws each with and
without; `NeighbourTests.theCourtsNeighboursPlayLive` opens the Court's row.

## Home: the tabs and Pick a pitch

On a cold start at Home, `Opening.swift` draws Park behind the animated Throwing Wood
logo while the real list loads. The two kubbs trade a look and the king gives them the
side-eye. At 2.65 seconds the entire cover fades in place over 300 ms. Tap anywhere
to skip. A restored game, a link into play, Reduce Motion and VoiceOver bypass it.
Returning to Home or resuming the app never plays it again.

The web and Apple apps share the same one-play 1200 × 600 PNG (87 frames). The kit
plays it through `EmoteAnimation`. Only the camera moves over the separate display
scene. The game and the pitch thumbnails are independent of the animation.

From 3.1 the home is the web's tabs (`HomeShell.swift`, the words and rules in KubbPitch
`HomeTabs.swift`; the web's src/ui/look/shell.jsx, bars.jsx and page.jsx, docs/CLIENT.md
"The tabs"):

- **The top bar** (`TopBar`): the logo (the opening's last frame, 100 by 50), your chips
  on wood (open the Locker) or SIGN IN signed out, and a round gear (Settings, every player).
- **The game bar** at the foot on a phone and an iPad upright (`GameBar`): ink with round
  top corners, the tabs Pitches, Locker, PLAY, Badges and You signed in (Badges with its
  switch, the Locker with badges, the chips shown and emotes or the preview), Pitches and
  PLAY signed out. PLAY is the King's 76 pt medallion standing out of the bar; the chosen
  tab is a wood plate. You carries your face and name. With a game mode picked, Pitches is
  **Games** (`ModeGamesTab`, the kit's `ModeGames.swift`): the mode's games to finish, their
  count on the tab, the finished ones (REPLAY for those kept on this device) and the turn
  notices.
- **PLAY** (`PlayTab`), the first tab: the Park at rest (`ParkStill`, the opening's camera
  at 2.94 s, lifted by a quarter of the height on a phone), the hello in a bubble ("Hej!
  Want a game?", "Back for more, <name>?"), the Backyard card (the bot's face, the line,
  CHANGE, PLAY, the day's chip line or "Sign in to earn chips and badges") and three tiles,
  Play a friend (NEW PITCH's action), Practice and Watch bots (`WatchBots.swift`, the kit's
  `BotsMatch.swift`: North against South, the next match by itself after 20 s). Wide: the hello as a pop title at the top left, the card
  at the bottom left, the tiles with their lines at the bottom right.
- **A mode's shared pitch between games** (the kit's `ModeLobby.swift`, the web's
  `src/modes/lobby.js`): Play a friend makes the pitch at once and shows the two places,
  the innings its host picks, SHARE THE LINK, GAMES, PLAY SOMETHING ELSE and HOME. A
  friend's or a watcher's link opens the same page. `ModeLobbyState` says every word of it.
- **Pages** (`TabPage`): the title as a pop title on the sky with the paper under it and
  only the paper scrolling; wide, one panel. Pitches is Pick a pitch below; Locker, Badges
  and You show the emotes' page, the badges board's list and your profile until their own
  pages come. `push(.profile)` and `push(.emotes)` choose the tab while it shows.

Pick a pitch is the Pitches tab (`PickAPitch.swift`; the web's
src/ui/pick-pitch.js and docs/MULTIPLAYER.md "Pick a pitch and the Backyard", the 3.0
polish's Pitches and Filters boards). It is the list on the paper, with no match behind it.
No bot match plays behind it on the iPhone and iPad (`HomeMatch` is the Apple TV's
attract match), and there is no card of PLAY A BOT, PLAY ONLINE and PRACTICE (Practice is
at the foot).

- **The head** (3.1): the page's title "Pitches" with NEW PITCH beside it on the sky; the
  gear and Sign in are the top bar's and the profile is the You tab. On the paper, the
  one field ("Name, code or #tag"); the magnifier shows only while the field is 200 pt
  wide or more.
- **Under it**: the App Store's newer version (`HomeUpdateLine`), then the file's
  announcement (`HomeAnnouncementLine`), as quiet lines, as on PLAY (`HomeNotices`: above the
  shown mode's card, or under the hello on a wide screen). Then the field's row, the filter
  chips, the 3x3 scene tiles under By scene, and a 3 pt ink rule.
- **The rows** (`PitchListRow`): the scene's picture (86 by 50, framed in ink), the name
  (Londrina 22, one line, or the tag as a mono chip), and the line under it (Inter 14:
  the scene, the lock and PIN, then why the row is here). On the right is JOIN, WATCH or
  a chevron, as underlined display words. The Backyard row is first under All with
  nothing searched, with PLAY. At an accessibility text size the picture goes over the
  words (`PickRowLayout`), so a name never breaks inside a word. Gold hairlines run
  between the rows. SHOW 20 MORE or the count line comes last.
- **The foot**: YOUR GAMES, PRACTICE, PITCH DISPLAY on an iPad, and the version at the
  right; where they do not fit on one line, the version goes under them.
- **Pages** are NavigationStack pushes (`PickHome`, `HomePage`, `GameModel.homePath`): the
  pitch card, a tag's page, Your profile, Settings and Your games, each on the list's
  paper with the system's back. Sheets are only for short pickers and confirms.
- **Review pictures** (simulator): `PICK_REVIEW=list|empty` answers the list with the
  Pitches board's invented pitches in place of the api (`PickReview`).

## The app icon

The owner's direction (2026-11-22): "I want the icon to be a zoomed in profile of a Kubb King and where you just see the top 1/3rd of the king with the crown framed in the icon. Then we make alternative icons with every scene and its king image as well." Built, and approved by him on 2026-11-22 (docs/DISTRIBUTION.md).

- **Drawn by the game.** `AppIconArt` (KubbRenderer) stands the renderer's own king (`Wood.swift`, the same faces, crown cuts, band, line and ink) upright on the pitch's middle and draws it with `PitchRenderer.draw` in the icon's scene, so its ground, sky, light and the king's paint are that scene's. Nothing is drawn by hand for the icon.
- **The crop.** The camera stands 0.53 m off, level with the crown's notches (0.26 m up, 0.4 cm above), turned 30 degrees so the king's shaded side shows beside his face: the profile. A long lens (f 1200) keeps it flat. The frame holds the crown, his band and the line under it, about the king's top 0.13 m of 0.30, with the crown's tips about a quarter of the way down against the sky and the horizon behind the notches. His diamond is just out of frame.
- **The line.** The icon is laid out at 128 pt and scaled to its pixels, so the renderer's 3.4 pt ink outline is 27 px of a 1024 icon and still a line at 40 and 60 px on the home screen.
- **Park** (`day`) is the primary, `AppIcon`, in the single-size 1024 format with its `appearances`: **dark** is the same picture taken to dusk (a navy wash at 80% over the world) with the king drawn again over it as bright as by day, and **tinted** is the dark look in greys (a grey PNG, the king the brightest thing, on a dark ground) for iOS to tint. The other eight scenes are alternates, each king on its scene's own ground in its scene's kubb set (the catalogue's): **Beach** (`AppIcon-Beach`), **Camping** (`AppIcon-Camping`, the glowing king, the stars), **Techno** (`AppIcon-Techno`, the king edged in light over the grid), **Snow** (`AppIcon-Minnesota`, preserving the selected winter icon across an upgrade), **Tournament** (`AppIcon-Tournament`, the USA colours on mown grass), **Court** (`AppIcon-Court`, in the indoor hall), **Mars** (`AppIcon-Mars`, the NASA set on regolith) and **Black & White** (`AppIcon-BlackWhite`, one bit). Every PNG is opaque, with no corners cut: iOS masks it.
- **A scene's icon is one line** in `AppIconArt.icons` (its scene id and icon set name) once the scene is drawn and named (`SceneID.drawn`, `SceneID.entry`), then `scripts/make-app-icons.sh`. Only scenes this build draws have one; `AppIconTests` checks the table against the scenes and against the catalogue, and that the committed PNGs are what the generator draws today.
- **Making them.** `scripts/make-app-icons.sh` (Xcode only) runs the package's `make-app-icons` tool, which rewrites each table entry's icon set in `ThrowingWood/Assets.xcassets`. Run it after a change to the king or to any ground or scenery visible behind it. Inspect the changed PNGs before committing them.
- **In the build.** The target sets `ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS`, so every icon set in the catalogue goes in as an alternate (`CFBundleAlternateIcons`) with no list to keep. Settings' App icon row (`AppIconSettings`) asks for one with `setAlternateIconName` (nil for Park). iOS answers "try again" while its notice of the last change is still up, and sometimes changes the icon all the same, so the row asks again a few times and trusts the icon iOS then reports; only if iOS kept another does the tile go back, with "This device kept the icon it had."
- **Review pictures.** On the simulator `REVIEW_APP_ICON=<scene id>` chooses that icon once Settings is up, `REVIEW_CARD_FOOT` opens a card's scrolling rows at their foot, and the solo tool's `matchsettings` shot opens Settings from a match's menu in its scene (`--scene`). A simulator takes one icon change per boot when nobody dismisses iOS's notice.

## The watcher's wide view

A board that watches a match (`PitchSession.watching`: an observer, or a member with
no side) asks the engine for its wide view, `setWide {box}`, in the box the web's
layout.js wideBox gives (`WatchView.box`: the 400 x 240 frame fitted whole, less the
HUD's top, 132 pt upright or 70 on its side, and a 16 pt margin, inside the safe
area), and draws everything in the world frame through the plain letterbox
(`PitchProjection(letterbox:)`). Where the smallest base kubb would be under 2 pt
(`observeMinPx`) it keeps the thrower's view. No minimap and no meter in it. Players
keep the thrower's view; a raise or punishment scene keeps its own close look.

A watcher picks the view (`GameModel.watchWide`, kept on the device as the web's
"watchView"; `WatchBots.swift`): WIDE VIEW or THROWER'S VIEW on the pitch, MENU's View and
the V key. It is the same for the bots and for a match on a pitch.

The free camera (`FreeCamera.swift`, the web's freecam.js) starts at the engine's
wide camera, untouched, and orbits a point on the pitch: yaw, pitch 4 to 86 degrees,
2.5 to 24 m out, the eye at least 0.35 m up, the point within x -4..4 and y -2.5..10.5.
The lens (f, cx, cy) never changes. `FreeCam.lookAt` is core/camera.lua's lookAt,
the same arithmetic (`FreeCameraTests` pins it against the engine's Lua bit for bit).
One finger turns (0.006 rad a point) and raises or lowers (0.004); two fingers
pinch, twist and slide the ground. RESET VIEW, low on the left once the view has
moved, eases back over 0.45 s (at once with Reduce Motion). "Drag to look around.
Pinch to zoom." shows until the first move or 8 s. Nothing is stored. Scenes draw
through it.

## Review pictures

Each image is a real iOS 26.2 simulator capture of a Release build of the app with a synthetic match (the fixtures in `ThrowingWoodKit/Tests/KubbRendererTests/Fixtures/solo/`, or practice the app starts itself), the status bar at 9:41 with a full battery. The five original 640 × 384 landscape renderer PNGs remain byte-identical. Names: `<device>[-<scene>][-ax3][-landscape]-<shot>.png`, the devices `iphone-16e`, `iphone-17-pro-max`, `ipad-mini` and `ipad-pro-13`.

### Retaking the review set

`tools/review-set.sh <group>` retakes one group from the Release simulator build under `build/dd` (the command is in its header) and copies the PNGs into `docs/review`, so git shows what changed; look at them before committing. One group a command:

| Group | What it takes |
| --- | --- |
| `phones` | Every solo shot below on both phones, upright (`tools/solo-snapshots.py`) |
| `phones-side` | The shots on their side: the 16e turned right, the Pro Max left |
| `ipads`, `ipads-side` | The same on the iPad mini and the iPad Pro 13-inch, upright and turned left |
| `scenes` | In each scene but the day and the Tournament (Beach, Camping, Techno, Minnesota, Black & White): Play the computer with its tile chosen, the practice menu, hand-off, aim, ARC and STAND open, flight, verdict, the computer's turn, match menu, Settings from it, winner, score sheet and the coach; Techno also its ring (`<phone>-<scene>-<shot>.png`) |
| `scenes-side` | Hand-off, aim, ARC open, flight, verdict, menu and winner in each scene, on their side |
| `scenes-ipad` | Aim, flight and winner in each scene on both iPads |
| `ax3` | The cards at the largest accessibility text size (AX3XL) on the 16e: Play the computer, Settings, the App icon row, the practice menu, hand-off, match menu, winner and score sheet (`iphone-16e-ax3-<shot>.png`) |
| `meters` | The practice pitch's meters (`tools/meter-snapshots.py --review-names`), the phones upright and on their side |
| `share` | The share card's states (`tools/share-snapshots.py`) into `docs/review/share` |
| `raises` | The raise and punishment shots on every device, upright and on their side |
| `tournament` | The Tournament: the scene's shots and its live neighbours (`neighbours`, `neighbourswide`, `neighboursflight`), upright, on its side and on the iPads |
| `drive` | Engine 0.16's drive (`--drive`: ARC at a drive, its flight, verdict and coach, the meters at a drive, the computer's raise watched) on both phones, a few on the 16e on its side and the iPads; kept out of the repo, in `build/review-private` |
| `extras` | The verdict still up over the next aim (`verdictaim`) and a watched automatic raise part way (`raisetip`), upright and on their side; kept out of the repo |

An engine release that changes the aim or the throw needs `phones`, `phones-side`, `ipads`, `ipads-side`, the three scene groups, `raises`, `tournament`, `drive` and `tools/store-snapshots.sh`; a layout change, the groups whose screens it touches. `tools/solo-snapshots.py` without `--capture-only` still checks the phones against the committed set tile by tile (mean RGB error under 4/255); a picture the app changed on purpose fails it until it is retaken.

The online and observer pictures (`docs/review/online`, `docs/review/observer`) are not in any group: the rooms harness that made them went with the rooms server on 2026-11-21 (AGENTS.md "The pitch and the online screen"), so they are the last it made and show the older design (typed name fields, level rows, the old plate block) until a harness on the pitch server's `wrangler dev` retakes them.

### The solo screens

The release set (app 1.0.0 on engine 1.0.0, the build submitted to the App Store; retaken 2026-11-22; the phones upright retaken 2026-12-11 on 3.0.0 with the 3.0 polish: Pick a pitch is the home shot). SIDE VIEW, the old plan block, the level rows and the typed-name fields are gone from the app, and their pictures with them; the side view is ARC open.

| Screen | Small iPhone | Large iPhone |
| --- | --- | --- |
| Home | [16e](review/iphone-16e-home.png) | [17 Pro Max](review/iphone-17-pro-max-home.png) |
| Play the computer: the scene tiles | [16e](review/iphone-16e-options.png) | [17 Pro Max](review/iphone-17-pro-max-options.png) |
| Settings | [16e](review/iphone-16e-settings.png) | [17 Pro Max](review/iphone-17-pro-max-settings.png) |
| Settings, the App icon row | [16e](review/iphone-16e-appicon.png) | [17 Pro Max](review/iphone-17-pro-max-appicon.png) |
| Practice menu | [16e](review/iphone-16e-practicemenu.png) | [17 Pro Max](review/iphone-17-pro-max-practicemenu.png) |
| Hand-off | [16e](review/iphone-16e-handoff.png) | [17 Pro Max](review/iphone-17-pro-max-handoff.png) |
| Aim | [16e](review/iphone-16e-aim.png) | [17 Pro Max](review/iphone-17-pro-max-aim.png) |
| ARC open (the side view) | [16e](review/iphone-16e-arc.png) | [17 Pro Max](review/iphone-17-pro-max-arc.png) |
| TILT open | [16e](review/iphone-16e-tilt.png) | [17 Pro Max](review/iphone-17-pro-max-tilt.png) |
| STAND open | [16e](review/iphone-16e-stand.png) | [17 Pro Max](review/iphone-17-pro-max-stand.png) |
| Linear, right, aim | [16e](review/iphone-16e-linear-right-aim.png) | [17 Pro Max](review/iphone-17-pro-max-linear-right-aim.png) |
| Linear, right, ARC open | [16e](review/iphone-16e-linear-right-arc.png) | [17 Pro Max](review/iphone-17-pro-max-linear-right-arc.png) |
| Linear, right, TILT open | [16e](review/iphone-16e-linear-right-tilt.png) | [17 Pro Max](review/iphone-17-pro-max-linear-right-tilt.png) |
| Linear, right, STAND open | [16e](review/iphone-16e-linear-right-stand.png) | [17 Pro Max](review/iphone-17-pro-max-linear-right-stand.png) |
| Linear, left, aim | [16e](review/iphone-16e-linear-left-aim.png) | [17 Pro Max](review/iphone-17-pro-max-linear-left-aim.png) |
| Linear, left, ARC open | [16e](review/iphone-16e-linear-left-arc.png) | [17 Pro Max](review/iphone-17-pro-max-linear-left-arc.png) |
| Linear, left, TILT open | [16e](review/iphone-16e-linear-left-tilt.png) | [17 Pro Max](review/iphone-17-pro-max-linear-left-tilt.png) |
| Nudge, clock, in a match | [16e](review/iphone-16e-clock-nudge.png) | [17 Pro Max](review/iphone-17-pro-max-clock-nudge.png) |
| Nudge, linear right, in a match | [16e](review/iphone-16e-linear-right-nudge.png) | [17 Pro Max](review/iphone-17-pro-max-linear-right-nudge.png) |
| Nudge, linear left, in a match | [16e](review/iphone-16e-linear-left-nudge.png) | [17 Pro Max](review/iphone-17-pro-max-linear-left-nudge.png) |
| Coach, clock, learning | [16e](review/iphone-16e-coach.png) | [17 Pro Max](review/iphone-17-pro-max-coach.png) |
| Coach, clock, after a SLOW flick | [16e](review/iphone-16e-coach-slow.png) | [17 Pro Max](review/iphone-17-pro-max-coach-slow.png) |
| Coach, linear right | [16e](review/iphone-16e-linear-right-coach.png) | [17 Pro Max](review/iphone-17-pro-max-linear-right-coach.png) |
| Coach, linear left | [16e](review/iphone-16e-linear-left-coach.png) | [17 Pro Max](review/iphone-17-pro-max-linear-left-coach.png) |
| Coach, linear right, after a SLOW flick | [16e](review/iphone-16e-linear-right-coach-slow.png) | [17 Pro Max](review/iphone-17-pro-max-linear-right-coach-slow.png) |
| Flight | [16e](review/iphone-16e-flight.png) | [17 Pro Max](review/iphone-17-pro-max-flight.png) |
| Verdict | [16e](review/iphone-16e-verdict.png) | [17 Pro Max](review/iphone-17-pro-max-verdict.png) |
| Computer's turn (WATCH) | [16e](review/iphone-16e-computer.png) | [17 Pro Max](review/iphone-17-pro-max-computer.png) |
| Menu | [16e](review/iphone-16e-menu.png) | [17 Pro Max](review/iphone-17-pro-max-menu.png) |
| Settings from the match menu | [16e](review/iphone-16e-matchsettings.png) | [17 Pro Max](review/iphone-17-pro-max-matchsettings.png) |
| Winner | [16e](review/iphone-16e-winner.png) | [17 Pro Max](review/iphone-17-pro-max-winner.png) |
| Score sheet | [16e](review/iphone-16e-sheet.png) | [17 Pro Max](review/iphone-17-pro-max-sheet.png) |
| Spin (practice, SPIN at its most) | [16e](review/iphone-16e-spin.png) | [17 Pro Max](review/iphone-17-pro-max-spin.png) |
| Raise | [16e](review/iphone-16e-raise.png) | [17 Pro Max](review/iphone-17-pro-max-raise.png) |
| Raise, two to go | [16e](review/iphone-16e-raisemany.png) | [17 Pro Max](review/iphone-17-pro-max-raisemany.png) |
| Raising automatically | [16e](review/iphone-16e-raiseauto.png) | [17 Pro Max](review/iphone-17-pro-max-raiseauto.png) |
| AUTO ALL | [16e](review/iphone-16e-raiserest.png) | [17 Pro Max](review/iphone-17-pro-max-raiserest.png) |
| Raise, kubb dragged past half way | [16e](review/iphone-16e-raisedrag.png) | [17 Pro Max](review/iphone-17-pro-max-raisedrag.png) |
| Raise, refused end tapped | [16e](review/iphone-16e-raiserefused.png) | [17 Pro Max](review/iphone-17-pro-max-raiserefused.png) |
| Punishment | [16e](review/iphone-16e-punish.png) | [17 Pro Max](review/iphone-17-pro-max-punish.png) |

On its side the 16e is turned right and the Pro Max left, so both ways are covered.

| On its side | Small iPhone | Large iPhone |
| --- | --- | --- |
| Home | [16e](review/iphone-16e-landscape-home.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-home.png) |
| Play the computer | [16e](review/iphone-16e-landscape-options.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-options.png) |
| Settings | [16e](review/iphone-16e-landscape-settings.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-settings.png) |
| Practice menu | [16e](review/iphone-16e-landscape-practicemenu.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-practicemenu.png) |
| Hand-off | [16e](review/iphone-16e-landscape-handoff.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-handoff.png) |
| Aim, clock right | [16e](review/iphone-16e-landscape-aim.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-aim.png) |
| Aim, linear left | [16e](review/iphone-16e-landscape-linear-left-aim.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-linear-left-aim.png) |
| Aim, linear right | [16e](review/iphone-16e-landscape-linear-right-aim.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-linear-right-aim.png) |
| ARC open | [16e](review/iphone-16e-landscape-arc.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-arc.png) |
| TILT open | [16e](review/iphone-16e-landscape-tilt.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-tilt.png) |
| STAND open | [16e](review/iphone-16e-landscape-stand.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-stand.png) |
| TILT open, linear left | [16e](review/iphone-16e-landscape-linear-left-tilt.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-linear-left-tilt.png) |
| STAND open, clock left | [16e](review/iphone-16e-landscape-clock-left-stand.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-clock-left-stand.png) |
| Nudge, in a match | [16e](review/iphone-16e-landscape-clock-nudge.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-clock-nudge.png) |
| Nudge, linear left | [16e](review/iphone-16e-landscape-linear-left-nudge.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-linear-left-nudge.png) |
| Coach, learning | [16e](review/iphone-16e-landscape-coach.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-coach.png) |
| Coach, after a SLOW flick | [16e](review/iphone-16e-landscape-coach-slow.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-coach-slow.png) |
| Coach, linear left | [16e](review/iphone-16e-landscape-linear-left-coach.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-linear-left-coach.png) |
| Flight | [16e](review/iphone-16e-landscape-flight.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-flight.png) |
| Verdict | [16e](review/iphone-16e-landscape-verdict.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-verdict.png) |
| Computer's turn | [16e](review/iphone-16e-landscape-computer.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-computer.png) |
| Menu | [16e](review/iphone-16e-landscape-menu.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-menu.png) |
| Winner | [16e](review/iphone-16e-landscape-winner.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-winner.png) |
| Score sheet | [16e](review/iphone-16e-landscape-sheet.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-sheet.png) |
| Spin | [16e](review/iphone-16e-landscape-spin.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-spin.png) |
| Practice, clock right | [16e](review/iphone-16e-landscape-practice.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-practice.png) |
| Practice, linear left | [16e](review/iphone-16e-landscape-practice-left.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-practice-left.png) |
| Practice, the coach | [16e](review/iphone-16e-landscape-clock-coach-wind.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-clock-coach-wind.png) |
| Practice, a press beside the ring | [16e](review/iphone-16e-landscape-clock-beside.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-clock-beside.png) |
| Raise | [16e](review/iphone-16e-landscape-raise.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-raise.png) |
| Raise, two to go (AUTO ALL) | [16e](review/iphone-16e-landscape-raisemany.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-raisemany.png) |
| Raise, kubb dragged past half way | [16e](review/iphone-16e-landscape-raisedrag.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-raisedrag.png) |
| Raise, refused end tapped | [16e](review/iphone-16e-landscape-raiserefused.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-raiserefused.png) |
| Raising automatically | [16e](review/iphone-16e-landscape-raiseauto.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-raiseauto.png) |
| AUTO ALL | [16e](review/iphone-16e-landscape-raiserest.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-raiserest.png) |
| Punishment | [16e](review/iphone-16e-landscape-punish.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-punish.png) |
| Punishment, a refused spot's reason | [16e](review/iphone-16e-landscape-punishwhy.png) | [17 Pro Max](review/iphone-17-pro-max-landscape-punishwhy.png) |

The Tournament's own pictures (`iphone-16e-tournament-*`, `-neighbours`, `-neighbourswide`, `-neighboursflight`) follow the scenes' names; the raise and punishment pictures show the raise camera pulled back and, for AUTO, the first kubb of the watched raise.

### Scenes

| Scene | Options | Aim | ARC open | Flight | Winner | On its side | iPad |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Beach | [16e](review/iphone-16e-beach-options.png) | [16e](review/iphone-16e-beach-aim.png) | [Pro Max](review/iphone-17-pro-max-beach-arc.png) | [16e](review/iphone-16e-beach-flight.png) | [Pro Max](review/iphone-17-pro-max-beach-winner.png) | [16e](review/iphone-16e-beach-landscape-aim.png), [Pro Max](review/iphone-17-pro-max-beach-landscape-flight.png) | [mini](review/ipad-mini-beach-aim.png), [Pro](review/ipad-pro-13-beach-flight.png) |
| Camping | [16e](review/iphone-16e-night-options.png) | [16e](review/iphone-16e-night-aim.png) | [Pro Max](review/iphone-17-pro-max-night-arc.png) | [16e](review/iphone-16e-night-flight.png) | [Pro Max](review/iphone-17-pro-max-night-winner.png) | [16e](review/iphone-16e-night-landscape-aim.png), [Pro Max](review/iphone-17-pro-max-night-landscape-flight.png) | [mini](review/ipad-mini-night-aim.png), [Pro](review/ipad-pro-13-night-flight.png) |
| Techno | [16e](review/iphone-16e-neon-options.png) | [16e](review/iphone-16e-neon-aim.png) | [Pro Max](review/iphone-17-pro-max-neon-arc.png) | [16e](review/iphone-16e-neon-flight.png) | [Pro Max](review/iphone-17-pro-max-neon-winner.png) | [16e](review/iphone-16e-neon-landscape-aim.png), [Pro Max](review/iphone-17-pro-max-neon-landscape-flight.png) | [mini](review/ipad-mini-neon-aim.png), [Pro](review/ipad-pro-13-neon-flight.png) |
| Snow | [16e](review/iphone-16e-snow-options.png) | [16e](review/iphone-16e-snow-aim.png) | [Pro Max](review/iphone-17-pro-max-snow-arc.png) | [16e](review/iphone-16e-snow-flight.png) | [Pro Max](review/iphone-17-pro-max-snow-winner.png) | [16e](review/iphone-16e-snow-landscape-aim.png), [Pro Max](review/iphone-17-pro-max-snow-landscape-flight.png) | [mini](review/ipad-mini-snow-aim.png), [Pro](review/ipad-pro-13-snow-flight.png) |
| Black & White | [16e](review/iphone-16e-bw-options.png) | [16e](review/iphone-16e-bw-aim.png) | [Pro Max](review/iphone-17-pro-max-bw-arc.png) | [16e](review/iphone-16e-bw-flight.png) | [Pro Max](review/iphone-17-pro-max-bw-winner.png) | [16e](review/iphone-16e-bw-landscape-aim.png), [Pro Max](review/iphone-17-pro-max-bw-landscape-flight.png) | [mini](review/ipad-mini-bw-aim.png), [Pro](review/ipad-pro-13-bw-flight.png) |

Techno's ring: [16e](review/iphone-16e-neon-ring.png), [17 Pro Max](review/iphone-17-pro-max-neon-ring.png). Each scene's practice menu, Settings from the match and score sheet follow the same names (`iphone-16e-snow-practicemenu.png`).

### The largest text size

| AX3XL, 16e | |
| --- | --- |
| Play the computer | [16e](review/iphone-16e-ax3-options.png) |
| Settings | [top](review/iphone-16e-ax3-settings.png), [the App icon row](review/iphone-16e-ax3-appicon.png) |
| Practice menu | [16e](review/iphone-16e-ax3-practicemenu.png) |
| Hand-off | [16e](review/iphone-16e-ax3-handoff.png) |
| Menu | [16e](review/iphone-16e-ax3-menu.png) |
| Winner | [16e](review/iphone-16e-ax3-winner.png) |
| Score sheet | [16e](review/iphone-16e-ax3-sheet.png) |

### iPads

The iPads are the iPad mini (A17 Pro) and the iPad Pro 13-inch (M5) under iOS 26.2, full screen, named `ipad-mini-*` and `ipad-pro-13-*`, upright and on their side (turned left; an iPad turns as a device, `tools/review_turn.py`). Every solo shot above has its iPad pictures; a selection:

| iPad | mini | mini on its side | Pro 13-inch | Pro 13-inch on its side |
| --- | --- | --- | --- | --- |
| Home | [mini](review/ipad-mini-home.png) | [turned](review/ipad-mini-landscape-home.png) | [Pro](review/ipad-pro-13-home.png) | [turned](review/ipad-pro-13-landscape-home.png) |
| Play the computer | [mini](review/ipad-mini-options.png) | [turned](review/ipad-mini-landscape-options.png) | [Pro](review/ipad-pro-13-options.png) | [turned](review/ipad-pro-13-landscape-options.png) |
| Practice menu | [mini](review/ipad-mini-practicemenu.png) | [turned](review/ipad-mini-landscape-practicemenu.png) | [Pro](review/ipad-pro-13-practicemenu.png) | [turned](review/ipad-pro-13-landscape-practicemenu.png) |
| Aim, clock right | [mini](review/ipad-mini-aim.png) | [turned](review/ipad-mini-landscape-aim.png) | [Pro](review/ipad-pro-13-aim.png) | [turned](review/ipad-pro-13-landscape-aim.png) |
| Linear, left, aim | [mini](review/ipad-mini-linear-left-aim.png) | [turned](review/ipad-mini-landscape-linear-left-aim.png) | [Pro](review/ipad-pro-13-linear-left-aim.png) | [turned](review/ipad-pro-13-landscape-linear-left-aim.png) |
| STAND open | [mini](review/ipad-mini-stand.png) | [turned](review/ipad-mini-landscape-stand.png) | [Pro](review/ipad-pro-13-stand.png) | [turned](review/ipad-pro-13-landscape-stand.png) |
| Flight | [mini](review/ipad-mini-flight.png) | [turned](review/ipad-mini-landscape-flight.png) | [Pro](review/ipad-pro-13-flight.png) | [turned](review/ipad-pro-13-landscape-flight.png) |
| Menu | [mini](review/ipad-mini-menu.png) | [turned](review/ipad-mini-landscape-menu.png) | [Pro](review/ipad-pro-13-menu.png) | [turned](review/ipad-pro-13-landscape-menu.png) |
| Winner | [mini](review/ipad-mini-winner.png) | [turned](review/ipad-mini-landscape-winner.png) | [Pro](review/ipad-pro-13-winner.png) | [turned](review/ipad-pro-13-landscape-winner.png) |
| Sheet | [mini](review/ipad-mini-sheet.png) | [turned](review/ipad-mini-landscape-sheet.png) | [Pro](review/ipad-pro-13-sheet.png) | [turned](review/ipad-pro-13-landscape-sheet.png) |

### Drawing details

- Quartz rasterizes the ink edges and dashes. Grass blades use short batches of filled, hard-edged shapes and sand/snow specks have square ends. Their positions still use the web seed. The playfield and dial use at most two backing pixels per point for the moving-frame budget. SwiftUI controls and text use display resolution.
- A kubb's visible outline and cast shadow use the loaded engine’s long-edge chamfer. On the faithful sets the four narrow faces run the full length of the piece, so a kubb can lie flat on one. Older engines with a square cross-section draw a square kubb.
- Batons have 24-sided circular cross-sections with a projected cap and highlight, plain wood in every set with no bands (Jamie, 2026-11-20: "Batons are always plain and never changed for the set."). The web constructs analytic ellipses. End-grain rings and pith, crown interiors, cheese spots and some bevels use simpler paths. Small differences appear on close wood and around silhouettes. These are presentation approximations. Positions in moving pieces use the recording's 1e−5 quantization; the session camera uses its full-precision playback.
- The provisional dial uses the web's angle convention, zones, prompt, power and release targets and last-throw marks. It has a simpler face, hand, ticks and knob. The native burst uses its own text metrics, short chip animation and crown path. Labels use the system face, display words use Londrina. The native screen stacks its verdict under the heading. These UI differences are intentional.

## The drive

Engine 0.16 extends a baton's ARC down through flat to a downward drive (kubb-engine
docs/notes/throw.md "The drive"; the web's plan-sliders.js and tray.js are the reference).

- **The range** is `aim.controls.arc` whenever ARC is drawn: `min` the throw's floor (about 0
  at 1 m, 0.3 at 1.5 m, 5 at 2 m, 12 at 4 m, 15 from about 5 m), `knee` 15. It moves with the
  circle and the stance, so `PitchSession.replan` draws again when the control changes, the
  plate open or not (`DriveTests.theRangeFollowsTheCircleWithThePlateOpen`).
- **The track** with a drive part (`PlanControl.driveFraction` > 0) is two straight scales
  joined at the knee: the floor to 15 on the lowest 0.3 × (15 − floor) / 15 of the run, 15 to
  165 on the rest. `ArcSlider` hatches the part in the scene's wood at 55% (4 pt stripes every
  8, at 135 degrees, the web's), from 3 pt under the run's foot to the knee, under a 3 pt ink
  line across the plate at the knee, and names it DRIVE up the lane of marks, reading upward,
  where the part is at least 54 pt tall (`ArcDrive.wordFrom`; Londrina 14: the web's 10 px word
  shows from 44 px, and nothing in the app is under 14 pt). The marks are the knee's and above,
  on the upper scale; none under it. At 8 m the floor is the knee and the slider is 15 to 165
  as before, no hatching.
- **The words**: the band, `DRIVE −5°` under the knee (a true minus; `ARC 22°` over it), on the
  closed plate and the open one; VoiceOver "Arc, 5 degrees down, drive" on the closed plate
  (label Arc, value "5 degrees down, drive") and "Arc 5 degrees down, drive" on the open
  slider. The closed plate's picture for a drive is the web's: from the hand high at the left,
  dashed, down into a kubb's face at the right, its middle lower as the loft goes under 0.
  The held caption: "LOW AND HARD, NO FLIP." (a baton over the knee "HIGHER DROPS STEEPER.
  LOWER DRIVES HARDER.", a kubb "HIGHER DROPS STEEPER. LOWER SKIDS IN."; terse since web 3.1.21).
- **The side view** draws the engine's `aim.arc` point by point, as for any throw, so a flight
  leaving the hand going down falls all the way to the kubb's face (cut 0.45 m short of the
  target along the ground only, as the web's arcInAir); nothing assumes it rises first.
- **No flip**: under the knee the engine eases the baton's turn to none, so a close drive's
  poses turn under the spin drawing's 60 degrees a frame and `Spin.swift` leaves it alone
  (`DriveTests.aCloseDriveDoesNotFlip`); nothing in the app draws a turn of its own.
- **Pictures** (`python3 tools/solo-snapshots.py <app> --drive`, with `--phone`, `--udid`,
  `--landscape` or `--ipad`): ARC closed and open at 1.5 m (its default and its floor), 4 m and
  8 m, the caption on the drive part, a drive in flight, its verdict, a SHORT one and the
  coach after it, the meter at a drive on both meters and sides, the inkast's meter (a thrown
  kubb's narrower bars), and frames of the computer's raise watched (`cpuraise`, `STOOD_AT` how far through the show, 0 to 1).
  They stand on the web's advantage position (`Fixtures/solo/advantage.json`, `DRIVE_AT`,
  `DRIVE_FLOOR`).

## The meter

On iPhone and iPad, RELEASE uses the tap time for feedback and accepts through 180°.
When the engine supplies `dial.timedStopMax`, `BoardView` caps the emitted stroke at
that last safe tick so a legal tap cannot round onto a sky penalty. Older engines
keep the original samples (`TimedThrowTests`).

The timed throw is the one throw (the owner, 2026-12-03 and 12-04; the timed backswing, the owner 2026-12-14: "one bar, one motion"; `KubbRenderer/TimedThrow.swift`, the web's `src/game/timed.js` at web 3.1, number for number): tap THROW and the ring drops on its own (90 arm degrees a second, 54 on Easy, to 175 at most); tap again in the stripes for POWER (the tap's depth is the backswing, at least the active dial's `deadDeg`, currently 30° on iPhone and iPad. A shallower tap is TOO EARLY and throws nothing), and the swing starts at once from there (400 degrees a second, 240 on Easy); tap again on the solid mark to RELEASE. Untapped to the bottom, or past twelve o'clock on the swing, is TOO LATE and throws nothing. In a match the ring and its ghost follow the current person's throw (`need.setup.thrower.throw`), including after a restore and on the throw to go. An omitted choice means Standard. Practice uses the device's choice (`pitch.throw`). The engine hears nothing until the release, which sends the touch samples of a clean flick from the backswing to the arm the sweep had reached (`applyTimedThrow`), judged on `UITouch.timestamp`. `Fixtures/timed-power.csv` pins the descent, the power tap and the release by level against vectors from the web's timed.js; `Fixtures/timed-throw.csv` is the web's own fixture for the swing. The THROW button (`ThrowHud.throwButton`, 140 by 48 pt, paper with a 3 pt ink line and hard shadow, Londrina) stands at the bottom corner of the meter's side, opposite the tray's column, and the bar's home is the box above it (`ThrowHud.home`), so the finger on the button never covers the bar. The button carries the step: THROW, then POWER and RELEASE in marigold during a stroke, the last words (TOO EARLY, TOO LATE, how many ms early or late) for 3 s, and NEXT BATON (NEXT KUBB in the inkast) while the last throw's flag shows between two of a turn (`TimedThrow.nextWords`, the web's hintFor; the engine's `rail.n`); the bar shows only the distance at its foot, and while the ring runs. While a stroke runs a press anywhere is the tap. Emotes dim to 0.35 during POWER and RELEASE (`EmoteTune.swingDim`). The meter is drawn from the stroke (`DialState.timed`) as a light heads-up display (`KubbRenderer/ThrowHud.swift`, pure Core Graphics; the web's render/throw-hud.js and its hudTune, px as pt: rail 6 pt, bands 28, knob 14, rail alpha 0.45, stripes 0.7, marigold #ffd23f, words 19 pt white outlined in black); the power band keeps its true size, its two end marks reaching 7 pt past the knob each side, and the knob is a ring while dropping and solid as it swings; held 1.2 s after the tap, gone at 1.6 s. Another's throw draws on the same marks at the bar's home at 0.55, WATCH in the thrower's team colour. The pull-to-throw stroke (`TimedThrow(y:time:unit:)`, `pullUnit`) stays in the Kit for the Vision Pro's hand pull. The layout keeps computing `MeterLayout.make` for the tray, the captions and the minimap; there is no Meter or Meter side setting. `KubbRenderer/ThrowMeter.swift` holds the geometry.

- **The clock** keeps its place and size: radius `min(0.22 W, 0.12 H, 114)` pt, centre 42 pt above the bottom safe area. Its colours are the app's own (system red and grey), not the web's palette.
- **The linear meter** (its geometry, `LinearMeter` in `ThrowMeter.swift`; no drawing of its own) is a port of the web's `src/render/linear.js`, its tune number for number: two columns in one ink frame with a hard shadow, the lane (targets) toward the screen's centre and the channel (the wood knob) toward the edge, the prompt a tab at the knob's home. The knob's home is the clock's 6, the middle of the track; the backswing runs down, toward the player, and the forward swing up, on one scale. The box is 0.2 of the width (64 to 96 pt) and 0.47 of the height, at least 390 pt and at most 450 pt, the web's, and stands 7 pt off the edge and 7 over the throw tray upright (the bottom safe area on its side), under the minimap ("The match screen upright"). An upright screen that cannot give it 320 pt of track (a short phone) shows the clock. On a wide screen the box has the whole safe height and needs 260 pt of track ("A phone on its side" above). Its words: DRAW BACK, FLING!, BACK TO MIDDLE, with the throw's distance on an inverted tab beside DRAW BACK (the tab's room is 6 tab heights, `LinearMeter.tabRoom`, and the nudge keeps clear of it). The tray stands at the other edge (`Tray.uprightEdge`), so nothing of it is under the meter or its tabs. The plates are SwiftUI views over the board, so a press on one never reaches `BoardView` (never a throw), and a press on the meter never reaches a plate.
- **The bars go by distance** (engine 0.13): wide for a short throw, narrow for a long one (5.6 and 21 degrees either side at 4 m, 2 and 7.5 at 8 m), the same for every person. `dial.powerLo..powerHi` and `releaseLo..releaseHi` are the bars for the plan as it stands, and change whenever the circle or the stance moves; the session's aim calls read the new dial with the move (`PitchSession.replan`), and every meter (the clock, the linear meter, the nudge's swing, the coach's stage) draws from `pitch.dial` on each paint and keeps no copy, so a moved plan is drawn with its own bars (`ControlsTests.theBarsAndTheArcsDefaultFollowThePlan`). A release past its bar comes back HIGH or LOW and PULLED LEFT or RIGHT; the verdict shows the misses first (`MeterTests.aReleasePastItsBarIsPulledAndSaysSo`).
- **Red** starts at `max(overDeg, powerHi)` on both meters: the engine's overpower cost counts from the power target's top (core/throwplan), so a long throw's target past 11 o'clock is never drawn as overpowered.
- **A drive** (engine 0.16, "The drive" below) is planned hard: at ARC's floor its power band is far round, about 134 to 146 at 1.5 m and 4 m (125 to 147 across the close throws), under the overpowered mark at 150, so the red starts at the engine's mark and never over the band, on both meters, both sides, upright and on its side (`DriveTests.theMeterAtADriveKeepsItsBandClearOfTheOverpoweredZone`).
- **The last throw** (the engine's `lastBack` and `lastStop`) is a faded ghost of the knob where it was, 60% of its size at 45% opacity, so it reads as "where your last throw went" and never as a target. The web draws the same.

### Touches

The SPIN plate and slider show hundredths of a tap. Only neutral reads `SPIN 0`.
Smaller nonzero values read `SPIN <0.01L` or `SPIN <0.01R`. VoiceOver says
“less than 0.01 left” or “less than 0.01 right”. The full value goes to the engine.

While a stroke runs (the ring dropping or swinging), the next press anywhere is the tap, before anything else; otherwise a press on the THROW button (6 pt around it) starts one, and every other press on the pitch is the aim's (a drag down throws nothing). VoiceOver has the button as an element of its own, "Throw", whose action is the same press. A second finger while the first is on the pitch walks the stance: half of one finger's move, the view's width the whole line and its height the ground from farthest back to farthest forward (the web's twoFingers, twoMove, standBy). The steps below are the layout's (`MeterLayout.start`), kept for its tests; on the phone the meter's claims and the zone go to the aim.

1. Raise and punishment phases: the raise is a touch on the kubb (a tap, a tap by an end's number, or a drag that tips it; docs/MATCH.md), punishment as before.
2. `MeterLayout.first`: the clock's ring, within 1.25 radii of its centre (the throw at once, as always); the linear knob, 46 pt up or down from home, across the body and 6 pt either side of it (the throw at once, grabbed relatively: the press point is home); the rest of the linear body and its shadow (swallowed, never a throw). On a wide screen the knob grabs across its channel only (6 pt past the body's outer edge), and the rest of the body is throw zone (`.zone`: a tap aims at what is behind it, a drag strokes), since there it stands over the far baseline; `MeterLayout.press` says what a claim comes to once the press lifts or moves.
3. The thrower's stance mark (44 pt), dragged directly. STAND is a SwiftUI plate in the tray and never reaches `BoardView`. With a tray plate open, any press here closes it and does nothing else (a tap outside closes an open plate).
4. `MeterLayout.after`: beside the clock's ring, 1.25 to 2.1 radii; the linear meter's throw zone, y ≥ 0.6 of the height upright (`zoneFrom`), and on a wide screen the meter's half, top to bottom: x ≥ 0.5 W with the meter at the right, x ≤ 0.5 W at the left (`wideZone`). The lower 40% of a phone on its side is about 156 pt, too shallow for a whole draw back and flick; the meter's half gives the thumb the screen's height, and the tray is on the other half, where a drag still moves the aim. Beside the ring where a tap could not aim (`tapCouldAim`, the tap rule `target(tap: true)` uses), the press is the throw at once. Otherwise the press waits: one that moves more than 10 pt (`MeterLayout.tapSlop`) is the throw, a stroke from the knob's home for the zone, and one that does not is a tap on the pitch.
5. The aim (`AimDrag`): a tap puts the circle there, a drag anywhere else moves it from where it is. A tap that waited in step 4 aims the same way (`tapAim`). For a baton, a tap on overlapping wood uses the renderer’s silhouette and depth order to find the visible piece. A standing kubb or king beyond the throwing line takes the tap. Taps beside wood keep the 22 pt tolerance.

**The target's ring is the aim's** (the owner's rule of 2026-11-27, from an 11-inch iPad, a kubb thrown with the linear meter at the right and its ring at 72% of the height: "On iPad I'm trying to move the drill target and when I tap it is activating the throw instead. I can't find a tap target to move the drill location."). The zone's old reason, that below 0.6 there is nothing to aim at, holds for a baton at the far baseline, not for a thrown kubb or a close target, least of all on a tall iPad. So a press on the ring as drawn (`TargetRing`, from `PitchSession.targetRing(in:)`: inside its ellipse, within 10 pt of its line, or within 22 pt of its centre, so the target is never under 44 pt across) is step 5's whatever steps 2 and 4 would make of it: never the linear body's, the zone's or the clock's outer reach's. Only the knob and the clock's own ring (step 2) and the thrower's mark (step 3) come before it. And while the ring's centre is in the upright zone (y ≥ 0.6 of the height), the zone narrows to the meter's half of the width, the wide screen's rule (`MeterLayout.zoneNarrows`): a drag on the other half moves the aim, as everywhere else on the pitch, and the nudge's fingertip strokes on the meter's half (`LinearMeter.nudgePath(narrow:)`). With the ring higher nothing changes. `TargetRingTests` stand on the web's advantage position (`Fixtures/solo/advantage.json`: its ring at 0.72 of the 11-inch's height, 0.61 of the 16e's) on the 11-inch, both review iPads upright and the 16e. The web is to follow; until it does, its touch rules differ here.

Each tap is judged on its `UITouch.timestamp`, never a frame's time (`TimedThrowInput`, which BoardView feeds; TimedThrowInputTests). THROW takes one meter contact (`beginMeterInput`) until the release; a TOO EARLY power tap, the ring at the bottom, a late tap, the turn moving on, a turn of the screen, an opened plate, the side view or the board leaving the screen lets it go and throws nothing. `MeterInput.Sample` is the Vision Pro's.

**The slide** (web 3.1, `bindSlide` in the web's tray.js): a drag of 8 pt on a closed ARC or TILT plate (up for ARC, across for TILT and SPIN) opens it and moves its slider from where it was, by the drag over the slider's span; letting go closes it again. A tap opens it as before. Two small arrows on the closed plate's edges (8 by 4 pt, 0.55) say it slides (`TrayView.SlideArrows`).

### The nudge

The nudge is a ghost of the one throw (`KubbRenderer/ThrowGhost.swift`, the web's ghostAt and drawThrowGhost at web 3.1), on the trigger below, at 0.6 on the bar's home. 0.45 s the fingertip fades in; 0.2 s THROW is pressed; the ring drops at the throw's own speed to the power band's middle, POWER; the swing runs at the real sweep, RELEASE, and the tap lands on the release band's middle; 1.0 s a tap ring grows; 0.9 s rest; loop. Where the THROW button shows, the button is drawn pressed at the ghost's taps instead of a fingertip. Under Reduce Motion it is one still picture, the ring in the stripes, POWER. The next press takes it away.

HOW TO THROW (3.0 polish; the web's src/ui/howto.js, web 3.0.15) draws that same ghost as its picture, so when the throw's display changes, the picture changes with it. Four steps in the web's touch words, "n OF 4" over each: Throw ("Tap THROW. The ring drops on its own."), Power ("Tap again in the stripes. Lower throws farther."), Release ("Tap again on the solid mark.") and Aim if you like, at the same speeds as the board, with CLOSE, BACK (not on the first step) and NEXT (PLAY on the last). Each step's picture is the ghost's own drawing (`ThrowHud.drawGhost`, its words by `PracticeHUD.hudWords`) at full strength on a 240 by 260 patch of the Park's pitch green, radius 10: the bar's height fitted so its rail runs 14 pt from top to foot, its knob 62 pt from the right edge, the fingertip 36 pt beside it (the web's FINGER_BESIDE) and the words toward the middle (`HowToThrow.geometry`). A step plays its part of the ghost's timeline (`HowToThrow.window`, the web's ghostWindow), holds its last frame 0.6 s and starts again; the last step loops the whole gesture. The bands are the match's own, or the Standard throw's at about 8 m (100 to 116, 52 to 66) before one. Under Reduce Motion the picture is still. It opens from every menu's HOW TO THROW and the welcome card, and CLOSE or PLAY goes back to where it came from; unlike the web it does not open by itself on a first visit (`HowToThrowTests`, and the UI test of the same name).

The nudge's trigger is `ThrowNudge.swift`, the web's `src/game/nudge.js` numbers: it counts only eligible time (the player's own aim, no finger down, no plate open), and a device with fewer than 3 throws (`pitch.throwsMade`, capped at 9) is nudged after 8 s in the aim without a press on the meter, any device after two presses in a row that made no throw (0.8 s after the last), a learned one after 30 s with no input.

### The coach line

No coach chip shows, on the web either: the timed throw teaches on its own display and ghost. `KubbRenderer/Coach.swift` holds the stroke's stages and the verdict checks the review tools read.

`python3 tools/meter-snapshots.py <simulator-app> --device <name or udid>` captures every meter, side, mark and nudge frame under `build/meter-shots/` (`PITCH_REVIEW` modes `wind`, `beside`, `marks` and `nudge`; `power`, `release` and `slide` freeze the ring in the stripes after THROW, the swing half way after POWER, and ARC opened part way by a slide; `NUDGE_AT` freezes the nudge at a time, `NUDGE_STILL` shows the still picture, `THROWS_MADE` sets `pitch.throwsMade` for the coach, 9 by default). The review tools launch with `-pitch.throwsMade 9` so the coach stays away, and 0 for the coach shots. `--landscape left` or `right` on the solo, meter and online tools turns the simulator's interface on its side (`REVIEW_ORIENTATION`, simulator only; the board writes its ready file only once the window has turned) and names the pictures `<phone>-landscape-<shot>.png`. On its side the simulator app also writes `review-layout.json` to its temporary folder (simulator only): the safe area, the meter's box, the tray's column, its edge and all an open plate may take (`reach`), the minimap, the clock, and on the raise and punishment screens the bar and the scene's lowest point, in points. The solo tool keeps it beside each picture as `<shot>.json` under `build/` (not committed); the rects above come from it.

| Meter | Small iPhone | Large iPhone |
| --- | --- | --- |
| Linear, right | [16e](review/iphone-16e-linear-right.png) | [17 Pro Max](review/iphone-17-pro-max-linear-right.png) |
| Linear, left | [16e](review/iphone-16e-linear-left.png) | [17 Pro Max](review/iphone-17-pro-max-linear-left.png) |
| Last throw, linear | [16e](review/iphone-16e-linear-marks.png) | [17 Pro Max](review/iphone-17-pro-max-linear-marks.png) |
| Last throw, clock | [16e](review/iphone-16e-clock-marks.png) | [17 Pro Max](review/iphone-17-pro-max-clock-marks.png) |
| Beside the ring | [16e](review/iphone-16e-clock-beside.png) | [17 Pro Max](review/iphone-17-pro-max-clock-beside.png) |
| Nudge, clock | [16e](review/iphone-16e-nudge-clock.png) | [17 Pro Max](review/iphone-17-pro-max-nudge-clock.png) |
| Nudge, linear | [16e](review/iphone-16e-nudge-linear.png) | [17 Pro Max](review/iphone-17-pro-max-nudge-linear.png) |
| Coach, clock, winding in the band | [16e](review/iphone-16e-clock-coach-wind.png) | [17 Pro Max](review/iphone-17-pro-max-clock-coach-wind.png) |
| Coach, linear right, winding in the band | [16e](review/iphone-16e-linear-right-coach-wind.png) | [17 Pro Max](review/iphone-17-pro-max-linear-right-coach-wind.png) |

## The GPU draws the pitch

Every pitch the apps play or show on (iPhone, iPad, Mac, Apple TV) is drawn by Metal. There is
one painter for it and for Core Graphics, so a scene is written once.

- `PitchCanvas` is the list of calls the painter makes: Core Graphics' own names and meanings.
  `CGContext` is one; `MetalCanvas` is the other. New drawing takes a `PitchCanvas`, never a
  `CGContext`. Words and soft shadows go through `words` and `picture`, which Core Graphics
  draws once and the GPU stamps after that.
- `MetalCanvas` turns the calls into triangles, `MetalPainter` sends them (four samples a
  pixel; a shape that crosses itself, and a clip, use the stencil), `MetalPitch` puts them in a
  `CAMetalLayer`. A frame that would be the one already on the screen is not sent. The shaders
  are a string, `MetalShaders.source`, so the package needs no resource.
- A view draws with it by three lines (`PitchLayer`), and still asks by `setNeedsDisplay()`.
- **The old renderer is kept**: `TW_CG=1` in the environment of a debug build, or a device
  without Metal. The Home screen's match, the scene picker and other small pictures inside
  SwiftUI's `Canvas` are Core Graphics still.
- **Many lanes in one picture**: `PitchRenderer.draw(in:lanes:)` takes `PitchLane`s, each a
  camera, a scene and the rectangle it goes in, on every platform. `PitchLane.grid` lays out up
  to twelve; eight on a television are two rows of four.
- **How often**: a ball in the air, a swing or an aim is drawn at the screen's rate; a pitch
  where only the scenery moves 30 times a second; one where nothing moves, not at all. The race
  hall has no sky, so with no race on it is drawn five times a second (`HandGame.still`).
- **The same picture**: `MetalParityTests` draws every scene upright, on its side, wide and
  from above, throws in four of them, each game mode, the hand and a grid of eight lanes both
  ways and compares every pixel. `METAL_PARITY_OUT=<folder>` keeps each pair and their
  difference to look at. What may differ is the edge of a shape, by a shade.
- Core Graphics without smoothing paints every pixel a shape touches, so the canvas makes such
  a shape half a pixel larger all round; without that the grass is too thin.

### What the pitch costs

`scripts/board-bench.py` plays the real Mac app by itself and measures it: a still pitch in
the day and at night, an aim that moves, throws one after another, a whole game against the
bot, and Kubb 99 with eight lanes. It is a Release build, in an upright window of a phone's
size (402 x 874 pt) at the Mac's 2x, with **a phone's close camera**: `WholePitch.shows` answers
no for that window, where a Mac otherwise shows your own throw the whole pitch. `run --window`
is the app as a Mac shows it, whole pitch and all, if that is the question.

    scripts/board-bench.py build
    scripts/board-bench.py run --label metal --seconds 12 --runs 3
    scripts/board-bench.py run --label cg --env TW_CG=1
    scripts/board-bench.py table build/board-bench/cg.json build/board-bench/metal.json

`--from <checkout>` builds or runs another checkout's app. Close what else is busy first.

Measured 2026-12-27 on a Mac mini M4 at 60 Hz, the middle of three runs of each build taken in
turn (A B C, C B A, A B C), with the one-minute load between 1.3 and 3.7. "Lua physics" is
`main` before the engine's physics moved to C.

| Played | Build | Frames sent/s | CPU ms/s | Main thread ms/s | CPU ms/frame | GPU ms/s | CPU W | MB |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Still pitch, Park | Lua physics | 30 | 303 | 288 | 10.1 | 0 | 0.43 | 130 |
| Still pitch, Park | C physics | 30 | 298 | 282 | 9.9 | 0 | 0.45 | 130 |
| Still pitch, Park | C physics + Metal | 0 | 154 | 134 | - | 0 | 0.05 | 126 |
| Still pitch, Night | Lua physics | 0 | 28 | 7 | - | 0 | 0.00 | 116 |
| Still pitch, Night | C physics | 0 | 29 | 7 | - | 0 | 0.00 | 115 |
| Still pitch, Night | C physics + Metal | 0 | 28 | 7 | - | 0 | 0.00 | 126 |
| Aim moving | Lua physics | 30 | 360 | 344 | 12.0 | 0 | 0.67 | 134 |
| Aim moving | C physics | 30 | 358 | 345 | 11.9 | 0 | 0.67 | 134 |
| Aim moving | C physics + Metal | 30 | 298 | 259 | 9.9 | 12 | 0.13 | 197 |
| Throws | Lua physics | 60 | 580 | 560 | 9.7 | 0 | 2.53 | 141 |
| Throws | C physics | 60 | 570 | 550 | 9.5 | 0 | 2.52 | 145 |
| Throws | C physics + Metal | 51 | 331 | 288 | 6.5 | 26 | 0.16 | 218 |
| Whole game vs a bot | Lua physics | 60 | 636 | 545 | 10.6 | 0 | 2.53 | 172 |
| Whole game vs a bot | C physics | 60 | 631 | 539 | 10.6 | 0 | 2.50 | 176 |
| Whole game vs a bot | C physics + Metal | 48 | 327 | 284 | 6.8 | 24 | 0.15 | 223 |
| Kubb 99, eight lanes | Lua physics | 58 | 948 | 615 | 16.3 | 0 | 4.07 | 236 |
| Kubb 99, eight lanes | C physics | 58 | 948 | 609 | 16.2 | 0 | 3.97 | 241 |
| Kubb 99, eight lanes | C physics + Metal | 51 | 326 | 295 | 6.3 | 39 | 0.57 | 372 |

- **Power is the steadier number.** A chip with little to do slows its clock, so the same work
  takes more milliseconds. An hour earlier, with the load near 3, Metal's throws took 208 ms/s
  and its still pitch 95, against 331 and 154 here, for more watts, not fewer; the old renderer
  moved by about 15% at most. Read Metal's saving in CPU time as 1.7 to 2.7 times for throws.
- Where Metal sends fewer than 60 frames, the rest were the same picture as the last and were
  not sent. None was dropped for want of room on the screen.
- C or Lua physics makes no difference here that is larger than the runs differ by.

What the numbers say about a phone, and do not:

- The shares are the same kind of work a phone does, on the same kind of chip, so the ratio
  between two builds is worth trusting. The milliseconds are an M4's: a phone's are longer.
- Watts are the app's CPU only, as the kernel counts them. The GPU's own power, the screen and
  the radio are not in them.
- GPU time is Metal's own count for each frame, and a slower clock makes it longer. The old
  renderer has none of its own; the window server's share is a column by itself.
- An iPhone's screen is 3x, more than twice this window's pixels, so its own drawing costs more
  with either renderer.
- This Mac's screen is 60 Hz. A Pro iPhone's is 120, where a throw asks for twice the frames.
- Heat and battery have to be measured on a phone. A debug build on an iPhone takes the same
  switches from its scheme (`TW_BENCH=flight`, `TW_BENCH_SECONDS=60`, `TW_TEST_THROW=best`,
  `TW_TEST_PLAYS=0.6`, and `TW_CG=1` for the old renderer) and prints a `BENCH` line; set the
  scheme's build configuration to Release with `DEBUG` defined. Play each for ten minutes from
  the same charge, and read the energy log in Instruments.

### On an iPhone

Whole-phone battery use on an iPhone 16 Pro (iOS 27.3), 2026-12-28: Instruments' Power
Profiler over Wi-Fi with the phone unplugged, so the screen, the GPU and the radio are in it.
Each number is two recordings of 68 seconds, taken old and Metal in turn, less their first 8
seconds. Both sides are one Release build with C physics, the old one with `TW_CG=1`.

| Played | Old, % an hour | Metal, % an hour | Old, each | Metal, each |
| --- | --- | --- | --- | --- |
| Still pitch | 8.9 | 7.8 | 8.7, 9.1 | 7.4, 8.2 |
| Aim moving | 13.5 | 8.4 | 14.0, 13.0 | 8.3, 8.5 |
| Whole game vs a bot | 16.5 | 8.4 | 16.5, 16.6 | 9.1, 7.7 |
| Kubb 99, eight lanes | 42.5 | 16.5 | 48.7, 36.3 | 16.1, 16.9 |

- Kubb 99's two old recordings are far apart, so read its saving as 2 to 3 times.
- The games play themselves without a pause: a person's hour, with its waits, uses less.
- These are short recordings at one charge. They say nothing about a long evening's heat.
- Plugged in, the app's own CPU power was 0.13 W with Metal against 1.76 W in a whole game,
  and 0.23 W against 1.97 W in Kubb 99. The GPU's share is only in the battery numbers.
- Memory in Kubb 99 is higher with Metal: 305 MB against 162 to 187.
  Much of that was names: "Bot 1" on a kubb flying past the camera was kept as a picture up to
  27 MB, in every size on the way. A growing word is now drawn no longer than half the screen
  and stretched from there: on the Mac (the bench's `many`, 2026-12-29) the peak went from 543
  to 434 MB. Not measured on a phone since.

## The board on a large screen

(This is the old renderer's. Metal draws a large window at the screen's own scale, and
`BoardBacking`'s budget applies only with `TW_CG=1`.)

A baton's flight stuttered in the Mac app (Jamie, 2026-12-20, internal build 932). The
cause was the board's rasterizing, not the engine or SwiftUI: Time Profiler on a Release
Mac build (`PITCH_REVIEW=timing`, a 1330 × 998 pt window at 2x on a 120 Hz MacBook Pro
M4 Pro) put 80% of the main thread's busy time in `CABackingStoreUpdate` replaying the
board's Core Graphics drawing into a 2660 × 1996 backing (`ripc_DrawPath`, `aa_render`,
fills), after `draw(_:)` returned in about 0.6 ms and the engine's tick in about 0.45 ms.
Each frame needed 15 to 25 ms against 120 Hz's 8.33, so the frames came 8, 25 and
33 ms apart. A phone's backing is a quarter of that.

On a Mac and an iPad (`userInterfaceIdiom` other than the phone) the board's layer is
rasterized off the main thread (`drawsAsynchronously`) and its backing keeps to a pixel
budget for the display's rate, `BoardBacking`: 4.8 MP at 120 Hz (9.6 at 60), in steps of
1/8, never under 1x, whole pixels for Black & White, at most 2x. The default
window keeps 1.875x, a full-screen MacBook Pro window 1.75x; a phone is unchanged.

Measured 2026-12-20, Release, the scripted practice throw (callback spacing p50/p95/p99 ms,
and the frames the display showed in the throw's densest 3 s from Instruments' Animation
Hitches, `displayed-surfaces-interval`):

| Run | Before | After |
| --- | --- | --- |
| Mac, Day, 1330 × 998 pt | 8.33 / 24.97 / 25.0; 43 of 89 frames held past one refresh (up to 108 ms) | 8.33 / 8.35 / 8.35; none of 289 (2.4 s) |
| Mac, Day, 1964 × 1228 pt | 12.0 / 19.6 / 20.2; 88 of 274 held | 8.33 / 8.35 / 8.36 at 1.375x; 4 of 288 |
| Mac, Night, 1964 × 1228 pt | 117 / 133 / 142 (about 8 frames a second) | 8.33 / 8.35 / 8.36 at 1.375x; none of 361 |
| iPad Pro 13" simulator, 60 Hz, 2x | 16.67 / 18.2 / 32.9 | 16.67 / 16.68 / 16.69 |
| iPhone 17 simulator, 60 Hz, 2x | 16.67 / 16.69 / 17.4 (unchanged) | |

Off the main thread alone at 1964 × 1228 pt and 2x still held 54 of 307 frames for two
refreshes; the budget is what clears it. A slower Mac with a 120 Hz display (an M1 Pro)
may need a smaller budget: measure it with the same run before changing the number.

## Prior practice frame measurements

These Step D measurements used the original centred framing on the iPhone 17 simulator, iOS 26.2. A 120 Hz frame allows 8.33 ms. The Kit test advances a real dial throw in 1/120 s steps and times each step from the session call through interpolation, ground and piece rasterization and bitmap flush. The bitmap is 390 × 844 points at 2×. Release-time physics is measured separately. Timings are milliseconds.

| Measurement | Samples | Median | p95 | p99 | Max |
| --- | ---: | ---: | ---: | ---: | ---: |
| Session call, decode and interpolate | 319 | 0.27 | 0.70 | 1.47 | 4.74 |
| Same update plus synchronous world raster | 319 | 2.14 | 4.43 | 6.17 | 9.16 |
| Running app, update and UIKit draw including HUD | 145 | 0.81 | 0.99 | 1.48 | 1.85 |
| Running app, display callback interval | 144 | 16.67 | 16.69 | 16.77 | 33.26 |

Release took 12.07 ms in the full suite. The Kit's slowest frame crossed the 8.33 ms budget. The running app requested the screen's maximum refresh and the simulator delivered approximately 60 Hz. Its draw timings measure the app's work before compositing. Physical ProMotion cadence and touch feel still need device testing.

## Reproduce locally

1. Run the usual Kit tests. Five fixed, bundled scenes cover fresh grass/classic, sand/USA, snow/Minnesota, mid-match/Wisconsin and plan/Sweden. Each 16 × 16 tile must have mean absolute RGB channel error below 4/255 against its native PNG. This permits antialiasing variation while protecting small kubbs. The projection test checks inversion and near-plane rejection on two aspect ratios.
2. The scripted practice test drives a second independent engine with the same input. It samples its camera and bodies throughout playback and compares SHA-256 of the canonical recording and settled view from each engine. The engine reserves its built-in match hash for match snapshots. The match golden suite still checks every golden action.
3. Run `node tools/render-review.mjs ../throwingwood-web` from the iOS worktree with the web dependencies and Chrome available. It rewrites the five synthetic JSON inputs here and generates web PNGs under `build/review/`. Playwright intercepts a loopback origin and serves renderer modules from the read-only web checkout. For a ground-paint-only change, keep the existing JSON scenes and cameras. Create the output directory with `mkdir -p build/review`. To export native PNGs, run `PITCH_RENDER_OUT="$PWD/build/review" swift test --package-path ThrowingWoodKit --filter RendererTests.snapshot`. Inspect the pictures before replacing any checked-in baseline. Join native first and web second horizontally for the comparison.
4. For simulator stills, launch the installed simulator build with `SIMCTL_CHILD_PITCH_REVIEW=aim`, `flight` or `rest` and `xcrun simctl launch --terminate-running-process <simulator> com.throwingwood.app`. Capture with `xcrun simctl io <simulator> screenshot <file.png>`. These modes snap to the next kubb and freeze the ordinary renderer at a reproducible tick. For display timings use `timing` and capture stdout. This mode plays the scripted release on the live display link and writes a single local timing summary. The review harness compiles only for Simulator.
5. For the frame-budget test use the Kit's simulator command with `-configuration Release ENABLE_TESTABILITY=YES -parallel-testing-enabled NO`. The local pitch server checks are in [ROOMS-CLIENT.md](ROOMS-CLIENT.md).


For the solo snapshots, build the simulator app with `xcodebuild -project ThrowingWood.xcodeproj -scheme ThrowingWood -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build` (the review set is a Release build; the review hooks are the simulator's, in either configuration). `tools/review-set.sh <group>` takes a group ("Retaking the review set" above). Run by hand, `python3 tools/solo-snapshots.py build/dd/Build/Products/Release-iphonesimulator/ThrowingWood.app` waits for each scene, captures to `build/solo-snapshots/` and checks every 24-point tile against the corresponding review PNG (mean RGB error below 4/255). The comparison masks the simulator-composited home indicator and Pro Max camera cutout. Use `--capture-only` to inspect a proposed new set before copying it, `--only` and `--skip` to pick shots, `--scene`, `--landscape`, `--ipad`, `--text-size accessibility-extra-extra-extra-large` (the `ax3` pictures) and `--player <name>` (the store's: a generated name for the fixtures' "You"). See [the session contract](MATCH.md) for checkpoint provenance.

The scene card lays out the engine's nine scenes in three rows. Court previews show the
foam mat and Mars previews use regolith and the NASA set. Snow keeps the
Minnesota-painted set. No engine this build carries offers a Minnesota scene; its winter
drawing stays, unreachable (docs/ENGINES.md).
The default practice session can supply a ground grid without an explicit scene id.
The renderer accepts that grid on the first launch before a scene has been selected.

## Shared Baseball on loopback

1. In a web checkout on `main`, start the local API, pitch server
   and staged game with the web repo's dependencies installed.

   ```sh
   KUBB_STAGE_4=true KUBB_NODE_PITCH=1 KUBB_DEV_MODES=baseball npm run dev
   ```

2. In the Debug scheme use the launch argument `-TW4`, environment variable
   `TW_SHARED_PORT=8797` and optionally `TW_SHARED_PLAY_PORT=4322` to share
   a local web link. Without the latter, Share gives the pitch code. The API
   uses the same port as the socket unless `TW_SHARED_API_PORT` is set.
   Each test player uses a different `TW_SHARED_PLAYER` (1–99, default 1).
   All three addresses are fixed to 127.0.0.1.
3. Pick Baseball Kubb and Play a friend. On TV, pick Watch a pitch. Send
   the sign-in code to the displayed example.invalid address, then enter the
   six digits printed by the local server. It sends no mail. The app creates
   a card with a generated name if needed. The test session, pitch keys and
   reveals have separate development Keychain services. An unsigned simulator
   without Keychain access can require a new code and USE HERE on relaunch.
4. Choose six to nine innings and New pitch. On a second client, enter
   the code or paste the link and choose Join. Watch keeps the observer out
   of the teams. A seated pair starts automatically. Both players throw at
   the king with the hand. The winner chooses the batting order. The score
   includes the half inning, total innings, runs, batons and strikes.
5. Close from the menu, return to Play a friend and choose Resume while the
   local server is still running. The pitch holds the match. The game never
   writes to a solo save. Play again starts a new opening on the same pitch.

For automated mixed games, the optional Swift Testing peer uses the same
`BaseballPitch`, actor, seat, engine and hand as the UI. Start the loopback
coordinator first. Use its control port in this command.

```sh
TW_SHARED_URL=http://127.0.0.1:PORT/apple swift test --package-path ThrowingWoodKit --filter BaseballPeerTests
```

The peer polls this address for a command and posts one reply. It accepts
`host`, `join`, `watch`, `state`, `throw`, `choose`, `raise`, `punish`,
`reconnect`, `resign`, `rematch`, `close` and `stop`. Only local test
sessions are accepted. A throw presses the hand three times with the dial's
actual timing. A deliberate miss releases early. The peer skips playback
between requests without changing the recorded actions.

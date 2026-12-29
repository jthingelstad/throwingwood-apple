# Throwing Wood on Apple TV

The Apple TV app is the pitch for a room (the owner, 2026-12-25: "it was actually a pitch
that was on your tv. You set the pitch and then scanned QR code to join from the couch").
It opens on a pitch of its own with a big QR code; everybody in the room scans it, with the
app, an account, or neither, and throws from their own phone while the TV shows the match,
in every mode. On a pitch the TV never throws, hosts or starts: the first phone in is the
host. It has no pitch browser, no sign-in, no chips and no code to type (4.0 took them off).

PLAY ON THIS TV, one small button, is the TV's own game for one: practice, Kubb against the
computer and the other modes, thrown with the timed throw from the Siri Remote or a game
controller (the owner, 2026-12-03; "Playing on the TV", below). No phone-motion controller.

The start menu gets the same one-time opening as the phone (docs/RENDER.md).
Select, Back or Play/Pause skips it. The focus lands on PLAY ON THIS TV.

It is the `ThrowingWoodTV` target and scheme in the iPhone project, tvOS 26 and later,
bundle id `com.throwingwood.app` like the iPhone and visionOS apps (one App Store record).
Everything about the pitch is the kit's: `OnlinePitch` (KubbRenderer) with its controller,
client, engine and board, the same Lua engine as every other client, the renderer's
picture and its scenes, and `PitchAudio` for the knocks. The app adds only its screens.
Those screens and their model live in `PitchDisplay/`, which the iPhone and iPad app also
builds: an iPad opens the same pitch display from Play online (docs/ONLINE.md "An iPad as
the pitch display"). A change to them is a change on both; `DisplayPlatform.swift` holds
what differs (the device's name in the words, the remote's commands, the iPad's scale).

## Watch a pitch

A TV shows a place, not a game (Jamie, 2026-12-27): "at our cabin I would attach our TV to the
"Magic Pines" pitch and going forward anytime we play on that TV we are playing on that pitch."

- **The first time** the TV asks "Where do you play?" (`DisplayFirstChoice`): WATCH A PITCH, or
  MAKE ONE FOR THIS TV. The TV's own pitch needs no account, is on no list and ends a day after
  the last person leaves; a pitch that lasts is made on a phone and the TV then watches it.
- **Finding one** (`DisplayFindPitch`): the open pitches, narrowed by a name, or its code or
  #tag. One with a PIN asks for it on the start (`DisplayPinPad`), and the TV keeps the PIN
  once it was right.
- **It remembers** (`ScreenHome`, `tv.home`): every launch goes back to that pitch, over an empty
  one too, until CHANGE PITCH. A pitch that has gone brings the question back.
- **A mistaken pick has a way back**: the pitch the TV was on before stands first in CHANGE
  PITCH's list, with its PIN and as its own if it was.
- **A PIN is asked again** when the one it kept is refused, and the new one is kept. When its
  own pitch cannot be made the card says so and has TRY AGAIN (`KioskPitchKeeper.tryNow`).
- **One connection for every game** (`OnlinePitch.playsAny`): the TV stays through the lobby,
  between games, and when the host picks another game.
- **Each game says how it is best watched.** Kubb, Baseball and Power: one pitch, full screen.
  Speed: every racer's pitch at once (`RaceWall`), two side by side, 2 rows of 4 for eight, 3
  of 4 for twelve, with the clock, the count and the code beside them.
- **Menu** in a pitch brings the start's buttons up and the pitch stays connected; it comes
  back when they fade, or with BACK TO THE PITCH.

`ScreenHomeTests` holds what is remembered and when the pitch comes back; `RaceWallTests` the
wall. A Mac can use the same code later: nothing in it is the TV's alone.

## The screens

- **The start** (`DisplayStart`, DisplayHome.swift). Over a match of the computer against the
  computer on the picked scene: the join card (`DisplayJoinCard`: "Scan to join", "No app or
  account needed.", the QR code and the link under it) and, bottom right, PLAY ON THIS TV,
  CHANGE PITCH and the gear. The card shows a code only while its pitch is live; until then,
  and with pitches off or a build that must update, it says why. The site's announcement
  stands above the buttons until its CLOSE. An iPad's or a Mac's pitch display has HOME where
  the TV has PLAY ON THIS TV.
- **CHANGE PITCH.** "Watch a pitch" above. A pitch has no scene: the host picks one with the game.
- **Settings.** The TV's pitch with CHANGE PITCH, the kiosk's two settings ("Attract mode"), SOUND, the language, CHECK THE
  REMOTE with the lag it last measured, and About with the version and Baseball's credit.
- **PLAY ON THIS TV** (`TVPlayPage`, TVHome.swift). The shown mode's scenery, its picture with
  an arrow either side, its card at the bottom left and the ways more to play at the bottom
  right. Kubb's PLAY starts at once in the last scene against the last bot, and CHANGE opens
  the scene picker with the bot's level; another mode's PLAY opens its setup card, and CHANGE
  its bot. Kubb's tiles are Practice and Watch bots; a mode's is How it plays. Left and Right
  on the picture change the mode, round the end; Select on it lists every mode. A brand-new
  player's locked mode has the lock and no PLAY. BACK and Menu go to the start.
- **The lobby.** Read only: the pitch's name, who hosts, the two teams' seats (a player's king
  and name, "away", a bot by its level, "Open seat"), the scene, tonight's score, and the code
  again for whoever comes next. The host's phone does everything else. The TV is in the pitch
  as a watcher marked `screen` in its `me`, and no client lists it among the watchers.
- **The match.** The pitch full screen through the engine's own cameras: the thrower's
  view, which follows each throw from the thrower's end to where it lands, and the end and
  raise cameras between throws (Play/Pause on the remote switches to the engine's wide view
  of the whole pitch and back). Over it, a broadcast's few things: the score bug (each
  team's name and every kubb standing on its half, field kubbs too, as the iPhone's header
  counts them; VoiceOver reads the iPhone's "Kubbs standing: ...", the throwing side underlined), the thrower's
  lower third (generated name and "Turn 4 · baton 2 of 6"), the hand-off as a lower third
  ("Lucky Larch’s turn · They throw 6 batons."), the flag a throw ends on, and the pitch's
  address so anyone in the room can join or watch.
- **Instant replay.** A notable throw (two kubbs or more down at once, or the king knocked
  over; `ShotReplay.notable`) is played again once it has come to rest, at 0.4 of its
  pace, under REPLAY and its flag. Nothing is computed again: `ShotRecorder` keeps the
  shown time and the engine's camera of every frame of the throw as it was first shown,
  and the replay poses the pieces from the throw's own recording at each frame's time, so
  it is the same throw, frame for frame, with the engine's own slow motion still in it and
  its knocks heard again at the slower pace. A new throw always cuts a replay short. A
  throw seen in the wide view, a throw to go and any throw under Reduce Motion are never
  replayed.
- **Emotes** (3.0; docs/ONLINE.md "Emotes"). While emotes are shown (`social.pitches`,
  `social.accounts` and `social.emotes` on; the display joins without a player card)
  each pitch the display holds, the live one and the screensaver's, joins with
  `emotes: 1` (`DisplayModel.syncEmotes`).
  What players and watchers send plays over the broadcast at twice the phone's size
  (`EmotePlacesView`, `EmoteSpots.tv`): far under the score bug,
  near above the lower third, the crowd at the right, over the winner card too (a
  member may send between games), each
  bubble in its emote's tier outline. The catalog and art are the site's, as on the phone. The TV sends none and has no shop.
  Each plays its sound by the phone's rules (docs/FEEL.md "Emotes"): from its animation's
  first frame, once, the players' at full and the crowd's at half and one at a time, a
  newer one at a player's place fading the older over 12 ms, silent when the sound is not
  in yet or fails a check. It goes through the display's mix, so the start screen's kiosk
  pitch is at the screensaver's level, or silent with Screensaver sound Off. The TV has no
  SOUND setting; an iPad's display follows the app's.
- **The winner card.** "<Team> wins" with the engine's line and LEAVE PITCH. A phone's PLAY
  AGAIN starts the next match here too, and the lobby shows tonight's score.
- **Every mode.** When the phones choose "Play something else" the TV goes with them: to the
  mode's own screen (`ModeGameView`, as a watcher, `ModeLaunch.screen`), and back to Kubb.
  A mode's lobby shows its players and its code as Kubb's does (`LobbyCode`, ModeLobby.swift).
  The code that a room scans is always the pitch on the screen.
  Its match has `ModeBroadcast`: Kubb's score plate and lower third with the power bars for
  Power Kubb, the line score for Baseball Kubb, the clock and both racers for King Race.
  Every match, Kubb's too, keeps a small QR code and the link in a bottom corner (`RoomCode`:
  right, and left in a race, whose kubbs fall at the right), and a mode's end card has it as
  well: the code is a new one after each move, so somebody who comes late or lost their page
  scans the one on the screen. Play/Pause shows the whole pitch; a race opens on it, with the other racer's pitch
  beyond (`PitchScene.rivalAcross`). Menu asks before it leaves. No account is needed for any
  of it.
- **Who comes first keeps a place.** Following the host to another pitch, a display goes at
  once, whoever had a place a second later and everybody else after four (`OnlinePitch.MoveWait`,
  the web's PROTOCOL.md "move"), so the players keep playing.

Scenes look and sound as the other Apple clients draw them (the renderer's scene, skin and
effects; Black & White one bit). The TV draws no wear, craters or footprints of its own.
Reduce Motion calms the effects as on the iPhone, holds the end camera through a throw and
turns replays off. In the TV's own match against the computer (below) the computer's throws come
from the TV camera, as on the iPhone (engine 1.13.2, docs/MATCH.md), and from the held end camera
under Reduce Motion.

## Playing on the TV

The TV's own pitch (`ThrowingWoodTV/TVPlay.swift`, `TVPlayViews.swift`; the numbers in the
kit's `CouchThrow.swift`): a practice, a solo match against the computer at the start
menu's COMPUTER level, in the scene the attract match is showing. All run on the TV's own
engine through the same `PitchSession` a solo match on the iPhone and the headset plays on
(`startCouchSolo`, the iPhone's solo options with `raising: "auto"`, so raises and
punishment kubbs settle by themselves and the remote never picks an end or places a kubb).
Nothing it plays is sent or kept: the TV has no account. There is no resume of Kubb.

Leaving a match takes two presses. Menu once says "Press Menu again to leave", a second press within
3 s goes back to the start. Practice leaves on the first Menu. These screens are the TV's
alone; an iPad's pitch display has no PRACTICE (an iPad plays the game itself).

Between throws the pitch is drawn on at the iPhone board's calm 30 a second, so the
scene lives (its scenery, the stars, the fire); under Reduce Motion it is drawn only when
something changes.

**The throw is the timed throw** (`TimedThrow`, the web's timed backswing, its
numbers and words: "Apple TV throws the same way", Jamie, 2026-12-14), drawn with the
iPhone's light bar (`ThrowHud` through `DialState.timed`) at 1.5 times its size on the
right of the screen, its words beside it. A faint idle bar stands there on the player's
turn, THROW under it (NEXT BATON or NEXT KUBB while the last throw's flag shows between
two throws of a turn, as on the iPhone's THROW button). The TV's match takes no throw choice: it swings at Standard's speed.

- **Siri Remote.** Click to THROW: the ring drops on its own. Click in the stripes for
  POWER, and the swing starts from where the ring was. Click as the knob crosses the solid
  mark to RELEASE. Too soon is TOO EARLY, nothing in time is TOO LATE, as on the web. The
  clickpad's touches are not read for the throw.
- **Game controller.** A, or the right trigger, is the click. Its time is the controller's
  own event time where that is on the system clock, else the time it arrived.
- **The set-up list** (the owner, 2026-12-05: "You cannot change your aim ... No way to set
  spin"). On the player's turn, in the bottom corner, four rows: AIM, ARC, TILT (SPIN when the
  throw is a kubb) and STAND, each with its value, the chosen row inked. The ring's top and
  bottom (the d-pad's) choose a row, and stop at the ends; its left and right change it:
  AIM to the next standing kubb across the screen, round the ends (the king only when it is
  the shot; an inkast's ring moves 0.5 m across, `stepTarget`), ARC a step lower or higher,
  TILT or SPIN a step either way (`adjustPlan`), STAND 0.25 m along the line (`standStep`).
  Play/Pause (a controller's right shoulder; the left goes back) goes to the next row,
  round from STAND to AIM. The list shows only while nothing is being thrown.
- **Which part of the pad clicked.** The clickpad clicks as one button through
  GameController; the dpad's place at the click says which: 0.6 or more out from the middle
  is the ring's edge on that side (`TVPlay.click`), nearer is SELECT. The focused picture
  also gets the ring's directions and Play/Pause as SwiftUI commands (the window's
  recognizer never sees them: the focus engine takes them first). One click reported both
  ways is taken once (0.12 s), unless the first read a click on the ring as the middle and
  the second names the direction.
- **Clicks.** A click (or A) on the player's turn is THROW; while the ring runs, any press
  is the tap (POWER, then RELEASE). Elsewhere a click moves on: a throw playing, the
  computer's turn, or PLAY AGAIN at the end of a match. The hand-off is a status line for
  2.5 s that asks for nothing (`PitchSession.handoffCues`, the web's 1.33.0).
- **The score box** is small in the top corner (the turn, the kubbs standing, the turn's
  line), so the pitch stays the picture.

**The latency check** (`LatencyCheck`). A TV shows the picture late, and a click judged
on the meter as it is drawn would always be late by that much. Before the first throw on
a TV, the lesson's and a mode's too, the check runs by itself; CHECK THE REMOTE in Settings runs it again. The arm
sweeps past the solid mark 8 times at the throw's 400 degrees a second, and the player
clicks as it crosses. The correction is the median of the last 6 clicks' lateness (the
first two are for the feel), never under 0 or over 250 ms. When the clicks' middle spread
(their median distance from the median) is over 15 ms the card says they were uneven and
suggests the TV's game mode. A click more than 0.4 s from the mark is not counted; too few
counted clicks and the check asks again. The correction is stored on this Apple TV only
(`tv.latency`), and every POWER and RELEASE click is judged at its time less the
correction, before `TimedThrow` makes the throw's samples, and TOO LATE is called that much
later too. THROW is not corrected: it starts the ring, and nothing on the screen is judged. Menu during the check goes back to the start (the check
comes again before the first throw); on its result Menu measures again and a click plays.

**What only a TV can tell.** The simulator has no clickpad or trigger, so these need a real
Apple TV: whether a controller's event time is on the system clock
(the code falls back to the arrival time); how the check feels and what lag real TVs
measure (with and without game mode); and that Menu reaches the play screen through its
focus rather than leaving the app.

## Attract mode

The owner, 2026-12-02: "if you just launch Throwing Wood and have it running with nobody
playing, it just turns into like a kubb screensaver, and we can put the QR code to join in
like the lower left portion of the screen ... you could imagine like a kubb kiosk sitting
there that you can just come up and start playing a game as you wish."

**From launch to a match and back:**

1. **Launch.** The start over a match of the computer against the computer (`AttractMatch`,
   KubbRenderer AttractMatch.swift): the engine on the TV, no server, Pro against Pro
   (`AttractTune.level`), raising automatic, no throw to go, ended by the engine's turn limit
   after 8 turns at the latest (about five minutes). It has the thrower's and end cameras, the
   instant replay of a notable throw and the scene's own sounds, quiet. While the start shows
   it stays on the picked scene; a finished match rests 4 s.
2. **The screensaver.** After a minute with no press or move (`KioskTune.idle`) the buttons
   fade over 0.8 s and the matches go round every scene, with a smaller join card in the lower
   left, the game's name in the top right and a quiet REPLAY while one plays. The card and the
   name move a few points every three minutes (`KioskTune.drift`). Any press brings the start
   back and only that: the screensaver's cover holds the focus, and PLAY ON THIS TV has it
   after. Reduce Motion: no fades and no replays. While PLAY ON THIS TV's page covers the
   match, it waits and is not painted.
3. **The code's pitch** (`KioskPitchKeeper`). While the start shows, the TV waits
   on its pitch, the one it watches or its own (`POST pitches`, `any` and `quick`, no sign-in), as
   its watcher (an observer's `create`, PROTOCOL.md 3a): it has no host until a phone joins. An
   api that refuses is waited out. Its code shows only while it is live, so a dead code is
   never on the screen. When its own dies (not found, refused, not back in 60 s) the TV makes
   another, never two within 15 s, and after each failure waits 15, 30, 60, 120, then 300 s.
   On another screen its socket is closed, and it is joined again on the way back.
4. **Someone scans.** With the app the link opens the pitch in it; without, the web game at
   `play.throwingwood.com/p/<code>` joins in the browser ("A phone without the app"). The
   first person takes the TV to the lobby, the code still on it. They host, and START is on
   their phone.
5. **Everyone leaves.** With nobody connected the TV goes back to the start after 15 s in a
   lobby, five minutes on a winner card and fifteen mid-match (phones lock, and people come
   back), with the time left on the screen; and after two minutes of a lost connection. The
   same holds on a mode's pitch (`DisplayModel.watchMode`). The TV waits on the same
   pitch again.

Every time is in `KioskTune` (Kiosk.swift); `KioskTests` holds each clock with one of its own
and `AttractMatchTests` plays a whole attract match and the next scene's start.

**The settings** (the device's, kept on the TV):

- **Stay on as a kiosk**, On by default (the owner's wish): the screen never sleeps on the start
  screen. Off: attract mode still plays behind the menu and fades to the screensaver, but tvOS
  sleeps the TV as it would any app. A pitch on screen keeps the TV awake either way.
- **Screensaver sound**, Quiet by default: the attract match's knocks at the quiet level, or
  Off. A pitch's match is at full, as before.

Attract mode's two counts go through `KioskEvents.note`: `attract_started` (each time the
menu fades) and `kiosk_joined` (each time a scan takes the TV to a lobby), anonymous counts
like the rest (docs/ANALYTICS.md).

### A phone without the app

`play.throwingwood.com/.well-known/apple-app-site-association` names the app and `/p/*`, so
an iPhone or iPad with the app opens the pitch in it. Without the app the same link is the web
game on that pitch, where a guest can sit and throw at once; in Safari the page offers the app
above the game (`apple-itunes-app` with the pitch's link, on Kubb's pitches; on a mode's
once the App Store's app plays them). Android opens its app where it is installed
(`assetlinks.json`) and the web game elsewhere, as every other phone, tablet and computer does.

## Staying connected

The TV may sit for hours. The screen never dims or sleeps while a pitch is shown
(`isIdleTimerDisabled`), nor on the start screen while "Stay on as a kiosk" is on. When the Apple TV sleeps or the app goes to the background the
pitch connection closes (`OnlinePitch.background`), and on return the app reconnects as the
same watcher. The kit's client reconnects through a dropped connection with the
web's timings. A pitch that ends or expires shows what happened ("No game here", "Taken off
this pitch") with BACK. The remote's Menu on the TV's own pitch brings
the start's buttons up and asks nothing, since nothing is left. In a match on any other pitch
it first asks "Leave this pitch?" (STAY focused, so SELECT or Menu again stays; LEAVE PITCH
leaves).

## Run it

Open `ThrowingWood.xcodeproj`, pick the **ThrowingWoodTV** scheme and the **Apple TV 4K
(4th generation)** simulator, and run. A simulator build plays on this Mac's local pitch
server (127.0.0.1, `PitchEndpoints`), never production; a device build plays on the live
pitch server. Shut the simulator down afterwards (`xcrun simctl shutdown all`).

From the command line:

```sh
xcodebuild -project ThrowingWood.xcodeproj -scheme ThrowingWoodTV \
  -destination 'generic/platform=tvOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## Verify

The UI tests ask what has the focus of the app's own focus system (`TV_FOCUS_PROBE`,
`ThrowingWoodTV/FocusProbe.swift`, Debug only) as well as XCTest, whose `hasFocus` on some
launches says nothing has it, on every element. Start the app with `tvApp()` and read the
focus with `focused(_:in:)`, `focus(_:on:)`, `startFocus(_:)` and `homeFocus(_:)` (PLAY ON
THIS TV's page; Remote.swift), never by
pressing blind from an edge: a focus that is missing, or on the wrong button, must fail.

The kit's tests (`swift test --package-path ThrowingWoodKit --filter ShotReplayTests`) pin
which throws are replayed and that a replay is the throw that was shown, frame for frame,
slower, ending on the recording's last pose, with the match untouched.

`KioskTests` is what the TV is for, on this machine: the web checkout's in-memory pitch server
and api, and Playwright browsers as the phones (`tools/tv-crossplay.mjs`). The TV opens on its
code, read off a screenshot as a camera would; two guests join by it, take a side each, start
and throw with honest swings, and after each action they commit the TV's board must show the
very same hash, across the app going to the background for five seconds; an empty lobby goes
back by itself to the same pitch, and Menu in a match brings the buttons up with BACK TO THE
PITCH, the code unchanged. Its second test
stops the pitch server: no dead code, and a live one once it is back.

```sh
# the web checkout's dependencies and a built site with engine 4.1 (KUBB_STAGE_4=true npm run build there)
KUBB_STAGE_4=true node tools/tv-crossplay.mjs /path/to/throwingwood-web 4482 8987 18593
# in another terminal, with a booted Apple TV simulator
TEST_RUNNER_TV_BROWSER_PEER=18593 \
  xcodebuild test -project ThrowingWood.xcodeproj -scheme ThrowingWoodTV \
  -destination 'platform=tvOS Simulator,id=<udid>' -parallel-testing-enabled NO \
  -only-testing:ThrowingWoodTVUITests/KioskTests
```

`scripts/ui-lane.sh tvOS` starts the helper itself. `TEST_RUNNER_TV_SHOTS=<dir>` keeps
pictures as it goes. The phones here are guests in a browser; before a release, scan the code
with a real iPhone and an Android phone too ("Living-room playtest").

`TVMatchTests` needs no helper: it plays the TV's own match against each bot (Beginner on
the Park, Club on Snow, Pro on Mars) to its winner, clicking on, and practises six throws in
each other scene. XCUITest's presses cannot time a swing, so the Debug build's
`TV_PRESS_ON_PLAN=1` (the headset's `VISION_PRESS_ON_PLAN`) takes POWER at the plan's
backswing and RELEASE on the solid mark's middle; `CouchSoloFirstThrowTests` time the real
clicks. Each match takes one to two minutes on the simulator, the practice about five.

A Debug build's `TV_REPLAY_ANY=1` replays any throw that knocks something down, for review
pictures only.

- `AttractTests` with `TEST_RUNNER_TV_ATTRACT_MINUTES=20` (and `TEST_RUNNER_TV_PITCH_PORT`, the
  helper's pitch port, so the kiosk pitch is local): attract mode left alone, its probe
  logged every minute; from 15 minutes it must have played two matches to their end and
  changed scene, with none given up. It is long and runs only when asked for.

Regenerate the layered icon and the Top Shelf picture with
`swift run --package-path ThrowingWoodKit make-app-icons --tvos`.

### Review pictures (simulator only)

A Debug simulator build reads `TV_REVIEW` and makes a screen with invented names, sending
nothing it would not send anyway: `emotes` puts one at each place over the attract match, the
menu put away (the art from the web's `public/` served on 127.0.0.1:4322).

## Distribution

`scripts/testflight.sh --tvos` (DISTRIBUTION.md "The Apple TV build"). Uploads, tester
groups and review submissions are the owner's.

The team has no Apple TV registered, so there is no tvOS development profile: the TV
archive is built unsigned and signed for the App Store at export, which needs no device,
and the script checks the signed `.ipa` (its bundle id, no `get-task-allow`, and any
entitlement the target declares) before it uploads. The target declares no entitlements
(no associated domains: the TV opens no links). Its layered icon and Top Shelf pictures
are in its asset catalog (`App Icon & Top Shelf Image`), and its Info.plist is
`Config/Info-TV.plist`.

## Living-room playtest (TV and phones)

About twenty minutes: one Apple TV with the TestFlight build, an iPhone with the app, a phone
without it, and an Android phone or a laptop.

1. Open the app and put the remote down. From the couch: is the code readable, and does each
   camera find it at once?
2. Scan with every phone. With the app it opens the pitch in the app; without it the web game
   opens on the pitch, and Safari offers the app above it. Nobody should need an account.
3. The first phone starts the match. Does the TV make it clear whose turn it is and who throws?
   Try for a double: it should play again, slower, under REPLAY.
4. On the host's phone choose Play something else and try each mode, and Kubb again. The TV and
   every phone should arrive together.
5. Lock a phone mid-match, then open it: it should be back in its seat. Scan the TV's code with
   somebody new mid-match: they should be watching.
6. Put the Apple TV to sleep mid-match, throw once, and wake it. It should come back to the
   match by itself.
7. Leave it alone on the start for five minutes: the buttons fade, the matches go round the
   scenes, and the code still scans. With Stay on as a kiosk Off it should sleep as tvOS
   decides.

Note which camera moments felt wrong, which words were hard to read from the couch, and
anything that made a player look at the TV for help and not find it.

# Throwing Wood on Apple TV

The Apple TV app does two things. On a shared pitch it shows the match while the players
throw on their own phones with the iPhone app or the web (the owner, 2026-12-01: "The show
on tv and throw with your phone is exactly right!" and "don't even try the phone as a
controller step. Just make it an observer for the pitch and the players play on their
phone."). That pitch mode, the kiosk and the screensaver's QR code are unchanged: on a
pitch the TV never throws for a person. And the TV plays on its own: practice, and a match
against the computer, thrown with the timed throw from the Siri Remote or a game
controller (the owner, 2026-12-03: "I still want to multiplayer pitch mode (kiosk) but we
can also play on Apple TV"; "Playing on the TV", below). No phone-motion controller. It
changes nothing about how the iPhone app throws.

The start menu gets the same one-time opening as the phone (docs/RENDER.md).
Select, Back or Play/Pause skips it. Focus returns to PLAY.

It is the `ThrowingWoodTV` target and scheme in the iPhone project, tvOS 26 and later,
bundle id `com.throwingwood.app` like the iPhone and visionOS apps (one App Store record).
Everything about the pitch is the kit's: `OnlinePitch` (KubbRenderer) with its controller,
client, engine and board, the same Lua engine as every other client, the renderer's
picture and its scenes, and `PitchAudio` for the knocks. The app adds only its screens.
Those screens and their model live in `PitchDisplay/`, which the iPhone and iPad app also
builds: an iPad opens the same pitch display from Play online (docs/ONLINE.md "An iPad as
the pitch display"). A change to them is a change on both; `DisplayPlatform.swift` holds
what differs (the device's name in the words, the remote's commands, the iPad's scale).

## The screens

- **Start: Home** (4.0, the web's wide Home; `TVHome.swift`, an Apple TV only). The shown
  mode's scenery over the whole screen, and inside the safe area one bar (the logo; Pitches,
  PLAY and You in an ink pill; the chips or SIGN IN, and the gear), the greeting, the mode's
  picture with an arrow either side, its card at the bottom left and the ways more to play at
  the bottom right. Focus starts on the big button. Kubb's PLAY starts at once in the last
  scene against the last bot, and CHANGE opens the scene picker; another mode's opens its
  setup card, and CHANGE its bot. Kubb's tiles are Play a friend (a pitch this TV hosts),
  Practice and Watch bots (the match under the menu, until a press); a mode's is How it
  plays. Left and Right on the picture change the mode, round the end: the arrows are
  focusable edges that hand the focus back (`DisplayStart.turned`). Select on it lists every
  mode. A brand-new player's locked mode has the lock and the line and no PLAY. The picked
  mode is kept on the TV (`home.mode`). Menu on Home is the system's, on Pitches it goes back
  to PLAY. The TV has no Locker or Badges tab. `HomeModesRemoteTests` walks to every button
  with the arrows alone. An iPad's pitch display has no Home: it opens on Pitches.
- **Pitches** (3.0, the Pick a pitch board; the bar's tab on a TV, the start on an iPad). One plate over a match of
  the computer against the computer. The head says "Pitches" big; on its right (on a TV in the bar instead), with
  no box, your face and name when signed in (it opens Settings) or a plain "Sign in"
  (the code card, "Signing in" below), both only while `social.accounts` is on, then the
  gear, which opens Settings (the kiosk's two settings, "Attract mode" below, SOUND, and on
  a TV CHECK THE REMOTE with the lag it last measured). The left column is the filters as a
  list (`PickFilter.tv`: All, By scene and the rest; Yours, Following and Played on only
  when signed in; never Near me), the chosen one an ink pill, then NEW PITCH (the go
  button, focused first on an iPad) and "Enter a code". On the right, the list:
  the Backyard first, then the api's pitches (`PickList`, the iPhone's, owned
  by `DisplayModel` and polled only while the menu shows), couch-size rows, each the
  scene's picture, a bold name, a muted line and its word: HOST on a pitch you made
  (signed in, one of the account's lasting pitches), WATCH on every other. The TV never
  joins a pitch as a player from the list. SHOW 20 MORE pages on; loading, failed (Try
  again), empty and signed-out states say so in the list. By scene shows the scenes as
  tiles. There is no search field on the TV. Focus lifts a row: a white fill, a thick ink
  line, a hard shadow and a slight scale. The remote moves the focus; SELECT presses.
  After 20 s with no press the menu fades to the screensaver (and an open scene picker
  closes with it).
  versions.json's `openGames` switch off hides the filters and the list and stops its
  requests (the web's docs/VERSIONS.md): the Backyard, NEW PITCH and Enter a code
  stay, and a code still watches.
- **Scene first.** NEW PITCH, Home's CHANGE and Practice and the Backyard's row each open the scene picker
  before anything else: the nine scenes as pictures in three labelled rows (Everyday,
  Demanding, Unreal), the last scene picked on this TV focused, the scene's line beside them
  and the go button with its name ("START ON SNOW", "PLAY SNOW", "PRACTICE ON SNOW"). PLAY
  carries WHO YOU PLAY, the bot's level (Beginner, Club, Pro Bot; kept on the TV, Beginner at
  first, as on the web and the iPhone; a Kid level kept by an older build reads as Beginner). SELECT on a picture goes on with
  it; Menu goes back to the start. A pitch started here takes the picked scene as soon as
  its lobby is the TV's (`DisplayModel.pendingScene`).
- **Hosting** (the lobby, the Devices board). The TV takes the screensaver's pitch when it
  is live and nobody has joined it (it is exactly such a pitch), else makes a fresh pitch
  (a 12 character code, `PitchLink.fresh`) by joining it as a player with `create`, as the
  other clients make one. **3.0, while `social.pitches` is on:** the pitch is a Quick Pitch
  the api makes (`POST pitches` with `quick: true`, no sign-in; `DisplayModel.makeQuick`),
  in the picked scene with no name (it goes by its tag; web #408), as the web's guest START
  A PITCH; a code the TV made itself would be a 2.0 pitch. Its scene is fixed when it is
  made, so the screensaver's pitch is taken only when it is in the scene picked. An api
  that will not make one says why on the start screen (`MakeWords.said`). Over the scene's own picture, the left plate is the web's 3.1 lobby (`LobbyWords`): the
pitch's name big (a revision 3 pitch's generated name), one ink pill of facts ("Snow ·
Invite only · PIN · #TAG"), and Team A on marigold and Team B on violet (the TV is nobody's
Us). Each seat is a card, two a row: a person's king ringed in its side's colour (a
signed-in player's avatar from their card, a guest an outline), name, "host", "away" or
their throw; a bot as "Club Bot" with its level's king and "bot"; an empty side's "<Level>
Bot" with "plays if nobody joins" (the bot that will play it; SELECT picks its level). An
open seat is dashed: the host's "Add a bot", else "Open seat" where a side has no people.
"Watching: …" names who watches, and is not there when nobody does. The host's open seat on each team adds a bot ("Computer players", below); the link LEAVE PITCH, with START (the go button)
  bottom right, which takes the focus as soon as a match can start; the line above it says
  what START will do. The right plate is the join card: the QR code, the code in fours and
  "Scan to join with your phone", then the PIN (below).
- **The PIN** (2.1.2, the Pin board's frame 5). Under the QR code: "FROSTY LANTERN · JOIN
  ON YOUR PHONE", "PIN 4827" big and "Scan the code, then type the PIN.", with SHOW PIN /
  HIDE PIN for the host (this TV's alone, never sent; hidden it reads "PIN · · · ·" and
  "Scan the code, then ask for the PIN."). The TV has no keyboard worth typing on, so ADD A
  PIN and NEW PIN pick four numbers on the TV (`TVPinState.fresh`: never the last PIN, never
  all one digit or a run), sent as the host's `pin`; CLEAR PIN takes it off. They show only where the lobby may
  change the PIN (`OnlinePitch.canSetPin`), so never on a 3.0 pitch, whose PIN is fixed when
  it is made: every pitch NEW PITCH makes now. All three are
  revision 3 only (`OnlinePitch.setPin` sends nothing on revision 2). The TV never asks for a
  PIN: a pitch with one that it is asked to watch says "This pitch has a PIN. Watch it from
  a phone." and goes back.
- **The TV joins as a guest.** Even signed in, the TV is a screen, not a player: on a
  revision 3 pitch (only once `social.pitches` is on, `DisplayModel.socialOn`) it joins
  with no card (`PitchCards` that never return one), so it can read the pitch's name, the
  players' cards and the PIN. With the switch off it joins as revision 2, byte for byte as
  2.0.0 does.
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
- **The winner card.** "<Team> wins" with the engine's line, LEAVE PITCH, and, when this
  TV is the pitch's host, NEXT GAME, which starts the next match with the same
  people on the same teams at once (`backToLobby` with `again`, which the TV, the host,
  answers with its START; docs/ONLINE.md "Play again, and a pitch's games"). A phone's PLAY AGAIN
  or NEXT GAME does the same. The lobby shows tonight's score; there is no games list or
  REPLAY of a Kubb pitch on the TV. A mode's history plays its finished games again there,
  under the TV's own plain buttons.
- **A mode's code** opens in its game, to watch: the TV asks the api what a code plays
  (`PitchDoor`, the phone's too), and an api that does not answer opens Kubb. Only a
  signed-in player with the mode may watch one (the pitch server's rule), so the TV says
  what is missing. A TV that was thrown on before 4.0 lists the modes from the start.
- **Enter a code.** Twelve boxes in three fours over a hidden field (the TV keyboard comes
  up underneath), "The twelve letters on a friend's pitch card.", and WATCH, which lights
  once the code reads (`JoinCode.read`). There is no PIN step; Menu closes it. WATCH, here
  or on a row, joins as an observer (`role: "observer"`, a member id of its own), sees the
  lobby read-only between matches and the match as above.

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
A signed-in solo match keeps a temporary recording for badges and chips. At the
end, only the account present when that match began can receive its result.
The TV sends the complete match through the phone's solo recording queue, with
client `tvos` and `forAccount`. Each rematch starts a fresh recording. A failed
send can retry when that account returns. Practice, watching, guest games and
abandoned matches earn nothing. There is no resume on the TV.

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

**From launch to a kiosk match and back:**

1. **Launch.** The start menu over a match of the computer against the computer, full screen
   (`AttractMatch`, KubbRenderer AttractMatch.swift): the engine on the TV, no server, Pro
   against Pro (`AttractTune.level`), raising automatic, no throw to go, ended by the engine's
   turn limit after 8 turns at the latest. It is a `PitchSession` as a solo match is, watched as
   the TV watches a pitch, so it has the same thrower's and end cameras, the instant replay
   of a notable throw (the match waits for the replay) and the scene's own sounds, quiet
   (the mix at 0.35, `TVModel.quietLevel`). A finished match rests 4 s and the next starts on
   the next scene, Park, Beach, Camping, Tournament, Court, Snow, Black & White, Techno, Mars
   and round again. A match runs one to eight minutes, about five (eight seeds measured: without the
   limit biting, Pro against Pro ran up to 24 minutes, so it is 8 turns). At the same time the TV
   makes the kiosk's pitch (below).
2. **The screensaver.** After 20 s with no press on the remote (`KioskTune.idle`), never while the
   sign-in code waits for a phone (`KioskFront`), the menu
   fades out over 0.8 s, and only the match remains, with in the lower left a small paper card:
   "Play now", the pitch's QR code and `play.throwingwood.com/p/<code>` under it; the game's name
   small in the top right; a quiet REPLAY in the top left while a replay plays; nothing else.
   The card and the name move a few points every three minutes (`KioskTune.drift`), are on
   the paper colour rather than white, and every scene in turn takes the screen. Any press
   (SELECT, a direction, Play/Pause, Menu) brings the menu back at once, and only that: the
   screensaver's cover holds the focus, so the first press never presses a menu button. Reduce
   Motion: no fades and no replays.
3. **The kiosk's pitch.** While the start screen shows the TV keeps one invite-only pitch
   open, made as START A PITCH FOR THIS TV makes one (a fresh 12 character code, joined as a
   player with `create`, so the TV is its host with no side; with `social.pitches` on, a
   Quick Pitch the api makes in the TV's last scene, and an api that refuses, thirty an hour
   from one network, is waited out as a pitch that died, `KioskPitchKeeper.makeFailed`;
   a Quick Pitch ends 24 hours after the last person leaves). Its code is shown only while
   the pitch is live (its lobby, the TV its host); while it connects or reconnects the card is
   not there, so a dead code is never on the screen. The same pitch is kept across fades and
   matches for as long as it lives (the TV's connection keeps it: the pitch server wipes a
   pitch only 30 days after everyone has gone). When it dies (not found after the server
   forgot it, refused, a connection that has not come back in 60 s) the TV leaves it and makes
   another, never two within 15 s, and after each failure waiting 15, 30, 60, 120, then 300 s
   (`KioskPitchKeeper`), far under the server's 30 new pitches a minute from one address; a
   server that wants a newer build is asked again after half an hour. On another screen (an
   open game, a pitch by hand) the kiosk pitch's socket is closed and it is joined again as
   the same member on the way back.
4. **Someone scans.** A phone with the app opens the pitch in the app (the universal link);
   a phone without it opens the web game at `play.throwingwood.com/p/<code>` (see "A phone without
   the app" below). As soon as a person is on the pitch the TV shows its lobby, the QR code
   still on it for a second player.
5. **The match starts by itself.** Nobody holds the remote at a kiosk: once a person has
   taken a side, "The match starts in 20" counts down over the lobby (`KioskCountdown`). It
   starts again from 20 whenever the lineup changes (someone joins, changes side or leaves, a
   computer player is added), waits while someone on a side is away, and is gone while nobody
   is on a side. START on the remote starts it at once. At 0 the TV presses START: an
   empty side plays the computer at the lobby's level (Club unless the host picked another),
   and a second person who took the other side plays it instead. Phones may add computer
   players from their lobby where the app allows it.
6. **After the match.** The winner card, with NEXT GAME from the remote, and PLAY
   AGAIN and LOBBY on every player's phone (engine 1.13.1): PLAY AGAIN starts the next match
   at once, LOBBY goes back to the lobby, where the 30 s rematch countdown runs. With nobody
   pressing anything, a minute after the winner card the TV goes back to the screensaver
   (`KioskWatch`); the line on the card says when.
7. **Everyone leaves.** With no person connected, the TV goes back to the screensaver after
   two minutes mid-match ("Everyone has left. Back to the screensaver in 1:45.") and after
   15 s in the lobby or on the winner card. Going back, the TV leaves that pitch (a phone still
   on it becomes its host) and the screensaver gets a fresh one, so the next person never
   finds someone else's teams. A kiosk pitch whose connection is lost for two minutes is given
   up the same way.

Every time is in `KioskTune` (Kiosk.swift); `KioskTests` holds each clock with one of its own
and `AttractMatchTests` plays a whole attract match and the next scene's start.

**The settings**, on the start menu under the buttons (the device's, kept on the TV):

- **Stay on as a kiosk**, On by default (the owner's wish): the screen never sleeps on the start
  screen. Off: attract mode still plays behind the menu and fades to the screensaver, but tvOS
  sleeps the TV as it would any app. A pitch on screen keeps the TV awake either way.
- **Screensaver sound**, Quiet by default: the attract match's knocks at the quiet level, or
  Off. A pitch's match is at full, as before.

Attract mode's two counts go through `KioskEvents.note`: `attract_started` (each time the
menu fades) and `kiosk_joined` (each time a scan takes the TV to a lobby), anonymous counts
like the rest (docs/ANALYTICS.md).

### A phone without the app

Today (web 1.22.1, 2026-12-02): `throwingwood.com/.well-known/apple-app-site-association`
answers with the app's id and `/p/*`, so an iPhone with the app opens it on the pitch.
An iPhone without the app gets the web game at `/p/<code>`, which joins the pitch in the
browser and offers its lobby (join Team A or B), and so can play there and then. The page
has no Smart App Banner (`apple-itunes-app`) and no App Store link or line: nothing on it
tells an iPhone owner the app exists. That is a change for the web repository.

## Signing in

From 3.0, while versions.json's `social.accounts` is on, the TV signs in by a code a phone
confirms (Jamie, 2026-12-10: "bring accounts to Apple TV which we should do"; the web's
backend/api/API.md "Signing in a TV"). SETTINGS, SIGN IN THIS TV asks the api for a code
(`POST account/tv`) and shows it in two fours with a QR code of
`play.throwingwood.com/tv/#<code>`; a signed-in phone opens that page and confirms. The
TV polls (`POST account/tv/poll`, every 5 seconds with a secret only it holds) and takes a
session of its own, kept in the Keychain (`DisplayAccount`, `TVSignInModel`). A code lasts
ten minutes; SHOW A NEW CODE asks for another. SETTINGS then says whom it is signed in as,
with SIGN OUT (this TV only). About, beside DONE at its foot, has the version and
Baseball's credit (`AboutWords`).

Selecting the signed-in name in the bar opens a read-only profile card (`TVProfileCard`):
the face, the name, the tag, the three numbers (games, won, pitches; `YouTabWords.numbers`)
and the badges' strip of the newest coins, as the iPhone's You tab shows them.
The TV uses the same served badge list and icon fallback as the phone. It has no
Locker, Shop, EDIT or SHARE; DONE or Menu closes it, and SIGN OUT stays in SETTINGS.

Signed in, Pick a pitch shows Yours, Following and Played on, and a lasting pitch the
account made is a HOST row (a PIN does not leave it off). SELECT takes its record from the
account's pitches, asking for them again when the pitch is newer than the TV's copy (made
on a phone while the screen showed, or the first ask failed), and hosts it here: the TV joins first, so it hosts, with the pitch's fields
fixed and its PIN carried as the maker's (PROTOCOL.md 4d). The TV still joins as a guest
(no card: it is a screen, not a player), and it makes only Quick Pitches. Hosting a Quick
Pitch signs the TV out first, since a Quick Pitch is anyone's in the room; hosting one of
your own keeps it signed in (Jamie, 2026-12-10). One sign-in at a time: a TV signed in
somewhere else ends this one's session, and its next call (`401 signed-out`) signs it out.
An iPad's pitch display never shows any of this: the iPad app signs in its own way.

## Hosting against the protocol as written

Nothing in the protocol or the server changes. The pitch server makes the first **player**
on a pitch its host, and an **observer** can neither make a pitch (an observer's join to a
code nobody has used is refused `no-pitch`) nor ever be host (PROTOCOL.md sections 3, 3a
and 4). So the TV that starts a pitch joins as a player and never takes a side: a member
with no team. That makes it the host, which is what the room needs:

- The host starts matches. START on the TV is the lobby's START, with the lineup and
  checks the engine makes (`lineup`, `startCheck`). The host runs no engine check on itself,
  so the match plays on the TV's engine; every phone must carry the same major.minor, as on
  any pitch.
- A lineup with one team empty plays the computer on that side (the engine's lineup `cpu`),
  so one phone is enough for a match: one person on Team A and nobody on Team B starts a
  match against the computer, and the TV throws for it. The computer's throws are the
  host's, as for any computer side: the TV makes them, through the kit's controller,
  exactly as an iPhone host does. That and the computer players below are the only acting
  the TV ever does, and they need no input.
- NEXT GAME is `backToLobby` with `again`, which the TV answers with START.
  Computer players stay in their seats.

## Computer players

The owner, 2026-12-02, after hosting on a real Apple TV: "we need the apple tv app to have
the ability to add computer players to a side so it works even for a person to do 1 player
versus computer ... Allow it multiple times so you could add multiple computer players to
either side." The TV host has the iPhone host's computer seats (AGENTS.md "Computer
players", docs/ONLINE.md), through the same kit calls (`OnlinePitch.addComputer`,
`seatLevel`, `moveSeat`, `removeSeat`) and so the same lobby writes and engine reducers.
Nothing in the protocol or the server changes, and the TV decides no rule of its own.

- **Add a bot**, the dashed open seat last on each team: a computer player last in that
  team's order, at Club, shown as "Club Bot" with its level's king (the Words board's
  "<Level> Bot"). Press it again for another. A team holds six, people and computers
  together (the engine's `TEAM_MAX`); a full team has no open seat.
- **A seat's card.** Move the focus onto a computer player and press SELECT: Play at
  Beginner, Club or Pro (the engine's seat levels; the one it plays at says "(now)"), Move to
  Team A or B while that team has room, Remove, Cancel. On a Kid pitch (an engine 1.13
  pitch a 2.0 host made) the levels are not offered, as on the iPhone (every computer plays
  as Kid).
- **The Computer row**, under Scene, is the iPhone's: "An empty side plays as" (Beginner,
  Club, Pro) while one side has nobody, else no row. Since 2.1 a pitch never offers Kid and
  has no Kid match switch: Kid mode is gone from the apps.
- **What START does**, in the line beside it (`TVLobbyWords.startLine`, held by the kit's
  tests): "The computer plays Team B at Club." for an empty side; "The TV throws for the
  computer players. Everyone else throws from their phone." with computer players on the
  teams; "Everyone throws from their phone." with people only. A match needs at least one
  person (the engine's `startCheck`, "A match needs at least one person."): computers on
  both sides with only watchers is not a match the engine starts, so START stays off
  and the line says so, with "Join a team on your phone." (`OnlinePitch.lineupRefusal`).
- Phones that join later take a side as on any pitch, beside the computers, while it has
  room.

The remote: the teams are focus sections, so the focus moves within a team before it leaves
it, and DOWN from either team's last seat lands on START (its row is a focus
section the screen's width). A computer player's card draws its own focus (a thicker ink
line and a lift) instead of the system's halo, which covered the rows round it. So does every other
button on the TV: none uses `.buttonStyle(.plain)`, whose focus is the system's glass lift,
which looked foreign over the game's own drawing (the owner, 2026-12-04). They take
`BareButton`, and each draws its focus in the game's style (a thicker ink line, the hard
shadow, a small lift).

The pitch server's host rule (the hardened server of 2026-12-02: a host who plays no side may
act only while some side is the computer's or has none of its people connected, a computer
seat beside people counting) lets the TV throw for a computer player on a side whose people
are all connected: a match with any computer seat in it is always open to the host.

Notes for the web repository (nothing here needs a change; these are what a sideless host
makes awkward):

- If the TV sleeps or loses its connection for more than the host grace (15 s), the host
  passes to the earliest-joined connected phone, as PROTOCOL.md section 4 says; the TV comes
  back as the same member, a player with no side, and is no longer host. START and PLAY
  AGAIN HERE are then on the new host's phone.
- The host acts for players who have gone. A sideless TV cannot throw for an absent phone
  (it has no controls), so a match with a player away waits for them to come back, or for
  the host to pass to a phone.
- Phones list the TV as a lobby member with no team (its own generated name, "host"). The
  web's lobby could one day word a sideless host as "the screen", but nothing breaks.

## Staying connected

The TV may sit for hours. The screen never dims or sleeps while a pitch is shown
(`isIdleTimerDisabled`), nor on the start screen while "Stay on as a kiosk" is on. When the Apple TV sleeps or the app goes to the background the
pitch connection closes (`OnlinePitch.background`), and on return the app reconnects as the
same member: the same player id and key (Keychain) for a pitch it made, the same observer id
for a pitch it watches. The kit's client reconnects through a dropped connection with the
web's timings. A pitch that ends or expires shows what happened ("No game here", "Taken off
this pitch") with BACK. The remote's Menu leaves the pitch, but first asks "Leave this
pitch?" (STAY focused, so SELECT or Menu again stays; LEAVE PITCH leaves) where leaving loses
something: a pitch this TV hosts, in its lobby or match (the host passes to a phone and the TV
cannot take it back), and any match under way until its winner card (`TVModel.asksBeforeLeaving`).
A status card leaves at once; the start screen and the screensaver never ask. Where this build
must update, the TV says where: "Update it in the App Store on this Apple TV." (`TVWords`).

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
focus with `focused(_:in:)`, `focus(_:on:)` and `homeFocus(_:)` (Remote.swift), never by
pressing blind from an edge: a focus that is missing, or on the wrong button, must fail.

The kit's tests (`swift test --package-path ThrowingWoodKit --filter ShotReplayTests`) pin
which throws are replayed and that a replay is the throw that was shown, frame for frame,
slower, ending on the recording's last pose, with the match untouched.

The cross-play test plays a real match on this machine. The TV hosts a pitch on the web
checkout's in-memory pitch server and api, a Playwright browser joins Team A and throws
every throw of its side with an honest swing, and the TV plays the computer's side as the
host. After each action the browser commits, the TV's board must show the very same hash.
Midway the test sends the app to the background for five seconds (the remote's Home, as
the Apple TV sleeping) and brings it back: it must rejoin as the same member and show the
next action at the browser's hash. At the winner card it presses NEXT GAME and
expects the lobby. Everything is on 127.0.0.1.

```sh
# the web checkout's dependencies and a built site (node tools/build.mjs there)
node tools/tv-crossplay.mjs /path/to/throwingwood-web 4422 8897 18553 [--resign-after 16]
# in another terminal, with the Apple TV 4K (4th generation) simulator
TEST_RUNNER_TV_BROWSER_PEER=18553 TEST_RUNNER_TV_SITE_PORT=4422 TEST_RUNNER_TV_ACTIONS=12 \
  xcodebuild test -project ThrowingWood.xcodeproj -scheme ThrowingWoodTV \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (4th generation)' -parallel-testing-enabled NO \
  -only-testing:ThrowingWoodTVUITests/CrossplayTests
```

One helper lasts about 30 launches in a clock hour: the api makes 30 Quick Pitches an hour
for one network, the local one too, and each launch takes one for the screensaver. After
that the screensaver has no join code and NEW PITCH says it couldn't make the pitch. Start
the helper again before a long repeat (`scripts/ui-lane.sh` starts one for each suite).

`TEST_RUNNER_TV_COMPUTERS=B,B` (or `A,B,B`) has the TV add those computer players with the
remote once the browser is on Team A, so the browser plays against (or beside) computers the
TV runs, every action still at the browser's hash. `LobbyComputersTests` needs only the
helper's pitch server: it adds a computer to Team A and six to Team B with the remote,
checks that the sixth takes the Add a bot seat away and that START stays off with computers alone,
opens a seat's card, sets Pro and removes it. The kit's `ComputerSeatLobbyTests` hold the
same rules without a simulator (a sideless host to six a team, the seventh refused, a
sideless host running computers on both sides beside one phone, hash for hash, and the
seats kept through `backToLobby`).

`TVMatchTests` needs no helper: it plays the TV's own match against each bot (Beginner on
the Park, Club on Snow, Pro on Mars) to its winner, clicking on, and practises six throws in
each other scene. XCUITest's presses cannot time a swing, so the Debug build's
`TV_PRESS_ON_PLAN=1` (the headset's `VISION_PRESS_ON_PLAN`) takes POWER at the plan's
backswing and RELEASE on the solid mark's middle; `CouchSoloFirstThrowTests` time the real
clicks. Each match takes one to two minutes on the simulator, the practice about five.

`TEST_RUNNER_TV_SHOTS=<dir>` saves screenshots as it goes (start, hosting, the match every
few seconds, a replay, the winner card); with `--resign-after N` and
`TEST_RUNNER_TV_UNTIL_OVER=1` the browser resigns after N actions so the winner card shows.
A Debug build's `TV_REPLAY_ANY=1` replays any throw that knocks something down, for review
pictures only. Stop the browser helper with Ctrl-C and start it again for every run.

Attract mode and the kiosk run on the same helper (its pitch server and browsers; the
browser half takes more phones, `POST /join?code=&side=B&slot=2`, `POST /leave?slot=`, a pitch
server that dies and comes back, `POST /restart`, and a pitch of its own to watch, `POST
/host`). Each test below launches the app on its own; give each the helper's peer port as
above (`TEST_RUNNER_TV_BROWSER_PEER`), and restart the helper between runs:

- `KioskTests`: the menu fades after about 20 s; the screensaver's QR code, read from a
  screenshot, is the live pitch's link; a press brings the menu back and presses nothing; a
  phone on Team A takes the TV to the lobby, the countdown starts the match, the computer
  plays Team B, every action at the browser's hash; the phone leaves and two minutes later
  the screensaver has a new code; two phones, the second joining during the countdown, which
  starts again, and plays Team B; the pitch server stopped and started empty: the code goes
  within seconds and a new one comes back, and a phone joins it. About 8 minutes.
- `RemoteTests`: from the screensaver, hosting by hand (the screensaver's pitch, no countdown,
  START from the remote), the open games list, and watching a pitch by its code.
- `AttractTests` with `TEST_RUNNER_TV_ATTRACT_MINUTES=20` (and `TEST_RUNNER_TV_PITCH_PORT`, the
  helper's pitch port, so the kiosk pitch is local): attract mode left alone, its probe
  logged every minute; from 15 minutes it must have played two matches to their end and
  changed scene, with none given up.

Regenerate the layered icon and the Top Shelf picture with
`swift run --package-path ThrowingWoodKit make-app-icons --tvos`.

### Review pictures (simulator only)

A Debug simulator build reads `TV_REVIEW` and makes a screen with invented names, sending
nothing it would not send anyway: `home` (Pick a pitch with five invented
pitches, the first row focused), `code` (Enter a code with "K7M" typed), `picker` (PLAY's
scene picker), `lobby` (NEW PITCH on Snow with two people on Team A, a pitch name
and PIN 4827; needs a local pitch server through `PITCH_DEV_PORT` and `SOCIAL=pitches`) and
`emotes` (one at each
place over the attract match, the art from the web's `public/` served on 127.0.0.1:4322). For example:

```sh
SIMCTL_CHILD_TV_REVIEW=lobby SIMCTL_CHILD_SOCIAL=pitches SIMCTL_CHILD_PITCH_DEV_PORT=8897 \
  xcrun simctl launch <udid> com.throwingwood.app
xcrun simctl io <udid> screenshot /tmp/tv-lobby.png
```

The lobby's people, name and PIN are the kit's review hooks (`OnlinePitch.reviewLobby`,
`reviewPin`), which change only what this TV shows.

## Distribution

`scripts/testflight.sh --tvos` (DISTRIBUTION.md "The Apple TV build"). Uploads, tester
groups and review submissions are the owner's.

The review notes and What to Test for 1.8.0 are [store/REVIEW-NOTES.md](store/REVIEW-NOTES.md):
how a reviewer plays with only their own phone and the TV (the address typed into Safari,
so an older iPhone app on the phone does not take the link), the computer on the empty
side, and why the start screen stays awake.

The team has no Apple TV registered, so there is no tvOS development profile: the TV
archive is built unsigned and signed for the App Store at export, which needs no device,
and the script checks the signed `.ipa` (its bundle id, no `get-task-allow`, and any
entitlement the target declares) before it uploads. The target declares no entitlements
(no associated domains: the TV opens no links). Its layered icon and Top Shelf pictures
are in its asset catalog (`App Icon & Top Shelf Image`), and its Info.plist is
`Config/Info-TV.plist`.

## Living-room playtest (TV and two phones)

About fifteen minutes. One Apple TV with the TestFlight build, two iPhones with the iPhone
app (or one phone and a laptop browser).

1. On the TV, choose **New pitch**, then a scene. Check from the couch that the QR code,
   the code and the address are readable. (The TV's lobby does not list the TV itself; the
   phones' lobbies show it as a member with no team.)
2. Scan the QR code with the first phone. It opens the pitch in the app; pick Team A. Watch
   the name appear on the TV. Press **Start match** with only one phone in: the computer
   plays Team B. (Or first press **Add computer** on Team B once or twice: the TV runs each
   computer player.) Throw a few batons and watch each throw follow on the TV, and the score bug
   change when a base kubb falls. Is the TV's picture clear across the room?
3. Leave the match (the phone's menu, Resign) and on the TV choose **Next game**. Join
   with the second phone on Team B. Start. Hand the phones back and forth between turns:
   does the TV make it clear whose turn it is and who throws?
4. Try for a double. When two kubbs go down at once, the TV should play the throw again,
   slower, under REPLAY. Is the replay worth the wait, and too long or too short?
5. Put the Apple TV to sleep mid-match from the remote (hold the TV button, Sleep), throw
   once on a phone, and wake the TV. It should come back to the match on its own within a
   few seconds. Note whether the phones had to start the next match themselves.
6. Leave the TV on the winner card for ten minutes. The screen should not dim.

Tell the owner's notes which camera moments felt wrong, which words were hard to read from
the couch, and anything that made a player look at the TV for help and not find it.

## Kiosk playtest (TV and two phones, one without the app if you can)

About twenty minutes, on the real TV.

1. Launch Throwing Wood and put the remote down. Watch the menu fade after about 20 s. Is the
   fade too soon, too late, too slow? Is the match behind it worth watching from the couch,
   and is the quiet sound right for a room (Screensaver sound: Quiet or Off)?
2. Watch for five minutes or more: a match should end, rest a moment and the next start on
   another scene. Do the replays read without a label bigger than the small REPLAY? Does
   anything on the screen look like it would mark the panel if left for a day?
3. Scan the QR code from where people would stand. Does the camera find it quickly at that
   distance? With the app: does it open the pitch? Without the app (Safari): note what the page
   offers, and whether you would have known to get the app.
4. Pick Team A on the phone and put it down. The TV should show the lobby and "The match
   starts in 20", then start with the computer on Team B. Throw a few batons.
5. Start again from the screensaver with two phones: the second joins during the countdown and
   picks Team B. The countdown should start again from 20 and the match have no computer.
6. Mid-match, put both phones away (lock them). After two minutes the TV should go back to the
   screensaver with a new code. Scan it: it must work.
7. Play a match to its end and do nothing: a minute on the winner card, then the screensaver.
8. With the menu up, set Stay on as a kiosk to Off and leave the TV: it should sleep as
   tvOS decides. Set it back On.

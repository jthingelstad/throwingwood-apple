# A pitch is a link

Pick a pitch → NEW PITCH makes a random code (from 3.0, the api makes it:
"Making a pitch" below). Pick a pitch (3.0 polish) is the home: the Backyard and one
ranked list of pitches; docs/RENDER.md "Home: Pick a pitch" and "Pick a pitch" below. The lobby displays the
canonical HTTPS link, Copy and the system share sheet. JOIN WITH A CODE accepts
the same link or its code. Both paths pass a PitchLink to the same entry point.
A pitch link (`https://play.throwingwood.com/p/<code>`, the game's host since the owner's
choice of 2026-12-04; `https://play.throwingwood.com/p/<code>`, which earlier builds gave, is
still read and redirects in a browser) opens the app where it is installed
(`applinks:play.throwingwood.com` and `applinks:throwingwood.com`, `onOpenURL`;
docs/UNIVERSAL-LINKS.md), and the web game in a browser where it is not.

### Arriving (2.1.2, the Arriving board; the web's #342)

- **Join with a code** (`JoinCodeRows`, `JoinCode`, `JoinWords`): from 3.0 polish a code
  or link typed in Pick a pitch's field joins at once (`FieldIntent`); JOIN WITH A CODE
  stays where a pitch is not found, one screen that takes the whole code as the host read it
  out ("k7q2 xbm4 9hft": spaces, dashes and capitals left out) or a pasted link (the code
  after `/p/`, whatever text comes with it). It shows "Pitch K7Q2XBM49HFT" as soon as it
  reads as one, and JOIN opens that pitch. A pitch link with more (`?observe=1`, one game's
  `#n`) is taken as it is. Anything else says "No pitch with that code. Check the letters,
  or paste the whole link." under the field, once the field is left or JOIN pressed, and
  keeps the letters. CANCEL goes back to where it was opened. A pitch's not-found card
  offers it as JOIN ANOTHER.
- **The welcome** (`WelcomeCard`, `WelcomeWords`; the 3.0 polish's Join board, "Signed
  out: play as a guest"; the web's src/ui/welcome.js): a device that has never thrown (no
  `pitch.throwsMade`, the web's `firstVisit`), arriving to play on someone else's pitch,
  sees the pitch first in the lobby's place, under BACK (home): its scene's picture, its
  name, and its line ("Beach · PIN · Sam playing": the scene, the lock on a pitch with a
  PIN, who is on a side, else "<host>'s pitch"; `WelcomeWords.line`, the same head as the
  PIN card's, `ArrivingHead`). Then "Jump in as a guest?" over your face and the name the
  game picked ("A name we picked for you."), PLAY AS GUEST as the one go (the lobby), and
  while accounts are on SIGN IN with "Sign in to keep this game, earn badges and follow
  <pitch>." under it: signing in comes back here and joins again with the card
  (`OnlinePitch.joinSignedIn`), where the welcome says "Jump in?" over your profile's name
  ("Your profile's name.") and PLAY. The quiet foot keeps JUST WATCH (the same pitch as an
  observer) and HOW TO THROW. The host who made the pitch, an observer and a device that
  has thrown go straight to the lobby; arriving mid-match, the match takes the screen. A
  simulator review shows it with `FIRST_VISIT=1`.
  A game mode's pitch has it too (`ModeWelcomeCard`, given to `ModeGameView`): the mode's
  picture, name and place at its head, and no side is taken until PLAY
  (`BaseballPitch.welcoming`). SIGN IN leaves the mode and comes back to the same pitch.
  Whoever a host brings along with PLAY SOMETHING ELSE is not welcomed again, in Kubb or
  a mode.
- **Sharing** (`SharePitchSheet`, `SharePitch`; the Join board, "The owner shares"; the
  web's src/ui/share-pitch.js): SHARE in the lobby opens a short sheet, "Share Kelp Cove"
  ("Share this pitch" for a Quick Pitch or one with no name), the message as it goes
  ("Come throw some wood on Kelp Cove." and the link with no scheme) and SHARE, the system
  share sheet with the message and the link. For the owner of a pitch with a PIN (the
  record's `mine`, else the host while there is no record) one box, "Let the link skip the
  PIN", on by default: on, the PIN rides in the link's fragment (`#pin=4821`, never shown
  in the box), which never reaches a server or a link preview, and the note says anyone
  with the link gets in; off, "They will need the PIN from you." Anyone else on a pitch
  with a PIN reads "They will need the PIN from <maker>." A link opened with `#pin=` joins
  with those digits once, when the pitch asks (`linkPin`, `SharePitch.pin(in:)`); a wrong
  one shows the PIN card as any other. Review: `SHARE_REVIEW=1` beside `ONLINE_REVIEW=host`
  (and `PIN_REVIEW=host` for the box).
- **A dead link** (`GoneCard`, `GoneWords`; the Join board, "A dead link"; the web's
  src/ui/gone-pitch.js): a pitch the pitch server closed (`no-pitch`, not watching: 30 days
  with no game), one whose record faded (`faded`: 90 days, or its maker pulled up stakes)
  or yesterday's Quick Pitch says BACK, its scene's picture faded, "This pitch is gone.",
  one line on why, and "Here are pitches with a game on.": your Backyard row (PLAY) and the
  top two of the ranked list (`pitches/list`, JOIN or WATCH), then PICK A PITCH. Its maker,
  signed in, sees OPEN AGAIN instead (`POST pitch/<code>/open-again`, then the pitch is
  joined again). A link that is no pitch at all keeps the not-found card and JOIN
  ANOTHER. Review: `GONE_REVIEW=closed|quick|mine`.

### The lobby (3.1; the web's src/ui/lobby.jsx, lobby.js and lobby-words.js)

`LobbyCard` (PitchLobby.swift), full screen over the pitch, its words `LobbyWords` and its
seats `LobbyPlan` (KubbPitch), the web's 3.1 words and numbers. At the top a round Back and
the round pitch menu; the pitch's name; one ink pill of facts ("Beach · Nearby · 🔒 PIN ·
#TAG", a Quick Pitch's "Quick Pitch", a house pitch's level), "Connecting…" while it is.
Under it, signed in on someone else's lasting pitch (never your own, a Quick Pitch, a
faded or house pitch, or to a watcher; `LobbyFollow.offered`), FOLLOW / FOLLOWING
(`LobbyFollowToggle`, the web's 3.2.24 `lb-follow`) and the line a tap leaves under it
("Follow a pitch" below). Then one paper box: the two sides under Us and Them (your side first and marigold; a
watcher sees the team names), each seat a card (face ringed in its side's colour, name,
"you · host", "ready", "Hard throw", "guest", "bot · Club"), an open spot dashed, "+" and
"Add" ("Join" while you have no place: a tap puts you in; the host's opens its card). Each side shows as many seats as the
host's Sides. Under the seats "This game: …" and, while
anyone watches, "Watching: …" ("Watching: You" when only you do; hidden when nobody
does). The engine line, the note, the one line over the button ("2 spots open",
"Them: Club Bot plays", "1 friend ready"; a guest's "<host> starts the game"), then
the host's PLAY across the foot (UPDATE when this app is the one behind) or everyone
else's READY.

**READY and Sides** (Jamie, 2026-12-24: "Follow the web on all of those"; the web's
src/net/pitch.js `setReady` and `setSides`, src/ui/lobby.js). READY is a member's own
`me.ready` (PROTOCOL.md "me": `{ "t": "me", "me": { "ready": true } }`, `null` to take it
away; `OnlinePitch.ready`), for everyone but the host and only with a seat. The button is
marigold, then paper with "READY ✓"; the seat reads "ready" on every lobby, the Apple TV's
too. Nothing waits on it: the host still starts the game. It goes off when the member
leaves its seat and as the match starts. Sides is the host's first row on the options
card, 1 v 1, 2 v 2, 3 v 3 or 6 v 6, never fewer than a side already has (those parts are
off), kept as the document's own top-level `sides` (`PitchController.setSides`; the
engine's reducers keep it as they keep `teamNames`). Only the lobby reads it:
`LobbyPlan.seats` lays out that many seats a side, the open ones on a side someone sits on
keep PLAY off, and a match plays whoever sits. "This game:" leads with it ("2 v 2 ·
2-4-6 · wind off"). `LobbyWordsTests`, `LobbyReadyTests`.

Every seat opens a centred card (`OverCard`, never a sheet): yours (a guest's SETTINGS,
where the name changes; your throw, which is locked with "Locked until this game ends."
while a match this device has a seat in runs, as Settings' Throw row is
(`OnlinePitch.throwLocked`, the web's 3.2.24 `throwLock`; the pitch keeps the seat's level
whatever a `me` says, conformance `throw-locked`); MOVE TO THEM; JUST WATCH), another player's (face, card
line, VIEW PROFILE or "No profile yet."; the host's MOVE TO and
REMOVE FROM PITCH after a question), a bot's (how it plays; the host's level and REMOVE
BOT), an open spot's (JOIN, invite, tell the tag, and the host's Add a bot at each
level). The pitch menu (`LobbyMenu`) holds the rest: Share, Options (the host's bars, a
side of several's team name; everyone else reads them), Play something else for the host (every
mode's games, `ModeLobbyOther`: whoever is here comes along on the same pitch), the
PIN, Shuffle teams for the host (`OnlinePitch.shuffleTeams`: everyone off, the bots
dealt by `moveComputer`, the people by `joinTeam`, each side keeping its size, in one
`pitch.update`), Last game and This pitch (the pitch's card).
Who can join and the PIN are fixed when the pitch is made.

Review: `LOBBY_REVIEW=seats` (or `menu`, `options`, `watchers`, `open`, `you`, `player`,
`guest`, `bot`) beside `ONLINE_REVIEW=host`, against the web's local pitch server;
`LobbyTests` takes the pictures with `TEST_RUNNER_PITCH_DEV_PORT=8797`. A pitch on the 1.13
engine shows the same lobby. A join refused `faded` (pulled up, or long unplayed) ends on
the dead link's card ("Arriving"), `Stage.faded` with the pitch's scene where the engine
takes it. The pitch display (`PitchDisplay`) still starts its pitch the 2.1 way; it moves
with the Apple TV app.

### Play something else

The host can take the group to Kubb, Baseball, King Race or Power (Beta)
from the lobby or a confirmed finish. The current mode stays off the list. Only games enabled for
that player are offered. Picking a game creates an invite pitch and waits
for the move acknowledgement. The original pitch keeps its rules. House
pitches, in-progress matches and spectators have no host action.

A follower resolves the proposed destination through the API before leaving
and joins with their existing role. A missing destination leaves them on the
original pitch. A moved watcher who arrives at an empty pitch waits
three seconds and tries again, at most twelve attempts in total as on web.
Leaving the pitch cancels the wait. The ordinary empty-link card is unchanged.
The join only announces moves on surfaces that can route the invitation.
A move acknowledgement has no sequence number and resolves its own
waiting request. A disconnect never queues another move.

## Your pitches and a pitch's card (3.0)

The web's 1.77.0 (`src/ui/playing-now.js`, `src/ui/pitch-card.js`; docs/MULTIPLAYER.md
"Your pitches"), word for word (KubbPitch `PitchCard.swift`, the app's `YourPitches.swift`):

- **You** (3.1, the web's `src/ui/look/you.jsx`; `YouTab`, the You tab, signed in): on the
  sky your face, name, the tag with COPY and "<Scene> king · <city>"; on the paper the
  three numbers (games and won from the Played and Winner badges' counts, pitches from
  `GET account/pitches`; `YouTabWords.numbers`), the badges' strip (the newest coins and
  "<n> BADGES", opening the Badges tab), the rows Games and replays, Your pitches (the
  two played on most) and Settings and account, then EDIT and SHARE (MAKE YOUR PROFILE
  before there is a card; then it is pushed, `YouPushed`). Wide, the two columns of the
  web's. **Badges** (`BadgesTab`, the web's `badges.jsx`): "<n> of <all>" beside the
  title, the Next card (`nextUp`), then every badge three a row (six wide) in
  `tabOrder`, each with `tileLine`; a tap opens the badge in a centred card. **Settings**
  (`SettingsOver`, the web's `settings.jsx`), from the gear or the You row, open over the
  tab's page with the top bar and tab bar still showing (`GameModel.settingsOver`, the
  web's shell; a tab picked closes it, its back returns to the tab): white
  sections of rows, This device (Sound, Haptics, App
  icon), Your games (Throw), and signed in Account (Signed in as, Newsletter, Download my
  data), SIGN OUT and EVERYWHERE (asks first), DELETE ACCOUNT, then About (`AboutRows`,
  `AboutWords`: the name, the version, and who made Baseball Kubb). A row with choices opens a centred card of them, never a sheet. The web's Throw side has no
  Apple setting yet.
- **Your pitches** (3.0 polish, the YourPitches board; the web's `you.js` `yourPitches`):
  `YourPitchesPage`, pushed from You's Your pitches row (`HomePage.yourPitches`), from `GET
  account/pitches` (`AccountPitches.load`). "<n> pitches. The ones you made come first.",
  then Made by you, Played on and Following, each label with its count and held at the top
  while its group scrolls. A pitch is in one group only (made beats played, played beats
  following; `YouWords.group`). Each group shows 10, then SHOW <n> MORE. A row's line is
  `YouWords.yourLine`: a made pitch "<Scene> · Last game <day> · <mode> · PIN", or within
  14 days of its 90 without a game (`fadesAt`) "Fades in <n> days without a game" with the
  days in ink; played on, "You played <n> · <day>"; followed, "Last game <day>". Rows carry
  no buttons: a row opens the pitch's card, which has OPEN, UNFOLLOW, the scene and PULL UP
  STAKES.
- **A pitch's card** (3.0 polish, the PitchCard board; the web's 3.0.9 `src/ui/pitch-card.js`,
  `PitchCardWords`): a page pushed on Pick a pitch (`HomePage.pitch`), from `GET
  pitch/<code>` (a 404 is no record, whatever its body). "Pitch" over the scene's picture,
  the name and "<Scene> · <Mode>" (the lock and PIN on one with a PIN), the tag with COPY
  and SHARE, then the facts on one line (`PitchCardWords.facts`): "<n> games", "last one
  <day>" or "you played <n>", "<n> on now" or "nobody on now". **Made by** (someone else's
  pitch): the maker's face and name, "made it in <month>", a tap opens their page.
  **Played here** (`GET pitch/<code>/players`, accounts only, the maker first): the top 4
  by games, then SEE ALL <n>, which pushes the whole list (`PlayedHerePage`: "<name> ·
  played here", "<n> players · <n> games", Most games or Last played, 20 at a time with
  SHOW <n> MORE). Every row but yours opens that player's page. **FOLLOW / UNFOLLOW**
  (signed in only, never on your own pitch): "Following · Find it under Following." The
  **owner's band** (`mine`), in wood at the foot: "PIN 4071 · Only you see
  it.", how it fades, and PULL UP STAKES, which asks first ("Pull up stakes on <name>?",
  KEEP IT the go button), then `DELETE pitch/<code>`: the card says it has faded and the
  list lets it go at once. A faded pitch says "This pitch has faded" and offers its maker
  OPEN AGAIN. OPEN stays at the page's foot.
- **Another player's page** (the Player board; the web's 3.0.8 profile-page.js for another
  player, `PlayerPage.swift`, `YouWords`): PLAYER on the wood band, their avatar, name, the
  king and every city they set (`YouWords.kingLine`), "<n> games with you" when the answer
  carries `withYou`, the tag with COPY; then Badges, newest first (8 shown, the rest under
  the count), or "No badges yet"; then Plays on, up to three pitches from their card's
  `pitchList` with "<Scene> · made it · <n> games" and "you play here too" for one in your
  own `account/pitches`, each a push to its card. The page opens from a tag, a Played here
  row, a Made by row, and VIEW PROFILE on the lobby's player sheet (there its pitches do
  not open: the lobby stays).
- Review hooks (simulator only): `PITCH_CARD_REVIEW=list|mine|theirs|stakes|faded|few`
  and `PLAYER_PAGE_REVIEW=regular|new`, with `REVIEW_ACCOUNT` and
  `SOCIAL=accounts,pitches`, show the card, Played here and a player's page with invented
  pitches and players, no api asked (`PitchCardPageTests`).

## Tags (3.0)

The web's docs/CLIENT.md "Tags" and backend/api/API.md "Tags": every player, lasting pitch
and kept game has a tag, `#` and 8 of `23456789ABCDEFGHJKMNPQRSTVWXYZ` (`#K7QM3RXT`), that
never changes and is never used again. `Tags` (KubbPitch) is the web's `src/net/tags.js`:
`Tags.read` takes it with or without `#`, in any case, and anything else is no tag; an
address carries the 8 characters, `https://play.throwingwood.com/t/<TAG>` (`Tags.link`,
always production's). Each answer is read for it: `account`'s `tag`, a revision 3 member
card's `tag` (the signed card's `t`), a pitch's `tag` (`account/pitches`, `pitch/<code>`;
none on a Quick Pitch), each `games` line's and `share`'s.

- **The tag line** (`TagLine`, the web's `src/ui/tag-line.js`): small under a name, with
  COPY, which puts it on the pasteboard and says COPIED for 1.6 s. On your profile
  (Account), a player's sheet and profile, the lobby under the pitch's name (the
  document's `pitchTag`, `OnlinePitch.pitchTag`), a pitch's card and each line of THIS
  PITCH'S GAMES. Nothing for a guest, a bot or a Quick Pitch.
- **Sharing a game** shares its page, `/t/<TAG>`, when it has a tag: SHARE on THIS PITCH'S
  GAMES, and the link card of a shared match (its link and COPY LINK); else `/p/<code>#<n>` and
  the pitch's link as before. A `/t/` link opens the web's page (the site's
  apple-app-site-association lists `/p/*` only).
- **Find by tag** (`FindTagForm`, the web's `src/ui/find-tag.js`): a field and FIND on Play
  online, under JOIN WITH A CODE, while accounts are on. A wrong tag says what a tag is and
  asks nothing. FIND opens the tag's screen.
- **The tag's screen** (`TagSheet`, the web's `/t/<TAG>`, `src/ui/tag-page.js`):
  `AccountAPI.lookUpTag` asks `GET tag/<TAG>` (no session; a 404 is "Nothing has that tag."
  by its status alone, `slow-down` and `accounts-off` their sentences, anything else
  "Couldn't look up the tag." with TRY AGAIN) and `TagAnswer` reads the answer. A player
  opens as their page ("Another player's page"), a pitch as its card with each regular's
  tag and JOIN only for an Open pitch that has not faded (the answer carries its code then
  alone), and a game as who won (`TagGameWords`, bots by their level), "Game 3 · 14 turns ·
  8 Dec 2026", PLAYERS with their tags, PLAYED ON (the pitch opens its own tag here) or "A
  shared match, on no pitch", and WATCH while the replay is kept, which plays it in the
  app (`GameModel.openKept`). Nothing found offers Find
  by tag again.
- `TagsTests`, `TagLookupTests`; `MATCH_REVIEW=account` (with `SOCIAL=accounts` and
  `REVIEW_ACCOUNT`) shows the profile, `TAG_REVIEW=game|nothing` (with `ONLINE_REVIEW=entry`)
  the tag's screen, and the review players, pitches and games carry invented tags.

## The PIN

2.1.2 (the Pin board; PROTOCOL.md section 4c; the web's docs/MULTIPLAYER.md "The PIN" and
src/ui/pin.js, their words in `PinWords`): an optional lock on a pitch, like a meeting
passcode. The long link still finds the pitch; with a PIN on, someone new needs the link
and the PIN to play or watch. A member already on the pitch is never asked. Revision 3
only (`speaksCards`: accounts and `social.pitches` on); a revision 2 app sends and reads
nothing of it, and a revision 2 newcomer at a pitch with one is told to update.

- **The maker sets it** when the pitch is made (the making card, MakePitch.swift: "PIN
  (optional)", four numbers), sent as the pitch is first joined (`madePin`,
  `PitchClient.setPin`, `{ t: "pin", pin }`), and it stays: the lobby's head says "🔒 PIN",
  the owner's pitch card shows the digits from the record (`pinCode`), and the owner's SHARE
  can send the link with them. Never on a house pitch.
- **Arriving** (`PinGate`, `PinGateCard`; the 3.0 polish's Join board, "The PIN, when the
  link has none"): a join refused `pin` makes no member, and the pitch screen shows the PIN
  card instead of its lobby: BACK (home), the pitch's head (`ArrivingHead`: the refusal's
  scene as a picture, the pitch's name, or "A pitch with a PIN", and "Snow · PIN · Salty
  Moss playing" with the lock), "PIN" over four boxes ("PIN, four numbers" and how many are
  typed, to VoiceOver, never the numbers), "Ask Salty Moss for it." (or the wrong or wait
  line), a number pad (1 to 9, a blank, 0, DELETE; always shown, a phone being a
  touchscreen), JOIN as the go (on with four numbers, off while the pitch answers and
  through a wait), then the quiet JUST WATCH (the observer link, asked for the PIN too; not
  shown to a watcher). JOIN is `PitchClient.joinWithPin`. Wrong: the boxes shake and say
  "That is not it.", the digits staying. Five wrong from one place: "Too many tries. Try
  again in 10 minutes.", JOIN off until then. A link carrying the PIN (`#pin=`, "Sharing"
  above) is tried once before the card shows. The card closes when the join is taken, onto
  the lobby (or the welcome); a later refusal (full, no pitch, update) closes it onto that
  refusal's card.
- **Playing now** shows a lock and " · PIN" after the line of a listed pitch whose entry
  has `pin: true` (`ListedGame.pin`; anything else reads as none); its JOIN opens the
  link, and the pitch asks.
- **Tests**: `PinTests` (the client on `FakePitch`, which keeps a PIN as PROTOCOL.md 4c
  says) and `PinGateTests` (the app's pitch object and the card's model).
- **Review pictures** (simulator only, invented names): `PIN_REVIEW=gate` (asked, two
  numbers typed), `PIN_REVIEW=wrong` (four typed and refused) and `PIN_REVIEW=wait` (five
  wrong), each with no pitch behind it; `PIN_REVIEW=host` beside `ONLINE_REVIEW=host`
  shows the host's row with 4071 saved, whatever the local pitch server's revision.

## Pitch places and Pitches near me

2.1 (the web's src/ui/pitch-place.js and playing-now.js, their words; backend/api/API.md
"Pitch places" and "Pitches near me"), while accounts and `social.pitches` are on. A
pitch's place is a point (Jamie, 2026-12-09), never a town.

- **Where.** `DeviceLocation`: CoreLocation when in use, reduced accuracy, one fix,
  asked only when the player taps USE MY LOCATION (or used at once where iOS already
  allows it), rounded to 0.01 degree (`PitchPoint`) before anything sees it. Without it,
  a town from the api's city search gives its point, and Near me uses the card's city.
- **Who can find it** (`PitchVisibility`: Invite only, Open, Open, nearby) and the place
  are picked when the pitch is made (MakePitch.swift) and shown on its card; the lobby's
  head names the choice. Open is the pitch's `access`; nearby is the place's `listed`.
- **Pitches near me** (in Playing now): listed pitches nearest the device's point, else
  the card's city ("Kelp Cove · 3 km · 1 regular · 1 game", OPEN); with neither, USE MY
  LOCATION alone.
- **Avatars and badge icons** (2.1.2; the web's #346, #349 and #355, docs/CLIENT.md
  "Avatars and badge icons"): renders of the engine's own pieces in its scenes, made by
  the web (`tools/render-art.mjs`) and copied byte for byte by `scripts/vendor-art.sh`
  from one web commit (`REF`) into KubbRenderer's `Art/`: 28 avatars (each scene's king,
  kubb and baton, and Techno's two kubbs) and 21 badges at Beginner, Club and Pro, each
  round with its ring built in, at 64, 128, 256 and 512 px. The wood chip's pictures
  come with them, from the web's art/emotes/chips at `CHIPS` (`Art.chip`). `check` (in CI) holds every
  file to the manifest's sha256. Never edit them: the web renders them again, then move
  `REF`. `Art` is the web's src/ui/art.js: a card's `king` is an avatar's id (`mars-kubb`),
  or a scene's from before (`night`, the Camping king); anything else is the Park king.
  `AvatarPicture` takes the smallest file that covers its size at the screen's scale:
  the home chip at 32 pt, the badge moment's who row at 32, Settings' account row at 64 and
  the picker's tiles at 72; `BadgeIcon` is 52 on the moment and the Badges board. The profile's picker offers all 28,
  three to a row, labelled "Avatar", and a card saved as a scene opens with its king
  picked. No adornment is drawn or said (Jamie, 2026-12-09: "Approved: drop the king
  adornment (crown, cape, gold crown) from avatars in 2.1.2"); the api's `adornment` is
  read and not shown. `ArtTests`; `MATCH_REVIEW=avatars` (with `SOCIAL=accounts`) and
  `MATCH_REVIEW=moment` are their review pictures on the simulator.
- **Player cards** in the lobby: a signed-in member's avatar, its country and a ✓ beside
  the name (the web's memberRow).

The social switches: Playing now's 2.1 sections need `social.pitches`; a pitch's own name
needs `accounts` and `names` (the web's `namesOn`). The bot words are not switched.

## Bots

2.1 says "bot" where the app said "computer" (Jamie, 2026-12-08; the web's
src/ui/bot-words.js): PLAY A BOT, ADD BOT, "Bold Birch · bot · Pro", "A bot plays this
side.", the Bot level row (`SeatWords.bot` on the engine's "Computer" label), on the
iPhone, iPad, Apple TV and Vision Pro alike. Only words change: the engine's names
(`cpu:1`, `addComputer`, the `computer` option), the counts' names and the name a match
gives the bot's side ("Computer", the engine's default, which `names.check` takes) stay.

Review modes: `observe`, `observemoved` (the view turned, lower and closer),
`watchcard`, `noGame` and `opengames` (two open pitches listed by invented hosts).
Pictures in docs/review/observer: the 16e upright and on its side, the iPad Pro 13
after a move, Night, the card, No game here and the list.

## Your online games

The owner, 2026-12-04: a player can find the games they played online and each one's
link, kept on each device and never sent (the web's 1.37.0, docs/CLIENT.md "A pitch's
games and Your online games"). Every game on a pitch has its own replay and link,
`https://play.throwingwood.com/p/<code>#<n>` (`PitchLink.gameURL`; the web plays game
n's replay on that link; the api's `GET replay?pitch=&n=`).

- **Kept** (`OnlineGames`, `OnlineGamesKeep.swift`): when a match this device plays a
  side in starts (`countMatchStarted`, once a match on a connection) its line goes in,
  and the winner card gives it its result (`endOnlineGame`). A line is the web's: the
  code, the game number, when it started and ended, the side played, both sides' names
  as the match showed them, a series' length and place, the winner. UserDefaults
  `pitch.onlineGames`, at most 200, newest first. Observers keep nothing. Nothing new is
  sent, so the App Privacy answers do not change.
- **Shown** (3.0 polish, the Games board; the web's 3.0.9 `src/ui/your-games.js`,
  `GamesWords` word for word): Pick a pitch's YOUR GAMES pushes Your games
  (`YourGamesPage`). Signed in, it is the account's log (`GET account/games`, 20 a page
  with SHOW 20 MORE): a row is the pitch (its scene's picture, faded with the pitch; its
  name, a Quick Pitch's tag, "Backyard" for a game on a device), the people ("Won with Kai
  · vs Jo, Noor", "Lost vs Sam", and a game watched as "Watched · Ana vs Lukas", with no
  win or loss: the pitch keeps every signed-in watcher, even one gone before the end, web
  3.2.26) and the day. The words are `games` in the web's words contract, which
  `WordsContractTests.gamesWordsAreTheWebs` checks case for case. A row pushes the
  one game (`OneGamePage`, `HomePage.game`): the game's tag answer and its pitch's record;
  the pitch at the top (a tap opens its card; FOLLOW for a lasting pitch you do not follow),
  "You won" (for a game watched, the side that won: "Team A won", never "You won"),
  "Today at 7:40 PM · 2 v 2 · king down on turn 11.", the players by team ("You",
  "<n> games with you"; a tap opens a player's page; a guest, a bot or a deleted account
  has no chevron), REPLAY while the replay is kept, SHARE (the game's tag link) and PLAY
  HERE AGAIN (the pitch's lobby). A pitch that faded has no FOLLOW and no PLAY HERE AGAIN.
  No games yet: one line and the Backyard row with PLAY. A guest sees this device's pitch
  games that ended today (`GuestGames`, from the kept list above) and the wood strip
  "Sign in to keep your games." with SIGN IN. At any sign-in (that SIGN IN, the profile,
  the badge moment's, a session restored), each of those games is kept for the account by
  its seat's proof (`claimSeat`, `POST account/claim`, the member key read from the
  Keychain then), each tried once a day (`takePitchClaims`); a game with no key or a
  refused claim is skipped without a word, as on the web. Beside them, newest first, are the guest's Backyard
  games of today (`GuestBackyardGames`, the web's `guest-games.js` `device` kind): a solo
  game finished while accounts are on and nobody is signed in is kept on this device
  only, at most eight, today's only, each game once ever (its last hash, remembered apart from the list, so its end card shown again neither redates it nor brings it back), with its result
  from Team A's side, the bots by name, its scene and the `g` a signed-in player's game
  sends (`soloGame`; over 300 KB it is shown but not kept to send). A Backyard row opens
  nothing. Whenever someone signs in (the account's id appears, or Your games' SIGN IN),
  `sendGuestGames` takes the list, forgets it, and sends each `g` once with the session
  (`POST game`), one sending at a time, and only while that account stays signed in, with the pitch games' claims above; a game that fails is
  dropped, as on the web.
- **REPLAY** (Jamie, 2026-12-24, as on the web; until 4.0 it was the web's page in a Safari
  sheet): the game plays again in the app, on the match's own screen under the bar of
  docs/MATCH.md "REPLAY". `GameModel.openGame` asks `GET replay?pitch=&n=`, `ReplayAnswer`
  reads it and `OnlineReplay` sets it out on the engine it was played on, its names checked
  by the engine. It never joins the pitch, and a pitch joined already stays so under it:
  its news waits until BACK TO THE PITCH, which goes back to where the replay was opened. A
  game that cannot play says why in the web's words (`ReplayRefusal`): an engine this build
  does not carry, a name the game did not make, a replay the pitch no longer keeps or never
  kept. Tests: `OnlineReplayTests`, `ReplayCallTests`.
- **A mode's games** ask the same call with `&variant=<mode>`, and an answer for another mode
  is none (`OnlineReplay.open(pitch:n:mode:...)`). They play in the mode's own screen under
  the same bar, from Your games on the Pitches tab (every finished game with other people) and from
  the mode's history, and go back there.
- **A game's link opened on the phone** (`/p/<code>#<n>`, from Messages or a universal
  link): that game's replay in the same way, never a join (`GameModel.join`). A pitch
  link without `#<n>` joins as before.

## Watch a pitch and badges (2.1)

The web's 1.47.0 is the reference (its backend/api/API.md "Watch a pitch" and "Badges",
docs/CLIENT.md "Badges"); the plan is "Throwing Wood: Accounts, Pitches and Badges"
(Jamie, 2026-12-08). Both need a signed-in account (the account client, `AccountStore`)
and go through its one door, `AccountAPI.send`. Neither is offered in Kid mode, on a
sealed pitch or to a watcher.

**Follow a pitch** (KubbPitch `Watch.swift`, the app's `PushAlerts.swift`; "follow" in
the words since 2.1.2, Jamie, 2026-12-09: "watch" means watching live; the api's routes
and records keep `watch`). Every pitch a signed-in player plays on is followed for them, but the house pitches (Jamie, 2026-12-09;
the web's API.md "Watching on its own": the api adds the watch from the match's keep or a
claimed seat, `auto` on the list). FOLLOWING on the pitch's card (never on a house pitch) and
UNFOLLOW in Your pitches (3.0, below; 2.1's "Pitches you follow" before it) stop a pitch for good; FOLLOW follows
it again; a guest sees neither. The lobby's head has FOLLOW / FOLLOWING too (3.2, the web's
3.2.24; `LobbyFollowToggle`): its state from `GET account/watch`, a tap `PUT` or `DELETE
account/watch/<code>`, and the first follow asks iOS for alerts; the line under it is the
web's words (`LobbyWords.follow…`), but a refusal says the device's Settings, not a
browser's. A follow there counts `pitch_followed`, and an alert that opens its pitch
`push_opened` (docs/ANALYTICS.md). The list is the account's (`account/watch`), at most 50. Alerts are asked
for after a signed-in player's first finished online match that is not on a house pitch
(the MatchEnd board's third panel, once a device, `pitch.alertsAsked`): when the player
leaves the winner card by NEXT GAME, LOBBY or HOME, "Want a ping when <pitch> plays?"
(NOT NOW, FOLLOW) takes the place of its buttons, and either answer carries on to where
they were going; iOS's own question comes only after FOLLOW, which follows the pitch as
the card's FOLLOW does. The web has no such card until it has web push. A tap of FOLLOW
on the card asks too; nothing asks at launch; a player who says no still watches and is told alerts are off. With alerts
allowed and signed in, the device's APNs token goes to the account (`PUT account/device {
token, platform: "ios", sandbox? }`), at most once per account and token, and again at a
launch that brings a new one; `sandbox` is true only for a build whose embedded profile
says `aps-environment` `development` (an Xcode build; TestFlight and the App Store carry
none). Before signing out or deleting the account, the token comes off it (`DELETE
account/device`). An alert ("2 players on Driftwood Cove (Club). Tap to join.") carries its
pitch's code as `pitch`: tapping it opens that pitch as its link does. While the app is
open an alert shows as a banner, unless it is about the pitch on the screen. The Apple TV
and the Vision Pro get no alerts.

**Badge levels on the end card** (KubbPitch `Badges.swift`, the app's
`BadgeMoment.swift` and `EndCard.swift`). The winner card opens immediately.
When accounts and badges are on and the game's engine has badges (2.1 and
later), the app calculates changes off the main thread with a fresh copy of
that engine. It skips Kid games and observers. A signed-in player sees new
levels in a row. Tapping a coin opens the badge with the count after this game.

On a shared pitch the app asks for your badge counts as the match starts.
It keeps the request with the pitch code, game number and account. The reply
supplies your starting counts even if verification has already updated your
account when the game ends. Other players' counts come from their cards.
If the final action is still in flight, the app waits up to 20 seconds for
confirmation while this match is open. A player who joined without an account
card can still claim the seat quietly using the proof of its member key.
The server decides what is kept and paid. A guest sees SIGN IN on the end
card to keep the match, as described above.

In a solo match the app asks for the counts before sending the recording.
A reward that arrives during REPLAY stays with the original board, checked
against the finished match's final hash and account. DONE brings its card
back. Starting another game clears the previous reward.

To check the first online win locally, build the web game with its default
local settings and install its Playwright Chromium. From this repo run
`node tools/ios-pitch-rewards.mjs <web-checkout> <booted-iPhone-simulator-UDID>`.
The browser hosts on loopback, waits for the phone's badge request and resigns.
The local fixture counts the win. The phone shows Winner,
Beginner, with no guest prompt or solo chip row. The test uses an invented
account. It checks the client's timing, not the production verification service.
For coverage set `TEST_OUTPUT` to an absolute directory with room for a new
`Pitch.xcresult`.

**The Badges board** (KubbPitch `BadgeBoard.swift`, the app's `BadgesBoard.swift`; the
web's src/ui/badges-board.js and the design's Badges board). Signed in, while badges are on,
the profile shows BADGES with "N of 63 levels" (each badge's own levels summed), the four badges whose newest level came
last (coin at 62, name, level; each opens its badge) and ALL BADGES. The Badges sheet is
"Badges" with DONE, "8 of 63 levels · 7 of 21 badges started", then each family (the
engine's order and names, `badges.list`) as rows: the coin at 52, the name, three pips, the
bar from this level's threshold to the next, and "12 of 20 to Club" (at Pro "75 doubles ·
all three levels"). A badge opens on its own with BADGES back: the coin at 148, its name
and words, pips, its level, the big bar with "25 doubles" and "50 more to Pro", and each
level with what it takes and "Reached 21 Nov" (the api's `earned`) or "Not yet". A coin not
yet earned is the Beginner's picture in grey in a dashed ring. A level once shown never
goes: the higher of the api's level and the count's. The words for what a badge counts
("doubles") are the web's `BADGE_UNITS` until the engine carries them. `BadgeBoardTests`
are the web's tests/ui/badges-board.test.mjs; `BADGES_REVIEW=sheet` or `detail` with
`MATCH_REVIEW=moment` and `SOCIAL=accounts` are the review pictures on the simulator.

**Badges from the server** (3.0; the web's docs/VERSIONS.md "/badges.json" and its "What
the Apple apps mirror"; Jamie, 2026-12-10: new badges with no App Store release). Every
badge comes from the site's `/badges.json` (`BadgeCheck`, fetched and kept as the look
is; `BadgeList(json:)` checks it as the web's `readBadgeList`), held by `BadgeDefs`;
the newest engine's `badges.list` only while none is held. Any badge it names is drawn,
whatever its `kind`: its name, words, family and its own levels, three or one. A one-level
badge (`one`, "Got it") has one pip, no bar and no counts: "Got it" and the day it came,
or "Not yet"; "N of M levels" sums each badge's own levels. The api's `level` `"one"` is rank 1 (`Badges.rank`). The badge moment
stays the engine's. A TestFlight build (`BuildChannel`, its receipt the sandbox's; never a
Debug build or the simulator) sends `x-throwing-wood-channel: testflight` on its signed-in
api calls, for the Tester badge. `ServedBadgesTests`; `BADGES_REVIEW=served` or
`served-detail` (Tester) shows the served list on the simulator.

**Badge pictures from the site** (2026-12-22). Every badge is drawn by `BadgeIcon`: the kept copy of the site's picture
(`BadgeArt`), else the app's own (`Art.badge`), else nothing. The picture is the served
list's `icon`, filled in at the smallest size that covers it, so none is asked for until a
served list is held. One being shown is asked for, then and whenever the app comes to the
front, at most once a day, with its copy's ETag
(half an hour after an ask no answer came to). A good answer (200, a whole square PNG, at
most 1 MB) is kept and swapped in; anything else leaves what is drawn, and says nothing.
Copies are kept in Application Support (Caches on the Apple TV), 16 MB at most, and a new
build drops them all, so an old copy never hides newer art of the app's own.
`BadgeArtTests`.

**A signed-in player's solo matches are sent** (the plan's "How a badge is kept": games on
a device earn Throws and Matches, Jamie, 2026-12-08): at the winner card of a finished,
complete, non-Kid match on 2.1 or later, `POST game { forAccount, g: { mode: "solo", client: "ios",
engine, start, actions, hashes } }` with the session. SoloRecordings saves the message
before the badge lookup. It keeps up to eight eligible messages for 24 hours, each
up to 300 KiB, and retries a failed send once on activation or sign-in for the same
player. The end card waits for acknowledgement before showing rewards. The pitch
captures the badge baseline as play begins. Guest games transfer separately on
sign-in. Practice is never sent.

**Chips** (3.0; the web's docs/CLIENT.md "Chips", backend/api/API.md "Chips"; Jamie,
2026-12-13): what a signed-in player earns by playing. The api pays them, whatever the
switch says; the app only shows them, the balance in the top bar's pill and the rest in
the Locker (3.1; `ChipsPart`, the web's src/ui/chips.js; the Locker is a tab only with
emotes on or the preview, the web's `tabsNow`): the balance, today's five baseline kubbs (each
match that earns knocks one down; all five down, nothing more is paid until midnight in
the player's zone), the run of wins from two, and the five newest payments with what each
was for: a match, a badge level, "Bought <emote>" with "−250" for a spend (web #482), and
"N beta bonus" among a match's parts (web #476). In the Locker, today's kubbs fall (web
3.1.29, `KubbsFall`, `FallingChipsKubbs`): the device keeps the day's count it last showed,
`{ until, paid }` (`chipsKubbsSeen`, `today.until` the day's end), and each match paid
since then knocks its kubb down, right to left in the order paid, once the row is on the
screen (a row never scrolled to falls next time): 400 ms, then one every 250 ms, each
650 ms, rocking back 7°, tipping over on its bottom corner, bouncing 9° and lying down in
the down colours. Worked out once per `until:paid`; under Reduce Motion they are simply
down. The profile's chips do not fall. `GET account/chips` is asked while badges are on
(`ChipsCalls`), and the part is shown while `/versions.json`'s `social.chips` is on, or to
an account the api's answer marks `preview` (the api's list, `src/chips/chips.json`, not
the app's). Every signed-in api call, `POST game` and a signed-in share included, carries
the device's IANA time zone as `x-throwing-wood-tz` (`ChipsZone`), which the day of chips
runs in. The Apple TV signs in with the same door, so its calls carry it too; it and the
Vision Pro have no profile and show no chips. At a solo match's end the end card shows
what it paid and the balance from that recording's `reward` (`MatchReceipt`).
A missing receipt or zero payment leaves the row hidden. A positive payment goes
in a wood row, "+40 chips" and
"1,240", if it paid anything and the part is shown (`GameModel.endChips`). A match on a
shared pitch has no receipt: the api pays it when it verifies the pitch server's result,
seconds to half a minute after the end. So, signed in, its end card asks `account/chips`
after 2, 3, 5, 8, 10, 12, 15 and 20 s for the match payment whose `pitch` and `n` name this
match, never one guessed by time, and shows it the same way (`PitchChips`,
`startPitchChips`; the web's src/net/pitch-chips.js, web 3.2.23). `ChipsTests`
holds the words and the answer; `MOMENT_CHIPS=1` with `MATCH_REVIEW=moment` is the end
card's review picture;
`CHIPS_REVIEW=1`, `down`, `empty` or `preview` with `REVIEW_ACCOUNT` and
`SOCIAL=accounts,badges,chips` is the review picture on the simulator, and
`ProfileRowsTests.testChipsShowWithTheSwitchOrAPreview` the UI test.

**Gifts** (3.2; the web's backend/api/API.md "Gifts (Throwing Wood 3.2)" and "The gift
screen", src/ui/gift.jsx; Christmas Day 2026 gives every account 1,000 chips): chips, an
emote or both that Throwing Wood gives an account. After the home's chips are read
(`loadHomeChips`), `GameModel.loadGifts` asks `GET account/news` (`NewsCalls`, KubbPitch
`Gifts.swift`), and again when the app comes back to the front or the player back to the
home, at most every five minutes an account (`GiftAsks`); a failed call shows nothing, never
holds the home, and lets the next return ask. The card (`GiftCardLayer`, `GiftCard.swift`) shows over the home only, after the
opening, when nothing else is over it (`giftsShowable`): never in a match, never to a
guest, and not on the Apple TV or Vision Pro. Paper with the 3 pt ink line, 8 pt corners and
the 5 pt hard shadow over the screen dimmed with ink at 45%, a wood band "A GIFT FROM
THROWING WOOD" (several: "GIFTS FROM THROWING WOOD"). One chips gift: the chip on a baton
disc, the gift's title, "+1,000 chips", its message, YOUR CHIPS, LATER and OPEN THE SHOP.
One emote gift: the emote in a baton frame, played once without its sound (its still with
Reduce Motion), the gift's title ("A new emote" without one), its name and tier, the message,
LATER and SEE IT IN THE LOCKER (the Locker with that emote shown, `LockerModel.show`).
Several: "While you were away" and a row each. Every word but the band, the buttons and the
amounts is the server's. LATER, the go button and a tap on the dim post `account/news/seen`
with every id shown. A gift whose emote cannot be shown (no catalog yet, or one that does not
know it and no chips to show in its place) is held back: off the card and not marked seen.
A gift in the chips list reads "A gift" (`ChipsPayment.Kind.gift`).
`GiftsTests` holds the reading, the words and when the home asks; `GIFT_REVIEW=chips`,
`emote`, `several` or `held` (an emote gift the catalog has only at the second ask) with
`REVIEW_ACCOUNT` is the review picture on the simulator (invented, never sent), and
`GiftCardTests` the UI test. With the web's stand-in, `KUBB_DEV_GIFTS=<file> npm run dev`
serves a gift file to the local api.

**Emotes** (3.0; the web's docs/EMOTES.md, docs/CLIENT.md "Emotes", PROTOCOL.md section 5
"emote", backend/api/API.md "Emotes"; Jamie, 2026-12-14): little wooden faces a signed-in
player or watcher sends during a match, and after it on the end card. They replaced the
Holler, which is gone after 3.3.0 build 962 (Jamie, 2026-12-21). While they are shown (`emotesShown`:
pitches and accounts on, and `social.emotes` or the chips answer's `preview`,
`EmotePreview`) the pitch is joined with `emotes: 1`; with them off a shared pitch has no
reactions.
- **The catalog and art are served**, never bundled (Jamie: "I do want to be able to add
  new ones without an App Store build"): `EmoteStore` reads `/art/emotes/catalog.json` on
  `PitchEndpoints.site` at most once in five minutes, keeps the last good one on disk, and
  fetches each still, animation, bubble and the button by the catalog's URLs into
  Application Support (`EmoteStore.keptArt`, out of the backup; Caches until 3.1, which iOS
  may empty). An id the catalog does not hold is ignored.
- **Kept on the device** (3.1; the web's docs/EMOTES.md "Kept on the device"; Jamie,
  2026-12-15: "only kind of re-download when there's a change in art or a new emote
  added"): while the opening plays, `GamePreload` brings in the ready set (every still, the
  bubbles, the button, the free eight's animations, and their sounds
  while SOUND is on; about 15 MB the first time, a check after), shown as a thin line under
  "Setting out the pitch...". The opening's last frame waits for it at most 6 s more; a
  tap still skips, and a file that fails counts as done. Then every other animation and
  sound comes one at a time, only on Wi-Fi or a cable, never in Low Data or Low Power Mode
  (`GamePreload.mayFill`). Art is content-addressed, so a kept file is never fetched
  again; the catalog prunes what it no longer names. Only the iPhone and iPad app
  preloads: the TV fetches reactions on demand and Vision Pro has no emotes.
- **The site's small files are asked again only for a change**: `UpdateCheck.get` keeps
  each JSON file it reads (`/versions.json`, `/look.json`, the badges, the
  names' words, the emotes' catalog and sound index) with its ETag (`KeptFetch`, in
  Application Support) and sends `If-None-Match`; a 304 answers from the kept copy, which
  the caller reads and checks as it would a fresh one.
- **Every emote sits on its bubble** (Jamie, 2026-12-14: "Emotes should always be shown
  with their visual background"; the web's PR #461): a list (the picker, Collection, Shop,
  Most used) draws each on the catalog's tail-free `collection` bubble in its tier's
  outline (`bubbleShellsByTier`: Club marigold, Pro violet; Beginner and flags plain), the
  spectator one where a catalog has no collection bubble; a pitch bubble takes its tier's
  outline too (`EmoteCatalog.shell(_:for:)`, `listShell(for:)`). The tile is the web's: the
  164:124 artboard 1.15 times its cell, the bubble's middle at the cell's, on a grass band
  that clips the art (`EmoteTileArt`, `EmoteLook`).
- **The bots emote** (engine 3.2.1 `banter`; the web's docs/EMOTES.md "Bots"; Jamie,
  2026-12-20: "Bots at all levels should use emotes when they are playing against a
  person. It needs to be smart though!"): in a solo match or a Backyard game and on a
  pitch with bot seats, `BotBanter` asks the engine once each throw has come to rest
  (`GameModel.botBanterFrame`, from the board's frame) and when a player sends an emote
  (`PitchEmotes.onPersonEmote`). The engine picks the moment, the bot and the emote by
  the bot's level and keeps its caps; `PitchEmotes.bot` shows it after the engine's delay
  at the bot's place with its name (far across the pitch, near for a bot on the person's
  side), dropped if a throw plays by then. Shown whenever emotes are on, signed in or
  not; never sent, counted or kept. The draws are the engine's from the match seed, so
  every device on a pitch shows the same. The TV and Vision Pro have no bot emotes.
- **On a pitch** (`PitchEmotes`, the web's pitch.js): the Emotes button stands, to a signed-in member holding a card, at revision 3 (`emoteMay`), nearly anytime
  (Jamie, 2026-12-14: "I should be able to send emotes pretty much anytime in the game";
  the web's 3.0.27): through the whole match, the player's own aim and throw included, and
  on the end card after it. It rests 2 s after a send (a dimmed ring runs down). The
  button and the picker are SwiftUI over the board, so a tap on either never reaches the
  board's touches: it never starts, moves or releases a throw, and opening the picker does
  not cancel the aim. The picker (`EmotePicker`) is a small grass panel by the button
  (`min(352, width - 24)` wide, under it at its left, above it when there is no room),
  which sits under the header, clear of the throw's tray and the minimap:
  pages of 4 by 2, no words (the web's 3.2.22): the favorites first, then every other
  emote the player owns in the catalogue's order, 8 a page (`EmoteRules.pickerPages`); a
  sideways swipe or the ‹ › buttons under them turn the page, the dots say which (and
  VoiceOver's adjustable action turns it); one tap sends and closes, a tap anywhere else
  closes it. Your own plays at once (the pitch sends no echo); another
  member's plays far (the other team), near (yours) or crowd (watchers, or a member with
  no seat) with the sender's name (`EmotePlacesView`, `EmoteSpots.phone`). Upright the
  far place stands at the left edge: the kubb aimed at is in the middle. A watcher's
  enters the crowd from the left or the right of the screen, the side its member id
  gives (`CrowdSide.of`, the web's `crowdSide`, PROTOCOL.md section 12 item 20), so
  every screen puts one watcher's on the same side; it slides in with a small turn (none
  under Reduce Motion), its bubble mirrored on the left. While a match runs and anyone
  watches, the Watching row sits at the top left under the header (`WatchersRow`, the
  web's 3.2.22): "WATCHING", at most 4 faces (yours ringed dashed) and "+n", each opening
  that watcher's player card; it hides on the end card and while the picker is open. The animation
  (APNG, ImageIO's `CGAnimateImageDataWithBlock`) replaces the still once it is ready;
  under Reduce Motion the still alone. A `not-owned` or `no-card` refusal renews the card
  (once in 10 s) and joins again, as the web does; an account change drops the player's
  emotes and asks again, the newest answer alone counting.
- **Between games**: the end card keeps the button in its head row (beside FOLLOW), and
  emotes, sent and heard, play over the card at the same places; the pitch tallies them
  (PROTOCOL.md). The lobby has none, as on the web: it is a card over the whole screen
  with no place on the pitch to play one, so the button goes, the places clear and an
  emote heard there is not shown (`PitchEmotes.sends`: the match stage alone).
- **Off a pitch** (the web's docs/EMOTES.md "Off a pitch"): a match against bots and
  practice have the same button, picker and favorites for a signed-in player while emotes
  are shown (`GameModel.localEmotes`, a `PitchEmotes` with no pitch and a `local` place).
  A send plays here only, at your place (near), with its sound by the same rules; it is
  sent nowhere, not counted in Most used, and the bots do not answer. None is kept
  with the match, so its replay shows none. A shared match opened by its code (`sealed`)
  plays the emotes its replay kept. The phone has no watch-the-computer mode; the crowd place a watcher would use is
  in `PitchEmotes.local` for when it does. A guest still has no button.
- **The Locker** (`LockerTab`, the Locker tab, and the page Emotes on your profile pushes;
  iPhone and iPad; the web's 3.1 Locker): the chips card (the balance, "chips · N more chip
  games today"), Your emotes ("14 of 72": owned of all, 4 across, 8 on a wide screen; a tap stars or
  unstars a favorite, eight at most, `EmoteRules.tapFav`, the marigold star on the tile and
  "N of 8 favorites" under them), New in the shop (the market's first three, 3 across),
  Most used, and the day's chips (the Chips part without its balance). One SHOP button: in
  the page head on a phone, at the foot of the side card on a wide screen (side card 340
  wide beside the main column, the web's `lk-side`). At eight favorites it says "You have
  eight favorites. Take one off first."; the last one stays ("Keep at least one
  favorite."). Favorite saves go one at a time, each with the newest list, and reach the
  open pitch's picker (`PitchEmotes.favSaved`).
- **The Shop** (the Locker's SHOP; the back button says "Back to the Locker"): no balance
  of its own (the top bar's chips are the page's one, web 3.1.26), then Beginner / Club / Pro / Flags (`EmoteRules.marketOrder`), tiles 3 across on a
  phone (at least 168 wide on a wide screen) of the art alone, large, over its price, the
  price dimmed when the balance is short; the name is the tile's VoiceOver label. A tap
  opens a centred card over a dim (never a bottom sheet, `LockerCardLayer`): the emote
  plays with its sound (reduced motion: the sound alone), REPLAY plays it again, the price,
  and BUY, "Owned" or "Need N more". A buy renews the chips pill at once and joins the
  pitch's picker again. The card closes on its X, the dim, or leaving the tab.
- **Moments** (web 3.1.25; `Moments.swift`, `Moments` in KubbPitch). A chips balance
  counts to its new value (`CountingText`: the pill, the Locker's card, the Shop's
  balance, and the end card from before the match to after). A buy flies chips off the
  price while the balance counts down, pops the emote and says "Yours!", then closes the
  card after `Moments.boughtSeconds`; Your emotes marks what was bought this visit NEW
  (`LockerModel.fresh`). The end card's chips row and badge levels pop in, and HOME is
  last in its foot. Under Reduce Motion the numbers are the new ones and nothing moves.
  The web also flies the emote to the way back to the Locker; the app closes the card.
- **Sound** (Jamie, 2026-12-14; docs/FEEL.md "Emotes"). An emote's sound plays with its
  animation on the pitch, once, from frame zero, while SOUND is on; there is no new
  setting. The sound index (`/art/emotes/sound-index.json`, beside the catalog) and the
  WAVs (`sounds/<id>.<hash>.wav`) are the site's. A WAV is fetched and cached by its
  address with the animation (never while SOUND is off), and plays only when the index's
  format is "wav" and the catalog revision, the animation revision, the size and the
  SHA-256 all check out and it is in when the animation starts; else
  silent. The players' play at full volume and the crowd's at half, one crowd sound at a
  time (another is skipped while one plays). A newer emote at a player's place fades the
  older sound over 12 ms. The lists never sound.
- **Most used**: the top three, 3 across on their bubbles, with "N times", on your profile, a player's tag page and a
  pitch's card ("Most used here"), hidden when there are none (`MostUsedSection`).
- The Vision Pro has no online play and shows none, and so plays no sound. There are no
  replays on the phone, so nothing for them (sounds included). No count is added (docs/ANALYTICS.md).
- Differences from the web: the name tag and Most used's "N times" are 14 pt (the
  design's least; the web's count is 13 px), the button 48 pt tall; the meter's insets do
  not move the places. The Locker pushed from your profile keeps the tab's look over the
  sky, its own back button standing where the web has none.
- `EmotesTests` and `PitchEmotesTests` hold the catalog, the calls and the wire, and that
  the button stays through the aim without touching the throw, which stages send, and the
  local emotes. On the
  simulator, with the web's `public/` served on 127.0.0.1:4322 as the site,
  `EMOTES_REVIEW=1` (three favorites) or `full` (eight) and `MATCH_REVIEW=emotes` (the
  picker) or `emoted` (one at each place), any other `MATCH_REVIEW` with `EMOTE_OPEN=1`
  (the real picker open on that screen, the aim or the end card included), or `emoteshop` / `emoteprofile` with
  `SOCIAL=accounts,pitches,badges,chips,emotes`, `REVIEW_ACCOUNT` and `CHIPS_REVIEW=1`
  (`locker`: a balance, two match payments and a badge),
  are the review pictures; `HOME_TAB=locker` opens the Locker, and `EMOTE_PAGE=shop`,
  `card` (a Club emote), `short` (a Pro one), `owned`, `fullsaid` or `bottom` opens the
  Shop, its card in each state, the eight-favorites line or the page's foot.

## An iPad as the pitch display

The owner, 2026-12-04: "I do also want to bring the kiosk option to iPad so friends could
use a spare iPad as the pitch display while they are playing." An iPad shows a pitch the way
the Apple TV does (docs/TVOS.md): the iPad makes it, the players scan its code and throw on
their phones, and the iPad shows the match broadcast-style. It is the TV's own code, not a
copy: the TV app's screens and model are in `PitchDisplay/` at the top of the repository,
a folder built into both the TV app and the iPhone and iPad app (`DisplayModel`, the views,
the attract match's board), and `DisplayPlatform.swift` holds what differs.

- **Where it is.** Pick a pitch's foot, on an iPad only, has PITCH DISPLAY beside YOUR GAMES, with
  one line on what it does (`DisplayWords.offer`). It leaves any pitch the iPad is on and
  covers the game with the display (`GameModel.openDisplay`, `DisplayHost` over
  `GameView`). HOME on the display's start screen closes it (`DisplayModel.close`: every
  pitch and the kiosk pitch left, the attract match let go) and Pick a pitch is back. A
  pitch link opened while it shows closes it first.
- **What it shows.** Everything the TV's does: the start with its pitch's QR code over the
  computer's attract match, CHANGE PITCH, the screensaver after a minute, the lobby the phones
  run, the broadcast, the instant replay and the winner card, and its two settings, Stay on as
  a kiosk (the iPad never sleeps on the start screen) and Screensaver sound. HOME stands where
  the TV has PLAY ON THIS TV.
- **A finger for the remote.** Every button is pressed where it is. A tap on the
  screensaver brings the menu back and presses nothing. A tap on the match shows two
  controls at the top for 5 s: WIDE VIEW (or THROWER’S VIEW), the TV's Play/Pause, and
  LEAVE PITCH, the TV's Menu, asking first where the TV asks. With VoiceOver on they stay.
  The remote's focus sections and commands are nothing on the iPad (`remoteSection`,
  `onRemoteExit` and the rest).
- **The size.** The TV's screens are drawn for 1920 by 1080 points; the iPad lays them out
  at that size and its window's shape and scales them whole (`DisplayScale`): about 0.71
  on a 13-inch iPad on its side and 0.59 on an iPad mini, so the TV's 30 pt words read at
  18 to 21 pt. Upright the scale is the width's and the screens have room under them; on
  its side is the way to stand it. The pitch itself is drawn at the screen's scale, at most
  2, as the game's board is.
- **Counts** (docs/ANALYTICS.md): `display_opened`, its own three screens and match start
  and finish, and the TV's other actions, told apart by the platform.

Lock a patio iPad to the display with Guided Access (Settings, Accessibility): the app
has no lock of its own. Keep it on power: Stay on as a kiosk keeps the screen lit.

## One device in use (web 3.2.25, pitch server 42)

Jamie, 2026-12-19: a player stays signed in on every device but plays on one at a time;
the Apple TV is apart (the web's backend/api/API.md "The device in use", PROTOCOL.md
section 5 "release"). Every signed-in call from the iPhone, iPad and Vision Pro says
`x-throwing-wood-active: 1` (`AccountAPI.inUse`); the TV's and the iPad display's do not.
The card keeper asks for its card for the pitch entered (`CardKeeper.use(pitch:watch:)`:
`account/card-token { pitch, watch? }`, off a pitch no body), so playing there, and the
hourly renewal while there, keeps this device the one in use. A `409 active-elsewhere`
leaves no card and `elsewhere` (not signed out; the next join asks again). The first
join waits up to 3 s for that card (`PitchCards.waitFor`, the web's cardWaitMs): a
player whose account is in use elsewhere is not joined as a guest but shown
`Stage.elsewhere` (`ElsewhereCard`, `ActiveWords`: "Playing on another device", USE HERE
and HOME); a watcher watches as a guest. A refusal that comes after the wait takes the
guest joined meanwhile off and says the same (Codex on web #556). The pitch's own
`elsewhere`, refusing a join or told to a joined player, is final: the player stops for
good, never reconnecting; a joined watcher watches on. USE HERE is `POST
account/use-here`, then the card renewed for the pitch and the pitch entered again; on
failure the line says "That did not work. Try again in a moment." An emote purchase
refused `active-elsewhere` says "Playing on another device" in the Shop. Tests:
`OneDeviceTests`, `AccountTests.theDeviceInUseIsSaidOnTheCalls` and
`theCardKeeperHearsAnotherDeviceInUse`, `WordsContractTests.activeWordsAreTheWebs`.

## Leaving and reconnecting

A dropped socket retries with the same device member ID: the first time at a random
wait under 300 ms, then 1 s doubling to 10 s, each a quarter either way at random (the
web's numbers). The device coming online or the app becoming active retries at once
(or sends a `ping` on an open socket). The literal `ping` goes after 20 s with nothing
heard, and no answer in 10 s means a dead socket. A lobby write or START unanswered in
10 s reconnects to find out. The rejoin resumes by sequence (the missed actions, or the
whole match from its head when too far behind) and actions still on their way go again
with the same ids, answered once. Background closes the socket, keeping the pitch in
memory; foreground rejoins. Home leaves the pitch. The pitch server hands the host on
by itself when the host leaves or is away; nobody claims it. Still not connected after
8 s, the screen says it cannot reach the server and the client keeps trying; a drop
after joining stays RECONNECTING. `replaced`, and a join refused as full, no-pitch,
bad-member, bad-role, already-joined or bad-message, end the client for good. Every
such state offers Home.

When the member whose turn it is has gone, the others are told (the web's pitch.js
`awayLine`, its words the contract's `away` table, `AwayWords`): "NAME IS AWAY." and who
plays for them, as the engine's seats decide it (`pitch.shownActor`: a throw goes to its
owner, else the first connected teammate, else the host; a raise or punishment kubb to any
connected member of the side, else the host): "YOU THROW FOR THEM.", "HOST THROWS FOR
THEM." (RAISE, PLACE), or, with the host away too, "WAITING FOR THEM TO COME BACK."
(`PitchController.awayLine`, `OnlinePitch.awayLine`). Nothing for a computer's turn,
outside a match, or for the one away. iPhone, iPad and Mac show it as a plate under the
header above the Watching row (`AwayLine`); the Apple TV under its score bug.

## A watcher keeps up (the web's game.js `catchingUp`)

Players skip their playbacks and throw again at once, so a watcher who played every
throw through fell turns behind (Jamie, 2026-12-19: "I was on turn 12 and the players
were on turn 14"). A watcher (an observer, or a member with no side) with others'
actions waiting behind the throw playing skips it, until it is within one throw of live,
then plays at full length again (`OnlinePitch.catchingUp`). Behind, in this order (web
3.2.23, throwingwood-web #552):

1. the next action is taken without waiting for its aim to play out, when more than it
   waits (`drain`);
2. the throw's playback is skipped, once its recording is there (a throw still being
   computed keeps its slices a frame each);
3. no rest after the skipped throw;
4. a raise it would watch, another member's or the engine's own after a throw, ends at
   once (`finishRaiseShows`).

The last action, with nothing behind it, plays at full length with its rest and raises.
Players are never hurried; their watched raises run `RaisePace.catchUp` (2) times faster
more for each action waiting (the web's lift.js `catchUp`). `WatcherCatchUpTests` throws
faster than a throw plays and holds a watcher back eight actions;
`OnlineRaiseTests.aWatcherBehindEndsTheRaisesItWouldWatch` the raises.

## Scope and verification

The addresses live in `PitchConfiguration`, one value each: the pitch server
(`wss://pitch.throwingwood.workers.dev`), the API
(`https://throwingwood.com/api/`) and the site. A Debug build takes
`PITCH_SERVER_URL`, `PITCH_API_URL` and `REELS_URL` from the environment, and a
simulator build defaults to 127.0.0.1 (the pitch server's `wrangler dev` on 8797, the
API stand-in on 8798). The Kit's tests run against `FakePitch`, an in-process pitch
server written from PROTOCOL.md, and `LocalPitchServerTests` plays a short match over
real sockets against the pitch server's own `wrangler dev` on 127.0.0.1 when
`PITCH_LOCAL_URL` names it. No review harness retakes the pictures below: the one that made them needed the web's
retired rooms server. One on the pitch server's `wrangler dev` is open work; the app's
simulator checkpoints (`ONLINE_REVIEW`, `OnlineReview.swift`) are ready for it, and the
modes below are its scenarios.
Review images and baselines are in docs/review/online.
The two phone sizes use the same scenarios and the existing tile comparator.
With --landscape left or right the same scenarios run on a phone on its side,
named `<phone>-landscape-<mode>.png` (the 16e turned right, the Pro Max left).
The match takes the web's wide arrangement, and the lobby
and menu cards scroll from their titles (docs/RENDER.md "A phone on its side").
The plan block at the far edge and the raise and punishment bar are the solo
screen's own views, shown online only to the player who acts; the online review
scenarios watch, so their pictures show neither, and the solo pictures stand
for both.
With --scene night or neon (capture only) the host picks the scene in the lobby
before the picture, named `<phone>-<scene>[-landscape]-<mode>.png`, e.g.
[the night lobby](review/online/iphone-16e-night-host.png) and
[neon](review/online/iphone-17-pro-max-neon-host.png).
With --ipad the same scenarios run on the iPad mini and the iPad Pro 13-inch
(`ipad-mini-<mode>.png`, `ipad-pro-13-<mode>.png`, and `-landscape-` turned left):
the same screens on a bigger screen (docs/RENDER.md "An iPad"), the cards at the
web's widths and centred, e.g. [the lobby](review/online/ipad-mini-host.png),
[on its side](review/online/ipad-pro-13-landscape-host.png),
[Send feedback](review/online/ipad-mini-feedback.png) and
[a match, watching](review/online/ipad-pro-13-landscape-flight.png).

| On its side | Small iPhone | Large iPhone |
| --- | --- | --- |
| Play online | [16e](review/online/iphone-16e-landscape-entry.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-entry.png) |
| Join a pitch | [16e](review/online/iphone-16e-landscape-join.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-join.png) |
| Lobby, sharing | [16e](review/online/iphone-16e-landscape-share.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-share.png) |
| Lobby, host | [16e](review/online/iphone-16e-landscape-host.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-host.png) |
| Lobby, guest | [16e](review/online/iphone-16e-landscape-guest.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-guest.png) |
| A match, watching | [16e](review/online/iphone-16e-landscape-flight.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-flight.png) |
| Handoff | [16e](review/online/iphone-16e-landscape-handoff.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-handoff.png) |
| Winner | [16e](review/online/iphone-16e-landscape-winner.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-winner.png) |
| Menu | [16e](review/online/iphone-16e-landscape-menu.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-menu.png) |
| Send feedback, a throw | [16e](review/online/iphone-16e-landscape-report.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-report.png) |
| Send feedback, something else | [16e](review/online/iphone-16e-landscape-feedback.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-feedback.png) |
| Pitch not found | [16e](review/online/iphone-16e-landscape-notFound.png) | [17 Pro Max](review/online/iphone-17-pro-max-landscape-notFound.png) |

The phone uses the pointer dial, native sharing, pickers and a HUD for the phone upright or on its side.
Archived replay playback, embeds, browser shortcuts,
and the browser's full menu are outside this screen. The phone does
not resume a room after process termination. A player can rejoin by link or
code with the same member ID. An incoming pitch link uses the same join flow
as a pasted link. See [Universal Links](UNIVERSAL-LINKS.md) for activation.

### Pitch discovery contract

The phone, tablet and TV stop asking for discovery when openGames is off.
A scheduled refresh clears its timer before fetching. Incoming pages keep the
first occurrence of a code. Only the viewer's playedAt dates "you played here".
Older servers omit that date and the row still works.

The web owns tests/fixtures/social-contract.json. Run scripts/social-contract.sh
sync from this checkout when that contract changes and check with the same
script without arguments. SocialContractTests exercises the local copy offline.

## Sign in with Apple

iPhone, iPad and Mac Catalyst use the same account endpoints as the web.
The native client asks for an app challenge without an Origin header.
The system button in Account.swift sends state and nonce to Apple. Only the
account API receives the verifier. An unrecognized subject needs a choice,
with email first for a returning player. The code and identity token are
never saved. Only a session opened through Apple keeps its credential
identifier with the session cookie in this device’s Keychain. Refresh checks
that credential at launch, on foregrounding and when Apple announces a
credential change. A failed check can be retried. Losing authorization ends
that session without deleting the player or signing out a separate email login.

Settings → Sign-in methods shows the player before linking. Linking needs
fresh email proof. A linked Apple can be managed, and disconnected after proof
of an independent email, while any of appleLink, appleSignIn and
accountRecovery is on (`Account.manageable`). A verified backup address and
disconnecting Steam need accountRecovery. See the reference
[API contract](https://github.com/jthingelstad/throwingwood-web/blob/main/backend/api/API.md#sign-in-with-apple)
and [web implementation](https://github.com/jthingelstad/throwingwood-web/pull/569).

Local builds default to TW_APPLE_SIGN_IN=NO. For the next 3.3 build,
scripts/testflight.sh selects TW_APPLE_SIGN_IN=YES for iOS and Mac
Catalyst. Before export it checks the app, profile and signed entitlement
on each architecture. The site’s appleSignIn, appleCreate, appleLink
and accountRecovery switches start off independently. Test with isolated
accounts before rollout. TV keeps its phone approval flow. Vision Pro uses
the original entitlements.

## Approving Steam

With `social.steamPair` enabled, Settings → Sign-in methods → Link Steam
accepts the full Steam code on iPhone, iPad and Mac Catalyst. The QR still
opens the browser. Compare the player, tag and code before choosing Approve.
The [pairing API](https://github.com/jthingelstad/throwingwood-web/blob/main/backend/api/API.md#pair-steam-with-a-phone)
requires fresh Apple or email proof. Approval only reserves the player and
can be withdrawn while waiting for the desktop. A lost response offers the
same cancellation. Neither request claims the active device. Only the game
on Steam can finish the link. TV codes stay separate.

# Throwing Wood for Apple platforms: agent guide

Kubb: Throwing Wood for iPhone and iPad, plus two more apps from the same package: the
Apple TV app (`ThrowingWoodTV`; docs/TVOS.md) and the Apple Vision Pro app
(`ThrowingWoodVision`, a solo game; docs/VISIONOS.md). The game itself is
[kubb-engine](https://github.com/jthingelstad/kubb-engine), the Lua rules, physics and
session the web (throwingwood.com, repository `kubb.thingelstad.xyz`) and the Playdate run
too. **The web is the reference client**: its words, numbers, layout and protocol come
first, and this app follows them. `README.md` is the overview for people; this file is the
working rules; `docs/` is how things work (map at the end). `CLAUDE.md` is a symlink to
this file. The workstream's state is `STATE.md` in the private `throwingwood` repo.

## Rules

- **This repository is public.** Never commit a team id, an email, a local path, keys or
  signing files. `Config/Signing.local.xcconfig` and `Config/AppStoreConnect.local` are
  ignored by git.
- **Pull requests only**; rebase merges. Codex reviews each one: fix or answer every
  finding. Jamie's standing approval: merge your own pull request once CI is green and
  Codex is handled.
- **Releases.** `scripts/testflight.sh` has standing approval to sign and upload to
  TestFlight from Otto (Jamie's Mac). Jamie submits for Beta and App Review, manages tester
  groups, price and account settings, and approves any install on a physical device.
  docs/DISTRIBUTION.md is the record.
- **The App Store's words are Jamie's** (2026-12-15: "We need a way to get that content
  more personal"). Every field App Store Connect shows or App Review reads lives in
  `docs/store/APP-STORE-TEXT.md`, and App Store Connect gets exactly that text. Don't
  write or polish its prose: keep the facts in `docs/store/LISTING.md` true to the build,
  and under a field that stops being true add a **Check:** line for Jamie. Only fields
  marked Jamie's are submitted.
- **Where it runs.** Xcode, simulators and Swift tests need a Mac: use Otto through Remote
  Control. A cloud session can edit, read and run the shell checks only.
- **Worktrees go beside the checkout, never inside it.** On Otto make a side worktree in a
  folder of its own outside `throwingwood-ios/` (never a `.wt/` in it):
  `scripts/testflight.sh` refuses a checkout with any untracked file, and a `.wt/` folder
  inside it once stopped an upload. Remove the worktree when its pull request merges.
- No third-party Swift packages. No `withTaskGroup` (the optimizer has broken one in a
  sibling app).
- **Counts, not analytics of people.** The apps send only anonymous counts of screens and
  actions from the fixed list in docs/ANALYTICS.md (`AppCounter`), never an identifier,
  name, code or anything typed, and never from a Debug build, a simulator or a test. No
  analytics SDK. A new count is a row there first; a new kind of data is a privacy change
  (docs/DISTRIBUTION.md "App Privacy worksheet").
- **Never point a test or review tool at production**: no connection to throwingwood.com's
  pitch server or live api; every simulator, script and review socket stays on 127.0.0.1.
  Never send a real share. Never write in the kubb-engine or web checkouts from here.
- What the game is (levels, modes, how the throw works, when the app takes a new engine
  tag) is Jamie's call: bring options with a recommendation.
- Shut the simulators down when done: `xcrun simctl shutdown all`.

## The version a player sees

`<app version> (<engine version>)`, e.g. `2.0.0 (1.13.10)`, and the app's version alone
when the engine has the same number, `2.1.0` (Jamie, 2026-12-08: the engine's version
follows the release, kubb-engine docs/VERSIONING.md "Versions follow the release"). "Also
plays" in the detail lines names the previous release's engine when the build carries it.
Built in one place,
`VersionLabel` (KubbRenderer), from `VERSION` and the carried engine's `engineVersion`
(read from the engine, never typed). The build number is a detail line (`build 496`). It is
at the foot of the menus and in a feedback report's `build.label`, never on the pitch wire,
a kept match or a shared replay. All Apple apps share one version: bump `VERSION` and
`MARKETING_VERSION` together; the build number is the TestFlight script's. The next App
Store release is 3.1 (2026-12-14); docs/store/ holds its words (APP-STORE-TEXT.md,
Jamie's), their facts and the review steps.

## The engine must match the web's, bit for bit

A match on a phone and one in a browser are the same match only if every hash agrees.

- **Lua 5.4.5** (lua/lua at be908a7d, wasmoon 1.16's Lua) in `CLua`, with
  `config/twl_config.h` force-included: a fixed `luai_makeseed`, `system()` stubbed, every
  libm name renamed to musl's.
- **musl 1.2.5's math** in `CMusl`, never Apple's libm: every musl symbol is renamed
  `twm_*` (`include/twm_names.h`). Both C targets build with `-ffp-contract=off
  -fno-builtin -fno-modules`; don't drop any of them. `scripts/check-libm.sh` fails
  if CLua or CMusl references anything Apple's libm exports (the full suite and
  `full.yml` run it). Update Lua or musl only with
  `scripts/vendor-c.sh`, recording the source and sha256 in the target's `NOTICE.md`.
- **The game's Lua** is a tagged kubb-engine release, named once, `TAG` in
  `scripts/vendor-engine.sh`, and the previous release's, `OLDER` (empty since 3.2: the
  app carries 3.2 alone, docs/ENGINES.md).
  `sync` copies each tag's tree (never a working tree) from the kubb-engine checkout
  beside this one into `ThrowingWoodKit/Sources/KubbEngine/Engine/` (`OLDER`:
  `Engines/<major.minor>/`), with the golden driver and corpus into
  `Tests/KubbEngineTests/Fixtures/golden/` (`OLDER`: `Fixtures/engines/<major.minor>/golden/`).
  `check` (in CI) verifies every file against its engine's `engine.json` and each corpus
  against its tag (a hash-neutral patch keeps the corpus of the release it retains). Never
  edit the vendored files: fix kubb-engine, then move to its next tag.
- **Two engines: this release's and the previous release's** (Jamie, 2026-12-08: "the
  Apple apps carry their own release's engine and the previous release's"). App 3.2 is the
  exception: it carries 3.2 alone (Jamie, 2026-12-17: "We are REMOVING SUPPORT FOR ALL
  OTHER ENGINES"), so online play needs 3.2 on both ends. New solo,
  practice and watch start on the newest; the older plays only a pitch whose engine is it
  (`pitch.engineFor`) and a kept unfinished solo match made on it. A saved game, replay or
  pitch from any other engine is never played: it says `VersionWords.oldMatch` and breaks
  nothing; a pitch with a player on another build says who must update. docs/ENGINES.md
  is the rule and the steps.
- **Moving to a new engine release:** read its CHANGELOG and docs/CLIENTS.md section, set
  `TAG` (a new release's minor moves the old `TAG` into `OLDER`; docs/ENGINES.md), run
  `scripts/vendor-engine.sh sync`, then the focused adoption tests. Every golden
  action must match: a failing golden test is a determinism bug, never a fixture to
  regenerate (the corpus is made on the engine's reference platform).
- **Starting the engine.** `Engine(appVersion:)` boots `session/api`, then calls
  `engineVersion` (must equal `engine.json`'s), `useTune {name = "pointer"}` and
  `setClient {label = "ios <app version>", location = "throwingwood.com"}`.
- **The maths probe.** `Fixtures/math-probe.json` holds arguments where Apple's libm and
  musl differ, with the web's answers; `mathIsTheWebsMath` checks them.
- Since engine 1.10 and 1.11 the pitch is flat and fixed for a match: `ground` is fetched
  once per installed match and drawn until the next. The renderer's relief paths are no
  longer reached (docs/ENGINES.md).

## Testing

- `swift test --package-path ThrowingWoodKit`, and optimized:
  `swift test -c release -Xswiftc -enable-testing --package-path ThrowingWoodKit`.
- Simulator: `cd ThrowingWoodKit && xcodebuild test -scheme ThrowingWoodKit-Package
  -destination 'platform=iOS Simulator,name=iPhone 17'`.
- The app: `xcodebuild -project ThrowingWood.xcodeproj -scheme ThrowingWood
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`.
- The five-minute pull request jobs verify the vendored engine, sync rollback and version
  arithmetic. Swift changes also exercise the affected targets in parallel: a sample of kit
  tests and simulator builds of each affected app and its UI test bundle. Markdown-only changes skip the Mac jobs. Run focused tests on Otto for the
  behaviour you changed.
- The full suite runs once per build uploaded to TestFlight: `scripts/testflight.sh` runs
  `scripts/local-check.sh <sha>` in a fresh worktree (vendors, every Debug and optimized kit
  test, both configurations' libm scan, the iPhone app and its scene picker UI tests; the
  Debug tests, the optimized build and tests, and the UI tests run side by side), keeps the
  log under `build/testflight/` and posts `release-tests` on the SHA. A failed phase stops
  the release. A build number App Store Connect already has stops it before the suite.
- Online tests run the real client against `FakePitch`, an in-process pitch server written
  from the web's PROTOCOL.md. Against the web's own `wrangler dev` (port 8797, local only):
  `PITCH_LOCAL_URL=ws://127.0.0.1:8797 swift test --package-path ThrowingWoodKit --filter
  LocalPitchServerTests`.
- Review pictures (docs/review, docs/store) come from a Release simulator build with
  `tools/review-set.sh <group>` and the tools docs/RENDER.md "Retaking the review set"
  names. Look at every changed picture on both the 16e and the Pro Max before committing.
  Synthetic scenes and pictures use invented names only.

## Proving Apple's libm fails (manual, not CI)

The golden tests mean something only if Apple's libm would fail them:

```sh
cd ThrowingWoodKit
KUBB_APPLE_LIBM_PROOF=1 swift test -c release -Xswiftc -enable-testing \
  -Xcc -DTWL_APPLE_LIBM --scratch-path .build/apple-libm
rm -rf .build/apple-libm
```

It must fail: `appleLibmDiffersOnTheProbe` shows Apple differs, `mathIsTheWebsMath` fails,
and every golden match leaves the corpus within a few actions. It is not in CI because a
future Apple libm could round these arguments musl's way.

## The game on the phone

Read the doc before changing the part it covers. Keep the web's numbers and words.

- **The throw** (since app 1.10; the timed backswing since 3.1): the timed throw is the
  one throw. Tap THROW and the ring drops on its own; tap in the stripes for POWER, and the
  swing starts; tap on the solid mark to RELEASE (`TimedThrow`, the web's
  `src/game/timed.js` number for number, speeds by the device's throw, judged on
  `UITouch.timestamp`). It is drawn as a light heads-up bar above the THROW button
  (`ThrowHud`, the web's `throw-hud.js`), with an idle ghost of the gesture
  (`ThrowGhost`). ARC and TILT slide from their closed plates. STAND has no plate: two
  fingers walk the stance; VoiceOver keeps an adjustable Stand element. Clock, Linear and
  Direct are gone from the iPhone; their geometry stays for layout. The Vision Pro throws
  it too, from a hand's pull (`SpatialPull`), or on the board's THROW, THROW, POWER and
  RELEASE as on the web, on a larger see-through plate (`TimedHud`; docs/VISIONOS.md), and
  the Apple TV the same three from a remote click or a controller's A (`CouchThrow`,
  docs/TVOS.md "Playing on the TV").
  docs/RENDER.md "The meter".
- **Renderer, layout and input** (`KubbRenderer`, `PitchSession`, `WideLayout`, the tray,
  the minimap, the verdict, a phone on its side, an iPad and its windows, Pick a pitch,
  the drive, scenes, the app icon): docs/RENDER.md. Keep physics,
  cameras, slow motion and verdicts in the engine's session. Lay out from the window's
  size, never the device's; keep every frame in the safe area (`WideLayoutTests`).
- **Solo flow, raising, the throw to go, the computer's speed, persistence, feedback,
  Kid matches**: docs/MATCH.md. Raises the engine makes are watched from its own list
  (`need.setup.settled`); never compare poses between frames in Swift to find them.
- **Online play** (`KubbPitch`: `PitchClient`, `PitchAPI`, `PitchController`): its
  contract is docs/ROOMS-CLIENT.md, its screen and lifecycle docs/ONLINE.md, the
  references the web's `backend/pitch-server/PROTOCOL.md`, `backend/api/API.md` and
  docs/MULTIPLAYER.md "What the iPhone app mirrors". Lobby, seat and sync rules are the
  engine's `pitch.*` alone; keep engine JSON as raw text.
- **Sound and haptics**: docs/FEEL.md. Keep SOUND and HAPTICS independent; real haptic
  feel needs a physical phone.
- **Apple TV and iPad pitch display**: docs/TVOS.md; the screens are `PitchDisplay/`,
  built by both apps, never forked per app.
- **The pieces, the pitch and the scenes' colours are the engine's**: the 3D pieces' models
  and paint, the stake's too (`wood.piece`, the Vision Pro), a kubb set's paint, the sets'
  order and names (`wood.sets`, `Wood.swift`), the pitch's lines and stakes (`wood.field`,
  `PitchField.swift`), each scene's ground colours and the flat pieces' tones
  (`wood.palette`, `ScenePalette.swift`, `PiecePaint.of`), the web's values (Jamie,
  2026-12-05), and the king's crown depth (`kingNotch`, measured from the engine's king). Never keep a copy in Swift: a colour, line or model changes in kubb-engine.
- **The 1.0 design** (`ThrowingWood/Design.swift`, the day's `SceneSkin`): ink `#16130f`,
  paper, marigold the one go colour per screen, violet Team B; 3 pt ink lines, radius 6
  on controls and 8 on cards; Londrina Solid for titles, buttons and flags, Inter for the
  rest, nothing under 14 pt; every pressable thing 48 pt on a phone, never under 44. Three
  buttons (go, plain, quiet), one `Segmented` bar for two to four choices, `FormRow`,
  `CardScreen` (one copy of the rows in one scroll view, never two in a `ViewThatFits`).
  A scene swaps the colours and nothing else (`SceneSkinTests` 7:1, `DesignTests`).

## The pitch and the online screen

- Engine 1.5 and later: nothing another member sends is trusted. Every incoming action
  goes through the engine's `applyFrom`; a head is never adopted (`rebuild`); the throw to
  go is blind by commitment and reveal; a refusal is the match out of step, never a
  resync. Tests make honest throws, never a scripted launch, wherever another member
  checks them.
- The pitch server's revision 2: `rev: 2` on every join, the member's key kept per pitch in
  the Keychain (never logged), `update` is final ("Update to play online").
- Addresses are `PitchConfiguration` (pitch server, api, site), with Debug overrides and
  127.0.0.1 on the simulator. The pace between actions is `Pacing`, the web's
  `pacing.js`.
- HOLLER phrases are one list, `Holler`, the web's, bundled and replaced only by the
  site's `/hollers.json` (`HollerCheck`, read as `/look.json` is); a receiver shows only
  exact members, and nothing sends a retired word (docs/ONLINE.md "HOLLER").
- Emotes (3.0) replace HOLLER while `emotesShown` (`social.emotes` or the chips answer's
  `preview`): then no HOLLER anywhere. Their catalog and art are the site's
  (`/art/emotes/catalog.json`, `EmoteStore`), never bundled; an unknown id is ignored
  (docs/ONLINE.md "Emotes"). So are their sounds (`sound-index.json`, checked against the
  catalog and animation revisions and the SHA-256, else silent; docs/FEEL.md "Emotes").
- The share card and the link card keep the web's docs/CHECKS.md words; the share `g`
  matches the web byte for byte but for `client: "ios"`. Nothing is sent before GET THE
  LINK. There are no highlight reels (Jamie, 2026-12-14: "remove reels entirely and just
  focus on replay on the web"): a shared match gets a link to its replay on the web.
- The app reads the site's `/versions.json` to tell a player to update (`UpdateCheck`);
  every version must keep it, and tests stub every fetch. From 2.1 it reads the whole file
  (`RemoteSettings`, the web's docs/VERSIONS.md "What the Apple apps mirror"): each
  platform its own block, the pitch server, the feature switches and the announcement
  (docs/ONLINE.md "Telling a player to update"). A pitch's link and the site's addresses
  are `PitchEndpoints`' alone; nothing else spells them. The site's `/names-words.json`
  is read the same way (`NamesWordsCheck`) and given to every engine (`ServedNames`,
  `names.extend`), only from that fetch (docs/ONLINE.md "Names"). So is `/look.json`
  (`LookCheck`): a look the wood engine would take is kept and given to it as it is made
  next launch (`ServedLook`, `look.apply`), so every colour read from `wood.*` follows the
  site (docs/ONLINE.md "How the game looks").
- Chips (3.0) are the api's to pay: the app shows them in the top bar's pill and the
  Locker (3.1) while `social.chips` is on or the api's answer says `preview` (the Locker
  also needs emotes or the preview, as the web's `tabsNow`), and every signed-in api call
  carries the device's time zone as `x-throwing-wood-tz` (`ChipsZone`, docs/ONLINE.md
  "Chips").

## Computer players

A pitch team may hold computer players beside its people, each at its own level. The
host's controls call the engine's `addComputer`, `setComputerLevel`, `moveComputer` and
`removeComputer` through `PitchController`, which decide every rule; the words are the
web's (`SeatWords`). A level (Beginner, Club, Pro; Kid mode is gone from the apps, and since 3.2 from every pitch too) is the computer's only. A person
has a throw, Easy, Standard or Hard: Easy swings slower (since engine 3.1.1 on Standard's
bars), Hard has smaller targets
(`ThrowChoice`, the device's `pitch.throw`, Standard sent as nothing).

## Names are generated, or typed and judged (3.0)

A name is generated, with one exception from 3.0: while `/versions.json`'s
`social.typedNames` is on (on since web 1.80.0), a signed-in player may type their own name (the
player card) and a lasting pitch's name (making it), the web's src/ui/typed-name.js
(`TypedNameField`, `TypedNameModel`). The engine judges the shape as they type
(`Names.typed`), and the api judges the name before keeping it: a word list, then Claude
Haiku (backend/api/API.md "Typed names"). A refusal (`NameRefusal`) is said under the
field with the api's suggestions. The device's own name stays generated. A typed card name
goes on a pitch only from the signed card, and only while every member takes typed names
(`PitchController.cardName`, `typedSafe`); else the engine's generated stand-in goes
(docs/ONLINE.md "Names"). Guests, team names and Quick Pitches stay generated. Signed in with a profile, the
player is their profile's name everywhere (`GameModel.profileName`, `playedName`; the
web's profile.js, Jamie, 2026-12-10: "we ONLY use generated names for anonymous users"):
no picker, CHANGE or SHUFFLE anywhere, the name changes only with EDIT PROFILE. A guest's
name shows plain with SETTINGS beside it and changes only in Settings (`YouName`). Every other
player and team name comes from the engine's word lists through `names.*` (`Names`,
`PlayerName`, `NameRowModel`), the web's behaviour and words: a guest's Settings shows
"Your name for now" with SHUFFLE (`GuestNameRow`, web 3.0.8), the player card the name
picker (`NamePickerModel`: a button per word, four names to take, SHUFFLE THESE), and CHANGE
only on a host's team name. What comes from someone else is judged by the engine, whole:
snapshots through `restore`'s strict door, replays and shares through `names.check`, the
lobby through `names.check({ document, members })`. Never read a snapshot's fields to judge
names, and never show a refusal's text. Every name is measured in the app's fonts
(`NameFitTests`).

## Where a setting lives

Device settings (a guest's name, sound, haptics, Hollers while emotes are off, the throw, app icon) are
Settings: a page over the tabs (the bars still showing) from the round gear in the home's top bar and from You's "Settings
and account" row (3.1, the web's settings.jsx: rows that open a centred card of choices), for
every player, and a card from every match menu. Signed in, the account's rows end that page
(email, newsletter, download, sign out, sign out everywhere after a question, delete). Your
profile is the You tab, signed in (signed out, SIGN IN stands in the top bar): face, name, tag,
king and city, the numbers, the badges' strip, Games and replays, Your pitches, EDIT and SHARE,
nothing from Settings (Jamie, 2026-12-11).
Game settings are the match options (the solo card,
the practice menu, the lobby), scene first from the engine's `pitch.optionRows`; a scene
decides its surface, kubb set and sounds, and no screen offers those separately.
`SettingsScopesTests` checks this.

## Docs

| File | What it covers |
| --- | --- |
| docs/RENDER.md | renderer, layout, input, the meter, scenes, review pictures |
| docs/MATCH.md | solo flow, raising, persistence, feedback, Kid matches |
| docs/ONLINE.md | the online screen, recording, lifecycle, names, shared links, update checks |
| docs/ROOMS-CLIENT.md | the pitch client's contract |
| docs/ENGINES.md | the carried engine and the per-engine machinery |
| docs/FEEL.md | sound and haptics |
| docs/TVOS.md, docs/VISIONOS.md | the Apple TV and Vision Pro apps |
| docs/DISTRIBUTION.md | TestFlight, App Store records, privacy worksheet |
| docs/ANALYTICS.md | the counts list |
| docs/UNIVERSAL-LINKS.md | pitch links opening the app |
| docs/store/ | the App Store's words (APP-STORE-TEXT.md, Jamie's), their facts (LISTING.md), App Review steps and the pictures |

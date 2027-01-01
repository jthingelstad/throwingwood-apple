# Agent reference

Detail moved out of [`AGENTS.md`](../AGENTS.md) so each session loads less. The rules are
in `AGENTS.md`; this page is the reference behind them. Read the section named there
before working in the part it covers.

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
`MARKETING_VERSION` together; the build number is the TestFlight script's. docs/store/
holds the App Store release's words (APP-STORE-TEXT.md, Jamie's), their facts and the
review steps.

## The engine: the detail

- **Lua 5.4.5** (lua/lua at be908a7d, wasmoon 1.16's Lua) in `CLua`, with
  `config/twl_config.h` force-included: a fixed `luai_makeseed`, `system()` stubbed, every
  libm name renamed to musl's.
- **musl 1.2.5's math** in `CMusl`, never Apple's libm: every musl symbol is renamed
  `twm_*` (`include/twm_names.h`). Both C targets build with `-ffp-contract=off
  -fno-builtin -fno-modules`; don't drop any of them. `scripts/check-libm.sh` fails
  if CLua, CMusl or CKubbPhysics references anything Apple's libm exports (the full suite and
  `full.yml` run it). Update Lua or musl only with
  `scripts/vendor-c.sh`, recording the source and sha256 in the target's `NOTICE.md`.
- **The game's Lua** is a tagged kubb-engine release, named once, `TAG` in
  `scripts/vendor-engine.sh`, and the previous release's, `OLDER` (none in 4.0:
  the app carries 4.1 alone, docs/ENGINES.md).
  `sync` copies each tag's tree (never a working tree) from the kubb-engine checkout
  beside this one into `ThrowingWoodKit/Sources/KubbEngine/Engine/` (`OLDER`:
  `Engines/<major.minor>/`), with the golden driver and corpus into
  `Tests/KubbEngineTests/Fixtures/golden/` (`OLDER`: `Fixtures/engines/<major.minor>/golden/`).
  `check` (in CI) verifies every file against its engine's `engine.json` and each corpus
  against its tag (a hash-neutral patch keeps the corpus of the release it retains). Never
  edit the vendored files: fix kubb-engine, then move to its next tag.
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
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`. For the
  screen tests, `CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=` in place of
  `CODE_SIGNING_ALLOWED=NO`: an unsigned app has no Keychain, and the lobby's test needs it.
- The pull request jobs verify the vendored files and version arithmetic on a Linux
  runner. The sync rollback test (BSD sed) runs in the kit job when the sync script, the
  vendored engines, the golden corpus or Package.swift change. Swift changes also exercise the affected targets in
  parallel: a sample of kit tests and builds of each affected app and its UI
  test bundle. No simulator starts on a pull request. `scripts/ci.py` shares the
  work out over few runners, because the account has five Mac runners, of three cores, for
  every pull request at once. **The kit** runs on up to three, each in three processes side by
  side (`scripts/kit-tests.sh`): most kit tests queue for one process's main actor, so one
  `swift test` leaves a runner idle. Suites are packed by `scripts/kit-costs.json`, each
  suite's seconds alone on a Mac (`swift test --no-parallel`, its "Suite X passed after"
  line); one not listed costs 1 s, so measure again when a suite grows past a few seconds.
  **The apps** build on one runner, or two when all three do.
  Every build starts from the one the `warm` workflow saves on each push to `main`
  (a pull request can read its base branch's caches and main's, not another
  pull request's); `scripts/build-cache.sh pin` sets mtimes so that only the files changed
  since that commit recompile. A new long-lived base branch belongs in `warm.yml`'s list.
  Builds are for the runner's own architecture; the archives build every one. Changed kit
  suites and the words and protocol contracts run with the kit. `scripts/smoke_device.py`
  picks each simulator by UDID. Scripts only a release runs start no
  Mac job (`RELEASE_ONLY` in `scripts/ci.py`); `scripts/test-ci.py` checks them on Linux.
- **The screen tests run on a Mac of ours before a merge**, not on GitHub's (Jamie,
  2026-12-24): there a pull request's Mac jobs waited 10 minutes for a runner at the median
  and 52 at worst, and tests that take 46 s here ran out of time. On the pushed branch,
  rebased on its pull request's base:

      scripts/ui-lane.sh changed

  It plays what the branch's changes select (changed UI suites and those of mapped screens;
  the whole bundle for a shared helper; the TV's start screen for a TV change), one
  simulator at a time, and records the result on the commit as the status `ui-tests`.
  `--all` plays everything. **Merge a pull request that touches app or UI test code only
  with `ui-tests` successful on its last commit**; CI's `changes` job prints a notice when
  one is needed, and `test` does not wait for it. A new commit or a rebase needs a new
  record. The slow net is `nightly.yml`: every iPhone UI test and the TV's start screen on
  `main`, once a night if `main` moved, blocking nothing, on three hosted Macs at once (the
  iPhone's in two halves). The release suite runs them all.
- How CI chooses what to run: the planner (`scripts/ci.py`) reads its lists from the test files. A suite's
  `@Suite(.tags(...))` (each test target's `CITags.swift`): `everyChange` runs on every
  kit change, `fullMatch` plays whole matches. A
  `// ci-reads: PitchController` line above a suite runs it when that kit source changes;
  a `// ci-screens: HomeShell` line in a UI test file runs that file's suites when that
  app file changes, and a kit source with that in its name. `KubbRenderer` in that line stands for
  every drawing file no suite names. A kit suite that reads the app's own files (through `#filePath`, as
  `SettingsScopesTests` does) runs when a file in that app folder changes; the planner finds
  those by itself. Otherwise a source runs its declared `<stem>Tests`, then its whole
  test module. Use the manual test workflow with broad enabled for all kit suites and
  every app's build, and the manual nightly workflow for the screen tests. A kit run is one parallel pass over its
  selection: no suite waits on the host's time (`KitClock`, below), so none
  needs a pass of its own.
  Markdown-only changes skip the Mac jobs. Run focused tests on Otto for the behaviour
  you changed.
- What the kit's suites really cost, measured serially (`swift test --no-parallel
  --xunit-output`, Debug, MacBook Pro, 2026-12-21, other sessions' load 4 to 10): 1,206
  timed tests in 189 suites, 518 s of test time, 520 s wall clock, against 620 s for the
  parallel broad run in CI, where 1,102 tests reported 100 s or more because they waited
  for the main actor. By target: KubbEngineTests 206 s, KubbRendererTests 246 s,
  KubbPitchTests 66 s. By tag: `fullMatch` 36 s, the rest 482 s. The
  costly suites: GoldenTests 161 s (6 tests), ControlsTests 60 s (33), SliceGoldenTests
  42 s (1), SoloTrailTests 33 s (14), SoloTests 21 s (13), SlicedPitchTests 18 s (5),
  WatchBadgesTests 13 s (11), SliceTests 13 s (4), SnapshotTransferTests 9 s (1),
  NeighbourTests 8 s (9), AttractMatchTests 8 s (2), NeighbourFrameTests 8 s (3),
  PitchEmotesTests 7 s (8), TrustTests 7 s (16); every other suite under 6 s. So the
  golden corpus, not the main actor's queue, sets a full run's floor, and a timing in a
  parallel run says how long a test waited, not what it cost.
- Time in the kit is a `KitClock` (KubbPitch/KitClock.swift): wall-clock milliseconds and
  a sleep. The apps take the default, `SystemClock`. A test hands a `ManualClock`
  (Tests/KubbPitchTests/ManualClock.swift, linked into KubbRendererTests/Pitch) and moves
  it with `advance(by:)`, which wakes each sleeper at its deadline: a ten-minute PIN wait
  or a thirty-second refresh runs in milliseconds and cannot expire under load. Before
  moving time past a timer, wait for it to sleep (`sleepers()`); `until { }` waits for
  work on other threads without moving time; `run(_:until:)` moves it on in steps while a
  whole conversation with a fake pitch plays out. On the clock: PitchClient (its backoff,
  answer, keep-alive and log waits), OnlinePitch (its `now`, the card wait, the
  unreachable timeout, the throw hold and the games look), PitchController (its presence
  tick and aim stamps, through its client's clock), PinGate, PickList, PitchEmotes (bots
  and the sweep), CardKeeper and `previewSound`. Chips and Badges keep their own
  injected waits. A test's remaining real-time sleeps wait for a message that must not
  arrive or stand in for a fake's latency; none waits on a kit timer.
- For a control expected to appear, `appears(within:)` checks the current screen first and
  falls back to the full XCTest wait. To check that something stays absent, keep the
  entire observation interval. Wait for transitions or asynchronous results explicitly.
- The full suite runs once per clean release commit and toolchain: `scripts/testflight.sh` runs
  `scripts/local-check.sh <sha>` in a fresh worktree (vendors, every Debug and optimized
  kit test, each configuration in one pass under `scripts/test-watch.sh`, as CI runs the
  whole kit, both configurations' libm scan, every iPhone UI test, the iPad-only tests, and
  every Apple TV UI test; the Debug tests, the
  optimized build and tests, the phone and iPad, and the TV lane run side by side, each UI lane one
  simulator at a time by UDID through `scripts/ui-lane.sh`, shut down when it ends;
  `LOCAL_CHECK_DISPLAYS=after` runs the TV after the phone instead). The TV's
  kiosk suite starts `tools/tv-crossplay.mjs` from a
  built throwingwood-web checkout beside this one (`WEB_CHECKOUT`), read only; without one
  the run lists it as skipped. The TV lane is advisory: its failures are
  printed as ADVISORY and do not stop the release, because the TV's focus tests failed when
  first run here (2026-12-21); `LOCAL_CHECK_DISPLAYS=required` makes them count. The run keeps the
  log under `build/testflight/` and posts `release-tests` on the SHA. A failed phase stops
  the release. A build number App Store Connect already has stops it before the suite.
- The web's contract (`contract/words.json` and `contract/api-exchanges.json`, vendored
  by `scripts/vendor-words.sh` at a web commit) holds the app to the web: `WordsContractTests` (lobby, sides, active,
  games) and `WordTablesContractTests` (pin, chips, pitchCard, you, end, outOfStep, scene,
  update, away) for words; `AnalyticsContractTests` for every counted name and platform
  spelling; `ApiContractTests` for `ApiNames` and `ApplePlatform`; `NumbersContractTests`
  for the shared timings. Each lists, with its reason, every contract entry the app has no
  counterpart for and every name it counts beyond the contract, so moving REF fails until
  each new entry is followed or listed. `ApiExchangesTests` hands every recorded api
  answer to the app's own call for its route (the real `AccountAPI` or `PitchAPI`, a
  stubbed fetch): the request must be the route's, a success must decode with the app's
  model, a refusal must come out as the app handles it; routes the app does not call are
  listed with the reason. All are `everyChange`.
- About's credits are the web's `contract/about.json`, shipped as `KubbRenderer/About.json` at
  `ABOUT_REF` in `scripts/vendor-words.sh`. Change a name, a link or a word on the web
  (`content/credits/`), then move the ref and run sync.
- Online tests run the real client against `FakePitch`, an in-process pitch server written
  from the web's PROTOCOL.md. Against the web's own `wrangler dev` (port 8797, local only):
  `PITCH_LOCAL_URL=ws://127.0.0.1:8797 swift test --package-path ThrowingWoodKit --filter
  LocalPitchServerTests`.
- Review pictures (docs/review, docs/store) come from a Release simulator build with
  `tools/review-set.sh <group>` and the tools docs/RENDER.md "Retaking the review set"
  names. Look at every changed picture on both the 16e and the Pro Max before committing.
  Synthetic scenes and pictures use invented names only.

## A clean build

A Swift warning fails the pull request: `scripts/ci-build.sh` builds the kit, its tests, the
iPhone, Apple TV and Mac apps and their UI tests with warnings as errors, and the `mac` jobs and
`warm` both build through it (the Mac app through `scripts/mac-build.sh --check`). It is only
in those scripts, so a warning does not stop you while you work: run
`scripts/ci-build.sh kit` or `scripts/ci-build.sh iOS <folder>` before you push. The vendored
C is compiled with `-w`, being somebody else's.

- CI's Xcode is the runner image's, older than ours, and the two warn about different things.
  A new image can bring new warnings: fix them in that pull request.
- Fix the cause. A warning about the main actor is often a real race: give the function or
  the closure the actor it needs, or hand it a copy of the value. `nonisolated(unsafe)`,
  `@unchecked Sendable` and `@preconcurrency` need a comment saying why they are true.
- One warning is left. Only an optimized Mac build shows it, which no required job makes:
  `Bundle.appStoreReceiptURL` is deprecated (`BuildChannel`, KubbPitch/Account.swift). Its
  replacement, `AppTransaction`, is asynchronous, and the channel is read at once.

## The Swift linter

`scripts/lint.sh` runs SwiftLint over every Swift file, checking only: it formats and
rewrites nothing. A second or two; CI's `checks` job runs it on Linux with the version the
script pins (`PINNED`, and the workflow's `VERSION` and `SHA256`: raise them together).

- `.swiftlint.yml` holds the rules for every file. The rules for the shipped code alone
  (force unwraps, `try!` and `as!`, `async` that never waits, a comparison with itself) are
  `SHIPPED_RULES` in the script: a test that force unwraps nil fails, as it should.
- `.swiftlint-baseline.json` holds the findings from before the linter, by file, rule and
  the line's text, so moving a line is free and changing one brings its finding back. It
  only shrinks: after fixing one, `scripts/lint.sh baseline` writes it again.
- A line that is right as it is says so:
  `// swiftlint:disable:next force_unwrapping` under a comment with the reason.
- Off, because here they mostly find code that is meant: `variable_shadowing` (410, nearly
  all `let side = side ?? .right` and locals named for a property), `unused_parameter` (178,
  a protocol's own parameters), `unneeded_throws_rethrows` (65, the same for `throws`),
  `redundant_nil_coalescing` (12, `?? nil` flattening a double optional),
  `optional_data_string_conversion` (66, bytes known to be UTF-8), `empty_count` (a badge's
  `count` is a number) and `return_value_from_void_function` (125, a habit).
  `unused_declaration` and `unused_import` need a full build's log.

## The script linters

`scripts/lint-tools.sh` runs ruff over the Python and shellcheck over the shell, for mistakes
and nothing about style, and changes no file. CI's `checks` job runs it on Linux. Both
versions are pinned in the script and fetched by `pipx`; the Python rules are `ruff.toml`. A
line that is right as it is says so with its reason: `# noqa: B023 (why)`, or
`# shellcheck disable=SC2034` under a comment.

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

- **The throw**: the timed throw is the one throw. Tap THROW and the ring drops on its
  own; tap in the stripes for POWER, and the swing starts; tap on the solid mark to
  RELEASE (`TimedThrow`, the web's `src/game/timed.js` number for number, speeds by the
  device's throw, judged on `UITouch.timestamp`). The button's steps, the late let-down,
  the half second before the next THROW and what the meter and button show after a tap
  are `TimedThrowInput` (tested in TimedThrowInputTests); BoardView feeds it touches and
  frames and makes the pitch calls it asks for. It is drawn as a light heads-up bar above the THROW button
  (`ThrowHud`, the web's `throw-hud.js`), with an idle ghost of the gesture
  (`ThrowGhost`). ARC and TILT slide from their closed plates. STAND has no plate: two
  fingers walk the stance; VoiceOver keeps an adjustable Stand element,
  and Aim left and Aim right as actions on THROW. Clock, Linear and
  Direct are gone from the iPhone; their geometry stays for layout. On Apple TV throw with a remote click or a controller's A (`CouchThrow`,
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
- **Power Kubb's moves** are the web's `src/modes/power/hud.js`: the meter is a button
  (`PowerDock`, `hand.shop`) that slides a tray of moves out beside it over the pitch
  (`PowerTray.swift`; one column, two on a low screen), and a move that is put on the
  pitch is aimed by a tap on it (`PowerAim.swift`) through the web's whole-pitch camera
  (`WholePitch.swift`, the web's `game/pitch-view.js`, drawing only). The engine says
  which moves there are, what each costs, whether it may be bought and where it may go;
  a refused spot says the engine's reason. The icons, the tray's colours and its timings
  are the web's own, written by `scripts/vendor-power-art.sh sync` from a pinned web
  commit into `KubbRenderer/PowerArt/` (`look.json` lists each file's hash;
  `PowerTrayTests` checks them): never type one in Swift. Apple TV and VoiceOver keep
  the card of buttons (`shopCard`): the remote has no pointer, and the card is the list
  VoiceOver reads. Pictures for a look: `PowerTrayLookTests` (on request).
- **Power Kubb's moves on the pitch and the meter's moments** are the web's
  `src/modes/power/fx.js` and `hud.js`. `PowerMarks.swift` reads the Power view's
  `effects` and `events` (`PitchSession.adopt`, `scene.marks`): a boulder's place until
  its turn, then the rock coming down and standing (a fixture in `Wood.swift`); a shield
  under and before its kubb; a shield flying apart, a healed kubb standing; the same on
  the small map. `PowerMoments.swift` (`PowerCalls`) is over the pitch: a throw's amounts
  from what paid them to the meter, DOUBLE and TRIPLE, a purchase called out, the move
  on the baton beside the hand, and the moves an earning brought within reach. A
  picture only: what a shield stops is the engine's. A throw's events are shown when its
  playback ends. Colours, sizes and timings come from `PowerArt/look.json`.
- **The Forge** (`ForgeScene.swift`) is the web's `src/modes/power/forge.js`: floor,
  rim, lava, crater wall, storm sky, embers, banners, and a furnace at each end whose
  window fills with its side's fire as its meter does (`PitchScene.Furnace.levels`).
  Its colours and sizes are `PowerArt/look.json`'s `forge` (forge.js `PAINT` and `tune`,
  palette.js `TEAM`); the file holds the shapes only. `ForgeSceneTests` keeps its
  pictures with `TW_FORGE_SHOTS=<folder>`. The pieces there are still the match's set,
  not the web's iron one.
- **The 1.0 design** (`ThrowingWood/Design.swift`, the day's `SceneSkin`): ink `#16130f`,
  paper, marigold the one go colour per screen, violet Team B; 3 pt ink lines, radius 6
  on controls and 8 on cards; Londrina Solid for titles, buttons and flags, Inter for the
  rest, nothing under 14 pt; every pressable thing 48 pt on a phone, never under 44. Three
  buttons (go, plain, quiet), one `Segmented` bar for two to four choices, `FormRow`,
  `CardScreen` (one copy of the rows in one scroll view, never two in a `ViewThatFits`).
  A scene swaps the colours and nothing else (`SceneSkinTests` 7:1, `DesignTests`).

## The pitch and the online screen

- Engine 1.5 and later: nothing another member sends is trusted. Every incoming action
  goes through the engine's `applyFrom`; a head is never adopted (`rebuild`); a refusal is
  the match out of step, never a resync. In a match the pitch server plays (engine 4.2 and
  later) the server has checked every action: what it does itself (a bot's throw, a side
  given up, a throw to go nobody made: `srv`) is applied as it is, a member's still goes
  through `applyFrom`, and a differing hash takes the server's own state again. Tests make honest throws, never a scripted launch, wherever another member
  checks them.
- The pitch server's revision 2: `rev: 2` on every join, the member's key kept per pitch in
  the Keychain (never logged), `update` is final ("Update to play online").
- Addresses are `PitchConfiguration` (pitch server, api, site), with Debug overrides and
  127.0.0.1 on the simulator. The pace between actions is `Pacing`, the web's
  `pacing.js`.
- The Holler is gone (after 3.3.0 build 962; Jamie, 2026-12-21: "Holler should be removed entirely.
  Emotes replaced it."): the apps send no shout and draw none, and ignore `/versions.json`'s
  `features.holler` and `/hollers.json`, which the web keeps for older builds.
- Emotes (3.0) are shown while `emotesShown` (`social.emotes` or the chips answer's
  `preview`). Their catalog and art are the site's
  (`/art/emotes/catalog.json`, `EmoteStore`), never bundled; an unknown id is ignored
  (docs/ONLINE.md "Emotes"). So are their sounds (`sound-index.json`, checked against the
  catalog and animation revisions and the SHA-256, else silent; docs/FEEL.md "Emotes").
- The share card and the link card keep the web's docs/CHECKS.md words; the share `g`
  matches the web byte for byte but for `client: "ios"`. Nothing is sent before GET THE
  LINK. There are no highlight reels (Jamie, 2026-12-14: "remove reels entirely and just
  focus on replay on the web"): a shared match gets a link to its
  replay on the web, and the app plays a finished match itself (docs/MATCH.md "REPLAY").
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
(docs/ONLINE.md "Names"). Guests and team names stay generated. Signed in with a profile, the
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

Device settings (a guest's name, sound, haptics, the throw, app icon) are
Settings: a page over the tabs (the bars still showing) from the round gear in the home's top bar and from You's "Settings
and account" row (3.1, the web's settings.jsx: rows that open a centred card of choices), for
every player, and a card from every match menu. Signed in, the account's rows end that page
(email, newsletter, download, sign out, sign out everywhere after a question, delete). Your
profile is the You tab, signed in (signed out, SIGN IN stands in the top bar): face, name, tag,
king and city, the numbers, the badges' strip, Games and replays, Your pitches, EDIT and SHARE,
nothing from Settings (Jamie, 2026-12-11).
On the Badges tab the signed-in player’s game mode badges come from
`GET account/badges?variant=any`. Group them below Kubb, keeping Kubb’s
total, Next card, rank and profile unchanged. Use the API’s earned level,
including when the best result is the lowest number of batons.

Turn reminders appear under Account only when the server supplies `turnNotices`.
The account switch affects every device. APNs permission stays local and is
requested after a tap. An upgrade refreshes an existing token once to advertise
`modeTurns`. An alert carries only its pitch code and follows the pitch link
handler. Opting out of turn reminders does not unfollow a pitch.

Language in 4.x has its own Settings row. A guest's choice stays on the
device. Sign-in uses the account choice and signing out restores the guest
choice. Automatic resolves the system language list in order, including
region variants for English, Swedish, German, Spanish, Danish, French and Dutch, then English.
For example, both es-MX and es-ES select Español. Phone, Catalyst and TV use the same
`LanguageSettings`. The iPad display shares the iPad app's preference.
Pass `language.words` to the hand renderer and read it when drawing an
invitation or the picker. A preference change refreshes those resources
immediately. Other screens migrate as their catalog entries become available.
The hand catalog generation steps are in [RENDER.md](RENDER.md#hand-control-for-4x).
The five account language examples in `Fixtures/language-exchanges.json`
come from the web's `account-language-*` exchanges with transport headers
omitted. They remain separate while the older API fixture stays pinned.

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
| docs/TVOS.md | the Apple TV app |
| docs/DISTRIBUTION.md | TestFlight, App Store records, privacy worksheet |
| docs/ANALYTICS.md | the counts list |
| docs/UNIVERSAL-LINKS.md | pitch links opening the app |
| docs/store/ | the App Store's words (APP-STORE-TEXT.md, Jamie's), their facts (LISTING.md), App Review steps and the pictures |

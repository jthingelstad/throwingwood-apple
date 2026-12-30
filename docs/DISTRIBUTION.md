# Distribution

## A release across Apple platforms

Run `scripts/testflight.sh --all --external` from one clean commit on main. The batch
pins the commit and runs iOS and tvOS in order. A repeat skips builds already
reported by App Store Connect, and posts the `release-tests` status on the commit if a
failed post left it missing (`scripts/release-status.sh`, which posts only when it is not
already success), so `full.yml` accepts the commit. Each archive must still carry the
tested engine and commit. The script checks the release checkout three times (before the
suite, after it and after the archive), so do not touch that checkout while it runs: no
pull, checkout, edit or new file there. Merging pull requests to main meanwhile is fine;
the commit is pinned.
The full suite is locked and recorded in `build/testflight/shared/<tree>/` of the main
checkout with its log digest, toolchain and SDKs. It belongs to the files, not the commit, so it can
run on a release pull request while CI does, from a worktree at that commit
(`scripts/check-release.py`), and the release from main reuses it after a rebase merge. A failed or interrupted check leaves no passing record.
To force a fresh suite run `python3 scripts/check-release.py "$(git rev-parse HEAD)" --fresh`.
On a Mac with 48 GB, `LOCAL_CHECK_WORKERS=3` in front of either command shares the screen tests
over five simulators at once, three for the phone and two for the Apple TV. A failed lane is
printed when it fails, and the others go on.
The platform flags still work alone. Check the upload records and processing state before
promotion. Submissions, tester changes and releases remain separate decisions.

### Sign in with Apple for 3.3

Build 962 lacks the capability. The next iOS and Mac Catalyst archives use
the Apple-enabled entitlements. The release script stops before export if
the signed app, profile or Info.plist is missing support. Check the installed
beta and distribution signing when that build is available. TV and Vision
keep their existing settings.

Coordinate the API and site switches with the beta. Check that email still
works, both Apple entry points reach the same player after sign-out, and
an independent email can recover the player after disconnect. Keep web
Apple authentication separate until the native app ships.

## Mac App Store

The `ThrowingWoodMac` scheme uses the iPhone and iPad target through Mac Catalyst
(macOS 26+), the same bundle ID and version, the same account and engine, and its
own sandbox and archive. It shares the Apple app's social switches and iOS online
version policy. Keep online compatibility in sync when scheduling separate releases.

Its first App Store release is 4.0: [the checklist](store/MAC-RELEASE.md) has what the code,
App Store Connect and Jamie still owe it, and the screenshot plan.

- `scripts/mac-build.sh --check` builds the host Mac in Debug with an isolated ID.
  CI selects it for shared game changes and Mac inputs. No simulator is needed.
- `scripts/mac-build.sh --smoke` ad hoc signs that Debug build for local execution.
  Run in a desktop session. The local fixture checks email verification, the session,
  profile refresh, sign-out, a three-press practice throw and the menu. Window images
  are in `build/mac/screens/`. Debug uses loopback services and an in-memory account.
  For local play use the simulator server setup. The Debug scheme sets `SOCIAL` for local accounts and pitches.
- `scripts/mac-build.sh --archive` requires a clean checkout with full history.
  It builds Release for Intel and Apple silicon, verifies the app and writes an
  unsigned archive, ZIP and receipt under `build/mac-app-store/<commit>/`.
  This is build evidence only.
- From a logged-in Terminal on the signing Mac run `scripts/testflight.sh --mac`
  for **internal TestFlight only**. This uses the shared release suite, signs the
  Catalyst archive, checks its two architectures, version, engine, commit and
  entitlements, then uploads to the existing app. Use `--mac --archive-only` for
  a local signed archive with existing profiles. Mac stays separate from `--all`.
  Verify the build under macOS in TestFlight and confirm internal availability.
  Before a Mac upload the script exports a local copy and `scripts/check-mac-export.py`
  checks its App Store signature: production push, no debugging, Sign in with Apple and
  the sandbox, on both architectures.
- `scripts/testflight.sh --mac --external` makes a build the App Store and outside
  testers can take. An internal build can never be promoted, so the release needs this one.

Click THROW or press Space or Return, then click anywhere or press again for POWER
and RELEASE. A click on the pitch only aims (Jamie, 2026-12-25). Drag or use arrows
to aim. W A S D move stance, and so does a sideways scroll (a trackpad's
two fingers, a mouse's tilt wheel, or shift and the wheel; the web's rule, the
window's width the whole line, an iPad with a trackpad too). R and F adjust arc,
Q and E adjust side.
Page Up and Page Down step targets. Space skips playback. V switches the spectator
camera and Esc opens the menu. Text fields use normal Mac editing.

The Game menu shows shortcuts for the current window. Command-comma opens
Settings, Command-P pauses or resumes and Command-K opens Controls & Timing.
The window remembers its size and position. Use View > Enter Full Screen or
the green window button. Leaving full screen restores the windowed frame.

On an extended controller, aim with the left stick and move stance with the right.
Bumpers step targets or switch home tabs. D-pad up selects arc, down selects
tilt or spin, and left or right adjusts it. Use the bottom button or right trigger
for all three throw presses. Start opens the menu. Move through buttons with the
D-pad or left stick, select with the bottom button and go back with the right
button. Controls & Timing offers an optional timing check for the current setup.

The Mac smoke check uses two launches, a Debug-only menu probe (which also sends
the sideways and shift-wheel scrolls through AppKit), a simulated controller and
loopback account fixtures. The full-screen transition needs an
active desktop. On hardware, check pointer feedback, a paired controller and a
round trip through full screen during a game.

A Debug Mac build opens the simulator's review fixtures (`MATCH_REVIEW` and the other
`_REVIEW` settings), for the store pictures. They read the fixture from the Mac's temporary
folder and write `review-ready` there. A Release build has none of them.

Before distribution, confirm the Mac platform record, sandbox, associated domains,
push, provisioning and store products on the signing machine. Test a signed build for
persisted sign-in, pitch links and alerts, sandbox purchases and restore, location and
file access. Use the shared release suite on that commit. Verify the signed export and
App Store Connect processing separately. Submitting for review is a separate step.

## Where it stands (2026-12-10)

- **App Review: 2.0.0 for all three apps**, each to release on approval. iPhone and iPad
  2.0.0 (564, from `27c4bcc`) was submitted at 9:46 PM Central; Apple TV and Vision Pro
  2.0.0 (565, from `1b96607`) at 10:21 and 10:24 PM. The two are the same code: 565 adds
  only PR 186's docs and pictures. 2.0.0 is the timed throw, best of and play again, the
  online games list and the fuller scenes, on engine 1.13.10. Jamie withdrew the Apple TV
  and Vision Pro 1.9.0 submissions that day, and those two versions were renamed 2.0.0, so
  they keep their records. From 3.1.0 every word the store shows and App Review reads is
  Jamie's, in `docs/store/APP-STORE-TEXT.md`; the facts behind them are
  `docs/store/LISTING.md` and the submission steps `docs/store/REVIEW-NOTES.md`. The pictures are in "Screenshots" below. 2.0.0 has no
  app previews: 1.4.0's showed the clock and were removed.
- **App Store now**: 2.0.0 on every platform: iPhone and iPad (564), released 2026-12-07;
  Apple Vision Pro (565), released 2026-12-07; Apple TV (565), released 2026-12-09 (the web
  repository's src/site/versions.mjs `appStore` for each).
- **An App Store build needs `--external` on every platform.** Apple TV and Vision Pro 564
  were uploaded without it, came back `INTERNAL_ONLY` and could not be put on a version,
  hence 565.
- **TestFlight 4.3.5 build 1117 (2026-12-30)**: iPhone and iPad, Apple TV and the Mac, all from
  `c8394e6e` (engine 4.3.5 alone) with `--external`, after one full release suite. Added to the
  Beta group and sent to Beta App Review 2026-12-30. Online play holds up better on a bad line, and
  a closed pitch gives its memory back.
- **TestFlight 4.3.4 build 1102 (2026-12-29)**: iPhone and iPad, Apple TV and the Mac, all from
  `f848ca8b` (engine 4.3.4 alone), after one full release suite (Apple TV: 34 passed, 6 skipped).
  In the Internal group only. It adds
  [#565](https://github.com/jthingelstad/throwingwood-apple/pull/565) to
  [#572](https://github.com/jthingelstad/throwingwood-apple/pull/572) to 1084.
- **TestFlight 4.3.4 build 1084 (2026-12-28)**: iPhone and iPad, Apple TV and the Mac, all from
  `5686dbca` (engine 4.3.4 alone), after one full release suite (Apple TV: 30 passed, 6 skipped, the kiosk not run).
  In the Internal group only. The first build drawn with Metal and with the engine's physics in C;
  shared games run on the pitch server.
- **TestFlight 4.0.0 build 1041 (2026-12-26)**: iPhone and iPad, Apple TV and the Mac, all from
  `d50f5bca` (engine 4.1.7 alone), after one full release suite with Apple TV's tests required. What
  to Test set, added to the Beta group and submitted to Beta App Review at 12:04 PM (iPhone and
  iPad, Apple TV) and 12:10 PM Central (the Mac), at the owner's word. There is no 1040.
- **TestFlight 4.0.0 build 1039 (2026-12-26)**: iPhone and iPad, Apple TV and the Mac, all from
  `c2a8d0f7` (engine 4.1.6, with 3.3.4 and 3.2.2 beside it), after one full release suite. What to
  Test set; in the Internal group only. It has the aim, zoom circle and hand fixes, and not the
  final About or engine 4.1.7, so it cannot join a match on 4.1.7 in which people share a team.
- **TestFlight 4.0.0 build 1038 (2026-12-26)**: iPhone and iPad, Apple TV and the Mac, all from
  `591e5045` (engine 4.1.6, with 3.3.4 and 3.2.2 beside it), after one full release suite with
  Apple TV's tests required. What to Test set, added to the Beta group and submitted to Beta App
  Review at 1:45 AM (iPhone and iPad), 1:48 AM (Apple TV) and 1:52 AM Central (the Mac), at the
  owner's word. The first 4.0 for outside testers: 1034 (`e459ae90`, 2026-12-24) went to the
  Internal group only, without Apple TV. (`integration/4`, where 4.0 was built,
  is retired since December 26; its history is the tag `archive/integration-4`.)
- **TestFlight 3.3.0 build 962 (2026-12-20)**: iPhone and iPad, Apple TV and Vision Pro,
  from `671d9f7f` (engine 3.3.0 with 3.2 beside it), uploaded with
  `scripts/testflight.sh --all --external`, and the Mac with `--mac` (internal only), at the
  owner's word ("Approved: upload throwingwood-apple 3.3.0 from main to TestFlight Beta
  (iPhone, iPad, Apple TV, Vision Pro, Mac) on Otto"). The full suite passed once for all
  four. The first archives over plain SSH stopped at CodeSign with `errSecInternalComponent`
  (Otto's keychain is locked outside a login session); the rerun in a new window of a tmux
  session started from the desktop signed and uploaded each. The December 20 work: bot
  emotes, Kubb Stacking, the drill's landing spot and flight, sideways scroll and smooth
  throws on the Mac, the centred bar and Pitches as cards. What to Test set, added to the
  Beta group and submitted to Beta App Review with `scripts/asc.swift` at 8:24 PM Central
  (all three); the Mac build is VALID for the Internal group with its own What to Test.
- **TestFlight 3.2.0 build 908 (2026-12-18)**: iPhone and iPad, Apple TV and Vision Pro,
  from `4ac7ead7` (engine 3.2.0 alone), each uploaded with `scripts/testflight.sh --external`
  (`--tvos`, `--visionos`), the QA candidate from the 3.2 release pass (#327 to #341: the gift
  card, the end card's chips at once, error reports v2 with match tags, legibility, the TV's
  bot names and screensaver focus). The full suite passed for each; the first Apple TV run
  stopped on a kit test that hung (`aFadedPitchSaysSo`, a 10-minute timeout) and passed on the
  rerun. At the owner's word ("Lets also send Testflight builds to beta in addition to dev"):
  What to Test set, added to the Beta group and submitted to Beta App Review with
  `scripts/asc.swift` at 12:53 PM (iPhone and iPad), 12:57 PM (Vision Pro) and 1:10 PM (Apple
  TV; the group took it at 1:12 PM, Apple answering 404 for the first minutes). All three were
  approved the same afternoon. Each platform's 3.2.0 App Store version now carries 908 in
  place of 877; nothing is submitted for App Review.
- **TestFlight 3.2.0 build 877 (2026-12-17)**: iPhone and iPad, Apple TV and Vision Pro,
  from `ea7d6eb` (engine 3.2.0 alone), each uploaded with `scripts/testflight.sh --external`
  (`--tvos`, `--visionos`) at the owner's word ("when ready please submit test flight builds
  to the beta group"); the full suite passed for each. Engine 3.2's throw (ARC as the launch
  angle, the release judged EARLY, ON TIME or LATE), the close-look drag to aim, the words
  under the steps, and the Beginner Bot for a new player. What to Test set, added to the
  Beta group and submitted to Beta App Review with `scripts/asc.swift` at 8:04 PM (iPhone
  and iPad), 8:35 PM (Apple TV) and 8:36 PM (Vision Pro) Central. Each is attached to its
  platform's 3.2.0 App Store version, which the owner asked to prepare the same evening;
  nothing is submitted for App Review.
- **TestFlight 3.1.0 build 836 (2026-12-15)**: iPhone and iPad, Apple TV and Vision Pro,
  from `cbed5c4` (engine 3.1.1), each uploaded with `scripts/testflight.sh --external`
  (`--tvos`, `--visionos`) at the owner's word ("Approved: build the five 3.1 calls as
  recommended, REPLAY and Crowd faces on iOS, the 3.1 leftovers, and the falling-kubb and
  king-topple moments, web first then Apple; then cut a 3.1 TestFlight build from Apple
  main for the Beta group with Beta App Review"); the full suite passed for each. The 3.1
  design: tabs, the timed throw with slides, emotes and chips for everyone, the Locker and
  Shop, REPLAY, the Crowd's faces, the falling kubbs and KING!; on Apple TV, a read-only
  profile from the header name. What to Test set, added to the Beta group and submitted to
  Beta App Review with `scripts/asc.swift` at 6:32 PM (iPhone and iPad), 6:49 PM (Apple TV)
  and 6:59 PM (Vision Pro) Central. The first try, from `2d9f812`, stopped on two UI tests (a
  `/versions.json` kept on the simulator turned chips on; the Backyard test looked for the
  2.x home's row; PR 315); the second on `MadePitchTests.aFadedPitchSaysSo` under load (it
  passes alone and in the whole suite). Neither uploaded anything.
- **TestFlight 3.0.0 build 758 (2026-12-12)**: iPhone and iPad, Apple TV and Vision Pro,
  from `29f8225` (engine 3.0.4, PR 275), each uploaded with `scripts/testflight.sh
  --external` (`--tvos`, `--visionos`) at the owner's word ("tag and bring all that work
  into the current build and do a new deployment for test flight ... The test flight build
  should go to beta"); the full suite passed for each. Every fix since 751: sign-in and
  guest transfers, the Backyard's unfinished matches, inkast rulings shown and spoken, the
  guide on a landscape phone, and engine 3.0.4. What to Test set, added to the Beta group
  and submitted to Beta App Review with `scripts/asc.swift` at 12:46 PM (iPhone and iPad),
  12:57 PM (Apple TV) and 1:08 PM (Vision Pro) Central. The first try stopped on 10 home
  screen UI tests that opened into a solo match an earlier session had left on the shared
  simulator; the second on `SideViewTests`' Reduce Motion camera count under load (it
  passes alone). Neither uploaded anything.
- **TestFlight 3.0.0 build 751 (2026-12-12)**: iPhone and iPad, Apple TV and Vision Pro,
  from `71048ab`, each uploaded with `scripts/testflight.sh --external` (`--tvos`,
  `--visionos`) at the owner's word ("Approved: when the 3.0 polish is merged, upload the
  3.0 build of every Apple app to TestFlight with --external, add it to the Beta group, and
  submit it to Beta App Review"); the full suite passed for each. The 3.0 polish: Pick a
  pitch as the home (one list, scene pictures, filters, one field for a name, tag or code),
  the Backyard with bots, Profile and Settings as pages, pitch cards, HOW TO THROW, a
  guest's games of the day kept at sign-in; on Apple TV, Pick a pitch as the start screen.
  What to Test set, added to the Beta group and submitted to Beta App Review with
  `scripts/asc.swift` at 12:44 AM (iPhone and iPad), 12:55 AM (Apple TV) and 1:06 AM
  (Vision Pro) Central. The first try, from `9ae6149`, stopped in the local check on 13 UI
  tests that opened into a match a Backyard test had kept (PR 269) and uploaded nothing.
- **TestFlight 3.0.0 build 696 (2026-12-10)**: iPhone and iPad, Apple TV and Vision Pro,
  from `9dbaf1f`, each uploaded with `scripts/testflight.sh --external` (`--tvos`,
  `--visionos`) at the owner's word ("Approved: upload Throwing Wood 3.0 from
  throwingwood-apple main to external TestFlight for iPhone and iPad, Apple TV and Vision Pro,
  add it to the Beta group and submit it to Beta App Review"); the full suite passed for
  each. The social release, engine 3.0.2 with 1.13 beside it: making a pitch through its
  record, your pitches and a pitch's card, Quick Pitch, pull up stakes, typed names,
  badges from the server, tags with COPY and Find by tag; on Apple TV, Quick Pitches and
  signing in by a code a phone confirms. Vision Pro has nothing social and takes the
  engine and fixes. What to Test set (its own words for each platform), added to the Beta
  group and submitted to Beta App Review with `scripts/asc.swift` at 4:17 PM (iPhone and
  iPad), 4:29 PM (Apple TV) and 4:50 PM (Vision Pro) Central. The first Vision Pro run
  stopped on `theComputersThrowIsDrawnOnThePlayersPitch` under load (the flight budget is
  wall-clock time; the test now gives it more) and uploaded nothing; the rerun passed.
- **TestFlight 2.1.2 build 675 (2026-12-10)**: iPhone and iPad, Apple TV and Vision Pro,
  from `8fffed3`, each uploaded with `scripts/testflight.sh --external` (`--tvos`,
  `--visionos`) at the owner's word ("Approved: once the iPhone, iPad, Apple TV and Vision
  Pro apps have the 2.1.2 redesign, upload 2.1.2 to external TestFlight for the Beta group
  and submit it to Beta App Review"); the full suite passed for each. The 2.1.2 redesign
  on all four apps, engine 2.1.2 with 1.13.13 beside it. What to Test set, added to the Beta
  group and submitted to Beta App Review with `scripts/asc.swift` at 5:46 AM (iPhone and
  iPad), 5:48 AM (Apple TV) and 5:58 AM (Vision Pro) Central. The first try, from
  `5613c3b`, stopped in the local check on two scene picker UI tests that scene first had
  outdated (PR 234) and uploaded nothing.
- **TestFlight 2.1.0 build 620 (2026-12-09)**: iPhone and iPad, from `fa7a4ae`, uploaded
  with `scripts/testflight.sh --external` and processed VALID at 10:57 AM Central; the full
  suite passed (515 s, the three lanes of PR 209). The first build with all of 2.1:
  accounts, the player card, house pitches, Playing now, pitches near me, Watch a pitch
  with STOP on home, badges and the badge moment; no Kid mode; engine 2.1.1 with 1.13.13
  beside it. Build 616 (`35228a6`, the same without the watching list) went to internal
  testers only. Superseded by 675; never in the Beta group.
- **TestFlight 2.1.0 (2026-12-08)**: iPhone and iPad 2.1.0 build 589, from `85a6577`, uploaded
  with `scripts/testflight.sh --external` at the owner's word ("Put test flight builds of
  2.1 out for iPhone and iPad") and processed VALID at 10:28 PM Central; every local check
  passed. Engine 2.1.0 with 1.13.13 beside it for 2.0 players; Kid mode its own game (gone again
  after this build: Jamie, 2026-12-09, removed Kid mode entirely). Not
  yet in the Beta group or at Beta App Review (Jamie's step). No Apple TV or Vision Pro
  2.1 upload yet.
- **TestFlight**: 2.0.0 564 (all three) and 565 (Apple TV, Vision Pro); before them 1.11.0
  (549) in the Beta group. The private `throwingwood` repo's STATE.md is the live record
  of what is where.

## History, to 1.11.0

The dated record of each upload and submission, kept as it was written.

Throwing Wood is in the App Store (1.4.0, the web repository's src/site/versions.mjs
`appStore`; 1.1.0 and 1.0.0 of 2026-11-24 before it) and in TestFlight: build 20 (0.1) went to the Internal group on
2026-11-18, and the Beta group takes external builds once Apple's Beta App
Review passes them. Follow the upload authority in `AGENTS.md`. Jamie manages
tester groups and submits builds for Beta App Review and App Review.
Build 256, `1.0.0 (1.0.0)`, went to the Internal group on 2026-11-22, the first
build of 1.0.0 in TestFlight.
Build 284, `1.1.0 (1.4.0)`, went to the Internal group on 2026-11-26 and was
submitted to Beta App Review for the Beta group the same day, at 4:30 PM Central (the
owner asked for the TestFlight builds for dev and beta to be brought up to the current
build). It is the first build on engine 1.4, and it carries 1.0 as well for a pitch with
someone on the App Store version. Apple passed it for the Beta group.
Build 291, `1.1.0 (1.4.1)`, went to the Internal group on 2026-11-27 and was submitted to
Beta App Review for the Beta group the same day, at 1:13 PM Central (the owner asked for a
new build for dev and beta once that day's changes were in): a match playing behind the
first screen, watching the other team from your own baseline, a raise view that stands
over the lying kubbs, and RESIGN against the computer ending at once. It was uploaded from
the development Mac. Apple passed it for the Beta group the same day.
Build 294, `1.1.0 (1.4.1)`, went to the Internal group on 2026-11-27 and was submitted to
Beta App Review for the Beta group the same day, at 5:27 PM Central (the owner, after
playing build 291 on an iPad: "When it merges, submit a new build to dev and beta
testflights"): a press on the target's ring always aims, the minimap at the tray's edge on
an iPad on its side, and a quiet settings gear on the first screen. Apple passed it for the
Beta group the same evening.
The App Store's 1.1.0 record was made on 2026-11-27 (the owner: "yes, create the 1.1.0
version record in App Store Connect"; "release on approval is fine"), in Prepare for
Submission with a draft of What's New, to release as soon as it is approved. The same day it
took build 294, the sixteen pictures retaken from that build's code in place of 1.0.0's
("Screenshots"), and review notes that name HOLLER's fixed list and the painted feedback
picture; the listing's words, keywords, previews and addresses are 1.0.0's, carried over.
Version 1.1.0 with build 294 was submitted for App Review on 2026-11-27 at 8:57 PM Central
(the owner's yes to "Submit 1.1.0 (build 294) for App Review now, or not yet?"), to release
as soon as it is approved. Apple approved it: read from App Store Connect on 2026-11-28, its
review submission is complete and 1.1.0 is ready for sale, the App Store's version in place
of 1.0.0. The App Store row in the web repository's docs/ENGINES.md was changed that day
(1.1.0, build 294, engine 1.4.1); no row there names engine 1.0 now, and the web drops it
in web 1.9.0 (the owner: "now that 1.1 is in the App Store I would like to deprecate 1.0
out of the web side"), so an iPhone on 1.0.0 is told to update before it can share a pitch
with the web.

Version 1.2.0, `1.2.0 (1.5.0)`, is the next release: engine 1.5.0, which changes how a
throw goes and shares no match with 1.4, so a new minor of the app, with 1.4 (v1.4.2) and
1.0 carried beside it for a pitch with someone on 1.1.0 or 1.0.0 (docs/ENGINES.md). Build 306, the commit count of main at `137e2ee`
(`scripts/version.sh stamp`), was uploaded for outside testers on 2026-11-28 at about 4:48
PM Central with `scripts/testflight.sh --external` (the owner's word), and App Store Connect
shows it valid. It has not been submitted for App Review: that is the owner's step. On a
pitch whose match plays on 1.5 every action from another member is checked before it is applied,
a state the pitch offers is made again from the match's start rather than taken, and the
throw to go was thrown blind by commitment and reveal (until engine 4.3, when both sides
throw on one 3-2-1 count). The web repository's docs/ENGINES.md took build 306 for its TestFlight Dev
row the day it was uploaded (the Internal group sees every build); change the Beta row the
day Apple passes it for the Beta group, and the App Store row the day 1.2.0 is released.

Version 1.3.0, `1.3.0 (1.7.0)`, comes after it: engine 1.7.0, whose faithful pieces and
rare helicopters change how a throw goes and share no match with 1.5, so a new minor of the
app (as 1.2.0 was for 1.5), with 1.5, 1.4 and 1.0 carried beside it for a pitch with
someone on 1.2.0, 1.1.0 or 1.0.0 (docs/ENGINES.md). It computes every throw a slice a frame
(docs/RENDER.md "Sliced throws"), which the faithful pieces need. Build 319, the commit
count of main at `00cbd7c`, was uploaded for outside testers on 2026-11-29 at about 4:35 AM
Central with `scripts/testflight.sh --external` (the owner's word: "Please push a dev
release to Test Flight when we land everything"). It has not been submitted for Beta App
Review or App Review: both are the owner's steps. The web repository's docs/ENGINES.md took
build 319 for its TestFlight Dev row the same day; change the Beta row the day Apple passes
a build for the Beta group, and the App Store row the day a version is released.

**The build to submit for 1.2.0 must include the update check** (docs/ONLINE.md "Telling a
player to update", 2026-11-28): build 306, uploaded to TestFlight on 2026-11-28, does not
have it, so submit a later build made from a commit that does. It is the first version
that can be told to update: 1.0.0 and 1.1.0 have no update prompt and never will, so
every version from 1.2.0 on keeps this check. The day a version is released in the App
Store, set `appStore` in the web repository's src/site/versions.mjs to it (its
docs/VERSIONS.md "What the owner edits").

Version 1.11.0, build 526, was uploaded from `eeaef26` on 2026-12-04 for the Internal
group only, so it cannot join the Beta group. Jamie asked the same day for the newest
iPhone and iPad build to reach the Beta group so he could play online with a tester there
(the Beta group was still on build 359, engine 1.8, which no longer plays with the web on
1.13). The next commit on main is uploaded with `scripts/testflight.sh --external`, added
to the Beta group and submitted for Beta App Review, iOS only. Its What to Test:

> The timed throw: swing and let go at the right moment. Online, after a match, everyone
> can tap PLAY AGAIN, and the host can pick best of 3, 5 or 7 in the lobby. Your online
> games now show in a list. Try the nine scenes. To play together online, both players
> need this build or the web game at play.throwingwood.com.

Version 1.11.0, build 548, was uploaded for the Internal group on 2026-12-05 from
`be43d60` for iPhone and iPad, Apple TV and Vision Pro, each after the full release suite
(Jamie: "upload Throwing Wood 1.11.0 from throwingwood-apple main after tonight's QA fixes
merge ... for all three apps ..., each once for internal testers and once with --external
for the Beta group, and submit the Beta builds for Beta App Review"). It carries engine
1.13.8 and the 2.0 QA fixes (PR 174). The commit that adds this paragraph is the one
uploaded with `--external` for the Beta group, all three apps, with this What to Test:

> The timed throw: pull back, let go to swing, and tap on the solid mark. Online, after a
> match, everyone can tap PLAY AGAIN, and the host can pick best of 3, 5 or 7. Your online
> games show in a list. Try the nine scenes. To play together online, both players need
> this build or the web game at play.throwingwood.com.

Apple TV 1.11.0, build 557, was uploaded for the Internal group on 2026-12-05 at 12:57 PM
Central from `6abf1b1`, tvOS only, after the full release suite. It fixes the Siri Remote
on a real Apple TV (tvOS 27): a swipe on the clickpad pulls with no click (PR 179), and the
ring's edges and Play/Pause reach the TV's match, with a set-up list for aim, arc, tilt or
spin and stance (PR 180). Jamie then asked for it in the Beta group ("Push a build to beta
for Apple TV."): the commit that adds this paragraph is uploaded with `--tvos --external`,
with this What to Test:

> The Siri Remote now works in PLAY THE COMPUTER and PRACTICE. To throw, swipe down on the
> clickpad (no click), lift your thumb, and click as the knob crosses the solid mark. Before
> the throw, the list in the corner sets AIM, ARC, TILT (SPIN with a kubb) and STAND: click
> the ring's top or bottom to choose a row and its left or right to change it; Play/Pause
> goes to the next row.

Version 1.4.0, build 350, was uploaded to TestFlight on 2026-11-29 at 6:41 PM
Central from `29fdfb1` with `scripts/testflight.sh --external`. Its newest engine
is 1.8.1. It also plays matches on 1.7.0, 1.5.0 and 1.4.2. All 539 package tests
passed in both Debug and optimized builds. The full release check took 11m23s.
GitHub recorded `release-tests` on the uploaded commit. The App Store and outside
Beta groups remain on the versions in the web repository’s `docs/ENGINES.md`.

Build 356 of version 1.4.0 was uploaded with `scripts/testflight.sh --external` from
`152e009` on 2026-11-29 at 8:43 PM Central. The full Mac release check passed
in 11m59s. App Store Connect reports a valid, App Store–eligible build in
internal testing and ready for Beta submission. Its newest engine is 1.8.1.
The build fixes the first landing on Court and Mars, the detached spin images and
drawing cost on worn pitches. Tournament uses small pitch number cards.

Build 359 of 1.4.0 (engine 1.8.1) was uploaded from `f8a5141` at 9:36 PM
Central on 2026-11-29. The full release check took 12m03s. All 542 Swift tests
passed in both Debug and optimized builds, and GitHub recorded `release-tests`
on the archived commit. On an iPhone 17 Pro simulator, updating from build 294
preserved a solo game's opening throws. After resignation, the winner card
offered Share and the finished file retained all nine actions. New Court and
Mars games each played through the first landing and reached turn 2.

App Store Connect processed 359 as App Store–eligible and made it available to
the Internal group. Jamie authorized adding the same build to Beta and submitting
it for TestFlight Beta App Review. At 9:39 PM Central on November 29, Apple
listed both groups on the build, the submission was waiting for review, and
automatic tester notification was enabled. The public App Store listed 1.1.0
at that time.

Jamie authorized public App Review and automatic release after approval. Apple
accepted 1.4.0 build 359 on November 29 at 10:34 PM Central. App Store Connect
showed the submission and the version waiting for review, with release set to
After Approval and no scheduled date. Version 1.1.0 remained on sale. The
external TestFlight review remained separate and pending.

### What's New in 1.4.0

Play on nine pitches. Bank a baton off the boards on Court or send it past rocks in
Mars gravity. Grass keeps the marks your throws leave behind, and footprints give
the Beach its uneven sand. Court and Mars each have a matching Home Screen icon.

In online games, each device checks the other side’s moves as they happen. After a
standard-rules match, open the score sheet and share it with Kubb: Pitchside to see
the turn-by-turn statistics.

### The 1.4.0 listing

Apple processed ten screenshots and three preview videos per display. The
eight existing screenshots retained their order, followed by Court in slot 9
and Mars in slot 10 on both iPhone and iPad. [Store images](store/) · [Screenshot order and sizes](#screenshots)

The review information carried forward from 1.1.0 explains how to open an
online match on one device, the fixed HOLLER phrases, private feedback and
add-only photo access. The app requires no sign-in or demo account. [Submission record](#the-app-store-submission)

For TestFlight, leave haptics on, land a baton on Court and on Mars, and play into
the next throw on each. In a worn Park match on iPad, watch a computer drill at 2×
and 4×. Check that the spinning kubb stays together and that the camera moves smoothly.
Compare the first throw after resuming a worn Park match with a fresh game on the same
phone. Check release, playback and the settled frame against the 120 Hz ProMotion target
of 8.33 ms. Resume a match saved by 1.3.0 and join a shared pitch with that version
to verify each uses its own engine.

### What's New in 1.2.0 (draft, for the owner to edit)

> Matches with friends are now checked move by move: every throw, raise and resignation is
> checked on your phone before it counts, so a match online plays out exactly as it was
> thrown.
>
> Throws arrive squarer: the baton leaves your hand leaning with the release and lands
> level and end on, on Easy, Standard and Hard alike, and so does a good computer's.
>
> The computer plays smarter around the king, and in an online match the throw to go is
> truly blind: neither team sees the other's baton until both have thrown.
>
> Your place on a pitch is yours alone: nobody else can take it. New pitch links are a
> little longer.
>
> Your match in progress picks up where you left it, and you can still play friends who
> have not updated yet.
>
> When a new version is out, the first screen tells you, and a pitch tells you kindly when
> a friend needs to update.

## The App Store submission

**1.8.0 is next**, the first release of all three platforms of the record: the iPhone and
iPad, and the first App Store versions of the Apple TV and Apple Vision Pro apps. What is
ready, what must be fixed first and what the owner does in App Store Connect are in
[store/RELEASE-1.8.0.md](store/RELEASE-1.8.0.md); the listing's words are
[store/LISTING.md](store/LISTING.md), and the review notes and What to Test
[store/REVIEW-NOTES.md](store/REVIEW-NOTES.md).

**1.4.0 is in the App Store** (build 359, submitted on 2026-11-29, above). **1.1.0 was
in the App Store** (build 294, approved and ready for sale as read on 2026-11-28, above),
in place of 1.0.0. **1.0.0 was in the App Store** from 2026-11-24:
Apple approved it and it went live that day at
<https://apps.apple.com/us/app/kubb-throwing-wood/id6836326990> (app id
6836326990). throwingwood.com shows Apple's badge on `/` and `/ios/`, and keeps the public
TestFlight link on `/ios/` for testing new versions (the web repository's
`APP_STORE_URL` and `TESTFLIGHT_URL`).

Version 1.0.0 with build 260 was submitted for App Review on 2026-11-22 at 9:12 PM
Central (the owner: "Approved: submit Kubb: Throwing Wood 1.0.0 (build 260) for App
Review"), to release as soon as it is approved. What the record holds:

- **The listing**: the 1.0 words and keywords below, the subtitle "The lawn game, in
  your hand", Games with Sports and Family, free in every territory, rated 4+.
- **Support and privacy**: `https://throwingwood.com/support/` and
  `https://throwingwood.com/privacy/` (the web repository's pages).
- **App Privacy**: published as the worksheet below.
- **Pictures**: the sixteen under `docs/store/` ("Screenshots"), eight a device.
- **Previews**: three highlight reels a device ("App previews").
- **App Compliance** (China mainland; the owner's answers): no feature that needs a
  security assessment, and no AI-generated or synthetic content service. A new app
  cannot be submitted until both are answered.
- **Review notes**: no sign-in, how to see an online match on one device, nothing a
  player types that others see, and why the app asks for add-only photo access.

`scripts/asc.swift` made the record and the submission (a review submission, its item
for the version, then `submitted`), `tools/asc-upload-media.py` the pictures and
previews; App Privacy and App Compliance are on the web only. The App Store row in the
web repository's docs/ENGINES.md was changed on 2026-11-24, the day it went live, and again
on 2026-11-28 for 1.1.0. That table is suspended ("The web plays the newest engine
only"); the day a version is released, set `appStore` in the web repository's
src/site/versions.mjs.

## Once, before the first upload (done 2026-11-18)

- **The bundle id** `com.throwingwood.app` must be registered with Apple. An
  App Store Connect API key can't register a new bundle id or make its first
  profile, so the first archive needs Xcode's own sign-in.
- **The app in App Store Connect**, made on the web (the API can't make one),
  with an internal group of testers.
- **Signing.** `Config/Signing.local.xcconfig` holds the team and
  `Config/AppStoreConnect.local` the API key's ids (both ignored by git; see
  `scripts/testflight.sh`).
- **App icon.** The final icon is Jamie's call. His direction (2026-11-22): the top third of a king in profile, the crown framed, with an alternate per scene. It is built (the Park king as the primary with dark and tinted looks, every other scene as an alternate picked in Settings, drawn by the game's renderer: docs/RENDER.md "The app icon"). It shipped in build 260, and Jamie approved it on 2026-11-22: "260 is great. icon is lovely. even alternative icons are amazing".

## The web plays the newest engine only

The web carries one engine, the newest, and no other (the web repository's
docs/ENGINES.md, "The rule: the newest engine only"; the owner, 2026-12-01: "Just drop
backward compatibility and playing saved games as a requirement until we get further
along."). That suspends the rule of 2026-11-22, under which the web also carried the
engines of the current App Store, TestFlight Dev and Beta builds, and its table of "the
iPhone builds people have" is no longer kept: there is no row to change after an upload or
a release. An iPhone build on another minor cannot share a pitch with the web; the web's
`onlinePlay` in src/site/versions.mjs names the first iPhone version on its engine. When
the owner puts the old rule back, the table comes back with it.

## Internal testers

Each TestFlight upload first asks App Store Connect whether the platform
already has this build number (the commit count), and stops if it does: the
commit is already in TestFlight. Then it runs the complete Mac suite on the
exact commit being released, in three lanes at once (Debug kit tests; the
optimized kit build and tests; the iPhone app and its UI tests), then the libm
scan. The run log stays in the build's folder under
`build/testflight/`. The upload posts a successful `release-tests` status on
that commit after export succeeds. If GitHub is unavailable at that point,
the script prints the status command to retry on its own. App Store promotion
uses the record for the uploaded binary.

`scripts/testflight.sh` archives a clean commit on main and uploads it,
internal only (`testFlightInternalTestingOnly` in
`Config/ExportOptions-TestFlight.plist`). The version is `VERSION`, set by
hand; the build number is the commit count, so a commit uploads once. An
internal-only build can never join the Beta group or go to the App Store, so a
commit meant for outside testers is uploaded with `--external` and nothing else
(the Internal group sees every build either way). A player sees
the version as `<app version> (<engine version>)`, `0.2 (0.8.1)` for the first build on
engine 0.8, `0.3 (0.9.0)` for the first on engine 0.9, `0.4 (0.9.0)` for the first
with scenes, `0.7 (0.13.1)` for the first on engine 0.13, `0.8 (0.13.3)` for the first
that carries the newest engine alone (docs/ENGINES.md: it plays no match with a build
before 0.7 or a web tab on 0.9), `0.9 (0.13.4)` for the first with generated names and no
typed name anywhere, `0.10 (0.15.1)` for the first with the engine's seven scenes and Kid
matches, `0.11 (0.16.0)` for the first with the drive and the engine's own raises watched,
`0.12 (0.18.0)` for the first with a match's length and computer players in the lobby,
`1.0.0 (1.0.0)` for the released game on the released engine, the build submitted to the
App Store (the owner, 2026-11-22: "lets move all four projects to version 1.0.0 and tag
those releases. We will use that version to submit to the App Store as well."),
`1.1.0 (1.4.0)` for the first on engine 1.4, with the throw to go, a person's throw
level, the view from your own end, the computer's speed and tip-up in any order,
`1.1.0 (1.4.1)` for build 291, on the patch engine with the baseline and raise cameras,
`1.2.0 (1.5.0)` for the first on engine 1.5, with matches checked move by move, the square
arrival and the blind throw to go online, `1.3.0 (1.7.0)` for the first on engine 1.7,
with the faithful pieces and every throw computed a slice a frame, `1.7.0 (1.11.0)` for the
first on engine 1.11 and the first to carry the newest engine only (no older match, save or
pitch plays; every pitch flat; a pitch that does not change during a match, the Court's foam mat, Techno's own
sounds, and online play on protocol revision 2 alone; build 452 on TestFlight), `1.8.0 (1.12.0)`
for the first on engine 1.12, with the inkast aimed by the re-measured tables and the
computer's baton to go thrown with its current hand (no 1.11 match, save or pitch plays),
`1.9.0 (1.13.0)` for the first on engine 1.13, with default aims that keep the king out of
the line and "The king is in the way" while an aim's line meets it (no 1.12 match, save or
pitch plays) (AGENTS.md "The version a player sees").
`scripts/asc.swift` calls the App Store Connect API for the rest (groups,
What to Test, review submissions).

### The Apple TV build

The Apple TV app (`ThrowingWoodTV`, [TVOS.md](TVOS.md)) shares `com.throwingwood.app`
and its App Store record with the iPhone and visionOS apps; the owner added the tvOS
platform in App Store Connect on 2026-12-01. `scripts/testflight.sh --tvos` archives it
for `generic/platform=tvOS` exactly as `--visionos` archives the headset: the same full
Mac suite first (`release-tests.log`), the same export options, the archive under
`build/testflight/<version>-<build>/tvOS/`, the embedded commit checked, and the same
`release-tests` status after an upload. Each upload is the owner's call; tester groups
and review submissions stay his.

The signing differs, because the team has no Apple TV registered. Automatic signing
archives with a development profile, and a tvOS development profile needs a registered
device ("Your team has no devices from which to generate a provisioning profile", the
first try, build 435, 2026-12-01). So the `--tvos` path, and only it:

- archives with `CODE_SIGNING_ALLOWED=NO`, unsigned (an ad hoc signature is refused for
  the tvOS SDK);
- exports that archive with the App Store options plus `teamID` (an unsigned archive
  names no team) to a local `ThrowingWoodTV.ipa` under the run's `signed/`, signed by
  `-allowProvisioningUpdates` and the API key with the cloud-managed distribution
  certificate and an App Store profile, which needs no device;
- checks that copy: `codesign --verify --deep --strict`, `application-identifier` is the
  team's `com.throwingwood.app`, no `get-task-allow`, and every entitlement the
  `ThrowingWoodTV` target declares (`CODE_SIGN_ENTITLEMENTS`; none today, since the TV
  opens no links) is present, as an unsigned archive carries none of its own;
- then exports again for upload exactly as the other platforms do.

`--tvos --archive-only` stops after the checked local `.ipa`, so unlike the other
platforms' archive-only it uses the API key. If the TV target ever declares an
entitlement the App Store profile does not supply, the check stops the release: pair an
Apple TV with Xcode once (Devices and Simulators) so the team has a tvOS device, then
archive signed as the other platforms do.

## Outside testers and the App Store

`scripts/testflight.sh --external` makes a build Apple can review for a
public TestFlight group and for the App Store. Use the worksheet below for this build.

A commit uploads once, so an external build needs a commit on main that has not
been uploaded yet. Before the first submission, Beta App Review needs the
review contact, a beta description, a feedback email and each build's What to
Test, all set with `scripts/asc.swift`.

## Data that leaves the device

No name is typed anywhere in the app (since 0.9, 2026-11-21): every player and team
name is generated from the game's own word lists ("Mighty Maple", "Birch Batons") and
picked in a name row (AGENTS.md "Names are generated"). The pitch server drops any
other name it is sent and refuses a document or a start that names one.

- The pitch code, the member ID (random: one of its own for each pitch of a 12 character
  code, else the device's persistent one), the key the pitch gave that member (kept in the
  Keychain for that pitch and sent only to it), the device's generated name, the
  connection presence and the engines carried travel to the pitch server
  (`pitch.throwingwood.workers.dev`, first party; builds up to 1.11 use `throwingwood-pitches`, the same server). No level is sent. People on the pitch see the
  generated names, teams and connection state.
- Team choices, generated team names, match options, throw, raise and placement
  actions, scores, snapshots and game history travel in the shared document and
  actions. The pitch server keeps the match record, generated names included, and an
  eligible finished replay for people with the pitch link.
- Current aim and the emotes players send (ids from the site's fixed catalog) are relayed to the other members. An open
  pitch publishes its code and an aggregate listing (seats and state, never a name).
- Choosing Send in practice, solo or online play transmits the answers, any paint
  over the picture of the pitch, timing, build, viewport, engine version and replayable game state.
  Online reports also include the pitch code and document version. Reports can contain
  the match's generated names. The report replaces member identifiers in the captured
  state. The server stores reports privately.
- The pitch handshake sends a versioned user agent. Private report tags identify the
  client and engine version. Sharing a pitch through the system sheet sends its URL to
  the destination the user picks.
- Anonymous counts of screens and actions (docs/ANALYTICS.md, the one list) go to
  Tinylytics App analytics from Release builds on devices: names from a fixed list, how
  many of each, the platform, the marketing version and a random key made each UTC day and
  held in memory only. No identifier, name, pitch code, score or anything typed; nothing
  from a Debug build, a simulator or a test; nothing from inside a Kid match but its start
  and finish.
- From 2.1, an error the app catches where it stops it (the engine's call, a decode, a
  task's top) goes to the API's `report` as `kind: "error"` (the web's backend/api/API.md
  "An error report from an app"; `ErrorReporter`): the error's type and description,
  `Module/File.swift:line` frames, the app's version and build, the engine's version, the
  platform and which part of the app it was in. URL queries, pitch codes, UUIDs and home
  folder names are scrubbed out first. From 3.2 (version 2 of the report, "Error reports"
  below) it also says what led up to it: the moment (seconds since launch, whether the app
  was in the background, the OS's version as major.minor, phone, tablet, TV or headset,
  the device's memory in GB and a memory warning, the pitch connection's state, the screen,
  and the match's phase, turn, scene, level and options), the last 30 crumbs (the screens
  and counted actions of docs/ANALYTICS.md, the type of each action the game applied, the
  connection's states, background and foreground, each by the app's own fixed name and the
  seconds before the error), and the match itself, its start, actions and the snapshot at
  the error, with every team and player name, player id and member id replaced by "Team A",
  "Player A1", "paa" and "member1" (`ErrorDetail`, `ErrorCrumbs`, `ErrorGame`). A part that
  still holds a name is left out. No name, member id, account, email, pitch code, device
  model, locale or anything typed. Each distinct error once a launch, at most 5 a launch
  and 20 a day a device, never retried, from Release builds on devices only, and none while
  `/versions.json`'s `errorReports` is false. On the iPhone, iPad and (from 3.2) Vision Pro
  a crash of the same build is told the same way on the next launch, from MetricKit
  (`CrashReports`; the Apple TV has no MetricKit): "Crash:"
  with the exception type, the signal and an Objective-C exception's class, and from 3.2
  the crashed thread's frames as `<binary> +0x<offset>` (an offset into the binary, never
  an address, a UUID or any text; no context, crumbs or match: the moment was the last
  launch's). All three apps send these; the Apple Vision Pro app sends nothing else.
- A match against a bot leaves the phone only when the player presses GET THE LINK on
  its share card. That sends the finished match (its options, actions and result) under
  the generated name picked on the card to the API, which checks the names and keeps it
  as a replay with a link of its own (the replay for 28 days, the result for a year).
  Builds before 3.0 called it SHARE AND MAKE THE REEL and were sent a video; 3.0 makes
  none. The
  card says so before anything is sent. Nothing else about the player or the device is
  in it.

**What a player authors that others see**: from 3.0, a signed-in player's typed name and a
lasting pitch's typed name, each checked before it is kept (below, "From 3.0"); nothing
else free-form. Others see the player's name and team name (generated from the game's
word lists unless typed), emotes (pictures from the site's fixed catalog; a receiver
ignores an id the catalog does not have), match options from fixed lists, and the play
itself (aim, throws, raises). The only free text in the app is Send feedback's answers,
which go privately to the developer and are never shown to anyone else.

## App Privacy worksheet

Published in App Store Connect on 2026-11-22 as written here, but for **Usage Data —
Product Interaction**, which the anonymous counts (docs/ANALYTICS.md) add: the label in App
Store Connect is the owner's to change, before the first build with the counts goes to the
App Store. Its answers: collected **Yes**; used for **Analytics** only; **not linked** to
the user; **not** used for tracking.
Answer **Yes** to data collection and **No** to tracking. There are no ad or analytics SDKs: the counts are the app's own few lines, sent to Tinylytics. Practice and solo stay on the phone unless the player sends feedback or shares a finished solo match for its link. Sound and haptic preferences stay on the phone. Multiplayer retains identifiable gameplay on the first-party service. The developer also uses the private game records to study throws and improve play. Apple's Analytics purpose covers that use of gameplay data.

| App Store Connect type | Purpose | What travels or is kept |
| --- | --- | --- |
| Identifiers — User ID | App Functionality | The generated display name acts as a screen name on the pitch and in its replay. The member key links someone to their seat when reconnecting. |
| Identifiers — Device ID | App Functionality | A persistent random id in this installation's defaults identifies the member on a pitch of an older, shorter code; a pitch of a 12 character code gets a random id of its own. The key the pitch gives each member is kept in the Keychain for that pitch. |
| User Content — Gameplay Content | App Functionality, Analytics | Teams, generated names, actions, board state and scores support play, shared replays and analysis of recorded games. |
| User Content — Customer Support | App Functionality | A player can send free text privately to the developer: two answers about a throw, or one box of any other feedback. |
| Diagnostics — Other Diagnostic Data | App Functionality | The report includes build, engine, viewport, time, and game state needed to reproduce the throw. From 2.1 the apps' error reports too (no id, name or code); from 3.2 with the moment, the last crumbs and the match with placeholder names ("Error reports"). |
| Diagnostics — Crash Data | App Functionality | From 2.1: a crash's exception type and signal, told on the next launch (iPhone and iPad; Vision Pro from 3.2); from 3.2 its frames as binary offsets. Not linked to the user. |
| Usage Data — Product Interaction | Analytics | Counts of screens shown and actions taken, from a fixed list, with the platform, the marketing version and a random key for the UTC day. Not linked to the user. |

**The time zone** (3.0, chips): a signed-in player's calls to the api carry the device's
time zone name (`America/Chicago`), which the api keeps on the account's chips row so the
day of chips ends at the player's midnight (docs/ONLINE.md "Chips"). It is not a location
the app asks for and it is coarser than the optional city; whether the label should say
anything more for it is the owner's call before the first build with chips goes to the App
Store.

**The open Backyard** (4.3): a signed-in player's Backyard is on the list of pitches, under
the player's name, while they are in the game and for about ten minutes after, unless they
hide it in Settings. So other players can see that somebody is here. The privacy page says
so; whether the label should say anything more for it is the owner's call before the first
4.3 build goes to the App Store. No change to the label (Jamie, 2026-12-29).
The name is User ID and the presence is Gameplay Content, both already declared as linked and
for App Functionality.

**Contact Info — Name** stays off: a generated name is made from the game's words, and a
typed name (3.0) is a name in the game, not a contact name; it is Other User Content
(below). Mark the five
types above Product Interaction **linked to the user**: records connect the installation, the pitch and its
generated names. Mark **Product Interaction not linked**: its requests carry no member,
device or player id, no name and no code, only fixed names and how many, and the daily key
is random, made fresh each UTC day and on each launch, and kept nowhere (Apple's own
example of protection is stripping identifiers before collection; nothing ties the counts
back to anyone). Even a report with substituted member IDs can be joined back to the game by pitch and document version. Mark tracking **No** for each type. Ordinary aim is transient (the Holler's preset phrases, which were too, are gone after 3.3.0 build 962). The app requests no contacts, location, photos, microphone, advertising identifier or payments. From 3.0 it has no `NSPhotoLibraryAddUsageDescription`: that was for the share sheet's Save Video on a highlight reel, and reels are gone. Review the public privacy-policy URL and these answers against the submitted build. [Apple's privacy definitions](https://developer.apple.com/app-store/app-privacy-details/)

### From 2.1: accounts (the owner's App Store Connect change)

Optional accounts on the iPhone and iPad (2.1; the web's backend/api/API.md "Accounts"):
add **Contact Info — Email Address**, linked, used for **App Functionality** (signing in)
and **Developer's Advertising or Marketing** (the newsletter, only when its box is
ticked), not used for tracking; and **Location — Coarse Location**, linked, **App
Functionality**: the player card's city, picked from the api's search (rounded to 0.1
degree), which pitches near me read, and the device's approximate location when the
player taps USE MY LOCATION (Jamie, 2026-12-09): asked when in use only, at reduced
accuracy, rounded to 0.01 degree before it is sent, for Pitches near me (used for the
search, not kept) and a pitch's place (kept with the place, told only to its maker;
`NSLocationWhenInUseUsageDescription` says so). The manifest says both
(`PrivacyManifestTests`). An account is deleted in the app (DELETE ACCOUNT on
Your profile), as App Review requires of an app that makes one. The Apple TV and
Vision Pro apps make no account.

### 4.0 privacy check

Check the signed build and policy against the account service before release.
A guest’s language override stays local. A signed-in selection and the last
supported device language are private account data for displaying the game
and sending translated messages. Automatic clears the explicit override.
See `KubbPitch/LanguageSettings.swift`. Check device notification registration
and mode turn preferences separately from that language selection.

Signed-in mode results can enter account history and award badges. Check the
gameplay disclosure for those records as well as ordinary shared pitches.
The [hand counters](ANALYTICS.md) report fixed events, including separate
first-hit ranges. They carry no account, throw input or free text. Verify
the release build, linked data and purposes before updating store answers.

### Sign in with Apple privacy check

Review the linked User ID and Email Address answers for App Functionality
before submission. Apple can supply a relay address. The app requests email
only. It keeps the Apple user identifier with the session in Keychain. The
API keeps a digest for linking and an encrypted refresh token for revocation.
Confirm the policy covers recovery addresses, forwarding changes, disconnect
and deletion. Signing in with Apple does not subscribe a player to news.

### From 3.0: typed names, and the TV's sign-in (the owner's App Store Connect change)

3.0.0 is the first App Store version with accounts, so 2.1's changes above (Email
Address, Coarse Location, Crash Data) go in with it, never having been published. 3.0 adds
one type: **User Content — Other User Content**, linked, **App Functionality**, not used
for tracking: a signed-in player's typed name and a lasting pitch's typed name (while
`/versions.json`'s `social.typedNames` is on; on since web 1.80.0). Each is checked by the
api before it is kept: fixed rules, a word list, then Claude Haiku from Anthropic, which is
sent the name alone, as the api's service provider for the check (the web's /privacy/ says
so); the answer is kept 30 days. The iPhone's manifest declares it (`PrivacyManifestTests`).
The player's typed name also stands as their screen name, already under **Identifiers —
User ID**. An Apple TV signs in with a code a signed-in phone confirms: it holds the
account's session in its Keychain and types no email, so its manifest keeps User ID and
Gameplay Content as before. Vision Pro: no change.

### From 2.1: error reports and crashes (the owner's App Store Connect change)

The apps' error reports (above) are **Diagnostics — Other Diagnostic Data**, already on the
label for feedback, linked, App Functionality: the label stays as it is for them. The one
change is the owner's to make in App Store Connect before 2.1 goes to the App Store: add
**Diagnostics — Crash Data**, used for **App Functionality**, **not linked** to the user,
**not** used for tracking (MetricKit's crash type and signal on the iPhone and iPad). The
manifests already say it: the iPhone's declares Crash Data not linked, and the Vision Pro's
too from 3.2; the Apple TV's and Vision Pro's declare Other Diagnostic Data not linked
(`PrivacyManifestTests`). The web's
privacy page should say that the apps send their errors and crashes; that is the web's.

### From 3.2: richer error reports (the owner's check)

Version 2 of the error report adds no new type of data to the label, as written here: the
moment and the crumbs are diagnostics, collected only inside an error report and only to
find its cause; the match is the game state Other Diagnostic Data already names, with its
names replaced; the crash's frames are Crash Data. The OS's version (major.minor), the
device's class and its memory in GB are new fields, none of them the device's model.
**Check:** the owner decides whether the crumbs (screens and actions by their fixed names,
the same names the counts send) also want **App Functionality** beside Analytics on
**Usage Data — Product Interaction**; the manifests keep Analytics alone until then. The
web's `/privacy/` says what its own reports carry; its apps paragraph gets the same words
when this build ships.

### From 3.2: error reports and match tags (decided 2026-12-18)

Jamie, 2026-12-18: "matches have tags that can be used to attach". A report may name its
match's tags (the web's backend/api/API.md "An error report", `context.pitchTag` and
`context.gameTag`; never a player's tag): the pitch's on any pitch, the game's once the
api has kept it (a pitch's game, or a signed-in match after `game` answered
`{ ok, tag }`). A game's tag looks up publicly (`tag/<TAG>`) to the match's players, their
names and their tags, and a signed-in match on one device has one person in it; a pitch's
tag looks up to its card and the signed-in players who play there. So a report that
carries a tag is **linked to the user** in Apple's sense: it is not stripped of what joins
it back to an account before it is collected.

- **App Store, iPhone and iPad.** The label already marks **Diagnostics, Other Diagnostic
  Data** linked, App Functionality (the table above), and the iPhone's manifest says the
  same: the tags change no answer. **Crash Data** stays not linked: a crash report is
  sent without the detail (`report(... withDetail: false)`), so it never carries a tag.
- **Apple TV and Vision Pro** send no tag: their manifests declare Other Diagnostic Data
  not linked (`PrivacyManifestTests`), and the Vision Pro makes no account and has no
  pitch. One label covers all three apps ("One label for three apps"), and it says linked,
  so the label holds either way; the manifests stay true because these two never send one.
- **Google Play, Data safety** (the Android port, throwingwood-kotlin): the form has no
  linked or not linked question for a type. Its answers are which types are collected
  (App info and performance: Crash logs, Diagnostics), why (App functionality), whether
  shared (no) and whether a user can ask for deletion. Tags change none of them. Deleting
  an account keeps its tags only as `{ kind, gone }` (API.md "Tags"), so after a deletion a
  kept report's game tag finds the match but no longer the account.
- **The web's `/privacy/`** said "Nothing in a report says who sent it". Jamie approved
  the tags on 2026-12-18 ("Approve match tags"), and from web 3.2.16 the page says a report
  from a match can carry the pitch's and the game's tags, never yours, and that a tag leads
  to the match and its players; the apps paragraph says the iPhone and iPad send them too.
  The store entries need no change.

### From 2.1: Watch a pitch and a signed-in player's matches

Two more things travel for a signed-in player (ONLINE.md "Watch a pitch and badges"), both
linked to their account: the device's APNs push token with the pitches they watch
(**Identifiers — Device ID**, App Functionality: alerts about a watched pitch), and their
finished solo matches against a bot (**User Content — Gameplay Content**, already on the
label: kept to count their badges). A guest's solo matches stay on the phone. The label's
types do not change; the sentence above "Practice and solo stay on the phone" becomes
"for a guest". The owner reviews both before 2.1 goes to the App Store, with the web's
privacy page.

### From 1.8.0: one label for three apps

App Privacy is answered once for the app and covers every platform in the record
([Apple](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy)),
so from 1.8.0 the label speaks for the iPhone and iPad, the Apple TV and the Apple Vision
Pro apps together. The anonymous counts (pull request 132, docs/ANALYTICS.md) are on
`main`, so the answers are the table above: data collected Yes, tracking No; the five types
linked to the user and none used for tracking (Identifiers User ID and Device ID, App
Functionality; User Content Gameplay Content, App Functionality and Analytics, and Customer
Support, App Functionality; Diagnostics Other Diagnostic Data, App Functionality); and
**Usage Data, Product Interaction**: collected, Analytics only, **not linked**, not used for
tracking. Contact Info Name stays off. The label in App Store Connect is the owner's to
change, before a build with the counts goes to the App Store; the web's privacy page
already says what the counts send (its pull request 225).

- **Apple TV** adds nothing to the label but the counts. It joins and hosts pitches through
  the same kit (`OnlinePitch`) as the iPhone: its generated name, a member id (one of its
  own on a pitch of a 12 character code, which every pitch it makes has; an observer id of
  its own when it watches), the key the pitch gave it (Keychain), presence, the engine it
  carries, and the match's actions for the computer players it runs. It reads
  `/versions.json`, and from 2.1 sends its error reports. It has no Send feedback, no share.
- **Apple Vision Pro** sends only the counts and, from 2.1, its error reports: it has no
  online play. It also reads `/versions.json` (from 2.1), a plain GET in an ephemeral
  session that carries nothing of the player's. Hand tracking and world tracking stay on the device and are never
  stored or sent, so the label's Body (Hands) and Surroundings types do not apply. Its
  score sheet's Share is the system share sheet, the player's own choice of destination.

"No ads, no tracking" in the listing stays true.

**Privacy manifests.** Each app carries its own. `ThrowingWood/PrivacyInfo.xcprivacy`
(iPhone and iPad) declares the five types above and Product Interaction (not linked,
Analytics only), and no Contact Info Name, as this worksheet answers (every name is
generated; RELEASE-1.8.0.md, S10). `ThrowingWoodTV/PrivacyInfo.xcprivacy` declares User ID
and Gameplay Content as the iPhone does (the TV plays on the same pitches through the same
`OnlinePitch`) and Product Interaction, but not Device ID: the TV joins as a player only the
12 character codes it makes, which take a member id of their own, and watches under an
observer id held in memory, so it never keeps or sends the device-wide `kubb.member` id
(`DeviceMemberIDStore`) that the iPhone still uses on an older, shorter code.
`ThrowingWoodVision/PrivacyInfo.xcprivacy` declares Product Interaction alone, the
headset's only data that leaves it. The TV and Vision Pro manifests came with the counts
(RELEASE-1.8.0.md, M3). `PrivacyManifestTests` holds the three manifests to this, and scans
each app and the kit for a required-reason API category its manifest does not declare.

Each manifest declares three required-reason categories. `CA92.1` covers the app's own UserDefaults for settings and its random member key in GameModel, GameFeedback and DeviceMemberIDStore. `35F9.1` covers elapsed time within the app. PitchAudio compares systemUptime to each sound voice's busy-until time; the TV's kiosk clock (TVModel.now) and the headset's charge of a held throw read it too. That clock stays on device. `C617.1` covers when a kept game's own file was last written, which its row in the Games tab says (ModeGames). The report's wall-clock timestamp comes from Date. The core, Lua and musl supply game logic and math. [Apple's required reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)

## Error reports

The apps' errors and crashes land in the games bucket with the web's, kept for good (the
web's backend/api/API.md "An error report", "Version 2"). On the web checkout:
`AWS_PROFILE=cloud-engineer npm run errors:pull` fetches them to `build/errors/`,
`npm run errors:show` groups them by fingerprint with each group's context, crumbs and
game, and `npm run errors:replay -- <file>` plays the match from its placeholder start to
the moment of the error on the same engine.

**Symbolicating an app's stack.** A caught error's frames are `Module/File.swift:line`
already. A crash's are `<binary> +0x<offset>`, the offset into that binary's text
segment, and the report's `version` and `build` name the upload. Its dSYM is the archive
`scripts/testflight.sh` kept on Otto:
`build/testflight/<version>-<build>/run.*/ThrowingWood.xcarchive/dSYMs/`, and under
`tvOS/` and `visionOS/` for those apps. The kit links into the app's executable, so one
dSYM covers the app's own frames:

```sh
dsym=build/testflight/3.2.0-877/run.*/ThrowingWood.xcarchive/dSYMs/ThrowingWood.app.dSYM
dwarfdump --uuid $dsym     # the build's, if two archives share a number
atos -arch arm64 -o $dsym/Contents/Resources/DWARF/ThrowingWood -l 0x100000000 0x1001a2b3c
```

`-l` is the executable's `__TEXT` address (`0x100000000`), and the address is it plus the
frame's offset (`ThrowingWood +0x1a2b3c`). A system library's frames (`libswiftCore.dylib`,
`UIKitCore`) need the device's OS symbols and are usually read by their name alone.

## Age-rating worksheet

| Question group | Proposed response and basis |
| --- | --- |
| User-generated content | No (from 0.9). A player authors nothing free-form that others see: names and team names are generated from the game's own word lists and picked from them (the pitch server refuses any other), reactions are a fixed set (the Holler's phrases up to 3.3.0 build 962, emotes since 3.0; a receiver drops anything else), options come from fixed lists. Free-text feedback goes privately to the developer. Apple has not ruled on picked-from-list names that we know of (kubb-engine docs/NAMES.md section 6), so this is defensible, not certain. |
| Messaging and chat | No. Players cannot write to each other: the only thing sent between them beyond play is an emote, one of the site's fixed catalog of pictures (up to 3.3.0 build 962 also a HOLLER, one of a fixed set of phrases and emoji), and a receiver shows only an exact member of that set. Answer Yes instead if Apple counts preset emotes as chat. Feedback goes privately to the developer. |
| Contests | None. Apple's contests are events where users compete for rankings, rewards or personal goals, and the game has none: a match is a game between players, with no stakes, prizes or standings. (The first draft said Frequent, which would have rated the app 13+.) |
| In-app controls | No parental controls or age assurance. |
| Other capabilities | No social media feed, unrestricted web access or advertising. Sharing uses the system share sheet. |
| Mature themes, fear, profanity, substance references, sexual content and nudity | None in authored content. |
| Violence and weapons | None. The sporting equipment hits wooden pieces on the pitch. |
| Medical, treatment, health and wellness | None. |
| Gambling and loot boxes | None, including simulated gambling. |

Enter the answers for the release build and review the age rating Apple computes in each territory. The build makes no Kids Category claim. [Apple's rating definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/)

## Export compliance

Answer **No** to use of non-exempt encryption. For the encryption-algorithm question, select none of the listed algorithms implemented by the app. The live socket uses Apple's URLSessionWebSocketTask with system TLS. The app ships no custom or third-party cryptography. Game state hashes check that two plays agree. Config/Info.plist already sets ITSAppUsesNonExemptEncryption to false. [Apple's encryption documentation](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/)

## Draft store listing

The listing for 1.8.0, for all three platforms, is [store/LISTING.md](store/LISTING.md).
The draft and the 1.0 listing below are kept as history; neither is true of 1.8.0 (no
surface to choose, and Snow in place of "a Minnesota snowfall").

**Kubb: Throwing Wood**

Six batons. Ten kubbs. One king. Take aim from the baseline and send the wood across the pitch. Leave the king standing until the other side is clear.

Find your range in practice, play a match against the computer, or send a pitch link to a friend. An iPhone and a web browser can play opposite sides of the same match. Choose grass, sand or snow, raise your field kubbs, and read the finished game back on its score sheet.

**Keywords** — kubb,lawn,baton,king,wood,backyard,throw,toss,pitch,multiplayer,Viking,chess

### The 1.0 listing (in App Store Connect)

The draft above predates scenes and Kid matches. This one is the listing submitted with
1.0.0 on 2026-11-22.

**Kubb: Throwing Wood**

Six batons. Ten kubbs. One king. Kubb is the lawn game of knocking down your
opponent's wooden blocks before you topple the king, and Throwing Wood puts the pitch
in your hand: set your arc, from a high lob to a low, hard drive, your tilt and your
stance, then wind the meter back and flick.

Play the computer at four levels, from a gentle Kid match (three kubbs a side, thrown
from the cones) to Pro. Send a pitch link to a friend and play opposite sides of the
same match, iPhone against iPhone or iPhone against a web browser, with every throw
the same on both, and fill out either team with computer players at their own levels.

Choose where you play: a summer park, a beach by the sea, a campsite under the full
moon, Techno's grid of light, a Minnesota snowfall, a tournament field with matches
going on around you, or the black and white of the original handheld game. Raise your
field kubbs, place the punishment kubbs, and read the finished game back on its score
sheet in Planet Kubb notation.

Every name in the game is made from its own word lists, so there is nothing to type and
nothing to moderate. No ads, no tracking.

**Keywords** (94 of 100 characters) —
kubb,lawn game,baton,king,viking chess,backyard,throw,toss,scenes,kids,multiplayer,score sheet

## Screenshots

The 3.2.0 iPhone (two sizes) and iPad sets were taken on 2026-12-17 and are described
below; they replaced 2.0.0's in the iOS 3.2.0 version the same evening
(`tools/asc-upload-media.py` with `ASC_LOCALIZATION` set to that version's en-US, after
the draft's copies of 2.0.0's were deleted; the live 2.0.0 keeps its own). The Apple TV and
Apple Vision Pro sets of 3.2.0 are described after them.

Apple's specification (read 2026-12-02,
[Apple's screenshot specification](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications)):
iPhone needs "at least one screenshot for iPhone with Dynamic Island (medium display)"
(1206 x 2622 or 1179 x 2556, the iPhone 17; the API's `APP_IPHONE_61`); the large Dynamic
Island class (1260 x 2736, 1290 x 2796 or 1320 x 2868, `APP_IPHONE_67`) is accepted beside
it, and both are uploaded. An app that runs on iPad needs one set in the 13-inch class
(2064 x 2752 or 2048 x 2732, `APP_IPAD_PRO_3GEN_129`). Apple TV takes 1920 x 1080 or
3840 x 2160 (`APP_APPLE_TV`), Apple Vision Pro 3840 x 2160 (`APP_APPLE_VISION_PRO`). One to
ten pictures a set, PNG or JPEG, no alpha channel.

The iPhone and iPad PNGs under `docs/store/` come from the Release simulator app on the
iPhone 17 Pro Max (1320 x 2868), the iPhone 17 (1206 x 2622) and the iPad Pro 13-inch (M5,
2064 x 2752), each booted, shot and shut down in turn, status bar at 9:41 with a full
battery (the iPad's shows the simulator's date; its status bar takes no date), the whole
framebuffer (no Dynamic Island or rounded corners drawn, as a device's own screenshot; the
simulator now and then draws the island into a capture, and the tool takes that one again),
real screens with invented names and no words added (`tools/store-snapshots.sh`, which
flattens the alpha the simulator leaves). An iPad keeps the phone's control sizes, so its
pictures are mostly pitch; that is the app as it is, not a framing choice.

Every one is play on a pitch (the owner, 2026-11-22: "i want to make sure we highlight
some of the different scenes in the screenshots. no scoresheet -- show gameplay."): no
menu, no scene tiles, no winner card and no score sheet, every pitch flat and unmarked, and
never "The king is in the way". The first three are the ones a search result shows, so they
sell the game: the timed throw, a double falling, the Beach. Retaken for 3.2.0 on
2026-12-17 from the 3.2.0 Release simulator build (engine 3.2.0), the same shots as
2.0.0's in the 3.x look: the score strip with both sides' names, the steps, the round
menu button, the ARC and TILT plates. Then the scenes that look most different. In
order:

1. `1-meter`: Park. The timed throw's light bar with the knob wound to its band, the steps THROW, POWER, RELEASE, 4 M, the circle on a group of field kubbs 4 m off.
2. `2-double`: Park. A drive into the group in slow motion, two field kubbs going down at once (KLAK, KLAK!).
3. `3-beach`: Beach. A baton in the air over the loose sand, the sea behind.
4. `4-camping`: Camping. A baton in the air under the full moon, stardust behind it, the king glowing.
5. `5-techno`: Techno. A drive into the lit kubbs on the grid, TOK!
6. `6-mars`: Mars. The timed throw's bar wound back on the red ground, the kubbs' long shadows.
7. `7-court`: Court. A baton in the air over the foam mat inside its low boards, the hall behind.
8. `8-snow`: Snow. A drive into the group among the pines, the snow falling.
9. `9-tournament`: Tournament. The player's baton in flight on the mown stripes, numbered pitch corners and another match in play beyond.
10. `10-bw`: Black & White. The double in one bit.

Every one is the solo tool's (`tools/solo-snapshots.py`, run by `tools/store-snapshots.sh`):
`flight`, `neighboursflight`, and three of `STORE_SHOTS` (`wound`, the `drivemeterwound`
review mode; `double`, `driveflight` 42 frames into the advantage fixture's drive from
1.5 m), each with `--scene`. `--player` names side A in every fixture.

Each is `iphone-17-pro-max-<n>-<name>.png`, `iphone-17-<n>-<name>.png` and
`ipad-pro-13-<n>-<name>.png`, ten a device.

The Apple TV and Vision Pro sets are not kept here. 3.2.0's, taken 2026-12-17 from the
3.2.0 Debug simulator builds (the same code as build 877) and uploaded to the tvOS and
visionOS 3.2.0 versions the same evening (3840 x 2160, flattened with
`tools/flatten-png.swift`; the draft's copies of 2.0.0's deleted first, the live 2.0.0 keeps
its own):

- Apple TV, seven, on the Apple TV 4K (4th generation) simulator, everything on 127.0.0.1:
  1. `appletv-1-drive`: Snow, an online match, a drive into a cluster in slow motion.
  2. `appletv-2-lobby`: the lobby with two players, a bot on Team B, the QR code and PIN 4827
     (`TV_REVIEW=lobby` on the helper's pitch server; the QR code holds a play.throwingwood.com
     link to an invented code).
  3. `appletv-3-all-in`: the same match, ALL IN as the raised kubbs land.
  4. `appletv-4-pitches`: Pick a pitch with invented pitches (`TV_REVIEW=home`).
  5. `appletv-5-scenes`: Pick a scene, WHO YOU PLAY under it (`TVPlayTests`).
  6. `appletv-6-throw`: the TV's own match against a bot on the remote, at POWER, the set-up
     list beside it (`TVPlayTests`).
  7. `appletv-7-emotes`: emotes over the attract match (`TV_REVIEW=emotes`, the art from the
     web's built site on 127.0.0.1:4322).

  1 and 3 come from `CrossplayTests` with `TEST_RUNNER_TV_SHOTS`, `TEST_RUNNER_TV_REPLAY_ANY=1`
  and `TEST_RUNNER_TV_UNTIL_OVER=1` against `tools/tv-crossplay.mjs` (docs/TVOS.md "Verify"),
  5 and 6 from `TVPlayTests` with `simctl io screenshot` every 1.5 s. Build 877's TV says
  "Club Bot" in 4 to 6; its next build starts on Beginner (#327). The winner card is left
  out: the helper's browser resigns to end the match, so it says who resigned. The
  simulator sends the app to the background about nine seconds into `TV_REVIEW=emotes`:
  take that picture in its first seconds.
- Apple Vision Pro, six, on the Apple Vision Pro simulator: 1. life size mid-throw (RIGHT ON
  TIME), 2. the tabletop match, 3. Home, 4. the set inspector (Mars, NASA set) beside Home,
  5. Mars practice on the tabletop, 6. the position inspector. All but Home come from
  `VisionTests` with `TEST_RUNNER_VISION_SHOTS` and a watcher (docs/VISIONOS.md "Building and
  testing"); Home is a launch captured after its splash has gone (the tests' `01-home` is
  taken under it). Pictures with the simulator's "Throwing by hand needs hand tracking"
  banner are left out, which leaves out every life-size practice scene.

## App previews

Apple's specification (read 2026-11-22,
[App preview specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications/)):
15 to 30 seconds, at most 30 frames a second and 500 MB, up to three previews a device
size and language, shown before the screenshots. H.264 (`.mov`, `.m4v`, `.mp4`),
progressive, up to High Profile level 4.0, a target of 10 to 12 Mbps (or ProRes 422 HQ
in a `.mov`); stereo AAC at 256 kbps, 44.1 or 48 kHz, one two-channel track or two
one-channel tracks, every track enabled. Portrait 886 x 1920 is accepted for every
iPhone class with Face ID or a Dynamic Island, and 1200 x 1600 for the 13-inch iPad; a
class without its own is scaled from a related one. The default poster frame is the one
at 5 seconds.

**What is in the store** is three of the game's own highlight reels a device (the
owner, 2026-11-22: "highlight reels of three different scenes are the ideal things"):
Park, Techno and Camping, each a match of a generated name against the computer that
ends on the king, 25 to 29 s, with the reel's captions and sound, a one second title and
no end card. They are drawn by the web repository's reel renderer at the store's sizes
(886 x 1920 and 1200 x 1600; the change that adds those sizes is the web repository's
pull request 135, open as this is written), kept in
`build/store-previews/reels/` (not committed) with the commands that made them, and
went up with `tools/asc-upload-media.py preview IPHONE_67` and `preview
IPAD_PRO_3GEN_129`. A reel is the engine's picture of a match, not a recording of the
phone's screen; App Review's guideline 2.3.4 asks for screen captures of the app, so if a
reviewer refuses them the captured preview below takes their place.

One preview is made here, for the iPhone, as real play (the owner, 2026-11-22: "focus on
game play.. and show 3 or 4 diff scenes"); the owner's first choice for the store's
previews is the game's own highlight reels, so this one is the fallback. No iPad preview
is made. `python3 tools/store-previews.py <simulator app>` films and cuts it into
`build/store-previews/` (not committed): `iphone-17-pro-max-preview-1.mp4`, 886 x 1920,
about 20.5 s, with `iphone-17-pro-max-preview-1-poster.png`, its frame at 5 s. Three
scenes, plain cuts, no titles, captions or added graphics:

| From | Scene | What happens |
| --- | --- | --- |
| 0.0 s | Park | The opening throw: the aim dragged to the next base kubb, the clock wound and flicked, the baton in slow motion, TOK!, the kubb down, the verdict. The frame at 5.0 s is the TOK! |
| 6.9 s | Techno | Two batons into a knot of six field kubbs 5 m off: rings on the grid, 1 down, then KLAK! KLAK!, 2 down |
| 16.3 s | Camping | At the king under the moon: wound, flicked, KING!, the king down |

How it is made:

- **The app is the build as it is.** It is launched as a player launches it, with no
  review mode. Each scene starts from a kept match the app resumes (`solo-match.json` in
  its Application Support, the file `MatchSave` writes), and what a throw does is what
  the engine does with the touches it is given.
- **The positions** (`tools/store-previews/park.json`, `techno.json`, `camping.json`)
  are matches started as `startSolo` starts them, each in its scene, and played on from
  a fixed seed by the engine's own computer player on both sides until the throw wanted:
  `node tools/preview-positions.mjs` (this repository's engine on the web client's host,
  the web checkout read only). Never a saved or recorded game.
- **The touches** are a UI-testing bundle's (`tools/review-turn`, `Play`): a tap on
  THROW, a drag of the aim, a swing round the clock to the middle of the power band and
  of the release band, as a finger makes them. XCTest's public gestures are one straight
  stroke, so the swing's path is built with the event classes those gestures use.
- **The recording** is `xcrun simctl io recordVideo`, cut by the times the touches were
  made and encoded with ffmpeg to the specification (High Profile level 4.0, 30 frames a
  second, held at 11 Mbps). **There is no sound**: the simulator's recording has none,
  and none is added; the file carries a silent stereo AAC track (48 kHz) so it has the
  track the specification names. Sound from a phone would need a capture of its own.
- **The phone is the iPhone 16e's simulator**, not the 17 Pro Max the pictures use: a
  recording of a Dynamic Island simulator has the island drawn into every frame as a
  black pill, which a phone's own screen recording never has. The 16e's screen is the
  same shape (1170 x 2532, scaled to 888 x 1920 and a pixel trimmed from each side); the
  file keeps the store slot's name.

## First signed iPhone checklist

- Run the KubbEngineTests golden suite from Xcode against the connected iPhone. Match every action hash in every reference match (engine 1.0: 880 in 21). Record device model, OS and commit with the result.
- On a ProMotion phone, enable the full refresh rate and profile an optimized build in Instruments. Measure frame intervals and update/draw time through aim, release, flight, impact and rest. Record median, p95, p99 and longest frame against the 8.33 ms budget at 120 Hz. Check input-to-knock timing through the speaker and Bluetooth.
- Feel band entry and exit, release, light and heavy contact, the three surface landings, king-down, win and hand-off. Check spectator cues, slow motion, SKIP and the HAPTICS switch. Use the provisional values in [FEEL.md](FEEL.md) as the comparison.
- Test the silent switch, other music, audio interruption and route changes. Check independent SOUND and HAPTICS settings after relaunch, and that leaving a pitch stops both.
- Play one intended match with the website from join through rematch. Check both sides' throws, reconnect, scores and the kept replay. Use an authorized human play session for this check.
- Tap a shared pitch link after enabling the association. Follow [UNIVERSAL-LINKS.md](UNIVERSAL-LINKS.md) for cold and warm launches.

# Engines the app carries

## 4.0 candidate

An app with a 4.x bundle version uses engine 4.1.1 for every new local
game and practice session. The compatibility catalog keeps 3.3.4 and 3.2.2.
Use the original minor when reopening any save, pitch or replay. A shared
Kubb game negotiates the newest common minor. The other modes require 4.1.
If the 4.1 folder is missing the game cannot start.

For compatibility with previous builds, the source directories keep their
names: the default for 4.x is `DEVELOPMENT=v4.1.1` in `Engines/4.1`, with
`TAG=v3.3.4` in `Engine` and `OLDER=(v3.2.2)` in `Engines/3.2`. The vendor
script's `active-tag` reports the 4.1 pin for receipts. Check all three
copies with `scripts/vendor-engine.sh check-artifact path/to/ThrowingWood.app`.
Host-only Swift tests lack an application version, so tests of 4.0 explicitly
use `EngineCatalog.development()`. Tests of earlier releases keep the old
catalog.

## 3.3 policy

**From 3.3 on every app carries two engines, 3.3 and 3.2** (Jamie, 2026-12-20: "we need
to go back to supporting multiple versions of the engine at the same time. So bundle the
3.2 engine as well as the 3.3 engine in all these releases."). "The rule" below is in
force again: `TAG=v3.3.4`, `OLDER=(v3.2.2)` (3.2 rides at 3.2.2, which adds the bots'
emotes and the raise fix and moves no hash, so it plays every 3.2.0 match). The policy for every client (which builds
carry which engines, a setting only the newer engine has, a 3.2 player arriving during
a 3.3 game) is the web's docs/ENGINES.md "Engines 3.2 and 3.3 together". Dropping 3.2
is Jamie's call.

- A new solo, practice or local game plays on 3.3.
- A pitch plays on the newest engine the host and every seated player carry
  (`pitch.engineFor`): a 3.2-only player (the App Store's 3.2.0, Android Preview 3)
  makes it a 3.2 pitch. The lobby then shows each setting only 3.3 has (Kubb Stacking)
  as "Not on this pitch", "Needs every player on version 3.3."
  (`PitchController.newerRows`, `LobbyWords.newerValue`, `newerNote`), and while one is
  on, "Kubb Stacking is off for this game: not every player has the newest Throwing
  Wood." (`newerOff`). The words are the web's `contract/words.json`.
- Saves, replays, watching and pitch links play on their own engine from 3.2.0 on.

## Offline 3.2 candidate

To build the isolated iPhone and iPad preview, run `node tools/development.mjs --field`
in the engine checkout. In this checkout run the following with that output folder.

```sh
python3 tools/field-preview.py /path/to/kubb-engine/build/development
```

This verifies the web bundle and its individual source hashes, then runs
the Swift practice and Backyard tests on that copy. A seeded Backyard
game resumes from disk after five decisions, finishes, verifies each
replay hash and plays through the end card's replay player. The build
produces an unsigned Debug app for iOS Simulator and prints its engine
digest and location. Building leaves the simulators and vendors alone.

To play the built copy, run one command on a Mac with Xcode.

```sh
python3 tools/field-preview.py --play iPhone
python3 tools/field-preview.py --play iPad
```

Each command checks the installed build inputs and installs Kubb RC on
an iOS simulator only. It reuses a booted simulator of that type when
possible. Shut down the simulator when finished.

- PLAY starts a full Backyard game with the last lineup. SETUP changes
  the scene, opponents, throw difficulty and game options. A saved game
  resumes automatically on relaunch. REPLAY on the winner card plays
  back the match on its own candidate engine.
- PRACTICE opens five field Kubbs one meter away. THROW, POWER and
  RELEASE play the shot. RESET restores the row. A slow drag in the
  lens can keep a small offset through a change of stance. KUBBS
  switches to drilling and BATONS returns to the row.

The candidate uses a separate bundle identifier, no online entry,
accounts or shared replays, and a separate save folder for each engine
digest. Two candidates may carry the same version with different physics.
Only a Debug simulator build compiled with `KUBB_FIELD_PREVIEW` loads the
`FieldPractice` resource. Ordinary builds use their bundled engines.

## The rule

**The Apple apps carry their own release's engine and the previous release's** (Jamie,
2026-12-08: "Yeah, this is the right approach"; the web's docs/ENGINES.md and kubb-engine
docs/VERSIONING.md "Versions follow the release": engines overlap again from 2.0, and
engine 2.1 comes with app 2.1). App 2.1 will carry engine 2.1 and 1.13, so the App
Store's 2.0.0 (engine 1.13) and 2.1 share a pitch while people update.

- **The newest** plays everything new: every solo match, practice, watch and a pitch of
  players who carry it.
- **The previous release's** is used only where a match is on it: a pitch whose engine
  is it (`pitch.engineFor`, the newest engine every player and the host carry: the older
  one when a player carries nothing newer), and a kept unfinished match against the
  computer made on it, which is carried on on its own engine (Jamie agreed, 2026-12-08). A
  shared replay or a watched pitch on it opens on it too, since it is carried.
- **Anything older** than the two is an old match, as below.

**App 3.2 carries engine 3.2.0 alone** (`TAG=v3.2.0`, `OLDER=()`; Jamie, 2026-12-17:
"We are REMOVING SUPPORT FOR ALL OTHER ENGINES which will temporarily break online
play"; kubb-engine docs/CLIENTS.md "3.2.0"). The web dropped every other engine at the
same time, so 1.13.13 left the app with it: a save, replay or pitch from any earlier
engine is an old match, as below, and a 2.0 host's Kid pitch can no longer be played.
`/versions.json` raises `onlinePlay` to 3.2.0 on iPhone and Apple TV. The rule above
applies again from the next minor.

TestFlight 3.0 carried 3.0.4 and 1.13.13 (`TAG=v3.0.4`, `OLDER=(v1.13.13)`): 2.1.2 went only to
testers and became 3.0 (2026-12-10), so the previous App Store release is still 2.0 and
its engine, 1.13, is the older one. Before it app 2.1 carried 2.1.x and 1.13.13, and
before that 1.13 alone. The plumbing is still also tested with a second engine made at
test time (`EngineCatalog.withOlderCopy`: the newest's Lua under the version one minor
below, or the last of the major before for a `.0` (3.0's is 2.99.9; the two-engine tests
pick 2.0.9, before the themed words), as the web's tests make theirs; `EngineCatalogTests`,
`TwoEnginesTests`, `TwoEnginesSoloTests`, and scripts/test-vendor-engine.sh's older tag).

From 2026-12-01 to 2026-12-08 the app carried the newest engine only (the owner,
2026-12-01: "No person other than me has played any of these. Just drop backward
compatibility and playing saved games as a requirement until we get further along."). App
1.9.0 carries engine 1.13.0 and nothing else. Main carries 1.13.13 (the same matches: every hash
holds), which adds best of N on a pitch (1.13.1, not yet offered by the app), the TV camera (1.13.2, docs/MATCH.md) the Court's live neighbours playing inside their boards (1.13.4) the pieces as 3D models (1.13.5, which the Vision Pro draws) the king's carved crown (1.13.6) and the scenes' colours (1.13.7, `wood.palette`: every scene's ground on the iPhone, TV and Vision Pro, ScenePalette.swift) and the stake's model, the pitch's lines, the sets' names, brighter Beach and Tournament lines and a shallower crown (1.13.8, `wood.field`, PitchField.swift), stricter checks of a replayed or rebuilt match (1.13.9 and 1.13.10, no integration change), and a newer release's name words taken by the checks (1.13.11, `names.extend`, feature `servedNames`: docs/ONLINE.md "Names", ServedNames.swift), and how the game looks served by the site (1.13.12, `look.apply`, feature `servedLook`: docs/ONLINE.md "How the game looks", ServedLook.swift), and every scene colour in that look with field lines that must read at 3:1 (1.13.13).

| Engine | Reference corpus | Why the app carries it |
| --- | --- | --- |
| 3.3.4 | 3.3.0's and one of 3.3.3's, 35 matches / 1,251 actions (two with Kubb Stacking on; 3.3.1 to 3.3.4 are hash-neutral patches, 3.3.3 adds a match that takes the baseline from one end, and 3.3.4 keeps a judged kubb where it can be raised, which stopped a match before) | Every new match since app 3.3: solo, practice, watch and a pitch whose players all carry 3.3. Kubb Stacking, a match option, off by default (`newMatch { stacking }`, the pitch document's top-level `stacking`; the app offers no switch yet); a drill's circle is where the kubb lands (`aim.landing`), so drills throw differently and their hashes moved; batons throw as on 3.2. kubb-engine CHANGELOG and docs/CLIENTS.md 3.3.0. |
| 3.2.2 | 3.2.0's, 32 matches / 1,150 actions (a hash-neutral patch keeps 3.2.0's corpus) | The older engine since app 3.3 (`OLDER`): a pitch with a 3.2-only player (the App Store's 3.2.0, Android Preview 3), and a kept solo match, replay or watched pitch made on 3.2. 3.2.2: 3.3.4's raise fix. 3.2.1: the bots' emotes (`banter`). App 3.2 carried 3.2 alone, at 3.2.0 and then 3.2.1. 3.2.0: ARC sets the launch angle; a person's release is EARLY, ON TIME or LATE; the stance steps in by half a metre when a piece blocks; rounded pieces (`pieceGeometry`); the close drive is 1 m short, level in the hand. kubb-engine CHANGELOG and docs/CLIENTS.md 3.2.0. |
| 3.1.0 | 32 matches / 1,159 actions | Retired in app 3.2. TestFlight 3.1's new matches; the close drive used the existing timed swing. |
| 2.1.1 | 2.1.0's, less its two Kid matches (retired: 2.1.1 shares every match with 2.1.0; every hash moved at 2.1.0's start only because a match carries its engine's major.minor; the play is 1.13.13's) | Earlier TestFlight builds. 2.1.1: Kid mode is gone (Jamie, 2026-12-09: "remove kid mode from throwing wood entirely"): `new { mode = "kid" }` and a kept `opts.rules: "kid"` are refused (the app never sends either: docs/MATCH.md), `need.kid` and the Kid line are never sent; a 2.0 host's Kid pitch still plays on 1.13. 2.1.0: the Computer row is Beginner, Club, Pro; badge facts, the name builder's reels and scene pitch names (not yet used by the app). kubb-engine CHANGELOG 2.1.1 and 2.1.0. |
| 1.13.13 | 1.13.0, 34 matches / 1,289 actions (a hash-neutral patch keeps 1.13.0's corpus) | Retired in app 3.2. The App Store's 2.0 (engine 1.13.10, every hash the same): a pitch with a 2.0 player, and a kept solo match made on 1.13. 1.13.13: every scene colour the web draws is in the look, and `look.check` refuses a look whose field lines read under 3:1 on their pitch; paint only. 1.13.12: `look.doc`, `look.make`, `look.check`, `look.apply` (feature `servedLook`), the scenes' and sets' colours as a document the site serves; paint only. 1.13.11: `names.extend { words }` (feature `servedNames`), a newer release's names.words for the checks, never for generation. 1.13.10: shared match setup for replay and rebuild, and each golden match's winner and turn count checked. 1.13.9: shared namespace routing and byte-string hashing. 1.13.8: the stake's model (`wood.piece` kind stake), the pitch's lines (`wood.field`), the sets' order and names, Beach's lines rope brown and the Tournament's grass deeper, the king's crown a third shallower. 1.13.7: the scenes' colours (`wood.palette`). 1.13.6: the king's crown carved in its model. 1.13.5: the pieces as 3D models (`wood.piece`). 1.13.4: the Court's neighbours (`neighbours.open` with scene "court", layout "row", count 2) play inside their boards. 1.13.3: the watch cameras moved into the core (`core/watch.lua`) and HOW TO THROW walks the timed throw. 1.13.2: watch cameras for the other side's throws (`setView`'s `watch`). 1.13.1: best of N on a pitch. 1.13.0: Default aims that keep the king out of the line (a person's kubbs thrown in start to one side; a baton's circle and an unset stance avoid a line through the king) and `aim.kingInLine` for the warning, the inkast aimed by the re-measured tables, the computer's baton to go thrown with its current hand, every pitch flat, the pitch does not change during a match, the Court is a foam mat, Black & White is grass alone. |

The decision lives in `TAG` and `OLDER` in `scripts/vendor-engine.sh`. `TAG` is
vendored byte for byte into `ThrowingWoodKit/Sources/KubbEngine/Engine/` and its golden
driver and corpus into `ThrowingWoodKit/Tests/KubbEngineTests/Fixtures/golden/`; `OLDER`,
the previous release's tag (at most one, a minor below `TAG`'s; `v3.2.2` today), into
`Sources/KubbEngine/Engines/<major.minor>/` and
`Tests/KubbEngineTests/Fixtures/engines/<major.minor>/golden/`. Sync writes
`Sources/KubbEngine/Supported.swift` (`Engine.supportedOlder`) from `OLDER`, so a stale
build's leftover `Engines/` folder is never carried (`EngineCatalog.bundled`). `check` (in
CI) verifies every source file of both against its engine manifest, each corpus against
its own pin, Supported.swift against `OLDER`, that Package.swift copies `Engines` exactly
when `OLDER` names an engine, and that nothing else sits under `Engines/` or
`Fixtures/engines/`. Sync records the tag, corpus version, match count and both golden
file digests in each `golden/pin.json`. The Swift tests play each carried engine's pinned
matches against its own corpus (`GoldenTests`). After a build, `scripts/vendor-engine.sh
check-artifact <app>` checks the engines in that app against the vendored files: the
newest, `OLDER`'s, and no other folder in `Engines/`. TestFlight runs this on the archived
app before export.

- **A patch of the newest** (hash-neutral, 2.1.1): set `TAG`, run `sync`, then the tests
  (AGENTS.md).
- **A new release's engine** (app 2.1 takes engine 2.1): move the old `TAG` into
  `OLDER` (`OLDER=(v1.13.13)`), set `TAG=v2.1.0`, add `.copy("Engines")` to the
  `KubbEngine` target in Package.swift, run `sync`, then the tests. The release before's
  engine goes from `OLDER` at the same time: the app never carries more than two.
  When the engine minor changes, wait for the web's matching art on main, pin its commit
  in `scripts/vendor-art.sh`, run `scripts/vendor-art.sh sync` and include `ArtTests` in
  the adoption tests. The manifest records the engine even when every image is unchanged.
- **Stop carrying the older engine**: empty `OLDER`, take the copy out of Package.swift,
  run `sync`.

Engines 1.9, 1.8, 1.7, 1.5 and 1.4 went with app 1.7.0 on 2026-12-01. Engine 1.10 shares
no match with them (kubb-engine CHANGELOG 1.10.0: its snapshot's engine tag refuses a 1.9
or older match, save, pitch document or recording). Engine 1.10 went on 2026-12-02, before
1.7.0 was uploaded: 1.11 shares no match with it either (kubb-engine CHANGELOG 1.11.0), so a
1.10 save, replay or pitch is an old match like the rest. Engine 1.11 went with app 1.8.0
on 2026-12-02, after 1.7.0 (build 452) was uploaded on it: 1.12 shares no match with it
(kubb-engine CHANGELOG 1.12.0), so a 1.11 save, replay or pitch is an old match too.
Engine 1.12 went with app 1.9.0 on 2026-12-02: 1.13 shares no match with it (kubb-engine
CHANGELOG 1.13.0), so a 1.12 save, replay or pitch is an old match as well.

## A match from an older engine

A match belongs to the engine it was started on (its `match.engine` major.minor). One made
on a carried engine, the newest or the previous release's, plays on it. One made
on an engine this build does not carry is never played, replayed or reopened here: every
place one can be opened says `VersionWords.oldMatch` ("This match was made on an older
version of the game and can no longer be replayed.") and breaks nothing around it; the
device's own kept match still in progress says `VersionWords.oldSave` ("... can no longer be
continued.", the web's words) instead (`VersionWords.oldKept`).

- **A kept solo match** (a cold launch, PLAY THE COMPUTER) or **a finished one on its
  winner card**: the save's own files name its engine (`MatchSave.engineNamed`), else its
  snapshot (`engine.match`, engine 1.5 on); a snapshot that names none was made by 1.4 or
  older (`PitchSession.engineOf`). Not carried: `restore` throws `OldMatch` and changes
  nothing, the app drops the save and its trail and says the sentence, and PLAY THE
  COMPUTER opens the Backyard lobby for a fresh match.
- **A shared match by its code or link** (a sealed pitch): the kept replay's `engine`;
  not carried shows the sealed card with the sentence and HOME.
- **A pitch's match on an engine not carried** (a rejoin, or a peer on an older build):
  the controller refuses it (`mayPlay`, the version card; docs/ONLINE.md "Engines in one
  room").

Tests: `SoloTrailTests` (`aKeptMatchOnAnOlderEngineIsRefused`,
`aFinishedMatchOnAnOlderEngineIsRefused`, `aSharedReplayOnAnOlderEngineIsRefused`),
`EnginesTests` and `VersionWordsTests`.

## The multi-engine plumbing

The per-engine loader is the two-engine rule's: `EngineCatalog` (`bundled`, the newest and
`Engine.supportedOlder`; a test's own with `withOlderCopy`), `Engine.carried` (its list),
`Engine(minor:catalog:)`, `Engine.bundledOlder`, `EngineShelf(appVersion:catalog:)` and
the per-minor engines in `PitchController` and `PitchSession.useEngine` (a session's
`catalog`), the online engine negotiation (`pitch.announce` with both engines,
`pitch.engineFor`, the version cards), and `VersionLabel`'s "Also plays" line.

Every carried engine (3.2 on) offers the shared match's checks (`applyFrom`, `rebuild`, the
strict `restore`), sliced throws, the ground, `snapshotTransfer`, `snapshotWithHash` and
the served look and names, so the wrapper and the controller call them without asking
`features` first (as the web's engine wrapper does since 2026-12-21): the paths for an
engine without them went on 2026-12-21, with the controller's own sender check for an
engine before 1.5 (`senderRefusal`), its unchecked `apply` and resync, and the 1.0 and 1.4
branches of the side view and the computer's speed. Still asked: `pieceGeometry` (a
carried engine has it only with a rounded tune) and `banter` (3.2.1 on). A snapshot that
names no engine (made by 1.4 or older) is still read only to refuse it as an old match
(`PitchSession.engineOf`, below). The names safety for a pitch with an older member (the
classic and typed stand-ins, the web's pitch-names.js) stays as the web keeps it. What
could still go in a follow-up: the lobby's `try?` fallbacks for engines before 0.14 and
3.0 (`optionRows`, `optionsOf`), the Minnesota scene's drawing, and the practice `setSurface`
call (`PitchSession.surface`), which no screen offers now. From engine 1.11.0 every pitch
is flat (`ground` answers `flat = true` with every height and slope 0), so the relief paths
could go too: `GroundMesh`'s heights and slope tone, and the `!flat` branches in
`PitchRenderer`, `PitchScene`, `GroundMaterial` and `Wood` (their tests draw the older
sloped fixtures in `Fixtures/ground/`).

## The engine's calls

From kubb-engine 3.3.1, `engine.json` lists every method `kubbCall` answers (`calls`, each
with the release it arrived in; kubb-engine docs/CLIENTS.md "diff your wrappers").
`scripts/engine_calls.py` reads every call the app's Swift makes (an engine's `.call`,
`kubbCall` through `callGlobal`, and the wrappers that pass a name on with the namespace
they add: `pitchCall`, `newestCall`, PitchNaming's `call` and the controller's `reduce` (and its
lists of reducers) are `pitch.*`, Names' `call` is `names.*`, the
session's `read`, `replan`, `practiceDo` and `openMatch` are the session's) and checks each
against every carried engine's `calls`. An engine with no `calls` (3.2.2) is skipped
with a note, and at least one carried engine must list them (3.3.4 does). A name that is not a literal or a choice of two must be one of the known
forwarders, so a new computed name fails until the script reads its callers.
It runs in CI's checks job and in `scripts/local-check.sh`; its
tests are `python3 scripts/test_engine_calls.py`.

## The neighbours' engine

The Tournament's and the Court's live neighbouring pitches run on a second Lua state of the newest
engine, `Engine.neighbours()` (`Engine.Role.neighbours`): the same bundle, the host's
clock `__kubbClock` set before the boot chunk, and none of the session's host calls, so no
match can start on it. Only `neighbours.*` calls go to it, on a queue of its own
(`TournamentNeighbours`, docs/RENDER.md "The Tournament's neighbours"). It is scenery and
belongs to no match.

# Throwing Wood for Apple platforms: agent guide

Kubb: Throwing Wood for iPhone, iPad and Mac (Mac Catalyst, ThrowingWoodMac,
docs/DISTRIBUTION.md), plus two more apps from the same package: the
Apple TV app (`ThrowingWoodTV`; docs/TVOS.md) and the Apple Vision Pro app
(`ThrowingWoodVision`, a solo game; docs/VISIONOS.md), **frozen** since 2026-12-21. The game itself is
[kubb-engine](https://github.com/jthingelstad/kubb-engine), the Lua rules, physics and
session the web (throwingwood.com, repository `throwingwood-web`) and the Playdate run
too. **The web is the reference client**: its words, numbers, layout and protocol come
first, and this app follows them. `README.md` is the overview for people; this file is the
working rules; `docs/` is how things work (map: docs/AGENT-REFERENCE.md "Docs"). `CLAUDE.md` is a symlink to
this file. The workstream's state is `STATE.md` in the private `throwingwood` repo.

Reference behind these rules (the version label, the engine's C targets and vendoring,
every test path, the libm proof, each part of the game and the docs map):
[docs/AGENT-REFERENCE.md](docs/AGENT-REFERENCE.md). Read its section before changing the
part it covers. A code comment or doc citing `AGENTS.md` "<section>" for a section not
here means the same heading there.

## Rules

- **This repository is public.** Never commit a team id, an email, a local path, keys or
  signing files. `Config/Signing.local.xcconfig` and `Config/AppStoreConnect.local` are
  ignored by git.
- **Pull requests only**; rebase merges. Codex reviews each one: fix or answer every
  finding. Jamie's standing approval: merge your own pull request once CI is green and
  Codex is handled.
- **visionOS is frozen** (Jamie, 2026-12-21). No work on `ThrowingWoodVision` or
  `ThrowingWoodVisionUITests`, no visionOS builds, uploads or simulator runs. Leave the
  code in place; do not delete it and do not fix it when a kit change breaks it. CI and
  `scripts/testflight.sh` skip it. Only Jamie lifts the freeze.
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
  folder of its own outside `throwingwood-apple/` (never a `.wt/` in it):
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

`<app version> (<engine version>)`, or the app's version alone when the engine has the
same number, built in one place, `VersionLabel`, never typed. All Apple apps share one
version: bump `VERSION` and `MARKETING_VERSION` together; the build number is the
TestFlight script's. It never goes on the pitch wire, a kept match or a shared replay
(docs/AGENT-REFERENCE.md "The version a player sees").

## The engine must match the web's, bit for bit

A match on a phone and one in a browser are the same match only if every hash agrees.

- **Lua 5.4.5 and musl 1.2.5's math**, never Apple's libm. Both C targets build with
  `-ffp-contract=off -fno-builtin -fno-modules`; don't drop any of them. Update Lua or
  musl only with `scripts/vendor-c.sh` (docs/AGENT-REFERENCE.md "The engine: the detail").
- **The game's Lua** is a tagged kubb-engine release, `TAG` in `scripts/vendor-engine.sh`,
  and the previous release's, `OLDER`. Never edit the vendored files: fix kubb-engine,
  then move to its next tag.
- **Two engines, 3.3 and 3.2, from 3.3 on** (Jamie, 2026-12-20: "bundle the 3.2 engine as
  well as the 3.3 engine in all these releases"; the December 17 newest-only rule is
  over). Every app (iPhone, iPad, Mac, Apple TV, Vision Pro) carries both, so the App
  Store's 3.2.0 builds keep playing online. Dropping 3.2 is Jamie's call. The policy is
  the web's docs/ENGINES.md; this repo's is docs/ENGINES.md.
- **Moving to a new engine release:** read its CHANGELOG and docs/CLIENTS.md section, put
  the old `TAG` in `OLDER`, set `TAG`, add `.copy("Engines")` to the KubbEngine target in
  Package.swift, run `scripts/vendor-engine.sh sync`, then the focused adoption tests and
  the two-engine tests. Every golden
  action must match: a failing golden test is a determinism bug, never a fixture to
  regenerate (the corpus is made on the engine's reference platform).

## Testing

- `swift test --package-path ThrowingWoodKit`, and optimized:
  `swift test -c release -Xswiftc -enable-testing --package-path ThrowingWoodKit`.
  Simulator, app build, CI's jobs, the full suite, online and review-picture tests:
  docs/AGENT-REFERENCE.md "Testing". Run focused tests on Otto for the behaviour you
  changed.
- Online tests run against `FakePitch` or the web's local `wrangler dev` on 127.0.0.1,
  never production. Synthetic scenes and pictures use invented names only.

## Proving Apple's libm fails (manual, not CI)

The golden tests mean something only if Apple's libm would fail them: the command and
what it must show are docs/AGENT-REFERENCE.md "Proving Apple's libm fails".

## The game

Read the doc before changing the part it covers. Keep the web's numbers and words. Where
each part is, and its rules (the throw, renderer and layout, solo flow, online play, the
pitch and the online screen, computer players, names, settings, the 1.0 design):
docs/AGENT-REFERENCE.md from "The game on the phone". The rules that cut across them:

- Keep physics, cameras, slow motion and verdicts in the engine's session. Lobby, seat and
  sync rules are the engine's `pitch.*` alone; keep engine JSON as raw text.
- **The pieces, the pitch and the scenes' colours are the engine's**: never keep a copy in
  Swift: a colour, line or model changes in kubb-engine.
- Nothing another member sends is trusted: every incoming action goes through the engine's
  `applyFrom`. Tests make honest throws, never a scripted launch, wherever another member
  checks them.
- Names are the engine's: never read a snapshot's fields to judge names, and never show a
  refusal's text.

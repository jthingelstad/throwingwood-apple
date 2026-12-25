# Anonymous counts

The iPhone, iPad, Apple TV and Apple Vision Pro apps count how often their screens are
shown and a few actions are taken, and send those counts to
[Tinylytics App analytics](https://tinylytics.app/docs/analytics/app-analytics) (the
owner, 2026-12-02: "I want to adopt app analytics on throwing wood"). This page is the one
list of what is counted. A name not in these tables cannot be sent: the kit takes only the
members of two fixed lists (`CountedScreen` and `CountedAction` in
`ThrowingWoodKit/Sources/KubbPitch/AppCounts.swift`), never a string.

**One dashboard for every client** (the owner, 2026-12-04). The web game on
play.throwingwood.com counts on the same App analytics site with the platform `Web`, and
the web defines the shared names first: the web's
[docs/ANALYTICS.md](https://github.com/jthingelstad/throwingwood-web/blob/main/docs/ANALYTICS.md)
is the list for every client. Tinylytics does not break screens or actions down by
platform, so a name means the same thing on every device: a match starting or finishing
is `match_started_*` and `match_finished_*` everywhere (the TV and the pitch display
included, since 1.11), and a screen that exists on one device only carries the device in
its name (`/tv/...`, `/display/...`, `/vision/...`). Never reuse a name for another
meaning.

## The rules

- **Counts only.** Each request is `{"platform", "app_version", "client_key", "events":
  [{"kind", "name", "count"}]}`. A name is a screen or an action from the tables below.
  Never a pitch code, a team, player or generated name, a member id, a score, a seed, a
  file name, an engine version or anything typed. No per-throw events.
- **Batched in memory.** Counts add up as (kind, name) pairs and go at most every three
  minutes (`AppCounter.flushEvery`), and when the app resigns or goes to the background:
  one POST of JSON with `Content-Type: application/json`, at most 100 events and 16 KB
  (the collector's limits are 100 and 32 KB). Fire and forget, off the main thread, a
  10-second timeout, an ephemeral session with no cookies or cache, the answer (202) never
  read. Counts that do not go are dropped: never kept on the device, never retried.
- **Platform**, one spelling each (`CountPlatform`): `iOS` on an iPhone and `iPadOS` on an
  iPad (the same universal binary, decided at run time from
  `UIDevice.current.userInterfaceIdiom == .pad`), `macOS` when the iPhone app runs on a Mac
  (`ProcessInfo.processInfo.isiOSAppOnMac`), `tvOS` for ThrowingWoodTV. The receiver still understands historical `visionOS` counts.
- **`app_version`** is the marketing version (`CFBundleShortVersionString`, e.g. 1.7.0):
  never the build number, never the engine's version.
- **`client_key`** is a random UUID made once per UTC day and replaced at UTC midnight. It
  is held in memory only, so a relaunch makes a new one (the daily active count is an
  upper bound). It is never derived from or stored with a member, device or player id
  (not `DeviceMemberIDStore`'s `kubb.member`, not a pitch's key in the Keychain).
- **Never in testing.** Nothing is sent from a Debug build, a simulator build, the kit's
  own Mac build (its tests), or a process with XCTest's environment or classes or a
  simulator's environment (`CountGate`, compiled and checked at run time; `AppCountsTests`).
  Release builds on devices send: TestFlight and the App Store. No test or tool sends to
  the collector.
- **Kid matches count nothing** (Jamie, 2026-12-09: "No feedback in kid mode. No
  counting. Kid mode is just playing."): no start or finish, no screen, scene, level,
  throw control or resign, on any app, and a Kid match has no FEEDBACK. Since Kid mode left
  the apps (2.1) the only Kid match is a 1.13 Kid pitch made by a 2.0 app, and it counts
  nothing. `match_started_kid` and `match_finished_kid` went with app 2.1.
- **The collector** is Throwing Wood's App analytics site,
  `https://tinylytics.app/collector/app/kBzN1rZU3w1qyYHdjiFm` (a public site uid, not a
  secret; no key exists). All four apps and the web game count there, told apart by `platform`.
- **The Playdate game** has no counts.

A screen is counted when it is shown and is another than the last screen counted, so a
menu, a sheet or a card over a match and back is the same screen.

## Hand on 4.1 (iPhone, iPad, Mac Catalyst and Apple TV)

This follows the web's hand-learning definitions. Keep only the completion
flags and the ordinal, locally on this installation. The first-hit population
is released live human batons on 4.1, including free practice. Exclude Kid,
lessons, openings, inkasts, bots, scripted throws, replays, races and observers.
The four first-hit bins are mutually exclusive. A later first hit sends nothing.

| Kind | Name | When counted |
| --- | --- | --- |
| action | `hand_started` | First eligible baton released. This is the first-hit denominator. |
| action | `hand_lesson_done` | First lesson decision was completing it. |
| action | `hand_lesson_skip` | First lesson decision was skipping it. |
| action | `hand_hit_1` | First legal knockdown on baton 1. |
| action | `hand_hit_3` | First legal knockdown on baton 2 or 3. |
| action | `hand_hit_6` | First legal knockdown on baton 4 to 6. |
| action | `hand_hit_12` | First legal knockdown on baton 7 to 12. |
| action | `hand_let_down` | Missed a timing window outside a lesson or race. This costs no baton. |
| action | `hand_level_changed` | Changed the hand difficulty. |
| action | `hand_game_finished` | First completed 4.1 game as a player, including races. Exclude Kid, practice, observers and replays. |

## iPhone and iPad (`ThrowingWood`)

| Kind | Name | When |
| --- | --- | --- |
| screen | `/home` | Home is shown. |
| screen | `/practice` | Practice is shown. |
| screen | `/solo` | A match against the computer is shown. |
| screen | `/watch` | Watch bots is shown (the web's name). |
| screen | `/online/lobby` | A pitch's screen (connecting or its lobby) is shown. |
| screen | `/online/match` | A match on a pitch is shown, played or watched. |
| screen | `/replay` | A shared match is shown from its kept replay. |
| screen | `/settings` | Settings is shown. |
| action | `match_started_solo` | A match against the computer starts. |
| action | `match_started_online` | A pitch's match starts for a player on it (once a match). |
| action | `practice_started` | PRACTICE opens the practice pitch. |
| action | `watch_started` | Watch bots opens, once however many matches are watched (the web's name). |
| action | `match_finished_solo` | The winner card of a solo match this device played. |
| action | `match_finished_online` | The winner card of a pitch's match this device played in. |
| action | `match_resigned` | RESIGN. |
| action | `scene_day`, `scene_beach`, `scene_night`, `scene_tournament`, `scene_court`, `scene_snow`, `scene_bw`, `scene_neon`, `scene_mars` | The scene a match starts in, a practice opens in, or the practice menu picks (one name per scene id of the engine's catalogue; any other id is not counted). |
| action | `opponent_beginner`, `opponent_club`, `opponent_pro` | The computer's level when a solo match starts (a Kid match counts nothing). |
| action | `pitch_created` | START A PITCH. |
| action | `pitch_joined` | Joining a pitch to play. |
| action | `pitch_watched` | Joining a pitch to watch. |
| action | `share_card_made` | GET THE LINK is answered with a link. |
| action | `reel_shared` | Retired: SHARE on a ready reel, sent until 3.0 removed reels. |
| action | `replay_opened` | Retired: a shared match's link opened, sent up to 3.3.0 build 962; the `/replay` screen counts it (the web's contract has no such action, 2026-12-21). |
| action | `old_data_refused` | A kept match or a shared one from an engine this build does not carry is refused. |
| action | `update_required_shown` | A card that says to update: in place of online play, on launch, or from a pitch. |
| action | `feedback_sent` | Send feedback is answered as sent. |
| action | `pitch_followed` | FOLLOW in a pitch's lobby is answered as followed (never which pitch; the web's name). |
| action | `push_opened` | A Follow a pitch alert is tapped and opens its pitch (never which; the web's name). |
| action | `account_created` | A sign-in's code is answered with `made: true`: the api made the account then (the web's name; signing back in counts nothing). |

## Apple TV (`ThrowingWoodTV`)

| Kind | Name | When |
| --- | --- | --- |
| screen | `/tv/start` | The start screen, its menu or the screensaver behind it. |
| screen | `/tv/lobby` | The lobby of a pitch this TV made, the screensaver's kiosk pitch included. |
| screen | `/tv/match` | A match shown on the TV, its own pitch's or one watched. |
| action | `pitch_hosted` | START A PITCH HERE. |
| action | `match_started_online` | The TV's START, or a kiosk lobby's countdown, once the match on the TV's own pitch has started (`tv_match_started` until 1.11). |
| action | `match_finished_online` | The winner card of a match on the TV's own pitch (`tv_match_finished` until 1.11). |
| action | `play_again` | PLAY AGAIN on the end card (NEXT GAME in 2.1.2, PLAY AGAIN HERE before). |
| action | `computer_added` | ADD COMPUTER in the TV's lobby, once it is added. |
| action | `attract_started` | The start menu fades and the screensaver begins (each time; `KioskEvents`). |
| action | `kiosk_joined` | Someone scans the screensaver's code and the TV takes them to the pitch's lobby (`KioskEvents`). |
| action | `practice_started` | PRACTICE on the TV (docs/TVOS.md "Playing on the TV"). |
| action | `match_started_solo`, `match_finished_solo` | PLAY THE COMPUTER on the TV starts a match, and it ends (or PLAY AGAIN starts the next); no screen is counted while the TV plays. |

## An iPad as the pitch display (`PitchDisplay`, in `ThrowingWood`)

The Apple TV's screens on an iPad (docs/ONLINE.md "An iPad as the pitch display"), sent as
`iPadOS`. Its own screens and match counts, and the TV's other actions under the TV's
names (`pitch_hosted`, `play_again`, `computer_added`, `attract_started`, `kiosk_joined`), with the same meanings on the iPad.

| Kind | Name | When |
| --- | --- | --- |
| action | `display_opened` | PITCH DISPLAY on Play online. |
| screen | `/display/start` | The display's start screen, its menu or the screensaver behind it. |
| screen | `/display/lobby` | The lobby of a pitch this iPad made, the screensaver's kiosk pitch included. |
| screen | `/display/match` | A match shown on the display, its own pitch's or one watched. |
| action | `match_started_online` | The display's START, or a kiosk lobby's countdown, once the match has started (`display_match_started` until 1.11). |
| action | `match_finished_online` | The winner card of a match on the display's own pitch (`display_match_finished` until 1.11). |

## Changing the list

Add a member to `CountedScreen` or `CountedAction`, a row here, and its call site. Keep a
name short, lower case and fixed (`AppCountsTests.onlyTheListsNamesCanGo`). A new kind of
data, or anything that could tell one person from another, is a change to the App Privacy
answers in [DISTRIBUTION.md](DISTRIBUTION.md) and the privacy pages first.

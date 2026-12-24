# The facts behind the App Store text

Jamie owns the copy in [APP-STORE-TEXT.md](APP-STORE-TEXT.md). Keep the
facts here separate from submitted fields.

## App 4.0 candidate

These facts apply to the development build. Confirm availability with the
release account and services before taking screenshots or submitting a build.

| Area | What to verify |
| --- | --- |
| Throw | Practice and new games start on engine 4.1.2. Aim, press THROW, press POWER at the white mark, then RELEASE at the gold mark. The skippable lesson has a guided throw and a live repeat. Joins, watching and resuming bypass it. See [Hand control](../RENDER.md#hand-control-for-4x). |
| Discovery | Kubb comes first. After a first throw, lesson or game, Home shows every game mode, signed in or not. A mode the server has paused is not shown. A shared pitch in a mode asks for an account. |
| Modes | Baseball Kubb has six to nine innings. Speed Kubb has King Race against a bot or a friend and Kubb 99 at Home with seven bots. Races use Standard. Power Kubb carries a Beta label. Moves spend Power earned in that game. Chips cannot buy them. |
| Devices | iPhone, iPad and Mac Catalyst can create and join shared mode games. Apple TV plays locally and watches shared modes. Verify TV kiosk play separately. The 4.0 project retires the dedicated visionOS target. The 3.2 Vision listing stays as released. |
| Language | Automatic follows supported device languages. Players can select English, Swedish, German, Spanish, Danish, French or Dutch. A signed-in selection follows the account. Guest preferences stay local. In-game languages and App Store localizations are separate. |
| Online | Kubb retains 3.3 and 3.2 play with their own controls. Check the shared client versions and available modes on the intended service. Test the signed account, turn reminders and restore paths before review. |

See [rendering and test steps](../RENDER.md), [engine selection](../ENGINES.md)
and [the privacy worksheet](../DISTRIBUTION.md#app-privacy-worksheet).

## 3.2.0 release history

Checked against TestFlight 3.1.0 build 836 (`cbed5c4`, engine 3.1.1), with what 3.2 changes
below; TestFlight 3.2.0 is build 877 (`ea7d6eb`, engine 3.2.0).

**Mac Catalyst** shares accounts, online pitches and Backyard. Internal Mac
TestFlight build 927 confirmed sign-in and reopening a game in progress. The next
build adds Game menu shortcuts, pointer feedback, window restoration, full screen
and optional extended controller input (docs/DISTRIBUTION.md). Check a paired
controller, purchases and provisioned services on a signed build. No Mac version
has been submitted to App Review.

**Since 2026-12-17 main is app 3.2.0 on engine 3.2.0 alone**, and the web carries 3.2 alone
too (kubb-engine docs/CLIENTS.md "3.2.0"). A 3.1 or 2.0 app can no longer play online with
the web or with 3.2. What 3.2 changes for a player: ARC sets the launch angle; the release
is judged EARLY, ON TIME or LATE; the stance steps in by half a metre when a piece blocks;
the pieces have rounded edges; the close drive is 1 m short with the baton level; a drag
on the pitch gives a close look to aim between kubbs; a new player's first bot is Beginner.
3.2.0 is the version going to App Review (Jamie, 2026-12-17: "start preparing the 3.2.0 app
submission. Remove the 3.1.0 draft"); 3.1 never went to the store.

The App Store record (app id 6836326990, bundle `com.throwingwood.app`) carries iOS
(iPhone and iPad), tvOS and visionOS. Description, keywords, promotional text, What's New
and screenshots are set for each platform's version; name, subtitle, category, age rating
and App Privacy are the app's, shared by all three. Only en-US exists. Each version's
support URL is `https://throwingwood.com/support/`, its marketing URL
`https://throwingwood.com/`, its copyright "2026 Jamie Thingelstad". What App Store Connect
holds now, and what changes on submission day, is REVIEW-NOTES.md.

## What 3.2.0 does (3.1.0, with the 3.2 changes above)

**The throw (iPhone and iPad)**
- Tap THROW and the ring drops on its own. Tap in the stripes for power (lower throws
  farther), then tap on the solid mark to let go. No more pulling down on the screen.
- ARC and TILT (SPIN for a kubb) change by sliding on them. Two fingers move the stance.
- Easy swings slower; Hard has the smallest targets.
- Short throws from the advantage line now drive low and hard into a group.

**Home and play**
- The game opens on PLAY in the park. The Backyard card starts a match against a bot in
  one tap.
- Tabs: Pitches and PLAY; signed in, also Locker, Badges and You. The top bar holds your
  chips, Sign in and the Settings gear.
- Bots at Beginner, Club or Pro, as many matches as you like, no account. Kid mode is gone.
- Nine scenes, each its own place, ground, kubb set and sounds: Park, Beach, Camping,
  Tournament, Court, Snow, Black & White, Techno, Mars.
- Toppling the king shakes the pitch and says KING! A finished bot match can be watched
  again from REPLAY on its end card, which also has HOME.

**Playing with people**
- A Quick Pitch needs no account and lasts a day. Send its link: friends join from an
  iPhone, an iPad, an Apple TV or a browser at play.throwingwood.com, and every throw lands
  the same on every screen. Bots can fill either team.
- The pitch lobby: tap an open seat to sit, invite a friend or add a bot, READY, then PLAY.
- Online play needs 3.2 or the web (3.2.0 alone since 2026-12-17); 2.0 and 3.1 cannot join a 3.2 match.

**Accounts (optional)**
- Sign in with an email and a six-digit code. Accounts are for 13 and over; no age is asked.
  **Check:** For the next 3.3 iOS and Mac Catalyst build, confirm which Apple
  sign-in, linking, creation and recovery controls are available to reviewers.
  Verify the review instructions and privacy answers against the installed build.
- A profile: face, name, king, city, badges and a tag like #K7QM3RXT.
- A pitch that lasts: its scene, who can join and an optional PIN are set when it is made,
  and it has a name, generated or typed. Its card shows its games and regulars; PULL UP
  STAKES takes it down; it fades after 90 days without a game.
- Follow a pitch to be told when players arrive. Pitches near me, from a city or the
  device's rough location.
- Typed names (a player's own, a pitch's) are checked before anyone sees them: rules, a
  word list, then Claude Haiku, which is sent the name alone.
- Badges are given at the end of a game; new badges arrive without an app update.
- DELETE ACCOUNT is at the end of Settings.

**Chips and emotes (signed in)**
- The first five matches a day pay chips: 10 for finishing, more for a win (by the
  opponent's level), for kubbs left standing on a king win, and for a run of wins. After
  five, nothing more is paid until midnight in the player's time zone (the Locker's five
  kubbs show how many are left; docs/ONLINE.md "Chips"). A match you resign pays nothing,
  and a win the other side resigned before the fourth turn pays only the 10 (the web's
  backend/api/API.md "Chips (Throwing Wood 3.0)"). Chips are earned, or given: from 3.2
  Throwing Wood can give chips and an emote as a gift (Christmas Day 2026 gives every
  account 1,000), shown once in a card over the home (docs/ONLINE.md "Gifts"). They are
  never bought: there are no in-app purchases.
- Emotes replace HOLLER. Spend chips on emotes in the Shop (in the Locker): Beginner 250,
  Club 1,000, Pro 2,500, flags 250; the eight defaults are free. Star eight favorites.
- Send an emote anytime in a match, even while throwing; each plays with its own sound.
  Guests see emotes but cannot send them. New emotes arrive without an app update.

**Apple TV**
- No tab bar: Pick a pitch is home, with PLAY, WATCH and HOST.
- NEW PITCH starts a Quick Pitch with no sign-in; phones scan the QR code and throw.
- Sign the TV in with a code a phone confirms at play.throwingwood.com/tv; it then hosts
  that account's pitches, and the name at the top opens a read-only profile card.
- On the TV itself: PRACTICE (a link under Enter a code) or the Backyard row's PLAY (you
  against a bot; its level is picked under the scenes), with the Siri Remote or a controller. Click to
  throw, click in the stripes, click on the mark (the swipe-down of 3.0 is gone).
- Emotes from the phones show on the TV; the TV sends none. KING! plays on the TV.
- Left alone, the TV plays a bot against a bot with a code to join.

**Apple Vision Pro**
- A solo game: no accounts, no online play.
- Pinch the wood and pull back, open to swing, pinch on the mark; THROW on the board three
  times for anyone who cannot pull. No throw choice: the headset has no screen to pick
  Easy, Standard or Hard, so it always throws Standard (it would honour a kept choice,
  `ThrowChoice`, but nothing on it sets one).
- Bots at Beginner, Club or Pro; Kid mode is gone. No KING! moment.

## Checked against the code

| Claim | Where it is true |
| --- | --- |
| The timed throw: tap THROW, tap in the stripes, tap on the mark; ARC and TILT slide | `TimedThrow`, `ThrowHud`; docs/RENDER.md "The meter" (since 3.1 a drag down no longer throws) |
| Tabs: Pitches and PLAY, and signed in Locker, Badges and You; the Backyard on PLAY | `HomeShell.swift` (PRs 290 to 302) |
| Chips earned, never bought; emotes from the Shop, eight favorites, sent anytime with sound; HOLLER gone | `ChipsPart.swift`, `Locker.swift`, `Emotes.swift` (PRs 281 to 287) |
| Chips and emotes given as gifts, shown once over the home | `GiftCard.swift`, KubbPitch `Gifts.swift`; the web's backend/api/API.md "Gifts (Throwing Wood 3.2)" |
| KING! when the king falls; REPLAY on a bot match's end card | `PitchSession.kingMoments`, `KingMomentTests` (PRs 313, 314); PR 309 |
| Bots at Beginner, Club or Pro, no account needed; Kid mode gone | the engine's level row; CLAUDE.md "Computer players"; `PitchSession.isKidMatch` |
| Quick Pitch, on iPhone, iPad, Apple TV and the web | docs/ONLINE.md; docs/TVOS.md (PR 243) |
| Accounts by email: profile, city, king, badges; DELETE ACCOUNT | `Account.swift`; the web's backend/api/API.md "Accounts" |
| Make a lasting pitch: scene, who can join, PIN, name | `PitchMade`, the record (PR 237); docs/ONLINE.md |
| Your pitches, a pitch's card, regulars, games; pull up stakes | `YourPitches.swift` (PR 238) |
| Typed names, checked | `TypedNameField` (PR 242); `/versions.json` `social.typedNames` on since web 1.80.0 |
| Tags with COPY, Find by tag | `TagLine`, `TagSheet` (PRs 240, 241, 247) |
| Badges from the server; Win streak | `BadgeBoard` (PR 239); engine 2.1.2 |
| Pick a pitch, pitches near me, Follow a pitch | `PickAPitch`, `BoardView`, `PushAlerts` |
| New home, Play a bot scene first, iPad two columns | PRs 232, 233 |
| TV: signs in by a code confirmed on play.throwingwood.com/tv in a phone's browser | `TVSignIn` (PR 244); the web's /tv/ (web PR 389) |
| TV: completed solo matches earn chips and badges for the signed-in player. The profile draws new badge icons from the site. | docs/TVOS.md "Playing on the TV" |
| TV: practice and solo with the Siri Remote or a controller; click to THROW | docs/TVOS.md "Playing on the TV" (the swipe-down pull of 3.0 is gone) |
| TV: the profile card from the signed-in name; others' emotes shown, none sent | PR 312; docs/TVOS.md |
| TV: attract match with a code to join | `KioskTune`, docs/TVOS.md "Attract mode" |
| TV: replay of a throw that fells two kubbs or the king | `ShotReplay.notable`, docs/TVOS.md |
| Vision: pinch and pull, open, pinch on the mark; THROW on three presses | docs/VISIONOS.md "Throwing" (`SpatialPull`, `TimedHud`) |
| Nine scenes and their names | `SceneLook.catalogue`; engine `core/scenes.lua` |
| Online with the web | the web carries engine 3.2 alone (`/versions.json` `onlinePlay` names 3.2.0 on iPhone and Apple TV since 2026-12-17) |
| No ads, no tracking | no ad or tracking code; anonymous counts that are not tracking (docs/ANALYTICS.md) |

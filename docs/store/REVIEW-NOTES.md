# Review notes for 3.1.0

The words for App Review's notes (App Store Connect, App Review Information, at most 4,000
characters each), one each for the iPhone and iPad, the Apple TV and the Apple Vision Pro
apps' 3.1.0 versions. The iPhone and iPad notes below are in App Store Connect on the iOS
3.1.0 version (2026-12-15); the Apple TV's and Vision Pro's go in with their versions.
Submitting 3.1.0 for App Review is Jamie's step.

3.1.0 is the first App Store version with accounts (2.1 and 3.0 never went to the store):
an optional account by email, a profile, badges, lasting pitches with their names typed
and checked, Quick Pitches, tags, chips and emotes, and on the Apple TV a sign-in by a code
a phone confirms. LISTING.md says what it adds and where each claim is true.

**Sign-in required: no** on every platform, with the notes saying how to make an account
(recommended). An account is optional, everything but a lasting pitch, a typed name, chips
and sending emotes works without one, and anyone can make an account with their own email:
the code arrives in seconds. A demo account would need a sign-in that skips the emailed
code, which the api does not have, and a standing code to the live service is a weaker door
than the one players use. If App Review asks for a demo account anyway, the answer is a
separate change for Jamie's word. **Contact information**: the iOS record's, unchanged;
the tvOS and visionOS records hold the same. **Attachment**: none.

## On submission day (Jamie, 2026-12-15: "Publish at submission")

App Privacy and the age rating are the app's, shared by all three platforms, and App Store
Connect publishes an App Privacy answer the moment its last step is done. While 2.0.0 is in
the store its label must describe 2.0.0 (App Store Connect's own words: "make sure your
responses reflect the data collected only from that app version"), so these change on the
day 3.1.0 is submitted, not before.

1. **App Privacy, data types.** Email Address, Coarse Location, Other User Content and
   Crash Data are already ticked in the list (2026-12-15) but not set up, so the store's
   label still shows 2.0.0's six. Set each up and publish (docs/DISTRIBUTION.md "From
   2.1" and "From 3.0"; the iPhone's PrivacyInfo.xcprivacy in build 836 says the same):

   | Type | Purposes | Linked | Tracking |
   | --- | --- | --- | --- |
   | Email Address | App Functionality; Developer's Advertising or Marketing (the newsletter box) | yes | no |
   | Coarse Location | App Functionality | yes | no |
   | Other User Content (typed names) | App Functionality | yes | no |
   | Crash Data | App Functionality | no | no |

   The other six stay as published. Chips and emotes add no type: chips are earned, never
   bought, so a purchase in the Shop is Gameplay Content, not Purchases. The time zone
   chips keep (docs/DISTRIBUTION.md "The time zone") adds nothing either: it is coarser
   than the optional city, which Coarse Location covers.
2. **App Privacy, Apple TV Privacy Policy.** The text there is the 2026-12-02 page ("There
   are no accounts", "you never type one", highlight reels). Replace it with the current
   https://throwingwood.com/privacy/ as plain text.
3. **Age rating** (App Information): typed names are text one player writes that others
   see, so **User-generated content: yes** (names only: no chat, no messages, no
   pictures). Every typed name passes a word list and Claude Haiku before anyone sees it.
   **Messaging and chat: no**: emotes are a fixed set of pictures, as HOLLER's phrases
   were. **Contests: none**: a win pays more chips, but chips are an in-game balance with
   no money value and no prize; Jamie's call if Apple's wording reads otherwise. Signing
   in asks no age (there is no age box). Whether the rating moves from 4+ follows from
   Apple's answers.
4. **The versions.** iOS 3.1.0 is ready but for screenshots (still 2.0.0's). Enter the
   tvOS words from LISTING.md (its 3.1.0 version holds 2.0.0's), make the visionOS 3.1.0
   version, attach build 836 to both, and add these notes. The release option App Store
   Connect carried over is "Automatically release this version".

## iPhone and iPad: review notes (in App Store Connect)

> Kubb: Throwing Wood is a free hobby game made by one person. It is the lawn game kubb:
> throw six batons to knock down the other side's kubbs, then the king.
>
> An account is optional. PRACTICE and PLAY against a bot (the Backyard, on the PLAY tab)
> work offline with no account. To see the account features, tap Sign in in the top bar
> and use any email address you can read: a six-digit code arrives in a few seconds.
> Accounts are for 13 and over. DELETE ACCOUNT, at the end of Settings (the gear in the
> top bar), deletes it.
>
> How to throw: tap THROW and the ring swings back on its own. Tap again in the stripes
> for power, and again on the solid mark to let go. Slide on ARC or TILT to change them.
> Two fingers move where you stand.
>
> Online play without an account: on the Pitches tab, tap NEW PITCH. It is a Quick Pitch;
> share its link. To play the other side yourself, open the link in a web browser
> (https://play.throwingwood.com) or on a second device, or add bots to either team, so
> one device is enough for a whole match.
>
> Signed in, NEW PITCH makes a pitch that lasts: a scene, who can join, an optional PIN,
> and a name, which you may type. A pitch's card shows its games and regulars, and PULL UP
> STAKES takes it down. FOLLOW a pitch to be told when players arrive (the app asks for
> notifications on the first FOLLOW, never at launch). Badges are given at the end of a
> game. Every player, pitch and game has a tag like #K7QM3RXT: COPY copies it and Find by
> tag looks one up.
>
> Chips and emotes: a signed-in player's matches earn chips, an in-game balance that is
> only ever earned. There are no in-app purchases and chips cannot be bought. Chips buy
> emotes in the Shop (in the Locker tab), and an emote is a fixed animated picture with a
> sound, sent from the emote button in a match.
>
> Player content: the only text a player writes that others see is a name, their own or a
> pitch's, and only when signed in. Each typed name is checked before it is kept: fixed
> rules (no links, emails or handles), a word list, then Claude, an AI from Anthropic,
> which is sent the name alone. A name that fails is refused, with names close to it
> offered. Guests and Quick Pitches have names made from the game's own words. Messages
> between players are emotes only, a fixed set of pictures. Send feedback goes privately
> to the developer.
>
> Location: asked only when you tap USE MY LOCATION, for pitches near you; reduced
> accuracy, and rounded before it leaves the phone.
>
> This record also carries the Apple TV and Apple Vision Pro apps, each with notes of its
> own.
>
> Help: https://throwingwood.com/support/  Privacy: https://throwingwood.com/privacy/

## Apple TV: review notes

> Kubb: Throwing Wood on Apple TV is the room's screen for kubb, the lawn game. It shows a
> shared match while the players throw on their own phones, and it plays on its own with
> the Siri Remote or a game controller.
>
> No sign-in is needed. Signing the TV in is optional: see the end.
>
> Playing on the TV alone: choose PRACTICE or PLAY A BOT. Click to THROW and the ring
> swings back on its own; click in the stripes for power, and click on the solid mark to
> let go. With a game controller, A or the right trigger is the click.
>
> With your phone and the TV (Safari on the phone is enough):
> 1. On the TV, choose NEW PITCH and a scene. It is a Quick Pitch: the TV shows a QR code
>    and its address.
> 2. Scan it with an iPhone's Camera. The game opens on the same pitch.
> 3. On the phone, join Team A. Press START on the TV; a bot plays Team B.
> 4. Throw from the phone. Each throw plays on the TV.
>
> Signing the TV in: in Settings choose SIGN IN THIS TV. The TV shows a QR code, the
> address play.throwingwood.com/tv and a code. Scan the QR code with a phone, or open that
> address in any browser, sign in there (any email address you can read; a six-digit code
> arrives in seconds), then confirm the TV's code on that page. The TV then lists that
> account's pitches to HOST, and the name at the top opens a read-only profile card. The code is confirmed on that web page, not in the iPhone app.
> SIGN OUT in Settings signs the TV out.
>
> Left alone, the TV plays a bot against a bot with a small QR code to join; any press
> brings the menu back.
>
> Names on the TV are made from the game's own words, or are names signed-in players
> typed, each checked before it is kept. Emotes the phones send (a fixed set of pictures)
> show on the TV; the TV sends none.
>
> Help: https://throwingwood.com/support/  Privacy: https://throwingwood.com/privacy/

## Apple Vision Pro: review notes

The 2.0.0 notes, with two changes: "an opponent (Kid, Beginner, Club or Pro)" becomes "a
bot (Beginner, Club or Pro)" and "Play the computer" becomes the button's word in 3.0.0,
"Play a bot". No account and no online play on Vision Pro: sign-in required no.

## TestFlight: What to Test on build 463 (1.8.0), kept for its voice

Set on 2026-12-02 on the three builds 463 (iOS, tvOS, visionOS; 1.8.0 on engine 1.12, from
`195bed7`), in the voice of earlier builds' notes. No build was added to a group or sent to
Beta App Review: that stays the owner's.

### iPhone and iPad (1,069 characters)

> New in this build (1.8.0, build 463), on Kubb Engine 1.12:
>
> - Joining a match under way: open a pitch's link while its match is being played, as a
>   player or to watch, and the match shows within a few seconds, never an empty pitch.
> - The computer's first throw is tidier: its throw to go is thrown with the hand it is
>   using, so far fewer of its opening batons spin flat like a helicopter. Kubbs thrown in
>   are aimed with newly measured tables.
> - With an Apple TV on this build: the TV can host a pitch for phones, put computer
>   players on either team, and, left alone, plays a kubb screensaver with a Play now code
>   to scan.
>
> Good to know: this build plays online with throwingwood.com and other 1.8.0 builds only.
> A match saved by an earlier build is not continued.
>
> Please try: join a friend's pitch after its match has started, and watch an open game
> from its middle. Play the computer at Beginner and watch its throw to go. With an Apple
> TV, scan its Play now code, pick a team and throw from the phone. Tell us anything that
> feels wrong with Send Feedback in the menu.

### Apple TV (1,131 characters)

> New in this build (1.8.0, build 463):
>
> - Computer players: in the lobby, Add computer puts computer players on either team, at
>   Beginner, Club or Pro, all with the remote.
> - A kubb screensaver: leave the start screen alone and after 20 seconds the menu fades
>   to a match of the computer against the computer, scene after scene, with a Play now
>   card and its code in the lower left. Scan the code with a phone, pick a team, and the
>   match starts by itself 20 seconds later with the computer on the empty side.
> - Stay on as a kiosk, on the start screen and on by default, keeps the TV awake while
>   the screensaver plays.
> - Watching a match already under way shows it within a few seconds.
> - The computer's throw to go is tidier, on Kubb Engine 1.12.
>
> Please try: put the remote down and watch the screensaver for a few scenes. Scan its
> Play now code with a phone, once with the app and once with Safari alone, and let the
> match start by itself. Start a pitch from the menu and add a computer player to each
> team. Can you read the code and the names from the couch? Tell us anything that feels
> wrong with Send Feedback in the phone's menu.

### Apple Vision Pro (757 characters)

> New in this build (1.8.0, build 463):
>
> - Home shows the scenes: pick one of the nine from the grid, then Play the computer,
>   Practice or Inspect a set. Resume match names the scene.
> - On the board: Home leaves the pitch and keeps the match, and Move board here brings
>   the board in front of you. The board now stands beside the pitch, clear of the kubbs
>   you raise.
> - More on the board has New match in a match and Change scene in practice.
> - The computer's throw to go is tidier, on Kubb Engine 1.12.
>
> Please try: pick a different scene from the grid for each match. Mid-match, look away
> and press Move board here, then press Home and Resume match. In practice, use Change
> scene. Watch the computer's first throw of a match. Tell us anything that feels wrong.

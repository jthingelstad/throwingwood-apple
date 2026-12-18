# App Review for 3.2.0

How 3.2.0 goes to App Review: the answers App Store Connect asks for beside the words, and
what changes on submission day. The notes themselves, like every word the store shows, are
Jamie's, in [APP-STORE-TEXT.md](APP-STORE-TEXT.md). Submitting 3.2.0 for App Review is
Jamie's step.

3.2.0 is the first App Store version with accounts (2.1, 3.0 and 3.1 never went to the store):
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

**Submitted 2026-12-18 at 1:21 PM Central** on all three platforms (iOS, tvOS, visionOS 3.2.0,
build 908), at Jamie's word ("Please complete and submit for app review the 3.2 releases"),
each Waiting for Review. Before it, the same afternoon: the four data types below set up and
published in App Privacy (now ten), the Apple TV privacy text replaced with the live
/privacy/ page, User-generated content set to yes (the rating stays 4+), and the drafts made
Jamie's with five fixes (APP-STORE-TEXT.md). Each version releases automatically once
approved.

## On submission day (Jamie, 2026-12-15: "Publish at submission")

App Privacy and the age rating are the app's, shared by all three platforms, and App Store
Connect publishes an App Privacy answer the moment its last step is done. While 2.0.0 is in
the store its label must describe 2.0.0 (App Store Connect's own words: "make sure your
responses reflect the data collected only from that app version"), so these change on the
day 3.2.0 is submitted, not before.

1. **App Privacy, data types.** Email Address, Coarse Location, Other User Content and
   Crash Data are already ticked in the list (2026-12-15) but not set up, so the store's
   label still shows 2.0.0's six. Set each up and publish (docs/DISTRIBUTION.md "From
   2.1" and "From 3.0"; the iPhone's PrivacyInfo.xcprivacy in build 836 says the same; check it again in 877):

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
4. **The words.** Every field in APP-STORE-TEXT.md marked Jamie's goes into its version
   as it is: the iOS, tvOS and visionOS 3.2.0 versions hold the drafts today (2026-12-17;
   the iOS and tvOS ones were the 3.1.0 drafts, renumbered), with build 877 attached to
   each (attached 2026-12-17). The iPhone and iPad screenshots are 3.2.0's, uploaded
   2026-12-17, and the Apple TV's and Vision Pro's the same evening. The release option App Store Connect
   carried over is "Automatically release this version".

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

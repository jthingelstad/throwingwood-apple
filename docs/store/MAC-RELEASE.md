# The Mac's first App Store release, with 4.0

3.3 goes to the App Store for iPhone, iPad and Apple TV only. The Mac's first store
version is 4.0 (Jamie, 2026-12-23). This is what it needs, checked that day against
Apple's own pages, the code at `919da48c`, the signed Mac build 1028 (3.3.0) and App Store
Connect, read only. The words are in [APP-STORE-TEXT.md](APP-STORE-TEXT.md#mac-400), all
agent's drafts. The app was not run for this: anything marked "on hardware" is unproven.

## In order

1. [ ] Make the code changes below. The first one blocks the release.
2. [ ] Jamie: the privacy page and App Privacy answers.
3. [ ] Upload a Mac build that Apple will accept for the store, from the release commit.
4. [ ] Try that build on hardware, installed from TestFlight.
5. [ ] Take the screenshots, once 4.0's screens stop changing.
6. [ ] Jamie: approve the words, the version number and the pictures, then enter them.
7. [ ] Jamie: submit. The version is set to release by hand.
8. [ ] Release the Mac before `versions.json` asks for 4.0 (see "The update card").

## Apple's rules

| Topic | Verdict |
| --- | --- |
| Sandbox and entitlements | **Fine.** The sandbox, outgoing network, location and user-selected files are on, and nothing wider. The Release archive has the hardened runtime. |
| Upload | **Needs a change**, `scripts/testflight.sh`. Every Mac build so far is internal only, and Apple does not let such a build go to outside testers or customers. |
| Rules for Mac apps (guideline 2.4.5) | **Fine.** One self-contained bundle, no launch at login, no updater, no downloaded code. |
| Category | **Fine.** `public.app-category.games` in the app; Games, Sports and Family in App Store Connect. |
| Minimum system | **Fine.** macOS 26.0, for Apple silicon and Intel. |
| Export compliance | **Fine.** Only the system's own encryption, already declared in `Config/Info.plist`. |
| Privacy manifest | **Fine.** `ThrowingWood/PrivacyInfo.xcprivacy` is in the Mac app. |
| Privacy answers and policy | **Jamie's**, below. |
| Privacy policy inside the app (5.1.1) | **Needs a change.** Apple asks for a link in the app as well as in App Store Connect. The app has none, on any device; review has passed the iPhone without it. |
| Account deletion (5.1.1) | **Fine.** DELETE ACCOUNT ends Settings. Try it on hardware. |
| Sign in with Apple | **Fine in the code**, and the release script checks the signature. Try it on hardware: no Mac build in the store path has proved it. |
| Player content (1.2) | **A risk to know.** Typed names are filtered and there is a contact, but no way to report or block a player was found. Review passed this on the iPhone. |
| App icon | **Fine.** Apple's processing took it. The largest size in the `.icns` is 256 pixels, so check that it is sharp in Finder and the Dock. |
| Copyright and app name | **Needs a change**, `Config/Info.plist`: there is no copyright line, and the menu bar's name is "ThrowingWood". |
| Windows | **Fine in the code.** One window, 1040 by 660 points at least, full screen, its place remembered. On hardware: close it, reopen it from the Dock, and try a small display. |
| Menus | **Fine.** Settings is Command-comma and unusable commands are dimmed. Two small points: Command-P pauses where people expect Print, and the Help menu has no help behind it unless the system fills it, which was not checked. |

## Changes the code needs

Lines are at `919da48c`.

1. **Blocks the release:** `scripts/testflight.sh:64` refuses `--mac --external`, and `:185`
   stops a Mac build that is not internal only. Allow it, leave out
   `testFlightInternalTestingOnly`, and check the exported app has production push, Sign in
   with Apple and no `get-task-allow`.
2. `Config/Info.plist`: add `NSHumanReadableCopyright`; set `CFBundleName` to
   "Throwing Wood"; for the Mac set `LSSupportsGameMode`, since
   `ThrowingWood/MacControls.swift:158` tells players to try Game Mode. Changing
   `PRODUCT_NAME` would also fix the name in Finder, but the scripts depend on it.
3. `ThrowingWood/Settings.swift`, near the account rows: a link to the privacy policy.
4. Words that call a Mac an iPhone or iPad: `ThrowingWood/PushAlerts.swift:222`,
   `ThrowingWoodKit/Sources/KubbPitch/PitchPlaces.swift:85` and `:124`, and
   `PitchDisplay/DisplayViews.swift:38`. The last is the pitch display, which
   `ThrowingWood/GameModel.swift:1211` offers on a Mac: keep it with a Mac's words, or hide it.
5. `ThrowingWood/Settings.swift:568`: hide the Haptics switch on a Mac.
6. For the pictures: let a Debug Mac build open the `MATCH_REVIEW` fixtures, which compile
   only for a simulator now.
7. Small: `ThrowingWood/PushAlerts.swift` looks for the iPhone's provisioning file name, so
   a development-signed Mac build registers for production push. Store builds are right.
8. Small: point the Help menu at the support page (`ThrowingWood/MacCommands.swift`).

### The update card

The Mac reads the iPhone's entry in the site's `versions.json`. If that entry asks for 4.0
before the Mac's 4.0 is in the store, Macs are told to update to something that is not
there. Release the Mac first, or give it an entry of its own on the web first.

## App Store Connect

Read on 2026-12-23. The app has a macOS version already: **3.2.0, Prepare for Submission**,
English (U.S.) only. The category, age rating, free price and App Privacy belong to the app
and cover the Mac.

| Field | Now | For 4.0 |
| --- | --- | --- |
| Version | 3.2.0 | 4.0.0 |
| Description | empty | the draft |
| Promotional text, keywords | the iPhone's 3.2 | the drafts |
| What's New | empty | not offered for a first version |
| Review notes | the iPhone's 3.2, with its touch steps | the draft |
| Screenshots | none | 1 to 10 |
| Build | none | the new upload; 962 and 1028 cannot be used |
| Support and marketing links, copyright, review contact | set | keep |

## Only Jamie can do

- [ ] Rewrite or approve each draft, and approve changing the version to 4.0.0.
- [ ] Update the privacy page before review, and check the App Privacy answers against 4.0
      ([worksheet](../DISTRIBUTION.md#40-privacy-check)). The questions:
  - The page names every platform except the Mac. Add it, including where the page speaks of
    making an account, notifications, the Keychain and location "on an iPhone or iPad"?
  - Do the crash and error report answers cover reports from a Mac?
  - Does the page cover the language a signed-in player chooses?
  - Does it cover results, badges and turn alerts in Baseball, Speed and Power Kubb?
  - Does it cover Sign in with Apple: the relay address, the Apple user ID, disconnecting
    and deleting?
  - Does it say that a typed name goes to Anthropic's Claude to be checked, and is that
    clear in the app before the name is sent (guideline 5.1.2)?
  - Does Vision Pro stay on the page, now that it stops at 3.2?
- [ ] Check that the age rating still fits, with the new games.
- [ ] In Pricing and Availability, see whether the iPhone and iPad app is offered on Apple
      silicon Macs today. If it is, the Mac app replaces it and those players are moved over:
      try that upgrade.
- [ ] Decide whether outside testers get the Mac beta. That needs Beta App Review.
- [ ] Turn the 4.0 games on for everyone, or give the reviewer a way in, before review.
- [ ] Choose the screenshots.
- [ ] Submit, and later release.

## On hardware, with the TestFlight build

- [ ] Sign in with email and with Apple; quit and reopen; sign out; delete a test account.
- [ ] A pitch link opens the app. A followed pitch's alert arrives and opens it.
- [ ] USE MY LOCATION asks once, and refusing it reads well.
- [ ] Save a score sheet.
- [ ] A paired controller: first lesson, a match, each other game, and back to Home.
- [ ] A match against a phone and against a browser; an older app's Kubb pitch.
- [ ] Each language; full screen and back; a second display; the smallest window.
- [ ] The icon and the name in Finder, the Dock, the menu bar and About.

## Screenshots

Apple requires 1 to 10 for a Mac app, all 16:10, in one of these sizes: 1280 × 800,
1440 × 900, 2560 × 1600 or **2880 × 1800** (use this one). PNG or JPEG, with no
transparency. A preview film is optional.

Worth showing, gameplay only (Jamie, 2026-11-22: "show gameplay"), best first:

1. The Park, the hand at POWER, with the marks in view.
2. A double falling.
3. Baseball Kubb in its ballpark.
4. King Race in Speed Kubb.
5. The Beach.
6. Kubb 99, with the seven bots.
7. Mars.
8. Power Kubb, if its beta label stays in the picture.
9. Camping.
10. An online match with friends, with invented names.

**How to make them.** `tools/store-snapshots.sh` and `tools/solo-snapshots.py` drive a
simulator, so they cannot do it. The Mac smoke check can: `ThrowingWood/MacSmoke.swift`
already draws its own window to a file, with no desktop around it. It needs three things: a
window with 1440 × 900 points of content, `format.scale = 2` (1 now), and the fixtures of
change 6. Then `tools/flatten-png.swift` removes the transparency, and
`tools/asc-upload-media.py shots APP_DESKTOP <files>` uploads them, on Jamie's word. The
run opens windows, so do it when nobody is using that Mac.

## Apple's pages

- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
- [App Sandbox](https://developer.apple.com/documentation/security/app-sandbox)
- [Game Mode](https://developer.apple.com/documentation/bundleresources/information-property-list/lssupportsgamemode)
- [Export compliance](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/)

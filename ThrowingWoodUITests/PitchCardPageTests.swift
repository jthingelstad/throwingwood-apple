import XCTest
// ci-screens: YourPitches YourPitchesPage

/// The pitch card, who played here and another player's page as pages (3.0 polish, the
/// PitchCard and Player boards), from invented pitches and players: nothing is asked of
/// any service (every one points at port 1). `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the
/// xcodebuild line also saves the pictures.
@MainActor final class PitchCardPageTests: XCTestCase {
  private func launch(_ env: [String: String], signedIn: Bool = true) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["HOME_MODE"] = "kubb" // whatever an earlier test left on this simulator
    app.launchEnvironment["SOCIAL"] = "accounts,pitches"
    if signedIn { app.launchEnvironment["REVIEW_ACCOUNT"] = "Brave Birch" }
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    for (k, v) in env { app.launchEnvironment[k] = v }
    app.launch()
    return app
  }

  private func save(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
    let file = "\(dir)/\(device.replacingOccurrences(of: " ", with: "-"))-\(name).png"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: file))
  }

  private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  func testTheirCardFollowsAndOpensWhoPlayed() {
    let app = launch(["PITCH_CARD_REVIEW": "theirs"])
    XCTAssertTrue(any(app, "pitch-card-games").appears(within: 15), "the card is pushed")
    XCTAssertTrue(any(app, "pitch-card-maker").exists, "Made by shows on someone else's pitch")
    XCTAssertFalse(app.buttons["pitch-card-stakes"].exists, "no owner's band")
    save("card-theirs")
    let follow = app.buttons["pitch-card-follow"]
    XCTAssertTrue(follow.exists, "FOLLOW or UNFOLLOW for a signed-in player")
    app.swipeUp()
    save("card-theirs-foot")
    let all = app.buttons["pitch-card-players-all"]
    XCTAssertTrue(all.appears(within: 5), "SEE ALL past four players")
    all.tap()
    XCTAssertTrue(any(app, "pitch-players").appears(within: 5), "who played here is pushed")
    save("played-here")
    app.navigationBars.buttons.firstMatch.tap()
    XCTAssertTrue(any(app, "pitch-card-games").appears(within: 5), "back to the card")
  }

  /// A pitch with a PIN that has not let this player in: the card says to play there first.
  func testAPinPitchSaysToPlayFirst() {
    let app = launch(["PITCH_CARD_REVIEW": "pin"])
    XCTAssertTrue(any(app, "pitch-card-games").appears(within: 15))
    app.swipeUp()
    XCTAssertTrue(app.staticTexts["This pitch has a PIN. Play here first, then follow it."].appears(within: 5))
    XCTAssertTrue(app.staticTexts["This pitch has a PIN. Play here to see who else does."].exists)
    XCTAssertFalse(app.buttons["pitch-card-follow"].exists)
    save("card-pin")
  }

  func testAGuestSeesNoFollow() {
    let app = launch(["PITCH_CARD_REVIEW": "theirs"], signedIn: false)
    XCTAssertTrue(any(app, "pitch-card-games").appears(within: 15))
    XCTAssertFalse(app.buttons["pitch-card-follow"].exists)
    save("card-guest")
  }

  func testTheOwnersCardAsksBeforePullingUpStakes() {
    let app = launch(["PITCH_CARD_REVIEW": "mine"])
    XCTAssertTrue(any(app, "pitch-card-games").appears(within: 15))
    save("card-mine")
    app.swipeUp()
    let stakes = app.buttons["pitch-card-stakes"]
    XCTAssertTrue(stakes.appears(within: 5), "the owner's band")
    save("card-mine-band")
    stakes.tap()
    XCTAssertTrue(app.buttons["stakes-no"].appears(within: 5), "asks first")
    save("card-stakes")
    app.buttons["stakes-no"].tap()
    XCTAssertTrue(stakes.appears(within: 5), "CANCEL leaves the pitch as it was")
  }

  func testAFadedPitchOffersOpenAgain() {
    let app = launch(["PITCH_CARD_REVIEW": "faded"])
    XCTAssertTrue(any(app, "pitch-card-faded").appears(within: 15))
    XCTAssertTrue(app.buttons["pitch-card-reopen"].exists, "OPEN AGAIN for its maker")
    save("card-faded")
  }

  func testAPlayersPage() {
    let app = launch(["PLAYER_PAGE_REVIEW": "regular"])
    XCTAssertTrue(any(app, "player-page-top-name").appears(within: 15), "the page is pushed")
    XCTAssertTrue(any(app, "player-page-top-with-you").exists)
    XCTAssertTrue(app.buttons["player-page-pitch"].firstMatch.exists, "a pitch row opens its card")
    save("player")
    app.buttons["player-page-pitch"].firstMatch.tap()
    XCTAssertTrue(any(app, "pitch-card").appears(within: 5) || any(app, "pitch-card-said").exists)
  }

  func testANewPlayersEmptyParts() {
    let app = launch(["PLAYER_PAGE_REVIEW": "new"])
    XCTAssertTrue(any(app, "player-page-top-name").appears(within: 15))
    XCTAssertTrue(any(app, "player-page-no-pitches").exists, "one line, no empty rows")
    save("player-new")
  }
}

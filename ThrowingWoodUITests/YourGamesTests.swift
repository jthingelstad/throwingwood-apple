import XCTest
// ci-screens: YourGames YourGamesCard

/// Your games (3.0 polish, the Games board) from invented games and people: the log, one
/// game, no games yet and a guest's today. Nothing is asked of any service (every one
/// points at port 1). `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the xcodebuild line also
/// saves the pictures.
@MainActor final class YourGamesTests: XCTestCase {
  private func launch(_ mode: String, signedIn: Bool = true) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["HOME_MODE"] = "kubb" // whatever an earlier test left on this simulator
    app.launchEnvironment["SOCIAL"] = "accounts,pitches"
    app.launchEnvironment["MATCH_REVIEW"] = "home"
    app.launchEnvironment["GAMES_REVIEW"] = mode
    if signedIn { app.launchEnvironment["REVIEW_ACCOUNT"] = "Brave Birch" }
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launch()
    let games = app.buttons["home-games"]
    for _ in 0..<6 where !games.appears(within: 3) || !games.isHittable { app.swipeUp() }
    // At the foot of a page scrolled to its end XCTest can call it not hittable with nothing
    // over it (3.2's home): tap its middle, and the page opening below is the check.
    if games.isHittable { games.tap() } else { games.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
    XCTAssertTrue(any(app, "games-page").appears(within: 5), "YOUR GAMES opens the page")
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

  func testTheLogAndOneGame() {
    let app = launch("log")
    let rows = app.buttons.matching(identifier: "games-row")
    XCTAssertTrue(rows.firstMatch.appears(within: 5), "the log shows its games")
    XCTAssertTrue(
      app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Won with Kai Halvorsen · vs Jo Berg, Noor Haddad'"))
        .count > 0, "a row says who was with you and who you played")
    XCTAssertTrue(any(app, "games-more").exists, "SHOW 20 MORE while there are more")
    save("games-log")
    rows.firstMatch.tap()
    XCTAssertTrue(any(app, "games-one").appears(within: 5), "a row opens its game")
    XCTAssertTrue(app.staticTexts["games-result"].appears(within: 5))
    XCTAssertEqual(app.staticTexts["games-result"].label, "You won")
    XCTAssertTrue(any(app, "games-follow").exists, "FOLLOW for a pitch you do not follow")
    XCTAssertTrue(any(app, "games-replay").exists)
    XCTAssertTrue(any(app, "games-share").exists)
    XCTAssertTrue(any(app, "games-again").exists, "PLAY HERE AGAIN for a pitch that lasts")
    XCTAssertEqual(app.buttons.matching(identifier: "games-person-B").count, 2, "both of the other team open their pages")
    save("games-one")
  }

  /// A game watched (web 3.2.26): "Watched · A vs B" with no win or loss, and on its game the
  /// side that won, never "You won", though the invented game has the reviewer on side A.
  func testAWatchedGame() {
    let app = launch("log")
    let row = app.buttons.matching(identifier: "games-row")
      .matching(NSPredicate(format: "label CONTAINS 'Watched · Ana Moreau vs Lukas Brandt'")).firstMatch
    for _ in 0..<6 where !row.appears(within: 3) || !row.isHittable { app.swipeUp() }
    XCTAssertTrue(row.exists, "a game watched says who played, and no win or loss")
    XCTAssertFalse(row.label.contains("Won") || row.label.contains("Lost"))
    row.tap()
    XCTAssertTrue(app.staticTexts["games-result"].appears(within: 5))
    XCTAssertEqual(app.staticTexts["games-result"].label, "Team A won")
    save("games-watched")
  }

  func testGameLookupErrors() {
    for mode in ["gone", "offline"] {
      let app = launch(mode)
      app.buttons.matching(identifier: "games-row").firstMatch.tap()
      let status = app.staticTexts["games-status"]
      XCTAssertTrue(status.appears(within: 5))
      XCTAssertEqual(app.buttons["games-retry"].exists, mode == "offline")
      if mode == "gone" { XCTAssertEqual(status.label, "That game is not kept any more.") }
      app.terminate()
    }
  }

  func testNoGamesYet() {
    let app = launch("empty")
    XCTAssertTrue(any(app, "games-empty").appears(within: 5), "one line")
    XCTAssertTrue(any(app, "games-backyard-play").exists, "and the Backyard row with PLAY")
    save("games-empty")
  }

  func testAGuestsToday() {
    let app = launch("guest", signedIn: false)
    XCTAssertEqual(app.buttons.matching(identifier: "games-row").count, 2, "today's two pitch games open their replays")
    XCTAssertTrue(app.staticTexts["Backyard"].exists, "and the Backyard game kept on this device")
    XCTAssertTrue(any(app, "games-guest").exists, "the wood strip says signing in keeps them")
    XCTAssertTrue(app.staticTexts["Today's three come with you."].exists)
    XCTAssertTrue(any(app, "games-signin").exists)
    save("games-guest")
  }
}

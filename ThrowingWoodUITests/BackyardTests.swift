import XCTest
// ci-screens: Backyard BackyardLobby

/// The Backyard lobby (3.0 polish, the Backyard board): you and a bot, then 2 v 2 with
/// bots, ADD A BOT, LEVEL, your throw for this game, OPTIONS and PLAY. Nothing is asked of
/// any service (every one points at port 1). `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the
/// xcodebuild line also saves the pictures.
@MainActor final class BackyardTests: XCTestCase {
  private func launch(scene: String = "beach", text size: String? = nil) -> XCUIApplication {
    let app = XCUIApplication()
    if let size { app.launchArguments = ["-UIPreferredContentSizeCategoryName", size] }
    app.launchEnvironment["MATCH_REVIEW"] = "options"
    app.launchEnvironment["REVIEW_SCENE"] = scene
    // Home remembers the mode another test left it on, and the Backyard is Kubb's
    app.launchEnvironment["HOME_MODE"] = "kubb"
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launchArguments += ["-pitch.handTaught", "YES"]
    app.launch()
    XCTAssertTrue(any(app, "by-you").appears(within: 15), "the lobby opens with your seat")
    return app
  }

  /// Practice from Home, with a baton to throw.
  private func practice() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["TW_TEST_THROW"] = "best"
    app.launchEnvironment["SOCIAL"] = "accounts"
    for port in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[port] = "1" }
    app.launchArguments = ["-home.mode", "kubb", "-pitch.handTaught", "YES", "-pitch.finishedGame", "YES", "-AppleLanguages", "(en)"]
    app.launch()
    XCTAssertTrue(app.buttons["look-practice"].appears(within: 15))
    app.buttons["look-practice"].tap()
    XCTAssertTrue(app.buttons["throw-button"].appears(within: 15))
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

  /// A match still to finish is asked about before the lobby: RESUME goes on with it, NEW
  /// MATCH opens the lobby, and only PLAY there takes its place.
  func testAnUnfinishedMatchIsAskedAboutFirst() {
    let app = launch()
    app.buttons["start"].tap()
    for choice in ["resume-go", "resume-new", "resume-go", "resume-new"] {
      let menu = app.buttons["Menu"]
      XCTAssertTrue(menu.appears(within: 10))
      menu.tap()
      app.buttons["HOME"].tap()
      let backyard = app.buttons["look-backyard-change"]
      XCTAssertTrue(backyard.appears(within: 5))
      backyard.tap()
      XCTAssertTrue(app.buttons[choice].appears(within: 5))
      XCTAssertFalse(app.buttons["start"].exists, "the question comes before the lobby")
      save("backyard-waiting")
      app.buttons[choice].tap()
      guard choice == "resume-new" else { continue }
      XCTAssertTrue(app.buttons["start"].appears(within: 5), "NEW MATCH opens the lobby")
      app.buttons["start"].tap()
    }
    XCTAssertTrue(app.buttons["Menu"].appears(within: 10))
  }

  /// A match that is over is no unfinished one: PLAY AGAIN on its card, then PLAY, starts.
  func testPlayAgainAfterAFinishedMatchDoesNotAsk() {
    let app = launch()
    // no throw to go: a resignation there waits for the side's turn
    app.buttons["by-options"].tap()
    let off = app.buttons["seg-Throw for first-1"]
    XCTAssertTrue(off.appears(within: 5))
    app.swipeUp()
    off.tap()
    app.buttons["by-options-sheet-close"].tap()
    app.buttons["start"].tap()
    let menu = app.buttons["Menu"]
    XCTAssertTrue(menu.appears(within: 10))
    menu.tap()
    app.buttons["RESIGN"].tap()
    app.buttons["resign-no"].tap()
    XCTAssertTrue(menu.appears(within: 5), "KEEP PLAYING goes on")
    menu.tap()
    app.buttons["RESIGN"].tap()
    app.buttons["resign-yes"].tap()
    let again = app.buttons["rematch"]
    XCTAssertTrue(again.appears(within: 15), "the end card")
    again.tap()
    XCTAssertTrue(app.buttons["start"].appears(within: 5))
    app.buttons["start"].tap()
    XCTAssertTrue(app.buttons["throw-button"].appears(within: 10), "a new match, nothing asked")
    XCTAssertFalse(app.alerts.firstMatch.exists)
  }

  /// VoiceOver's THROW button is where the button is drawn: a touch at either end of its
  /// frame starts the throw.
  func testTheThrowButtonIsReadWhereItIsDrawn() {
    for x in [0.08, 0.92] {
      // Practice: a game opens with the throw to go, whose count starts the swing itself
      let button = practice().buttons["throw-button"]
      button.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
      let power = XCUIApplication().buttons.matching(NSPredicate(format: "identifier == 'throw-button' AND label == 'Power'")).firstMatch
      XCTAssertTrue(power.appears(within: 3), "the ring runs from a touch at \(x)")
    }
  }

  /// Kubb's own throw: THROW, POWER and RELEASE send a baton, and the pitch takes it.
  func testAThrowSendsABaton() {
    let app = practice()
    for baton in 1...2 { XCTAssertTrue(app.throwBaton(within: 40), "baton \(baton) left the hand") }
    save("backyard-thrown")
  }

  /// The largest text: SIDES one over another, each choice the bar's whole width, and your
  /// own row's act under your name, so no words are cut short.
  func testTheLargestTextKeepsItsWords() {
    let app = launch(text: "UICTContentSizeCategoryAccessibilityXXXL")
    let first = app.buttons["seg-Sides-0"], second = app.buttons["seg-Sides-1"]
    XCTAssertTrue(first.appears(within: 5))
    XCTAssertGreaterThanOrEqual(second.frame.minY, first.frame.maxY)
    XCTAssertEqual(second.frame.width, first.frame.width, accuracy: 1)
    let act = app.buttons["by-throw"], row = any(app, "by-you").frame
    XCTAssertGreaterThan(act.frame.minY, row.minY + 40)
    XCTAssertTrue(row.insetBy(dx: -1, dy: -1).contains(act.frame))
    save("backyard-largest-text")
  }

  func testYouAndABot() {
    let app = launch()
    XCTAssertTrue(app.staticTexts["Backyard"].exists)
    XCTAssertEqual(app.staticTexts["solo-scene-name"].label, "Beach")
    XCTAssertTrue(app.buttons["solo-home"].exists && app.buttons["solo-scene-change"].exists)
    XCTAssertTrue(any(app, "by-seat-B1").exists && !any(app, "by-seat-B2").exists, "one bot on Team B")
    XCTAssertTrue(app.buttons["by-add"].exists)
    XCTAssertEqual(app.buttons["seg-Sides-0"].value as? String, "selected, 1 of 4")
    XCTAssertTrue(app.staticTexts["by-game-line"].label.contains("raise"))
    save("backyard-one")

    // your throw, this game's alone
    app.buttons["by-throw"].tap()
    XCTAssertTrue(app.buttons["by-throw-pick-hard"].appears(within: 5))
    save("backyard-throw")
    app.buttons["by-throw-pick-hard"].tap()
    XCTAssertTrue(app.buttons["by-throw"].appears(within: 5))
    XCTAssertTrue(app.buttons["by-throw"].label.contains("Hard"))

    // a bot's level
    app.buttons["by-level-B1"].tap()
    XCTAssertTrue(app.buttons["by-level-pro"].appears(within: 5))
    save("backyard-level")
    app.buttons["by-level-pro"].tap()
    XCTAssertTrue(app.staticTexts["Pro Bot"].appears(within: 5))

    // the game's options
    app.buttons["by-options"].tap()
    XCTAssertTrue(any(app, "solo-opt-opening").appears(within: 5))
    save("backyard-options")
    app.buttons["by-options-sheet-close"].tap()
  }

  func testTwoAsideWithBots() {
    let app = launch(scene: "day")
    app.buttons["seg-Sides-1"].tap()
    XCTAssertTrue(any(app, "by-seat-A1").appears(within: 5), "2 v 2 seats a bot beside you")
    XCTAssertTrue(any(app, "by-seat-B2").exists)
    // ADD A BOT goes to Team A when even, and SIDES then checks none
    app.buttons["by-add"].tap()
    XCTAssertTrue(app.buttons["by-add-pick-beginner"].appears(within: 5))
    save("backyard-add")
    app.buttons["by-add-pick-beginner"].tap()
    XCTAssertTrue(any(app, "by-seat-A2").appears(within: 5))
    for i in 0..<4 { XCTAssertFalse(app.buttons["seg-Sides-\(i)"].isSelected, "uneven teams check no side") }
    app.buttons["seg-Sides-1"].tap()
    XCTAssertFalse(any(app, "by-seat-A2").exists)
    app.buttons["by-level-B2"].tap()
    app.buttons["by-level-beginner"].tap()
    app.buttons["by-level-B1"].tap()
    app.buttons["by-level-pro"].tap()
    XCTAssertTrue(app.staticTexts["Beginner Bot"].appears(within: 5))
    save("backyard-two")
    // PLAY starts the match
    app.buttons["start"].tap()
    XCTAssertTrue(any(app, "options").waitForNonExistence(timeout: 15), "PLAY starts the game")
    sleep(4)
    save("backyard-playing")
  }
}

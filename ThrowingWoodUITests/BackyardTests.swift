import XCTest

/// The Backyard lobby (3.0 polish, the Backyard board): you and a bot, then 2 v 2 with
/// bots, ADD A BOT, LEVEL, your throw for this game, OPTIONS and PLAY. Nothing is asked of
/// any service (every one points at port 1). `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the
/// xcodebuild line also saves the pictures.
@MainActor final class BackyardTests: XCTestCase {
  private func launch(scene: String = "beach") -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["MATCH_REVIEW"] = "options"
    app.launchEnvironment["REVIEW_SCENE"] = scene
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launch()
    XCTAssertTrue(any(app, "by-you").waitForExistence(timeout: 15), "the lobby opens with your seat")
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

  func testSetupAsksBeforeReplacingAnUnfinishedMatch() {
    let app = launch()
    let start = app.buttons["start"]
    start.tap()
    for choice in ["Cancel", "Resume", "New Match"] {
      if choice != "Resume" {
        let menu = app.buttons["Menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        app.buttons["HOME"].tap()
        let backyard = app.buttons["look-backyard-change"]
        XCTAssertTrue(backyard.waitForExistence(timeout: 5))
        backyard.tap()
      }
      start.tap()
      let alert = app.alerts.firstMatch
      XCTAssertTrue(alert.waitForExistence(timeout: 5))
      save("backyard-resume")
      alert.buttons[choice].tap()
    }
    XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 10))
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
    XCTAssertTrue(app.buttons["by-throw-pick-hard"].waitForExistence(timeout: 5))
    save("backyard-throw")
    app.buttons["by-throw-pick-hard"].tap()
    XCTAssertTrue(app.buttons["by-throw"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["by-throw"].label.contains("Hard"))

    // a bot's level
    app.buttons["by-level-B1"].tap()
    XCTAssertTrue(app.buttons["by-level-pro"].waitForExistence(timeout: 5))
    save("backyard-level")
    app.buttons["by-level-pro"].tap()
    XCTAssertTrue(app.staticTexts["Pro Bot"].waitForExistence(timeout: 5))

    // the game's options
    app.buttons["by-options"].tap()
    XCTAssertTrue(any(app, "solo-opt-opening").waitForExistence(timeout: 5))
    save("backyard-options")
    app.buttons["by-options-sheet-close"].tap()
  }

  func testTwoAsideWithBots() {
    let app = launch(scene: "day")
    app.buttons["seg-Sides-1"].tap()
    XCTAssertTrue(any(app, "by-seat-A1").waitForExistence(timeout: 5), "2 v 2 seats a bot beside you")
    XCTAssertTrue(any(app, "by-seat-B2").exists)
    // ADD A BOT goes to Team A when even, and SIDES then checks none
    app.buttons["by-add"].tap()
    XCTAssertTrue(app.buttons["by-add-pick-beginner"].waitForExistence(timeout: 5))
    save("backyard-add")
    app.buttons["by-add-pick-beginner"].tap()
    XCTAssertTrue(any(app, "by-seat-A2").waitForExistence(timeout: 5))
    for i in 0..<4 { XCTAssertFalse(app.buttons["seg-Sides-\(i)"].isSelected, "uneven teams check no side") }
    app.buttons["seg-Sides-1"].tap()
    XCTAssertFalse(any(app, "by-seat-A2").exists)
    app.buttons["by-level-B2"].tap()
    app.buttons["by-level-beginner"].tap()
    app.buttons["by-level-B1"].tap()
    app.buttons["by-level-pro"].tap()
    XCTAssertTrue(app.staticTexts["Beginner Bot"].waitForExistence(timeout: 5))
    save("backyard-two")
    // PLAY starts the match
    app.buttons["start"].tap()
    XCTAssertTrue(any(app, "options").waitForNonExistence(timeout: 15), "PLAY starts the game")
    sleep(4)
    save("backyard-playing")
  }
}

import XCTest

/// Play and pause a hand using the simulated Siri Remote.
@MainActor final class DevelopmentRemoteTests: XCTestCase {
  func testGuidedThrowWithRemote() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-TW4", "-AppleLanguages", "(en)"]
    app.launchEnvironment["TW4_TEST_GAME"] = UUID().uuidString
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    func choose(_ id: String) {
      let target = app.buttons["hand." + id]
      XCTAssertTrue(target.waitForExistence(timeout: 15))
      XCTAssertTrue(focus(app, on: target, tries: 10))
      XCUIRemote.shared.press(.select)
    }
    choose("mode.baseball")
    XCTAssertTrue(app.staticTexts["hand.credit"].waitForExistence(timeout: 5), "who made Baseball Kubb")
    choose("start")
    let board = app.descendants(matching: .any)["hand.board"].firstMatch
    XCTAssertTrue(board.waitForExistence(timeout: 15))
    XCTAssertEqual(board.label, "THROW")
    XCUIRemote.shared.press(.select)
    Thread.sleep(forTimeInterval: 2.1)
    XCTAssertTrue(board.exists)
    XCTAssertEqual(board.label, "POWER")
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "hand-tv-remote"
    shot.lifetime = .keepAlways
    add(shot)
    XCUIRemote.shared.press(.select)
    Thread.sleep(forTimeInterval: 0.8)
    XCTAssertTrue(board.exists)
    XCTAssertEqual(board.label, "RELEASE")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(12) { board.exists && board.label == "THROW" })
    XCUIRemote.shared.press(.playPause)
    let status = app.descendants(matching: .any)["hand.status"].firstMatch
    XCTAssertTrue(eventually(10) { status.exists && status.label.contains("Baseball Kubb") })
    XCUIRemote.shared.press(.right)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(3) { board.exists && board.label == "POWER" })
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.buttons["hand.close"].waitForExistence(timeout: 10))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(5) { board.exists && board.label == "THROW" })
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(3) { board.exists && board.label == "POWER" })
  }
}

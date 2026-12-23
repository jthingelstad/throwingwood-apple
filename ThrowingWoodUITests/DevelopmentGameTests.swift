import XCTest
// ci-screens: DevelopmentGameView

/// Launch the same opt-in local route as a developer. A fresh save directory
/// per run makes the second launch exercise resume and the once-only lesson.
@MainActor final class DevelopmentGameTests: XCTestCase {
  func testLocalFriendNeedsALocalAccount() {
    let app = XCUIApplication()
    app.launchArguments = ["-TW4", "-AppleLanguages", "(en)"]
    app.launchEnvironment["TW4_TEST_GAME"] = UUID().uuidString
    app.launchEnvironment["TW_SHARED_PORT"] = "1"
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    XCTAssertTrue(app.buttons["hand.mode.baseball"].waitForExistence(timeout: 10))
    app.buttons["hand.mode.baseball"].tap()
    app.buttons["hand.shared"].tap()
    XCTAssertTrue(app.buttons["hand.send"].waitForExistence(timeout: 8))
    for id in ["host", "join", "watch", "board"] {
      XCTAssertFalse(app.descendants(matching: .any)["hand." + id].firstMatch.exists)
    }
    app.buttons["hand.back"].tap()
    XCTAssertTrue(app.buttons["hand.start"].waitForExistence(timeout: 8))
  }

  func testBaseballFromTheLessonThroughAColdRelaunch() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-TW4", "-AppleLanguages", "(en)"]
    app.launchEnvironment["TW4_TEST_GAME"] = UUID().uuidString
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)["hand." + id].firstMatch }
    func tap(_ id: String) {
      let control = element(id)
      XCTAssertTrue(control.waitForExistence(timeout: 12), id)
      control.tap()
    }
    func picture(_ name: String) {
      let evidence = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      evidence.name = "hand-" + name
      evidence.lifetime = .keepAlways
      add(evidence)
    }

    app.launch()
    tap("mode.baseball")
    XCTAssertFalse(element("shared").exists)
    tap("innings.9")
    picture("setup")
    tap("start")
    XCTAssertTrue(element("skipLesson").waitForExistence(timeout: 10))
    picture("guide")
    tap("board")
    Thread.sleep(forTimeInterval: 2.1)
    picture("power")
    XCTAssertEqual(element("board").label, "POWER")
    tap("board")
    Thread.sleep(forTimeInterval: 0.8)
    picture("release")
    XCTAssertEqual(element("board").label, "RELEASE")
    tap("board")
    tap("skipLesson")
    XCTAssertTrue(element("board").waitForExistence(timeout: 12))
    picture("opening")
    tap("menu")
    tap("close")
    app.terminate()
    app.launch()
    tap("mode.baseball")
    tap("resume")
    XCTAssertTrue(element("board").waitForExistence(timeout: 8))
    XCTAssertFalse(element("skipLesson").exists)
    XCTAssertTrue(element("status").label.contains("Baseball Kubb"))
  }
}

import XCTest
// ci-screens: DevelopmentGameView

/// A mode at the largest text size: it can be started, and the score leaves the far kubbs
/// in sight. Every service points at port 1, so nothing leaves the simulator.
@MainActor final class ModeAccessTests: XCTestCase {
  func testARaceAtTheLargestText() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)",
                           "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    app.launchEnvironment["SOCIAL"] = "accounts"
    app.launchEnvironment["MODE_SAVES_REVIEW"] = UUID().uuidString
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func tap(_ id: String) {
      let element = control(id)
      XCTAssertTrue(element.waitForExistence(timeout: 12), id)
      // a row whose edge shows behind the tab bar counts as hittable, and the tap misses it
      let bar = control("look-gamebar")
      func clear() -> Bool { element.isHittable && !(bar.exists && element.frame.midY > bar.frame.minY) }
      for _ in 0..<8 where !clear() { app.swipeUp() }
      XCTAssertTrue(element.isHittable, id)
      element.tap()
    }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    HomeModesTests.open(app, "speed")
    tap(control("hand.game.kingrace").waitForExistence(timeout: 5) ? "hand.game.kingrace" : "hand.resume")
    XCTAssertTrue(control("hand.board").waitForExistence(timeout: 15))
    let status = control("hand.status")
    XCTAssertLessThan(status.frame.maxY, app.windows.firstMatch.frame.height * 0.36, "the score covers the kubbs")
    tap("hand.menu")
    tap("hand.close")
  }
}

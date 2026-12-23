import XCTest
// ci-screens: Settings

/// Settings at a large accessibility text size: a bar's parts share its width evenly, so
/// they stand one over another as soon as the longest ("Standard") would be cut short.
@MainActor final class SettingsTextTests: XCTestCase {
  func testStandardIsWhole() {
    let app = XCUIApplication()
    app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
    app.launchEnvironment["MATCH_REVIEW"] = "practicemenu"
    app.launchEnvironment["REVIEW_SCENE"] = "day"
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launchArguments += ["-pitch.handTaught", "YES"]
    app.launch()
    let settings = app.buttons["Settings"]
    XCTAssertTrue(settings.appears(within: 15))
    settings.tap()
    let easy = app.buttons["seg-Throw-0"], standard = app.buttons["seg-Throw-1"]
    XCTAssertTrue(standard.appears(within: 5))
    XCTAssertGreaterThanOrEqual(standard.frame.minY, easy.frame.maxY)
    XCTAssertEqual(standard.frame.width, easy.frame.width, accuracy: 1)
    // two short words still stand side by side
    XCTAssertEqual(app.buttons["seg-Sound-0"].frame.minY, app.buttons["seg-Sound-1"].frame.minY, accuracy: 1)
  }
}

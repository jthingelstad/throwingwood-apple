import XCTest
// ci-screens: ReportCard ThrowReport

/// Send feedback with no server to take it: the card says so where it is seen, over its
/// buttons, with what was typed still there to send again.
@MainActor final class FeedbackTests: XCTestCase {
  func testWhatWentWrongIsSaidOverTheButtons() {
    let app = XCUIApplication()
    app.launchEnvironment["MATCH_REVIEW"] = "practicemenu"
    app.launchEnvironment["REVIEW_SCENE"] = "day"
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launchArguments += ["-pitch.handTaught", "YES"]
    app.launch()
    let open = app.buttons["Feedback"]
    XCTAssertTrue(open.appears(within: 15))
    open.tap()
    let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
    XCTAssertTrue(field.appears(within: 5))
    field.tap()
    field.typeText("A long shadow")
    let done = app.buttons["Done"]
    if done.waitForExistence(timeout: 2) { done.tap() }
    let send = app.buttons["SEND"]
    XCTAssertTrue(send.appears(within: 5))
    send.tap()
    let said = app.staticTexts["report-status"]
    XCTAssertTrue(said.appears(within: 20))
    XCTAssertTrue(said.label.hasPrefix("Your feedback was not sent."), said.label)
    XCTAssertTrue(said.isHittable, "seen without scrolling")
    XCTAssertLessThanOrEqual(said.frame.maxY, send.frame.minY)
    XCTAssertEqual(field.value as? String, "A long shadow")
  }
}

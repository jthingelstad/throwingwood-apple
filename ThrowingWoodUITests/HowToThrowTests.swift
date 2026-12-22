import XCTest
// ci-screens: HowToCard HowToThrow

/// HOW TO THROW (the web's src/ui/howto.js): four steps, each with its moving picture,
/// opened from the practice menu and closed back to it. `TEST_RUNNER_TW_SHOTS_DIR=<folder>`
/// in the xcodebuild environment also saves the pictures.
@MainActor final class HowToThrowTests: XCTestCase {
  private func launch(_ review: String = "practicemenu") -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["MATCH_REVIEW"] = review
    app.launchEnvironment["REVIEW_SCENE"] = "day"
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launch()
    return app
  }

  private func shot(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
    let file = "\(dir)/\(device.replacingOccurrences(of: " ", with: "-"))-\(name).png"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: file))
  }

  /// The practice pitch has VoiceOver's THROW button too, where the button is drawn.
  func testPracticeHasTheThrowButton() {
    let app = launch("practice")
    let button = app.buttons["throw-button"]
    XCTAssertTrue(button.appears(within: 15))
    XCTAssertEqual(button.label, "Throw")
    button.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    let power = app.buttons.matching(NSPredicate(format: "identifier == 'throw-button' AND label == 'Power'")).firstMatch
    XCTAssertTrue(power.appears(within: 3), "the ring runs")
  }

  /// BATONS and KUBBS: the half pressed is the one shown chosen.
  func testPracticeShowsWhatIsThrown() {
    let app = launch("practice")
    let batons = app.buttons["batons"], kubbs = app.buttons["drill"]
    XCTAssertTrue(kubbs.appears(within: 15))
    /// The switch as it stands once the press is drawn (a slow machine takes a moment).
    func shows(_ on: XCUIElement, not off: XCUIElement) -> Bool {
      let end = Date().addingTimeInterval(10)
      while Date() < end {
        if on.isSelected && !off.isSelected { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
      }
      return false
    }
    XCTAssertTrue(shows(batons, not: kubbs))
    kubbs.tap()
    XCTAssertTrue(shows(kubbs, not: batons))
    batons.tap()
    XCTAssertTrue(shows(batons, not: kubbs))
  }

  func testTheFourStepsThenDone() {
    let app = launch()
    let open = app.buttons["How to throw"]
    XCTAssertTrue(open.waitForExistence(timeout: 15))
    open.tap()
    let count = app.staticTexts["howto-count"]
    XCTAssertTrue(count.waitForExistence(timeout: 5))
    let back = app.buttons["howto-back"]
    let next = app.buttons["howto-next"]
    XCTAssertFalse(back.isEnabled)
    for step in 1...4 {
      XCTAssertEqual(count.label, "\(step) OF 4")
      XCTAssertGreaterThanOrEqual(next.frame.height, 44)
      shot("howto-\(step)")
      XCTAssertEqual(next.label, step == 4 ? "DONE" : "NEXT")
      if step < 4 { next.tap() }
    }
    XCTAssertTrue(back.isEnabled)
    back.tap()
    XCTAssertEqual(count.label, "3 OF 4")
    next.tap()
    XCUIDevice.shared.orientation = .landscapeLeft
    defer { XCUIDevice.shared.orientation = .portrait }
    let window = app.windows.firstMatch
    for _ in 0..<20 where window.frame.width < window.frame.height {
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
    }
    XCTAssertGreaterThan(window.frame.width, window.frame.height)
    XCTAssertTrue(next.isHittable)
    shot("howto-landscape")
    next.tap()
    XCTAssertTrue(open.waitForExistence(timeout: 5))
  }
}

import XCTest
// ci-screens: HomeShell, HomeModesView

/// The modes on Home as the web has them: the picture and its arrows, a swipe, the list of
/// them all, a mode's card and levels, and a brand-new player's locks. Every service points
/// at port 1, so nothing leaves the simulator. Pictures in German and large text on request:
/// `TEST_RUNNER_TW_MODE_PICTURES=1`.
@MainActor final class HomeModesTests: XCTestCase {
  static let modes = ["Kubb", "Baseball Kubb", "Power Kubb", "Speed Kubb"]
  private let app = XCUIApplication()

  private func start(new: Bool = false, language: String = "en", text: String? = nil, mode: String = "kubb") {
    continueAfterFailure = false
    app.launchArguments = ["-pitch.handTaught", "YES", "-AppleLanguages", "(\(language))"]
    if !new { app.launchArguments += ["-pitch.finishedGame", "YES"] }
    if let text { app.launchArguments += ["-UIPreferredContentSizeCategoryName", text] }
    app.launchEnvironment["SOCIAL"] = "accounts"
    app.launchEnvironment["HOME_MODE"] = mode
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    XCTAssertTrue(control("modes-now").waitForExistence(timeout: 16))
  }
  private func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
  private func shows(_ name: String, line: UInt = #line) {
    let now = NSPredicate(format: "label BEGINSWITH %@", name + ".")
    expectation(for: now, evaluatedWith: control("modes-now"))
    waitForExpectations(timeout: 5)
  }
  private func picture(_ name: String) {
    Thread.sleep(forTimeInterval: 0.9)
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "home-\(name)"
    shot.lifetime = .keepAlways
    add(shot)
  }
  private func swipe(_ dx: CGFloat) {
    let middle = control("modes-now").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
    middle.press(forDuration: 0.02, thenDragTo: middle.withOffset(CGVector(dx: dx, dy: 8)), withVelocity: .fast, thenHoldForDuration: 0)
  }

  /// Left goes on and round the end, right goes back; a short one changes nothing.
  func testASwipeGoesThroughEveryModeAndOneOpens() {
    start()
    shows("Kubb")
    XCTAssertTrue(control("look-backyard-play").exists)
    picture("kubb")
    for name in Self.modes.dropFirst() + ["Kubb"] {
      swipe(-120)
      shows(name)
      if name != "Kubb" { XCTAssertTrue(control("mode-play").exists); picture(name) }
    }
    swipe(120)
    shows("Speed Kubb")
    swipe(-24)
    shows("Speed Kubb")
    XCTAssertFalse(control("modes-all").exists, "a swipe is no tap")
    // kept for the next visit
    app.terminate()
    app.launchEnvironment["HOME_MODE"] = nil
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    shows("Speed Kubb")
    control("mode-play").tap()
    XCTAssertTrue(control("hand.start").waitForExistence(timeout: 30) || control("hand.resume").exists)
  }

  func testTheArrowsTheListAndTheLevel() {
    start()
    control("modes-next").tap()
    shows("Baseball Kubb")
    control("modes-prev").tap()
    control("modes-prev").tap()
    shows("Speed Kubb")
    control("modes-now").tap()
    XCTAssertTrue(control("mode.power").waitForExistence(timeout: 5))
    XCTAssertTrue(control("mode.speed").isSelected)
    picture("list")
    control("mode.power").tap()
    shows("Power Kubb")
    XCTAssertFalse(control("modes-all").exists)
    control("mode-level").tap()
    XCTAssertTrue(control("mode-level.pro").waitForExistence(timeout: 5))
    picture("levels")
    control("mode-level.pro").tap()
    XCTAssertTrue(control("mode-card-line").label.contains("Pro"))
    control("modes-now").tap()
    XCTAssertTrue(control("modes-close").waitForExistence(timeout: 5))
    control("modes-close").tap()
    XCTAssertTrue(control("modes-all").waitForNonExistence(timeout: 5))
    shows("Power Kubb")
  }

  /// A brand-new player looks at every mode and opens none; the next visit is Kubb's.
  func testANewPlayersModesAreLocked() {
    start(new: true)
    control("modes-next").tap()
    shows("Baseball Kubb")
    XCTAssertEqual(control("mode-locked-line").label, "Finish a game of Kubb to open this mode.")
    for id in ["mode-play", "mode-level", "mode-friend"] { XCTAssertFalse(control(id).exists, id) }
    picture("locked")
    control("modes-now").tap()
    let locked = control("mode-locked.power")
    XCTAssertTrue(locked.waitForExistence(timeout: 5))
    XCTAssertTrue(locked.label.contains("Finish a game of Kubb to open this mode."))
    picture("locked-list")
    locked.tap()
    XCTAssertFalse(control("hand.start").waitForExistence(timeout: 2))
    XCTAssertTrue(control("modes-all").exists)
    app.terminate()
    app.launchEnvironment["HOME_MODE"] = nil
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    shows("Kubb")
  }

  func testInGerman() throws { try pictures("de") }
  func testInLargeText() throws { try pictures("en", text: "UICTContentSizeCategoryAccessibilityXL") }
  private func pictures(_ language: String, text: String? = nil) throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] == nil, "pictures, on request")
    let tag = language + (text == nil ? "" : "-large")
    start(language: language, text: text, mode: "power")
    picture("power-\(tag)")
    control("modes-now").tap()
    XCTAssertTrue(control("mode.power").waitForExistence(timeout: 5))
    picture("list-\(tag)")
  }
}

import XCTest
// ci-screens: BaseballCards KubbRenderer

/// Baseball's words over the pitch, its card between halves and the choice after the lag,
/// as they are played. Every service points at port 1, so nothing leaves the simulator.
/// German and a phone on its side are for looking at, on request (`TEST_RUNNER_TW_MODE_PICTURES=1`).
@MainActor final class BaseballLookTests: XCTestCase {
  func testAHalf() { half() }
  func testAHalfInGerman() throws { try onRequest(); half("de") }
  func testAHalfOnItsSide() throws { try onRequest(); half(turned: true) }

  private func onRequest() throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] == nil, "pictures, on request")
  }

  private func half(_ language: String = "en", turned: Bool = false) {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(\(language))"]
    app.launchEnvironment["SOCIAL"] = "accounts"
    app.launchEnvironment["TW_TEST_THROW"] = "best"
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func picture(_ name: String) {
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "baseball-\(turned ? "side" : language)-\(name)"
      shot.lifetime = .keepAlways
      add(shot)
    }
    func swing() {
      for wait in [2.1, 0.8, 0] where control("hand.board").exists {
        control("hand.board").tap()
        Thread.sleep(forTimeInterval: wait)
      }
    }
    func until(_ seconds: TimeInterval, _ step: () -> Bool) -> Bool {
      let end = Date().addingTimeInterval(seconds)
      while Date() < end { if step() { return true }; Thread.sleep(forTimeInterval: 0.1) }
      return false
    }
    defer { XCUIDevice.shared.orientation = .portrait }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    let mode = control("mode.baseball")
    XCTAssertTrue(mode.waitForExistence(timeout: 16))
    for _ in 0..<4 where !mode.isHittable { app.swipeUp(velocity: .slow) }
    mode.tap()
    // a game an earlier test left behind goes on; a new one asks when to bat
    XCTAssertTrue(until(12) { control("hand.start").exists || control("hand.resume").exists })
    let fresh = !control("hand.resume").exists
    control(fresh ? "hand.start" : "hand.resume").tap()
    if turned { XCUIDevice.shared.orientation = .landscapeLeft }
    // a slow machine can run a swing out: throw until the lag is decided
    XCTAssertTrue(until(90) {
      if control("hand.batFirst").exists || !fresh { return true }
      if control("hand.board").exists { swing() }
      return false
    })
    if control("hand.batFirst").waitForExistence(timeout: 2) {
      Thread.sleep(forTimeInterval: 0.6)
      picture("choice")
      control("hand.batFirst").tap()
      XCTAssertTrue(control("hand.moment").waitForExistence(timeout: 5))
      picture("play-ball")
    }
    var words = 0, raised = Date.distantPast
    XCTAssertTrue(until(turned ? 330 : 200) {
      if control("hand.half").exists { return true }
      if control("hand.moment").exists { words += 1; picture("word\(words)") }
      else if control("hand.skipBot").exists { control("hand.skipBot").tap() }
      else if app.buttons["AUTO ALL"].exists {
        // once a turn: the button goes while the kubbs are still being stood up
        if raised.timeIntervalSinceNow < -20 { app.buttons["AUTO ALL"].tap(); raised = Date() }
      }
      else if control("hand.board").exists { swing() }
      return false
    })
    XCTAssertGreaterThan(words, 0)
    Thread.sleep(forTimeInterval: 0.6)
    picture("half")
    control("hand.half.box").tap()
    XCTAssertTrue(control("hand.half.back").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 7)  // longer than the card stands by itself
    picture("box")
    // Space presses the page's button, not the card's under it
    if turned { control("hand.half.back").tap() } else { app.typeKey(" ", modifierFlags: []) }
    XCTAssertTrue(control("hand.half.back").waitForNonExistence(timeout: 5))
    XCTAssertTrue(control("hand.half.go").waitForExistence(timeout: 5))
    control("hand.half.go").tap()
    XCTAssertTrue(control("hand.half").waitForNonExistence(timeout: 5))
    app.terminate()
  }
}

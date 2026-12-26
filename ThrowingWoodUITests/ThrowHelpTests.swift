import XCTest
// ci-screens: BoardView ThrowCuePlate

/// The words over Kubb's pitch that teach the throw with the hand, and the hand. The test
/// that throws is for looking at, on request: `TEST_RUNNER_TW_THROW_PICTURES=1` in
/// xcodebuild's environment, on its side with `TEST_RUNNER_TW_MODE_TURNED=1`.
@MainActor final class ThrowHelpTests: XCTestCase {
  private func practice() -> (XCUIApplication, XCUIElement, XCUIElement) {
    continueAfterFailure = false
    if ProcessInfo.processInfo.environment["TW_MODE_TURNED"] != nil { XCUIDevice.shared.orientation = .landscapeLeft }
    let app = XCUIApplication()
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    app.launchEnvironment = ["HOME_MODE": "kubb", "SOCIAL": "accounts", "API_DEV_PORT": "1", "PITCH_DEV_PORT": "1", "REELS_DEV_PORT": "1"]
    app.launch()
    // from Home: a review's own pitch stands still
    HomeAccountChipTests.pastTheOpening(app)
    HomeModesTests.list(app, "kubb").tap()
    let tile = app.descendants(matching: .any)["look-practice"].firstMatch
    XCTAssertTrue(tile.waitForExistence(timeout: 15))
    for _ in 0..<4 where !tile.isHittable { app.swipeUp(velocity: .slow) }
    tile.tap()
    let throwing = app.buttons["throw-button"], cue = app.staticTexts["throw-cue"]
    XCTAssertTrue(throwing.waitForExistence(timeout: 20))
    return (app, throwing, cue)
  }
  private func press(_ button: XCUIElement) {
    button.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
  }
  private func picture(_ name: String) {
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "throw-" + name
    shot.lifetime = .keepAlways
    add(shot)
  }
  private func says(_ cue: XCUIElement, _ words: String, within seconds: TimeInterval) -> Bool {
    let there = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND label BEGINSWITH %@", words), object: cue)
    return XCTWaiter().wait(for: [there], timeout: seconds) == .completed
  }

  /// Practice says what to do until its first throw; a swing with no second tap says why it
  /// was let down, and then the words go. ARC, TILT and Practice's buttons are away while the
  /// hand moves.
  func testPracticeSaysWhatToDoAndWhyAThrowWasLetDown() {
    defer { XCUIDevice.shared.orientation = .portrait }
    let (app, button, cue) = practice()
    XCTAssertTrue(app.buttons["reset"].exists && app.buttons["Arc"].exists)
    XCTAssertTrue(says(cue, "Pick a target", within: 10))
    picture("aim")
    press(button)
    XCTAssertFalse(app.buttons["reset"].exists, "the row is away while the hand moves")
    XCTAssertFalse(app.buttons["Arc"].exists, "so are the plates")
    XCTAssertTrue(says(cue, "Missed POWER", within: 12), cue.exists ? cue.label : "no words")
    XCTAssertTrue(app.buttons["reset"].exists && app.buttons["Arc"].exists)
    picture("missed-power")
    XCTAssertTrue(cue.waitForNonExistence(timeout: 8))
    XCTAssertEqual(button.label, "Throw")
  }

  /// The words and the hand in a match: the kept one, once the computer's turn is over.
  func testMatchForPictures() throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_THROW_PICTURES"] == nil, "pictures, on request")
    if ProcessInfo.processInfo.environment["TW_MODE_TURNED"] != nil { XCUIDevice.shared.orientation = .landscapeLeft }
    let own = UUID(), folder = try WatchedThrowTests.keep(own), app = XCUIApplication()
    defer {
      app.terminate()
      WatchedThrowTests.forget(own, in: folder)
      XCUIDevice.shared.orientation = .portrait
    }
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    app.launchEnvironment = ["HOME_MODE": "kubb",
      "SOCIAL": "accounts", "API_DEV_PORT": "1", "PITCH_DEV_PORT": "1", "REELS_DEV_PORT": "1",
      "KEPT_MATCH_REVIEW": own.uuidString,
    ]
    app.launch()
    let button = app.buttons["throw-button"], cue = app.staticTexts["throw-cue"]
    for n in 0..<3 {
      let mine = XCTNSPredicateExpectation(
        predicate: NSPredicate(format: "exists == true AND enabled == true AND label == 'Throw'"), object: button)
      XCTAssertEqual(XCTWaiter().wait(for: [mine], timeout: 90), .completed, "your throw")
      Thread.sleep(forTimeInterval: 1)
      picture("match-\(n)-ready")
      press(button)
      picture("match-\(n)-power")
      // looked for once: a wait would run past the mark
      XCTAssertTrue(cue.exists, "the words are there")
      Thread.sleep(forTimeInterval: 1.2)
      if button.exists { press(button) }
      picture("match-\(n)-release")
      Thread.sleep(forTimeInterval: 0.5)
      if button.exists { press(button) }
      for i in 0..<6 { picture("match-\(n)-after\(i)") }
      Thread.sleep(forTimeInterval: 1.5)
      picture("match-\(n)-verdict")
    }
  }

  func testThrowsForPictures() throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_THROW_PICTURES"] == nil, "pictures, on request")
    defer { XCUIDevice.shared.orientation = .portrait }
    let (app, button, cue) = practice()
    for (n, waits) in [(1.55, 0.5), (1.6, 0.55), (1.5, 0.55), (1.65, 0.5)].enumerated() {
      XCTAssertTrue(button.waitForExistence(timeout: 20))
      Thread.sleep(forTimeInterval: 1)
      press(button)
      picture("\(n)-power")
      Thread.sleep(forTimeInterval: waits.0)
      if button.exists { press(button) }
      picture("\(n)-release")
      Thread.sleep(forTimeInterval: waits.1)
      if button.exists { press(button) }
      for i in 0..<3 { picture("\(n)-after\(i)") }
      XCTAssertTrue(button.waitForExistence(timeout: 20))
      Thread.sleep(forTimeInterval: 0.5)
      picture("\(n)-next" + (cue.exists ? "-says" : ""))
    }
    XCTAssertEqual(app.alerts.count, 0)
  }
}

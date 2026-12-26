import XCTest

extension XCUIElement {
  /// XCTest can wait a second before its first poll even when the element is
  /// already present. Keep the original wait for controls that arrive later.
  /// Checks for absence must still watch the entire interval.
  @MainActor func appears(within seconds: TimeInterval) -> Bool {
    exists || waitForExistence(timeout: seconds)
  }
}

extension XCUIApplication {
  /// Up the page until `element` stands clear of Home's tab bar. A row whose edge shows
  /// behind the bar counts as hittable, and the bar takes the tap.
  @MainActor @discardableResult func bringClearOfBar(_ element: XCUIElement) -> Bool {
    let bar = descendants(matching: .any)["look-gamebar"].firstMatch
    func clear() -> Bool { element.isHittable && (!bar.exists || element.frame.maxY <= bar.frame.minY) }
    for _ in 0..<8 where !clear() { swipeUp(velocity: .slow) }
    return clear()
  }

  /// The batons thrown here that the engine took, in Kubb or a mode. The app says so under `TW_TEST_THROW`.
  /// Nil when it says nothing: never none.
  @MainActor var batonsThrown: Int? {
    let count = descendants(matching: .any)["hand.thrown"].firstMatch
    return count.exists ? Int(count.label) : nil
  }

  /// One throw, in Kubb or a mode: THROW, POWER, RELEASE, until the engine has taken a baton. Under
  /// `TW_TEST_THROW` the swing waits at each mark, so a slow machine throws too. False when
  /// no baton left the hand: a test that throws must say so, never count its own presses.
  @MainActor func throwBaton(within seconds: TimeInterval = 20) -> Bool {
    let mode = descendants(matching: .any)["hand.board"].firstMatch, kubb = buttons["throw-button"]
    let end = Date().addingTimeInterval(seconds)
    _ = descendants(matching: .any)["hand.thrown"].firstMatch.appears(within: seconds)
    guard let before = batonsThrown else {
      XCTFail("the app counts no batons: is TW_TEST_THROW set?")
      return false
    }
    while Date() < end {
      if mode.exists { mode.tap() } else if kubb.exists { kubb.tap() }
      for _ in 0..<5 {
        if let now = batonsThrown, now > before { return true }
        Thread.sleep(forTimeInterval: 0.1)
      }
    }
    return false
  }
}

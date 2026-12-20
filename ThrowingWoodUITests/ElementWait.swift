import XCTest

extension XCUIElement {
  /// XCTest can wait a second before its first poll even when the element is
  /// already present. Keep the original wait for controls that arrive later.
  /// Checks for absence must still watch the entire interval.
  @MainActor func appears(within seconds: TimeInterval) -> Bool {
    exists || waitForExistence(timeout: seconds)
  }
}

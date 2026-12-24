import XCTest

/// The TV's own match against the computer (docs/TVOS.md "Playing on the TV"): the play
/// screen takes the remote's presses, a click starts the throw (the kit's
/// CouchSoloFirstThrowTests throw the first baton with THROW, POWER and RELEASE), and Menu
/// lets go of it.
final class TVPlayTests: XCTestCase {
  @MainActor func testPlayTheComputerTakesTheRemote() {
    let app = tvApp()
    // measured already, so the match opens on its first throw, not the latency check
    app.launchArguments += ["-tv.latency", "<real>0.05</real>"]
    app.launchArguments += ["-pitch.handTaught", "YES"]
    app.launch()
    let play = app.buttons["tv-play-computer"].firstMatch
    XCTAssertTrue(play.waitForExistence(timeout: 30))
    XCTAssertTrue(homeFocus(app), "PLAY has the focus")
    XCUIRemote.shared.press(.select) // at once, as last time

    let meter = app.otherElements["tv-meter"].firstMatch
    XCTAssertTrue(meter.waitForExistence(timeout: 20), "the throw's meter waits for the click")
    XCTAssertTrue(meter.label.contains("THROW"), meter.label)
    XCTAssertTrue(app.staticTexts["Turn 1 · baton 1 of 1"].exists)
    // the set-up list: AIM chosen; down chooses ARC, right raises it, Play/Pause goes on
    let aim = app.descendants(matching: .any)["tv-setup-aim"].firstMatch
    XCTAssertTrue(aim.waitForExistence(timeout: 5))
    XCTAssertTrue(aim.isSelected, "AIM is chosen first")
    XCUIRemote.shared.press(.down)
    let arc = app.descendants(matching: .any)["tv-setup-arc"].firstMatch
    XCTAssertTrue(waitSelected(arc), "down chooses ARC")
    let before = arc.label
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitLabel(arc, not: before), "right changes the arc: \(before)")
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(waitSelected(app.descendants(matching: .any)["tv-setup-side"].firstMatch), "Play/Pause goes to the next row")
    XCUIRemote.shared.press(.playPause)
    let stand = app.descendants(matching: .any)["tv-setup-stand"].firstMatch
    XCTAssertTrue(waitSelected(stand))
    let standBefore = stand.label
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(waitLabel(stand, not: standBefore), "left moves the stance: \(standBefore)")
    XCUIRemote.shared.press(.up)
    XCUIRemote.shared.press(.up)
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(waitSelected(aim), "up three times is back on AIM")

    // a click is THROW: the ring drops and asks for POWER; left alone it is too late
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(waitLabel(meter, containing: "POWER"), meter.label)
    XCTAssertTrue(app.staticTexts["Missed POWER. Press at white."].waitForExistence(timeout: 10))

    // Menu once asks, twice leaves for the start
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.staticTexts["Press Menu again to leave."].waitForExistence(timeout: 5))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(play.waitForExistence(timeout: 10), "back at the start")
  }

  @MainActor private func waitSelected(_ e: XCUIElement, timeout: TimeInterval = 5) -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
      if e.exists, e.isSelected { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    return false
  }

  @MainActor private func waitLabel(_ e: XCUIElement, containing words: String, timeout: TimeInterval = 5) -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
      if e.exists, e.label.contains(words) { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    return false
  }

  @MainActor private func waitLabel(_ e: XCUIElement, not old: String, timeout: TimeInterval = 5) -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
      if e.exists, e.label != old { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    return false
  }
}

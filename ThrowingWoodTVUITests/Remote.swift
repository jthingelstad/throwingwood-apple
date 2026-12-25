import XCTest

/// The TV app, told to say what has the focus (`focus-probe`, ThrowingWoodTV/FocusProbe.swift).
@MainActor func tvApp() -> XCUIApplication {
  let app = XCUIApplication()
  app.launchEnvironment["TV_FOCUS_PROBE"] = "1"
  // the start screen on Kubb, whatever mode the last test left it on
  app.launchEnvironment["HOME_MODE"] = "kubb"
  return app
}

/// Where the focus is: the app's focus system by way of the probe, or XCTest's own query.
/// On some launches XCTest says nothing has the focus, on every element, while the arrows
/// and Select work and the picture shows a focused button; the focus system still knows.
@MainActor func focusedFrame(_ app: XCUIApplication) -> CGRect? {
  let probe = app.staticTexts["focus-probe"].firstMatch
  if probe.exists {
    let n = probe.label.split(separator: " ").compactMap { Double($0) }
    if n.count == 4 { return CGRect(x: n[0], y: n[1], width: n[2], height: n[3]) }
  }
  let now = app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch
  return now.exists ? now.frame : nil
}

/// What has the focus, for a failure's message: its frame and its type.
@MainActor func focusName(_ app: XCUIApplication) -> String {
  let probe = app.staticTexts["focus-probe"].firstMatch
  return probe.exists ? probe.label : "no probe"
}

/// `target` has the focus: XCTest says so, or the focused item is where `target` is, at
/// about its size. False with no focus anywhere.
@MainActor func focused(_ target: XCUIElement, in app: XCUIApplication) -> Bool {
  guard target.exists else { return false }
  if target.hasFocus { return true }
  guard let at = focusedFrame(app) else { return false }
  let b = target.frame
  return at.contains(CGPoint(x: b.midX, y: b.midY)) && b.contains(CGPoint(x: at.midX, y: at.midY))
    && abs(at.width - b.width) <= max(at.width, b.width) / 4
}

/// The remote's focus moved to `target` the way a person would: up, down, left or right
/// from whatever has the focus now, toward the target, until it has it. Where up or down
/// goes nowhere (the gear above the left column, Enter a code below the rows), it goes
/// across first.
@MainActor func focus(_ app: XCUIApplication, on target: XCUIElement, tries: Int = 40) -> Bool {
  var last: CGRect?
  let screen = app.frame, ways: [XCUIRemote.Button] = [.down, .up, .right, .left]
  for i in 0..<tries {
    if focused(target, in: app) { return true }
    guard let a = focusedFrame(app), target.exists else {
      XCUIRemote.shared.press(.down)
      last = nil
      continue
    }
    // something as big as the screen lies in no direction from the target: every arrow
    if a.width >= screen.width * 0.9 && a.height >= screen.height * 0.9 {
      XCUIRemote.shared.press(ways[i % 4])
      last = nil
      _ = eventually(0.4) { focusedFrame(app) != a }
      continue
    }
    let b = target.frame
    let stuck = a == last
    last = a
    let dy = b.midY - a.midY, dx = b.midX - a.midX
    let across = abs(dx) > max(a.width, b.width) / 2
    if abs(dy) > max(a.height, b.height) / 2, !(stuck && across) {
      XCUIRemote.shared.press(dy > 0 ? .down : .up)
    } else {
      XCUIRemote.shared.press(dx > 0 ? .right : .left)
    }
    // the probe follows the focus a moment later
    _ = eventually(0.4) { focusedFrame(app) != a }
  }
  return focused(target, in: app)
}

/// Home with its big button focused (a locked mode's picture), as a launch leaves it. The
/// opening plays first and a press only skips it; the menu fades into the screensaver after
/// about 20 s and a press only wakes it. Down does either and presses nothing. It is pressed
/// only for those, or where nothing has the focus: a focus on another of the menu's buttons
/// is a failure, not something to walk from.
@MainActor func homeFocus(_ app: XCUIApplication) -> Bool {
  let now = app.buttons["tv-modes-now"]
  guard now.waitForExistence(timeout: 30) else { return false }
  let big = ["tv-play-computer", "tv-mode-play"].map { app.buttons[$0] }.first { $0.exists } ?? now
  for _ in 0..<3 {
    if eventually(8, { focused(big, in: app) }) { return true }
    let covered = app.buttons["opening-skip"].exists || app.buttons["screensaver"].exists
    if !covered, focusedFrame(app) != nil { return false }
    XCUIRemote.shared.press(.down)
  }
  return focused(big, in: app)
}

/// Kubb's Play a friend, from Home: the scene picker for a pitch this TV hosts.
@MainActor func newPitch(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
  XCTAssertTrue(homeFocus(app), "the home has the focus", file: file, line: line)
  XCTAssertTrue(focus(app, on: app.buttons["tv-friend"]), "Play a friend", file: file, line: line)
  XCUIRemote.shared.press(.select)
}

/// The bar's Pitches, from Home.
@MainActor func openPitches(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
  XCTAssertTrue(homeFocus(app), "the home has the focus", file: file, line: line)
  XCTAssertTrue(focus(app, on: app.buttons["tv-tab-pitches"]), "the Pitches tab", file: file, line: line)
  XCUIRemote.shared.press(.select)
  XCTAssertTrue(app.buttons["display-host"].waitForExistence(timeout: 10), "Pitches", file: file, line: line)
}

/// The lobby's computer seats on the TV, as buttons (the host's), on `side`'s card when
/// one is named.
@MainActor func seats(_ app: XCUIApplication) -> XCUIElementQuery {
  app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'seat-cpu:'"))
}

/// Waits until `test` holds, up to `seconds`.
@MainActor func eventually(_ seconds: Double = 20, _ test: () -> Bool) -> Bool {
  let end = Date().addingTimeInterval(seconds)
  while Date() < end {
    if test() { return true }
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
  }
  return test()
}

/// The computer players to add before START, from `TV_COMPUTERS` ("B,B", "A,B"): each a
/// focus move to that team's ADD COMPUTER and a press of SELECT.
@MainActor func addComputers(_ app: XCUIApplication, _ sides: [String], file: StaticString = #filePath, line: UInt = #line) {
  for side in sides {
    let before = seats(app).count
    let add = app.buttons["add-computer-\(side)"].firstMatch
    XCTAssertTrue(add.waitForExistence(timeout: 20), file: file, line: line)
    XCTAssertTrue(focus(app, on: add), "ADD COMPUTER on Team \(side) takes the focus", file: file, line: line)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually { seats(app).count == before + 1 }, "a computer seat on Team \(side)", file: file, line: line)
  }
}

/// Scene first (2.1.2): START A PITCH HERE, PLAY A BOT and PRACTICE open the scene picker,
/// its last scene focused; SELECT on that tile goes on with it.
@MainActor func takeTheFocusedScene(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
  XCTAssertTrue(app.buttons["scene-go"].firstMatch.waitForExistence(timeout: 20), "the scene picker", file: file, line: line)
  XCUIRemote.shared.press(.select)
}

/// One throw in a mode with Select: THROW, POWER, RELEASE, until the engine has taken a
/// baton (`hand.thrown`, under `TW_TEST_THROW`, where the swing waits at each mark). False
/// when none left the hand: a test that throws must say so, never count its own presses.
@MainActor func throwBaton(_ app: XCUIApplication, within seconds: TimeInterval = 20) -> Bool {
  let count = app.descendants(matching: .any)["hand.thrown"].firstMatch
  let board = app.descendants(matching: .any)["hand.board"].firstMatch
  let end = Date().addingTimeInterval(seconds)
  // a count that is missing is a fault of its own, never none
  func thrown() -> Int? { count.exists ? Int(count.label) : nil }
  guard eventually(seconds, { thrown() != nil }), let before = thrown() else {
    XCTFail("the app counts no batons: is TW_TEST_THROW set?")
    return false
  }
  while Date() < end {
    if board.exists { XCUIRemote.shared.press(.select) }
    if eventually(0.6, { (thrown() ?? before) > before }) { return true }
  }
  return false
}

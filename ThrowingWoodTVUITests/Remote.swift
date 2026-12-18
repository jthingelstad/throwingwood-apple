import XCTest

/// The remote's focus moved to `target` the way a person would: up, down, left or right
/// from whatever has the focus now, toward the target, until it has it. Where up or down
/// goes nowhere (the gear above the left column, Enter a code below the rows), it goes
/// across first.
@MainActor func focus(_ app: XCUIApplication, on target: XCUIElement, tries: Int = 40) -> Bool {
  var last: String?
  for _ in 0..<tries {
    if target.hasFocus { return true }
    let now = app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch
    guard now.exists, target.exists else {
      XCUIRemote.shared.press(.down)
      last = nil
      continue
    }
    let a = now.frame, b = target.frame
    let here = "\(now.identifier) \(a)"
    let stuck = here == last
    last = here
    let dy = b.midY - a.midY, dx = b.midX - a.midX
    let across = abs(dx) > max(a.width, b.width) / 2
    if abs(dy) > max(a.height, b.height) / 2, !(stuck && across) {
      XCUIRemote.shared.press(dy > 0 ? .down : .up)
    } else {
      XCUIRemote.shared.press(dx > 0 ? .right : .left)
    }
  }
  return target.hasFocus
}

/// The home with NEW PITCH focused, as a launch leaves it. The opening plays first and a
/// press only skips it; the menu fades into the screensaver after about 20 s and a press
/// only wakes it. Down does either and presses nothing.
@MainActor func homeFocus(_ app: XCUIApplication) -> Bool {
  let host = app.buttons["display-host"]
  guard host.waitForExistence(timeout: 30) else { return false }
  // read as the focused element's name: asked of the button itself, hasFocus on the
  // tvOS 27.3 simulator sometimes stays false with NEW PITCH plainly focused
  let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
  let onHost = { host.hasFocus || (focused.exists && focused.identifier == "display-host") }
  for _ in 0..<3 {
    if eventually(8, onHost) { return true }
    XCUIRemote.shared.press(.down)
  }
  return onHost()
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

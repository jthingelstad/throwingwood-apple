import XCTest

/// The TV's own play to its end (docs/TVOS.md "Playing on the TV"): a match against each
/// bot, Beginner first, played on the remote until one side wins, and practice in the
/// scenes a match does not visit. The presses are XCUITest's, so the app's Debug
/// `TV_PRESS_ON_PLAN` lands POWER and RELEASE on the plan (the kit's
/// CouchSoloFirstThrowTests time the real clicks). `TV_SHOTS=<dir>` keeps a picture every
/// few seconds and at the end.
final class TVMatchTests: XCTestCase {
  @MainActor func testBeginnerBotToTheEnd() { playToTheEnd(level: "beginner", scene: "day") }
  @MainActor func testClubBotToTheEnd() { playToTheEnd(level: "club", scene: "snow") }
  @MainActor func testProBotToTheEnd() { playToTheEnd(level: "pro", scene: "mars") }

  @MainActor func testPracticeInEveryOtherScene() {
    for scene in ["beach", "night", "tournament", "court", "bw", "neon"] {
      let app = launch()
      let practice = app.buttons["tv-practice"].firstMatch
      XCTAssertTrue(practice.waitForExistence(timeout: 30))
      guard open(app, practice) else { return XCTFail("PRACTICE opens the scene picker") }
      pick(app, scene: scene)
      let meter = app.otherElements["tv-meter"].firstMatch
      guard meter.waitForExistence(timeout: 20) else { return XCTFail("practice in \(scene) waits for the click") }
      XCTAssertTrue(app.staticTexts["Practice"].exists)
      // six throws: each THROW, POWER and RELEASE, then the flight skipped
      var thrown = 0
      let end = Date().addingTimeInterval(120)
      while thrown < 6, Date() < end {
        guard meter.waitForExistence(timeout: 10), meter.label.contains("THROW") else {
          XCUIRemote.shared.press(.select)
          continue
        }
        for _ in 0..<3 {
          XCUIRemote.shared.press(.select)
          RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        thrown += 1
        shot(app, "practice-\(scene)-\(thrown)")
        XCTAssertFalse(errorShown(app), "no error in practice in \(scene)")
      }
      XCTAssertEqual(thrown, 6, "six throws in \(scene)")
      XCUIRemote.shared.press(.menu)
      XCTAssertTrue(app.buttons["tv-play-computer"].firstMatch.waitForExistence(timeout: 10), "Menu leaves practice")
      app.terminate()
    }
  }

  @MainActor private func launch() -> XCUIApplication {
    let app = XCUIApplication()
    // measured already, so play opens on its first throw, not the latency check
    app.launchArguments += ["-tv.latency", "<real>0.05</real>"]
    app.launchEnvironment["TV_PRESS_ON_PLAN"] = "1"
    app.launchArguments += ["-pitch.handTaught", "YES"]
    app.launch()
    XCTAssertTrue(homeFocus(app), "the home has the focus")
    return app
  }

  /// SELECT on `target` from the start, until the scene picker opens with `expect` on it.
  /// PRACTICE is a link whose focus XCUITest does not report as a button's, so `focus`
  /// cannot move from it: up first goes to Enter a code, which it can. A press that opened
  /// the other picker (PRACTICE's has no level chips) is closed with Menu and tried again;
  /// Menu only off the start, where it would leave the app.
  @MainActor private func open(_ app: XCUIApplication, _ target: XCUIElement, expect: XCUIElement? = nil) -> Bool {
    let picker = app.buttons["scene-go"].firstMatch
    let focused = app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch
    for _ in 0..<4 {
      if !focused.exists { XCUIRemote.shared.press(.up) }
      _ = focus(app, on: target)
      XCUIRemote.shared.press(.select)
      if picker.waitForExistence(timeout: 10) {
        if (expect ?? picker).waitForExistence(timeout: 3) { return true }
        XCUIRemote.shared.press(.menu)
      } else if !target.exists {
        XCUIRemote.shared.press(.menu)
      }
      _ = target.waitForExistence(timeout: 10)
    }
    return false
  }

  /// The scene picker: the bot's level (when it shows one), then the scene's tile.
  @MainActor private func pick(_ app: XCUIApplication, scene: String, level: String? = nil) {
    XCTAssertTrue(app.buttons["scene-go"].firstMatch.waitForExistence(timeout: 20), "the scene picker")
    if let level {
      let chip = app.buttons["level-\(level)"].firstMatch
      XCTAssertTrue(focus(app, on: chip), "the \(level) chip takes the focus")
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(eventually(5) { chip.label.hasSuffix(", selected") }, chip.label)
      // the chips are the right column's: left, past the chips to their left, goes into
      // the scenes' grid
      let inGrid = app.buttons.matching(NSPredicate(
        format: "hasFocus == true AND identifier BEGINSWITH 'scene-' AND identifier != 'scene-go'")).firstMatch
      for _ in 0..<4 where !inGrid.exists { XCUIRemote.shared.press(.left) }
    }
    let tile = app.buttons["scene-\(scene)"].firstMatch
    XCTAssertTrue(focus(app, on: tile), "the \(scene) tile takes the focus")
    XCUIRemote.shared.press(.select)
  }

  @MainActor private func playToTheEnd(level: String, scene: String) {
    let app = launch()
    let play = app.buttons["tv-play-computer"].firstMatch
    XCTAssertTrue(play.waitForExistence(timeout: 30))
    shot(app, "\(level)-start")
    guard open(app, play, expect: app.buttons["level-\(level)"].firstMatch) else { return XCTFail("PLAY opens the scene picker") }
    pick(app, scene: scene, level: level)
    let meter = app.otherElements["tv-meter"].firstMatch
    guard meter.waitForExistence(timeout: 20) else { return XCTFail("the match waits for the click") }
    XCTAssertTrue(app.staticTexts["Turn 1 · baton 1 of 1"].exists)

    let again = app.staticTexts["Click to play again · Menu for the start"]
    let end = Date().addingTimeInterval(30 * 60)
    var presses = 0
    var lastShot = Date.distantPast
    while !again.exists, Date() < end, !play.exists {
      // a click moves on whatever the match is doing: THROW, POWER, RELEASE, a flight or
      // the bot's turn skipped
      XCUIRemote.shared.press(.select)
      presses += 1
      RunLoop.current.run(until: Date().addingTimeInterval(0.25))
      if Date().timeIntervalSince(lastShot) > 4 {
        lastShot = Date()
        shot(app, "\(level)-\(String(format: "%04d", presses))")
        XCTAssertFalse(errorShown(app), "no error in the \(level) match")
      }
    }
    XCTAssertTrue(again.exists, "the \(level) match ends within 30 minutes (\(presses) presses)")
    let wins = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' wins'")).firstMatch
    XCTAssertTrue(wins.exists, "the end names a winner")
    // the bot is its level's, never the match's own "Computer" (SeatWords.shown)
    let computer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Computer'")).firstMatch
    XCTAssertFalse(computer.exists, computer.exists ? computer.label : "")
    shot(app, "\(level)-end")

    // a click plays again on the same pitch, Menu goes to the start
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.staticTexts["Turn 1 · baton 1 of 1"].waitForExistence(timeout: 10), "a click plays again")
    XCUIRemote.shared.press(.menu)
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(play.waitForExistence(timeout: 10), "back at the start")
    app.terminate()
  }

  /// An engine or app error said on the play screen (`TVPlay.message`).
  @MainActor private func errorShown(_ app: XCUIApplication) -> Bool {
    app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'rror'")).firstMatch.exists
  }

  @MainActor private func shot(_ app: XCUIApplication, _ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TV_SHOTS"] else { return }
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appending(path: name + ".png"))
  }
}

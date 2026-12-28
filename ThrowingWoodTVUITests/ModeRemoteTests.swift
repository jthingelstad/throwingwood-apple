import XCTest

/// Each mode from Home with Select alone, no arrow first. A race's countdown and every baton
/// in the air leave Menu with the focus, and the board has to have it back for the next throw.
@MainActor final class ModeRemoteTests: XCTestCase {
  func testKingRaceThrowsWithSelect() throws { try play("speed", "kingrace") }
  func testKubb99ThrowsWithSelect() throws { try play("speed", "many") }
  func testBaseballWhenYouWinTheOpeningThrow() throws { try play("baseball", "baseball", opening: "won") }
  func testBaseballWhenYouLoseTheOpeningThrow() throws { try play("baseball", "baseball", opening: "lost") }
  func testPowerThrowsWithSelect() throws { try play("power", "power") }

  // Each card after a throw, while the board still has the remote: the saved games are one
  // throw away from it (RemoteSavesTests writes and checks them).
  func testBaseballsEndCard() throws {
    let app = try resumed("baseball", "baseball", "baseball-end")
    throwOnce(app)
    ended(app, press: app.buttons["hand.again"])
    XCTAssertTrue(ready(app), "the next game")
  }
  func testPowersEndCard() throws {
    let app = try resumed("power", "power", "power-end")
    throwOnce(app)
    ended(app, press: app.buttons["Home"])
    XCTAssertTrue(app.buttons["tv-modes-now"].waitForExistence(timeout: 30), "Home")
  }
  func testAutoAll() throws { try foot("power-raise", "AUTO ALL") }

  /// The raising is over and one kubb, out twice, is left to put down.
  func testPlace() throws {
    let app = try resumed("power", "power", "power-place")
    let all = app.buttons["AUTO ALL"], place = app.buttons["PLACE"]
    XCTAssertTrue(all.waitForExistence(timeout: 30), "AUTO ALL")
    reach(app, all, "AUTO ALL")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(place.waitForExistence(timeout: 60), "PLACE")
    reach(app, place, "PLACE")
    XCUIRemote.shared.press(.select)
    // the bot's turn is next, and takes minutes on a busy machine: its start says the kubb was put down
    XCTAssertTrue(place.waitForNonExistence(timeout: 20), "PLACE was pressed")
    XCTAssertTrue(app.buttons["SKIP"].waitForExistence(timeout: 30), "the bot's turn after PLACE")
  }

  func testPowersMoves() throws {
    let app = try resumed("power", "power", "power-moves")
    XCTAssertTrue(ready(app))
    XCUIRemote.shared.press(.menu)
    let power = app.buttons["Power"]
    XCTAssertTrue(power.waitForExistence(timeout: 10))
    reach(app, power, "Power, on the pause card")
    XCUIRemote.shared.press(.select)
    let move = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hand.buy.' AND enabled == true")).firstMatch
    XCTAssertTrue(move.waitForExistence(timeout: 10))
    reach(app, move, "a move")
    let back = app.buttons["Back"]
    reach(app, back, "Back")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(ready(app), "after the moves")
  }

  func testThePauseCardsButtons() throws {
    let app = try resumed("power", "power", "power-moves")
    XCTAssertTrue(ready(app))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.buttons["hand.close"].waitForExistence(timeout: 10))
    for (button, name) in [(app.buttons["hand.resign"], "RESIGN"), (app.buttons["hand.close"], "Close"), (app.buttons["Continue"], "Continue")] {
      reach(app, button, name)
    }
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(ready(app), "after Continue")
    throwOnce(app)
  }

  func testKingRacesEndCard() throws { try resignedRace("kingrace", press: "hand.again") }
  func testKubb99sEndCard() throws { try resignedRace("many", press: "Home") }

  /// RESIGN on the pause card, then the race's end card.
  private func resignedRace(_ mode: String, press: String) throws {
    let app = tvApp()
    try fresh(app, mode)
    open(app, "speed", mode, "start")
    XCTAssertTrue(ready(app))
    XCUIRemote.shared.press(.menu)
    let resign = app.buttons["hand.resign"]
    XCTAssertTrue(resign.waitForExistence(timeout: 10))
    reach(app, resign, "RESIGN")
    XCUIRemote.shared.press(.select)
    let sure = app.buttons["hand.resign.yes"]
    XCTAssertTrue(sure.waitForExistence(timeout: 10), "RESIGN asks first")
    reach(app, app.buttons["hand.resign.no"], "KEEP PLAYING")
    reach(app, sure, "RESIGN, asked")
    XCUIRemote.shared.press(.select)
    ended(app, press: app.buttons[press], within: 330)
    if press == "Home" {
      XCTAssertTrue(app.buttons["tv-modes-now"].waitForExistence(timeout: 30), "Home")
    } else {
      XCTAssertTrue(ready(app), "the next race")
    }
  }

  /// A button at the foot of the pitch, straight after a throw.
  private func foot(_ save: String, _ label: String) throws {
    let app = try resumed("power", "power", save)
    throwOnce(app)
    let button = app.buttons[label]
    XCTAssertTrue(button.waitForExistence(timeout: 90), label)
    reach(app, button, label)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(button.waitForNonExistence(timeout: 20), "\(label) was pressed")
  }

  private func ended(_ app: XCUIApplication, press: XCUIElement, within: Double = 90) {
    XCTAssertTrue(app.descendants(matching: .any)["hand.endTitle"].firstMatch.waitForExistence(timeout: within), "the end card")
    reach(app, app.buttons["hand.again"], "Play again")
    reach(app, app.buttons["Home"], "Home")
    reach(app, press, "the button pressed")
    XCUIRemote.shared.press(.select)
  }

  private func reach(_ app: XCUIApplication, _ target: XCUIElement, _ name: String) {
    let before = focusName(app)
    XCTAssertTrue(focus(app, on: target), "\(name) at \(target.exists ? target.frame : .zero): the focus was on \(before), and is on \(focusName(app))")
  }

  private func ready(_ app: XCUIApplication) -> Bool {
    let board = app.descendants(matching: .any)["hand.board"].firstMatch
    // a bot's whole turn comes first in some of these: six batons, about ten seconds each
    return eventually(150) { board.exists && board.label == "THROW" }
  }

  private func throwOnce(_ app: XCUIApplication) {
    XCTAssertTrue(ready(app))
    let board = app.descendants(matching: .any)["hand.board"].firstMatch
    Thread.sleep(forTimeInterval: 0.5)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(3) { board.exists && ["POWER", "RELEASE"].contains(board.label) }, "Select throws: \(focusName(app))")
    XCTAssertTrue(throwBaton(app), "a baton left the hand")
  }

  /// The app in a saved game of this bundle's, every throw short, or the one that fells the king.
  private func resumed(_ row: String, _ mode: String, _ save: String) throws -> XCUIApplication {
    let app = tvApp()
    app.launchEnvironment["TW_TEST_THROW"] = save == "power-end" ? "best" : "short"
    try fresh(app, mode)
    let folder = try XCTUnwrap(try appFolder(), "the app's folder").appending(path: "Library/Caches/solo-modes")
    let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: save, withExtension: "json"), save)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: file, to: folder.appending(path: mode + ".json"))
    open(app, row, mode, "resume")
    return app
  }

  /// `opening`: who wins Baseball's opening throw (HandGame.testThrow), never left to chance.
  /// A brand-new TV shows the modes locked. The remote reaches one, and Select starts nothing.
  func testANewPlayersModesAreLocked() throws {
    continueAfterFailure = false
    let app = tvApp()
    app.terminate()
    for mode in ["baseball", "kingrace", "many", "power"] { try clear(mode) }  // a saved game keeps its mode open
    // asked already, or the measured lag would count this TV as one from before 4.0
    app.launchArguments = tvPitched + ["-pitch.finishedGame", "NO", "-pitch.handFinished", "NO", "-pitch.throwsMade", "0",
      "-pitch.upgradeAsked", "YES", "-tv.latency", "<real>0.05</real>", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    // on the start screen: its picture keeps the focus and there is no PLAY
    XCTAssertTrue(homeFocus(app), "Kubb's PLAY")
    let now = app.buttons["tv-modes-now"]
    XCTAssertTrue(focus(app, on: now))
    for name in ["Baseball Kubb", "Power Kubb"] {
      XCUIRemote.shared.press(.right)
      XCTAssertTrue(eventually(5) { now.label.hasPrefix(name + ".") }, name)
      XCTAssertTrue(eventually(5) { focused(now, in: app) }, "\(name): the picture has the focus")
      XCTAssertFalse(app.buttons["tv-mode-play"].exists)
    }
    let stage = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    stage.name = "home-tv-locked"
    stage.lifetime = .keepAlways
    add(stage)
    XCUIRemote.shared.press(.left)
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(eventually(5) { now.label.hasPrefix("Kubb.") })
    openModes(app, from: false)
    let locked = app.descendants(matching: .any)["tv-locked-power"].firstMatch
    XCTAssertTrue(locked.waitForExistence(timeout: 30))
    XCTAssertTrue(locked.label.contains("Finish a game of Kubb to open this mode."))
    XCTAssertTrue(focus(app, on: locked))
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "look-locked-tv"
    shot.lifetime = .keepAlways
    add(shot)
    XCUIRemote.shared.press(.select)
    XCTAssertFalse(app.descendants(matching: .any)["hand.start"].firstMatch.waitForExistence(timeout: 3))
    XCTAssertTrue(locked.exists)
    XCTAssertFalse(app.descendants(matching: .any)["tv-power"].firstMatch.exists)
  }

  private func play(_ row: String, _ mode: String, opening: String? = nil) throws {
    continueAfterFailure = false
    let app = tvApp()
    app.launchEnvironment["TW_TEST_THROW"] = opening ?? "short"
    try fresh(app, mode)
    open(app, row, mode, "start")
    throwsOnSelect(app, "a new game", asked: opening.map { $0 == "won" } ?? false)
    // Menu opens the pause card and closes it: the focus comes back from the card too.
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.buttons["hand.close"].waitForExistence(timeout: 10))
    XCUIRemote.shared.press(.menu)
    throwsOnSelect(app, "after the pause card")
    app.terminate()
    open(app, row, mode, "resume")
    throwsOnSelect(app, "a saved game")
  }

  private func fresh(_ app: XCUIApplication, _ mode: String) throws {
    continueAfterFailure = false
    app.terminate()
    try clear(mode)
    // the other Speed game kept is what Speed would open on, in place of the pick
    if mode == "many" || mode == "kingrace" { try clear(mode == "many" ? "kingrace" : "many") }
  }

  /// The list of every mode, by a Select on the shown one's picture.
  private func openModes(_ app: XCUIApplication, from start: Bool = true) {
    let now = app.buttons["tv-modes-now"]
    if start { XCTAssertTrue(homeFocus(app), "PLAY ON THIS TV has the focus") }
    XCTAssertTrue(now.waitForExistence(timeout: 30), "the modes")
    XCTAssertTrue(focus(app, on: now), "the picture takes the focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any)["tv-modes-all"].firstMatch.waitForExistence(timeout: 10))
  }

  private func clear(_ mode: String) throws {
    guard let kept = try appFolder()?.appending(path: "Library/Caches/solo-modes/\(mode).json") else { return }
    try? FileManager.default.removeItem(at: kept)
  }

  /// The simulator's folder for the app, where a game left by an earlier run may be kept.
  private func appFolder() throws -> URL? {
    var here = URL(filePath: NSHomeDirectory())
    while here.lastPathComponent != "Application", here.path != "/" { here.deleteLastPathComponent() }
    return try FileManager.default.contentsOfDirectory(at: here, includingPropertiesForKeys: nil).first {
      NSDictionary(contentsOf: $0.appending(path: ".com.apple.mobile_container_manager.metadata.plist"))?["MCMMetadataIdentifier"]
        as? String == "com.throwingwood.app"
    }
  }

  private func open(_ app: XCUIApplication, _ row: String, _ mode: String, _ button: String) {
    // measured already, so a mode opens on its game, not the latency check; and a game
    // finished, or a new TV would not list the modes yet
    app.launchArguments = tvPitched + ["-pitch.finishedGame", "YES", "-tv.latency", "<real>0.05</real>", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    openModes(app)
    var way = [(app.buttons["tv-" + row], row), (app.buttons["tv-mode-play"], "PLAY")]
    // Speed's new game is picked, and picking it starts it
    way.append(row == "speed" && button == "start" ? (app.buttons["hand.game." + mode], mode) : (app.buttons["hand." + button], button))
    for (target, name) in way {
      XCTAssertTrue(target.waitForExistence(timeout: 30), name)
      reach(app, target, name)
      XCUIRemote.shared.press(.select)
    }
  }

  /// Two batons, so that one has been in the air before the second.
  /// `asked`: the first of them wins Baseball's opening throw, and the card has to come.
  private func throwsOnSelect(_ app: XCUIApplication, _ when: String, asked: Bool = false) {
    let board = app.descendants(matching: .any)["hand.board"].firstMatch
    for baton in 1...2 {
      // the winner of Baseball's opening throw is asked when to bat
      let bat = app.buttons["hand.batFirst"]
      let ready = { board.exists && board.label == "THROW" }
      // a saved game can open in the bot's half: its six batons, and a word after each
      let go = app.buttons["hand.half.go"]
      XCTAssertTrue(eventually(150) { ready() || bat.exists || go.exists }, "\(when), baton \(baton)")
      if go.exists {
        // the card between halves starts on the button that goes on
        XCTAssertTrue(eventually(3) { focused(go, in: app) }, "the halves card: \(focusName(app))")
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(eventually(60) { ready() || bat.exists }, "\(when), baton \(baton), after the card")
      }
      XCTAssertEqual(bat.exists, asked && baton == 2, "the choice: \(when), baton \(baton)")
      if bat.exists {
        reach(app, bat, "Bat first")
        reach(app, app.buttons["hand.batLast"], "Bat last")
        // the pause card over it takes the focus, and gives it back
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(app.buttons["hand.close"].waitForExistence(timeout: 10))
        reach(app, app.buttons["hand.close"], "Close, on the pause card")
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(bat.waitForExistence(timeout: 10))
        reach(app, bat, "Bat first, after the pause card")
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(eventually(60, ready), "\(when), baton \(baton), after the choice")
      }
      // the focus follows the board a moment after the button shows
      Thread.sleep(forTimeInterval: 0.5)
      // A simulator that stalls can read the label after the swing has run out and the board
      // is back at THROW. Without the focus no press ever starts one, so three tries tell.
      var swinging = false
      for _ in 0..<3 where !swinging {
        XCUIRemote.shared.press(.select)
        swinging = eventually(2) { board.exists && ["POWER", "RELEASE"].contains(board.label) }
      }
      XCTAssertTrue(swinging, "Select throws: \(when), baton \(baton)")
      XCTAssertTrue(throwBaton(app), "a baton left the hand: \(when), baton \(baton)")
    }
  }
}

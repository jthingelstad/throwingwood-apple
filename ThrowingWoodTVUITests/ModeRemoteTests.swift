import XCTest

/// Each mode from Home with Select alone, no arrow first. A race's countdown and every baton
/// in the air leave Menu with the focus, and the board has to have it back for the next throw.
@MainActor final class ModeRemoteTests: XCTestCase {
  func testKingRaceThrowsWithSelect() throws { try play("Speed", "kingrace") }
  func testKubb99ThrowsWithSelect() throws { try play("Speed", "many") }
  func testBaseballThrowsWithSelect() throws { try play("Baseball", "baseball") }
  func testPowerThrowsWithSelect() throws { try play("Power", "power") }

  private func play(_ row: String, _ mode: String) throws {
    continueAfterFailure = false
    let app = tvApp()
    app.terminate()
    if let kept = try appFolder()?.appending(path: "Library/Caches/solo-modes/\(mode).json") {
      try? FileManager.default.removeItem(at: kept)
    }
    open(app, row, mode, "start")
    throwsOnSelect(app, "a new game")
    // Menu opens the pause card and closes it: the focus comes back from the card too.
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.buttons["hand.close"].waitForExistence(timeout: 10))
    XCUIRemote.shared.press(.menu)
    throwsOnSelect(app, "after the pause card")
    app.terminate()
    open(app, row, mode, "resume")
    throwsOnSelect(app, "a saved game")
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
    app.launchArguments = ["-pitch.finishedGame", "YES", "-tv.latency", "<real>0.05</real>", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    var way = [(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch, row)]
    if row == "Speed" { way.append((app.buttons["hand.mode." + mode], mode)) }
    way.append((app.buttons["hand." + button], button))
    for (target, name) in way {
      XCTAssertTrue(target.waitForExistence(timeout: 30), name)
      XCTAssertTrue(focus(app, on: target), name)
      XCUIRemote.shared.press(.select)
    }
  }

  /// Two batons, so that one has been in the air before the second.
  private func throwsOnSelect(_ app: XCUIApplication, _ when: String) {
    let board = app.descendants(matching: .any)["hand.board"].firstMatch
    for baton in 1...2 {
      // the winner of Baseball's opening throw is asked when to bat
      let bat = app.buttons["hand.batFirst"]
      let ready = { board.exists && board.label == "THROW" }
      XCTAssertTrue(eventually(60) { ready() || bat.exists }, "\(when), baton \(baton)")
      if bat.exists {
        XCTAssertTrue(focus(app, on: bat), "Bat first")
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
      Thread.sleep(forTimeInterval: 0.6)
      XCUIRemote.shared.press(.select)
      Thread.sleep(forTimeInterval: 0.4)
      XCUIRemote.shared.press(.select)
    }
  }
}

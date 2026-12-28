import XCTest
// ci-screens: ModeGamesTab, HomeShell, ModeGames

/// The Games tab in Pitches' place while a game mode is picked: nothing yet, a game to
/// finish and its count, one finished with its replay, and the account's with other people
/// (`MODE_GAMES_REVIEW`). Every service points at port 1, so nothing leaves the simulator.
@MainActor final class ModeGamesTests: XCTestCase {
  private let app = XCUIApplication()

  private func start(_ mode: String, account: Bool = false, games: String? = nil, broken: String? = nil, language: String = "en") {
    continueAfterFailure = false
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(\(language))",
      "-home.modeLevels", "{}"] // no bot picked, whatever an earlier test chose
    app.launchEnvironment["SOCIAL"] = account ? "accounts,badges,chips,emotes,pitches" : "accounts"
    app.launchEnvironment["HOME_MODE"] = mode
    app.launchEnvironment["MODE_SAVES_REVIEW"] = UUID().uuidString
    app.launchEnvironment["MODE_SAVES_BROKEN"] = broken
    // a session another test left on the device would look for that player's games
    app.launchEnvironment["REVIEW_SESSION"] = "none"
    app.launchEnvironment["MODE_GAMES_REVIEW"] = games
    if account {
      app.launchEnvironment["REVIEW_ACCOUNT"] = "Pine Otter"
      app.launchEnvironment["CHIPS_REVIEW"] = "1"
      app.launchEnvironment["REVIEW_MODE_BADGES"] = "1"
    }
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    XCTAssertTrue(control("modes-now").waitForExistence(timeout: 16))
  }

  private func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
  private func tap(_ id: String, wait: TimeInterval = 12) {
    XCTAssertTrue(control(id).waitForExistence(timeout: wait), id)
    for _ in 0..<6 where !control(id).isHittable { app.swipeUp(velocity: .slow) }
    control(id).tap()
  }
  private var rows: [XCUIElement] { app.descendants(matching: .any).matching(identifier: "mode-game").allElementsBoundByIndex }

  private func picture(_ name: String) {
    Thread.sleep(forTimeInterval: 1)
    let shot = XCUIScreen.main.screenshot()
    let kept = XCTAttachment(screenshot: shot)
    kept.name = name
    kept.lifetime = .keepAlways
    add(kept)
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "phone"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).\(device).png"))
  }

  /// Out of the game on the screen by its menu, to Home.
  private func close() {
    tap("hand.menu", wait: 20)
    tap("hand.close")
  }
  private func resign() {
    tap("hand.menu", wait: 20)
    tap("hand.resign")
    tap("hand.resign.yes")
    XCTAssertTrue(control("hand.endTitle").waitForExistence(timeout: 30))
  }
  /// A mode's games: the Pitches tab, and YOUR GAMES at the foot of its list.
  private func games() {
    tap("tab-pitches")
    let button = control("home-games")
    XCTAssertTrue(button.waitForExistence(timeout: 12))
    for _ in 0..<8 where !button.isHittable { app.swipeUp(velocity: .slow) }
    button.tap()
  }
  private func home() {
    let button = app.buttons.matching(NSPredicate(format: "label ==[c] 'home'")).firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: 12))
    for _ in 0..<6 where !button.isHittable { app.swipeUp(velocity: .slow) }
    button.tap()
    // out of a race the others are still in, it goes once they have finished
    XCTAssertTrue(control("hand.endTitle").waitForNonExistence(timeout: 300), "the others finish the race")
  }

  func testWithNoGamesItSaysSoAndItsButtonPlays() {
    start("kubb")
    XCTAssertTrue(control("tab-pitches").exists)
    control("modes-next").tap()
    XCTAssertTrue(control("tab-pitches").waitForExistence(timeout: 5), "every mode has Pitches")
    XCTAssertEqual(control("tab-pitches").label, "Pitches")
    games()
    XCTAssertEqual(control("games-none").label, "No games of Baseball Kubb yet.")
    XCTAssertFalse(control("mode-notices").exists, "a guest has none to turn on")
    picture("games-empty-baseball")
    tap("games-play")
    XCTAssertTrue(control("hand.start").waitForExistence(timeout: 20))
  }

  func testAGameToFinishThenFinishedAndItsReplay() {
    start("power")
    tap("mode-play")
    tap("hand.start", wait: 20)
    close()
    XCTAssertTrue(control("tab-pitches").waitForExistence(timeout: 12))
    let one = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Pitches: 1 to finish'"), object: control("tab-pitches"))
    XCTAssertEqual(XCTWaiter.wait(for: [one], timeout: 5), .completed, control("tab-pitches").label)
    picture("home-power-waiting")
    games()
    XCTAssertTrue(control("games-open").waitForExistence(timeout: 5))
    XCTAssertFalse(control("games-done").exists)
    XCTAssertTrue(rows[0].label.contains("You vs Beginner Bot") && rows[0].label.contains("RESUME"), rows[0].label)
    picture("games-to-finish")
    rows[0].tap()
    XCTAssertTrue(control("hand.menu").waitForExistence(timeout: 20), "straight into the game")
    XCTAssertFalse(control("hand.resume").exists)
    resign()
    home()
    // HOME is Home, as the web's; the games are under Pitches
    XCTAssertTrue(control("mode-play").waitForExistence(timeout: 12))
    games()
    XCTAssertTrue(control("games-done").waitForExistence(timeout: 12))
    XCTAssertFalse(control("games-open").exists)
    XCTAssertTrue(rows[0].label.contains("You lost") && rows[0].label.contains("REPLAY"), rows[0].label)
    picture("games-finished")
    replayAndBack()
  }

  /// A guest's finished Kubb 99 is played again from Games (Codex on pull request 494).
  func testAGuestsKubb99HasItsReplay() {
    start("speed")
    tap("mode-play")
    tap("hand.game.many", wait: 20)
    resign()
    home()
    games()
    XCTAssertTrue(control("games-done").waitForExistence(timeout: 12))
    XCTAssertTrue(rows[0].label.contains("You vs 7 Beginner Bots"), rows[0].label)
    picture("games-kubb99")
    replayAndBack()
  }

  private func replayAndBack() {
    rows[0].tap()
    let next = control("replay-next")
    XCTAssertTrue(next.waitForExistence(timeout: 20), "the replay's controls")
    XCTAssertEqual(app.alerts.count, 0)
    picture("games-replay")
    control("replay-close").tap()
    XCTAssertTrue(control("games-done").waitForExistence(timeout: 12), "back on Games")
    XCTAssertFalse(control("hand.exit").exists)
  }

  /// A kept game that cannot go on opens on the card that says so, never on a new game.
  func testAGameThatCannotGoOnSaysWhy() {
    start("power", broken: "power")
    games()
    XCTAssertTrue(control("games-open").waitForExistence(timeout: 5))
    rows[0].tap()
    XCTAssertTrue(app.staticTexts["This game can't go on"].waitForExistence(timeout: 20))
    XCTAssertTrue(control("hand.fresh").exists)
    XCTAssertFalse(control("hand.menu").exists, "no game was begun")
    picture("games-cannot-go-on")
  }

  /// The account's games with other people, its pitch nobody has come to, and the notices.
  func testTheAccountsGamesAndTheNotices() {
    start("baseball", account: true, games: Self.listed)
    XCTAssertTrue(control("tab-pitches").waitForExistence(timeout: 12))
    let two = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Pitches: 1 to finish'"), object: control("tab-pitches"))
    XCTAssertEqual(XCTWaiter.wait(for: [two], timeout: 8), .completed, control("tab-pitches").label)
    // the mode's own day of chips, on its card
    XCTAssertEqual(control("look-chipline").label, "2 more chip games today")
    picture("home-baseball-waiting")
    games()
    XCTAssertTrue(control("games-open").waitForExistence(timeout: 5))
    XCTAssertEqual(rows.count, 5)
    let labels = rows.map(\.label)
    for (row, words) in zip(labels, ["Brave Birch", "Quiet Elm's turn", "Waiting for a friend", "You won · 9 innings", "Club Bot"]) {
      XCTAssertTrue(row.contains(words), "\(row): \(words)")
    }
    XCTAssertTrue(control("mode-notices").exists)
    XCTAssertTrue(control("mode-notices-set").exists)
    picture("games-with-games")
  }

  func testTheAccountsGamesInGerman() throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] == nil, "a picture, on request")
    start("baseball", account: true, games: Self.listed, language: "de")
    games()
    XCTAssertTrue(control("games-open").waitForExistence(timeout: 5))
    picture("games-with-games-de")
  }

  private static let listed: String = {
    func game(_ code: String, _ n: Int, at: Int, _ name: String, _ more: String) -> String {
      #"{"variant":"baseball","n":\#(n),"at":\#(at),"side":"A","pitch":{"code":"\#(code)","faded":false},"vs":[{"name":"\#(name)"}],\#(more)}"#
    }
    let day = 86_400_000, now = 1_798_100_000_000
    return #"{"baseball":{"games":["# + [
      game("k7mpq2rstwxy", 2, at: now, "Brave Birch", #""over":false,"turn":"A","won":null"#),
      game("m7mpq2rstwxy", 1, at: now - day, "Quiet Elm", #""over":false,"turn":"B","won":null"#),
      game("n7mpq2rstwxy", 3, at: now - 4 * day, "Tall Pine", #""over":true,"turn":null,"won":true,"options":{"innings":9}"#),
      #"{"variant":"baseball","id":"g1","n":null,"pitch":null,"over":true,"at":\#(now - 5 * day),"won":false,"vs":[{"bot":"club"}]}"#,
    ].joined(separator: ",") + #"],"pitches":[{"code":"p7mpq2rstwxy","made":\#(now - 2 * day),"games":0,"faded":null}]}}"#
  }()
}

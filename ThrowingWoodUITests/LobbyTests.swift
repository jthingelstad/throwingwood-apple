import XCTest
// ci-screens: LobbySheets PitchLobby

/// The pitch lobby as the web's 3.1 draws it (lobby.jsx): seats as cards under Us and
/// Them, one pill of facts, one pitch menu, a centred card for every seat, PLAY for the
/// host, READY for everyone else, and the host's Sides on the options card. Invented players and bots (`LobbyReview`). It needs a pitch server on this Mac: the web's
/// `npm run dev` in backend/pitch-server (127.0.0.1:8797), named on the xcodebuild line
/// with `TEST_RUNNER_PITCH_DEV_PORT=8797`; without one it is skipped. The api uses port 1
/// except for the loopback opponent's fixture. `TEST_RUNNER_TW_SHOTS_DIR=<folder>`
/// also saves the pictures.
@MainActor final class LobbyTests: XCTestCase {
  private func launch(_ env: [String: String] = [:], reviewSeats: Bool = true) throws -> XCUIApplication {
    let port = ProcessInfo.processInfo.environment["PITCH_DEV_PORT"] ?? ""
    try XCTSkipIf(port.isEmpty, "no local pitch server")
    let app = XCUIApplication()
    app.launchEnvironment["SOCIAL"] = "accounts,pitches"
    app.launchEnvironment["REVIEW_ACCOUNT"] = "Marta Lindqvist"
    app.launchEnvironment["PITCH_DEV_PORT"] = port
    app.launchEnvironment["API_DEV_PORT"] = "1"
    app.launchEnvironment["REELS_DEV_PORT"] = "1"
    app.launchEnvironment["ONLINE_REVIEW"] = "host"
    if reviewSeats { app.launchEnvironment["LOBBY_REVIEW"] = "seats" }
    // a fresh pitch each run, so the review's bots are seated once
    let abc = Array("23456789bcdfghjkmnpqrstvwxz")
    app.launchEnvironment["PITCH_CODE"] = "k7m2q4rs" + String((0..<4).map { _ in abc.randomElement()! })
    for (k, v) in env { app.launchEnvironment[k] = v }
    app.launch()
    return app
  }

  private func save(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
    let file = "\(dir)/\(device.replacingOccurrences(of: " ", with: "-"))-\(name).png"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: file))
  }

  private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  /// A seat card by the name it starts with (its label adds the line under it).
  private func seat(_ app: XCUIApplication, _ name: String) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "identifier == 'seat-person' AND label BEGINSWITH %@", name)).firstMatch
  }

  /// Wait until `ok` holds, a little at a time.
  private func eventually(_ seconds: Double = 15, _ ok: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
      if ok() { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.3))
    }
    return ok()
  }

  private func close(_ app: XCUIApplication, _ card: String) {
    app.buttons["\(card)-close"].firstMatch.tap()
    XCTAssertTrue(eventually(5) { !any(app, card).exists }, "\(card) closes")
  }

  /// tools/ios-pitch-rewards.mjs supplies a real browser opponent. It will
  /// resign only after this app has asked for the pre-match badge counts.
  func testFirstOnlineWinUsesTheStartingBadgeCounts() throws {
    let env = ProcessInfo.processInfo.environment
    guard let code = env["REWARD_PITCH"], let api = env["REWARD_API_PORT"] else {
      throw XCTSkip("needs the local browser opponent")
    }
    let review = [
      "PITCH_CODE": code, "API_DEV_PORT": api, "SOCIAL": "accounts,pitches,badges,chips",
      "ONLINE_REVIEW": "guest",
    ]
    var app = try launch(review, reviewSeats: false)
    continueAfterFailure = false
    let welcome = app.buttons["welcome-join"]
    XCTAssertTrue(welcome.waitForExistence(timeout: 15))
    welcome.tap()
    let seat = app.buttons["seat-open-B"].firstMatch
    XCTAssertTrue(seat.waitForExistence(timeout: 20))
    seat.tap()
    app.buttons["join-B"].tap()
    XCTAssertTrue(any(app, "winner").waitForExistence(timeout: 30), "the browser has resigned")
    let winner = app.buttons.matching(
      NSPredicate(format: "identifier == 'end-badge' AND label == 'Winner, Beginner'")).firstMatch
    XCTAssertTrue(winner.waitForExistence(timeout: 12), "the first win earns Beginner")
    XCTAssertFalse(any(app, "end-signin").exists)
    XCTAssertFalse(any(app, "end-chips").exists, "no solo payment on a pitch")
    save("match-ended")
    // opened again after it ended: the same card, with nothing earned a second time
    app.terminate()
    app = try launch(review, reviewSeats: false)
    XCTAssertTrue(any(app, "winner").waitForExistence(timeout: 30), "the finished match is there")
    // the same player comes back (the seat's key is in the keychain, which a signed build has)
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label ==[c] 'You win!'")).firstMatch.exists, "still the winner's own card")
    XCTAssertFalse(app.buttons["end-badge"].firstMatch.waitForExistence(timeout: 8), "its badge was said already")
    XCTAssertFalse(any(app, "end-chips").exists)
    XCTAssertFalse(any(app, "end-signin").exists)
    save("match-opened-again")
  }

  /// The head, the seats under Us and Them, the foot and PLAY.
  func testTheLobbyAsDrawn() throws {
    let app = try launch()
    XCTAssertTrue(any(app, "lobby-pitch-name").waitForExistence(timeout: 20), "the lobby opens")
    XCTAssertTrue(any(app, "lobby-pitch-tag").exists, "the tag in the pill")
    XCTAssertTrue(app.buttons["lobby-home"].exists && app.buttons["lobby-menu"].exists, "Back and the pitch menu")
    XCTAssertTrue(any(app, "team-A-word").exists && any(app, "team-B-word").exists, "Us and Them")
    XCTAssertTrue(eventually { app.buttons.matching(identifier: "seat-bot").count == 2 }, "two bots seated")
    XCTAssertTrue(app.buttons["lobby-you"].exists, "your own seat")
    XCTAssertTrue(seat(app, "Kai Halvorsen").exists, "a player's seat")
    XCTAssertTrue(app.buttons["lobby-start"].exists, "the host's PLAY")
    save("lobby")
    app.swipeUp()
    XCTAssertTrue(any(app, "lobby-game-line").waitForExistence(timeout: 5), "This game's line")
    XCTAssertTrue(app.buttons["watchers"].exists, "Watching, while people watch")
    XCTAssertFalse(app.buttons["you-settings"].exists, "no seat card open")
    save("lobby-foot")
  }

  /// A guest's name changes only in Settings: SETTINGS on their own seat's card.
  func testAGuestReachesSettings() throws {
    let app = try launch(["REVIEW_ACCOUNT": ""])
    XCTAssertTrue(any(app, "lobby-pitch-name").waitForExistence(timeout: 20), "the lobby opens")
    let you = app.buttons["lobby-you"]
    XCTAssertTrue(you.waitForExistence(timeout: 10))
    you.tap()
    let settings = app.buttons["you-settings"]
    XCTAssertTrue(settings.waitForExistence(timeout: 5), "a guest's SETTINGS on their card")
    XCTAssertTrue(any(app, "lobby-opt-throw").exists, "the throw on your card")
    save("card-you-guest")
    settings.tap()
    XCTAssertTrue(any(app, "settings-name-row").waitForExistence(timeout: 5), "Settings opens with the guest's name")
  }

  /// Every seat opens a centred card, and the menu holds the rest.
  func testEachCardOpens() throws {
    let app = try launch()
    XCTAssertTrue(any(app, "lobby-pitch-name").waitForExistence(timeout: 20))
    // a player with a profile: VIEW PROFILE, and the host's move, mute and remove
    let kai = seat(app, "Kai Halvorsen")
    XCTAssertTrue(kai.waitForExistence(timeout: 10))
    kai.tap()
    XCTAssertTrue(app.buttons["lobby-view-profile"].waitForExistence(timeout: 5), "VIEW PROFILE")
    XCTAssertTrue(app.buttons["member-move"].exists && app.buttons["member-kick"].exists, "the host's buttons")
    save("card-player")
    close(app, "lobby-person")
    // a guest: no profile
    let guest = seat(app, "Lucky Birch")
    XCTAssertTrue(guest.waitForExistence(timeout: 5))
    guest.tap()
    XCTAssertTrue(any(app, "lobby-no-profile").waitForExistence(timeout: 5), "a guest has no profile to view")
    XCTAssertFalse(app.buttons["lobby-view-profile"].exists)
    XCTAssertTrue(app.buttons["member-kick"].exists)
    save("card-guest")
    close(app, "lobby-person")
    // your own seat: the throw, the other side, JUST WATCH
    app.buttons["lobby-you"].tap()
    XCTAssertTrue(any(app, "lobby-opt-throw").waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["sit-out"].exists)
    save("card-you")
    close(app, "lobby-you-card")
    // a bot: its level and REMOVE BOT
    XCTAssertTrue(eventually { app.buttons.matching(identifier: "seat-bot").count == 2 })
    app.buttons.matching(identifier: "seat-bot").firstMatch.tap()
    XCTAssertTrue(any(app, "bot-level").waitForExistence(timeout: 5), "the bot's level")
    XCTAssertTrue(app.buttons["seat-remove"].exists)
    save("card-bot")
    close(app, "lobby-bot")
    // A seated host gets no spare seat in a populated lobby. Sit out
    // first to see the available places on both teams.
    XCTAssertFalse(app.buttons["seat-open-A"].exists)
    app.buttons["lobby-you"].tap()
    let sitOut = app.buttons["sit-out"]
    XCTAssertTrue(sitOut.waitForExistence(timeout: 5))
    sitOut.tap()
    let open = app.buttons["seat-open-A"]
    XCTAssertTrue(open.waitForExistence(timeout: 5), "an open seat")
    open.tap()
    XCTAssertTrue(any(app, "lobby-seat-open").waitForExistence(timeout: 5))
    let bots = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'add-computer-'"))
    XCTAssertEqual(bots.count, 3, "a bot at each level")
    save("card-open")
    app.buttons["join-A"].tap()
    XCTAssertTrue(eventually { !app.buttons["seat-open-A"].exists })
    // the watchers
    app.swipeUp()
    app.buttons["watchers"].tap()
    XCTAssertTrue(eventually(5) { app.descendants(matching: .any).matching(identifier: "watcher").count == 3 }, "three watchers")
    save("card-watchers")
    close(app, "watchers-card")
    app.swipeDown()
    // the pitch menu, then the host's options from it
    app.buttons["lobby-menu"].tap()
    XCTAssertTrue(any(app, "lobby-menu-card").waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["share"].exists && app.buttons["lobby-shuffle"].exists, "Share and Shuffle teams")
    save("card-menu")
    app.buttons["lobby-options-open"].tap()
    XCTAssertTrue(any(app, "lobby-options-sheet").waitForExistence(timeout: 5))
    let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'lobby-opt-'"))
    XCTAssertTrue(eventually(5) { rows.count >= 3 }, "the host's options")
    save("card-options")
    app.buttons["lobby-options-done"].tap()
    XCTAssertTrue(eventually(5) { !any(app, "lobby-options-sheet").exists })
  }

  private func openOptions(_ app: XCUIApplication) {
    app.buttons["lobby-menu"].tap()
    XCTAssertTrue(app.buttons["lobby-options-open"].waitForExistence(timeout: 5))
    app.buttons["lobby-options-open"].tap()
    XCTAssertTrue(any(app, "lobby-opt-sides").waitForExistence(timeout: 5), "Sides, the card's first row")
  }
  private func closeOptions(_ app: XCUIApplication) {
    app.buttons["lobby-options-done"].tap()
    XCTAssertTrue(eventually(5) { !any(app, "lobby-options-sheet").exists })
  }
  /// This device on a seat: the host is seated as the pitch opens; anyone else taps one.
  private func sit(_ app: XCUIApplication, _ side: String) {
    if eventually(5, { app.buttons["lobby-you"].exists }) { return }
    let open = app.buttons["seat-open-\(side)"].firstMatch
    XCTAssertTrue(open.waitForExistence(timeout: 10), "a seat to tap")
    open.tap() // a guest joins at once; the host's card has JOIN
    if app.buttons["join-\(side)"].waitForExistence(timeout: 3) { app.buttons["join-\(side)"].tap() }
    let seated = eventually(10) { app.buttons["lobby-you"].exists }
    if !seated { save("lobby-sit-failed") }
    XCTAssertTrue(seated, "seated")
  }

  /// The host's Sides (the web's LOptions board): each side shows that many seats, the
  /// open ones on a side someone sits on keep PLAY off, and "This game" leads with it.
  func testTheHostsSidesAddSeatsAndKeepPlayOff() throws {
    let app = try launch(reviewSeats: false)
    let play = app.buttons["lobby-start"]
    XCTAssertTrue(play.waitForExistence(timeout: 30), "the host's lobby")
    sit(app, "A")
    XCTAssertTrue(eventually { play.isEnabled }, "alone against a bot: PLAY is on")
    XCTAssertEqual(app.buttons.matching(identifier: "seat-open-A").count, 0, "1 v 1: no second seat")
    openOptions(app)
    XCTAssertEqual(app.buttons["1 v 1"].value as? String, "selected, 1 of 4")
    let two = app.buttons["2 v 2"]
    two.tap()
    XCTAssertTrue(eventually(10) { two.value as? String == "selected, 2 of 4" }, "2 v 2 is picked")
    save("lobby-options-sides")
    closeOptions(app)
    XCTAssertTrue(
      eventually(10) {
        app.buttons.matching(identifier: "seat-open-A").count == 1
          && app.buttons.matching(identifier: "seat-open-B").count == 2
      }, "two seats a side")
    XCTAssertFalse(play.isEnabled, "an open seat beside the host keeps PLAY off")
    XCTAssertEqual(any(app, "lobby-hint").label, "1 spot open")
    save("lobby-sides")
    app.swipeUp()
    XCTAssertTrue(any(app, "lobby-game-line").waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["lobby-game-read"].label.contains("2 v 2 · "), "This game leads with the Sides")
    app.swipeDown()
    // back to 1 v 1: the seat goes and PLAY is on again
    openOptions(app)
    app.buttons["1 v 1"].tap()
    closeOptions(app)
    XCTAssertTrue(eventually(10) { play.isEnabled && !app.buttons["seat-open-A"].exists })
  }

  /// A side already larger than a choice turns that choice off (the review's five on Us).
  func testSidesSmallerThanASideAreOff() throws {
    let app = try launch(["LOBBY_REVIEW": "options"])
    XCTAssertTrue(any(app, "lobby-opt-sides").waitForExistence(timeout: 30))
    XCTAssertTrue(eventually { app.buttons["6 v 6"].isEnabled && !app.buttons["3 v 3"].isEnabled })
    XCTAssertFalse(app.buttons["2 v 2"].isEnabled)
    save("card-options-sides-off")
  }

  /// READY (the web's LGuest board), for everyone but the host: off without a seat,
  /// marigold with one, "READY ✓" once pressed, and the pitch tells everyone. The host
  /// here is a second player this test puts on the local pitch server itself.
  func testAGuestPressesReady() throws {
    let port = ProcessInfo.processInfo.environment["PITCH_DEV_PORT"] ?? ""
    try XCTSkipIf(port.isEmpty, "no local pitch server")
    let abc = Array("23456789bcdfghjkmnpqrstvwxz")
    let code = "k7m2q4rs" + String((0..<4).map { _ in abc.randomElement()! })
    // this device makes the pitch and goes; the other player comes and becomes its host
    var app = try launch(["PITCH_CODE": code], reviewSeats: false)
    XCTAssertTrue(app.buttons["lobby-start"].waitForExistence(timeout: 30), "the pitch is made")
    sit(app, "A")
    app.terminate()
    let other = LoopbackPlayer(port: port, code: code)
    defer { other.leave() }
    XCTAssertTrue(eventually(45) { other.host == other.id }, "the host passes to the player who stayed")
    app = try launch(["PITCH_CODE": code, "ONLINE_REVIEW": "guest"], reviewSeats: false)
    let welcome = app.buttons["welcome-join"]
    let ready = app.buttons["lobby-ready"]
    XCTAssertTrue(eventually(30) { welcome.exists || ready.exists }, "the pitch opens")
    if welcome.exists { welcome.tap() }
    XCTAssertTrue(ready.waitForExistence(timeout: 20), "READY, not PLAY, for a guest")
    XCTAssertFalse(app.buttons["lobby-start"].exists)
    if !app.buttons["lobby-you"].exists {
      XCTAssertFalse(ready.isEnabled, "off without a seat")
      save("lobby-guest-no-seat")
    }
    sit(app, "B")
    XCTAssertTrue(eventually(10) { ready.isEnabled }, "on with a seat")
    XCTAssertTrue(any(app, "waiting").label.hasSuffix(" starts the game"), "the guest's line names the host")
    save("lobby-guest")
    ready.tap()
    XCTAssertTrue(eventually(10) { ready.value as? String == "ready" }, "pressed")
    XCTAssertTrue(eventually(10) { other.someoneReady == true }, "the pitch tells the others")
    XCTAssertTrue(app.buttons["lobby-you"].label.contains("ready"), "on your seat")
    RunLoop.current.run(until: Date().addingTimeInterval(0.8))  // the button's change has finished
    save("lobby-guest-ready")
    ready.tap()
    XCTAssertTrue(eventually(10) { other.someoneReady == false && ready.value as? String != "ready" }, "and off again")
    // a READY left on goes with the seat
    ready.tap()
    XCTAssertTrue(eventually(10) { other.someoneReady == true })
    app.buttons["lobby-you"].tap()
    XCTAssertTrue(app.buttons["sit-out"].waitForExistence(timeout: 5))
    app.buttons["sit-out"].tap()
    XCTAssertTrue(eventually(10) { other.someoneReady == false && !ready.isEnabled }, "off with the seat")
    save("lobby-guest-no-seat")
  }
}

/// A second player on the local pitch server (127.0.0.1 only), from the test itself: it
/// joins, says it carries the engines the app's own member announced (never typed here),
/// stays, and keeps what the pitch says of the host and of the others' `me.ready`.
final class LoopbackPlayer: @unchecked Sendable {
  let id = "rv" + String((0..<14).map { _ in "23456789bcdfghjkmnpqrstvwxz".randomElement()! })
  private let task: URLSessionWebSocketTask
  private let lock = NSLock()
  private var hostNow: String?
  private var readyNow: Bool?

  init(port: String, code: String) {
    task = URLSession(configuration: .ephemeral).webSocketTask(
      with: URL(string: "ws://127.0.0.1:\(port)/ws?pitch=\(code)")!)
    task.resume()
    send(["t": "join", "member": id, "role": "player", "me": ["name": "Lucky Larch"], "rev": 3])
    listen()
  }
  /// The pitch's host, as last said.
  var host: String? { lock.withLock { hostNow } }
  /// Whether the last member the pitch spoke of (not this one) has `me.ready`.
  var someoneReady: Bool? { lock.withLock { readyNow } }
  func leave() {
    send(["t": "leave"])
    task.cancel(with: .normalClosure, reason: nil)
  }
  private func send(_ fields: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: fields) else { return }
    task.send(.string(String(decoding: data, as: UTF8.self))) { _ in }
  }
  private func listen() {
    task.receive { [weak self] result in
      guard let self, case .success(let message) = result else { return }
      if case .string(let text) = message,
        let frame = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
      {
        if frame["t"] as? String == "joined", let members = frame["members"] as? [[String: Any]],
          let theirs = members.compactMap({ $0["id"] as? String == self.id ? nil : $0["me"] as? [String: Any] })
            .first(where: { $0["engine"] != nil })
        {
          self.send(["t": "me", "me": theirs.filter { $0.key.hasPrefix("engine") || $0.key == "features" }])
        }
        self.lock.withLock {
          if frame["host"] != nil { self.hostNow = frame["host"] as? String }
          if frame["t"] as? String == "member", let member = frame["member"] as? [String: Any],
            member["id"] as? String != self.id
          {
            self.readyNow = (member["me"] as? [String: Any])?["ready"] as? Bool ?? false
          }
        }
      }
      self.listen()
    }
  }
}

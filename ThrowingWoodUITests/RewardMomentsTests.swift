import Network
import XCTest
// ci-screens: HomeShell PushAlerts

/// What a player is told around a game: a mode's end card (its chips and badges, or the
/// guest's strip), the chips on Home afterwards, and an alert that starts the app. An api
/// on 127.0.0.1 answers; the pitch server is port 1, so nothing leaves the simulator.
/// `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the xcodebuild line also saves the pictures.
@MainActor final class RewardMomentsTests: XCTestCase {
  /// The api: the first answer whose key begins the request, after its wait.
  private final class Api: @unchecked Sendable {
    let listener: NWListener
    private let lock = NSLock()
    private var played = false
    private var seen: [String] = []
    var asked: [String] { lock.withLock { seen } }
    var port: String { String(listener.port!.rawValue) }

    init(accountWait: Double = 0) throws {
      let parameters = NWParameters.tcp
      parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
      listener = try NWListener(using: parameters)
      listener.newConnectionHandler = { [weak self] connection in
        connection.start(queue: .global())
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, _ in
          guard let self else { return connection.cancel() }
          let request = String(decoding: data ?? Data(), as: UTF8.self)
          let body = Data(self.answer(request).utf8)
          let head = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
          let wait = request.hasPrefix("GET /api/account ") ? accountWait : 0
          DispatchQueue.global().asyncAfter(deadline: .now() + wait) {
            connection.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
          }
        }
      }
    }

    private func answer(_ request: String) -> String {
      let line = request.prefix { $0 != "\r" }
      let played = lock.withLock {
        seen.append(String(line))
        if line.hasPrefix("POST /api/game ") { self.played = true }
        return self.played
      }
      let now = Int(Date().timeIntervalSince1970 * 1000)
      if line.hasPrefix("POST /api/game ") { return #"{"ok":true,"id":"g1"}"# }
      let lost =
        #"{"id":"g1","variant":"power","over":true,"at":\#(now),"won":false,"checked":true,"chips":20,"badges":[{"id":"firstSwing","level":"beginner"},{"id":"combo","level":"club"}]}"#
      if line.hasPrefix("GET /api/account/games?variant=power"), played { return #"{"games":[\#(lost)]}"# }
      // the one game an end card waits for
      if line.hasPrefix("POST /api/account/games/match "), played { return #"{"game":\#(lost)}"# }
      if line.hasPrefix("GET /api/account/badges?variant=any") {
        return """
          {"groups":[{"id":"power","name":"Power Kubb"}],"badges":[
            {"id":"firstSwing","group":"power","name":"Shopper","words":"Buy moves.","levels":{"beginner":1,"club":20,"pro":90},"count":1,"level":"beginner"},
            {"id":"combo","group":"power","name":"Full charge","words":"Fill the meter.","levels":{"beginner":1,"club":5,"pro":50},"count":5,"level":"club"}]}
          """
      }
      if line.hasPrefix("GET /api/account/chips?variant=any") {
        let recent = played
          ? #"[{"at":\#(now),"kind":"match","variant":"power","amount":20,"parts":{"played":20},"opponent":"club","won":false,"standing":null}]"# : "[]"
        return #"{"balance":\#(played ? 120 : 100),"today":{"paid":0,"of":5},"recent":[],"modes":[{"variant":"power","today":{"paid":\#(played ? 1 : 0),"of":5},"streak":0}],"payments":\#(recent)}"#
      }
      if line.hasPrefix("GET /api/account/badges ") { return #"{"badges":[],"levels":0,"adornment":0}"# }
      if line.hasPrefix("GET /api/pitch/cpfn6uwazzzz") {
        return #"{"pitch":{"code":"cpfn6uwazzzz","mode":"invite","variant":"baseball","scene":"ballpark"}}"#
      }
      if line.hasPrefix("POST /api/account/card-token") { return #"{"card":"tw1.invented","expires":\#(now + 3_600_000)}"# }
      if line.hasPrefix("GET /api/account ") {
        return #"{"account":{"id":"AAAAAAAAAAAAAAAA","email":"player@example.com","newsletter":false,"card":{"name":"Mighty Maple","king":"snow"},"created":1}}"#
      }
      return "{}"
    }
  }

  private func serve(accountWait: Double = 0) throws -> Api {
    let api = try Api(accountWait: accountWait)
    let ready = expectation(description: "the local api")
    api.listener.stateUpdateHandler = { state in if case .ready = state { ready.fulfill() } }
    api.listener.start(queue: .global())
    wait(for: [ready], timeout: 5)
    return api
  }

  private func launch(_ api: Api, _ env: [String: String]) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    app.launchEnvironment = ["HOME_MODE": "kubb", "PITCH_DEV_PORT": "1", "REELS_DEV_PORT": "1", "API_DEV_PORT": api.port,
                             "MODE_SAVES_REVIEW": UUID().uuidString]
    app.launchEnvironment.merge(env) { $1 }
    app.launch()
    return app
  }

  private func save(_ name: String) {
    let shot = XCUIScreen.main.screenshot()
    let kept = XCTAttachment(screenshot: shot)
    kept.name = name
    kept.lifetime = .keepAlways
    add(kept)
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? shot.pngRepresentation.write(
      to: URL(fileURLWithPath: "\(dir)/\(device.replacingOccurrences(of: " ", with: "-"))-\(name).png"))
  }

  private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
    app.descendants(matching: .any)[id].firstMatch
  }

  private func tap(_ app: XCUIApplication, _ id: String) {
    let control = any(app, id)
    XCTAssertTrue(control.appears(within: 12), id)
    if !control.isHittable { app.swipeUp() }
    control.tap()
  }

  /// Power Kubb from Home, resigned at once.
  private func losePower(_ app: XCUIApplication) {
    HomeAccountChipTests.pastTheOpening(app)
    HomeModesTests.open(app, "power")
    tap(app, any(app, "hand.resume").exists ? "hand.resume" : "hand.start")
    XCTAssertTrue(any(app, "hand.menu").appears(within: 12))
    if any(app, "hand.skipBot").exists { tap(app, "hand.skipBot") }
    tap(app, "hand.menu")
    tap(app, "hand.resign")
    tap(app, "hand.resign.yes")
  }

  func testAModesGameSaysItsBadgesAndHomeItsChips() throws {
    continueAfterFailure = false
    let api = try serve()
    defer { api.listener.cancel() }
    let app = launch(api, ["SOCIAL": "accounts,badges,chips,emotes,pitches", "REVIEW_ACCOUNT": "Pine Otter"])
    HomeAccountChipTests.pastTheOpening(app)
    let pill = any(app, "look-chips")
    XCTAssertTrue(pill.appears(within: 10))
    XCTAssertTrue(pill.label.contains("100"), pill.label)
    losePower(app)
    // It says "Counting your chips…" first. Look for the line with its words: a predicate on the
    // line's label that fails once can leave XCTest 20 seconds from its next look.
    let paid = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == 'hand.paid' AND label == '+20 chips'")).firstMatch
    XCTAssertTrue(paid.appears(within: 20), "paid, on the end card")
    // the badges' row under it, each with its level
    let badges = any(app, "hand.badges")
    XCTAssertTrue(badges.appears(within: 5), "the new badge levels")
    for (name, level) in [("Shopper", "Beginner"), ("Full charge", "Club")] {
      let badge = badges.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", name, level))
      XCTAssertTrue(badge.firstMatch.exists, "\(name), \(level)")
    }
    XCTAssertFalse(any(app, "hand.guestSignIn").exists)
    save("mode-end-paid")
    app.buttons.matching(NSPredicate(format: "label ==[c] 'home'")).firstMatch.tap()
    let now = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS '120'"), object: pill)
    XCTAssertEqual(XCTWaiter.wait(for: [now], timeout: 6), .completed, "the new balance on Home")
    save("mode-home-chips")
    tap(app, "tab-locker")
    XCTAssertTrue(any(app, "account-chips").appears(within: 8))
    save("mode-locker")
  }

  func testAGuestIsAskedToSignInAfterAModesGame() throws {
    continueAfterFailure = false
    let api = try serve()
    defer { api.listener.cancel() }
    let app = launch(api, ["SOCIAL": "accounts,badges,chips,emotes,pitches", "REVIEW_SESSION": "none"])
    losePower(app)
    XCTAssertTrue(app.staticTexts["Sign in to keep this game and earn badges."].appears(within: 8))
    save("mode-end-guest")
    XCTAssertFalse(api.asked.contains { $0.hasPrefix("POST /api/game ") }, "nothing sent for a guest")
    tap(app, "hand.guestSignIn")
    XCTAssertTrue(app.textFields["signin-email"].appears(within: 8), "the sign-in card")
    save("mode-guest-signin")
    // signed in: the game goes to the account
    app.terminate()
    let signedIn = launch(api, ["SOCIAL": "accounts,badges,chips,emotes,pitches", "REVIEW_ACCOUNT": "Pine Otter"])
    HomeAccountChipTests.pastTheOpening(signedIn)
    let sent = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in api.asked.contains { $0.hasPrefix("POST /api/game ") } }, object: nil)
    XCTAssertEqual(XCTWaiter.wait(for: [sent], timeout: 10), .completed)
  }

  /// The alert is opened before the api has said who this is: no sign-in card on the way.
  func testAnAlertOpensItsPitchFromAClosedApp() throws {
    continueAfterFailure = false
    let api = try serve(accountWait: 3)
    defer { api.listener.cancel() }
    let app = launch(
      api, ["SOCIAL": "accounts,badges,chips,pitches", "REVIEW_SESSION": "AAAAAAAAAAAAAAAA.token", "NOTICE_REVIEW": "cpfn6uwazzzz"])
    let asked = app.textFields["signin-email"]
    XCTAssertFalse(asked.waitForExistence(timeout: 6), "signed in already")
    save("alert-cold")
    // every pitch is one connection, whatever is played there; nothing answers it here
    XCTAssertTrue(app.staticTexts["Joining the pitch…"].exists || app.staticTexts["Can't reach the server"].exists, "the pitch")
    XCTAssertFalse(any(app, "hand.makeProfile").exists)
    // the setup card is modal, and so counts as an alert itself
    XCTAssertFalse(app.alerts["Error"].exists || app.buttons["OK"].exists, "no error over it")
  }
}

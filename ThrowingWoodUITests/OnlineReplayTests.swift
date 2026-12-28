import Network
import XCTest
// ci-screens: ReplayBar GameModel MatchCards YourGamesCard ModeGamesTab

/// REPLAY of a game played online, from Your games and from a mode's Games: it plays in the
/// app and goes back where it was opened. The api is a listener on 127.0.0.1 that answers
/// with a match the kit's tests made (Fixtures); the other services point at port 1.
@MainActor final class OnlineReplayTests: XCTestCase {
  private let app = XCUIApplication()

  private func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

  private func fixture(_ name: String) throws -> String {
    let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"))
    return try String(contentsOf: file, encoding: .utf8)
  }

  /// The local api. `answer` gives a replay's body by the request's path, or nil for `{}`.
  private func api(_ answer: @escaping @Sendable (String) -> String?) throws -> NWListener {
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let listener = try NWListener(using: parameters)
    let ready = expectation(description: "the local api")
    listener.stateUpdateHandler = { state in if case .ready = state { ready.fulfill() } }
    listener.newConnectionHandler = { connection in
      connection.start(queue: .global())
      connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
        let request = String(decoding: data ?? Data(), as: UTF8.self).components(separatedBy: " ")
        let body = request.count > 1 && request[1].hasPrefix("/api/replay?") ? answer(request[1]) ?? "{}" : "{}"
        let head = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in connection.cancel() })
      }
    }
    listener.start(queue: .global())
    wait(for: [ready], timeout: 10)
    return listener
  }

  private func launch(_ listener: NWListener, _ more: [String: String]) throws {
    continueAfterFailure = false
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    app.launchEnvironment["SOCIAL"] = "accounts,pitches"
    app.launchEnvironment["HOME_MODE"] = "kubb"
    app.launchEnvironment["REVIEW_ACCOUNT"] = "Brave Birch"
    app.launchEnvironment["API_DEV_PORT"] = String(try XCTUnwrap(listener.port).rawValue)
    for name in ["PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    for (name, value) in more { app.launchEnvironment[name] = value }
    app.launch()
  }

  private func save(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    Thread.sleep(forTimeInterval: 1)
    let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "phone"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).\(device).png"))
  }

  private func turned(_ name: String) {
    guard ProcessInfo.processInfo.environment["TW_SHOTS_DIR"]?.isEmpty == false else { return }
    XCUIDevice.shared.orientation = .landscapeLeft
    save(name + ".sideways")
    XCUIDevice.shared.orientation = .portrait
    Thread.sleep(forTimeInterval: 1)
  }

  func testAPitchsGamePlaysAndGoesBack() throws {
    let kept = try fixture("online-replay")
    // Frosty Lantern's game 3 plays; Kelp Cove keeps none
    let listener = try api { path in
      guard path.contains("pitch=b4cdf6ghjk2m"), path.contains("n=3") else {
        return #"{"pitch":"k7mpq2rstwxz","v":0,"replay":null}"#
      }
      return kept.replacingOccurrences(of: "abcdefgh23", with: "b4cdf6ghjk2m").replacingOccurrences(of: #""n":2"#, with: #""n":3"#)
    }
    defer { listener.cancel() }
    try launch(listener, ["GAMES_REVIEW": "log"])
    let games = app.buttons["home-games"]
    for _ in 0..<6 where !games.waitForExistence(timeout: 3) || !games.isHittable { app.swipeUp() }
    if games.isHittable { games.tap() } else { games.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
    let rows = app.buttons.matching(identifier: "games-row")
    XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 8))
    rows.firstMatch.tap()
    XCTAssertTrue(control("games-replay").waitForExistence(timeout: 8))
    control("games-replay").tap()

    XCTAssertTrue(control("replay-bar").waitForExistence(timeout: 20), "it plays in the app")
    XCTAssertEqual(app.alerts.count, 0)
    XCTAssertTrue(control("replay-count").label.contains("THROW"), control("replay-count").label)
    save("kubb")
    turned("kubb")
    control("replay-play").tap()
    let paused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'PLAY'"), object: control("replay-play"))
    XCTAssertEqual(XCTWaiter.wait(for: [paused], timeout: 6), .completed, "PAUSE stops it")
    for id in ["replay-back", "replay-play", "replay-next", "replay-speed-1", "replay-speed-2", "replay-speed-4", "replay-sheet-toggle", "replay-close"] {
      XCTAssertTrue(control(id).isHittable, id)
    }
    control("replay-speed-4").tap()
    XCTAssertTrue(control("replay-speed-4").isSelected && !control("replay-speed-1").isSelected)
    let count = control("replay-count").label
    control("replay-next").tap()
    let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", count), object: control("replay-count"))
    XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 12), .completed, "NEXT THROW plays one and holds")
    XCTAssertEqual(control("replay-play").label, "PLAY")
    let view = control("replay-view").label
    control("replay-view").tap()
    XCTAssertNotEqual(control("replay-view").label, view, "the view changes")
    save("kubb-thrower")
    control("replay-view").tap()
    let sheet = control("replay-sheet").exists
    control("replay-sheet-toggle").tap()
    XCTAssertNotEqual(control("replay-sheet").waitForExistence(timeout: 2), sheet, "SHEET opens or closes it")
    save("kubb-sheet")
    // the last throw may end the replay between a look and a press: pressed by its place
    let next = control("replay-next").frame, place = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: next.midX, dy: next.midY))
    for _ in 0..<40 where !control("replay-end").exists { place.tap() }
    XCTAssertTrue(control("replay-end").waitForExistence(timeout: 30))
    XCTAssertTrue(control("replay-title").label.contains("wins"), control("replay-title").label)
    XCTAssertTrue(control("replay-again").isHittable)
    save("kubb-end")
    turned("kubb-end")
    control("replay-close").tap()
    XCTAssertTrue(control("games-replay").waitForExistence(timeout: 8), "back on the game it was opened from")
  }

  func testAGameThePitchKeepsNoReplayOfSaysSo() throws {
    let listener = try api { _ in #"{"pitch":"b4cdf6ghjk2m","v":0,"replay":null}"# }
    defer { listener.cancel() }
    try launch(listener, ["GAMES_REVIEW": "log"])
    let games = app.buttons["home-games"]
    for _ in 0..<6 where !games.waitForExistence(timeout: 3) || !games.isHittable { app.swipeUp() }
    if games.isHittable { games.tap() } else { games.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
    let rows = app.buttons.matching(identifier: "games-row")
    XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 8))
    rows.firstMatch.tap()
    XCTAssertTrue(control("games-replay").waitForExistence(timeout: 8))
    control("games-replay").tap()
    let alert = app.alerts["No replay of game 3"]
    XCTAssertTrue(alert.waitForExistence(timeout: 12))
    XCTAssertTrue(alert.staticTexts["This pitch keeps no replay of that game."].exists)
    save("kubb-none")
    alert.buttons.firstMatch.tap()
    XCTAssertTrue(control("games-replay").isHittable, "still on the game")
  }

  func testAModesGamePlaysAndGoesBack() throws {
    let kept = try fixture("mode-replay")
    let listener = try api { path in
      path.contains("variant=power") ? kept.replacingOccurrences(of: "abcdefgh23", with: "n7mpq2rstwxy") : nil
    }
    defer { listener.cancel() }
    let row = #"{"variant":"power","n":1,"at":1798100000000,"side":"A","pitch":{"code":"n7mpq2rstwxy","faded":false},"vs":[{"name":"Tall Pine"}],"over":true,"turn":null,"won":true}"#
    try launch(listener, ["HOME_MODE": "power", "MODE_SAVES_REVIEW": UUID().uuidString, "MODE_GAMES_REVIEW": #"{"power":{"games":[\#(row)],"pitches":[]}}"#])
    HomeAccountChipTests.pastTheOpening(app)
    XCTAssertTrue(control("tab-pitches").waitForExistence(timeout: 16))
    control("tab-pitches").tap()
    XCTAssertTrue(control("home-games").waitForExistence(timeout: 12))
    for _ in 0..<8 where !control("home-games").isHittable { app.swipeUp(velocity: .slow) }
    control("home-games").tap()
    let game = control("mode-game")
    XCTAssertTrue(game.waitForExistence(timeout: 12))
    XCTAssertTrue(game.label.contains("REPLAY"), game.label)
    game.tap()
    XCTAssertTrue(control("replay-bar").waitForExistence(timeout: 20), "it plays in the mode's screen")
    XCTAssertEqual(app.alerts.count, 0)
    XCTAssertFalse(control("replay-sheet-toggle").exists, "Kubb's score sheet is not a mode's")
    save("mode-power")
    turned("mode-power")
    control("replay-next").tap()
    control("replay-close").tap()
    XCTAssertTrue(control("mode-game").waitForExistence(timeout: 12), "back on Games")
  }
}

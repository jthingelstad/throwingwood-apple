import XCTest

/// The TV hosts a pitch on this machine's local pitch server and a browser (the phone in
/// the room, tools/tv-crossplay.mjs) joins it and throws; the TV plays the computer's side
/// as the pitch's host and must show the very board the browser committed, action for
/// action. Off without the browser peer (docs/TVOS.md "Verify").
final class CrossplayTests: XCTestCase {
  struct Peer: Decodable {
    let port: Int
    let code: String?
    let seq: Int
    let history: [String: String]
    let over: Bool
    let error: String?
  }

  @MainActor func testHostAPitchAndShowEveryThrow() async throws {
    let env = ProcessInfo.processInfo.environment
    guard let port = env["TV_BROWSER_PEER"].flatMap(UInt16.init) else {
      throw XCTSkip("Start tools/tv-crossplay.mjs to exercise cross-play.")
    }
    let actions = env["TV_ACTIONS"].flatMap(Int.init) ?? 12
    let shots = env["TV_SHOTS"].map { URL(fileURLWithPath: $0) }
    let base = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)"))
    func peer() async throws -> Peer {
      let (data, _) = try await URLSession.shared.data(from: base.appending(path: "state"))
      return try JSONDecoder().decode(Peer.self, from: data)
    }
    func shot(_ name: String) {
      guard let shots else { return }
      try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appending(path: name + ".png"))
    }
    let initial = try await peer()
    let app = XCUIApplication()
    app.launchEnvironment["PITCH_DEV_PORT"] = String(initial.port)
    app.launchEnvironment["API_DEV_PORT"] = String(initial.port)
    if let site = env["TV_SITE_PORT"] { app.launchEnvironment["REELS_DEV_PORT"] = site }
    app.launchEnvironment["TV_PITCH_PROBE"] = "1"
    if env["TV_REPLAY_ANY"] == "1" { app.launchEnvironment["TV_REPLAY_ANY"] = "1" }
    app.launch()

    // the start screen: the host button has the focus
    let host = app.buttons["display-host"]
    XCTAssertTrue(host.waitForExistence(timeout: 30))
    shot("1-start")
    XCTAssertTrue(homeFocus(app), "NEW PITCH has the focus")
    XCUIRemote.shared.press(.select)
    takeTheFocusedScene(app)

    // the lobby: the code goes to the browser, which joins Team A
    let code = app.staticTexts["pitch-code"]
    XCTAssertTrue(code.waitForExistence(timeout: 30))
    var request = URLRequest(url: base.appending(path: "join").appending(queryItems: [.init(name: "code", value: code.label)]))
    request.httpMethod = "POST"
    _ = try await URLSession.shared.data(for: request)
    let start = app.buttons["start-match"]
    XCTAssertTrue(start.waitForExistence(timeout: 30))
    // computer players the TV adds with the remote before START (TV_COMPUTERS, "B,B" or
    // "A,B,B"), once the browser is on Team A; the TV runs them as the host
    let computers = (env["TV_COMPUTERS"] ?? "").split(separator: ",").map(String.init)
    if !computers.isEmpty {
      XCTAssertTrue(eventually(60) { start.isEnabled }, "the browser on Team A")
      addComputers(app, computers)
      try await Task.sleep(for: .seconds(1))
      shot("2-lobby-computers")
      // DOWN from a team's ADD COMPUTER reaches START MATCH; never SELECT anything else
      guard focus(app, on: start) else { return XCTFail("START MATCH takes the focus from the teams") }
    }
    let enabled = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: start)
    await fulfillment(of: [enabled], timeout: 60)
    // the focus moves to START MATCH once it may be pressed
    let focused = expectation(for: NSPredicate(format: "hasFocus == true"), evaluatedWith: start)
    await fulfillment(of: [focused], timeout: 10)
    try await Task.sleep(for: .seconds(1))
    shot("2-hosting")
    XCUIRemote.shared.press(.select)

    // every action the browser saw committed, as the TV shows it
    let probe = app.staticTexts["pitch-probe"]
    XCTAssertTrue(probe.waitForExistence(timeout: 60))
    var matched = Set<Int>()
    var frames = 0
    let deadline = Date().addingTimeInterval(Double(env["TV_MINUTES"].flatMap(Int.init) ?? 12) * 60)
    var sawReplay = false, sawWinner = false
    // the Apple TV sleeping mid-match: the app goes to the background and comes back as
    // the same member, in step with the pitch
    var backgroundedAt: Int?
    var afterReturn = Set<Int>()
    while Date() < deadline {
      let p = try await peer()
      XCTAssertNil(p.error)
      let parts = probe.label.split(separator: " ")
      if parts.count == 2, let seq = Int(parts[0]), seq > 0, let expected = p.history[String(seq)] {
        XCTAssertEqual(String(parts[1]), expected, "the TV's board at action \(seq)")
        matched.insert(seq)
        if let at = backgroundedAt, seq > at { afterReturn.insert(seq) }
      }
      if backgroundedAt == nil, matched.count >= 4 {
        backgroundedAt = matched.max()
        XCUIRemote.shared.press(.home)
        try await Task.sleep(for: .seconds(5))
        app.activate()
        XCTAssertTrue(probe.waitForExistence(timeout: 30))
      }
      if !sawReplay, app.descendants(matching: .any).matching(identifier: "replay").firstMatch.exists {
        sawReplay = true
        shot("4-replay")
      }
      if app.buttons["NEXT GAME"].exists {
        sawWinner = true
        try await Task.sleep(for: .seconds(1))
        shot("5-winner")
        break
      }
      // the side the match calls "Computer" is its level's bot in every word shown
      let raw = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Computer'")).firstMatch
      if raw.exists { XCTFail("the bot's name while it plays: \(raw.label)"); break }
      frames += 1
      if frames % 4 == 0 { shot(String(format: "3-match-%03d", frames / 4)) }
      if matched.count >= actions && env["TV_UNTIL_OVER"] != "1" { break }
      try await Task.sleep(for: .milliseconds(400))
    }
    if sawWinner {
      // the side the match calls "Computer" is its level's bot, as on the web
      XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Computer'")).firstMatch.exists,
                     "the winner card says the bot's name")
      // NEXT GAME (the focus is on it) starts the next match at once with the same people
      // on the same teams (engine 1.13.1's `again`, which this TV, the host, answers with
      // START)
      let again = app.buttons["NEXT GAME"]
      let onIt = expectation(for: NSPredicate(format: "hasFocus == true"), evaluatedWith: again)
      await fulfillment(of: [onIt], timeout: 10)
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(eventually(30) { !again.exists && probe.exists && !app.buttons["start-match"].exists }, "NEXT GAME plays the next match")
      shot("6-next-game")
    }
    XCTAssertGreaterThanOrEqual(matched.count, min(actions, 3), "actions shown with the browser's hash: \(matched.sorted())")
    XCTAssertFalse(afterReturn.isEmpty, "actions shown after the app came back from the background")
    print("TV matched \(matched.count) actions \(matched.sorted()); replay \(sawReplay); winner \(sawWinner); after the background \(afterReturn.sorted())")
  }
}

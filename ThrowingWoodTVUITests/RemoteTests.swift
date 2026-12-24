import XCTest

/// Everything the remote did before attract mode still works from it (docs/TVOS.md
/// "Attract mode"): hosting by hand (the screensaver's pitch, with no countdown), and
/// watching a pitch by its code from Enter a code. Needs tools/tv-crossplay.mjs.
final class RemoteTests: XCTestCase {
  struct Peer: Decodable { let port: Int }
  struct Hosted: Decodable { let code: String }

  @MainActor func testTheRemoteStillDoesEverything() async throws {
    let env = ProcessInfo.processInfo.environment
    guard let port = env["TV_BROWSER_PEER"].flatMap(UInt16.init) else {
      throw XCTSkip("Start tools/tv-crossplay.mjs for its local pitch server.")
    }
    let base = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)"))
    func post(_ path: String, _ items: [String: String] = [:]) async throws -> Data {
      var r = URLRequest(url: base.appending(path: path).appending(queryItems: items.map { .init(name: $0.key, value: $0.value) }))
      r.httpMethod = "POST"
      return try await URLSession.shared.data(for: r).0
    }
    let shots = env["TV_SHOTS"].map { URL(fileURLWithPath: $0) }
    func shot(_ name: String) {
      guard let shots else { return }
      try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appending(path: name + ".png"))
    }
    let (data, _) = try await URLSession.shared.data(from: base.appending(path: "state"))
    let peer = try JSONDecoder().decode(Peer.self, from: data)
    let app = tvApp()
    app.launchEnvironment["PITCH_DEV_PORT"] = String(peer.port)
    app.launchEnvironment["API_DEV_PORT"] = String(peer.port)
    app.launchEnvironment["TV_PITCH_PROBE"] = "1"
    app.launch()

    // from the screensaver: a press wakes the menu, a second starts the pitch by hand
    let host = app.buttons["tv-play-computer"]
    XCTAssertTrue(host.waitForExistence(timeout: 30))
    let cover = app.buttons["screensaver"]
    XCTAssertTrue(cover.waitForExistence(timeout: 40))
    let shown = app.staticTexts["attract-code"]
    guard shown.waitForExistence(timeout: 60) else {
      return XCTFail("No join code on the screensaver. The api makes 30 Quick Pitches a clock hour for one network: "
        + "after many runs on one tools/tv-crossplay.mjs, start it again.")
    }
    let screensaverCode = shown.label
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(10) { focused(host, in: app) }, "PLAY is lit after the wake")
    newPitch(app)
    takeTheFocusedScene(app)
    let code = app.staticTexts["pitch-code"]
    XCTAssertTrue(code.waitForExistence(timeout: 30))
    XCTAssertEqual(code.label, screensaverCode, "the screensaver's pitch, hosted by hand")
    // a phone joins: the remote starts the match, not a countdown
    _ = try await post("join", ["code": code.label, "side": "A", "slot": "1"])
    let start = app.buttons["start-match"]
    XCTAssertTrue(eventually(60) { start.isEnabled })
    try await Task.sleep(for: .seconds(25))
    XCTAssertFalse(app.descendants(matching: .any)["kiosk-countdown"].exists, "no countdown on a pitch hosted by hand")
    XCTAssertTrue(start.exists, "nothing started by itself: still the lobby")
    shot("11-hosted-by-hand")
    XCTAssertTrue(eventually(10) { focused(start, in: app) })
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(30) { !start.exists }, "START MATCH from the remote")
    // the score bug says what its numbers are, in the iPhone's words (QA tvos 4)
    let bug = app.descendants(matching: .any)["score-bug"].firstMatch
    XCTAssertTrue(bug.waitForExistence(timeout: 30))
    XCTAssertTrue(bug.label.hasPrefix("Kubbs standing: "), bug.label)
    XCTAssertFalse(bug.label.contains("Base"), bug.label)
    shot("14-match-score-bug")
    _ = try await post("leave", ["slot": "1"])

    // Menu on a pitch this TV hosts asks first, STAY focused (QA tvos 2): SELECT stays,
    // Menu again stays, and LEAVE PITCH leaves
    let question = app.descendants(matching: .any)["leave-question"].firstMatch
    let stay = app.buttons["leave-stay"].firstMatch
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(question.waitForExistence(timeout: 10), "Menu in a hosted match asks before leaving")
    XCTAssertTrue(app.staticTexts["Leave this pitch?"].exists)
    XCTAssertTrue(eventually(5) { focused(stay, in: app) }, "STAY has the focus")
    shot("15-leave-this-pitch")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(5) { !question.exists }, "STAY closes the question")
    XCTAssertFalse(host.exists, "still on the pitch")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(5) { !question.exists }, "Menu again is STAY")
    XCTAssertFalse(host.exists, "still on the pitch")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    XCTAssertTrue(focus(app, on: app.buttons["leave-confirm"].firstMatch))
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(host.waitForExistence(timeout: 20), "LEAVE PITCH: the start menu")

    // a pitch watched by its code: Enter a code, twelve boxes and the TV's keyboard
    openPitches(app)
    let enter = app.buttons["tv-enter-code"]
    XCTAssertTrue(focus(app, on: enter))
    XCUIRemote.shared.press(.select)
    let field = app.textFields["tv-code-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 20))
    shot("12-enter-a-code")
    let hosted = try JSONDecoder().decode(Hosted.self, from: try await post("host"))
    XCTAssertTrue(focus(app, on: field))
    XCUIRemote.shared.press(.select)
    // typed as a person does on the TV's keyboard, and sent with its return
    field.typeText(hosted.code + "\n")
    XCTAssertTrue(app.staticTexts["Watching"].waitForExistence(timeout: 30), "watching the browser's pitch")
    XCTAssertEqual(app.staticTexts["pitch-code"].label, hosted.code)
    shot("13-watching-a-code")
    // watching a lobby loses nothing: Menu leaves at once, no question
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(host.waitForExistence(timeout: 20))
    XCTAssertFalse(app.descendants(matching: .any)["leave-question"].exists)
    _ = try await post("leave", ["slot": "9"])
  }

  /// A second press right after the one that wakes the menu once left no button lit until
  /// the next press. It takes a live screensaver pitch: without one the menu has the focus
  /// at once.
  @MainActor func testASecondPressAfterTheWakeLightsAButton() async throws {
    guard let peerPort = ProcessInfo.processInfo.environment["TV_BROWSER_PEER"].flatMap(UInt16.init) else {
      throw XCTSkip("Start tools/tv-crossplay.mjs for its local pitch server.")
    }
    let (data, _) = try await URLSession.shared.data(from: XCTUnwrap(URL(string: "http://127.0.0.1:\(peerPort)/state")))
    let peer = try JSONDecoder().decode(Peer.self, from: data)
    let app = tvApp()
    app.launchEnvironment["PITCH_DEV_PORT"] = String(peer.port)
    app.launchEnvironment["API_DEV_PORT"] = String(peer.port)
    app.launch()
    XCTAssertTrue(app.staticTexts["attract-code"].waitForExistence(timeout: 90), "a live screensaver pitch")
    for (name, button) in [("Down", XCUIRemote.Button.down), ("Up", .up), ("Left", .left)] {
      XCTAssertTrue(app.buttons["screensaver"].waitForExistence(timeout: 90), name)
      XCUIRemote.shared.press(.select)
      XCUIRemote.shared.press(button)
      // the cover the wake took away is the whole screen: that is no button
      XCTAssertTrue(eventually(5) { (focusedFrame(app)?.width ?? 9999) < 1800 }, "a button is lit after \(name)")
    }
  }
}

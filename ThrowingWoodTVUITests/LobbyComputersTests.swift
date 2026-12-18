import XCTest

/// The TV's lobby with computer players, driven with the remote alone: ADD COMPUTER on each
/// team again and again up to the engine's six a team, a seat's card (its level, Remove),
/// and START MATCH held back while only computers would play. Needs the local pitch server
/// of tools/tv-crossplay.mjs (its browser is not used); off without it (docs/TVOS.md
/// "Verify").
final class LobbyComputersTests: XCTestCase {
  struct Peer: Decodable { let port: Int }

  @MainActor func testAddComputersWithTheRemote() async throws {
    let env = ProcessInfo.processInfo.environment
    guard let port = env["TV_BROWSER_PEER"].flatMap(UInt16.init) else {
      throw XCTSkip("Start tools/tv-crossplay.mjs for its local pitch server.")
    }
    let shots = env["TV_SHOTS"].map { URL(fileURLWithPath: $0) }
    func shot(_ name: String) {
      guard let shots else { return }
      try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appending(path: name + ".png"))
    }
    let (data, _) = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/state")))
    let peer = try JSONDecoder().decode(Peer.self, from: data)
    let app = XCUIApplication()
    app.launchEnvironment["PITCH_DEV_PORT"] = String(peer.port)
    app.launchEnvironment["API_DEV_PORT"] = String(peer.port)
    app.launch()
    XCTAssertTrue(homeFocus(app), "NEW PITCH has the focus")
    XCUIRemote.shared.press(.select)
    takeTheFocusedScene(app)
    XCTAssertTrue(app.staticTexts["pitch-code"].waitForExistence(timeout: 30))
    let start = app.buttons["start-match"].firstMatch
    let line = app.staticTexts["start-line"]
    XCTAssertTrue(start.waitForExistence(timeout: 20))
    XCTAssertFalse(start.isEnabled)
    if env["TV_DUMP"] == "1" { print("DUMP-BEGIN\n" + app.debugDescription + "\nDUMP-END") }

    // one computer on Team A: computers alone cannot start, and the line says so
    addComputers(app, ["A"])
    XCTAssertTrue(eventually { line.label == "A match needs at least one person. Join a team on your phone." }, line.label)
    XCTAssertFalse(start.isEnabled)

    // Team B to its limit: six presses, and ADD COMPUTER goes with the sixth
    addComputers(app, Array(repeating: "B", count: 6))
    XCTAssertEqual(seats(app).count, 7)
    XCTAssertTrue(eventually { !app.buttons["add-computer-B"].firstMatch.exists }, "a full side has no Add a bot seat")
    XCTAssertTrue(app.buttons["add-computer-A"].firstMatch.exists)
    shot("lobby-computers-only-b-full")

    // a seat's card: focus it, SELECT, Play at Pro
    let first = app.buttons["seat-cpu:2"].firstMatch
    XCTAssertTrue(focus(app, on: first))
    XCUIRemote.shared.press(.select)
    let pro = app.buttons["Play at Pro"].firstMatch
    XCTAssertTrue(pro.waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Play at Club (now)"].firstMatch.exists)
    XCTAssertTrue(app.buttons["Remove"].firstMatch.exists)
    XCTAssertTrue(app.buttons["Move to Team A"].firstMatch.exists)
    shot("lobby-seat-card")
    XCTAssertTrue(focus(app, on: pro))
    XCUIRemote.shared.press(.select)
    // a bot is named for its level since engine 3.0.3: "Pro Bot, 1 of 6 in Team B"
    XCTAssertTrue(eventually { first.label.hasPrefix("Pro Bot") }, first.label)

    // and Remove: the side has room again
    XCTAssertTrue(focus(app, on: first))
    XCUIRemote.shared.press(.select)
    let remove = app.buttons["Remove"].firstMatch
    XCTAssertTrue(remove.waitForExistence(timeout: 10))
    XCTAssertTrue(focus(app, on: remove))
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually { seats(app).count == 6 && !app.buttons["seat-cpu:2"].firstMatch.exists })
    XCTAssertTrue(eventually { app.buttons["add-computer-B"].firstMatch.exists })
    XCTAssertFalse(start.isEnabled)
    shot("lobby-computers-only")
  }
}

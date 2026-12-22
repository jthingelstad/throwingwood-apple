import XCTest

/// NEW PITCH's scene picker: every scene as a picture; Menu goes back with nothing made;
/// SELECT makes the pitch there. The lobby says the scene and offers no change of it: a
/// pitch keeps the scene it was made with (engine 3.0). Needs the local pitch server of tools/tv-crossplay.mjs, as
/// LobbyComputersTests; off without it.
final class ScenePickerTests: XCTestCase {
  struct Peer: Decodable { let port: Int }

  @MainActor func testPickASceneFromItsPicture() async throws {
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
    // the picker opens on the scene last picked on this TV: Park here
    app.launchArguments += ["-tv.scene", "day"]
    app.launch()
    let host = app.buttons["display-host"].firstMatch
    XCTAssertTrue(host.waitForExistence(timeout: 30))
    // a press while the opening plays only skips it
    XCTAssertTrue(eventually(30) { !app.buttons["opening-skip"].exists }, "the opening is over")
    try await Task.sleep(for: .seconds(1))
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.buttons["scene-go"].firstMatch.waitForExistence(timeout: 20), "the scene picker")

    // every scene, as a picture, none of them over another
    let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'scene-' AND identifier != 'scene-go'"))
    XCTAssertTrue(eventually { tiles.count >= 9 }, "\(tiles.count) scenes")
    let frames = (0..<tiles.count).map { tiles.element(boundBy: $0).frame }
    for i in frames.indices {
      XCTAssertTrue(app.frame.contains(frames[i]), "scene \(i) on the screen")
      for j in frames.indices where j > i { XCTAssertFalse(frames[i].intersects(frames[j]), "scenes \(i) and \(j) apart") }
    }
    shot("scene-picker")

    // Menu: the start again, no pitch made, and the focus back on NEW PITCH (it went to the
    // first filter), so the next SELECT opens the picker again
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(10) { !app.buttons["scene-go"].exists && host.exists })
    XCTAssertFalse(app.staticTexts["pitch-code"].exists)
    try await Task.sleep(for: .seconds(1))

    // pick Beach: the pitch is made there and its lobby says so
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.buttons["scene-beach"].firstMatch.waitForExistence(timeout: 10))
    // one right of Park, by the presses alone: the tvOS 27.3 simulator does not always say
    // what has the focus
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually(10) { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Beach, '")).firstMatch.exists }, "Beach's line")
    shot("scene-picker-beach")
    XCUIRemote.shared.press(.select)
    let facts = app.staticTexts["lobby-facts"].firstMatch
    XCTAssertTrue(facts.waitForExistence(timeout: 30))
    XCTAssertTrue(eventually { facts.label.hasPrefix("Beach") }, facts.label)
    XCTAssertTrue(app.buttons["lobby-leave"].firstMatch.exists)
    XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'scene'")).count, 0, "no scene to change here")
    shot("lobby-beach")
  }
}

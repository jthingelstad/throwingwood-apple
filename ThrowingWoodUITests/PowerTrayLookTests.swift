import XCTest
// ci-screens: DevelopmentGameView

/// Power's tray of moves and a move aimed on the pitch, pictured for setting beside the
/// web's (its screen ids name the pictures). They need a game with power to spend, so they
/// run on request: `TEST_RUNNER_TW_POWER_SCENES=<folder>` names the folder that
/// `TW_POWER_SCENES=<folder> swift test --package-path ThrowingWoodKit --filter keepsGamesToLookAt`
/// wrote, and `TEST_RUNNER_TW_SHOTS_DIR=<folder>` where the pictures go. Every service
/// points at port 1, so nothing leaves the simulator.
@MainActor final class PowerTrayLookTests: XCTestCase {
  private var scenes = URL(filePath: "/")
  private var shots: URL?
  private var language = "en"

  override func setUpWithError() throws {
    let from = ProcessInfo.processInfo.environment["TW_POWER_SCENES"] ?? ""
    try XCTSkipIf(from.isEmpty, "pictures, on request")
    scenes = URL(filePath: from)
    if let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty {
      shots = URL(filePath: dir)
      try FileManager.default.createDirectory(at: URL(filePath: dir), withIntermediateDirectories: true)
    }
    continueAfterFailure = false
    // whichever way an earlier run left the simulator
    XCUIDevice.shared.orientation = .portrait
  }

  /// The app's own folder. In the simulator it is beside this runner's.
  private func appFolder() throws -> URL {
    var here = URL(filePath: NSHomeDirectory())
    while here.lastPathComponent != "Application", here.path != "/" { here.deleteLastPathComponent() }
    for folder in try FileManager.default.contentsOfDirectory(at: here, includingPropertiesForKeys: nil) {
      let about = NSDictionary(contentsOf: folder.appending(path: ".com.apple.mobile_container_manager.metadata.plist"))
      if about?["MCMMetadataIdentifier"] as? String == "com.throwingwood.app" { return folder }
    }
    throw XCTSkip("the app has no folder here yet")
  }

  /// The app at its turn in the kept game `scene`.
  private func open(_ scene: String) throws -> XCUIApplication {
    let app = XCUIApplication()
    app.terminate()
    let kept = try appFolder().appending(path: "Library/Application Support/solo-modes")
    try? FileManager.default.removeItem(at: kept)
    try FileManager.default.createDirectory(at: kept, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: scenes.appending(path: scene + ".json"), to: kept.appending(path: "power.json"))
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-pitch.throwsMade", "9",
                           "-AppleLanguages", "(\(language))"]
    app.launchEnvironment = ["SOCIAL": "accounts", "API_DEV_PORT": "1", "PITCH_DEV_PORT": "1", "REELS_DEV_PORT": "1"]
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    HomeModesTests.open(app, "power")
    tap(app, "hand.resume")
    XCTAssertTrue(control(app, "hand.shop").waitForExistence(timeout: 20))
    Thread.sleep(forTimeInterval: 1.5)
    return app
  }

  private func control(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

  private func tap(_ app: XCUIApplication, _ id: String) {
    let element = control(app, id)
    XCTAssertTrue(element.waitForExistence(timeout: 20), id)
    for i in 0..<6 where !element.isHittable { if i < 3 { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) } }
    element.tap()
  }

  private func picture(_ name: String) {
    let shot = XCUIScreen.main.screenshot()
    let kept = XCTAttachment(screenshot: shot)
    kept.name = name
    kept.lifetime = .keepAlways
    add(kept)
    if let shots { try? shot.pngRepresentation.write(to: shots.appending(path: "\(name).\(language).png")) }
  }

  func testTheTrayAndAShield() throws {
    let app = try open("few")
    picture("31-turn-power")
    tap(app, "hand.shop")
    XCTAssertTrue(control(app, "hand.tray").waitForExistence(timeout: 5))
    // the pitch stays in view behind the tray
    XCTAssertTrue(control(app, "hand.buy.shield").isEnabled)
    XCTAssertFalse(control(app, "hand.buy.bomb").isEnabled)
    Thread.sleep(forTimeInterval: 0.5)
    picture("37-moves-power")
    // the pill closes it and opens it again
    tap(app, "hand.shop")
    XCTAssertTrue(control(app, "hand.tray").waitForNonExistence(timeout: 5))
    tap(app, "hand.shop")
    tap(app, "hand.buy.shield")
    XCTAssertTrue(control(app, "hand.pick.cancel").waitForExistence(timeout: 5))
    XCTAssertTrue(control(app, "hand.pick.kubb.0").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 0.8)
    picture("37-aim-shield-power")
    // Cancel goes back to the tray
    tap(app, "hand.pick.cancel")
    XCTAssertTrue(control(app, "hand.tray").waitForExistence(timeout: 5))
    tap(app, "hand.buy.shield")
    XCTAssertTrue(control(app, "hand.pick.kubb.0").waitForExistence(timeout: 5))
    // a tap on the pitch at the kubb
    control(app, "hand.pick.kubb.0").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    // the whole pitch stays up a moment to show where it went
    picture("37-shield-placed-power")
    XCTAssertTrue(control(app, "hand.pick.cancel").waitForNonExistence(timeout: 5))
    XCTAssertTrue(control(app, "hand.shop").waitForExistence(timeout: 8))
    Thread.sleep(forTimeInterval: 2.5)
    picture("37-shield-after-power")
    // one move a throw: the rest say so
    tap(app, "hand.shop")
    XCTAssertTrue(control(app, "hand.tray").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 0.5)
    picture("37-moves-after-power")
  }

  func testABoulderOnThePitch() throws {
    let app = try open("few")
    tap(app, "hand.shop")
    tap(app, "hand.buy.boulder")
    XCTAssertTrue(control(app, "hand.pick.spot.0").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 0.8)
    picture("37-aim-boulder-power")
    // off the lit half: the engine refuses, the aim stays and says why
    let window = app.windows.firstMatch
    window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.47)).tap()
    XCTAssertTrue(control(app, "hand.pick.cancel").exists)
    Thread.sleep(forTimeInterval: 0.5)
    picture("37-aim-refused-power")
    control(app, "hand.pick.spot.6").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    picture("37-boulder-placed-power")
    XCTAssertTrue(control(app, "hand.pick.cancel").waitForNonExistence(timeout: 5))
    XCTAssertTrue(control(app, "hand.shop").waitForExistence(timeout: 8))
    Thread.sleep(forTimeInterval: 2.5)
    picture("37-boulder-after-power")
  }

  /// A screen on its side: the tray in two columns where it is low, the whole pitch beside the rail.
  func testTheTrayOnItsSide() throws {
    XCUIDevice.shared.orientation = .landscapeLeft
    defer { XCUIDevice.shared.orientation = .portrait }
    let app = try open("few")
    picture("31-turn-power.side")
    tap(app, "hand.shop")
    XCTAssertTrue(control(app, "hand.tray").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 0.5)
    picture("37-moves-power.side")
    tap(app, "hand.buy.shield")
    XCTAssertTrue(control(app, "hand.pick.kubb.0").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 0.8)
    picture("37-aim-shield-power.side")
    tap(app, "hand.pick.cancel")
    tap(app, "hand.buy.boulder")
    XCTAssertTrue(control(app, "hand.pick.spot.0").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 0.8)
    picture("37-aim-boulder-power.side")
    control(app, "hand.pick.spot.3").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    XCTAssertTrue(control(app, "hand.pick.cancel").waitForNonExistence(timeout: 5))
    XCTAssertTrue(control(app, "hand.shop").waitForExistence(timeout: 8))
  }

  /// A move with nothing to aim rides the next baton: it is called out, then shown beside
  /// the hand, and the throw's earnings fly to the meter.
  func testAMoveOnTheBaton() throws {
    let app = try open("many")
    tap(app, "hand.shop")
    XCTAssertTrue(control(app, "hand.tray").waitForExistence(timeout: 5))
    let move = ["giant", "bonus", "lowg", "bomb"].first { control(app, "hand.buy.\($0)").isEnabled }
    tap(app, "hand.buy.\(try XCTUnwrap(move))")
    XCTAssertTrue(control(app, "hand.tray").waitForNonExistence(timeout: 5))
    XCTAssertTrue(control(app, "hand.power.armed").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 1.2)
    picture("37-armed-power")
  }

  /// A throw's earnings on their way to the meter. A burst of pictures: an amount stands
  /// over what paid it for a fifth of a second and flies for less than half.
  func testAThrowsEarnings() throws {
    let app = try open("few")
    let board = control(app, "hand.board")
    XCTAssertTrue(board.waitForExistence(timeout: 5))
    board.tap()
    Thread.sleep(forTimeInterval: 2.1)
    if board.exists { board.tap() }
    Thread.sleep(forTimeInterval: 0.8)
    if board.exists { board.tap() }
    // the throw is watched first: what it earned is shown when the pieces have settled
    Thread.sleep(forTimeInterval: 1.5)
    for n in 1...60 {
      picture("42-moment-power-earned-" + String(format: "%02d", n))
      Thread.sleep(forTimeInterval: 0.1)
    }
  }

  func testTheTrayInGerman() throws {
    language = "de"
    let app = try open("few")
    tap(app, "hand.shop")
    XCTAssertTrue(control(app, "hand.tray").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 0.5)
    picture("37-moves-power")
    tap(app, "hand.buy.boulder")
    XCTAssertTrue(control(app, "hand.pick.cancel").waitForExistence(timeout: 5))
    Thread.sleep(forTimeInterval: 0.8)
    picture("37-aim-boulder-power")
  }
}

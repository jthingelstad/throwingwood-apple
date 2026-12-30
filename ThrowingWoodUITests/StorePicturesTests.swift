import XCTest

/// The App Store's pictures on iPhone and iPad (docs/store/PICTURES.md, tools/store-pictures.sh):
/// skipped unless `TW_STORE_SCENES` names the folder tools/store-scenes.mjs wrote. A match
/// that was played ahead goes where the app keeps its own, the app carries it on, and the
/// throw is pictured several times a second, for a person to choose from. Invented names;
/// every service is on this Mac.
@MainActor final class StorePicturesTests: XCTestCase {
  private var scenes = URL(filePath: "/")
  private var shots = URL(filePath: "/")

  private func ready() throws {
    let env = ProcessInfo.processInfo.environment
    guard let from = env["TW_STORE_SCENES"], let to = env["TW_SHOTS_DIR"] else {
      throw XCTSkip("the store's pictures, on request")
    }
    continueAfterFailure = false
    scenes = URL(filePath: from)
    shots = URL(filePath: to)
    try FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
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

  private var language = "en"
  private static let locales = ["en": "en_US", "sv": "sv_SE", "de": "de_DE", "es": "es_ES", "da": "da_DK", "fr": "fr_FR", "nl": "nl_NL"]

  private func launch(_ scene: String? = nil, as file: String = "solo-match", _ extra: [String: String] = [:]) throws -> XCUIApplication {
    let app = XCUIApplication()
    app.terminate()
    let kept = try appFolder().appending(path: "Library/Application Support")
    try? FileManager.default.removeItem(at: kept.appending(path: "solo-match.json"))
    try? FileManager.default.removeItem(at: kept.appending(path: "solo-modes"))
    if let scene {
      let place = kept.appending(path: file + ".json")
      try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
      try FileManager.default.copyItem(at: scenes.appending(path: scene + ".json"), to: place)
    }
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-pitch.throwsMade", "9",
                           "-AppleLanguages", "(\(language))", "-AppleLocale", Self.locales[language] ?? "en_US"]
    app.launchEnvironment = ["SOCIAL": "accounts", "API_DEV_PORT": "1", "PITCH_DEV_PORT": "1", "REELS_DEV_PORT": "1"]
      .merging(extra) { $1 }
    app.launch()
    return app
  }

  private func control(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

  private func tap(_ app: XCUIApplication, _ id: String) {
    let element = control(app, id)
    XCTAssertTrue(element.waitForExistence(timeout: 20), id)
    if !element.isHittable { app.swipeUp() }
    element.tap()
  }

  /// `count` pictures as fast as the simulator gives them.
  private func take(_ name: String, _ count: Int = 1) {
    let device = ProcessInfo.processInfo.environment["TW_STORE_DEVICE"] ?? "device"
    for n in 0..<count {
      let file = "\(device)-\(name)" + (count > 1 ? String(format: "-%03d", n) : "") + ".png"
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appending(path: file))
    }
  }

  /// A throw by hand, pictured on its way to each mark. The pictures make the last press
  /// late, which gives the baton back; the computer's throws give the pictures in the air.
  private func handThrow(_ app: XCUIApplication, _ button: String, _ name: String) {
    let board = control(app, button)
    XCTAssertTrue(board.waitForExistence(timeout: 25), button)
    Thread.sleep(forTimeInterval: 1)
    take(name + "-aim")
    let at = board.coordinate(withNormalizedOffset: CGVector(dx: button == "throw-button" ? 0.92 : 0.5, dy: 0.5))
    at.tap()
    take(name + "-power", 4)
    at.tap()
    take(name + "-release", 2)
  }

  /// The same screens in every language the game speaks.
  func testLanguages() throws {
    try ready()
    for code in ["en", "sv", "de", "es", "da", "fr", "nl"] {
      language = code
      let home = try launch()
      HomeAccountChipTests.pastTheOpening(home)
      XCTAssertTrue(control(home, "modes-now").waitForExistence(timeout: 20))
      HomeModesTests.list(home, "kubb").tap()
      Thread.sleep(forTimeInterval: 1)
      take("\(code)-home")
      _ = HomeModesTests.list(home, "kubb")
      Thread.sleep(forTimeInterval: 1)
      take("\(code)-modes")
      handThrow(try mode("baseball", "baseball", "baseball"), "hand.board", "\(code)-baseball")
      handThrow(try mode("many", "many", "speed"), "hand.board", "\(code)-many")
      let power = try mode("power", "power", "power")
      tap(power, "hand.shop")
      Thread.sleep(forTimeInterval: 0.8)
      take("\(code)-shop")
    }
  }

  func testPark() throws {
    try ready()
    handThrow(try launch("park"), "throw-button", "park")
  }

  /// Each scene's double, which the computer throws the same way every time.
  func testDoubles() throws {
    try ready()
    let names = try FileManager.default.contentsOfDirectory(atPath: scenes.path).sorted()
    for name in names where name.hasPrefix("double-") {
      let scene = String(name.dropLast(5))
      // no waiting for a button: the computer throws within seconds, and the next throw is another one
      _ = try launch(scene)
      take(scene, 70)
    }
  }

  private func mode(_ scene: String, _ mode: String, _ card: String) throws -> XCUIApplication {
    try ready()
    let app = try launch(scene, as: "solo-modes/" + mode)
    HomeAccountChipTests.pastTheOpening(app)
    HomeModesTests.open(app, card)
    if mode == "many", !control(app, "hand.resume").waitForExistence(timeout: 5) { tap(app, "hand.mode.many") }
    tap(app, "hand.resume")
    return app
  }

  func testBaseball() throws {
    handThrow(try mode("baseball", "baseball", "baseball"), "hand.board", "baseball")
  }

  func testPower() throws {
    let app = try mode("power", "power", "power")
    tap(app, "hand.shop")
    Thread.sleep(forTimeInterval: 0.6)
    take("power-shop")
    tap(app, "hand.shop")
    handThrow(app, "hand.board", "power")
  }

  func testRace() throws { handThrow(try mode("race", "kingrace", "speed"), "hand.board", "race") }
  func testMany() throws { handThrow(try mode("many", "many", "speed"), "hand.board", "many") }

  // the computer's throws in the modes
  func testBaseballRun() throws {
    _ = try mode("baseball-run", "baseball", "baseball")
    take("baseball-run", 110)
  }
  func testPowerBomb() throws {
    _ = try mode("power-bomb", "power", "power")
    take("power-bomb", 110)
  }
  func testRaceRun() throws {
    _ = try mode("race-run", "kingrace", "speed")
    take("race-run", 140)
  }
  func testManyRun() throws {
    _ = try mode("many-run", "many", "speed")
    take("many-run", 140)
  }

  /// Home, the Locker and the badges of an invented account. The art comes from the web's
  /// built site on this Mac (`TW_STORE_SITE_PORT`).
  func testHomeAndLocker() throws {
    try ready()
    let port = ProcessInfo.processInfo.environment["TW_STORE_SITE_PORT"] ?? "1"
    let app = try launch(nil, [
      "SOCIAL": "accounts,pitches,badges,chips,emotes", "REVIEW_ACCOUNT": "Pine Otter", "BADGES_REVIEW": "1",
      "CHIPS_REVIEW": "locker", "EMOTES_REVIEW": "full", "REELS_DEV_PORT": port,
    ])
    // a first launch shows the badges the app was built with until the site's have come
    HomeAccountChipTests.pastTheOpening(app)
    Thread.sleep(forTimeInterval: 5)
    app.terminate()
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    XCTAssertTrue(control(app, "modes-now").waitForExistence(timeout: 20))
    take("home")
    for card in ["kubb", "power", "speed", "baseball"] {
      let tile = HomeModesTests.list(app, card)
      Thread.sleep(forTimeInterval: 1)
      if card == "kubb" { take("home-all") }
      tile.tap()
      Thread.sleep(forTimeInterval: 1.5)
      take("home-" + card)
    }
    for tab in ["Locker", "Badges"] {
      let button = app.buttons[tab].firstMatch
      XCTAssertTrue(button.waitForExistence(timeout: 10), tab)
      button.tap()
      Thread.sleep(forTimeInterval: 2)
      take(tab.lowercased())
      // the new games' own are further down
      for n in 1...5 {
        app.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 1)
        take(tab.lowercased() + "-down-\(n)")
      }
    }
  }
}

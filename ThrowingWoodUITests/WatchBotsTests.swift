import XCTest
// ci-screens: WatchBots, MatchCards, ScoreStrip, HomeShell

/// Watch bots, Kubb's third tile on Home: the wide view and the thrower's, MENU with no
/// RESIGN, the end card, the next match by itself, STOP THE BOTS and HOME. Every service
/// points at port 1, so nothing leaves the simulator.
@MainActor final class WatchBotsTests: XCTestCase {
  private let app = XCUIApplication()

  private func start(over: Bool = false) {
    continueAfterFailure = false
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-watchView", "wide", "-AppleLanguages", "(en)"]
    app.launchEnvironment["SOCIAL"] = "accounts"
    app.launchEnvironment["HOME_MODE"] = "kubb"
    app.launchEnvironment["KEPT_MATCH_REVIEW"] = UUID().uuidString
    app.launchEnvironment["BOTS_REVIEW"] = over ? "over" : nil
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    XCTAssertTrue(app.buttons["look-watch"].waitForExistence(timeout: 16))
  }

  private func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
  private func tap(_ id: String, wait: TimeInterval = 12) {
    XCTAssertTrue(control(id).waitForExistence(timeout: wait), id)
    control(id).tap()
  }

  private func picture(_ name: String) {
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

  func testTheViewsTheMenuAndHome() {
    start()
    picture("home-kubb")
    app.buttons["look-watch"].tap()
    XCTAssertTrue(control("status-pill").waitForExistence(timeout: 20))
    XCTAssertTrue(control("score-strip").label.contains("North") && control("score-strip").label.contains("South"))
    XCTAssertTrue(control("status-watch").exists)
    XCTAssertTrue(control("status-pill").label.hasPrefix("North"), control("status-pill").label)
    XCTAssertEqual(control("watch-view").label, "THROWER'S VIEW")
    Thread.sleep(forTimeInterval: 1)
    picture("bots-wide")
    tap("watch-view")
    let wide = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'WIDE VIEW'"), object: control("watch-view"))
    XCTAssertEqual(XCTWaiter.wait(for: [wide], timeout: 5), .completed)
    Thread.sleep(forTimeInterval: 1)
    picture("bots-thrower")
    tap("menu")
    XCTAssertTrue(app.buttons["HOME"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["RESIGN"].exists, "nobody's to give up")
    picture("bots-menu")
    app.buttons["Wide"].firstMatch.tap()
    tap("menu-back")
    let thrower = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "THROWER'S VIEW"), object: control("watch-view"))
    XCTAssertEqual(XCTWaiter.wait(for: [thrower], timeout: 5), .completed, "MENU's View")
    tap("menu")
    app.buttons["HOME"].firstMatch.tap()
    XCTAssertTrue(app.buttons["look-watch"].waitForExistence(timeout: 8))
    // nothing of it is the player's: the Backyard still offers a new game
    XCTAssertEqual(control("look-backyard-play").label, "Play the Backyard")
  }

  func testTheEndTheNextMatchAndStop() {
    start(over: true)
    app.buttons["look-watch"].tap()
    XCTAssertTrue(control("bots-title").waitForExistence(timeout: 40))
    XCTAssertEqual(control("bots-title").label, "South wins")
    XCTAssertEqual(control("bots-how").label, "North resigned")
    XCTAssertEqual(control("bots-note").label, "The next match starts in 20 seconds.")
    for paid in ["end-chips", "end-badges", "winner"] { XCTAssertFalse(control(paid).exists, paid) }
    Thread.sleep(forTimeInterval: 1)
    picture("bots-end")
    tap("bots-stop")
    XCTAssertTrue(control("bots-note").waitForNonExistence(timeout: 3))
    XCTAssertFalse(control("bots-stop").exists)
    // held past the 20 seconds
    Thread.sleep(forTimeInterval: 22)
    XCTAssertTrue(control("bots-title").exists)
    tap("bots-sheet")
    XCTAssertTrue(app.staticTexts["Score sheet"].waitForExistence(timeout: 5))
    app.buttons["BACK"].firstMatch.tap()
    tap("bots-next")
    XCTAssertTrue(control("bots-title").waitForNonExistence(timeout: 5))
    XCTAssertTrue(control("status-pill").label.hasPrefix("South"), control("status-pill").label)
  }

  func testTheNextMatchStartsByItself() {
    start(over: true)
    app.buttons["look-watch"].tap()
    XCTAssertTrue(control("bots-title").waitForExistence(timeout: 40))
    XCTAssertTrue(control("bots-title").waitForNonExistence(timeout: 30))
    XCTAssertTrue(control("status-pill").waitForExistence(timeout: 5))
    tap("menu")
    app.buttons["HOME"].firstMatch.tap()
    XCTAssertTrue(app.buttons["look-watch"].waitForExistence(timeout: 8))
  }
}

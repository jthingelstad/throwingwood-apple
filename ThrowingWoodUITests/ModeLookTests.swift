import XCTest
// ci-screens: DevelopmentGameView KubbRenderer

/// Speed and Power as they are played: the score over the pitch, the throw, and the end
/// card with its way back in. Every service points at port 1, so nothing leaves the
/// simulator. German and large text are for looking at, minutes long, and run only on
/// request: `TEST_RUNNER_TW_MODE_PICTURES=1` in xcodebuild's environment, and on its side
/// (an iPad's wide layout) with `TEST_RUNNER_TW_MODE_TURNED=1`.
@MainActor final class ModeLookTests: XCTestCase {
  func testKingRace() { play("speed", shot: "race", parts: ["hand.raceTime"]) }
  func testKingRaceInGerman() throws { try onRequest(); play("speed", shot: "race", "de", parts: ["hand.raceTime"]) }
  func testKubb99() { play("speed", shot: "many", game: "many", parts: ["hand.standings"]) }
  func testKubb99InGerman() throws { try onRequest(); play("speed", shot: "many", "de", game: "many", parts: ["hand.standings"]) }
  func testKubb99InLargeText() throws {
    try onRequest()
    play("speed", shot: "many", game: "many", text: "UICTContentSizeCategoryAccessibilityXL", parts: ["hand.standings"])
  }
  func testPower() { play("power", shot: "power", parts: ["hand.power"]) }
  func testPowerInGerman() throws { try onRequest(); play("power", shot: "power", "de", parts: ["hand.power"]) }
  func testPowerInLargeText() throws {
    try onRequest()
    play("power", shot: "power", text: "UICTContentSizeCategoryAccessibilityXL", parts: ["hand.power"])
  }

  /// Baseball's foot from Home: the lag, and an inning.
  func testBaseball() throws { try onRequest(); play("baseball", shot: "baseball", parts: ["hand.lineScore"]) }

  /// A finished game played again, both sides' throws.
  func testKingRaceReplay() throws { try onRequest(); replay("speed") }
  func testKubb99Replay() throws { try onRequest(); replay("speed", game: "many") }
  func testPowerReplay() throws { try onRequest(); replay("power") }

  private func replay(_ mode: String, game: String? = nil) {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    app.launchEnvironment["TW_TEST_THROW"] = "best"
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func tap(_ id: String) {
      XCTAssertTrue(control(id).waitForExistence(timeout: 16), id)
      for _ in 0..<4 where !control(id).isHittable { app.swipeUp(velocity: .slow) }
      control(id).tap()
    }
    func leave() {
      let end = Date().addingTimeInterval(40)
      while Date() < end, !control("hand.endTitle").waitForExistence(timeout: 1) {
        if control("hand.resign.yes").exists, control("hand.resign.yes").isHittable { control("hand.resign.yes").tap() }
        else if control("hand.resign").exists, control("hand.resign").isHittable { control("hand.resign").tap() }
        else if control("hand.menu").exists, control("hand.menu").isHittable { control("hand.menu").tap() }
      }
      XCTAssertTrue(control("hand.endTitle").exists)
      // the others race on, and the game is whole once they are done
      if game != nil { XCTAssertTrue(control("hand.finishing").waitForNonExistence(timeout: 180)) }
    }
    func open() {
      app.launch()
      HomeAccountChipTests.pastTheOpening(app)
      HomeModesTests.open(app, mode)
      XCTAssertTrue(control("hand.exit").waitForExistence(timeout: 30))
      if let game, control("hand.mode." + game).exists { tap("hand.mode." + game) }
    }
    open()
    if control("hand.resume").waitForExistence(timeout: 3) { tap("hand.resume"); leave(); app.terminate(); open() }
    tap(mode == "speed" ? "hand.game." + (game ?? "kingrace") : "hand.start")
    XCTAssertTrue(control("hand.status").waitForExistence(timeout: 12))
    Thread.sleep(forTimeInterval: 4)
    XCTAssertTrue(control("hand.board").waitForExistence(timeout: 20))
    XCTAssertTrue(app.throwBaton(), "a baton left the hand")
    Thread.sleep(forTimeInterval: 9)
    leave()
    app.terminate()
    open()
    tap("hand.replay")
    for n in 1...12 {
      Thread.sleep(forTimeInterval: 1.2)
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "look-replay-\(game ?? mode)-" + String(format: "%02d", n)
      shot.lifetime = .keepAlways
      add(shot)
    }
    XCTAssertEqual(app.alerts.count, 0)
  }

  private func onRequest() throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] == nil, "pictures, on request")
  }

  private func play(_ mode: String, shot: String, _ language: String = "en", game: String? = nil, text: String? = nil,
                    parts: [String]) {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(\(language))"]
    if let text { app.launchArguments += ["-UIPreferredContentSizeCategoryName", text] }
    app.launchEnvironment["SOCIAL"] = "accounts"
    app.launchEnvironment["MODE_SAVES_REVIEW"] = UUID().uuidString
    app.launchEnvironment["TW_TEST_THROW"] = "best"
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func tap(_ id: String) {
      let element = control(id)
      XCTAssertTrue(element.waitForExistence(timeout: 12), id)
      // up to it, and back where the swipe went past
      for i in 0..<6 where !element.isHittable { if i < 3 { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) } }
      XCTAssertTrue(element.isHittable, id)
      element.tap()
    }
    func picture(_ name: String) {
      let shotPicture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shotPicture.name = "look-\(shot)-\(language)\(text == nil ? "" : "-large")-\(name)"
      shotPicture.lifetime = .keepAlways
      add(shotPicture)
    }
    if ProcessInfo.processInfo.environment["TW_MODE_TURNED"] != nil { XCUIDevice.shared.orientation = .landscapeLeft }
    defer { XCUIDevice.shared.orientation = .portrait }
    let looking = ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] != nil
    // on request the hand is pictured too: the test's swing waits at each mark
    func swing() {
      if looking {
        control("hand.board").tap()
        picture("hand-power")
        Thread.sleep(forTimeInterval: 1.4)
        control("hand.board").tap()
        picture("hand-release")
      }
      XCTAssertTrue(app.throwBaton(), "a baton left the hand")
    }
    func open() {
      app.launch()
      HomeAccountChipTests.pastTheOpening(app)
      HomeModesTests.open(app, mode)
      XCTAssertTrue(control("hand.exit").waitForExistence(timeout: 30))
      if let game, control("hand.mode." + game).exists { tap("hand.mode." + game) } // the other one is waiting
    }
    // out of Kubb 99 the end shows at once, and again when the others are done
    func resign(_ out: () -> Void = {}) {
      // The race runs on, and may end on its own here. A hosted runner once found the menu
      // out of reach for a moment too: look again, for half a minute at most.
      let end = Date().addingTimeInterval(30)
      while Date() < end, !control("hand.endTitle").waitForExistence(timeout: 1) {
        if control("hand.resign.yes").exists, control("hand.resign.yes").isHittable { picture("resign"); control("hand.resign.yes").tap() }
        else if control("hand.resign").exists, control("hand.resign").isHittable { control("hand.resign").tap() }
        else if control("hand.menu").exists, control("hand.menu").isHittable { control("hand.menu").tap() }
      }
      XCTAssertTrue(control("hand.endTitle").waitForExistence(timeout: 20))
      guard control("hand.finishing").exists else { return }
      out()
      // The bots' race is hurried on by the frame, so a hosted runner that draws few of them
      // takes minutes: 65 to 117 seconds in green runs, and over 120 twice.
      XCTAssertTrue(control("hand.finishing").waitForNonExistence(timeout: 300))
    }
    open()
    // a game an earlier test left behind
    if control("hand.resume").exists { tap("hand.resume"); resign(); app.terminate(); open() }
    picture("setup")
    tap(mode == "speed" ? "hand.game." + (game ?? "kingrace") : "hand.start")
    Thread.sleep(forTimeInterval: 1.2)
    picture("start")
    XCTAssertTrue(control("hand.status").waitForExistence(timeout: 12))
    let end = Date().addingTimeInterval(45)
    var thrown = 0
    while Date() < end, thrown < 3 {
      if control("hand.skipBot").exists { control("hand.skipBot").tap() }
      else if control("hand.batFirst").exists { control("hand.batFirst").tap() }
      else if control("hand.board").exists { swing(); thrown += 1; Thread.sleep(forTimeInterval: 1); picture("throw\(thrown)") }
      else { Thread.sleep(forTimeInterval: 0.5) }
    }
    XCTAssertGreaterThan(thrown, 0)
    while Date() < end, !control("hand.board").exists {
      if control("hand.skipBot").exists { control("hand.skipBot").tap() }
      else if control("hand.batFirst").exists { control("hand.batFirst").tap() }
      Thread.sleep(forTimeInterval: 0.4)
    }
    picture("play")
    if mode == "power" {
      // the meter slides the tray of moves out beside it, over the pitch, and takes it back
      tap("hand.shop")
      XCTAssertTrue(control("hand.tray").waitForExistence(timeout: 5))
      XCTAssertTrue(control("hand.buy.bomb").exists)
      XCTAssertFalse(control("hand.buy.bomb").isEnabled)
      Thread.sleep(forTimeInterval: 0.6)
      picture("tray")
      tap("hand.shop")
      XCTAssertTrue(control("hand.tray").waitForNonExistence(timeout: 5))
      XCTAssertTrue(control("hand.board").waitForExistence(timeout: 5))
    }
    // Kubb's own foot: a plate opens large, and a tap outside closes it and throws nothing
    if control("hand.board").exists {
      for plate in ["Arc", "Tilt"] where language == "en" {
        // a kubb thrown back is spun, not tilted
        let closed = app.buttons.matching(NSPredicate(format: "label IN %@", plate == "Tilt" ? ["Tilt", "Spin"] : [plate])).firstMatch
        XCTAssertTrue(closed.waitForExistence(timeout: 5), plate)
        closed.tap()
        Thread.sleep(forTimeInterval: 0.6)
        picture(plate.lowercased())
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.45)).tap()
        XCTAssertTrue(control("hand.board").waitForExistence(timeout: 5), "no throw was made")
        XCTAssertTrue(control("hand.menu").isHittable, "the pause button is over the plates")
      }
    }
    resign {
      XCTAssertTrue(control("hand.standings").exists)
      picture("out")
    }
    for part in parts { XCTAssertTrue(control(part).exists, part) }
    picture("end")
    tap("hand.again")
    XCTAssertTrue(control("hand.status").waitForExistence(timeout: 12))
    // a second Kubb 99 is left as it stands: its bots would take a minute more
    if game == nil { resign() }
  }

  /// A brand-new player's Home, on an app just installed: the modes locked, and a tap on one
  /// starts nothing.
  func testHomeOfANewPlayer() throws { try onRequest(); locked("en") }
  func testHomeOfANewPlayerInGerman() throws { try onRequest(); locked("de") }
  func testHomeOfANewPlayerInLargeText() throws { try onRequest(); locked("en", text: "UICTContentSizeCategoryAccessibilityXL") }

  private func locked(_ language: String, text: String? = nil) {
    continueAfterFailure = false
    let app = XCUIApplication()
    // new, whatever an earlier test finished on this simulator; and Baseball, which none of
    // this file's tests leaves a game open in
    app.launchArguments = ["-pitch.finishedGame", "NO", "-pitch.handFinished", "NO", "-pitch.throwsMade", "0",
      "-pitch.upgradeAsked", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(\(language))"]
    if let text { app.launchArguments += ["-UIPreferredContentSizeCategoryName", text] }
    app.launchEnvironment["SOCIAL"] = "accounts"
    app.launchEnvironment["MODE_SAVES_REVIEW"] = UUID().uuidString
    app.launchEnvironment["HOME_MODE"] = "kubb"
    app.launchEnvironment["TW_TEST_THROW"] = "best"
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    let row = HomeModesTests.list(app, "baseball", locked: true)
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "look-locked-\(language)\(text == nil ? "" : "-large")"
    shot.lifetime = .keepAlways
    add(shot)
    row.tap()
    XCTAssertFalse(app.descendants(matching: .any)["hand.start"].firstMatch.waitForExistence(timeout: 2))
    XCTAssertTrue(row.exists)
    XCTAssertFalse(app.descendants(matching: .any)["mode.baseball"].firstMatch.exists)
  }
}

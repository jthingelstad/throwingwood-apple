import XCTest
// ci-screens: HomeShell, HomeModesView, UpdateCards

/// The modes on Home as the web has them: the picture and its arrows, a swipe, the list of
/// them all, a mode's card and levels, and a brand-new player's locks. Every service points
/// at port 1, so nothing leaves the simulator. Pictures in German and large text on request:
/// `TEST_RUNNER_TW_MODE_PICTURES=1`.
@MainActor final class HomeModesTests: XCTestCase {
  static let modes = ["Kubb", "Baseball Kubb", "Power Kubb", "Speed Kubb"]
  private let app = XCUIApplication()

  private func start(new: Bool = false, language: String = "en", text: String? = nil, mode: String = "kubb") {
    continueAfterFailure = false
    app.launchArguments = ["-pitch.handTaught", "YES", "-AppleLanguages", "(\(language))"]
    // asked already, or a measured lag would count this phone as one from before 4.0
    app.launchArguments += new
      ? ["-pitch.finishedGame", "NO", "-pitch.handFinished", "NO", "-pitch.throwsMade", "0", "-pitch.upgradeAsked", "YES"]
      : ["-pitch.finishedGame", "YES"]
    if let text { app.launchArguments += ["-UIPreferredContentSizeCategoryName", text] }
    app.launchEnvironment["SOCIAL"] = "accounts"
    app.launchEnvironment["HOME_MODE"] = mode
    // no game an earlier test left, of a mode or of Kubb, here or on a pitch
    app.launchArguments += ["-pitch.onlineGames", ""]
    app.launchEnvironment["MODE_SAVES_REVIEW"] = UUID().uuidString
    app.launchEnvironment["KEPT_MATCH_REVIEW"] = UUID().uuidString
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    XCTAssertTrue(control("modes-now").waitForExistence(timeout: 16))
  }
  /// The list of them all from Home, up to the mode's tile.
  static func list(_ app: XCUIApplication, _ mode: String, locked: Bool = false) -> XCUIElement {
    let now = app.descendants(matching: .any)["modes-now"].firstMatch
    XCTAssertTrue(now.waitForExistence(timeout: 20), "the modes on Home")
    now.tap()
    let tile = app.descendants(matching: .any)[(locked ? "mode-locked." : "mode.") + mode].firstMatch
    XCTAssertTrue(tile.waitForExistence(timeout: 8), mode)
    for _ in 0..<8 where !tile.isHittable { app.swipeUp(velocity: .slow) }
    return tile
  }
  /// A mode's set-up from Home, for the other tests too: picked from the list, then its PLAY.
  static func open(_ app: XCUIApplication, _ mode: String) {
    list(app, mode).tap()
    let play = app.descendants(matching: .any)["mode-play"].firstMatch
    XCTAssertTrue(play.waitForExistence(timeout: 8), "\(mode)'s card")
    // a button whose edge shows behind the tab bar counts as hittable, and the tap misses it
    let bar = app.descendants(matching: .any)["look-gamebar"].firstMatch
    for _ in 0..<8 where !play.isHittable || (bar.exists && play.frame.midY > bar.frame.minY) { app.swipeUp(velocity: .slow) }
    play.tap()
  }

  private func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
  private func shows(_ name: String, line: UInt = #line) {
    let now = NSPredicate(format: "label BEGINSWITH %@", name + ".")
    expectation(for: now, evaluatedWith: control("modes-now"))
    waitForExpectations(timeout: 5)
  }
  private func picture(_ name: String) {
    Thread.sleep(forTimeInterval: 0.9)
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "home-\(name)"
    shot.lifetime = .keepAlways
    add(shot)
  }
  private func swipe(_ dx: CGFloat) {
    let middle = control("modes-now").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
    middle.press(forDuration: 0.02, thenDragTo: middle.withOffset(CGVector(dx: dx, dy: 8)), withVelocity: .fast, thenHoldForDuration: 0)
  }

  /// Left goes on and round the end, right goes back; a short one changes nothing.
  func testASwipeGoesThroughEveryModeAndOneOpens() {
    start()
    shows("Kubb")
    XCTAssertTrue(control("look-backyard-play").exists)
    picture("kubb")
    for name in Self.modes.dropFirst() + ["Kubb"] {
      swipe(-120)
      shows(name)
      if name != "Kubb" { XCTAssertTrue(control("mode-play").exists); picture(name) }
    }
    swipe(120)
    shows("Speed Kubb")
    swipe(-24)
    shows("Speed Kubb")
    XCTAssertFalse(control("modes-all").exists, "a swipe is no tap")
    // kept for the next visit
    app.terminate()
    app.launchEnvironment["HOME_MODE"] = nil
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    shows("Speed Kubb")
    control("mode-play").tap()
    XCTAssertTrue(control("hand.start").waitForExistence(timeout: 30) || control("hand.resume").exists || control("hand.game.kingrace").exists)
  }

  func testTheArrowsTheListAndTheLevel() {
    start()
    control("modes-next").tap()
    shows("Baseball Kubb")
    control("modes-prev").tap()
    control("modes-prev").tap()
    shows("Speed Kubb")
    control("modes-now").tap()
    XCTAssertTrue(control("mode.power").waitForExistence(timeout: 5))
    XCTAssertTrue(control("mode.speed").isSelected)
    picture("list")
    control("mode.power").tap()
    shows("Power Kubb")
    XCTAssertFalse(control("modes-all").exists)
    control("mode-level").tap()
    XCTAssertTrue(control("mode-level.pro").waitForExistence(timeout: 5))
    picture("levels")
    control("mode-level.pro").tap()
    XCTAssertTrue(control("mode-card-line").label.contains("Pro"))
    control("modes-now").tap()
    XCTAssertTrue(control("modes-close").waitForExistence(timeout: 5))
    control("modes-close").tap()
    XCTAssertTrue(control("modes-all").waitForNonExistence(timeout: 5))
    shows("Power Kubb")
  }

  /// The first screen says that a newer version is out, and the site's announcement until its
  /// close; both beside a PLAY that still opens the game.
  func testTheNoticesAreOnHome() {
    let said = "The 4.0 cup starts on Saturday. Everyone can join. \(Int.random(in: 1000...9999))"
    app.launchEnvironment["UPDATE_REVIEW"] = "available"
    app.launchEnvironment["ANNOUNCEMENT_REVIEW"] = said
    start()
    let notices = control("home-notices")
    XCTAssertTrue(notices.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["UPDATE"].firstMatch.isHittable)
    XCTAssertTrue(app.staticTexts[said].isHittable)
    for id in ["modes-now", "modes-prev", "modes-next", "look-backyard-play"] {
      XCTAssertFalse(notices.frame.intersects(control(id).frame.insetBy(dx: 2, dy: 2)), id)
    }
    picture("notices")
    control("close-announcement").tap()
    XCTAssertTrue(app.staticTexts[said].waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["UPDATE"].firstMatch.exists, "a newer version is still out")
    app.terminate()
    app.launchEnvironment["UPDATE_REVIEW"] = nil
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    XCTAssertTrue(control("modes-now").waitForExistence(timeout: 16))
    XCTAssertFalse(notices.exists, "closed for good")
  }

  /// A brand-new player looks at every mode and opens none; the next visit is Kubb's.
  func testANewPlayersModesAreLocked() {
    start(new: true)
    control("modes-next").tap()
    shows("Baseball Kubb")
    XCTAssertEqual(control("mode-locked-line").label, "Finish a game of Kubb to open this mode.")
    for id in ["mode-play", "mode-level", "mode-friend"] { XCTAssertFalse(control(id).exists, id) }
    picture("locked")
    control("modes-now").tap()
    let locked = control("mode-locked.baseball")
    XCTAssertTrue(locked.waitForExistence(timeout: 5))
    XCTAssertTrue(locked.label.contains("Finish a game of Kubb to open this mode."))
    picture("locked-list")
    locked.tap()
    XCTAssertFalse(control("hand.start").waitForExistence(timeout: 2))
    XCTAssertTrue(control("modes-all").exists)
    app.terminate()
    app.launchEnvironment["HOME_MODE"] = nil
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    shows("Kubb")
  }

  /// An iPad on its side or a wide window: the picture in the middle of the window with the
  /// mode's card and the tiles in the corners under it, none over another, and the keys.
  func testAWideWindowHasThePictureInTheMiddle() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("an iPad's width") }
    XCUIDevice.shared.orientation = .landscapeLeft
    defer { XCUIDevice.shared.orientation = .portrait }
    start()
    let window = app.windows.firstMatch.frame
    for name in Self.modes {
      shows(name)
      let kubb = name == "Kubb"
      let now = control("modes-now").frame, card = control(kubb ? "look-backyard-play" : "mode-card").frame
      let friend = control(kubb ? "look-friend" : "mode-friend").frame
      XCTAssertEqual(now.midX, window.midX, accuracy: 2, name)
      XCTAssertFalse(now.intersects(card) || now.intersects(friend), "\(name): clear of the corners")
      XCTAssertLessThan(card.maxX, friend.minX, name)
      XCTAssertLessThan(card.maxY, window.maxY, name)
      picture("wide-" + name)
      app.typeKey(.rightArrow, modifierFlags: [])
    }
    shows("Kubb")
    app.typeKey(.leftArrow, modifierFlags: [])
    shows("Speed Kubb")
    control("modes-now").tap()
    XCTAssertTrue(control("mode.power").waitForExistence(timeout: 5))
    let row = Self.modes.indices.map { control("mode." + ["kubb", "baseball", "power", "speed"][$0]).frame.minY }
    XCTAssertEqual(row.min()!, row.max()!, accuracy: 2, "all in one row")
    picture("wide-list")
  }

  /// Each mode's rules and the card its PLAY opens, to lay beside the web's.
  func testSetupsAndRules() throws { try setups("en") }
  func testSetupsAndRulesInGerman() throws { try setups("de") }
  private func setups(_ language: String) throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] == nil, "pictures, on request")
    for mode in ["baseball", "power", "speed"] {
      start(language: language, mode: mode)
      control("mode-how").tap()
      XCTAssertTrue(control("mode-rules-close").waitForExistence(timeout: 5), mode)
      picture("rules-\(mode)-\(language)")
      control("mode-rules-close").tap()
      XCTAssertTrue(control("mode-rules-close").waitForNonExistence(timeout: 5), mode)
      control("mode-play").tap()
      XCTAssertTrue(control("hand.exit").waitForExistence(timeout: 12), mode)
      if control("hand.fresh").waitForExistence(timeout: 2) { picture("kept-\(mode)-\(language)"); control("hand.fresh").tap() }
      XCTAssertTrue(control(mode == "speed" ? "hand.game.kingrace" : "hand.start").waitForExistence(timeout: 5), mode)
      picture("setup-\(mode)-\(language)")
      app.terminate()
    }
  }

  func testInGerman() throws { try pictures("de") }
  func testInLargeText() throws { try pictures("en", text: "UICTContentSizeCategoryAccessibilityXL") }
  private func pictures(_ language: String, text: String? = nil) throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] == nil, "pictures, on request")
    let tag = language + (text == nil ? "" : "-large")
    start(language: language, text: text, mode: "power")
    picture("power-\(tag)")
    control("modes-now").tap()
    XCTAssertTrue(control("mode.power").waitForExistence(timeout: 5))
    picture("list-\(tag)")
  }
}

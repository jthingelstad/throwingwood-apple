import XCTest
// ci-screens: HomeShell Settings

/// The home's top bar signed out (3.1, the web's TopBar): SIGN IN sits between the logo
/// and the gear, clear of both at the default and the largest text sizes, and opens the
/// sign-in card; the gear pushes Settings, a page of the device's rows. Signed out the
/// bar at the foot has Pitches and PLAY. Every service points at port 1, so nothing leaves the simulator.
/// `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the xcodebuild line also saves the pictures.
@MainActor final class HomeAccountChipTests: XCTestCase {
  /// `kept`: a match file of the test's own, so its game is not there for the next test.
  private func home(accessibilitySize: Bool, kept: UUID? = nil) -> XCUIApplication {
    let app = XCUIApplication()
    if let kept { app.launchEnvironment["KEPT_MATCH_REVIEW"] = kept.uuidString }
    app.launchEnvironment["SOCIAL"] = "accounts"
    app.launchEnvironment["HOME_MODE"] = "kubb"
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    let category = accessibilitySize ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
    app.launchArguments += ["-UIPreferredContentSizeCategoryName", category]
    app.launch()
    Self.pastTheOpening(app)
    return app
  }

  /// The opening plays over the home at launch and a tap skips it: wait for it to go.
  static func pastTheOpening(_ app: XCUIApplication) {
    let skip = app.buttons["opening-skip"]
    _ = app.buttons["home-settings"].waitForExistence(timeout: 15)
    let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: skip)
    _ = XCTWaiter.wait(for: [gone], timeout: 10)
  }

  private func save(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
    let file = "\(dir)/\(device.replacingOccurrences(of: " ", with: "-"))-\(name).png"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: file))
  }

  private func checkMasthead(accessibilitySize: Bool, name: String) {
    let app = home(accessibilitySize: accessibilitySize)
    let chip = app.buttons["home-signin"]
    XCTAssertTrue(chip.appears(within: 15), "SIGN IN shows on home while signed out")
    let title = app.descendants(matching: .any)["look-logo"]
    let gear = app.buttons["Settings"]
    XCTAssertTrue(title.exists && gear.exists)
    XCTAssertFalse(chip.frame.intersects(title.frame), "the chip crowds the title: \(chip.frame) \(title.frame)")
    XCTAssertFalse(chip.frame.intersects(gear.frame))
    XCTAssertGreaterThanOrEqual(chip.frame.height, 44)
    XCTAssertLessThanOrEqual(chip.frame.maxX, app.windows.firstMatch.frame.maxX)
    save("home-\(name)")
    chip.tap()
    XCTAssertTrue(app.textFields["signin-email"].appears(within: 5), "the sign-in card opens")
    save("signin-\(name)")
  }

  func testTheGearOpensSettingsOverTheTabs() {
    let app = home(accessibilitySize: false)
    let gear = app.buttons["home-settings"]
    XCTAssertTrue(gear.appears(within: 15))
    gear.tap()
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    XCTAssertTrue(any("settings-title").appears(within: 5), "Settings opens")
    // over the tab, as the web's: the top bar and the tab bar stay
    XCTAssertTrue(any("look-topbar").exists, "the top bar stays over Settings")
    XCTAssertTrue(app.buttons["tab-pitches"].exists, "and the tab bar")
    XCTAssertTrue(any("settings-device").exists && any("settings-games").exists, "its sections")
    XCTAssertFalse(any("settings-account").exists, "signed out, no Account section")
    // a row with choices opens a centred card of them
    app.buttons["menu-throw"].tap()
    XCTAssertTrue(any("menu-throw-pick").appears(within: 5), "Throw's choices in a card")
    save("settings-throw")
    app.buttons["menu-throw-pick-close"].tap()
    XCTAssertFalse(any("menu-throw-pick").waitForExistence(timeout: 1), "× closes it")
    save("settings-page")
    app.buttons["settings-back"].tap()
    XCTAssertTrue(app.buttons["look-backyard-play"].appears(within: 5), "back to PLAY")
    // a tab picked over Settings closes it
    gear.tap()
    XCTAssertTrue(any("settings-title").appears(within: 5))
    app.buttons["tab-pitches"].tap()
    XCTAssertTrue(any("pick-title").appears(within: 5), "the tab picked")
    XCTAssertFalse(any("settings-title").exists, "Settings closed")
  }

  /// About, the row at the foot of Settings: the name, the version and the credits.
  func testAboutOpensFromTheFootOfSettings() {
    let app = home(accessibilitySize: false)
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    XCTAssertTrue(app.buttons["home-settings"].appears(within: 15))
    app.buttons["home-settings"].tap()
    XCTAssertTrue(any("settings-title").appears(within: 5))
    let row = app.buttons["settings-about"]
    // clear of the tab bar, which it scrolls under (and is called hittable there)
    let bar = any("look-gamebar")
    for _ in 0..<4 where !row.isHittable || (bar.exists && row.frame.maxY > bar.frame.minY) { app.swipeUp() }
    XCTAssertEqual(row.label, "About")
    row.tap()
    XCTAssertTrue(any("about-name").appears(within: 5), "About opens")
    XCTAssertTrue(any("about-version").exists)
    XCTAssertTrue(any("about-lede").label.contains("Jamie Thingelstad"))
    XCTAssertTrue(app.links["Kubb Engine"].exists, "the credits have their links")
    save("about")
    app.buttons["about-close"].tap()
    XCTAssertFalse(any("about-name").waitForExistence(timeout: 1), "× closes it")
    XCTAssertTrue(any("settings-title").exists, "back on Settings")
  }

  func testSignedOutHasPitchesAndPlay() {
    let app = home(accessibilitySize: false)
    let play = app.buttons["look-backyard-play"]
    XCTAssertTrue(play.appears(within: 15), "PLAY is the first tab")
    XCTAssertTrue(app.buttons["look-friend"].exists && app.buttons["look-practice"].exists)
    XCTAssertTrue(app.buttons["look-chipline"].exists, "a guest is asked to sign in for chips")
    XCTAssertTrue(app.buttons["tab-pitches"].exists && app.buttons["tab-play"].exists)
    for gone in ["tab-locker", "tab-badges", "tab-you", "home-account"] {
      XCTAssertFalse(app.buttons[gone].exists, "\(gone) is for players signed in")
    }
    save("play")
    app.buttons["tab-pitches"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["pick-title"].appears(within: 5), "Pitches")
    XCTAssertTrue(app.buttons["pick-new"].exists, "NEW PITCH beside the title")
    save("pitches")
    app.buttons["tab-play"].tap()
    XCTAssertTrue(play.appears(within: 5), "back to PLAY")
  }

  /// A Backyard game left with HOME: the button that goes on with it says so, and the app
  /// opens on Home the next time, not in the game.
  func testAGameLeftIsOfferedOnHome() {
    let kept = UUID()
    var app = home(accessibilitySize: false, kept: kept)
    func play() -> XCUIElement { app.buttons["look-backyard-play"] }
    XCTAssertTrue(play().appears(within: 15))
    play().tap()
    let skip = app.buttons["hand.skipLesson"]
    if skip.waitForExistence(timeout: 6) { skip.tap() }
    let menu = app.buttons["Menu"]
    XCTAssertTrue(menu.appears(within: 15), "the match")
    menu.tap()
    app.buttons["HOME"].firstMatch.tap()
    XCTAssertTrue(play().appears(within: 10))
    XCTAssertEqual(play().label, "Resume, Backyard")
    save("left-game")
    app.terminate()
    app = home(accessibilitySize: false, kept: kept)
    XCTAssertTrue(play().appears(within: 15), "Home, not the game")
    XCTAssertEqual(play().label, "Resume, Backyard")
    play().tap()
    XCTAssertTrue(app.buttons["Menu"].appears(within: 15), "the same game goes on")
    // closed in the middle of it, the app opens in it again
    app.terminate()
    app.launch()
    XCTAssertTrue(app.buttons["Menu"].appears(within: 20))
  }

  /// A window as wide as the web's WIDE_QUERY (an iPad on its side): one bar at the top
  /// carries the tabs, and no game bar at the foot.
  func testAWideWindowHasOneBar() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("an iPad's width") }
    XCUIDevice.shared.orientation = .landscapeLeft
    defer { XCUIDevice.shared.orientation = .portrait }
    let app = home(accessibilitySize: false)
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    XCTAssertTrue(any("look-widebar").appears(within: 10), "the wide bar")
    XCTAssertFalse(any("look-gamebar").exists, "no game bar at the foot")
    XCTAssertTrue(app.buttons["look-backyard-play"].exists && app.buttons["tab-pitches"].exists)
    save("wide-play")
    app.buttons["tab-pitches"].tap()
    XCTAssertTrue(any("pick-title").appears(within: 5), "Pitches in one paper panel")
    save("wide-pitches")
  }

  /// Signed in on an iPad on its side (five tabs, your chips): the pill stands in the
  /// middle of the window whatever each side holds (Jamie, 2026-12-20: "The bar should be
  /// centered in the window"), and Pitches is a grid of cards with the facts a row leaves
  /// out (the review's invented pitches, PICK_REVIEW).
  func testAWideWindowCentresTheBarAndShowsPitchesAsCards() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("an iPad's width") }
    XCUIDevice.shared.orientation = .landscapeLeft
    defer { XCUIDevice.shared.orientation = .portrait }
    let app = XCUIApplication()
    app.launchEnvironment["SOCIAL"] = "accounts,pitches,badges,chips,emotes"
    app.launchEnvironment["REVIEW_ACCOUNT"] = "Birch Bandit"
    app.launchEnvironment["CHIPS_REVIEW"] = "locker"
    app.launchEnvironment["PICK_REVIEW"] = "list"
    app.launchEnvironment["HOME_TAB"] = "play"
    app.launchEnvironment["HOME_MODE"] = "kubb"
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launch()
    Self.pastTheOpening(app)
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    let pill = any("look-pill")
    XCTAssertTrue(pill.appears(within: 10), "the tabs' pill")
    XCTAssertTrue(app.buttons["tab-locker"].exists && app.buttons["home-account"].exists, "signed in: five tabs")
    let window = app.windows.firstMatch.frame
    XCTAssertEqual(pill.frame.midX, window.midX, accuracy: 1.5, "the pill is centred on the window")
    XCTAssertFalse(pill.frame.intersects(app.buttons["home-settings"].frame), "the gear clear of the pill")
    save("wide-signed-in-play")
    app.buttons["tab-pitches"].tap()
    XCTAssertTrue(any("pick-title").appears(within: 5))
    let cards = app.descendants(matching: .any).matching(identifier: "pick-row")
    XCTAssertTrue(cards.firstMatch.appears(within: 10), "the pitches' cards")
    let tops = (0..<cards.count).map { cards.element(boundBy: $0).frame.minY.rounded() }
    XCTAssertGreaterThan(tops.filter { $0 == tops.first }.count, 1, "cards side by side: \(tops)")
    XCTAssertTrue(any("pick-row-facts").exists, "a card says more than its row")
    XCTAssertEqual(pill.frame.midX, window.midX, accuracy: 1.5, "still centred on Pitches")
    save("wide-signed-in-pitches")
  }

  func testSignInSitsInTheMastheadAndOpensTheCard() {
    checkMasthead(accessibilitySize: false, name: "default")
  }

  func testSignInFitsAtTheLargestText() {
    checkMasthead(accessibilitySize: true, name: "xxxl")
  }
}

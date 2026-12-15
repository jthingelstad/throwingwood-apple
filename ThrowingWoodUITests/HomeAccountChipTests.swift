import XCTest

/// The home's top bar signed out (3.1, the web's TopBar): SIGN IN sits between the logo
/// and the gear, clear of both at the default and the largest text sizes, and opens the
/// sign-in card; the gear pushes Settings, a page of the device's rows. Signed out the
/// bar at the foot has Pitches and PLAY. Every service points at port 1, so nothing leaves the simulator.
/// `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the xcodebuild line also saves the pictures.
@MainActor final class HomeAccountChipTests: XCTestCase {
  private func home(accessibilitySize: Bool) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["SOCIAL"] = "accounts"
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
    XCTAssertTrue(chip.waitForExistence(timeout: 15), "SIGN IN shows on home while signed out")
    let title = app.descendants(matching: .any)["look-logo"]
    let gear = app.buttons["Settings"]
    XCTAssertTrue(title.exists && gear.exists)
    XCTAssertFalse(chip.frame.intersects(title.frame), "the chip crowds the title: \(chip.frame) \(title.frame)")
    XCTAssertFalse(chip.frame.intersects(gear.frame))
    XCTAssertGreaterThanOrEqual(chip.frame.height, 44)
    XCTAssertLessThanOrEqual(chip.frame.maxX, app.windows.firstMatch.frame.maxX)
    save("home-\(name)")
    chip.tap()
    XCTAssertTrue(app.textFields["signin-email"].waitForExistence(timeout: 5), "the sign-in card opens")
    save("signin-\(name)")
  }

  func testTheGearOpensSettingsOverTheTabs() {
    let app = home(accessibilitySize: false)
    let gear = app.buttons["home-settings"]
    XCTAssertTrue(gear.waitForExistence(timeout: 15))
    gear.tap()
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    XCTAssertTrue(any("settings-title").waitForExistence(timeout: 5), "Settings opens")
    // over the tab, as the web's: the top bar and the tab bar stay
    XCTAssertTrue(any("look-topbar").exists, "the top bar stays over Settings")
    XCTAssertTrue(app.buttons["tab-pitches"].exists, "and the tab bar")
    XCTAssertTrue(any("settings-device").exists && any("settings-games").exists, "its sections")
    XCTAssertFalse(any("settings-account").exists, "signed out, no Account section")
    // a row with choices opens a centred card of them
    app.buttons["menu-throw"].tap()
    XCTAssertTrue(any("menu-throw-pick").waitForExistence(timeout: 5), "Throw's choices in a card")
    save("settings-throw")
    app.buttons["menu-throw-pick-close"].tap()
    XCTAssertFalse(any("menu-throw-pick").waitForExistence(timeout: 1), "× closes it")
    save("settings-page")
    app.buttons["settings-back"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["look-hello"].waitForExistence(timeout: 5), "back to PLAY")
    // a tab picked over Settings closes it
    gear.tap()
    XCTAssertTrue(any("settings-title").waitForExistence(timeout: 5))
    app.buttons["tab-pitches"].tap()
    XCTAssertTrue(any("pick-title").waitForExistence(timeout: 5), "the tab picked")
    XCTAssertFalse(any("settings-title").exists, "Settings closed")
  }

  func testSignedOutHasPitchesAndPlay() {
    let app = home(accessibilitySize: false)
    let play = app.buttons["look-backyard-play"]
    XCTAssertTrue(play.waitForExistence(timeout: 15), "PLAY is the first tab")
    XCTAssertTrue(app.buttons["look-friend"].exists && app.buttons["look-practice"].exists)
    XCTAssertTrue(app.buttons["look-chipline"].exists, "a guest is asked to sign in for chips")
    XCTAssertTrue(app.buttons["tab-pitches"].exists && app.buttons["tab-play"].exists)
    for gone in ["tab-locker", "tab-badges", "tab-you", "home-account"] {
      XCTAssertFalse(app.buttons[gone].exists, "\(gone) is for players signed in")
    }
    save("play")
    app.buttons["tab-pitches"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["pick-title"].waitForExistence(timeout: 5), "Pitches")
    XCTAssertTrue(app.buttons["pick-new"].exists, "NEW PITCH beside the title")
    save("pitches")
    app.buttons["tab-play"].tap()
    XCTAssertTrue(play.waitForExistence(timeout: 5), "back to PLAY")
  }

  /// A window as wide as the web's WIDE_QUERY (an iPad on its side): one bar at the top
  /// carries the tabs, and no game bar at the foot.
  func testAWideWindowHasOneBar() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("an iPad's width") }
    XCUIDevice.shared.orientation = .landscapeLeft
    defer { XCUIDevice.shared.orientation = .portrait }
    let app = home(accessibilitySize: false)
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    XCTAssertTrue(any("look-widebar").waitForExistence(timeout: 10), "the wide bar")
    XCTAssertFalse(any("look-gamebar").exists, "no game bar at the foot")
    XCTAssertTrue(app.buttons["look-backyard-play"].exists && app.buttons["tab-pitches"].exists)
    save("wide-play")
    app.buttons["tab-pitches"].tap()
    XCTAssertTrue(any("pick-title").waitForExistence(timeout: 5), "Pitches in one paper panel")
    save("wide-pitches")
  }

  func testSignInSitsInTheMastheadAndOpensTheCard() {
    checkMasthead(accessibilitySize: false, name: "default")
  }

  func testSignInFitsAtTheLargestText() {
    checkMasthead(accessibilitySize: true, name: "xxxl")
  }
}

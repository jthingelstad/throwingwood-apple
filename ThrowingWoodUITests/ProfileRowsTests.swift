import XCTest

/// The You and Badges tabs and Settings' account rows (3.1, the web's you.jsx, badges.jsx
/// and settings.jsx). The review stand-ins answer the loads (REVIEW_ACCOUNT, BADGES_REVIEW,
/// PITCH_CARD_REVIEW, CHIPS_REVIEW) and every service points at port 1, so nothing leaves
/// the simulator. TW_SHOTS_DIR keeps a picture of each screen.
@MainActor final class ProfileRowsTests: XCTestCase {
  private func launch(_ social: String, chips: String? = nil) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["SOCIAL"] = social
    app.launchEnvironment["REVIEW_ACCOUNT"] = "Pine Otter"
    app.launchEnvironment["BADGES_REVIEW"] = "1"
    app.launchEnvironment["PITCH_CARD_REVIEW"] = "many"
    if let chips { app.launchEnvironment["CHIPS_REVIEW"] = chips }
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    return app
  }

  private func save(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
    let file = "\(dir)/\(device.replacingOccurrences(of: " ", with: "-"))-\(name).png"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: file))
  }

  func testYouShowsItsNumbersBadgesAndRows() {
    let app = launch("accounts,badges,pitches")
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    let you = app.buttons["home-account"]
    XCTAssertTrue(you.waitForExistence(timeout: 15), "signed in, the You tab")
    you.tap()
    XCTAssertTrue(any("profile-page").waitForExistence(timeout: 5), "the You tab opens")
    XCTAssertTrue(any("account-card").exists, "the face, the name and the tag")
    XCTAssertTrue(any("you-stats").waitForExistence(timeout: 5), "the three numbers")
    // the review badges: 9 played, 4 won
    XCTAssertEqual(any("you-games").label, "9 games")
    XCTAssertEqual(any("you-won").label, "44% won")
    XCTAssertTrue(any("you-badges").exists, "the badges' strip")
    XCTAssertTrue(any("account-pitches").waitForExistence(timeout: 5), "Your pitches")
    XCTAssertTrue(any("you-games-row").exists && any("you-settings-row").exists, "the other rows")
    XCTAssertFalse(any("settings-device").exists, "Settings is not on You")
    save("you")

    // Your pitches: three groups, ten made then SHOW 3 MORE
    any("account-pitches").tap()
    XCTAssertTrue(any("your-pitches").waitForExistence(timeout: 5), "the row opens Your pitches")
    XCTAssertTrue(any("your-pitches-group-made").exists, "Made by you")
    XCTAssertTrue(app.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS 'Fades in 9 days'")).count > 0, "a made pitch near fading says so")
    XCTAssertTrue(any("your-pitches-more-made").exists, "ten made, then SHOW n MORE")
    any("your-pitches-more-made").tap()
    XCTAssertFalse(any("your-pitches-more-made").exists, "SHOW MORE shows the rest")
    app.navigationBars.buttons.element(boundBy: 0).tap()

    // Settings and account: the account's rows and buttons
    XCTAssertTrue(any("you-settings-row").waitForExistence(timeout: 5))
    any("you-settings-row").tap()
    XCTAssertTrue(any("settings-account").waitForExistence(timeout: 5), "the Account section")
    XCTAssertTrue(any("account-email").exists && any("account-newsletter").exists && any("account-download").exists)
    save("settings")
    app.buttons["account-newsletter"].tap()
    XCTAssertTrue(any("account-newsletter-pick").waitForExistence(timeout: 5), "the newsletter's choices in a card")
    save("settings-newsletter")
    app.buttons["account-newsletter-pick-close"].tap()
    // SIGN OUT EVERYWHERE asks first; STAY SIGNED IN goes back to Settings
    let everywhere = app.buttons["account-signout-all"]
    for _ in 0..<6 where !everywhere.isHittable { app.swipeUp() }
    XCTAssertTrue(everywhere.isHittable, "SIGN OUT EVERYWHERE is in Settings")
    XCTAssertTrue(app.buttons["account-delete"].exists, "DELETE ACCOUNT is too")
    save("settings-foot")
    everywhere.tap()
    XCTAssertTrue(app.buttons["signout-all-no"].waitForExistence(timeout: 5), "it asks first")
    app.buttons["signout-all-no"].tap()
    XCTAssertTrue(any("settings-account").waitForExistence(timeout: 5), "STAY SIGNED IN keeps Settings")
    XCTAssertFalse(any("profile-page").exists, "and opens nothing over it")
    app.buttons["settings-back"].tap()

    // the strip opens the Badges tab
    XCTAssertTrue(any("you-badges").waitForExistence(timeout: 5))
    any("you-badges").tap()
    XCTAssertTrue(any("badges-tab").waitForExistence(timeout: 5), "the strip opens Badges")
    XCTAssertTrue(any("badges-summary").exists, "n of all beside the title")
    XCTAssertTrue(any("badges-next").exists, "the Next card")
    save("badges")
    app.buttons["badges-item-double"].tap()
    XCTAssertTrue(any("badge-card").waitForExistence(timeout: 5), "a badge opens in a card")
    save("badge-card")
    app.buttons["badge-card-close"].tap()
    XCTAssertFalse(any("badge-card").waitForExistence(timeout: 1), "× closes it")
  }

  /// Chips (3.0) in the Locker: hidden while social.chips is off, shown when it is on, or
  /// with it off for an account the api marks `preview`.
  func testChipsShowWithTheSwitchOrAPreview() {
    for (social, review, shown) in [
      ("accounts,badges,emotes", "1", false), ("accounts,badges,chips,emotes", "1", true),
      ("accounts,badges", "preview", true),
    ] {
      let app = launch(social, chips: review)
      let any = { (id: String) in app.descendants(matching: .any)[id] }
      XCTAssertTrue(app.buttons["home-account"].waitForExistence(timeout: 15), "signed in")
      let locker = app.buttons["tab-locker"]
      if shown {
        XCTAssertTrue(locker.waitForExistence(timeout: 5), "the Locker (\(social), \(review))")
        locker.tap()
        XCTAssertTrue(any("account-chips").waitForExistence(timeout: 5), "chips show (\(social), \(review))")
        XCTAssertTrue(app.staticTexts["3 more matches earn chips today."].exists, "today's kubbs")
        XCTAssertEqual(any("chips-kubbs").label, "3 of 5 kubbs standing")
      } else {
        XCTAssertFalse(locker.waitForExistence(timeout: 2), "no Locker while chips are off")
        XCTAssertFalse(any("account-chips").exists, "no chips while the switch is off")
      }
      app.terminate()
    }
  }
}

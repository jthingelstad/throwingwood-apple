import XCTest

/// The profile's BADGES row and PITCHES YOU PLAY ON MOST (3.0): signed in, with badges and
/// pitches on, both show under the card. 3.0.0 build 696 showed only EDIT PROFILE: each
/// row's load hung on a Group that drew nothing until the load was in, so it never ran.
/// The review stand-ins answer the loads (REVIEW_ACCOUNT, BADGES_REVIEW,
/// PITCH_CARD_REVIEW) and every service points at port 1, so nothing leaves the simulator.
@MainActor final class ProfileRowsTests: XCTestCase {
  func testTheProfileShowsItsBadgesAndPitches() {
    let app = XCUIApplication()
    app.launchEnvironment["SOCIAL"] = "accounts,badges,pitches"
    app.launchEnvironment["REVIEW_ACCOUNT"] = "Pine Otter"
    app.launchEnvironment["BADGES_REVIEW"] = "1"
    app.launchEnvironment["PITCH_CARD_REVIEW"] = "many"
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    let chip = app.buttons["home-account"]
    XCTAssertTrue(chip.waitForExistence(timeout: 15), "the signed-in chip shows on home")
    chip.tap()
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    XCTAssertTrue(any("account-card").waitForExistence(timeout: 5), "the profile opens")
    XCTAssertTrue(any("you-badges-all").waitForExistence(timeout: 5), "the badge shelf ends in ALL")
    XCTAssertTrue(any("account-pitches").exists, "the pitches played on most show")
    XCTAssertEqual(app.buttons.matching(identifier: "profile-pitch").count, 3, "three pitches, played on most")
    // the profile and Settings are two pages (web 3.0.8): nothing from Settings is here
    XCTAssertTrue(any("profile-page").exists, "the face pushes the profile page")
    XCTAssertFalse(any("settings-heading").exists, "Settings is not on the profile")
    // SEE ALL pushes Your pitches: three groups, ten made then SHOW 3 MORE
    let all = app.buttons["profile-see-all"]
    for _ in 0..<4 where !all.isHittable { app.swipeUp() }
    all.tap()
    XCTAssertTrue(any("your-pitches").waitForExistence(timeout: 5), "SEE ALL opens Your pitches")
    XCTAssertTrue(any("your-pitches-group-made").exists, "Made by you")
    XCTAssertTrue(app.staticTexts["Fades in 9 days without a game"].exists || app.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS 'Fades in 9 days'")).count > 0, "a made pitch near fading says so")
    XCTAssertTrue(any("your-pitches-more-made").exists, "ten made, then SHOW n MORE")
    any("your-pitches-more-made").tap()
    XCTAssertFalse(any("your-pitches-more-made").exists, "SHOW MORE shows the rest")
    for _ in 0..<6 where !any("your-pitches-group-following").exists { app.swipeUp() }
    XCTAssertTrue(any("your-pitches-group-following").exists, "Following")
    if let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"] {
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/your-pitches.png"))
    }
    app.navigationBars.buttons.element(boundBy: 0).tap()
    // SIGN OUT EVERYWHERE asks first; STAY SIGNED IN goes back to the profile
    let everywhere = app.buttons["account-signout-all"]
    for _ in 0..<8 where !everywhere.isHittable { app.swipeUp() }
    XCTAssertTrue(everywhere.isHittable, "SIGN OUT EVERYWHERE is on the profile")
    everywhere.tap()
    XCTAssertTrue(app.buttons["signout-all-no"].waitForExistence(timeout: 5), "it asks first")
    app.buttons["signout-all-no"].tap()
    XCTAssertTrue(any("profile-page").waitForExistence(timeout: 5), "STAY SIGNED IN keeps the profile")
  }

  /// Chips (3.0) under the badge shelf: hidden while social.chips is off, shown when it is
  /// on, or with it off for an account the api marks `preview`.
  func testChipsShowWithTheSwitchOrAPreview() {
    for (social, review, shown) in [
      ("accounts,badges", "1", false), ("accounts,badges,chips", "1", true), ("accounts,badges", "preview", true),
    ] {
      let app = XCUIApplication()
      app.launchEnvironment["SOCIAL"] = social
      app.launchEnvironment["REVIEW_ACCOUNT"] = "Pine Otter"
      app.launchEnvironment["BADGES_REVIEW"] = "1"
      app.launchEnvironment["CHIPS_REVIEW"] = review
      for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
        app.launchEnvironment[service] = "1"
      }
      app.launch()
      HomeAccountChipTests.pastTheOpening(app)
      let chip = app.buttons["home-account"]
      XCTAssertTrue(chip.waitForExistence(timeout: 15), "the signed-in chip shows on home")
      chip.tap()
      let any = { (id: String) in app.descendants(matching: .any)[id] }
      XCTAssertTrue(any("you-badges-all").waitForExistence(timeout: 5), "the badge shelf shows")
      if shown {
        XCTAssertTrue(any("account-chips").waitForExistence(timeout: 5), "chips show (\(social), \(review))")
        XCTAssertTrue(app.staticTexts["96 chips"].exists, "the balance")
        XCTAssertTrue(app.staticTexts["3 more matches earn chips today."].exists, "today's kubbs")
        XCTAssertTrue(app.staticTexts["3 wins in a row"].exists, "the run of wins")
        XCTAssertEqual(any("chips-kubbs").label, "3 of 5 kubbs standing")
        if review == "1", let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"] {
          for _ in 0..<3 where !any("chips-payment").isHittable { app.swipeUp() }
          try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/profile-chips.png"))
        }
      } else {
        XCTAssertFalse(any("account-chips").waitForExistence(timeout: 2), "no chips while the switch is off")
      }
      app.terminate()
    }
  }
}

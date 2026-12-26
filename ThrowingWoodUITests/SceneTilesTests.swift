import XCTest
// ci-screens: MatchCards PickAScene SceneTiles

@MainActor final class SceneTilesTests: XCTestCase {
  private func options(accessibilitySize: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["HOME_MODE"] = "kubb" // whatever an earlier test left on this simulator
    // PLAY A BOT opens on the scene picker (scene first, 2.1.2): its nine tiles in
    // one flat grid
    app.launchEnvironment["MATCH_REVIEW"] = "scenes"
    app.launchEnvironment["REVIEW_SCENE"] = "day"
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    let category = accessibilitySize ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
    app.launchArguments += ["-UIPreferredContentSizeCategoryName", category]
    app.launch()
    return app
  }

  private func eventually(_ seconds: Double = 8, _ ok: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
      if ok() { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    }
    return ok()
  }

  /// The nine flat, three by three, in one group (the web's `.tiles-flat`): no Everyday,
  /// Demanding and Unreal rows.
  func testTheNineScenesAreOneGridAndAnnounceTheCurrentSelection() {
    let app = options()
    let park = app.buttons["scene-tile-day"]
    XCTAssertTrue(park.appears(within: 10))
    let beach = app.buttons["scene-tile-beach"]
    let camping = app.buttons["scene-tile-night"]
    let tournament = app.buttons["scene-tile-tournament"]
    let mars = app.buttons["scene-tile-mars"]
    XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'scene-tile-'")).count, 9)
    XCTAssertEqual(park.label, "Park")
    XCTAssertEqual(park.value as? String, "selected, 1 of 9")
    XCTAssertTrue(park.isSelected)
    XCTAssertEqual(camping.value as? String, "3 of 9")
    XCTAssertEqual(mars.value as? String, "9 of 9")
    XCTAssertEqual(park.frame.midY, beach.frame.midY, accuracy: 1)
    XCTAssertEqual(park.frame.midY, camping.frame.midY, accuracy: 1)
    // the fourth starts the second row, under the first
    XCTAssertEqual(tournament.frame.minX, park.frame.minX, accuracy: 1)
    XCTAssertGreaterThan(tournament.frame.minY, park.frame.maxY)
    XCTAssertGreaterThan(mars.frame.minY, tournament.frame.maxY)
    XCTAssertGreaterThanOrEqual(park.frame.height, 48)
    XCTAssertFalse(app.staticTexts["Everyday"].exists || app.staticTexts["EVERYDAY"].exists, "no group rows")
    beach.tap()
    XCTAssertTrue(beach.isSelected)
    XCTAssertEqual(beach.value as? String, "selected, 2 of 9")
    XCTAssertFalse(park.isSelected)
    XCTAssertEqual(park.value as? String, "1 of 9")
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Beach · Everyday. '")).firstMatch.exists)
  }

  /// One DONE and no CANCEL: a press beside the card closes it and the scene it opened
  /// on comes back (the web's `openScenePicker`).
  func testAPressOutsideClosesWithTheOldScene() {
    let app = options()
    let beach = app.buttons["scene-tile-beach"]
    XCTAssertTrue(beach.appears(within: 10))
    XCTAssertTrue(app.buttons["scene-go"].exists)
    XCTAssertFalse(app.buttons["scene-cancel"].exists, "DONE is the one button")
    beach.tap()
    XCTAssertTrue(beach.isSelected)
    // beside the card: the dim over the status bar's row
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.07)).tap()
    XCTAssertTrue(eventually(5) { !app.buttons["scene-go"].exists }, "the picker closed")
    app.buttons["solo-scene-change"].tap()
    XCTAssertTrue(app.buttons["scene-tile-day"].appears(within: 10))
    XCTAssertTrue(app.buttons["scene-tile-day"].isSelected, "Park, the scene it opened on")
    // DONE keeps the pick
    app.buttons["scene-tile-night"].tap()
    app.buttons["scene-go"].tap()
    XCTAssertTrue(eventually(5) { !app.buttons["scene-go"].exists })
    app.buttons["solo-scene-change"].tap()
    XCTAssertTrue(app.buttons["scene-tile-night"].appears(within: 10))
    XCTAssertTrue(app.buttons["scene-tile-night"].isSelected)
  }

  func testAccessibilityTextPlacesEachSceneOnItsOwnRow() {
    let app = options(accessibilitySize: true)
    let park = app.buttons["scene-tile-day"]
    let beach = app.buttons["scene-tile-beach"]
    XCTAssertTrue(park.appears(within: 10))
    XCTAssertEqual(park.frame.minX, beach.frame.minX, accuracy: 1)
    XCTAssertGreaterThanOrEqual(beach.frame.minY, park.frame.maxY)
    XCTAssertGreaterThanOrEqual(park.frame.height, 48)
  }
}

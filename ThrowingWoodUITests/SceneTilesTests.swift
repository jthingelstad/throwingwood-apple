import XCTest
// ci-screens: MatchCards PickAScene SceneTiles

@MainActor final class SceneTilesTests: XCTestCase {
  private func options(accessibilitySize: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    // PLAY A BOT opens on the scene picker (scene first, 2.1.2): its tiles come in
    // the Everyday, Demanding and Unreal rows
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

  func testSceneButtonsAreGroupedAndAnnounceTheCurrentSelection() {
    let app = options()
    let scenes = app.otherElements.matching(identifier: "Everyday").firstMatch  // the tiles, not the row's heading
    XCTAssertTrue(scenes.appears(within: 10))
    let park = scenes.buttons["Park"]
    let beach = scenes.buttons["Beach"]
    let camping = scenes.buttons["Camping"]
    XCTAssertEqual(park.value as? String, "selected, 1 of 3")
    XCTAssertTrue(park.isSelected)
    XCTAssertEqual(camping.value as? String, "3 of 3")
    XCTAssertEqual(park.frame.midY, beach.frame.midY, accuracy: 1)
    XCTAssertEqual(park.frame.midY, camping.frame.midY, accuracy: 1)
    XCTAssertGreaterThanOrEqual(park.frame.height, 48)
    beach.tap()
    XCTAssertTrue(beach.isSelected)
    XCTAssertEqual(beach.value as? String, "selected, 2 of 3")
    XCTAssertFalse(park.isSelected)
    XCTAssertEqual(park.value as? String, "1 of 3")
  }

  func testAccessibilityTextPlacesEachSceneOnItsOwnRow() {
    let app = options(accessibilitySize: true)
    let park = app.buttons["Park"]
    let beach = app.buttons["Beach"]
    XCTAssertTrue(park.appears(within: 10))
    XCTAssertEqual(park.frame.minX, beach.frame.minX, accuracy: 1)
    XCTAssertGreaterThanOrEqual(beach.frame.minY, park.frame.maxY)
    XCTAssertGreaterThanOrEqual(park.frame.height, 48)
  }
}

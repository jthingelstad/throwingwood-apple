import XCTest
// ci-screens: GiftCard

/// The gift card (3.2, the web's gift.jsx; backend/api/API.md "The gift screen"): shown
/// once over the home after the opening, for a signed-in player only; LATER, a tap on the
/// dim and the go button close it; OPEN THE SHOP opens the Locker's Shop. Invented gifts
/// (`GIFT_REVIEW`) and an invented account (`REVIEW_ACCOUNT`); every service points at
/// port 1, so nothing leaves the simulator. `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the
/// xcodebuild line also saves the pictures.
@MainActor final class GiftCardTests: XCTestCase {
  private func launch(_ gifts: String, signedIn: Bool = true, accessibilitySize: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["GIFT_REVIEW"] = gifts
    app.launchEnvironment["HOME_MODE"] = "kubb"
    if signedIn {
      app.launchEnvironment["SOCIAL"] = "accounts,badges,chips,emotes"
      app.launchEnvironment["REVIEW_ACCOUNT"] = "Pine Otter"
      app.launchEnvironment["BADGES_REVIEW"] = "1"
      app.launchEnvironment["CHIPS_REVIEW"] = "locker"
      app.launchEnvironment["EMOTES_REVIEW"] = "1"
    } else {
      app.launchEnvironment["SOCIAL"] = "accounts,badges,chips,emotes"
    }
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    let category = accessibilitySize ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
    app.launchArguments += ["-UIPreferredContentSizeCategoryName", category]
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    return app
  }

  private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  private func save(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
    let file = "\(dir)/\(device.replacingOccurrences(of: " ", with: "-"))-\(name).png"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: file))
  }

  /// Long enough for a runner that stands still: on CI one stopped for 11 and 21 seconds
  /// right after the tap, with the card already closed. A tap that is lost still fails.
  private func gone(_ element: XCUIElement, _ seconds: Double = 40) -> Bool {
    let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
    return XCTWaiter.wait(for: [gone], timeout: seconds) == .completed
  }

  func testAChipsGiftShowsItsWordsAndLaterClosesIt() {
    let app = launch("chips")
    let card = any(app, "gift-card")
    XCTAssertTrue(card.waitForExistence(timeout: 15), "the gift card shows over the home")
    XCTAssertEqual(any(app, "gift-band").label, "A GIFT FROM THROWING WOOD")
    XCTAssertEqual(any(app, "gift-title").label, "A gift for you")
    XCTAssertEqual(any(app, "gift-chips").label, "+1,000 chips")
    XCTAssertEqual(any(app, "gift-balance").label, "Your chips, 1,240")
    XCTAssertEqual(app.buttons["gift-go"].label, "OPEN THE SHOP")
    // the home behind is out of VoiceOver's reach while the card is up
    XCTAssertFalse(app.buttons["Play the Backyard"].exists)
    save("gift-chips")
    app.buttons["gift-later"].tap()
    XCTAssertTrue(gone(card), "LATER closes the card")
    XCTAssertTrue(app.buttons["Play the Backyard"].waitForExistence(timeout: 5))
  }

  func testOpenTheShopOpensTheLockersShop() {
    let app = launch("chips")
    XCTAssertTrue(any(app, "gift-card").waitForExistence(timeout: 15))
    app.buttons["gift-go"].tap()
    // the Shop's title (PopTitle reads as its words, a heading)
    XCTAssertTrue(app.staticTexts["Shop"].waitForExistence(timeout: 10), "the Locker opens on its Shop")
    save("gift-shop")
    XCTAssertFalse(any(app, "gift-card").exists)
  }

  func testSeveralGiftsAreAListAndATapOnTheDimClosesIt() {
    let app = launch("several")
    let card = any(app, "gift-card")
    XCTAssertTrue(card.waitForExistence(timeout: 15))
    XCTAssertEqual(any(app, "gift-band").label, "GIFTS FROM THROWING WOOD")
    XCTAssertEqual(any(app, "gift-title").label, "While you were away")
    XCTAssertTrue(any(app, "gift-row-review-chips").exists && any(app, "gift-row-review-emote").exists)
    save("gift-several")
    // the dim above the card
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
    XCTAssertTrue(gone(card), "a tap on the dim closes the card")
  }

  func testTheLargestTextKeepsTheButtonsWhole() {
    let app = launch("several", accessibilitySize: true)
    XCTAssertTrue(any(app, "gift-card").waitForExistence(timeout: 15))
    save("gift-several-ax")
    let later = app.buttons["gift-later"]
    let go = app.buttons["gift-go"]
    XCTAssertTrue(later.exists && go.exists)
    // stacked: LATER over the go button, each its own width
    XCTAssertLessThan(later.frame.maxY, go.frame.maxY)
    XCTAssertGreaterThanOrEqual(go.frame.height, 44)
  }

  func testAnEmoteGiftIsUnderItsOwnTitle() {
    let app = launch("emote")
    XCTAssertTrue(any(app, "gift-card").waitForExistence(timeout: 15))
    XCTAssertEqual(any(app, "gift-title").label, "Thank you")
    XCTAssertEqual(app.buttons["gift-go"].label, "SEE IT IN THE LOCKER")
    save("gift-emote")
  }

  func testAnEmoteGiftWaitsForTheCatalogAndShowsOnAReturn() {
    let app = launch("held")
    XCTAssertTrue(app.buttons["Play the Backyard"].waitForExistence(timeout: 15))
    XCTAssertFalse(any(app, "gift-card").waitForExistence(timeout: 3), "no card for a gift that cannot be shown")
    // the app comes back to the front: the home asks again, and now it can be shown
    XCUIDevice.shared.press(.home)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
    app.activate()
    XCTAssertTrue(any(app, "gift-card").waitForExistence(timeout: 10), "a return to the home asks again")
    XCTAssertEqual(any(app, "gift-title").label, "Thank you")
  }

  func testAGuestNeverSeesIt() {
    let app = launch("chips", signedIn: false)
    XCTAssertTrue(app.buttons["home-signin"].waitForExistence(timeout: 15))
    XCTAssertFalse(any(app, "gift-card").waitForExistence(timeout: 3), "no gift card for a guest")
  }
}

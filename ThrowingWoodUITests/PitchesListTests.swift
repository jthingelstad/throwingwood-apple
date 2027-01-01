import XCTest
// ci-screens: MakePitch PickAPitch PickReview

/// Pitches and Make a pitch as the web has them (4.0, the web's src/ui/pick-pitch.js and
/// src/ui/make-pitch.js): three filters in one joined bar and MORE, whose card holds the
/// rest; each pitch a card with a wood button; the making card's nine scenes flat and its
/// PIN Off or On with four boxes. The list is `PICK_REVIEW`'s invented pitches and every
/// service points at port 1, so nothing leaves the simulator.
/// `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the xcodebuild line also saves the pictures.
@MainActor final class PitchesListTests: XCTestCase {
  private func launch(_ env: [String: String]) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["HOME_MODE"] = "kubb" // whatever an earlier test left on this simulator
    for (key, value) in env { app.launchEnvironment[key] = value }
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
    app.launch()
    return app
  }
  private func list() -> XCUIApplication {
    let app = launch(["PICK_REVIEW": "list", "REVIEW_ACCOUNT": "Ada Birch", "SOCIAL": "accounts,pitches"])
    HomeAccountChipTests.pastTheOpening(app)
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
  private func save(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
    let file = "\(dir)/\(device.replacingOccurrences(of: " ", with: "-"))-\(name).png"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: file))
  }

  func testThreeFiltersInOneBarAndTheRestUnderMore() {
    let app = list()
    let all = app.buttons["pick-filter-all"]
    XCTAssertTrue(all.appears(within: 15))
    let playing = app.buttons["pick-filter-playing"]
    let yours = app.buttons["pick-filter-yours"]
    let more = app.buttons["pick-filters-more"]
    XCTAssertTrue(playing.exists && yours.exists && more.exists)
    XCTAssertEqual(playing.label, "Playing")
    XCTAssertEqual(more.label, "More")
    // one row, joined: each part starts where the last ends, MORE apart at the right
    for b in [playing, yours, more] { XCTAssertEqual(b.frame.midY, all.frame.midY, accuracy: 1) }
    XCTAssertEqual(playing.frame.minX, all.frame.maxX, accuracy: 4)
    XCTAssertEqual(yours.frame.minX, playing.frame.maxX, accuracy: 4)
    XCTAssertGreaterThanOrEqual(more.frame.minX - yours.frame.maxX, 6)
    XCTAssertGreaterThanOrEqual(all.frame.height, 44)
    XCTAssertLessThanOrEqual(more.frame.maxX, app.windows.firstMatch.frame.maxX)
    XCTAssertTrue(all.isSelected)
    // the rest are not on the page until MORE opens its card
    XCTAssertFalse(app.buttons["pick-filter-need"].exists || app.buttons["pick-filter-scene"].exists)
    save("21-pitches")

    more.tap()
    let need = app.buttons["pick-filter-need"]
    XCTAssertTrue(need.appears(within: 5), "MORE opens its card")
    XCTAssertTrue(app.staticTexts["pick-filters-card-title"].exists)
    XCTAssertEqual(app.staticTexts["pick-filters-card-title"].label, "More filters")
    for id in ["following", "played", "house", "near", "new", "scene"] {
      XCTAssertTrue(app.buttons["pick-filter-\(id)"].exists, id)
    }
    save("21-pitches-more")
    // a pick closes the card, and MORE wears its name, pressed
    app.buttons["pick-filter-house"].tap()
    XCTAssertTrue(eventually { !need.exists }, "the card closed")
    XCTAssertEqual(more.label, "More, House")
    XCTAssertTrue(more.isSelected)
    XCTAssertFalse(all.isSelected)
    // back to the bar: MORE says More again
    all.tap()
    XCTAssertTrue(eventually { all.isSelected && !more.isSelected })
    XCTAssertEqual(more.label, "More")
    // the round × closes with no change
    more.tap()
    XCTAssertTrue(need.appears(within: 5))
    app.buttons["pick-filters-card-close"].tap()
    XCTAssertTrue(eventually { !need.exists })
    XCTAssertTrue(all.isSelected)
  }

  func testEachPitchIsACardWithAWoodButton() {
    let app = list()
    // (a row's own identifier covers its parts, so the buttons are found by what they say)
    let play = app.buttons["Play, Backyard"]
    XCTAssertTrue(play.appears(within: 15))
    let join = app.buttons["Join, Frosty Lantern"]
    XCTAssertTrue(join.exists)
    XCTAssertTrue(app.buttons["Join, Kelp Cove"].exists)
    XCTAssertGreaterThanOrEqual(join.frame.height, 44)
    XCTAssertEqual(play.frame.maxX, join.frame.maxX, accuracy: 2, "the buttons line up at the right")
    // Practice is Home's tile: the list's foot no longer has it
    XCTAssertFalse(app.buttons["home-practice"].exists)
  }

  func testByScenePicksWithOnePress() {
    let app = list()
    let more = app.buttons["pick-filters-more"]
    XCTAssertTrue(more.appears(within: 15))
    more.tap()
    XCTAssertTrue(app.buttons["pick-filter-scene"].appears(within: 5))
    app.buttons["pick-filter-scene"].tap()
    let mars = app.buttons["pick-scene-mars"]
    XCTAssertTrue(mars.appears(within: 5), "By scene shows the nine")
    XCTAssertEqual(more.label, "More, By scene")
    XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pick-scene-'")).count, 9)
    mars.tap()
    XCTAssertTrue(eventually { mars.isSelected })
    save("21-pitches-scene")
  }

  /// A window as wide as the web's WIDE_QUERY (an iPad on its side): the filters stand at
  /// the field's right, and MORE's card still covers the page.
  func testAWideWindowHasTheFiltersBesideTheField() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("an iPad's width") }
    XCUIDevice.shared.orientation = .landscapeLeft
    defer { XCUIDevice.shared.orientation = .portrait }
    let app = list()
    let all = app.buttons["pick-filter-all"]
    XCTAssertTrue(all.appears(within: 15))
    let field = app.textFields["pick-field"]
    let more = app.buttons["pick-filters-more"]
    XCTAssertTrue(field.exists && more.exists)
    XCTAssertEqual(all.frame.midY, field.frame.midY, accuracy: 2, "one row: the field, then the filters")
    XCTAssertGreaterThan(all.frame.minX, field.frame.maxX)
    XCTAssertEqual(more.frame.maxX - all.frame.minX, 360, accuracy: 2, "the filters are 360 wide")
    XCTAssertTrue(app.buttons["Join, Frosty Lantern"].appears(within: 10), "a card's wood button")
    save("21-pitches-wide")
    more.tap()
    XCTAssertTrue(app.buttons["pick-filter-need"].appears(within: 5))
    save("21-pitches-more-wide")
    app.buttons["pick-filter-need"].tap()
    XCTAssertTrue(eventually { more.label == "More, Need players" })
  }

  /// Make a pitch, signed in: no scene (a game picks its own), who can find it as one bar, the PIN Off
  /// until its bar says On, then four boxes over one number field.
  func testMakeAPitchHasNoSceneAndAPinBar() {
    let app = launch(["ONLINE_REVIEW": "make", "REVIEW_ACCOUNT": "Ada Birch", "SOCIAL": "accounts,pitches"])
    let go = app.buttons["make-pitch-go"]
    XCTAssertTrue(go.appears(within: 20))
    XCTAssertEqual(go.label, "MAKE")
    XCTAssertTrue(app.staticTexts["New pitch"].exists)
    XCTAssertFalse(app.staticTexts["NEW PITCH"].exists, "the card has no kicker")
    XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'scene-tile-'")).count, 0, "a pitch has no scene")
    save("22-make-pitch")
    app.swipeUp()
    for word in ["Invite", "Open", "Nearby"] { XCTAssertTrue(app.buttons[word].appears(within: 5), word) }
    XCTAssertEqual(app.buttons["Invite"].value as? String, "selected, 1 of 3")
    let off = app.buttons["Off"]
    let on = app.buttons["On"]
    XCTAssertTrue(off.exists && on.exists)
    XCTAssertEqual(off.value as? String, "selected, 1 of 2")
    let field = app.textFields["make-pitch-pin"]
    XCTAssertFalse(field.exists, "no boxes while the PIN is off")
    on.tap()
    XCTAssertTrue(field.appears(within: 5), "On opens the four boxes")
    XCTAssertEqual(field.value as? String, "Empty")
    // On puts the keyboard on the boxes, as the web's does: typing needs no tap first
    RunLoop.current.run(until: Date().addingTimeInterval(1))
    field.typeText("40")
    XCTAssertTrue(eventually { field.value as? String == "2 numbers typed" })
    save("22-make-pitch-pin")
    // two numbers are not a PIN: the card says so and stays
    app.buttons["make-pitch-go"].tap()
    XCTAssertTrue(app.staticTexts["A PIN is four numbers. Or turn it off."].appears(within: 5))
    // letters are dropped and four is the most
    field.tap()
    // In two goes: the card takes the letter out a moment after it lands, and on a slow
    // runner what is typed in that moment is lost. The number pad has no letters.
    field.typeText("7x")
    XCTAssertTrue(eventually { field.value as? String == "3 numbers typed" })
    field.typeText("19")
    XCTAssertTrue(eventually { field.value as? String == "4 numbers typed" })
    off.tap()
    XCTAssertTrue(eventually { !field.exists })
  }

  /// Hosting takes an account: a guest is asked to sign in, and cannot make one.
  func testAGuestIsAskedToSignInToMakeAPitch() {
    let app = launch(["ONLINE_REVIEW": "make", "SOCIAL": "accounts,pitches"])
    XCTAssertTrue(app.buttons["make-pitch-sign-in"].appears(within: 20))
    XCTAssertFalse(app.buttons["make-pitch-go"].exists)
    XCTAssertFalse(app.buttons["Invite"].exists || app.buttons["On"].exists, "no who-can-find-it or PIN")
    save("22-make-pitch-guest")
  }
}

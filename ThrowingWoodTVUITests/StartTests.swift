import XCTest

final class StartTests: XCTestCase {
  @MainActor private func select(_ target: XCUIElement, in app: XCUIApplication) {
    XCTAssertTrue(focus(app, on: target), "\(target.identifier) takes the focus")
    XCUIRemote.shared.press(.select)
  }

  @MainActor private func settings(_ app: XCUIApplication) {
    // the opening's first press only skips it
    XCTAssertTrue(homeFocus(app), "the home has the focus")
    select(app.buttons["display-settings"], in: app)
  }

  @MainActor func testSpanishLanguageChoiceOnTV() {
    let app = tvApp()
    app.launchArguments = ["-AppleLanguages", "(es-ES, en-US)", "-AppleLocale", "es_ES"]
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launch()
    settings(app)
    let spanish = app.buttons["setting-language-es"]
    guard spanish.waitForExistence(timeout: 10) else { return XCTFail("Spanish missing from TV Settings") }
    XCTAssertEqual(spanish.label, "Español")
    XCTAssertEqual(app.buttons["setting-language-auto"].label, "Automático")
    select(spanish, in: app)
    XCTAssertTrue(eventually(5) { spanish.isSelected })
    let automatic = app.buttons["setting-language-auto"]
    select(automatic, in: app)
    XCTAssertTrue(eventually(5) { automatic.isSelected })
  }

  /// About, at the foot of Settings: the name, the version and Baseball's credit.
  @MainActor func testAboutOpensFromTheFootOfSettings() {
    let app = tvApp()
    app.launchArguments = ["-AppleLanguages", "(en)"]
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[service] = "1" }
    app.launch()
    settings(app)
    let about = app.buttons["settings-about"]
    XCTAssertTrue(about.waitForExistence(timeout: 10))
    select(about, in: app)
    XCTAssertTrue(app.staticTexts["about-name"].waitForExistence(timeout: 10), "About opens")
    XCTAssertTrue(app.staticTexts["about-version"].exists)
    XCTAssertEqual(app.staticTexts["about-credit"].label, "Baseball Kubb was created by Andy Terveer.")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(10) { !app.staticTexts["about-name"].exists && about.exists }, "Menu goes back to Settings")
  }

  /// The start screen is Home on PLAY, the web's wide one; Pitches keeps the filters with NEW
  /// PITCH and Enter a code under them and the Backyard first in the list, and Menu goes back
  /// to PLAY. CHECK THE REMOTE is in Settings.
  @MainActor func testStartScreen() {
    let app = tvApp()
    app.launch()
    XCTAssertTrue(homeFocus(app), "Home opens on PLAY")
    for id in ["tv-change", "tv-friend", "tv-practice", "tv-watch", "tv-tab-pitches", "display-settings"] {
      XCTAssertTrue(app.buttons[id].exists, id)
    }
    XCTAssertTrue(app.buttons["tv-tab-play"].isSelected)
    XCTAssertFalse(app.buttons["display-host"].exists, "no list of pitches on Home")
    XCTAssertFalse(app.buttons["tv-check-remote"].exists, "CHECK THE REMOTE is in Settings")
    openPitches(app)
    XCTAssertEqual(app.buttons["display-host"].label, "NEW PITCH")
    XCTAssertTrue(app.staticTexts["pick-title"].exists)
    XCTAssertTrue(app.buttons["pick-filter-all"].exists)
    XCTAssertFalse(app.buttons["pick-filter-near"].exists, "Near me is never on a TV")
    XCTAssertTrue(app.buttons["tv-yard"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["tv-enter-code"].exists)
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(10) { !app.buttons["display-host"].exists }, "Menu goes back to PLAY")
    settings(app)
    XCTAssertTrue(app.buttons["tv-check-remote"].waitForExistence(timeout: 10))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(10) { !app.buttons["tv-check-remote"].exists })
  }

  /// The review list (TV_REVIEW=home, invented pitches): the filters, the Backyard's PLAY,
  /// a WATCH row and no JOIN anywhere; then Enter a code takes twelve letters and no more,
  /// and WATCH waits for a whole code.
  @MainActor func testPickAPitchAndEnterACode() {
    let app = tvApp()
    app.launchEnvironment["TV_REVIEW"] = "home"
    app.launch()
    XCTAssertTrue(app.buttons["pick-filter-playing"].waitForExistence(timeout: 20))
    XCTAssertTrue(app.buttons["pick-filter-house"].exists && app.buttons["pick-filter-scene"].exists)
    XCTAssertFalse(app.buttons["pick-filter-yours"].exists, "Yours only signed in")
    let yard = app.buttons["tv-yard"]
    XCTAssertTrue(yard.label.hasPrefix("Play, Backyard"), yard.label)
    let row = app.buttons["pick-row-cpfn6uwazzzz"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    XCTAssertTrue(row.label.hasPrefix("Watch, Cup Final"), row.label)
    XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Join'")).count, 0, "the TV never joins")

    let enter = app.buttons["tv-enter-code"]
    XCTAssertTrue(enter.exists)
    select(enter, in: app)
    let field = app.textFields["tv-code-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 10))
    let watch = app.buttons["tv-code-watch"]
    XCTAssertTrue(watch.waitForExistence(timeout: 10))
    XCTAssertFalse(watch.isEnabled, "no code yet")
    XCTAssertTrue(eventually(5) { focused(field, in: app) })
    XCUIRemote.shared.press(.select)
    field.typeText("k7mp q2rs twxy abcd")
    XCTAssertTrue(eventually(10) { (field.value as? String) == "k7mpq2rstwxy" }, String(describing: field.value))
    // a whole code: WATCH is ready (its return would watch it, as RemoteTests does)
    XCTAssertTrue(eventually(5) { watch.isEnabled })
  }

  /// The remote's arrows reach no recognizer, so a viewer browsing with them alone once got
  /// the screensaver 20 s after their last click. A move of the focus keeps the menu.
  @MainActor func testArrowsAloneKeepTheMenu() {
    let app = tvApp()
    app.launch()
    XCTAssertTrue(homeFocus(app))
    for press in 0..<10 {
      XCUIRemote.shared.press(press.isMultiple(of: 2) ? .up : .down)
      RunLoop.current.run(until: Date().addingTimeInterval(4))
      XCTAssertFalse(app.buttons["screensaver"].exists, "the menu faded under the arrows, \(press)")
    }
  }
}

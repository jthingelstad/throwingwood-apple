import XCTest

final class StartTests: XCTestCase {
  // On subsequent tvOS simulator launches XCTest can report no focused
  // button even though arrows and Select still work. In that case drive
  // from the edge of the menu. Each caller checks the result of Select.
  @MainActor private func select(_ target: XCUIElement, in app: XCUIApplication, fromEdge: () -> Void) {
    if app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch.exists {
      XCTAssertTrue(focus(app, on: target))
    } else {
      fromEdge()
    }
    XCUIRemote.shared.press(.select)
  }

  @MainActor private func settings(_ app: XCUIApplication) {
    let gear = app.buttons["display-settings"]
    XCTAssertTrue(gear.waitForExistence(timeout: 20))
    select(gear, in: app) {
      for _ in 0..<10 { XCUIRemote.shared.press(.up) }
      XCUIRemote.shared.press(.right)
    }
  }

  @MainActor func testSpanishLanguageChoiceOnTV() {
    let app = XCUIApplication()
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
    select(spanish, in: app) {
      for _ in 0..<6 { XCUIRemote.shared.press(.up) }
      for _ in 0..<5 { XCUIRemote.shared.press(.right) }
    }
    XCTAssertTrue(eventually(5) { spanish.isSelected })
    let automatic = app.buttons["setting-language-auto"]
    select(automatic, in: app) {
      for _ in 0..<5 { XCUIRemote.shared.press(.left) }
    }
    XCTAssertTrue(eventually(5) { automatic.isSelected })
  }

  /// About, at the foot of Settings: Baseball's credit only for a player who has Baseball.
  @MainActor func testAboutNamesBaseballsMakerOnlyWithBaseball() {
    for modes in [#"["speed"]"#, #"["speed","baseball"]"#] {
      let saved = #"{"engine":"4.1","public":\#(modes),"disabled":[],"beta":[]}"#
      let hex = saved.utf8.map { String(format: "%02x", $0) }.joined()
      let app = XCUIApplication()
      app.launchArguments = ["-pitch.finishedGame", "YES", "-AppleLanguages", "(en)",
        "-pitch.publicModes.4.1.http://127.0.0.1:1/api/", "<" + hex + ">"]
      for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[service] = "1" }
      app.launch()
      settings(app)
      let about = app.buttons["settings-about"]
      XCTAssertTrue(about.waitForExistence(timeout: 10))
      select(about, in: app) {
        for _ in 0..<10 { XCUIRemote.shared.press(.down) }
        XCUIRemote.shared.press(.right)
      }
      XCTAssertTrue(app.staticTexts["about-name"].waitForExistence(timeout: 10), "About opens")
      XCTAssertTrue(app.staticTexts["about-version"].exists)
      XCTAssertEqual(app.staticTexts["about-credit"].exists, modes.contains("baseball"))
      XCUIRemote.shared.press(.menu)
      XCTAssertTrue(eventually(10) { !app.staticTexts["about-name"].exists && about.exists }, "Menu goes back to Settings")
      app.terminate()
    }
  }

  /// The start screen is Pick a pitch (the 3.0 polish, the TV board): the filters down the
  /// left with NEW PITCH, Enter a code and PRACTICE under them; the Backyard to play a bot
  /// first in the list; the gear. CHECK THE REMOTE is in Settings.
  @MainActor func testStartScreen() {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.buttons["display-host"].waitForExistence(timeout: 20))
    XCTAssertEqual(app.buttons["display-host"].label, "NEW PITCH")
    XCTAssertTrue(app.staticTexts["pick-title"].exists)
    XCTAssertTrue(app.buttons["pick-filter-all"].exists)
    XCTAssertFalse(app.buttons["pick-filter-near"].exists, "Near me is never on a TV")
    // the Backyard is the list's first row, which comes after the menu
    XCTAssertTrue(app.buttons["tv-play-computer"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["tv-practice"].exists)
    XCTAssertTrue(app.buttons["tv-enter-code"].exists)
    XCTAssertFalse(app.buttons["tv-check-remote"].exists, "CHECK THE REMOTE is in Settings")
    settings(app)
    XCTAssertTrue(app.buttons["tv-check-remote"].waitForExistence(timeout: 10))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(10) { !app.buttons["tv-check-remote"].exists })
  }

  /// The review list (TV_REVIEW=home, invented pitches): the filters, the Backyard's PLAY,
  /// a WATCH row and no JOIN anywhere; then Enter a code takes twelve letters and no more,
  /// and WATCH waits for a whole code.
  @MainActor func testPickAPitchAndEnterACode() {
    let app = XCUIApplication()
    app.launchEnvironment["TV_REVIEW"] = "home"
    app.launch()
    XCTAssertTrue(app.buttons["pick-filter-playing"].waitForExistence(timeout: 20))
    XCTAssertTrue(app.buttons["pick-filter-house"].exists && app.buttons["pick-filter-scene"].exists)
    XCTAssertFalse(app.buttons["pick-filter-yours"].exists, "Yours only signed in")
    let yard = app.buttons["tv-play-computer"]
    XCTAssertTrue(yard.label.hasPrefix("Play, Backyard"), yard.label)
    let row = app.buttons["pick-row-cpfn6uwazzzz"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    XCTAssertTrue(row.label.hasPrefix("Watch, Cup Final"), row.label)
    XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Join'")).count, 0, "the TV never joins")

    let enter = app.buttons["tv-enter-code"]
    XCTAssertTrue(enter.exists)
    select(enter, in: app) {
      for _ in 0..<10 { XCUIRemote.shared.press(.down) }
      XCUIRemote.shared.press(.up)
    }
    let field = app.textFields["tv-code-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 10))
    let watch = app.buttons["tv-code-watch"]
    XCTAssertTrue(watch.waitForExistence(timeout: 10))
    XCTAssertFalse(watch.isEnabled, "no code yet")
    XCTAssertTrue(eventually(5) { field.hasFocus })
    XCUIRemote.shared.press(.select)
    field.typeText("k7mp q2rs twxy abcd")
    XCTAssertTrue(eventually(10) { (field.value as? String) == "k7mpq2rstwxy" }, String(describing: field.value))
    // a whole code: WATCH is ready (its return would watch it, as RemoteTests does)
    XCTAssertTrue(eventually(5) { watch.isEnabled })
  }

  /// The remote's arrows reach no recognizer, so a viewer browsing with them alone once got
  /// the screensaver 20 s after their last click. A move of the focus keeps the menu.
  @MainActor func testArrowsAloneKeepTheMenu() {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.buttons["display-host"].waitForExistence(timeout: 20))
    XCTAssertTrue(homeFocus(app))
    for press in 0..<10 {
      XCUIRemote.shared.press(press.isMultiple(of: 2) ? .up : .down)
      RunLoop.current.run(until: Date().addingTimeInterval(4))
      XCTAssertFalse(app.buttons["screensaver"].exists, "the menu faded under the arrows, \(press)")
    }
  }
}

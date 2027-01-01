import XCTest

final class StartTests: XCTestCase {
  @MainActor private func select(_ target: XCUIElement, in app: XCUIApplication) {
    XCTAssertTrue(focus(app, on: target), "\(target.identifier) takes the focus")
    XCUIRemote.shared.press(.select)
  }

  @MainActor private func settings(_ app: XCUIApplication) {
    // the opening's first press only skips it
    XCTAssertTrue(startFocus(app), "the start screen has the focus")
    select(app.buttons["display-settings"], in: app)
  }

  @MainActor func testSpanishLanguageChoiceOnTV() {
    let app = tvApp()
    app.launchArguments = tvPitched + ["-AppleLanguages", "(es-ES, en-US)", "-AppleLocale", "es_ES"]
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

  /// About, at the foot of Settings: the name, the version and the credits, down to the last with the remote.
  @MainActor func testAboutOpensFromTheFootOfSettings() {
    let app = tvApp()
    app.launchArguments = tvPitched + ["-AppleLanguages", "(en)"]
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[service] = "1" }
    app.launch()
    settings(app)
    let about = app.buttons["settings-about"]
    XCTAssertTrue(about.waitForExistence(timeout: 10))
    select(about, in: app)
    XCTAssertTrue(app.staticTexts["about-name"].waitForExistence(timeout: 10), "About opens")
    XCTAssertTrue(app.staticTexts["about-version"].exists)
    let last = app.descendants(matching: .any)["about-part-6"]
    for _ in 0..<8 where !last.hasFocus { XCUIRemote.shared.press(.down) }
    XCTAssertTrue(last.hasFocus && last.label.contains("Kubb Engine"), "the remote reaches the last part")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(10) { !app.staticTexts["about-name"].exists && about.exists }, "Menu goes back to Settings")
  }

  /// The start screen is the pitch's: PLAY ON THIS TV, CHANGE SCENE and Settings beside its
  /// code, each a press away, and no list of pitches, sign-in or chips. With no service to make
  /// a pitch it shows no code, never a dead one. CHECK THE REMOTE is in Settings.
  @MainActor func testStartScreen() {
    let app = started()
    XCTAssertTrue(startFocus(app), "the start opens on PLAY ON THIS TV")
    XCTAssertFalse(app.staticTexts["attract-code"].exists, "no pitch, no code")
    for id in ["display-pitch", "display-settings", "tv-play-here"] {
      XCTAssertTrue(focus(app, on: app.buttons[id], tries: 4), id)
    }
    for id in ["tv-modes-now", "tv-tab-pitches", "display-host", "tv-check-remote"] {
      XCTAssertFalse(app.buttons[id].exists, id)
    }
    settings(app)
    XCTAssertTrue(app.buttons["tv-check-remote"].waitForExistence(timeout: 10))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(10) { focused(app.buttons["tv-play-here"], in: app) }, "Menu closes Settings")
  }

  /// A TV that has never shown a pitch asks: WATCH A PITCH has the focus, a pitch of its own and
  /// PLAY ON THIS TV are a press away, and there is no pitch to change yet.
  @MainActor func testANewTVAsksWhichPitch() {
    let app = started(home: tvNew)
    let watch = app.buttons["tv-watch-pitch"]
    XCTAssertTrue(eventually(30) { focused(watch, in: app) }, "WATCH A PITCH has the focus: \(focusName(app))")
    XCTAssertFalse(app.buttons["display-pitch"].exists, "nothing to change yet")
    for id in ["tv-make-pitch", "tv-play-here", "display-settings"] {
      XCTAssertTrue(focus(app, on: app.buttons[id], tries: 6), id)
    }
    select(watch, in: app)
    XCTAssertTrue(app.descendants(matching: .any)["tv-find-field"].firstMatch.waitForExistence(timeout: 10))
  }

  /// The site's announcement stands on the start screen until its CLOSE, and is gone for good.
  @MainActor func testTheAnnouncement() {
    let said = "The 4.0 cup starts on Saturday. Everyone can join. \(Int.random(in: 1000...9999))"
    var app = started(["ANNOUNCEMENT_REVIEW": said])
    XCTAssertTrue(startFocus(app))
    XCTAssertTrue(app.staticTexts[said].waitForExistence(timeout: 5))
    select(app.buttons["close-announcement"], in: app)
    XCTAssertTrue(app.staticTexts[said].waitForNonExistence(timeout: 5))
    XCTAssertTrue(startFocus(app), "back on PLAY ON THIS TV")
    app.terminate()
    app = started(["ANNOUNCEMENT_REVIEW": said])
    XCTAssertTrue(startFocus(app))
    XCTAssertFalse(app.staticTexts[said].exists)
  }

  /// Settings names the TV's pitch and changes it; Menu changes nothing.
  @MainActor func testSettingsChangesThePitch() {
    let app = started()
    settings(app)
    let change = app.buttons["setting-pitch-change"]
    XCTAssertTrue(change.waitForExistence(timeout: 10))
    XCTAssertTrue(focus(app, on: change, tries: 14), focusName(app))
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any)["tv-find-field"].firstMatch.waitForExistence(timeout: 10))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(startFocus(app), "Menu goes back")
  }

  /// The TV's own pitch could not be made: the card says so and tries again. Pitches are on
  /// here by hand: they are off until versions.json was read, and nothing serves it to a test.
  @MainActor func testAFailedPitchTriesAgain() {
    let app = started(["SOCIAL": "pitches"])
    XCTAssertTrue(startFocus(app))
    let again = app.buttons["no-code-again"]
    XCTAssertTrue(again.waitForExistence(timeout: 30))
    XCTAssertTrue(focus(app, on: again, tries: 8), focusName(app))
  }

  /// CHANGE PITCH opens the search for another pitch to show; Menu changes nothing.
  @MainActor func testChangePitch() {
    let app = started()
    XCTAssertTrue(startFocus(app))
    select(app.buttons["display-pitch"], in: app)
    XCTAssertTrue(app.descendants(matching: .any)["tv-find-field"].firstMatch.waitForExistence(timeout: 10))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(startFocus(app), "Menu goes back")
  }

  /// The remote's arrows reach no recognizer, so a viewer browsing with them alone once got
  /// the screensaver under their hands. A move of the focus keeps the menu past its minute;
  /// left alone it fades, and the press that wakes it lands on a button and presses nothing.
  @MainActor func testTheArrowsKeepTheMenuAndAPressWakesIt() {
    let app = started()
    XCTAssertTrue(startFocus(app))
    let cover = app.buttons["screensaver"]
    for press in 0..<14 {
      XCUIRemote.shared.press(press.isMultiple(of: 2) ? .right : .left)
      RunLoop.current.run(until: Date().addingTimeInterval(5))
      XCTAssertFalse(cover.exists, "the menu faded under the arrows, \(press)")
    }
    // Menu wakes it too, and does not leave the game
    for press in [XCUIRemote.Button.select, .menu] {
      XCTAssertTrue(cover.waitForExistence(timeout: 75), "left alone, it fades")
      XCUIRemote.shared.press(press)
      XCTAssertTrue(eventually(5) { !cover.exists && focused(app.buttons["tv-play-here"], in: app) }, focusName(app))
      XCTAssertEqual(app.state, .runningForeground)
      XCTAssertFalse(app.buttons["tv-modes-now"].exists, "the press only woke it")
    }
  }

  /// Every service out of reach, on the Park.
  @MainActor private func started(_ env: [String: String] = [:], home: [String] = tvPitched) -> XCUIApplication {
    let app = tvApp()
    // no versions.json, whatever the simulator kept: on GitHub it is a new one every night
    app.launchArguments = home + ["-update.versions", "none", "-tv.scene", "day", "-AppleLanguages", "(en)"]
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[service] = "1" }
    app.launchEnvironment["TV_PITCH_PROBE"] = "1"
    app.launchEnvironment.merge(env) { $1 }
    app.launch()
    return app
  }
}

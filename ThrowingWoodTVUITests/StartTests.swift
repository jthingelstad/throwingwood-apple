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

  /// About, at the foot of Settings: the name, the version and the credits, down to the last with the remote.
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
    for id in ["display-scene", "display-settings", "tv-play-here"] {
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

  /// CHANGE SCENE shows every scene as a picture, none over another; Menu changes nothing, and
  /// a pick puts the pitch behind the code on that scene.
  @MainActor func testChangeScene() {
    let app = started()
    let shown = app.staticTexts["attract-probe"], scene = { shown.label.split(separator: " ").first.map(String.init) }
    XCTAssertTrue(startFocus(app))
    XCTAssertEqual(scene(), "day")
    select(app.buttons["display-scene"], in: app)
    let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'scene-' AND identifier != 'scene-go'"))
    XCTAssertTrue(eventually { tiles.count >= 9 }, "\(tiles.count) scenes")
    let frames = tiles.allElementsBoundByIndex.map(\.frame)
    for i in frames.indices {
      XCTAssertTrue(app.frame.contains(frames[i]), "scene \(i) on the screen")
      for j in frames.indices where j > i { XCTAssertFalse(frames[i].intersects(frames[j]), "scenes \(i) and \(j) apart") }
    }
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(startFocus(app), "Menu goes back")
    XCTAssertEqual(scene(), "day")
    select(app.buttons["display-scene"], in: app)
    XCTAssertTrue(app.buttons["scene-beach"].firstMatch.waitForExistence(timeout: 10))
    select(app.buttons["scene-beach"].firstMatch, in: app)
    XCTAssertTrue(startFocus(app))
    XCTAssertTrue(eventually(10) { scene() == "beach" }, shown.label)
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
    XCTAssertTrue(cover.waitForExistence(timeout: 75), "left alone, it fades")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(5) { !cover.exists && focused(app.buttons["tv-play-here"], in: app) }, focusName(app))
    XCTAssertFalse(app.buttons["tv-modes-now"].exists, "the press only woke it")
  }

  /// Every service out of reach, on the Park.
  @MainActor private func started(_ env: [String: String] = [:]) -> XCUIApplication {
    let app = tvApp()
    app.launchArguments = ["-tv.scene", "day", "-AppleLanguages", "(en)"]
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[service] = "1" }
    app.launchEnvironment["TV_PITCH_PROBE"] = "1"
    app.launchEnvironment.merge(env) { $1 }
    app.launch()
    return app
  }
}

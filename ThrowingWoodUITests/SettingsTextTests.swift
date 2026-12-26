import XCTest
// ci-screens: Settings LanguageRow ThrowReport

/// Settings at a large accessibility text size: a bar's parts share its width evenly, so
/// they stand one over another as soon as the longest ("Standard") would be cut short.
@MainActor final class SettingsTextTests: XCTestCase {
  func testAutomaticSpanishInSettings() {
    let app = XCUIApplication()
    app.launchEnvironment["HOME_MODE"] = "kubb" // whatever an earlier test left on this simulator
    app.launchArguments = ["-AppleLanguages", "(es-MX, en-US)", "-AppleLocale", "es_MX"]
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    app.buttons["home-settings"].tap()
    let language = app.buttons["settings-language"]
    guard language.appears(within: 5) else { return XCTFail("Language menu missing") }
    XCTAssertEqual(language.label, "Idioma")
    XCTAssertEqual(language.value as? String, "Automático")
    XCTAssertEqual(app.staticTexts["settings-language-status"].label, "Se guarda en este dispositivo.")
    language.tap()
    XCTAssertTrue(app.buttons["Español"].appears(within: 5))
  }

  /// A phone in French plays in French, and its Settings asks about wrong translations.
  func testAWrongFrenchTranslationHasAForm() {
    let app = XCUIApplication()
    app.launchEnvironment["HOME_MODE"] = "kubb" // whatever an earlier test left on this simulator
    app.launchArguments = ["-AppleLanguages", "(fr-FR, en-US)", "-AppleLocale", "fr_FR"]
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    app.buttons["home-settings"].tap()
    let wrong = app.buttons["settings-wrong"]
    guard wrong.appears(within: 5) else { return XCTFail("The wrong-translation row is missing") }
    XCTAssertEqual(app.buttons["settings-language"].label, "Langue")
    keep(app, "fr-settings")
    XCTAssertTrue(app.bringClearOfBar(wrong), "the row can be brought clear of the tab bar")
    wrong.tap()
    let send = app.buttons["settings-wrong-send"]
    XCTAssertTrue(send.appears(within: 5))
    XCTAssertFalse(send.isEnabled)
    keep(app, "fr-wrong")
    let box = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
    box.tap()
    box.typeText("Lancer")
    XCTAssertTrue(send.isEnabled)
  }

  private func keep(_ app: XCUIApplication, _ name: String) {
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }

  func testStandardIsWhole() {
    let app = XCUIApplication()
    app.launchEnvironment["HOME_MODE"] = "kubb" // whatever an earlier test left on this simulator
    app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
    app.launchEnvironment["MATCH_REVIEW"] = "practicemenu"
    app.launchEnvironment["REVIEW_SCENE"] = "day"
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = "1"
    }
    app.launchArguments += ["-pitch.handTaught", "YES"]
    app.launch()
    let settings = app.buttons["Settings"]
    XCTAssertTrue(settings.appears(within: 15))
    settings.tap()
    let easy = app.buttons["seg-Throw-0"], standard = app.buttons["seg-Throw-1"]
    XCTAssertTrue(standard.appears(within: 5))
    XCTAssertGreaterThanOrEqual(standard.frame.minY, easy.frame.maxY)
    XCTAssertEqual(standard.frame.width, easy.frame.width, accuracy: 1)
    // two short words still stand side by side
    XCTAssertEqual(app.buttons["seg-Sound-0"].frame.minY, app.buttons["seg-Sound-1"].frame.minY, accuracy: 1)
  }
}

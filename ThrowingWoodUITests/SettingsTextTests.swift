import XCTest
// ci-screens: Settings LanguageRow

/// Settings at a large accessibility text size: a bar's parts share its width evenly, so
/// they stand one over another as soon as the longest ("Standard") would be cut short.
@MainActor final class SettingsTextTests: XCTestCase {
  func testAutomaticSpanishInSettings() {
    let app = XCUIApplication()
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

  func testStandardIsWhole() {
    let app = XCUIApplication()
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

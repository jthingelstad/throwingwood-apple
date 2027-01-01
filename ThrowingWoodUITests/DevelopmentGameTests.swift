import XCTest
// ci-screens: DevelopmentGameView

/// Launch the same opt-in local route as a developer. A fresh save directory
/// per run makes the second launch exercise resume and the once-only lesson.
@MainActor final class DevelopmentGameTests: XCTestCase {
  func testLocalFriendNeedsALocalAccount() {
    let app = XCUIApplication()
    app.launchArguments = ["-TW4", "-AppleLanguages", "(en)"]
    app.launchEnvironment["TW4_TEST_GAME"] = UUID().uuidString
    app.launchEnvironment["TW_SHARED_PORT"] = "1"
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    XCTAssertTrue(app.buttons["hand.mode.baseball"].waitForExistence(timeout: 10))
    app.buttons["hand.mode.baseball"].tap()
    app.buttons["hand.shared"].tap()
    XCTAssertTrue(app.buttons["hand.send"].waitForExistence(timeout: 8))
    for id in ["host", "join", "watch", "board"] {
      XCTAssertFalse(app.descendants(matching: .any)["hand." + id].firstMatch.exists)
    }
    let back = app.buttons["hand.back"], start = app.buttons["hand.start"]
    back.tap()
    // On GitHub's slow Mac one tap here went down, came up and did nothing (2027-01-01); 97
    // timed ones on our own all worked. So it may be tapped once more, and the log says so.
    if !start.waitForExistence(timeout: 8), back.exists {
      XCTContext.runActivity(named: "The first tap on Back was lost: tapping again") { _ in back.tap() }
    }
    XCTAssertTrue(start.waitForExistence(timeout: 8))
  }

  func testBaseballFromTheLessonThroughAColdRelaunch() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-TW4", "-AppleLanguages", "(en)"]
    app.launchEnvironment["TW4_TEST_GAME"] = UUID().uuidString
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)["hand." + id].firstMatch }
    func tap(_ id: String) {
      let control = element(id)
      XCTAssertTrue(control.waitForExistence(timeout: 12), id)
      control.tap()
    }
    func picture(_ name: String) {
      let evidence = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      evidence.name = "hand-" + name
      evidence.lifetime = .keepAlways
      add(evidence)
    }

    app.launch()
    tap("mode.baseball")
    XCTAssertFalse(element("shared").exists)
    XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Terveer'")).count, 0,
      "the credit is in Settings' About")
    tap("innings.9")
    picture("setup")
    tap("start")
    XCTAssertTrue(element("skipLesson").waitForExistence(timeout: 10))
    picture("guide")
    tap("board")
    Thread.sleep(forTimeInterval: 2.1)
    picture("power")
    XCTAssertEqual(element("board").label, "POWER")
    tap("board")
    Thread.sleep(forTimeInterval: 0.8)
    picture("release")
    XCTAssertEqual(element("board").label, "RELEASE")
    tap("board")
    tap("skipLesson")
    XCTAssertTrue(element("board").waitForExistence(timeout: 12))
    picture("opening")
    tap("menu")
    tap("close")
    app.terminate()
    app.launch()
    tap("mode.baseball")
    // where it stands, and a way to a new game, which takes nothing away by itself
    XCTAssertTrue(app.staticTexts["The lag · 9 innings"].waitForExistence(timeout: 12))
    picture("kept")
    tap("fresh")
    XCTAssertTrue(element("start").waitForExistence(timeout: 8))
    XCTAssertFalse(element("resume").exists)
    picture("kept-new")
    app.terminate()
    app.launch()
    tap("mode.baseball")
    tap("resume")
    XCTAssertTrue(element("board").waitForExistence(timeout: 8))
    XCTAssertFalse(element("skipLesson").exists)
    XCTAssertTrue(element("status").label.contains("The lag"))
  }

  /// The score, the throw and the end card, in English and in German's longer words.
  func testBaseballsScoreAndEnd() throws { try baseball("en", batting: "at bat", final: "Six full innings|resigned") }
  func testBaseballsScoreAndEndInGerman() throws { try baseball("de", batting: "am Schlag", final: "Aufgabe") }

  func testBaseballsScoreAndEndInLargeText() throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] == nil, "pictures, on request")
    try baseball("en", batting: "at bat", final: "resigned", text: "UICTContentSizeCategoryAccessibilityXL")
  }

  private func baseball(_ language: String, batting: String, final: String, text: String? = nil) throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-TW4", "-pitch.handTaught", "YES", "-AppleLanguages", "(\(language))"]
    if let text { app.launchArguments += ["-UIPreferredContentSizeCategoryName", text] }
    app.launchEnvironment["TW_TEST_THROW"] = "best"
    app.launchEnvironment["TW4_TEST_GAME"] = UUID().uuidString
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)["hand." + id].firstMatch }
    func tap(_ id: String) {
      let control = element(id)
      XCTAssertTrue(control.waitForExistence(timeout: 12), id)
      control.tap()
    }
    func picture(_ name: String) {
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "baseball-\(language)\(text == nil ? "" : "-large")-\(name)"
      shot.lifetime = .keepAlways
      add(shot)
    }
    app.launch()
    tap("mode.baseball")
    tap("start")
    if element("skipLesson").waitForExistence(timeout: 4) { tap("skipLesson") }
    XCTAssertTrue(element("board").waitForExistence(timeout: 12))
    picture("lag")
    XCTAssertTrue(element("status").waitForExistence(timeout: 12))
    XCTAssertTrue(app.throwBaton(), "a baton left the hand")
    // Until this side bats takes a minute: on request, with the pictures.
    if ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] != nil {
      // Throw and pass over the computer's throws until this side bats.
      let end = Date().addingTimeInterval(120)
      while Date() < end, !(element("board").exists && element("status").label.contains(batting)) {
        if element("batFirst").exists { picture("choose"); tap("batFirst") }
        else if element("skipBot").exists { element("skipBot").tap() }
        else if element("board").exists { XCTAssertTrue(app.throwBaton(), "a baton left the hand") }
        else { Thread.sleep(forTimeInterval: 0.5) }
      }
      XCTAssertTrue(element("status").label.contains(batting), element("status").label)
      picture("bat")
      element("board").tap()
      Thread.sleep(forTimeInterval: 1.6)
      picture("power")
    }
    tap("menu")
    tap("resign")
    tap("resign.no")
    XCTAssertTrue(element("menu").waitForExistence(timeout: 5), "KEEP PLAYING goes on")
    tap("menu")
    tap("resign")
    tap("resign.yes")
    XCTAssertTrue(element("endTitle").waitForExistence(timeout: 12))
    XCTAssertTrue(final.split(separator: "|").contains { word in
      app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", String(word))).firstMatch.exists
    })
    XCTAssertTrue(element("lineScore").exists)
    XCTAssertTrue(element("boxScore").exists)
    picture("end")
    app.swipeUp()
    picture("end-foot")
    tap("again")
    XCTAssertTrue(element("board").waitForExistence(timeout: 12))
  }

  /// The lesson is a brand-new player's first game against a bot (Jamie, 2026-12-27): a new
  /// pitch never opens it, even on a phone that has not seen it.
  func testNewPitchNeverOpensTheLesson() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-pitch.handTaught", "NO", "-AppleLanguages", "(en)"]
    app.launchEnvironment["SOCIAL"] = "accounts,pitches"
    app.launchEnvironment["HOME_MODE"] = "kubb"
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    let friend = app.buttons["look-friend"]
    XCTAssertTrue(friend.waitForExistence(timeout: 16))
    friend.tap()
    // hosting needs an account, so a guest is asked to sign in, and is not taught to throw
    XCTAssertTrue(app.buttons["make-pitch-sign-in"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["hand.skipLesson"].exists)
  }

  /// A signed-in player's real picker over a mode. The optional site
  /// fixture supplies the ordinary catalog and art, always on loopback.
  func testOwnedModeEmotes() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    let port = ProcessInfo.processInfo.environment["MODE_EMOTES_PORT"].flatMap(Int.init)
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    app.launchEnvironment = [
      "API_DEV_PORT": "1", "PITCH_DEV_PORT": "1", "REELS_DEV_PORT": String(port ?? 1),
      "SOCIAL": "accounts,pitches,emotes", "REVIEW_ACCOUNT": "Maple", "EMOTES_REVIEW": "full",
      "MODE_SAVES_REVIEW": UUID().uuidString
    ]
    func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func tap(_ id: String) {
      let element = control(id)
      XCTAssertTrue(element.waitForExistence(timeout: 10), id)
      if !element.isHittable { app.swipeUp() }
      element.tap()
    }
    if ProcessInfo.processInfo.environment["TW_MODE_TURNED"] != nil { XCUIDevice.shared.orientation = .landscapeLeft }
    defer { XCUIDevice.shared.orientation = .portrait }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    HomeModesTests.open(app, "speed")
    tap(control("hand.resume").waitForExistence(timeout: 3) ? "hand.resume" : "hand.game.kingrace")
    XCTAssertTrue(control("emote-button").waitForExistence(timeout: 10))
    Thread.sleep(forTimeInterval: 5)  // past GO, with the whole foot up
    let foot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    foot.name = "mode-foot-emotes"
    foot.lifetime = .keepAlways
    add(foot)
    tap("emote-button")
    XCTAssertTrue(control("emote-picker").waitForExistence(timeout: 6))
    if port != nil {
      XCTAssertTrue(control("emote-tile-on-fire").waitForExistence(timeout: 6))
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "hand-emotes"
      shot.lifetime = .keepAlways
      add(shot)
      tap("emote-next")
      tap("emote-tile-crying-baton")
      XCTAssertTrue(control("emote-near").waitForExistence(timeout: 3))
    } else {
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.90)).tap()
    }
    XCTAssertFalse(control("emote-picker").exists)
    tap("hand.menu")
    tap("hand.close")
  }

  /// Real Home, with a returning guest who has heard nothing from the server.
  func testModesFromHome() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    app.launchEnvironment["SOCIAL"] = "accounts"
    app.launchEnvironment["MODE_SAVES_REVIEW"] = UUID().uuidString
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func picture(_ label: String) {
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "hand-" + label
      shot.lifetime = .keepAlways
      add(shot)
    }
    func tap(_ id: String) {
      let element = control(id)
      XCTAssertTrue(element.waitForExistence(timeout: 10), id)
      if !element.isHittable { app.swipeUp() }
      element.tap()
    }
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    picture("home")
    for mode in ["speed", "many", "power"] {
      HomeModesTests.open(app, mode == "many" ? "speed" : mode)
      XCTAssertTrue(control("hand.exit").waitForExistence(timeout: 30))
      if mode == "many", control("hand.mode.many").exists { tap("hand.mode.many") } // the race before it is waiting
      if mode == "power" { XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Preview'")).firstMatch.exists) }
      picture(mode + "-setup")
      if mode == "power" { app.typeKey(" ", modifierFlags: []) } // the setup's main button
      else if control("hand.resume").exists { tap("hand.resume") }
      else { tap(mode == "speed" ? "hand.game.kingrace" : "hand.game.many") }
      XCTAssertTrue(control("hand.menu").waitForExistence(timeout: 8))
      if control("hand.skipBot").exists { tap("hand.skipBot") }
      XCTAssertTrue(control("hand.board").waitForExistence(timeout: 10))
      picture(mode + "-pitch")
      XCTAssertFalse(control("emote-button").exists)
      tap("hand.menu")
      if mode == "speed" {
        // Send feedback over the game, and back to it
        tap("hand.feedback")
        XCTAssertTrue(app.buttons["CANCEL"].waitForExistence(timeout: 5), "the feedback card")
        picture("feedback")
        let field = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.textViews.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "somewhere to write")
        field.tap()
        app.buttons["CANCEL"].tap()
        XCTAssertTrue(control("hand.feedback").waitForExistence(timeout: 5), "back on the game's menu")
        XCTAssertFalse(app.buttons["CANCEL"].exists)
        // The keyboard is the game's again after the field had it: the arrows and Space
        // choose Continue. (A simulated Esc or Return never reaches an iPhone app.)
        Thread.sleep(forTimeInterval: 2) // the card has gone; the board takes the keyboard after it
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(control("hand.feedback").waitForNonExistence(timeout: 5), "Space presses Continue")
        tap("hand.menu")
      }
      tap("hand.close")
    }
    // Practice is Kubb's
    HomeModesTests.list(app, "kubb").tap()
    tap("look-practice")
    tap("throw-button")
    picture("ordinary-hand")
  }
}

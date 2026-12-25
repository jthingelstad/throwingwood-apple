import XCTest

/// The modes on the start screen with the remote: Left and Right change them round the end,
/// Select plays the shown one or, on its picture, lists them all, and the arrows alone reach
/// everything round them. Every service points at port 1.
@MainActor final class HomeModesRemoteTests: XCTestCase {
  private let app = tvApp()
  private var remote: XCUIRemote { .shared }

  private func start(_ env: [String: String] = [:], mode: String = "kubb") {
    continueAfterFailure = false
    app.launchArguments = ["-pitch.finishedGame", "YES", "-tv.latency", "<real>0.05</real>", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launchEnvironment["HOME_MODE"] = mode
    app.launchEnvironment.merge(env) { $1 }
    app.launch()
    XCTAssertTrue(app.buttons["tv-modes-now"].waitForExistence(timeout: 30))
    XCTAssertTrue(homeFocus(app), "the home has the focus")
  }
  private func has(_ id: String, _ why: String, line: UInt = #line) {
    XCTAssertTrue(eventually(5) { focused(app.descendants(matching: .any)[id].firstMatch, in: app) }, "\(id): \(why)", line: line)
  }
  private func shows(_ name: String, line: UInt = #line) {
    XCTAssertTrue(eventually(5) { app.buttons["tv-modes-now"].label.hasPrefix(name + ".") }, name, line: line)
  }
  private func picture(_ name: String) {
    Thread.sleep(forTimeInterval: 1)
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "home-tv-" + name
    shot.lifetime = .keepAlways
    add(shot)
  }

  /// Every service is out of reach here: the pitch is not made, Home is back and says so, and
  /// the next thing pressed takes the words away.
  func testAPitchThatCannotBeMadeSaysWhy() {
    start()
    newPitch(app)
    XCTAssertTrue(app.buttons["scene-go"].firstMatch.waitForExistence(timeout: 20), "the scene picker")
    remote.press(.select)
    let notice = app.descendants(matching: .any)["tv-notice"].firstMatch
    XCTAssertTrue(notice.waitForExistence(timeout: 40), "Home says why")
    picture("notice")
    XCTAssertTrue(homeFocus(app))
    XCTAssertTrue(focus(app, on: app.buttons["tv-watch"]))
    remote.press(.select)
    XCTAssertTrue(app.buttons["screensaver"].waitForExistence(timeout: 10))
    remote.press(.select)
    XCTAssertTrue(homeFocus(app))
    XCTAssertFalse(notice.exists, "the next press took it away")
  }

  /// The site's announcement stands on Home until its CLOSE, and is gone for good.
  func testTheAnnouncementIsOnHome() {
    let said = "The 4.0 cup starts on Saturday. Everyone can join. \(Int.random(in: 1000...9999))"
    start(["ANNOUNCEMENT_REVIEW": said])
    XCTAssertTrue(app.staticTexts[said].waitForExistence(timeout: 5))
    picture("announcement")
    XCTAssertTrue(focus(app, on: app.buttons["tv-watch"]), "past it to the tiles")
    XCTAssertTrue(focus(app, on: app.buttons["close-announcement"]))
    remote.press(.select)
    XCTAssertTrue(app.staticTexts[said].waitForNonExistence(timeout: 5))
    XCTAssertTrue(homeFocus(app), "back on PLAY")
    app.terminate()
    start(["ANNOUNCEMENT_REVIEW": said])
    XCTAssertFalse(app.staticTexts[said].exists)
  }

  func testLeftAndRightChangeTheMode() {
    start()
    has("tv-play-computer", "Home opens on PLAY")
    picture("kubb")
    remote.press(.up)
    has("tv-change", "Up from PLAY")
    remote.press(.up)
    has("tv-modes-now", "and on to the picture")
    for name in ["Baseball Kubb", "Power Kubb", "Speed Kubb"] {
      remote.press(.right)
      shows(name)
      has("tv-modes-now", "the focus stays on the picture")
      picture(name)
    }
    remote.press(.right)
    shows("Kubb")
    remote.press(.left)
    shows("Speed Kubb")
    remote.press(.left)
    shows("Power Kubb")
    remote.press(.select)
    has("tv-power", "the list starts on the shown mode")
    picture("list")
    remote.press(.down)
    has("tv-modes-close", "Down from a mode")
    remote.press(.up)
    XCTAssertTrue(focus(app, on: app.buttons["tv-baseball"]))
    remote.press(.select)
    shows("Baseball Kubb")
    has("tv-mode-play", "a pick goes to its PLAY")
    XCTAssertTrue(focus(app, on: app.buttons["tv-modes-now"]))
    remote.press(.select)
    XCTAssertTrue(app.buttons["tv-modes-close"].waitForExistence(timeout: 5))
    remote.press(.menu)
    XCTAssertTrue(app.buttons["tv-modes-close"].waitForNonExistence(timeout: 5))
    shows("Baseball Kubb")
    // the mode's bot, and its rules
    XCTAssertTrue(focus(app, on: app.buttons["tv-change"]))
    remote.press(.select)
    let pro = app.buttons["tv-level-pro"]
    XCTAssertTrue(pro.waitForExistence(timeout: 5))
    picture("levels")
    XCTAssertTrue(focus(app, on: pro))
    remote.press(.select)
    XCTAssertTrue(eventually(5) { self.app.staticTexts["tv-mode-line"].label.contains("Pro Bot") }, app.staticTexts["tv-mode-line"].label)
    XCTAssertTrue(focus(app, on: app.buttons["tv-how"]))
    remote.press(.select)
    rulesFit("rules")
    remote.press(.menu)
    XCTAssertTrue(app.buttons["tv-rules-close"].waitForNonExistence(timeout: 5))
    has("tv-mode-play", "back on PLAY BALL")
    remote.press(.select)
    let opened = app.buttons["hand.start"], resume = app.buttons["hand.resume"]
    XCTAssertTrue(eventually(30) { opened.exists || resume.exists }, "PLAY BALL opens the mode")
  }

  /// Up, Down, Left and Right alone come to every button, from the big one and the picture.
  func testTheArrowsReachEverything() {
    start()
    let bar = ["tv-tab-pitches", "tv-tab-play", "display-settings"]
    for id in bar + ["tv-change", "tv-friend", "tv-practice", "tv-watch", "tv-play-computer"] {
      for from in ["tv-play-computer", "tv-modes-now"] where from != id {
        XCTAssertTrue(focus(app, on: app.buttons[from]), "\(from) before \(id)")
        XCTAssertTrue(focus(app, on: app.buttons[id]), "\(id) from \(from)")
      }
    }
    // straight down and up the middle
    XCTAssertTrue(focus(app, on: app.buttons["tv-modes-now"]))
    remote.press(.down)
    has("tv-play-computer", "Down from the picture")
    XCTAssertTrue(focus(app, on: app.buttons["tv-modes-now"]))
    remote.press(.up)
    has("tv-tab-play", "Up from the picture")
    remote.press(.down)
    has("tv-modes-now", "Down from the bar")
    // the other modes' rules, each whole
    for name in ["Speed Kubb", "Power Kubb"] {
      XCTAssertTrue(focus(app, on: app.buttons["tv-modes-now"]))
      remote.press(.left)
      shows(name)
      XCTAssertTrue(focus(app, on: app.buttons["tv-how"]))
      remote.press(.select)
      rulesFit("rules-" + name)
      remote.press(.select)
      has("tv-mode-play", "GOT IT goes back to PLAY")
    }
    XCTAssertTrue(focus(app, on: app.buttons["tv-modes-now"]))
    // two quick presses are two modes
    for name in ["Kubb", "Power Kubb", "Kubb", "Power Kubb", "Kubb"] {
      remote.press(.right)
      remote.press(.right)
      shows(name)
    }
    remote.press(.left)
    remote.press(.left)
    shows("Power Kubb")
    remote.press(.left)
    remote.press(.left)
    shows("Kubb")
    XCTAssertTrue(focus(app, on: app.buttons["tv-play-computer"]))
    // Pitches: everything there, and the bar over it
    openPitches(app)
    for id in ["display-host", "tv-enter-code", "pick-filter-all", "tv-yard", "tv-tab-play", "display-settings"] {
      XCTAssertTrue(focus(app, on: app.buttons[id].firstMatch), id)
    }
    picture("pitches")
    // Watch bots: the match alone, until a press
    remote.press(.menu)
    XCTAssertTrue(homeFocus(app))
    XCTAssertTrue(focus(app, on: app.buttons["tv-watch"]))
    remote.press(.select)
    XCTAssertTrue(app.buttons["screensaver"].waitForExistence(timeout: 5))
    remote.press(.select)
    XCTAssertTrue(homeFocus(app), "a press brings Home back")
  }

  /// A mode's rules with GOT IT focused, and no line of them under it: the arrows cannot scroll.
  private func rulesFit(_ name: String) {
    has("tv-rules-close", "GOT IT")
    picture(name)
    let foot = app.buttons["tv-rules-close"].frame.minY
    let rows = app.descendants(matching: .any)["mode-rules"].firstMatch.descendants(matching: .staticText).allElementsBoundByIndex
    XCTAssertGreaterThan(rows.count, 2, name)
    for row in rows { XCTAssertLessThanOrEqual(row.frame.maxY, foot + 1, row.label) }
  }

  func testInGermanAndNew() throws {
    try XCTSkipIf(ProcessInfo.processInfo.environment["TW_MODE_PICTURES"] == nil, "pictures, on request")
    start(mode: "power")
    app.terminate()
    app.launchArguments = app.launchArguments.dropLast() + ["(de)"]
    app.launch()
    XCTAssertTrue(app.buttons["tv-modes-now"].waitForExistence(timeout: 30))
    _ = homeFocus(app)
    XCTAssertTrue(focus(app, on: app.buttons["tv-mode-play"]))
    picture("de")
  }
}

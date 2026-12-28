import XCTest

/// PLAY ON THIS TV's modes with the remote: Left and Right change them round the end,
/// Select plays the shown one or, on its picture, lists them all, and the arrows alone reach
/// everything round them. Every service points at port 1.
@MainActor final class HomeModesRemoteTests: XCTestCase {
  private let app = tvApp()
  private var remote: XCUIRemote { .shared }

  private func start(_ env: [String: String] = [:], mode: String = "kubb") {
    continueAfterFailure = false
    app.launchArguments = tvPitched + ["-pitch.finishedGame", "YES", "-tv.latency", "<real>0.05</real>", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launchEnvironment["HOME_MODE"] = mode
    app.launchEnvironment.merge(env) { $1 }
    app.launch()
    XCTAssertTrue(homeFocus(app), "the page has the focus")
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
    // a game kept from before is asked about, one begun under older rules too
    XCTAssertTrue(eventually(30) { ["hand.start", "hand.resume", "hand.fresh"].contains { app.buttons[$0].exists } }, "PLAY BALL opens the mode")
  }

  /// Up, Down, Left and Right alone come to every button, from the big one and the picture.
  func testTheArrowsReachEverything() {
    start()
    for id in ["tv-back", "tv-change", "tv-practice", "tv-watch", "tv-play-computer"] {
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
    // two quick presses are two modes, the first of them the moment the picture has the focus
    for name in ["Kubb", "Power Kubb", "Kubb", "Power Kubb", "Kubb"] {
      XCTAssertTrue(focus(app, on: app.buttons["tv-change"]))
      XCTAssertTrue(focus(app, on: app.buttons["tv-modes-now"]))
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
    // Watch bots: the match alone, until a press
    XCTAssertTrue(focus(app, on: app.buttons["tv-watch"]))
    remote.press(.select)
    XCTAssertTrue(app.buttons["screensaver"].waitForExistence(timeout: 5))
    remote.press(.select)
    XCTAssertTrue(homeFocus(app), "a press brings the page back")
    // and Menu goes back to the code
    remote.press(.menu)
    has("tv-play-here", "Menu goes back to the start")
  }

  /// One press sideways is one mode, never none and never two: with the picture still, and at
  /// several moments of its slide. Up and Down leave the picture and change no mode.
  func testAPressIsOneMode() {
    start()
    let names = ["Kubb", "Baseball Kubb", "Power Kubb", "Speed Kubb"], picture = app.buttons["tv-modes-now"]
    var at = 0
    func settled(_ why: String) {
      Thread.sleep(forTimeInterval: 1)
      let label = picture.label
      XCTAssertTrue(label.hasPrefix(names[at] + "."), "\(why): \(names[at]), not \(label)")
    }
    XCTAssertTrue(focus(app, on: picture))
    settled("the start")
    for (way, by) in [(XCUIRemote.Button.right, 1), (.left, 3)] {
      for n in 1...4 {
        remote.press(way)
        at = (at + by) % 4
        settled("press \(n), the picture still")
      }
      for wait in [0, 0.05, 0.1, 0.2, 0.3, 0.45] {
        remote.press(way)
        if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        remote.press(way)
        at = (at + 2 * by) % 4
        settled("a second press \(wait) s after the first")
      }
    }
    remote.press(.down)
    has("tv-play-computer", "Down leaves the picture")
    settled("Down")
    XCTAssertTrue(focus(app, on: picture))
    remote.press(.up)
    XCTAssertTrue(eventually(5) { !focused(picture, in: app) }, "Up leaves the picture")
    settled("Up")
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
    _ = homeFocus(app)
    XCTAssertTrue(focus(app, on: app.buttons["tv-mode-play"]))
    picture("de")
  }
}

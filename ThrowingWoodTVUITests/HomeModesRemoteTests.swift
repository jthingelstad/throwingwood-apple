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

  func testLeftAndRightChangeTheMode() {
    start()
    XCTAssertTrue(focus(app, on: app.buttons["tv-play-computer"]), "PLAY from the menu")
    picture("kubb")
    for name in ["Baseball Kubb", "Power Kubb", "Speed Kubb"] {
      remote.press(.right)
      shows(name)
      has("tv-mode-play", "the focus stays on PLAY")
      picture(name)
    }
    remote.press(.right)
    shows("Kubb")
    has("tv-play-computer", "round the end")
    remote.press(.left)
    shows("Speed Kubb")
    // on the picture too, and Select there lists them all
    remote.press(.up)
    has("tv-modes-now", "Up from PLAY")
    remote.press(.left)
    shows("Power Kubb")
    has("tv-modes-now", "the focus stays on the picture")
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
    remote.press(.up)
    remote.press(.select)
    XCTAssertTrue(app.buttons["tv-modes-close"].waitForExistence(timeout: 5))
    remote.press(.menu)
    XCTAssertTrue(app.buttons["tv-modes-close"].waitForNonExistence(timeout: 5))
    shows("Baseball Kubb")
    XCTAssertTrue(focus(app, on: app.buttons["tv-mode-play"]))
    remote.press(.select)
    let opened = app.buttons["hand.start"], resume = app.buttons["hand.resume"]
    XCTAssertTrue(eventually(30) { opened.exists || resume.exists }, "PLAY BALL opens the mode")
  }

  /// Up, Down, Left and Right alone come to every button, from the modes and back to them.
  func testTheArrowsReachEverything() {
    for env in [[:], ["TV_REVIEW": "home"]] {
      start(env, mode: "speed")
      let there = ["display-settings", "display-host", "tv-enter-code", "tv-practice", "pick-filter-all"]
        + (env.isEmpty ? [] : ["pick-row-cpfn6uwazzzz"])
      for id in there {
        for from in ["tv-mode-play", "tv-modes-now"] {
          XCTAssertTrue(focus(app, on: app.buttons[from]), "\(from) after \(id)")
          let target = app.buttons[id].firstMatch
          XCTAssertTrue(target.exists, id)
          if from == "tv-modes-now" { remote.press(.down) }
          remote.press(.down)
          XCTAssertTrue(eventually(3) { focusedFrame(app) != nil && !focused(app.buttons["tv-mode-play"], in: app) }, "Down leaves the modes")
          // Left on the modes changes them, so the menu's column is a Left from under them
          if target.frame.maxX < app.buttons["tv-modes-now"].frame.minX - 200 { remote.press(.left); Thread.sleep(forTimeInterval: 0.5) }
          XCTAssertTrue(focus(app, on: target), "\(id) from \(from)")
        }
      }
      picture("menu" + (env.isEmpty ? "" : "-rows"))
      app.terminate()
    }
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

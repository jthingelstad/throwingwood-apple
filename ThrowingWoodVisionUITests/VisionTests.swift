import XCTest

/// The simulator has no hand tracking, so these play through the board's THROW (the timed
/// throw on three presses; VISION_PRESS_ON_PLAN takes each press as made on the plan, since
/// XCUITest's taps cannot time a swing) and the buttons on the pitch.
final class VisionTests: XCTestCase {
  override func setUp() { continueAfterFailure = false }

  /// Review pictures: XCUIScreen gives no picture of a visionOS simulator, so with
  /// TEST_RUNNER_VISION_SHOTS set this asks a watcher on the Mac (docs/VISIONOS.md) to take
  /// one with `simctl io screenshot`, and waits for it.
  private func shot(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["VISION_SHOTS"] else { return }
    let request = URL(fileURLWithPath: dir).appendingPathComponent(name + ".request")
    try? Data().write(to: request)
    for _ in 0..<40 where FileManager.default.fileExists(atPath: request.path) {
      Thread.sleep(forTimeInterval: 0.25)
    }
  }

  @MainActor private func launch(extra: [String: String] = [:]) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["VISION_TEST_SAVE"] = UUID().uuidString
    app.launchEnvironment["VISION_PRESS_ON_PLAN"] = "1"
    for (k, v) in extra { app.launchEnvironment[k] = v }
    app.launch()
    return app
  }

  private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: id).firstMatch
  }

  /// Picks a scene on Home. Just after launch visionOS is still bringing the window in:
  /// the scene buttons exist but cannot be hit yet, and a tap then finds no hit point and
  /// is lost, so the match starts on the scene already chosen. Wait until the button can be
  /// hit, tap it, and see it chosen.
  @MainActor private func pickScene(_ app: XCUIApplication, _ id: String) {
    let scene = element(app, "scene-\(id)")
    let hittable = NSPredicate(format: "isHittable == true")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hittable, object: scene)], timeout: 30),
                   .completed, "scene-\(id) never became hittable")
    scene.tap()
    let chosen = NSPredicate(format: "isSelected == true")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: chosen, object: scene)], timeout: 10),
                   .completed, "scene-\(id) was not chosen")
  }

  /// Taps a button that can go on its own between the look and the tap: a tap waits for the
  /// app to settle first, and by then the computer's turn may have ended or the raise been
  /// made. A tap that finds the button gone is not a failure; any other is.
  @MainActor private func tapUnlessGone(_ button: XCUIElement) {
    let options = XCTExpectedFailure.Options()
    options.isStrict = false
    options.issueMatcher = { $0.compactDescription.localizedCaseInsensitiveContains("no matches found") }
    continueAfterFailure = true
    XCTExpectFailure("the button went before the tap", options: options) { button.tap() }
    continueAfterFailure = false
  }

  /// One step of a match: throw if it is ours, otherwise raise, place, or skip the computer.
  /// Returns what it did.
  @MainActor @discardableResult private func step(_ app: XCUIApplication) -> String {
    // a button going away as it is looked at fails the question whether it can be hit
    // ("Activation point invalid", or no match): as tapUnlessGone, that is not a failure
    func ready(_ e: XCUIElement) -> Bool {
      guard e.exists else { return false }
      var hittable = false
      let options = XCTExpectedFailure.Options()
      options.isStrict = false
      options.issueMatcher = {
        $0.compactDescription.localizedCaseInsensitiveContains("no matches found")
          || $0.compactDescription.localizedCaseInsensitiveContains("hittability")
      }
      continueAfterFailure = true
      XCTExpectFailure("the button went as it was looked at", options: options) { hittable = e.isHittable }
      continueAfterFailure = false
      return hittable
    }
    let press = element(app, "press-throw")
    if ready(press) {
      pressThrow(press)
      return "throw"
    }
    for id in ["raise-end-1", "raise-end-2"] {
      let end = element(app, id)
      if ready(end) && end.isEnabled && !end.label.contains("not allowed") {
        tapUnlessGone(end)
        return "raise"
      }
    }
    let place = element(app, "place-kubb")
    if ready(place) && place.isEnabled {
      tapUnlessGone(place)
      return "place"
    }
    let skip = element(app, "skip-computer")
    if ready(skip) {
      tapUnlessGone(skip)
      return "skip"
    }
    Thread.sleep(forTimeInterval: 0.5)
    return "wait"
  }

  /// THROW three times: THROW, POWER, RELEASE.
  @MainActor private func pressThrow(_ press: XCUIElement) {
    press.tap()
    Thread.sleep(forTimeInterval: 0.4)
    press.tap()
    press.tap()
  }

  @MainActor func testASoloTurnAtLifeSizeThenTheTableReplayAndInspector() throws {
    let app = launch()
    let play = element(app, "play-computer")
    XCTAssertTrue(play.waitForExistence(timeout: 30))
    shot("01-home")
    pickScene(app, "day")
    play.tap()
    element(app, "level-club").tap()
    let title = element(app, "board-title")
    XCTAssertTrue(title.waitForExistence(timeout: 30))
    XCTAssertTrue(element(app, "press-throw").waitForExistence(timeout: 30))
    // the throw to go, then our six batons (or the computer's turn first): a whole turn of ours
    var thrown = 0
    var steps = 0
    var backToUs = false
    var log: [String] = []
    let line = element(app, "board-line")
    while steps < 160 {
      steps += 1
      let did = step(app)
      if did == "throw" && thrown == 0 {
        // the first baton in the air
        Thread.sleep(forTimeInterval: 0.45)
        shot("02-life-size-park-mid-throw")
      }
      let now = "\(did): \(title.exists ? title.label : "-") / \(line.exists ? line.label : "-")"
      if log.last != now { log.append(now) }
      if did == "throw" {
        thrown += 1
      }
      // our opening turn (two batons, the engine's opening), the computer's turn with its
      // inkast raised by us, and the board back at our next turn
      if thrown >= 2, title.label.hasPrefix("Turn 3") {
        backToUs = true
        break
      }
    }
    let trail = log.suffix(25).joined(separator: " | ")
    XCTAssertGreaterThanOrEqual(thrown, 2, "threw \(thrown) times in \(steps) steps: \(trail)")
    XCTAssertTrue(backToUs, "board says \(title.label): \(trail)")

    // the same match on the table
    element(app, "switch-place").tap()
    XCTAssertTrue(element(app, "switch-place").waitForExistence(timeout: 20))
    Thread.sleep(forTimeInterval: 2)
    XCTAssertTrue(title.waitForExistence(timeout: 10))
    shot("03-tabletop")
    // and back to life size
    element(app, "switch-place").tap()
    Thread.sleep(forTimeInterval: 2)
    XCTAssertTrue(title.waitForExistence(timeout: 20))

    // the last throw again, slowly, then held still and inspected
    let replay = app.buttons["Replay"]
    XCTAssertTrue(replay.waitForExistence(timeout: 30))
    replay.tap()
    XCTAssertTrue(element(app, "replay-done").waitForExistence(timeout: 10))
    Thread.sleep(forTimeInterval: 1.5)
    element(app, "replay-play").tap()
    app.buttons["Inspect"].tap()
    XCTAssertTrue(element(app, "inspector-title").waitForExistence(timeout: 10))
    element(app, "toggle-contacts").tap()
    XCTAssertTrue(element(app, "surface-readout").waitForExistence(timeout: 5))
    XCTAssertTrue(element(app, "surface-readout").label.contains("friction"))
    Thread.sleep(forTimeInterval: 1.5)
    shot("06-position-inspector")
    element(app, "inspector-done").tap()
    element(app, "replay-done").tap()
    XCTAssertTrue(title.waitForExistence(timeout: 10))

    // the match is kept: a relaunch offers it again and carries on
    app.terminate()
    app.launch()
    let resume = element(app, "resume")
    XCTAssertTrue(resume.waitForExistence(timeout: 30))
    resume.tap()
    XCTAssertTrue(title.waitForExistence(timeout: 30))
    XCTAssertTrue(title.label.hasPrefix("Turn 3"), "resumed at \(title.label)")
  }

  /// A whole match against each bot, Beginner first, at life size on the board's THROW,
  /// until one side wins: every raise, punishment kubb and computer turn on the way.
  @MainActor func testBeginnerBotToTheEnd() throws { try playToTheEnd("beginner", scene: "day") }
  @MainActor func testClubBotToTheEnd() throws { try playToTheEnd("club", scene: "beach") }
  @MainActor func testProBotToTheEnd() throws { try playToTheEnd("pro", scene: "mars") }

  @MainActor private func playToTheEnd(_ level: String, scene: String) throws {
    let app = launch()
    let play = element(app, "play-computer")
    XCTAssertTrue(play.waitForExistence(timeout: 30))
    pickScene(app, scene)
    play.tap()
    element(app, "level-\(level)").tap()
    let title = element(app, "board-title")
    XCTAssertTrue(title.waitForExistence(timeout: 30))
    let line = element(app, "board-line")
    var log: [String] = []
    var counts: [String: Int] = [:]
    let end = Date().addingTimeInterval(30 * 60)
    var shots = 0
    while !title.label.hasSuffix(" wins"), Date() < end {
      let did = step(app)
      counts[did, default: 0] += 1
      let now = "\(did): \(title.label) / \(line.exists ? line.label : "-")"
      if log.last != now { log.append(now) }
      if did == "throw", (counts["throw"] ?? 0) % 12 == 1 {
        shots += 1
        shot("match-\(level)-\(shots)")
      }
    }
    let trail = log.suffix(20).joined(separator: " | ")
    XCTAssertTrue(title.label.hasSuffix(" wins"), "the \(level) match ends within 30 minutes: \(counts) \(trail)")
    shot("match-\(level)-end")
    print("VISION-MATCH \(level): \(title.label) \(counts)")
    app.buttons["Play again"].tap()
    let fresh = NSPredicate(format: "NOT (label ENDSWITH %@)", " wins")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: fresh, object: title)], timeout: 30), .completed)
  }

  @MainActor func testResigningEndsTheMatchAndPlaysAgain() throws {
    let app = launch()
    let play = element(app, "play-computer")
    XCTAssertTrue(play.waitForExistence(timeout: 30))
    pickScene(app, "snow")
    play.tap()
    element(app, "level-beginner").tap()
    let title = element(app, "board-title")
    XCTAssertTrue(title.waitForExistence(timeout: 30))
    element(app, "more").tap()
    app.buttons["Resign"].tap()
    element(app, "confirm-resign").tap()
    // a solo match opens on the throw to go: the engine holds a resignation made then until
    // the person's baton to go is out (the kit's resigningAtTheThrowToGoEndsOnTheBaton),
    // and then the match ends at once
    let press = element(app, "press-throw")
    XCTAssertTrue(press.waitForExistence(timeout: 30))
    pressThrow(press)
    let won = NSPredicate(format: "label ENDSWITH %@", " wins")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: won, object: title)], timeout: 30), .completed,
                   "board says \(title.label)")
    app.buttons["Play again"].tap()
    let fresh = NSPredicate(format: "NOT (label ENDSWITH %@)", " wins")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: fresh, object: title)], timeout: 30), .completed)
  }

  /// The tracked-hand path at life size, fed one timed throw (the simulator has no hands:
  /// VISION_FAKE_SWING): the pinch at the wood takes it, the pull winds the arm back,
  /// opening the fingers starts the swing, a pinch on the mark throws, and it lands with a verdict.
  @MainActor func testATrackedSwingThrows() throws {
    let app = launch(extra: ["VISION_FAKE_SWING": "1"])
    let practice = element(app, "practice")
    XCTAssertTrue(practice.waitForExistence(timeout: 30))
    pickScene(app, "day")
    practice.tap()
    let line = element(app, "board-line")
    XCTAssertTrue(line.waitForExistence(timeout: 30))
    let landed = NSPredicate(format: "label != %@ AND label != %@", "Throw at a kubb", "")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: landed, object: line)], timeout: 30), .completed)
    print("tracked swing verdict: \(line.label)")
    XCTAssertFalse(line.label.contains("SLOW"), line.label)
  }

  /// The simulator has no hand tracking, as a headset whose player tapped Don't Allow has
  /// none: at life size the coach line and the board say the hand's pull needs it and point
  /// to THROW, and the press throw works (QA visionos 9, M4). The display by the wood shows
  /// the throw's steps and, after the release, how it was timed.
  @MainActor func testWithoutHandTrackingTheBoardsThrowWorks() throws {
    let app = launch()
    let practice = element(app, "practice")
    XCTAssertTrue(practice.waitForExistence(timeout: 30))
    pickScene(app, "day")
    practice.tap()
    let off = element(app, "hands-off")
    XCTAssertTrue(off.waitForExistence(timeout: 30), "the board says the swing is off")
    let coach = element(app, "coach")
    XCTAssertTrue(coach.waitForExistence(timeout: 20))
    XCTAssertTrue(coach.label.contains("hand tracking") && coach.label.contains("THROW on the board"), coach.label)
    let press = element(app, "press-throw")
    XCTAssertTrue(press.waitForExistence(timeout: 10))
    XCTAssertEqual(press.label, "Throw")
    XCTAssertEqual(press.value as? String, "THROW")
    let hud = element(app, "timed-hud")
    XCTAssertTrue(hud.waitForExistence(timeout: 10), "the quiet display waits by the wood")
    Thread.sleep(forTimeInterval: 1.5)
    shot("hud-01-waiting")
    press.tap()
    XCTAssertEqual(press.value as? String, "POWER")
    Thread.sleep(forTimeInterval: 0.6)
    shot("hud-02-descending")
    let line = element(app, "board-line")
    press.tap()
    press.tap()
    Thread.sleep(forTimeInterval: 0.3)
    shot("hud-03-released")
    let landed = NSPredicate(format: "label != %@ AND label != %@", "Throw at a kubb", "")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: landed, object: line)], timeout: 30), .completed)
    XCTAssertFalse(line.label.contains("SLOW"), line.label)
    Thread.sleep(forTimeInterval: 1)
    shot("hands-off-press-thrown")
  }

  /// The wood waits at the table's near edge for a pinch, with the display beside it.
  @MainActor func testTheTableOffersTheWood() throws {
    let app = launch()
    let practice = element(app, "practice")
    XCTAssertTrue(practice.waitForExistence(timeout: 30))
    pickScene(app, "tournament")
    practice.tap()
    let switchPlace = element(app, "switch-place")
    XCTAssertTrue(switchPlace.waitForExistence(timeout: 30))
    switchPlace.tap()
    XCTAssertTrue(element(app, "board-title").waitForExistence(timeout: 20))
    Thread.sleep(forTimeInterval: 2)
    shot("03b-tabletop-wood")
  }

  @MainActor func testInspectASet() throws {
    let app = launch()
    let open = element(app, "inspect-set")
    XCTAssertTrue(open.waitForExistence(timeout: 30))
    pickScene(app, "neon")
    open.tap()
    let numbers = element(app, "set-numbers")
    XCTAssertTrue(numbers.waitForExistence(timeout: 20))
    XCTAssertTrue(numbers.label.contains("90") || app.staticTexts["90 × 90 × 300 mm"].exists)
    Thread.sleep(forTimeInterval: 1)
    shot("05-set-inspector")
  }

  /// Every scene the engine offers opens at life size, with its own ground and set.
  @MainActor func testEveryScenePractises() throws {
    let app = launch()
    let practice = element(app, "practice")
    XCTAssertTrue(practice.waitForExistence(timeout: 30))
    for id in ["day", "beach", "night", "tournament", "court", "snow", "bw", "neon", "mars"] {
      XCTAssertTrue(practice.waitForExistence(timeout: 20), id)
      pickScene(app, id)
      practice.tap()
      let scene = element(app, "board-scene")
      XCTAssertTrue(element(app, "press-throw").waitForExistence(timeout: 30), id)
      Thread.sleep(forTimeInterval: 1.5)
      shot("07-scene-\(id)")
      XCTAssertFalse(scene.label.isEmpty)
      element(app, "board-home").tap()
    }
  }

  @MainActor func testTechnoPractice() throws {
    let app = launch()
    let practice = element(app, "practice")
    XCTAssertTrue(practice.waitForExistence(timeout: 30))
    pickScene(app, "neon")
    practice.tap()
    let press = element(app, "press-throw")
    XCTAssertTrue(press.waitForExistence(timeout: 30))
    pressThrow(press)
    Thread.sleep(forTimeInterval: 1.2)
    shot("04-techno")
    let line = element(app, "board-line")
    let landed = NSPredicate(format: "label != %@ AND label != %@", "Throw at a kubb", "")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: landed, object: line)], timeout: 20), .completed)
  }

  /// The scene is chosen on Home itself: a non-default one is marked, Play the computer
  /// starts on it, and Resume names it.
  @MainActor func testHomePicksTheSceneAndResumeNamesIt() throws {
    let app = launch()
    let camping = element(app, "scene-night")
    XCTAssertTrue(camping.waitForExistence(timeout: 30))
    pickScene(app, "night")
    XCTAssertTrue(camping.isSelected)
    XCTAssertFalse(element(app, "scene-day").isSelected)
    Thread.sleep(forTimeInterval: 1)
    shot("10-home-scene-camping")
    element(app, "play-computer").tap()
    XCTAssertEqual(element(app, "level-scene").label, "Camping")
    element(app, "level-beginner").tap()
    let scene = element(app, "board-scene")
    XCTAssertTrue(scene.waitForExistence(timeout: 30))
    XCTAssertTrue(scene.label.hasPrefix("CAMPING"), scene.label)
    // Home from life size: the home window again, the match kept and named
    element(app, "board-home").tap()
    let resume = element(app, "resume")
    XCTAssertTrue(resume.waitForExistence(timeout: 30))
    XCTAssertTrue(resume.label.contains("Camping"), resume.label)
    XCTAssertTrue(element(app, "scene-night").isSelected)
    Thread.sleep(forTimeInterval: 1)
    shot("11-home-resume-camping")
  }

  /// More, New match… asks once, then returns to Home with the scene choice; the kept match
  /// stays until a new one starts. In practice, More changes the scene in place.
  @MainActor func testNewMatchFromTheBoardAndChangeSceneInPractice() throws {
    let app = launch()
    let play = element(app, "play-computer")
    XCTAssertTrue(play.waitForExistence(timeout: 30))
    pickScene(app, "beach")
    play.tap()
    element(app, "level-beginner").tap()
    let title = element(app, "board-title")
    XCTAssertTrue(title.waitForExistence(timeout: 30))
    // the board stands beside the pitch; bring it in front (here, the simulator's fixed view)
    element(app, "move-board").tap()
    Thread.sleep(forTimeInterval: 1)
    shot("16-board-moved-here")
    element(app, "more").tap()
    let newMatch = app.buttons["New match…"]
    XCTAssertTrue(newMatch.waitForExistence(timeout: 10))
    Thread.sleep(forTimeInterval: 1)
    shot("12-more-menu-match")
    newMatch.tap()
    let confirm = element(app, "confirm-new-match")
    XCTAssertTrue(confirm.waitForExistence(timeout: 10))
    confirm.tap()
    XCTAssertTrue(play.waitForExistence(timeout: 30))
    XCTAssertTrue(element(app, "scene-beach").isSelected)
    XCTAssertTrue(element(app, "resume").label.contains("Beach"))

    // practice: Change scene switches in place, on the board
    element(app, "practice").tap()
    let scene = element(app, "board-scene")
    XCTAssertTrue(scene.waitForExistence(timeout: 30))
    XCTAssertTrue(scene.label.hasPrefix("BEACH"), scene.label)
    element(app, "move-board").tap()
    element(app, "more").tap()
    let change = element(app, "change-scene")
    XCTAssertTrue(change.waitForExistence(timeout: 10))
    change.tap()
    // a submenu's items keep their names, not their identifiers
    let mars = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label == %@ AND identifier != %@", "Mars", "scene-mars")).firstMatch
    XCTAssertTrue(mars.waitForExistence(timeout: 10))
    Thread.sleep(forTimeInterval: 1)
    shot("13-more-menu-change-scene")
    mars.tap()
    let onMars = NSPredicate(format: "label BEGINSWITH %@", "MARS")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: onMars, object: scene)], timeout: 20), .completed, scene.label)

    // the table's board has Home too, and it comes back to the home window
    element(app, "switch-place").tap()
    Thread.sleep(forTimeInterval: 2.5)
    XCTAssertTrue(element(app, "board-home").waitForExistence(timeout: 20))
    shot("14-tabletop")
    element(app, "board-home").tap()
    XCTAssertTrue(play.waitForExistence(timeout: 30))
    XCTAssertTrue(element(app, "scene-mars").isSelected)
  }

  /// Inspect a set opens beside Home, so Home's buttons stay pressable for a second set.
  @MainActor func testTwoSetsFromHome() throws {
    let app = launch()
    let open = element(app, "inspect-set")
    XCTAssertTrue(open.waitForExistence(timeout: 30))
    pickScene(app, "mars")
    open.tap()
    XCTAssertTrue(element(app, "set-numbers").waitForExistence(timeout: 20))
    Thread.sleep(forTimeInterval: 1)
    shot("15-set-beside-home")
    XCTAssertTrue(element(app, "scene-tournament").isHittable)
    pickScene(app, "tournament")
    XCTAssertTrue(open.isHittable)
    open.tap()
    let tournament = app.staticTexts["Tournament · USA set"]
    XCTAssertTrue(tournament.waitForExistence(timeout: 20))
  }

  /// "The king is in the way" by the wood (engine 1.13.0's aim.kingInLine): a kept match at
  /// the person's baton where no line to the field kubb clears the king says so from the
  /// start, at life size and on the table; one whose offered line is clear does not. The
  /// positions are the kit's Fixtures/king checkpoints, passed as their text
  /// (TEST_RUNNER_KING_BEHIND and TEST_RUNNER_KING_CLEAR; skipped without them).
  @MainActor func testTheKingInTheWayByTheWood() throws {
    let env = ProcessInfo.processInfo.environment
    guard let behind = env["KING_BEHIND"], let clear = env["KING_CLEAR"] else {
      throw XCTSkip("needs TEST_RUNNER_KING_BEHIND and TEST_RUNNER_KING_CLEAR")
    }
    func open(_ kept: String) -> XCUIApplication {
      let app = launch(extra: ["VISION_TEST_KEPT": kept])
      let resume = element(app, "resume")
      XCTAssertTrue(resume.waitForExistence(timeout: 30))
      resume.tap()
      XCTAssertTrue(element(app, "board-title").waitForExistence(timeout: 30))
      return app
    }
    let words = "The king is in the way"
    var app = open(behind)
    let coach = element(app, "coach")
    XCTAssertTrue(coach.waitForExistence(timeout: 20))
    XCTAssertTrue(coach.label.hasPrefix(words), coach.label)
    Thread.sleep(forTimeInterval: 1)
    shot("20-king-in-the-way-life-size")
    element(app, "switch-place").tap()
    Thread.sleep(forTimeInterval: 2.5)
    XCTAssertTrue(element(app, "coach").waitForExistence(timeout: 20))
    XCTAssertTrue(element(app, "coach").label.hasPrefix(words), element(app, "coach").label)
    shot("21-king-in-the-way-tabletop")
    app.terminate()
    app = open(clear)
    Thread.sleep(forTimeInterval: 2.5)
    let line = element(app, "coach")
    XCTAssertFalse(line.exists && line.label.contains(words), line.label)
    shot("22-king-clear-life-size")
  }
}

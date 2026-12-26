import CoreGraphics
import Foundation
@testable import KubbPitch
import Testing
@testable import KubbRenderer

/// Standing kubbs up, placing one, and playing a mode without a pointer.
@Suite(.tags(.everyChange)) @MainActor struct HandControlsTests {
  private let size = CGSize(width: 390, height: 844)

  private func playing(_ mode: HandGame.Mode, seed: Int = 3, _ body: @MainActor (HandGame) async throws -> Void) async throws {
    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
    try game.begin(.init(mode: mode, seed: seed))
    try await body(game)
  }

  /// Plays with the hand and `proceed` alone until `found`.
  private func play(_ g: HandGame, until found: (HandGame) -> Bool) async throws -> Bool {
    for i in 1...1200 {
      await Task.yield() // the main actor is every other suite's too
      let now = Double(i) * 4
      if found(g) { return true }
      if g.choosing { try g.bat(first: false) }
      if g.canThrow {
        let dial = try #require(g.board.dial.timing)
        let p = now + dial.back / dial.descent
        for t in [now, p, p + (dial.back + dial.stop) / dial.sweep] {
          try g.down(.space, at: t)
          g.up(.space)
        }
      } else {
        try g.proceed()
      }
      try g.tick(dt: 0.05, at: now + 3)
      if g.board.playing { try g.board.skipPlayback() }
      if g.board.raiseShowing { try g.board.finishRaiseShows() }
    }
    return false
  }

  private func twoGoodEnds(_ g: HandGame) -> Bool {
    g.raising && g.board.raiseEnds(in: size).filter(\.ok).count == 2
  }

  private func tapStands(_ g: HandGame, end: Int) throws {
    let kubb = try #require(g.board.raiseNeed?.kubb)
    let want = try #require(g.board.raiseNeed?.ends?[end])
    let at = try #require(g.board.raiseEnds(in: size).first { $0.index == end }).label
    let press = try g.press(at, size: size)
    try g.lift(press, at: at, size: size, far: false)
    let stood = try #require(g.board.scene.items.first { $0.id == kubb })
    #expect(hypot(stood.center.x - want.pose.x, stood.center.y - want.pose.y) < 0.02)
  }

  // The seeds are ones whose games reach the kubb soon: playing on is slow.
  @Test func aTapStandsTheKubbOnTheEndChosen() async throws {
    try await playing(.baseball) { g in
      guard try await play(g, until: twoGoodEnds) else { Issue.record("No kubb with two ends to choose"); return }
      try tapStands(g, end: 1)
    }
  }

  @Test func aDragTipsTheKubbUpAndAShortOneLaysItBack() async throws {
    try await playing(.power) { g in
      guard try await play(g, until: twoGoodEnds) else { Issue.record("No kubb with two ends to choose"); return }
      let n = g.board.raiseNeed?.n
      let shape = try #require(g.board.raiseGeometry(in: size))
      let from = CGPoint(x: shape.outline.map(\.x).reduce(0, +) / CGFloat(shape.outline.count),
                         y: shape.outline.map(\.y).reduce(0, +) / CGFloat(shape.outline.count))
      let end = try #require(g.board.raiseEnds(in: size).first).label
      let way = CGVector(dx: end.x - from.x, dy: end.y - from.y), l = max(1, hypot(way.dx, way.dy))
      func to(_ d: CGFloat) -> CGPoint { CGPoint(x: from.x + way.dx / l * d, y: from.y + way.dy / l * d) }

      var press = try g.press(from, size: size)
      try g.drag(press, to: to(7), size: size, far: true)
      try g.lift(press, at: to(7), size: size, far: true)
      #expect(g.raising && g.board.raiseNeed?.n == n)

      press = try g.press(from, size: size)
      try g.drag(press, to: to(400), size: size, far: true)
      try g.lift(press, at: to(400), size: size, far: true)
      #expect(!g.raising || g.board.raiseNeed?.n != n)
    }
  }

  /// `play` presses one button all the way: it raises, passes the bot's turn and throws on.
  @Test func oneButtonGoesOnAndAPunishmentKubbFollowsTheFinger() async throws {
    try await playing(.power, seed: 7) { g in
      var raised = false, threwOn = false
      guard try await play(g, until: { g in
        if g.raising { raised = true }
        if raised && g.canThrow { threwOn = true }
        return g.placing
      }) else { Issue.record("No punishment kubb"); return }
      #expect(raised && threwOn)
      let press = try g.press(CGPoint(x: 150, y: 420), size: size)
      let first = try #require(g.board.cursor)
      try g.drag(press, to: CGPoint(x: 260, y: 420), size: size, far: true)
      let then = try #require(g.board.cursor)
      #expect(then.x > first.x)
    }
  }

  private func marker(_ g: HandGame) throws -> CGPoint {
    let m = try #require(g.board.scene.marker)
    return CGPoint(x: m.x, y: m.y)
  }

  /// Jamie, 2026-12-26: a tap that shook ran the thrower along the baseline and off the pitch.
  @Test(arguments: [HandGame.Mode.baseball, .power, .kingrace]) func aTapThatShakesAimsAsOneThatDoesNot(_ mode: HandGame.Mode) async throws {
    try await playing(mode) { g in
      guard try await play(g, until: { $0.mayAim && $0.board.scene.marker != nil }) else { Issue.record("No aim"); return }
      let at = CGPoint(x: 270, y: 480)
      let first = try marker(g)
      try g.lift(g.press(at, size: size), at: at, size: size, far: false)
      let still = try marker(g), stood = try #require(g.board.scene.thrower)
      try g.board.replan("setTarget", #"{"x":\#(first.x),"y":\#(first.y)}"#)
      let before = try marker(g)
      let press = try g.press(at, size: size, at: 1)
      for i in 1...12 {
        try g.drag(press, to: CGPoint(x: at.x + CGFloat(i % 3), y: at.y), size: size, far: false, at: 1 + Double(i) / 60)
      }
      #expect(try marker(g) == before)
      try g.lift(press, at: at, size: size, far: false)
      let shook = try marker(g), stands = try #require(g.board.scene.thrower)
      #expect(hypot(shook.x - still.x, shook.y - still.y) < 0.01 && abs(stands.x - stood.x) < 0.01)
    }
  }

  @Test func aDragMovesTheCircleByItsTravelUnderTheLens() async throws {
    try await playing(.baseball) { g in
      guard try await play(g, until: { $0.mayAim && $0.board.scene.marker != nil }) else { Issue.record("No aim"); return }
      let before = try marker(g)
      let press = try g.press(CGPoint(x: 200, y: 600), size: size, at: 1)
      for i in 1...30 { try g.drag(press, to: CGPoint(x: 200 + i * 2, y: 600), size: size, far: true, at: 1 + Double(i) / 60) }
      #expect(g.aimTouch?.lens != nil)
      let after = try marker(g)
      #expect(after.x > before.x + 0.05 && after.x < before.x + 0.6 + 0.01)
      try g.lift(press, at: CGPoint(x: 260, y: 600), size: size, far: true)
      #expect(try marker(g) == after)
    }
  }

  @Test func twoFingersWalkTheStanceAndAimAfterwardsLeavesIt() async throws {
    try await playing(.baseball) { g in
      guard try await play(g, until: { $0.mayAim && $0.board.scene.marker != nil }) else { Issue.record("No aim"); return }
      let before = try #require(g.board.scene.thrower)
      for _ in 1...2 { try g.walk(by: CGVector(dx: 80, dy: 0), size: size) }
      let walked = try #require(g.board.scene.thrower)
      #expect(walked.x > before.x + 0.3)
      let at = CGPoint(x: 120, y: 480)
      try g.lift(g.press(at, size: size), at: at, size: size, far: false)
      let then = try #require(g.board.scene.thrower)
      #expect(abs(then.x - walked.x) < 0.01)
    }
  }

  @Test func aRaceHasNothingToGoOnWith() async throws {
    try await playing(.kingrace) { g in
      let went = try g.proceed()
      #expect(!went)
    }
  }

  @Test func focusMovesBetweenACardsButtons() {
    let rects = [CGRect(x: 0, y: 0, width: 100, height: 48), CGRect(x: 110, y: 0, width: 100, height: 48),
                 CGRect(x: 0, y: 60, width: 210, height: 48), CGRect(x: 0, y: 120, width: 210, height: 48)]
    #expect(FocusStep.next(from: nil, in: rects, dx: 0, dy: 1) == 0)
    #expect(FocusStep.next(from: rects[0], in: rects, dx: 1, dy: 0) == 1)
    #expect(FocusStep.next(from: rects[1], in: rects, dx: 0, dy: 1) == 2)
    #expect(FocusStep.next(from: rects[2], in: rects, dx: 0, dy: 1) == 3)
    #expect(FocusStep.next(from: rects[3], in: rects, dx: 0, dy: 1) == nil)
    #expect(FocusStep.next(from: nil, in: [], dx: 0, dy: 1) == nil)
  }

  /// A TV watching Power says whose throw it is, never "Your throw".
  @Test func aWatcherIsNotToldItIsTheirThrow() {
    #expect(TurnWords.of(room: "Lucky Larch throws", bot: false) == "Lucky Larch throws")
    #expect(TurnWords.of(room: "", bot: false) == gameText("Waiting for the others"))
    #expect(TurnWords.of(room: nil, bot: false) == gameText("Your throw"))
    #expect(TurnWords.of(room: nil, bot: true) == gameText("Bot throws"))
  }

  @Test func backGivesUpAPitchThatIsStillOpening() {
    #expect(BusyBack.of(room: false, link: true) == .close)
    #expect(BusyBack.of(room: false, link: false) == .cancel)
    #expect(BusyBack.of(room: true, link: true) == .wait)
    // Esc and B are heard then, though no other key is; never behind a sheet
    #expect(BusyBack.heard(busy: true, presenting: false, over: false))
    #expect(BusyBack.heard(busy: true, presenting: false, over: true))
    #expect(!BusyBack.heard(busy: true, presenting: true, over: false))
    #expect(!BusyBack.heard(busy: false, presenting: false, over: true))
  }

  /// The larger button on a TV still leaves the throw's picture clear above it.
  @Test func theLargerButtonStaysClearOfThePicture() {
    let size = CGSize(width: 1920, height: 1080), safe = ScreenInsets(top: 60, left: 80, bottom: 60, right: 80)
    let large = HandScale.button(1.5)
    #expect(large.width == ThrowHud.button.width * 1.5)
    let button = ThrowHud.throwButton(size: size, safe: safe, button: large)
    let box = HandOverlay.place(size: size, safe: safe, over: button, scale: 1.5).box
    #expect(box.maxY < button.minY && box.minX > size.width / 2 && box.maxX <= size.width - safe.right)
    #expect(button.maxX <= size.width - safe.right && button.maxY <= size.height - safe.bottom)
  }
}

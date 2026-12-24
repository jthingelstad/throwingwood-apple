import CoreGraphics
import Foundation
@testable import KubbPitch
import Testing
@testable import KubbRenderer

/// Standing kubbs up, placing one, and playing a mode without a pointer.
@Suite(.tags(.everyChange)) @MainActor struct HandControlsTests {
  private let size = CGSize(width: 390, height: 844)

  private func playing(_ mode: HandGame.Mode, _ body: (HandGame) throws -> Void) throws {
    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
    try game.begin(.init(mode: mode, seed: 7))
    try body(game)
  }

  /// Plays with the hand and `proceed` alone until `found`.
  private func play(_ g: HandGame, until found: (HandGame) -> Bool) throws -> Bool {
    for i in 1...1200 {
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

  @Test(arguments: [HandGame.Mode.baseball, .power]) func aTapStandsTheKubbOnTheEndChosen(_ mode: HandGame.Mode) throws {
    for end in 0...1 {
      try playing(mode) { g in
        guard try play(g, until: twoGoodEnds) else { Issue.record("No kubb with two ends to choose"); return }
        let kubb = try #require(g.board.raiseNeed?.kubb)
        let want = try #require(g.board.raiseNeed?.ends?[end])
        let at = try #require(g.board.raiseEnds(in: size).first { $0.index == end }).label
        let press = try g.press(at, size: size)
        try g.lift(press, at: at, size: size, far: false)
        let stood = try #require(g.board.scene.items.first { $0.id == kubb })
        #expect(hypot(stood.center.x - want.pose.x, stood.center.y - want.pose.y) < 0.02)
      }
    }
  }

  @Test func aDragTipsTheKubbUpAndAShortOneLaysItBack() throws {
    try playing(.power) { g in
      guard try play(g, until: twoGoodEnds) else { Issue.record("No kubb with two ends to choose"); return }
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

  @Test func aPunishmentKubbFollowsTheFinger() throws {
    try playing(.power) { g in
      guard try play(g, until: \.placing) else { Issue.record("No punishment kubb"); return }
      let press = try g.press(CGPoint(x: 150, y: 420), size: size)
      let first = try #require(g.board.cursor)
      try g.drag(press, to: CGPoint(x: 260, y: 420), size: size, far: true)
      let then = try #require(g.board.cursor)
      #expect(then.x > first.x)
    }
  }

  @Test(arguments: [HandGame.Mode.baseball, .power, .kingrace]) func oneButtonGoesOn(_ mode: HandGame.Mode) throws {
    try playing(mode) { g in
      if mode.racing {
        let went = try g.proceed()
        #expect(!went)
        return
      }
      var raised = false
      let went = try play(g) { g in
        if g.raising { raised = true }
        return raised && g.canThrow
      }
      #expect(went)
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
}

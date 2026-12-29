import Foundation
import KubbEngine
import KubbPitch
import Testing
@testable import KubbRenderer

/// The throw to go's 3, 2, 1 (the web's tests/game/togo-count tests).
@MainActor struct TogoCountTests {
  private func step(
    _ c: inout TogoCount, _ now: Double, clock: TogoCount.Clock? = nil, mine: Bool = true, busy: Bool = false,
    letDown: Double? = nil, key: String = "1:A"
  ) -> TogoCount.Step? {
    c.step(key: key, count: 3000, clock: clock, mine: mine, busy: busy, letDown: letDown, now: now)
  }

  @Test func numbers() {
    #expect([nil, -3.1, -3, -2.01, -2, -0.5, 0, 0.69, 0.7].map { TogoCount.number($0) } == [nil, nil, 3, 3, 2, 1, 0, 0, nil])
  }

  @Test func onOneDevice() {
    var c = TogoCount()
    #expect(step(&c, 10) == nil && c.shown == nil)
    var seen: [Int] = [], started: Double?
    var t = 10.0
    while started == nil, t < 16 {
      t += 0.05
      if case .start(let at) = step(&c, t) { started = at }
      if let s = c.shown, s != seen.last { seen.append(s) }
    }
    #expect(seen == [3, 2, 1, 0])
    #expect(started.map { abs($0 - 14.5) < 0.001 } == true)
    c.started(at: t)
    #expect(step(&c, t + 0.1, busy: true) == nil)
    #expect(step(&c, t + 0.4, letDown: t + 0.3) == .miss)
  }

  @Test func theScreenAway() {
    var c = TogoCount()
    _ = step(&c, 10)
    #expect(step(&c, 60) == nil && c.shown == nil)  // not a miss: counted again
    #expect(step(&c, 60.4) == nil)
  }

  /// The menu opened on a swing the count started: counted again, never a miss (the web's).
  @Test func aMenuOnTheSwing() {
    var c = TogoCount()
    var t = 10.0
    while t < 16, step(&c, t) == nil { t += 0.1 }
    #expect(t < 15)
    c.started(at: t)
    _ = step(&c, t + 0.1, busy: true)
    #expect(step(&c, t + 1.3) == nil && c.shown == nil)
    #expect(step(&c, t + 1.7) == nil)
    var again: TimeInterval?
    for i in 1...60 where again == nil {
      if case .start = step(&c, t + 1.7 + Double(i) / 10) { again = Double(i) / 10 }
    }
    #expect(again.map { $0 > 4.3 && $0 < 4.8 } == true)
    // let down before the menu opened: still the miss it was
    c.started(at: 100)
    #expect(step(&c, 110, letDown: 101) == .miss)
  }

  @Test func onAPitch() {
    var c = TogoCount()
    #expect(step(&c, 10, clock: .init()) == nil && c.shown == nil)
    #expect(step(&c, 11, clock: .init(round: 1, at: 13)) == nil && c.shown == 2)
    #expect(step(&c, 12, clock: .init(round: 1, at: 13), mine: false) == nil && c.shown == 1)
    #expect(step(&c, 13.1, clock: .init(round: 1, at: 13)) == .start(13))
    #expect(step(&c, 14, clock: .init(round: 1, at: 13)) == .start(14))
    #expect(step(&c, 15.6, clock: .init(round: 1, at: 13)) == .miss)
    // an old let-down is no miss in the round thrown again
    #expect(step(&c, 20.05, clock: .init(round: 2, at: 20), letDown: 19, key: "2:A") == .start(20))
  }

  /// A whole throw to go against the bot, swung by the count, and one let go by.
  @Test(arguments: [HandGame.Mode.kubb, .baseball]) func aGame(_ mode: HandGame.Mode) throws {
    let defaults = try #require(UserDefaults(suiteName: "togo-count-\(UUID().uuidString)"))
    defaults.set(true, forKey: HandGame.learned)
    let g = try HandGame(appVersion: "test", defaults: defaults, directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    try g.begin(.init(mode: mode, name: "Brave Birch", level: "standard", computer: "club", seed: 7))
    #expect(g.board.need?.kind == "togo" && g.board.togoCounts && g.canThrow)
    var now = 100.0, seen: [Int] = []
    try g.down(.primaryClick, at: now)
    g.up(.primaryClick)
    #expect(!g.swinging, "a press starts nothing")
    while !g.swinging, now < 110 {
      now += 1.0 / 60
      try g.tick(dt: 1.0 / 60, at: now)
      if let s = g.board.togo.shown, s != seen.last { seen.append(s) }
    }
    #expect(g.swinging && seen == [3, 2, 1, 0])
    // nothing pressed: the swing goes by, and the bot goes first
    while g.board.result?.togo != true, now < 130 {
      now += 1.0 / 60
      try g.tick(dt: 1.0 / 60, at: now)
    }
    let r = try #require(g.board.result)
    #expect(r.togo == true && r.how == "missed" && r.first == "B" && r.A?.missed == true)
    #expect(TogoWords.rest(r)?.hasPrefix("Brave Birch missed") == true)
  }
}

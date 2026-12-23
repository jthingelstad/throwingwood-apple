import Foundation
import KubbEngine
import KubbPitch
import Testing
@testable import KubbRenderer

@Suite(.tags(.everyChange)) @MainActor struct ModeGameTests {
  private func temporary(_ body: (UserDefaults, URL) throws -> Void) throws {
    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    try body(defaults, dir)
  }

  private func stroke(_ game: HandGame, _ now: Double) throws {
    let dial = try #require(game.board.dial.timing)
    let p = now + dial.back / dial.descent
    for t in [now, p, p + (dial.back + dial.stop) / dial.sweep] {
      try game.down(.space, at: t)
      game.up(.space)
    }
  }

  @Test(arguments: [HandGame.Mode.kingrace, .many])
  func raceSavesAndFinishes(_ mode: HandGame.Mode) throws {
    try temporary { defaults, dir in
      var g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      try g.begin(.init(mode: mode, seed: 7))
      let r = try #require(g.race)
      #expect(r.lanes.count == (mode == .many ? 8 : 2))
      #expect(r.phase == "ready")
      try g.tick(dt: 0.016, at: 0)
      #expect(g.race?.phase == "countdown")
      #expect(!g.canThrow)
      try g.tick(dt: 0.016, at: 5)
      #expect(g.canThrow)
      try stroke(g, 5)
      try g.board.skipPlayback()
      #expect(g.race?.lanes["A"]?.batons == 1)
      let hash = try g.board.engine.hash()
      try g.close()
      g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      let snap = try #require(try g.save(mode).read())
      let node = try JSONNode.parse(snap)
      #expect(PitchSession.engineOf(snap) == "4.1")
      #expect(node["opts"]?["variant"]?.string == "speed")
      #expect(node["race"]?["game"]?.string == mode.rawValue)
      try g.resume(mode)
      #expect(try g.board.engine.hash() == hash)
      try g.tick(dt: 0.016, at: 0)
      try g.clock.resign(game: g, side: "A")
      for i in 1...650 where g.race?.phase != "over" {
        try g.tick(dt: 0.016, at: Double(i))
      }
      #expect(g.race?.phase == "over")
      #expect(g.race?.order?.count == r.lanes.count)
      #expect(try !g.save(mode).holdsUnfinished())
    }
  }

  @Test func powerTurnAndShop() throws {
    try temporary { defaults, dir in
      let g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .power, seed: 7))
      #expect(g.power?.moves.count ?? 0 > 0)
      for i in 1...900 {
        if g.canThrow {
          if let m = g.power?.moves.first(where: { $0.ok && $0.id == "bonus" }) {
            let before = g.power?.power["A"] ?? 0
            try g.buy(m.id)
            #expect(g.power?.power["A"] == before - m.cost)
            return
          }
          try stroke(g, Double(i) * 4)
        }
        try g.tick(dt: 0.05, at: Double(i) * 4 + 3)
        if g.board.playing { try g.board.skipPlayback() }
        if g.board.raiseShowing { try g.board.finishRaiseShows() }
        if g.board.raiseIsOurs { _ = try g.board.raise() }
      }
      Issue.record("No buy became available")
    }
  }
}

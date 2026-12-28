import CoreGraphics
import Foundation
import Testing
@testable import KubbPitch
@testable import KubbRenderer

/// Baseball's kubb left standing, put down by hand, and the red kubb that must fall first. The
/// positions are the web's (its tests/fixtures/baseball-place-4.1.json, read as 4.3): side A with three kubbs to
/// place, and side A at bat with a field kubb on the line.
@Suite(.tags(.everyChange)) @MainActor struct BaseballPlaceTests {
  private struct Snaps: Decodable { let place, first: String }
  private let size = CGSize(width: 390, height: 844)

  private func opened(_ pick: KeyPath<Snaps, String>, _ body: @MainActor (HandGame) throws -> Void) throws {
    let url = try #require(Bundle.module.url(forResource: "baseball-place-4.3", withExtension: "json", subdirectory: "Fixtures"))
    let snaps = try JSONDecoder().decode(Snaps.self, from: Data(contentsOf: url))
    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
    try game.save(.baseball).write(snaps[keyPath: pick])
    try game.resume(.baseball)
    try game.tick(dt: 0.016, at: 1)
    try body(game)
  }
  private func free(_ x: Double, _ place: ModePlace) -> Bool {
    place.free.contains { x >= $0.x0 - 1e-9 && x <= $0.x1 + 1e-9 }
  }

  @Test func aStepGoesPastATakenStretch() {
    let place = ModePlace(side: "A", kubb: "a1", left: 1, at: .init(x: -1, y: 0),
                          free: [.init(x0: -2.2, y0: 0, x1: -0.1, y1: 0), .init(x0: 0.1, y0: 0, x1: 2.2, y1: 0)])
    #expect(place.onLine(-1.5).x == -1.5 && place.onLine(9).x == 2.2 && place.onLine(-9).x == -2.2)
    #expect(place.onLine(-0.04).x == -0.1 && place.onLine(0.04).x == 0.1)
    #expect(place.onLine(-0.05, from: -0.1).x == 0.1 && place.onLine(0.05, from: 0.1).x == -0.1)
    #expect(place.onLine(2.25, from: 2.2).x == 2.2)
  }

  @Test func eachKubbIsPlacedByHandAndTakesItsPlace() throws {
    try opened(\.place) { g in
      let first = try #require(g.board.placeAsked)
      #expect(first.left == 3 && g.placing && !g.choosing && !g.canThrow)
      #expect(g.board.cursor?.x == first.at.x)
      let shown = g.picture(selected: .baseball, aiming: false)
      let hand = shown.items.filter { $0.id == first.kubb }
      #expect(shown.handle?.y == 0 && hand.count == 1 && hand.first?.y == 0 && first.at.y == 0)
      let foot = try #require(shown.projection(size, g.board.camera).project(V3(first.at.x, 0, 0)))
      #expect(CGRect(origin: .zero, size: size).contains(CGPoint(x: foot.x, y: foot.y)))
      // a drag far past the end stops at the last legal place
      _ = try g.press(CGPoint(x: 389, y: 420), size: size)
      #expect(g.board.cursor?.x == first.free.map(\.x1).max())
      for left in [2, 1, 0] {
        let x = try #require(g.board.cursor?.x)
        #expect(try g.proceed())
        if left > 0 {
          let next = try #require(g.board.placeAsked)
          #expect(next.left == left && !free(x, next))
          try g.board.nudgePunishment(by: CGVector(dx: -5, dy: 0))
          #expect(try free(#require(g.board.cursor?.x), next))
        }
      }
      #expect(g.board.placeAsked == nil && !g.placing && g.board.scene.handle == nil && g.board.need?.kind == "throw")
      // and the throw is seen from its thrower's end again
      #expect(g.board.scene.frameSide == g.board.need?.side)
    }
  }

  @Test func onlyWhoeverPlacesIsTakenToThatEnd() throws {
    try opened(\.place) { g in
      g.board.acceptsInput = false
      try g.board.controlChanged()
      #expect(g.board.placeAsked?.at.y == 8 && g.board.scene.handle == nil && !g.placing)
      g.board.acceptsInput = true
      try g.board.controlChanged()
      #expect(g.board.placeAsked?.at.y == 0)
      #expect(g.board.scene.handle?.y == 0)
      #expect(g.placing)
    }
  }

  @Test func aGameFromBeforePlacingSaysWhatChanged() throws {
    try opened(\.place) { g in
      #expect(g.kept(.baseball) == .resumable && !g.beganBeforePlacing(.baseball))
      let text = try #require(try g.save(.baseball).read())
      #expect(text.contains(#""variantRev":4"#))
      try g.save(.baseball).write(text.replacingOccurrences(of: #""variantRev":4"#, with: #""variantRev":3"#))
      #expect(g.kept(.baseball) == .changed && g.beganBeforePlacing(.baseball))
    }
  }

  @Test func aStandInPlacesFromThatSidesEndAndAWatcherKeepsTheirOwn() throws {
    try opened(\.place) { g in
      // the host on side B: first placing for the player on A who left, then only watching
      g.board.playerSide = { "B" }
      g.board.sideView(size: size, safe: ScreenInsets(top: 62, bottom: 34))
      #expect(g.score?.frame == "A" && g.board.placeAsked?.at.y == 0 && g.board.scene.handle != nil)
      g.board.acceptsInput = false
      g.board.sideView(size: size, safe: ScreenInsets(top: 62, bottom: 34))
      #expect(g.score?.frame == "B" && g.board.placeAsked?.at.y == 8 && g.board.scene.handle == nil && !g.placing)
    }
  }

  @Test func theKubbToHitFirstIsRedAndSaidSo() throws {
    try opened(\.first) { g in
      let score = try #require(g.score)
      let ids = Set((score.first ?? []).map(\.id))
      #expect(!ids.isEmpty && g.picture(selected: .baseball, aiming: true).park?.first == ids)
      let words = BaseballWords(score: score) { $0 }
      #expect(words.firstLine(g.board.need) == "Hit the red kubb first")
      #expect(words.firstLine(nil) == nil)
      #expect(ParkPaint.read?.first.light.rgb == 0xe2483d)
    }
  }
}

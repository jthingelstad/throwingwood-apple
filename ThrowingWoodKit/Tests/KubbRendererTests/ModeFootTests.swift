import CoreGraphics
import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

/// ARC, TILT, THROW and the emote button at a mode's foot, as in Kubb.
@MainActor struct ModeFootTests {
  nonisolated private static let screens: [(CGSize, ScreenInsets)] = [
    (CGSize(width: 375, height: 667), ScreenInsets(top: 20)),
    (CGSize(width: 390, height: 844), ScreenInsets(top: 47, bottom: 34)),
    (CGSize(width: 844, height: 390), ScreenInsets(left: 47, bottom: 21, right: 47)),
    (CGSize(width: 1024, height: 1366), ScreenInsets(top: 24, bottom: 20)),
    (CGSize(width: 1366, height: 1024), ScreenInsets(top: 24, bottom: 20)),
  ]

  /// Kubb 99's map stands right under the menu upright, beside the block and clear of the wood.
  @Test func aMapWithACornerOfItsOwn() {
    let phone = CGSize(width: 420, height: 912), safe = ScreenInsets(top: 68, bottom: 34)
    let under = ModeFoot(size: phone, safe: safe, header: 260), own = ModeFoot(size: phone, safe: safe, header: 260, corner: 126)
    #expect(under.minimap.minY > 260 && own.minimap.minY > 126 && own.minimap.minY < 160)
    #expect(own.minimap.minX == under.minimap.minX && own.plates == under.plates)
  }

  @Test(arguments: screens.indices) func thePartsStandClearOfEachOther(at i: Int) throws {
    let (size, safe) = Self.screens[i]
    let header: CGFloat = safe.top + 110
    let foot = ModeFoot(size: size, safe: safe, header: header)
    let closed = foot.plates.plates(open: nil)
    let parts = [try #require(closed[.arc]), try #require(closed[.tilt]), foot.hint, foot.emote]
    let screen = CGRect(x: safe.left, y: safe.top, width: size.width - safe.left - safe.right, height: size.height - safe.top - safe.bottom)
    for (n, part) in parts.enumerated() {
      #expect(screen.contains(part) && part.height >= 44)
      for other in parts[(n + 1)...] { #expect(!part.intersects(other)) }
    }
    for plate in [TrayPlate.arc, .tilt] {
      let open = try #require(foot.plates.plates(open: plate)[plate])
      #expect(screen.contains(open) && open.height > parts[0].height)
      if !WideLayout.isWide(size) { #expect(open.minY >= header) }
    }
  }

  @Test(arguments: [HandGame.Mode.kubb, .baseball, .power, .kingrace, .many]) func bothMoveTheThrow(mode: HandGame.Mode) throws {
    let folder = URL.temporaryDirectory.appending(path: "foot-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let name = "foot-" + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: folder)
    try game.begin(.init(mode: mode, level: "standard", seed: 7))
    let board = game.board
    var now = 100.0
    func tick() throws { now += 1.0 / 30; try game.tick(dt: 1.0 / 30, at: now) }
    for _ in 0..<4000 where !(game.canThrow && board.canAim) {
      board.dismissHandoff()
      try tick()
    }
    try #require(game.canThrow && board.canAim)
    try board.tapPlate(.arc)
    #expect(board.openPlate == .arc)
    for phase in [SlidePhase.down, .move, .up] { board.slide(.arc, to: 0.2, phase: phase); try tick() }
    let arc = try #require(board.loft)
    for phase in [SlidePhase.down, .move, .up] { board.slide(.arc, to: 0.8, phase: phase); try tick() }
    let higher = try #require(board.loft)
    #expect(abs(higher - arc) > 1)
    try board.tapPlate(.tilt)
    for phase in [SlidePhase.down, .move, .up] { board.slide(.side, to: 0.9, phase: phase); try tick() }
    #expect((board.sideStep ?? 0) > 0)
    for _ in 0..<3 { try tick() }
    #expect(try #require(board.loft) == higher)
    // THROW, or a throw to go's count, closes the open plate and starts the hand
    try game.down(.enter, at: now)
    for _ in 0..<200 where board.togoCounts && !game.swinging { try tick() }
    #expect(board.openPlate == nil && game.swinging)
  }
}

import CoreGraphics
import Foundation
import Testing
@testable import KubbRenderer

@MainActor struct SpeedwayHallTests {
  @Test func wallsHaveTheWebsBays() {
    // the far wall: an arch to a lane, seven whole ones in 48 m; five to a side wall
    func arches(_ wall: SpeedwayHall.Wall) -> Int { wall.layers.first { $0.part == .cloud }?.shapes.count ?? 0 }
    #expect(arches(SpeedwayHall.far) == 7 && arches(SpeedwayHall.side) == 5)
    #expect(SpeedwayHall.far.layers.map(\.part) == SpeedwayHall.Part.allCases)
    for wall in [SpeedwayHall.far, SpeedwayHall.side] {
      #expect(wall.layers.allSatisfy { $0.shapes.allSatisfy { $0.allSatisfy {
        abs($0.x) <= wall.half + 0.001 && (0...SpeedwayHall.height).contains($0.y)
      } } })
    }
  }

  @Test func lightsFollowTheCountAndGoDarkAgain() throws {
    var board = SpeedBoard(try RaceBoardTests.race(), at: 0)
    #expect(board.lit == 0)  // a race that is over
    board.countdown = 3000
    for (now, lit) in [(-3000, 1), (-2000, 2), (-1000, 3), (-1, 3), (0, 4), (3000, 4), (3001, 0)] {
      board.now = now
      #expect(board.lit == lit, "\(now)")
    }
  }

  /// The hall stands behind a race on every shape of screen, and only there.
  @Test func hallIsDrawnBehindARace() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let suite = UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try game.begin(.init(mode: .kingrace, seed: 7))
    try game.tick(dt: 0.016, at: 0)
    let scene = game.picture(selected: .kingrace, aiming: true)
    #expect(scene.speedBoard?.countdown == game.race?.countdown && scene.speedBoard?.still == nil)
    for size in [CGSize(width: 390, height: 844), CGSize(width: 844, height: 390)] {
      func pixels(_ scene: PitchScene) -> [UInt8] {
        SceneLooksTests.pixels(SceneLooksTests.picture(size, scale: 1) {
          PitchRenderer.draw(in: $0, size: size, camera: game.board.camera, scene: scene)
        })
      }
      var dark = scene, plain = scene
      dark.speedBoard = nil
      plain.speedLane = nil
      #expect(pixels(scene) != pixels(plain))
      // on a phone held upright the board and its lights are in the picture
      if size.height > size.width { #expect(pixels(scene) != pixels(dark)) }
    }
    try game.close()
  }
}

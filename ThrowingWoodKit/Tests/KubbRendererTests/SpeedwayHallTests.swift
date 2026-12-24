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
    #expect(board.over && board.lit == 0)
    board.over = false
    board.countdown = 3000
    for (now, lit) in [(-3000, 1), (-2000, 2), (-1000, 3), (-1, 3), (0, 4), (3000, 4), (3001, 0)] {
      board.now = now
      #expect(board.lit == lit, "\(now)")
    }
  }

  /// A lane without a finish keeps the time the race ended at, and its lights stay dark.
  @Test func aRaceGivenUpKeepsItsTime() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let suite = UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try game.begin(.init(mode: .kingrace, seed: 7))
    func run(_ from: Double, _ to: Double) throws {
      for t in stride(from: from, to: to, by: 0.05) { try game.tick(dt: 0.05, at: t) }
    }
    try run(0, 11)
    let score = try #require(game.race)
    let lane = try #require(score.lane)
    #expect(score.phase == "race")
    try game.clock.resign(game: game, side: lane)
    #expect(game.race?.phase == "over")
    let first = try #require(game.picture(selected: .kingrace, aiming: false).speedBoard)
    try run(11, 14)
    let later = try #require(game.picture(selected: .kingrace, aiming: false).speedBoard)
    #expect(first.mine == nil && first.lit == 0 && first.now > 7000 && first.now < 9000)
    #expect(later == first)
    try game.close()
  }

  /// A saved race's replay never runs the race clock: the boards take the time of its throws.
  @Test func aReplaysBoardTakesItsThrowsTime() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let suite = UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try game.begin(.init(mode: .kingrace, seed: 7))
    try game.tick(dt: 0.016, at: 0)
    try game.tick(dt: 0.016, at: 5)
    let dial = try #require(game.board.dial.timing), p = 5 + dial.back / dial.descent
    for t in [5, p, p + (dial.back + dial.stop) / dial.sweep] {
      try game.down(.space, at: t)
      game.up(.space)
    }
    for t in stride(from: 7.0, to: 20, by: 0.05) { try game.tick(dt: 0.05, at: t) }
    try game.clock.resign(game: game, side: "A")
    let match = try #require(game.save(.kingrace).finishedMatch())
    let replay = try SoloReplay(match: match, appVersion: "test", catalog: .development())
    let shown = try HandGame(appVersion: "test", defaults: defaults, directory: dir, replay: replay)
    replay.setPlaying(false)
    try replay.nextThrow()  // it plays the player's throw, then holds
    for _ in 0..<200 where replay.board.playing || replay.info.i == 0 { try shown.tick(dt: 0.05, at: 0) }
    let score = try #require(shown.race), board = try #require(shown.picture(selected: .kingrace, aiming: false).speedBoard)
    #expect(score.phase == "race" && shown.clock.ms == 0)
    #expect(board.now == score.lanes["A"]?.clock && board.now > 1500, "\(board.now)")
    replay.close()
    try game.close()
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

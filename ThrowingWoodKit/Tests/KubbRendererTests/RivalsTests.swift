import CoreGraphics
import Foundation
import Testing
@testable import KubbRenderer

@MainActor @Suite(.serialized) struct RivalsTests {
  private func piece(_ id: String, _ kind: String, _ x: Double, _ y: Double, _ z: Double = 0.075) -> Piece {
    Piece(id: id, kind: kind, team: nil, x: x, y: y, z: z, qw: 1, qx: 0, qy: 0, qz: 0)
  }
  private func lane(left: Int, batons: Int, thrown: Int? = nil, known: Int = 0) throws -> RaceScore.Lane {
    let last = thrown.map { #","last":{"t":\#($0)}"# } ?? ""
    return try #require(RaceBoardTests.race(b: #""left":\#(left),"batons":\#(batons),"known":\#(known)\#(last)"#, phase: "race").lanes["B"])
  }

  /// A throw heard of in time is drawn where the race's clock has it, and told once known.
  @Test func aThrowFliesOnTheRacesClock() throws {
    let rivals = Rivals()
    var asked: [Double] = []
    rivals.ask = { _, s in
      asked.append(s)
      return .init(items: [self.piece("baton1", "baton", 0, s * 4, 1)], done: s >= 1.5, view: "A")
    }
    rivals.take("B", try lane(left: 5, batons: 0), [piece("b1", "kubb", 0, 8)], frame: "A", clock: 0, now: 0)
    #expect(rivals.pieces("B", clock: 0, now: 0)?.count == 1)
    let after = try lane(left: 4, batons: 1, thrown: 1000, known: 2200)
    rivals.take("B", after, [piece("baton1", "baton", 0, 7, 0.02)], frame: "A", clock: 1020, now: 1.02)
    let flying = try #require(rivals.pieces("B", clock: 1500, now: 1.5)?.first)
    #expect(asked.last == 0.5 && flying.y == 2 && flying.z == 1)
    #expect(rivals.told("B", clock: 1500)?.left == 5 && rivals.told("B", clock: 2200)?.left == 4)
    // over: it lies where the race has it, and nothing more is asked
    _ = rivals.pieces("B", clock: 2500, now: 2.5)
    let calls = asked.count
    #expect(rivals.pieces("B", clock: 3500, now: 3.5)?.first?.y == 7 && asked.count == calls)
  }

  /// One heard of late starts at its release and catches up; one far too late never flies.
  @Test func aLateThrowCatchesUp() throws {
    let rivals = Rivals()
    var asked: [Double] = []
    rivals.ask = { _, s in asked.append(s); return .init(items: [], done: false, view: "A") }
    rivals.take("B", try lane(left: 5, batons: 0), [], frame: "A", clock: 0, now: 0)
    let one = try lane(left: 5, batons: 1, thrown: 1000, known: 2200)
    rivals.take("B", one, [], frame: "A", clock: 1500, now: 1.5)
    for ms in [1500, 1700, 2600] { _ = rivals.pieces("B", clock: ms, now: Double(ms) / 1000) }
    #expect(asked[0] == 0 && abs(asked[1] - 0.32) < 1e-9 && abs(asked[2] - 1.6) < 1e-9)
    #expect(rivals.unseen("B", clock: 2200) > 0)
    asked = []
    let two = try lane(left: 5, batons: 2, thrown: 5000, known: 6000)
    rivals.take("B", two, [], frame: "A", clock: 7500, now: 7.5)
    _ = rivals.pieces("B", clock: 7500, now: 7.5)
    #expect(asked.isEmpty && rivals.unseen("B", clock: 5500) == 0)
  }

  @Test func reduceMotionShowsOnlyWhereItLies() throws {
    let rivals = Rivals()
    rivals.reduced = true
    rivals.ask = { _, _ in Issue.record("asked"); return nil }
    rivals.take("B", try lane(left: 5, batons: 0), [piece("b1", "kubb", 0, 8)], frame: "A", clock: 0, now: 0)
    rivals.take("B", try lane(left: 4, batons: 1, thrown: 1000, known: 2200), [], frame: "A", clock: 1010, now: 1)
    #expect(rivals.pieces("B", clock: 2000, now: 2)?.count == 1)
    #expect(rivals.pieces("B", clock: 2200, now: 2.2)?.isEmpty == true)
  }

  /// Every baton a lane has thrown has the one id: each is eased from the one it lies by.
  @Test func batonsAreToldByWhereTheyLie() {
    let was = [piece("baton1", "baton", 0, 5), piece("baton1", "baton", 2, 7)]
    let half = Rivals.eased(was, [piece("baton1", "baton", 2.2, 7), piece("baton1", "baton", -2, 1)], 0.5)
    #expect(abs(half[0].x - 2.1) < 1e-9 && half[1].x == -2)
  }

  /// The bundled engine gives the rival's baton in the air, and the picture shows it.
  @Test func theBotsBatonFliesBesideYours() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let suite = UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try game.begin(.init(mode: .kingrace, seed: 7))
    var high = 0.0, ys: [Double] = [], flying: PitchScene?, spoiled = false
    for t in stride(from: 0.0, to: 24, by: 1.0 / 60) {
      try game.tick(dt: 1.0 / 60, at: t)
      guard let up = game.clock.beside[1]?.filter({ $0.kind == "baton" }).max(by: { $0.z < $1.z }), up.z > 0.5 else { continue }
      if up.z > high { (high, flying) = (up.z, game.picture(selected: .kingrace, aiming: true)) }
      ys.append(up.y)
      let race = try #require(game.race), lane = try #require(race.lanes["B"])
      if lane.known > game.clock.ms, game.clock.told(race).lanes["B"]?.batons == lane.batons { spoiled = true }
    }
    #expect(high > 1 && !spoiled, "\(high)")
    #expect(ys.count > 30 && ys.max()! - ys.min()! > 4)
    let scene = try #require(flying), size = CGSize(width: 844, height: 390)
    #expect(scene.sidePitches?[1]?.count ?? 0 >= 12)
    func draw(_ scene: PitchScene) -> CGContext {
      SceneLooksTests.picture(size, scale: 2) { PitchRenderer.draw(in: $0, size: size, camera: game.board.camera, scene: scene) }
    }
    var bare = scene
    bare.sidePitches = nil
    #expect(SceneLooksTests.pixels(draw(scene)) != SceneLooksTests.pixels(draw(bare)))
    try game.close()
  }

  /// A TV watching a race has every player's pitch on its wall, and none beside another. A
  /// player's own screen never does.
  @Test func aWallHoldsEveryLane() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let suite = UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir), tv = RaceClock(defaults: defaults)
    try game.begin(.init(mode: .kingrace, seed: 7))
    for n in 0..<720 { try game.tick(dt: 1.0 / 60, at: Double(n) / 60) }
    var race = try #require(game.race)
    #expect(game.clock.wall.isEmpty && !game.clock.beside.isEmpty)
    race.lane = nil
    tv.everyLane = true
    tv.look(game.board, race: race, now: 12)
    #expect(race.lanes.count > 1 && Set(tv.wall.keys) == Set(race.lanes.keys))
    #expect(tv.wall.values.allSatisfy { $0.contains { $0.kind == "king" } })
    #expect(tv.beside.isEmpty && tv.watched == nil)
    try game.close()
  }
}

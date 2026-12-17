import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch
import Testing
import simd

@testable import KubbRenderer

/// The king out of the line (engine 1.13.0, kubb-engine docs/SESSION.md "The king out of
/// the line"; the iPhone QA of 2026-12-02 found a new player who only swung with the aim
/// offered losing on "KING TOO EARLY"): the engine offers a person aims that keep the king
/// out of a baton's line to a field kubb, and says `aim.kingInLine` while the line as aimed
/// meets the king. The app shows "The king is in the way" from it (`kingWarning`) for this
/// device's own throw, and draws the stance, camera and minimap from the engine's aim.
///
/// The checkpoints in Fixtures/king are made by `node tools/king-fixtures.mjs <web
/// checkout>` on the vendored engine: Team A, the computer, fells a kubb with a made-up
/// result, Team B, the person, throws it in to a named place, and the match is kept at B's
/// first baton.
@MainActor struct KingLineTests {
  private func fixture(_ name: String) throws -> String {
    let file = try #require(
      Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/king"))
    return try String(contentsOf: file, encoding: .utf8)
  }

  /// A kept position at the person's first baton, its hand-off card away.
  private func restored(_ name: String) throws -> PitchSession {
    let app = try PitchSession(appVersion: "test")
    try app.restore(fixture(name), save: nil)
    app.dismissHandoff()
    try #require(app.need?.kind == "throw" && app.need?.cpu == false && app.need?.setup?.projectile == "baton")
    try #require(app.canAim)
    return app
  }

  private func king(_ app: PitchSession) throws -> Piece {
    try #require(app.scene.items.first { $0.kind == "king" })
  }

  /// How near the line from the stance to the circle passes the king's centre (plan view).
  private func gap(_ app: PitchSession) throws -> Double {
    let t = try #require(app.scene.thrower), m = try #require(app.scene.marker), k = try king(app)
    let d = SIMD2(m.x - t.x, m.y - t.y), w = SIMD2(k.x - t.x, k.y - t.y)
    let f = max(0, min(1, simd_dot(w, d) / simd_dot(d, d)))
    return simd_length(SIMD2(t.x, t.y) + f * d - SIMD2(k.x, k.y))
  }

  /// The king's reach (kubb-engine throw.kingReach: its half width, a baton's half length,
  /// the 5 cm margin).
  private let reach = 0.245

  @Test func theEnginesFieldsDecode() throws {
    let need = try JSONDecoder().decode(
      MatchNeed.self,
      from: Data(#"{"kind":"throw","setup":{"n":1,"of":6,"projectile":"baton","label":"","kingInLine":true}}"#.utf8))
    #expect(need.setup?.kingInLine == true)
    let plain = try JSONDecoder().decode(
      MatchNeed.self, from: Data(#"{"kind":"throw","setup":{"n":1,"of":6,"projectile":"baton","label":""}}"#.utf8))
    #expect(plain.setup?.kingInLine == nil)
    let aim = try JSONDecoder().decode(Aim.self, from: Data(#"{"kingInLine":true}"#.utf8))
    #expect(aim.kingInLine == true)
    #expect(try JSONDecoder().decode(Aim.self, from: Data("{}".utf8)).kingInLine == nil)
    #expect(KingWords.inTheWay == "The king is in the way")
  }

  /// No line to the only field kubb clears the king (just past it): the engine says so in
  /// the need and the aim, and the words show from the start of the throw.
  @Test func noClearLineShowsTheWordsFromTheStart() throws {
    let app = try restored("behind")
    #expect(app.need?.setup?.kingInLine == true)
    #expect(app.kingInLine)
    #expect(app.kingWarning)
    #expect(try gap(app) < reach)
  }

  /// A field kubb straight behind the king: the engine's offer stands off the kubb's axis
  /// along the line, a stance not set, and the board's stance ring, STAND's point, the
  /// minimap's line and the camera all follow the engine's stance, not straight behind.
  @Test func theStanceOfferedOffTheAxisIsTheOneDrawn() throws {
    let app = try restored("aside")
    #expect(app.need?.setup?.kingInLine == nil)
    #expect(!app.kingWarning)
    let t = try #require(app.scene.thrower), m = try #require(app.scene.marker)
    #expect(abs(m.x) < 0.05, "the circle on the kubb behind the king: \(m.x)")
    #expect(abs(t.x) > 0.5, "the stance moved along the line: \(t.x)")
    #expect(try gap(app) >= reach - 1e-6)
    // STAND reads the same spot, and the minimap draws its line from it (PitchMap: the
    // scene's thrower to its marker)
    #expect(app.standPoint.x == t.x && app.standPoint.y == t.y)
    // the camera stands behind the stance, looking down the line to the circle: its eye
    // lies on the line through them, behind the stance
    let c = app.camera
    let line = SIMD2(m.x - t.x, m.y - t.y)
    let eye = SIMD2(c.px - t.x, c.py - t.y)
    let across = abs(line.x * eye.y - line.y * eye.x) / simd_length(line)
    #expect(across < 0.2, "the eye beside the line by \(across) m")
    #expect(simd_dot(eye, line) < 0, "the eye behind the stance")
  }

  /// The aim offered is clear; a stance walked to the far right puts the king in the line
  /// (the words show), and walked back clears it (they go), at once with each move.
  @Test func walkingOntoTheKingsLineShowsTheWordsAndOffClearsThem() throws {
    let app = try restored("clear")
    #expect(!app.kingWarning)
    let x0 = try #require(app.scene.thrower).x
    try app.standStep(dx: 2.5 - x0, dy: 0)
    #expect(try gap(app) < reach)
    #expect(app.kingInLine && app.kingWarning)
    try app.standStep(dx: -1.5, dy: 0)
    #expect(try gap(app) >= reach)
    #expect(!app.kingInLine && !app.kingWarning)
    // back on, then the circle moved off the field kubb to empty ground: no field kubb, no words
    try app.standStep(dx: 1.5, dy: 0)
    #expect(app.kingWarning)
    try app.replan("setTarget", #"{"x":0.3,"y":6.5,"snap":false}"#)
    #expect(!app.kingInLine && !app.kingWarning)
  }

  /// The words are for this device's own throw: not while it does not take input (online,
  /// another player's throw), nor while a throw is in flight.
  @Test func onlyThisDevicesOwnThrowShowsTheWords() throws {
    let app = try restored("behind")
    #expect(app.kingWarning)
    app.acceptsInput = false
    #expect(app.kingInLine && !app.kingWarning)
    app.acceptsInput = true
    #expect(app.kingWarning)
  }

  // MARK: The new player who only swings

  private func armPoints(_ d: DialState) throws -> [CGPoint] {
    let dt = 1.0 / 60
    let back = try #require(d.powerLo.flatMap { lo in d.powerHi.map { (lo + $0) / 2 } })
    let stop = try #require(d.releaseLo.flatMap { lo in d.releaseHi.map { (lo + $0) / 2 } })
    var a = -5.0
    var angles = [0.0, a]
    while a > -back {
      a = max(-back, a - 400 * dt)
      angles.append(a)
    }
    while a < stop {
      a = min(stop, a + 2400 * dt)
      angles.append(a)
    }
    return angles.map { a in CGPoint(x: sin(a * .pi / 180), y: cos(a * .pi / 180)) }
  }

  /// The person's throw on the dial, the middle of the power band and of the release band,
  /// with the aim the engine offers (the kingtrap's new player).
  private func swing(_ app: PitchSession) throws {
    for p in try armPoints(app.dial) {
      app.sample(p)
      try app.tick(1.0 / 60)
    }
    app.sample(nil)
    try app.tick(1.0 / 60)
  }

  private func kingStands(_ app: PitchSession) throws -> Bool {
    let k = try king(app)
    return (k.rotation.act(SIMD3(0, 0, 1))).z > 0.9
  }

  /// A person against the club computer who only swings with the aim offered, on Park and
  /// on the Court, through their first two turns: every baton at a field kubb is offered a
  /// line clear of the king, the person's kubbs thrown in start to one side of the middle,
  /// and the king never falls to the person's wood before its time: only to the king shot,
  /// once every base kubb is down, which wins (on Park both seeds clear the far side on
  /// the second turn and the sixth baton takes the king).
  @Test(arguments: [("day", 7), ("day", 11), ("court", 7), ("court", 11)])
  func justSwingingWithTheDefaultsNeverFellsTheKing(scene: String, seed: Int) throws {
    let app = try PitchSession(appVersion: "test")
    // the kubbs the person's side raises are raised by the engine's advice (Raising: Automatic)
    var chosen = app.options.choosing(scene: scene, app.options.withoutTogo)
    chosen["raising"] = "auto"
    try app.startSolo(name: "Mighty Maple", selections: chosen, save: nil, seed: seed)
    try #require(app.need?.kind == "throw" && app.need?.side == "A")
    var personTurns = Set<Int>()
    var fieldBatons = 0, kubbsIn = 0, lastTurnSeen = 0
    var thrownAt: Int?, kingShot = false, wonByTheKing = false
    for _ in 0..<40_000 {
      app.dismissHandoff()
      if app.raiseShowing { try app.skipRaise(); continue }
      if app.playing {
        try app.finishFlight()
        try app.skipPlayback()
        if thrownAt != nil {
          // the person's wood has come to rest: the king still stands, unless it was the king
          // shot (every base kubb down) and the person has won with it
          if try !kingStands(app) {
            #expect(kingShot, "\(scene) seed \(seed): the king fell to the person's throw on turn \(thrownAt!)")
            #expect(app.need?.winner?.winner == "A", "\(scene) seed \(seed): the king's fall lost the match")
            wonByTheKing = kingShot
          }
          thrownAt = nil
        }
        continue
      }
      guard let n = app.need else { break }
      if n.kind == "over" || n.winner != nil {
        #expect(n.short != "KING TOO EARLY: GAME OVER", "\(scene) seed \(seed)")
        break
      }
      if n.kind == "throw", n.cpu == false, n.side == "A", app.canAim {
        let turn = n.turn ?? 0
        if personTurns.count == 2, !personTurns.contains(turn) { break }  // two turns played
        personTurns.insert(turn)
        if turn != lastTurnSeen, n.setup?.projectile == "kubb", app.railAt != nil {
          // the turn's first kubb thrown in starts to one side of the middle
          let m = try #require(app.scene.marker)
          #expect(abs(abs(m.x) - 0.495) < 1e-6, "\(scene) seed \(seed): the circle starts at \(m.x)")
          kubbsIn += 1
          lastTurnSeen = turn
        }
        if n.setup?.projectile == "baton", app.scene.marker?.kind == "field" {
          fieldBatons += 1
          // offered clear of the king, unless no field kubb could be
          if n.setup?.kingInLine != true {
            #expect(!app.kingWarning, "\(scene) seed \(seed): turn \(turn) offered a line through the king")
          }
        }
        thrownAt = turn
        kingShot = n.setup?.kingShot == true
        try swing(app)
      } else {
        try app.tick(0.05)
      }
    }
    #expect(personTurns.count == 2 || wonByTheKing, "\(scene) seed \(seed): the person's turns \(personTurns.sorted())")
    // the second turn has kubbs to throw in and field kubbs to aim at (else this proves little)
    #expect(kubbsIn >= 1 && fieldBatons >= 1, "\(scene) seed \(seed): \(kubbsIn) inkasts, \(fieldBatons) field batons")
  }
}

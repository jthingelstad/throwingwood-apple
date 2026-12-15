import Foundation
import KubbEngine
import Testing
import simd

@testable import KubbRenderer

/// The visionOS app's plain-simd layer (SpatialPlay.swift): a hand's pull as the timed
/// throw's, the press throw, the life-size pitch's anchor, and what a
/// session gives the spatial frame, played through the real engine.
@MainActor struct SpatialPlayTests {
  @Test func pinchTargetPrecedence() {
    typealias Target = SpatialPinchTarget
    #expect(Target.resolve(releasing: true, wood: true, piece: "king", ground: true) == .release)
    #expect(Target.resolve(releasing: false, wood: true, piece: "king", ground: true) == .wood)
    #expect(Target.resolve(releasing: false, wood: false, piece: "king", ground: true) == .piece("king"))
    #expect(Target.resolve(releasing: false, wood: false, piece: nil, ground: true) == .ground)
    #expect(Target.resolve(releasing: false, wood: false, piece: nil, ground: false) == .other)
  }

  // MARK: - SpatialPull

  /// A hand pulled straight back `metres` along the throw, rising `rise` as it goes.
  static func pulled(_ pull: SpatialPull, _ metres: Float, rise: Float = 0) -> TimedThrow {
    var s = pull.stroke(at: 0)
    for i in 1...30 { pull.track(&s, [0, rise * Float(i) / 30, metres * Float(i) / 30]) }
    return s
  }

  /// The hand's stroke swings at the device's throw, as the board's THROW does: Easy slower.
  @Test func theHandsStrokeSwingsAtTheDevicesThrow() {
    #expect(SpatialPull.life.stroke(at: 0).sweep == TimedThrow.sweep(for: nil))
    #expect(SpatialPull.life.stroke(at: 0, level: "easy").sweep == 240)
    #expect(SpatialPull.life.stroke(at: 0, level: "easy").descent == TimedThrow.descent(for: "easy"))
    #expect(SpatialPull.table.stroke(at: 0, level: "hard").sweep == 400)
  }

  @Test func aComfortablePullWindsTheArmRightBack() {
    let t = TimedThrow.tune
    // 0.30 m back is the whole backswing, and the arm follows the hand in proportion
    #expect(abs(Self.pulled(.life, 0.30).back - t.maxBack) < 1e-9)
    #expect(abs(Self.pulled(.life, 0.15).back - t.maxBack / 2) < 1e-3)
    #expect(Self.pulled(.life, 0.6).back == t.maxBack)
    // pushed forward is no pull; a hand that rises or drops as it pulls back pulls the same
    #expect(Self.pulled(.life, -0.2).back == 0)
    #expect(Self.pulled(.life, 0.2, rise: 0.12).back == Self.pulled(.life, 0.2).back)
    #expect(Self.pulled(.life, 0.2, rise: -0.12).back == Self.pulled(.life, 0.2).back)
    // easing back follows the hand
    var s = Self.pulled(.life, 0.3)
    SpatialPull.life.track(&s, [0, 0, 0.1])
    #expect(abs(s.back - t.maxBack / 3) < 1e-3)
    // the inverse, for a planned pull
    for back in [20.0, 87.5, 140] {
      let m = Float(SpatialPull.life.distance(forBack: back))
      #expect(abs(Self.pulled(.life, m).back - back) < 1e-4)
    }
  }

  @Test func aDragCountsBackOrDownAndTheTablePullIsShorter() {
    let t = TimedThrow.tune
    var down = SpatialPull.table.stroke(at: 0), back = SpatialPull.table.stroke(at: 0)
    SpatialPull.table.track(&down, [0, -0.06, 0])
    SpatialPull.table.track(&back, [0, 0, 0.06])
    #expect(down.back == back.back && down.back > 0)
    #expect(abs(Self.pulled(.table, Float(SpatialPull.tablePull)).back - t.maxBack) < 1e-9)
    #expect(abs(Self.pulled(.lifeDrag, Float(SpatialPull.dragPull)).back - t.maxBack) < 1e-9)
    // a tracked hand counts only the travel back: the same drag down is no pull there
    var hand = SpatialPull.life.stroke(at: 0)
    SpatialPull.life.track(&hand, [0, -0.06, 0])
    #expect(hand.back == 0)
  }

  @Test func theSwingAndTheReleaseAreTheTimedThrows() {
    let t = TimedThrow.tune
    var s = Self.pulled(.life, 0.20)
    let back = s.back
    // opening the fingers starts the swing at the hand's own time; a pinch 0.5 s later is
    // the arm the sweep has reached, and a short pull is let down
    let swung = s.start(at: 3)
    #expect(swung)
    #expect(s.release(at: 3.5) == .thrown(back: back, stop: -back + t.sweep * 0.5))
    var short = Self.pulled(.life, Float(SpatialPull.life.distance(forBack: t.minBack - 1)))
    let letDown = short.start(at: 3)
    #expect(!letDown)
    #expect(short.release(at: 4) == .pull)
  }

  // MARK: - PitchAnchor

  /// Only the Tournament's grass is mown in stripes, three 1 m bands along the pitch as the
  /// phone draws them; Park and every other scene are plain (QA 2026-12-02: Park had
  /// crosswise stripes).
  @Test func onlyTheTournamentIsMownInStripes() {
    let across = stride(from: -2.45, through: 2.45, by: 0.1).map { $0 }
    for look in ["day", "beach", "night", "court", "snow", "bw", "neon", "mars"] {
      let surface = SceneID.entry(look).surface
      #expect(!across.contains { SpatialPalette.mown(look: look, surface: surface, x: $0) }, "\(look)")
    }
    let mown = across.filter { SpatialPalette.mown(look: "tournament", surface: .grass, x: $0) }
    #expect(mown.count == 30)
    #expect(SpatialPalette.mown(look: "tournament", surface: .grass, x: -2.45))
    #expect(!SpatialPalette.mown(look: "tournament", surface: .grass, x: -1.45))
    #expect(SpatialPalette.mown(look: "tournament", surface: .grass, x: 0))
    #expect(SpatialPalette.mown(look: "tournament", surface: .grass, x: 2.45))
    #expect(!SpatialPalette.mown(look: "tournament", surface: .sand, x: 0))
  }

  /// The headset's set names are the engine's own words (QA 2026-12-02: Inspect a set said
  /// "Usa set" and "Nasa set").
  @Test func setNamesAreTheEnginesWords() throws {
    let engine = try Engine(appVersion: "test")
    struct Catalogue: Decodable { struct Set: Decodable { let id, name: String }; let sets: [Set] }
    let sets = try JSONDecoder().decode(Catalogue.self, from: Data(engine.call("scenes").utf8)).sets
    #expect(!sets.isEmpty)
    for s in sets { #expect(SpatialPalette.setName(s.id) == s.name, "\(s.id)") }
  }

  @Test func theYawTurnsThePitchToTheWayAPersonFaces() {
    #expect(PitchAnchor.yaw(facing: [0, 0, -1]) == 0)
    #expect(abs(PitchAnchor.yaw(facing: [-1, 0, 0]) - .pi / 2) < 1e-6)
    #expect(abs(PitchAnchor.yaw(facing: [1, 0, 0]) + .pi / 2) < 1e-6)
    // looking straight down (or nearly) keeps -z
    #expect(PitchAnchor.yaw(facing: [0, -1, 0]) == 0)
    #expect(PitchAnchor.yaw(facing: [0.01, -1, 0.02]) == 0)
    // the pitch's -z, turned by the yaw, is the way the head looks (flattened)
    for facing: SIMD3<Float> in [[0.3, -0.4, -0.8], [-0.9, 0.1, 0.2], [0.5, -0.7, 0.5]] {
      let anchor = PitchAnchor(yaw: PitchAnchor.yaw(facing: facing), translation: .zero)
      let throwing = anchor.rotation.act([0, 0, -1])
      let flat = simd_normalize(SIMD3<Float>(facing.x, 0, facing.z))
      #expect(simd_distance(throwing, flat) < 1e-5)
    }
  }

  @Test func placingPutsTheSpotBehindTheStanceAtTheFeet() {
    let stance = SIMD3<Float>(0.4, 0.03, 4.0)
    let feet = SIMD3<Float>(1.2, 0, -0.7)
    for yaw: Float in [-.pi, -1.1, 0, 0.3, .pi / 2, 2.5] {
      for behind: Float in [0, 0.15, 0.4] {
        let anchor = PitchAnchor.placing(stance, at: feet, yaw: yaw, behind: behind)
        #expect(anchor.yaw == yaw)
        #expect(anchor.translation.y == 0)
        let spot = anchor.room(stance + [0, 0, behind])
        #expect(abs(spot.x - feet.x) < 1e-5 && abs(spot.z - feet.z) < 1e-5)
        #expect(abs(spot.y - stance.y) < 1e-6)
        for p: SIMD3<Float> in [[0, 0, 0], [-2, 0.1, -4], [1.5, 0.3, 3.2]] {
          #expect(simd_distance(anchor.pitch(anchor.room(p)), p) < 1e-5)
        }
      }
      let anchor = PitchAnchor.placing(stance, at: feet, yaw: yaw)
      #expect(!anchor.needsMoving(stance: stance, feet: feet))
      #expect(anchor.needsMoving(stance: stance, feet: feet + [2, 0, 0]))
      #expect(anchor.needsMoving(stance: stance, feet: feet + [0, 0, -2]))
      // a step within the tolerance is not a move
      #expect(!anchor.needsMoving(stance: stance, feet: feet + [0.3, 0, 0]))
    }
  }

  // MARK: - Through the engine

  struct Thrown {
    let result: ThrowResult
    /// Every piece where the throw's recording leaves it (the engine's own poses).
    let final: [SpatialPiece]
    /// The thrown piece's path, and where it came to rest; the marker before the throw.
    let path: [SIMD3<Float>]
    let rest: SIMD3<Float>?
    let marker: SIMD3<Float>
  }

  /// One throw from the aim, `apply` sending it on a fresh meter contact, then the session
  /// ticked until the throw has played out and the next aim is ready.
  static func throwOnce(_ s: PitchSession, _ apply: (UInt64) throws -> Bool) throws -> Thrown {
    #expect(s.canAim)
    let marker = try #require(s.spatialMarker)
    let id = try #require(s.beginMeterInput())
    #expect(try apply(id))
    var track: SpatialTrack?
    var result: ThrowResult?
    for _ in 0..<6000 {
      try s.tick(1.0 / 60)
      if track == nil, s.hasPlayback { track = s.spatialTrack() }
      if let r = s.result { result = r }
      if result != nil, !s.playing, s.canAim { break }
    }
    #expect(!s.playing && s.canAim)
    let shown = try #require(result)
    let t = try #require(track)
    let final = t.pieces(at: t.duration)
    let rest = t.projectileIds.first.flatMap { id in final.first { $0.id == id }?.position }
    return Thrown(result: shown, final: final, path: t.path(), rest: rest, marker: marker)
  }

  @Test func aPracticeAimsInTheSpatialFrame() throws {
    let s = try PitchSession(appVersion: "test")
    try s.practice(scene: "day")
    #expect(s.canAim)
    let stance = try #require(s.spatialStanceSpot)
    let marker = try #require(s.spatialMarker)
    // Team A throws from its baseline (z = +4) toward -z
    #expect(abs(stance.z - 4) < 0.5)
    #expect(marker.z < 0)
    let pieces = s.spatialPieces
    #expect(pieces.contains { $0.kind == "kubb" })
    #expect(pieces.filter { $0.kind == "king" }.count == 1)
    for p in pieces { #expect(p.position.y >= 0, "\(p.id) at \(p.position)") }

    // a look and a pinch at a far-baseline kubb away from the marker moves the aim to it
    let far = pieces.filter { $0.kind == "kubb" && $0.position.z < -3 }
    let kubb = try #require(far.max { abs($0.position.x - marker.x) < abs($1.position.x - marker.x) })
    #expect(abs(kubb.position.x - marker.x) > 0.3)
    try s.aimSpatially(kubb.position)
    let moved = try #require(s.spatialMarker)
    let gap = simd_distance(SIMD2(moved.x, moved.z), SIMD2(kubb.position.x, kubb.position.z))
    #expect(gap < 0.2, "marker \(moved) for kubb \(kubb.position)")
  }

  /// The press throw (the board's THROW, VoiceOver's and Switch Control's way in, the
  /// web's timed backswing): THROW, POWER at the plan's backswing, RELEASE on the middle of
  /// the solid mark. It is the planned throw, and it lands at the target.
  @Test func pressesOnThePlanThrowOnTarget() throws {
    let s = try PitchSession(appVersion: "test")
    try s.practice(scene: "day")
    let planned = try #require(s.dial.plannedTimed)
    var stroke = TimedThrow(descentAt: 0)
    let wound = TimedThrow.descentAt(back: planned.back)
    #expect(stroke.powerTap(at: wound) == .swing(back: planned.back))
    let release = stroke.release(at: wound + (stroke.back + planned.stop) / stroke.sweep)
    guard case .thrown(let back, let stop) = release else {
      Issue.record("no throw: \(release)")
      return
    }
    let thrown = try Self.throwOnce(s) { try s.applyTimedThrow(back: back, stop: stop, contact: $0) }
    let rest = try #require(thrown.rest)
    let miss = simd_distance(SIMD2(rest.x, rest.z), SIMD2(thrown.marker.x, thrown.marker.z))
    let words = thrown.result.words.map(\.text)
    #expect(!words.contains("SLOW"), "\(words)")
    #expect(miss < 0.6, "\(words) \(miss) m")
  }

  /// What Vision Pro says when its swing cannot see the hands (QA visionos 9, M4): nothing
  /// while asking or tracking; otherwise a coach line and board lines that name hand
  /// tracking and the board's THROW, Settings where allowing it helps, and the pinch, pull
  /// and push only where no hand tracking runs (it is the fallback then).
  @Test func theSwingSaysWhenItCannotSeeTheHands() throws {
    for state in [HandAccess.asking, .tracking] {
      #expect(!state.swingOff && state.coachLine == nil && state.boardLines == nil)
    }
    for state in [HandAccess.denied, .unsupported, .failed, .lost, .unseen] {
      #expect(state.swingOff)
      let coach = try #require(state.coachLine)
      let board = try #require(state.boardLines).joined(separator: " ")
      #expect(coach.contains("THROW on the board"), "\(state)")
      #expect(board.contains("hand tracking") && board.contains("THROW on the board works without hand tracking"), "\(state)")
      #expect(board.contains(HandAccess.pressHow), "\(state)")
      #expect(board.contains("Settings, Apps, Throwing Wood") == (state == .denied), "\(state)")
      #expect(coach.contains("Settings, Apps, Throwing Wood") == (state == .denied), "\(state)")
      #expect(board.contains("pull it back, let go and pinch on the solid mark") == (state != .unseen), "\(state)")
      #expect(!coach.lowercased().contains("swing underhand"))
    }
  }

  /// The headset's whole throw through the engine: the hand pulled to the middle of the
  /// power band, the fingers opened, a pinch on the middle of the solid mark. It is the
  /// planned throw, and it lands at the target.
  @Test func aHandPulledToThePlannedBandAndReleasedOnTheMarkIsOnTarget() throws {
    let s = try PitchSession(appVersion: "test")
    try s.practice(scene: "day")
    let planned = try #require(s.dial.plannedTimed)
    var stroke = Self.pulled(.life, Float(SpatialPull.life.distance(forBack: planned.back)))
    #expect(abs(stroke.back - planned.back) < 1e-3)
    // the faint arc by the wood while it is pulled
    #expect(!s.spatialGuide(back: stroke.back).isEmpty)
    let started = stroke.start(at: 10)
    #expect(started)
    let release = stroke.release(at: 10 + (stroke.back + planned.stop) / TimedThrow.tune.sweep)
    guard case .thrown(let back, let stop) = release else {
      Issue.record("no throw: \(release)")
      return
    }
    #expect(abs(stop - planned.stop) < 1e-6)
    let thrown = try Self.throwOnce(s) { try s.applyTimedThrow(back: back, stop: stop, contact: $0) }
    let rest = try #require(thrown.rest)
    let miss = simd_distance(SIMD2(rest.x, rest.z), SIMD2(thrown.marker.x, thrown.marker.z))
    let words = thrown.result.words.map(\.text)
    print("SpatialPlayTests timed: back \(back) stop \(stop), words \(words), \(miss) m from the marker")
    #expect(miss < 0.6, "\(words) \(miss) m")
  }

  @Test func theSameTimedThrowFromAFreshPracticeIsTheSameThrow() throws {
    // practice has no seed of its own (the engine's ground seed is 0 for a practice), so a
    // fresh practice in the same scene is the same start, and the same timed throw the same
    // throw. A practice has no snapshot, so no hash ("only a match has a snapshot"): the
    // throws are compared pose for pose, the engine's own numbers.
    var starts: [[SpatialPiece]] = []
    var played: [Thrown] = []
    for _ in 0..<2 {
      let s = try PitchSession(appVersion: "test")
      try s.practice(scene: "day")
      starts.append(s.spatialPieces)
      let planned = try #require(s.dial.plannedTimed)
      played.append(try Self.throwOnce(s) { try s.applyTimedThrow(back: planned.back, stop: planned.stop, contact: $0) })
    }
    #expect(starts[0] == starts[1])
    #expect(played[0].result == played[1].result)
    #expect(played[0].final.map(\.engine) == played[1].final.map(\.engine))
    #expect(played[0].path == played[1].path)
    #expect(played[0].final.map(\.engine) != starts[0].map(\.engine))
  }
}

import CoreGraphics
import Foundation
import Testing

@testable import KubbRenderer

/// A press on the target's ring is always the aim, and the upright throw zone narrows to
/// the meter's half while the ring is in it (the owner, 2026-11-27, from an 11-inch iPad:
/// "On iPad I'm trying to move the drill target and when I tap it is activating the throw
/// instead. I can't find a tap target to move the drill location."). TargetRing.swift,
/// MeterLayout.start; docs/RENDER.md "The meter".
@MainActor struct TargetRingTests {
  /// Screens held upright: the 11-inch iPad Pro the report came from (834 x 1194), the
  /// review iPads upright (WideLayoutTests.iPads turned) and the 16e.
  static let upright: [(name: String, size: CGSize, safe: ScreenInsets)] = [
    ("iPad Pro 11-inch upright", CGSize(width: 834, height: 1194), ScreenInsets(top: 24, bottom: 20)),
    ("iPad mini (A17 Pro) upright", CGSize(width: 744, height: 1133), ScreenInsets(top: 32, bottom: 20)),
    ("iPad Pro 13-inch (M5) upright", CGSize(width: 1032, height: 1376), ScreenInsets(top: 32, bottom: 20)),
    ("iPhone 16e", CGSize(width: 390, height: 844), ScreenInsets(top: 47, bottom: 34)),
  ]

  private func session(_ fixture: String) throws -> PitchSession {
    let file = try #require(Bundle.module.url(forResource: fixture, withExtension: "json", subdirectory: "Fixtures/solo"))
    let app = try PitchSession(appVersion: "test")
    try app.restore(String(contentsOf: file, encoding: .utf8), save: nil)
    app.dismissHandoff()
    return app
  }

  private func linear(_ size: CGSize, _ s: ScreenInsets, _ side: MeterSide) throws -> MeterLayout {
    let m = MeterLayout.make(
      kind: .linear, side: side, bounds: CGRect(origin: .zero, size: size), safeTop: s.top, safeBottom: s.bottom,
      safeLeft: s.left, safeRight: s.right)
    _ = try #require(m.linear)
    return m
  }

  /// The touch target is the drawn ring and 10 pt round it, never under 44 pt across.
  @Test func theRingsTouchTargetIsItsShapeAndAMargin() {
    // a ring drawn 120 x 40 (an ellipse, as a ground circle seen from the thrower)
    let c = CGPoint(x: 200, y: 600)
    let outline = (0..<48).map { i -> CGPoint in
      let a = Double(i) / 48 * 2 * .pi
      return CGPoint(x: c.x + 60 * cos(a), y: c.y + 20 * sin(a))
    }
    let ring = TargetRing(center: c, outline: outline)
    #expect(ring.contains(c) && ring.contains(CGPoint(x: c.x + 55, y: c.y)))
    #expect(ring.contains(CGPoint(x: c.x + 69, y: c.y)) && !ring.contains(CGPoint(x: c.x + 71, y: c.y)))
    // the ring is 40 tall: the least, 44, holds at its centre, and the margin beyond
    #expect(ring.contains(CGPoint(x: c.x, y: c.y + 29)) && !ring.contains(CGPoint(x: c.x, y: c.y + 31)))
    // a ring drawn tiny is still 44 across
    let tiny = TargetRing(center: c, outline: (0..<8).map { CGPoint(x: c.x + 3 * cos(Double($0)), y: c.y + 1 * sin(Double($0))) })
    #expect(tiny.contains(CGPoint(x: c.x + 21.9, y: c.y)) && tiny.contains(CGPoint(x: c.x, y: c.y - 21.9)))
    #expect(!tiny.contains(CGPoint(x: c.x + 23, y: c.y)) && !tiny.contains(CGPoint(x: c.x, y: c.y + 23)))
  }

  /// The reported state: a kubb at the advantage line, its ring low on the screen and in
  /// the upright throw zone (0.72 of the 11-inch's height). A press on the ring is the
  /// aim, upright, for both sides; the knob still wins; a press on the other half in the
  /// zone aims, and only the meter's half strokes.
  @Test func aPressOnTheRingInTheZoneAims() throws {
    let app = try session("advantage")
    for p in Self.upright {
      let ring = try #require(app.targetRing(in: p.size), "\(p.name)")
      #expect(ring.center.y >= p.size.height * MeterLayout.zoneFrom, "\(p.name): ring at \(ring.center.y / p.size.height)")
      for side in MeterSide.allCases {
        let meter = try linear(p.size, p.safe, side)
        let m = try #require(meter.linear)
        let what = "\(p.name) \(side)"
        func start(_ q: CGPoint) -> MeterLayout.Start {
          meter.start(q, in: p.size, ring: ring, stance: nil, aimable: app.tapCouldAim(q, size: p.size))
        }
        #expect(meter.zoneNarrows(ring: ring, in: p.size), "\(what)")
        // the ring: its centre, its rim and 8 pt outside its rim at either end
        let b = ring.bounds
        for q in [ring.center, CGPoint(x: b.minX + 1, y: ring.center.y), CGPoint(x: b.maxX - 1, y: ring.center.y),
          CGPoint(x: b.minX - 8, y: ring.center.y), CGPoint(x: b.maxX + 8, y: ring.center.y),
          CGPoint(x: ring.center.x, y: b.maxY + 8)]
        {
          #expect(start(q) == .aim, "\(what): \(q) on the ring")
        }
        // without the ring (as before) the same press was the zone's: the bug
        #expect(meter.after(ring.center, in: p.size, aimable: true) == .zone, "\(what)")
        // the knob, at its home, still wins wherever the ring is
        #expect(start(CGPoint(x: m.knobX, y: m.yHome)) == .meter(.meter(grab: 0)), "\(what)")
        // the zone is the meter's half while the ring is in it: low on the other half aims,
        // low on the meter's half (off the ring) strokes
        let low = p.size.height - p.safe.bottom - 4
        let far = side == .right ? p.size.width * 0.1 : p.size.width * 0.9
        let near = side == .right ? p.size.width * 0.5 + 2 : p.size.width * 0.5 - 2
        #expect(start(CGPoint(x: far, y: low)) == .aim, "\(what): the other half")
        #expect(!ring.contains(CGPoint(x: near, y: low)))
        #expect(start(CGPoint(x: near, y: low)) == .meter(.zone), "\(what): the meter's half")
        // above the zone nothing changed: the pitch's aim
        #expect(start(CGPoint(x: near, y: p.size.height * MeterLayout.zoneFrom - 1)) == .aim)
      }
    }
  }

  @Test func lastMissPointsAtTheFallenKubbClearOfTheReticle() throws {
    let app = try session("advantage")
    let lens = AimLens(camera: app.shownCamera)
    var m = try #require(app.scene.marker)
    let view = lens.projection(at: m)
    #expect(lens.blockerPoint(m, view: view) == nil)
    for distance in [0.01, 0.14, 0.55] {
      let b = V2(m.x, m.y) - distance * lens.forward
      m.blocker = .init(id: "b2", x: b.x, y: b.y, z: 0.035)
      let p = try #require(lens.blockerPoint(m, view: view))
      #expect(abs(p.x) < 1e-8)
      #expect(p.y >= 27 - 1e-8 && p.y <= 61 + 1e-8)
      if distance == 0.14 { #expect(p.y > 27 && p.y < 61) }
    }
    let raw = #"{"x":0,"y":4,"blocker":{"id":"a1","x":0,"y":3.8,"z":0.035}}"#
    let decoded = try JSONDecoder().decode(GroundMark.self, from: Data(raw.utf8))
    #expect(decoded.blocker?.id == "a1")
  }

  @Test func angledLensKeepsTheAimCentredAndShowsTheBackRow() throws {
    let app = try session("advantage")
    let m = try #require(app.scene.marker)
    let lens = AimLens(camera: app.shownCamera)
    let view = lens.projection(at: m)
    func at(_ x: Double, _ y: Double, _ z: Double) throws -> CGPoint {
      let p = V2(m.x, m.y) + x * lens.right + y * lens.forward
      return try #require(view.project(V3(p.x, p.y, z)))
    }
    let centre = try at(0, 0, 0)
    #expect(hypot(centre.x, centre.y) < 1e-9)
    let front = try at(0, 0, 0.15)
    let rear = try at(0, 0.085, 0.15)
    #expect(rear.y < front.y && front.y < -20)
    for x in [-0.075, 0.115] {
      let corner = try at(x, 0.12, 0.15)
      #expect(hypot(corner.x, corner.y) < lens.radius)
    }
  }

  @Test func lensDrawsWoodInAllFourQuadrants() throws {
    let app = try session("advantage")
    let m = try #require(app.scene.marker)
    let lens = AimLens(camera: app.shownCamera)
    func kubb(_ id: String, _ x: Double, _ y: Double) -> Piece {
      let p = V2(m.x, m.y) + x * lens.right + y * lens.forward
      return Piece(id: id, kind: "kubb", team: nil, x: p.x, y: p.y, z: 0.075,
                   qw: 1, qx: 0, qy: 0, qz: 0)
    }
    app.scene.items = [
      kubb("farLeft", -0.08, 0.08), kubb("farRight", 0.08, 0.08),
      kubb("nearLeft", -0.08, -0.08), kubb("nearRight", 0.08, -0.08),
      kubb("outside", 0.35, -0.08),
    ]
    let ctx = try #require(CGContext(data: nil, width: 150, height: 150, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    ctx.translateBy(x: lens.radius, y: lens.radius)
    var shown: [String] = []
    Painter(ctx: ctx, projection: lens.projection(at: m)).pieces(app.scene, near: m, before: { pieces in
      shown = pieces.map { $0.solid.piece }.filter { $0.kind == "kubb" }.map { $0.id }
    })
    #expect(shown.sorted() == ["farLeft", "farRight", "nearLeft", "nearRight"])
  }

  @Test func eitherEndAndTheRulingDetermineFineAimAndBodyPick() throws {
    let size = CGSize(width: 390, height: 844)
    for (angle, down, eligible) in [
      (0.0, false, true), (180.0, false, true), (30.0, false, true),
      (0.0, true, false), (90.0, true, false), (180.0, nil, true), (90.0, nil, false),
    ] as [(Double, Bool?, Bool)] {
      let app = try session("advantage")
      let m = try #require(app.scene.marker)
      var p = try #require(app.scene.items.first { $0.kind == "kubb" })
      p.x = m.x; p.y = m.y; p.z = 0.075
      p.qw = cos(angle * .pi / 360); p.qx = sin(angle * .pi / 360); p.qy = 0; p.qz = 0
      p.toppled = down
      app.scene.items = [p]
      let projection = app.scene.projection(size, app.camera)
      let point = try #require(projection.project(p.center))
      #expect((app.standingTarget(near: point, size: size) != nil) == eligible)
      try app.nudgeAim(by: CGVector(dx: 1, dy: 0), speed: 20, lens: AimLens(camera: app.shownCamera))
      let next = try #require(app.scene.marker)
      #expect(abs(hypot(next.x - m.x, next.y - m.y) - (eligible ? 0.002 : 0.01)) < 1e-6)
    }
  }

  @Test func aFineDragKeepsItsOffsetThroughLiftAndCameraMotion() throws {
    let camera = try session("advantage").shownCamera
    for x in [0.0, 280.0] {
      var lens = AimLens(camera: camera)
      let area = CGRect(x: x, y: 0, width: 744, height: 768)
      let point = CGPoint(x: x == 0 ? 730 : 285, y: 396)
      lens.place(size: CGSize(width: 1024, height: 768), marker: point, finger: point, pitch: area)
      let centre = try #require(lens.centre)
      #expect(area.insetBy(dx: lens.radius, dy: lens.radius).contains(centre))
    }
    #expect(AimLens.scale(distance: 0.03, speed: 80) == 0.002)
    #expect(AimLens.scale(distance: 0.03, speed: 340) == 0.01)
    #expect(AimLens.scale(distance: 0.26, speed: 5) == 0.01)
    for p in Self.upright {
      let app = try session("advantage")
      let before = try #require(app.scene.marker)
      var lens = AimLens(camera: app.shownCamera)
      try app.nudgeAim(by: CGVector(dx: 10, dy: 0), speed: 40, lens: lens)
      let last = try #require(app.scene.marker)
      #expect(abs(hypot(last.x - before.x, last.y - before.y) - 0.02) < 1e-6)
      let at = try #require(app.marker(in: p.size))
      let finger = CGPoint(x: at.x + 23, y: at.y)
      lens.place(size: p.size, marker: at, finger: finger)
      let c = try #require(lens.centre)
      #expect(hypot(c.x - at.x, c.y - at.y) > lens.radius + 30)
      #expect(hypot(c.x - finger.x, c.y - finger.y) > lens.radius + 30)
      let ctx = try #require(CGContext(data: nil, width: Int(p.size.width), height: Int(p.size.height),
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      lens.draw(in: ctx, scene: app.scene, alpha: 1)
      #expect(ctx.makeImage() != nil)
      try app.settleAim()
      try app.tick(1.0 / 60)
      let after = try #require(app.scene.marker)
      #expect(after.x == last.x && after.y == last.y)
      #expect(!app.playing)
    }
  }

  /// A drag that starts on the ring moves the circle by the finger's travel and never
  /// feeds the dial: the press is the aim's from its start, so no stroke begins.
  @Test func aDragFromTheRingMovesTheAimAndNeverSamplesTheDial() throws {
    for p in Self.upright {
      let app = try session("advantage")
      let ring = try #require(app.targetRing(in: p.size))
      let meter = try linear(p.size, p.safe, .right)
      let before = try #require(app.scene.marker)
      let dial = app.dial
      #expect(meter.start(ring.center, in: p.size, ring: ring, stance: nil, aimable: true) == .aim)
      // BoardView's aim drag: past AimDrag.slop, then the moves, then the lift
      for _ in 0..<6 {
        try app.nudgeAim(by: CGVector(dx: 12, dy: -6))
        try app.tick(1.0 / 60)
      }
      try app.settleAim()
      try app.tick(1.0 / 60)
      let after = try #require(app.scene.marker)
      #expect(after.x != before.x || after.y != before.y, "\(p.name): the circle moved")
      #expect(!app.playing, "\(p.name)")
      var input = app.input
      #expect(input.frame(after: 1.0 / 60) == nil, "\(p.name): the dial was never sampled")
      #expect(app.dial.phase == dial.phase && app.dial.back == 0 && app.dial.arm == dial.arm, "\(p.name)")
    }
  }

  /// The zone narrows only while the ring's centre is in it: a baton at the far baseline
  /// (its ring at 0.41 of the height) keeps the whole lower 40% as the zone. A wide
  /// screen's zone is the meter's half as before, and the clock has no zone to narrow.
  @Test func theZoneNarrowsOnlyWhenTheRingIsInIt() throws {
    let app = try session("aim")
    for p in Self.upright {
      let ring = try #require(app.targetRing(in: p.size))
      #expect(ring.center.y < p.size.height * MeterLayout.zoneFrom)
      for side in MeterSide.allCases {
        let meter = try linear(p.size, p.safe, side)
        #expect(!meter.zoneNarrows(ring: ring, in: p.size))
        let far = side == .right ? p.size.width * 0.1 : p.size.width * 0.9
        let q = CGPoint(x: far, y: p.size.height - p.safe.bottom - 4)
        #expect(meter.start(q, in: p.size, ring: ring, stance: nil, aimable: true) == .meter(.zone), "\(p.name) \(side)")
      }
      let clock = MeterLayout.make(
        kind: .clock, side: .right, bounds: CGRect(origin: .zero, size: p.size), safeTop: p.safe.top,
        safeBottom: p.safe.bottom)
      let low = try #require(try session("advantage").targetRing(in: p.size))
      #expect(!clock.zoneNarrows(ring: low, in: p.size))
    }
    // no ring: nothing narrows
    let p = Self.upright[0]
    #expect(!(try linear(p.size, p.safe, .right)).zoneNarrows(ring: nil, in: p.size))
    // on a wide screen: never
    for w in WideLayoutTests.iPads + WideLayoutTests.phones {
      for side in MeterSide.allCases {
        let meter = MeterLayout.make(
          kind: .linear, side: side, bounds: CGRect(origin: .zero, size: w.size), safeTop: w.safe.top,
          safeBottom: w.safe.bottom, safeLeft: w.safe.left, safeRight: w.safe.right)
        let ring = TargetRing(center: CGPoint(x: w.size.width / 2, y: w.size.height * 0.9), outline: [])
        #expect(!meter.zoneNarrows(ring: ring, in: w.size))
      }
    }
  }

  /// The clock: a press beside its ring that is on the target's ring aims; its own ring
  /// still turns the arm.
  @Test func besideTheClockTheTargetsRingAims() {
    let size = CGSize(width: 834, height: 1194)
    let clock = ClockMeter(bounds: CGRect(origin: .zero, size: size), bottomInset: 20)
    let cl = MeterLayout.clock(clock)
    let beside = clock.point(arm: 90, radius: clock.radius * 1.6)
    let ring = TargetRing(center: beside, outline: [])
    #expect(cl.after(beside, in: size, aimable: false) == .beside)
    #expect(cl.start(beside, in: size, ring: ring, stance: nil, aimable: false) == .aim)
    #expect(cl.start(beside, in: size, ring: nil, stance: nil, aimable: false) == .meter(.beside))
    // the clock's own ring wins over a target ring drawn on it
    let on = TargetRing(center: clock.center, outline: [])
    #expect(cl.start(clock.center, in: size, ring: on, stance: nil, aimable: true) == .meter(.meter(grab: 0)))
    // the thrower's mark comes before the ring, as it came before the meter's later claims
    #expect(cl.start(beside, in: size, ring: ring, stance: beside, aimable: true) == .stance)
  }

  /// On a wide screen the ring is the aim too: on the meter's half, and over the linear
  /// meter's body (which is throw zone there); the knob's channel still wins.
  @Test func onAWideScreenTheRingAims() throws {
    for w in WideLayoutTests.iPads + WideLayoutTests.phones {
      for side in MeterSide.allCases {
        let meter = MeterLayout.make(
          kind: .linear, side: side, bounds: CGRect(origin: .zero, size: w.size), safeTop: w.safe.top,
          safeBottom: w.safe.bottom, safeLeft: w.safe.left, safeRight: w.safe.right)
        let m = try #require(meter.linear)
        let half = CGPoint(x: side == .right ? w.size.width * 0.7 : w.size.width * 0.3, y: w.size.height * 0.5)
        let ring = TargetRing(center: half, outline: [])
        #expect(meter.start(half, in: w.size, ring: nil, stance: nil, aimable: true) == .meter(.zone))
        #expect(meter.start(half, in: w.size, ring: ring, stance: nil, aimable: true) == .aim, "\(w.name) \(side)")
        // the lane, off the knob's reach: throw zone, or the aim under a ring
        let lane = CGPoint(x: m.laneX, y: m.top + 4)
        #expect(meter.first(lane, wide: true) == .zone)
        #expect(
          meter.start(lane, in: w.size, ring: TargetRing(center: lane, outline: []), stance: nil, aimable: true) == .aim)
        let knob = CGPoint(x: m.knobX, y: m.yHome)
        #expect(
          meter.start(knob, in: w.size, ring: TargetRing(center: knob, outline: []), stance: nil, aimable: true)
            == .meter(.meter(grab: 0)))
      }
    }
  }

  /// A pull mostly down from the ring is the throw; a sideways drag from it still aims
  /// (the owner, 2026-12-05, of QA 2.0: on its side the ring sits low in the centre, where
  /// HOW TO THROW says to pull, and a new player aimed when they meant to throw; the web's
  /// 1.42.0, target-ring-client.test.mjs). BoardView takes the press as the ring's (`.aim`)
  /// and lets `PressMove` decide at the first move past the slop, as the summon does.
  @Test func aPullDownFromTheRingThrowsAndASidewaysDragAims() throws {
    for w in WideLayoutTests.iPads + WideLayoutTests.phones {
      let meter = MeterLayout.make(
        kind: .linear, side: .right, bounds: CGRect(origin: .zero, size: w.size), safeTop: w.safe.top,
        safeBottom: w.safe.bottom, safeLeft: w.safe.left, safeRight: w.safe.right)
      // the ring low in the centre, as on its side
      let low = CGPoint(x: w.size.width / 2, y: w.size.height * 0.78)
      let ring = TargetRing(center: low, outline: [])
      #expect(meter.start(low, in: w.size, ring: ring, stance: nil, aimable: true) == .aim, "\(w.name)")
    }
    // still within the tap's slop: a tap, or not yet decided
    #expect(PressMove.of(dx: 0, dy: 0) == .undecided)
    #expect(PressMove.of(dx: 3, dy: 6) == .undecided)
    // the web test's paths: across (12, 2) three times aims; down (0, 12) and on pulls
    #expect(PressMove.of(dx: 12, dy: 2) == .drag)
    #expect(PressMove.of(dx: 36, dy: 6) == .drag)
    #expect(PressMove.of(dx: 0, dy: 12) == .pull)
    #expect(PressMove.of(dx: 1, dy: 24) == .pull)
    // the summon's own line: down more than 0.6 of across
    #expect(PressMove.of(dx: 20, dy: 13) == .pull)
    #expect(PressMove.of(dx: 20, dy: 11) == .drag)
    #expect(PressMove.of(dx: -20, dy: 13) == .pull)
    // up is never the throw
    #expect(PressMove.of(dx: 0, dy: -24) == .drag)
  }

  /// While the zone is the meter's half, the nudge's fingertip strokes there.
  @Test func theNudgeStrokesInTheNarrowedZone() throws {
    let swing = NudgeSwing(back: NudgeTune().defaultBack, release: NudgeTune().defaultRelease)
    for p in Self.upright {
      for side in MeterSide.allCases {
        let m = try #require(try linear(p.size, p.safe, side).linear)
        let sweep = m.nudgeSweep(swing: swing, size: p.size, safeLeft: 0, safeRight: 0, narrow: true)
        let mid = p.size.width / 2
        #expect(side == .right ? sweep.minX >= mid : sweep.maxX <= mid, "\(p.name) \(side): \(sweep)")
        #expect(!sweep.intersects(m.cover), "\(p.name) \(side): \(sweep)")
        // the stroke starts in the zone (the flick's top may rise above it, as ever)
        let start = m.nudgePath(swing: swing, size: p.size, safeLeft: 0, safeRight: 0, narrow: true)
        let q = CGPoint(x: start.x, y: start.y0)
        #expect(q.y >= p.size.height * MeterLayout.zoneFrom, "\(p.name) \(side)")
        #expect(MeterLayout.linear(m).after(q, in: p.size, aimable: true) == .zone)
        // without narrowing, upright, the fingertip was on the other half on an iPad
        let wide = m.nudgePath(swing: swing, size: p.size, safeLeft: 0, safeRight: 0)
        if p.size.width > 700 { #expect(side == .right ? wide.x < mid : wide.x > mid, "\(p.name) \(side)") }
      }
    }
  }
}

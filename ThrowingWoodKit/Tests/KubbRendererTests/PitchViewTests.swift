import CoreGraphics
import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

/// The whole pitch in the thrower's own aim and throw on a Mac and an iPad (the web's
/// game/pitch-view.js), and every touch on the pitch read through the camera it is drawn by.
@MainActor struct PitchViewTests {
  static let large: [(name: String, size: CGSize, safe: ScreenInsets)] = [
    ("iPad Pro 13-inch wide", CGSize(width: 1376, height: 1032), ScreenInsets(top: 32, bottom: 20)),
    ("iPad Pro 13-inch upright", CGSize(width: 1032, height: 1376), ScreenInsets(top: 32, bottom: 20)),
    ("iPad mini wide", CGSize(width: 1133, height: 744), ScreenInsets(top: 32, bottom: 20)),
    ("iPad mini upright", CGSize(width: 744, height: 1133), ScreenInsets(top: 32, bottom: 20)),
    ("Mac", CGSize(width: 1440, height: 900), ScreenInsets(top: 28)),
  ]
  static let phones: [(name: String, size: CGSize, safe: ScreenInsets)] = [
    ("iPhone upright", CGSize(width: 393, height: 852), ScreenInsets(top: 59, bottom: 34)),
    ("iPhone sideways", CGSize(width: 852, height: 393), ScreenInsets(left: 59, bottom: 21, right: 59)),
  ]

  private func session(_ fixture: String = "aim") throws -> PitchSession {
    let file = try #require(Bundle.module.url(forResource: fixture, withExtension: "json", subdirectory: "Fixtures/solo"))
    let app = try PitchSession(appVersion: "test")
    try app.restore(String(contentsOf: file, encoding: .utf8), save: nil)
    app.dismissHandoff()
    return app
  }

  private func near(_ a: Double, _ b: Double, _ by: Double = 1e-6) -> Bool { abs(a - b) <= by }

  /// The numbers the web's pitchCamera gives for the same room.
  @Test func theCameraIsTheWebs() throws {
    for (w, h, py, pz, f, cy) in [
      (1204.0, 900.0, -6.0, 3.7, 399.0270526815377, 2.0455624110108896), (1180, 820, -6.25, 3.5, 409.56416464891015, 9.92736077481841),
      (820, 1180, -5.5, 7.2, 360.5574912891987, -105.51637630661999), (600, 480, -7.75, 4, 505.53571428571405, -7.428571428571409),
    ] {
      let c = try #require(WholePitch.camera(
        size: CGSize(width: w, height: h), safe: ScreenInsets(), scene: PitchScene(surface: .grass, set: "classic", items: [])))
      #expect(near(c.px, 0) && near(c.py, py) && near(c.pz, pz) && near(c.f, f) && near(c.cx, 200) && near(c.cy, cy), "\(w)x\(h): \(c)")
    }
  }

  @Test func aLargeScreenShowsTheWholePitchAndAPhoneDoesNot() throws {
    let app = try session()
    let hash = try app.engine.hash(), close = app.camera
    for p in Self.large {
      app.wholePitch(size: p.size, safe: p.safe, rail: true)
      #expect(app.shownCamera.kind == WholePitch.kind, "\(p.name)")
      let projection = app.scene.projection(p.size, app.shownCamera)
      for corner in [V3(-2.5, 0, 0), V3(2.5, 0, 0), V3(-2.5, 8, 0.15), V3(2.5, 8, 0.15)] {
        let q = try #require(projection.project(corner), "\(p.name)")
        #expect(q.x > 0 && q.x < p.size.width && q.y > p.safe.top && q.y < p.size.height - p.safe.bottom, "\(p.name): \(corner)")
      }
      // the rail stands beside the pitch on a wide screen
      let right = try #require(projection.project(V3(2.5, 0, 0)))
      if WideLayout.isWide(p.size) { #expect(right.x <= p.size.width - 280, "\(p.name): \(right)") }
    }
    for p in Self.phones {
      app.wholePitch(size: p.size, safe: p.safe, rail: true)
      #expect(app.shownCamera == app.camera && app.scene.railRoom == nil, "\(p.name)")
    }
    // drawing only
    #expect(app.camera == close)
    #expect(try app.engine.hash() == hash)
  }

  /// A tap, the ring, a kubb, the stance and a drag on each screen, through the drawn camera.
  @Test func everyTouchGoesThroughTheDrawnCamera() throws {
    for p in Self.large + Self.phones {
      let app = try session()
      app.wholePitch(size: p.size, safe: p.safe, rail: true)
      // read again each time: a phone's camera turns with the aim
      var projection: PitchProjection { app.scene.projection(p.size, app.shownCamera) }
      func at(_ x: Double, _ y: Double) throws -> CGPoint {
        try #require(projection.project(V3(x, y, projection.height(x, y))), "\(p.name)")
      }
      let spot = try at(0.8, 6.2)
      #expect(app.tapCouldAim(spot, size: p.size), "\(p.name)")
      try app.target(spot, size: p.size, snap: false, tap: true)
      let m = try #require(app.scene.marker)
      #expect(near(m.x, 0.8, 0.01) && near(m.y, 6.2, 0.01), "\(p.name): \(m)")
      // the ring stands where the finger was
      let there = try at(m.x, m.y)
      let drawn = try #require(app.marker(in: p.size)), ring = try #require(app.targetRing(in: p.size))
      #expect(hypot(drawn.x - there.x, drawn.y - there.y) < 1, "\(p.name)")
      #expect(ring.contains(there), "\(p.name)")
      // a kubb is named by a touch on its wood
      let kubb = try #require(app.scene.items.first { $0.kind == "kubb" && $0.y > 7 && $0.standingForAim })
      let wood = try #require(projection.project(V3(kubb.x, kubb.y, kubb.z)))
      #expect(app.standingTarget(near: wood, size: p.size)?.id == kubb.id, "\(p.name)")
      // a drag to the right moves the aim to the right, up moves it away
      try app.nudgeAim(by: CGVector(dx: 20, dy: -20))
      let after = try #require(app.scene.marker)
      #expect(after.x > m.x && after.y > m.y, "\(p.name)")
      // the thrower stands where it is drawn
      let t = try #require(app.scene.thrower), foot = try at(t.x, t.y)
      let stance = try #require(app.stancePoint(in: p.size))
      #expect(hypot(stance.x - foot.x, stance.y - foot.y) < 1, "\(p.name)")
      // a hit's mark
      let burst = HitBurst(kind: "kubb", age: 0, anchor: V3(1, 7, 0.1), focusX: 200, anchorY: app.scene.farFrameY, room: app.scene.railRoom)
      if WholePitch.shows(on: p.size) {
        let mark = try #require(burst.point(size: p.size, camera: app.shownCamera)), there = try #require(projection.project(V3(1, 7, 0.1)))
        #expect(hypot(mark.x - there.x, mark.y - there.y) < 1e-6, "\(p.name)")
      }
    }
  }

  /// V on your own turn: the engine's camera behind the thrower, and the whole pitch again.
  @Test func vChangesTheView() throws {
    defer { WholePitch.chosen = nil }
    let p = Self.large[0], app = try session()
    app.sideView(size: p.size, safe: p.safe)
    guard WholePitch.shows(on: p.size) else { return }
    #expect(app.shownCamera.kind == WholePitch.kind)
    app.flipWhole()
    #expect(app.shownCamera == app.camera)
    app.flipWhole()
    #expect(app.shownCamera.kind == WholePitch.kind)
  }

  /// The raise, a punishment kubb and the other side's throw keep the engine's cameras.
  @Test func theOtherScenesKeepTheirOwnCamera() throws {
    let p = Self.large[0]
    for name in ["raise", "punish", "computer"] {
      let app = try session(name)
      app.sideView(size: p.size, safe: p.safe)
      #expect(app.shownCamera.kind != WholePitch.kind, "\(name)")
      #expect(app.shownCamera == app.camera, "\(name)")
    }
    let app = try session()
    app.sideView(size: p.size, safe: p.safe)
    #expect(app.shownCamera.kind == WholePitch.kind)
    app.scene.wide = true
    #expect(app.shownCamera.kind != WholePitch.kind)
    // fitted while the wide view shows: the same camera as without it
    let was = app.fittedWhole
    app.fitWhole()
    #expect(app.fittedWhole == was)
  }

  @Test func arcSwingsToTheSideViewAndBackInFourTenths() throws {
    let app = try session()
    let p = Self.large[4]
    app.wholePitch(size: p.size, safe: p.safe, rail: true)
    let whole = app.shownCamera
    #expect(!app.wantsFrames)
    app.slide(.arc, to: 0.6, phase: .down)
    #expect(app.wantsFrames)
    for _ in 0..<12 { _ = try app.tick(1.0 / 60) }
    #expect(app.sideSwing > 0.45 && app.sideSwing < 0.55)
    #expect(app.shownCamera != whole)
    for _ in 0..<60 { _ = try app.tick(1.0 / 60) }
    #expect(app.sideSwing == 1)
    // all the way: the engine's side view, in the same frame
    let a = app.scene.projection(p.size, app.shownCamera).project(V3(1, 5, 0)), c = app.camera
    let side = PitchProjection(size: p.size, camera: c, letterbox: true, room: app.scene.railRoom).project(V3(1, 5, 0))
    #expect(near(Double(try #require(a).x), Double(try #require(side).x), 0.01) && near(Double(a!.y), Double(side!.y), 0.01))
    app.slide(.arc, to: 0.6, phase: .up)
    var frames = 0
    while app.sideSwing > 0 || app.showsSide, frames < 600 { _ = try app.tick(1.0 / 60); frames += 1 }
    #expect(app.shownCamera == whole && Double(frames) / 60 < PlanScale.peek + WholePitch.swing + 0.1)
    for _ in 0..<60 { _ = try app.tick(1.0 / 60) }
    #expect(!app.wantsFrames)
  }

  /// A throw is watched through the same camera, and it comes out the same throw.
  @Test func aThrowPlaysInTheWholePitchAndIsTheSameThrow() throws {
    var hashes: [String] = []
    for p in [Self.large[0], Self.phones[0]] {
      try TemporaryGame.run { g in
        try g.begin(.init(mode: .baseball, seed: 7))
        g.board.wholePitch(size: p.size, safe: p.safe, rail: true)
        for i in 1...200 where !g.board.playing {
          try g.tick(dt: 0.05, at: Double(i) * 4 + 3)
          if g.canThrow {
            let dial = try #require(g.board.dial.timing), now = Double(i) * 4 + 3.1
            let q = now + dial.back / dial.descent
            for t in [now, q, q + (dial.back + dial.stop) / dial.sweep] { try g.down(.space, at: t); g.up(.space) }
          }
        }
        #expect(g.board.playing, "\(p.name)")
        if WholePitch.shows(on: p.size) {
          #expect(g.board.shownCamera.kind == WholePitch.kind || g.board.camera.kind != nil, "\(p.name)")
        }
        try g.board.skipPlayback()
        hashes.append(try g.board.engine.hash())
      }
    }
    #expect(hashes.count == 2 && hashes[0] == hashes[1])
  }

  /// The room beside the rail is the web's page less the rail: the same camera.
  @Test func besideTheRailTheCameraIsTheWebs() throws {
    let app = try session()
    app.wholePitch(size: CGSize(width: 1484, height: 900), safe: ScreenInsets(), rail: true)
    let c = app.shownCamera
    #expect(near(c.py, -6) && near(c.pz, 3.7) && near(c.f, 399.0270526815377) && near(c.cx, 200) && near(c.cy, 2.0455624110108896), "\(c)")
  }

  /// A Power move is aimed on a Mac and an iPad through the camera that shows already.
  @Test func aPowersMoveIsAimedInTheSamePicture() throws {
    let p = Self.large[0]
    try TemporaryGame.run { g in
      try g.begin(.init(mode: .power, seed: 7))
      g.board.wholePitch(size: p.size, safe: p.safe, rail: true)
      let pick = PowerPick(), was = g.board.fittedWhole
      pick.widen(g, size: p.size, safe: ScreenInsets())
      #expect(pick.camera == nil && g.board.whole == nil && g.board.fittedWhole == was && was != nil)
      g.board.wholePitch(size: Self.phones[0].size, safe: Self.phones[0].safe, rail: true)
      pick.widen(g, size: Self.phones[0].size, safe: Self.phones[0].safe)
      #expect(pick.camera != nil && g.board.whole == pick.camera && g.board.fittedWhole == nil)
    }
  }

  /// The web's sizes for a race's header on a computer's page (speed/style.css).
  @Test func theRaceHeaderIsTheWebsSizeOnAComputer() {
    let phone = RaceHeader.Sizes.of(CGSize(width: 393, height: 852)), mac = RaceHeader.Sizes.of(CGSize(width: 1440, height: 900))
    #expect(abs(phone.clock - 58.95) < 0.01 && RaceHeader.Sizes.of(.zero) == .init() && !phone.middle)
    #expect(mac.clock == 84 && mac.minePip == 33 && mac.theirPip == 25 && mac.mine == 20 && mac.middle)
    #expect(mac.place == 72 && mac.tile == 60 && mac.plate == 456)
    let less = RaceHeader.Sizes.of(CGSize(width: 1180, height: 820))
    #expect(less.clock == 84 && less.place == 64 && less.tile == 44)
    // Kubb 99 on a phone: larger upright, beside the map, than on its side
    let small = RaceHeader.Sizes.of(CGSize(width: 320, height: 568)), side = RaceHeader.Sizes.of(CGSize(width: 852, height: 393))
    #expect(phone.plate == 289 && phone.tag == 19 && phone.call == 24 && phone.slot.width == 23)
    #expect(abs(phone.tile * 7 + 18 - 289) < 0.01 && small.plate == 216)
    #expect(side.plate == 249 && side.tile == 33 && side.call == 19)
  }
}

@MainActor private enum TemporaryGame {
  static func run(_ body: (HandGame) throws -> Void) throws {
    let name = "pitch-view-\(UUID().uuidString)", dir = FileManager.default.temporaryDirectory.appendingPathComponent(name)
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.set(true, forKey: HandGame.learned)
    defer {
      defaults.removePersistentDomain(forName: name)
      try? FileManager.default.removeItem(at: dir)
    }
    try body(HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir))
  }
}

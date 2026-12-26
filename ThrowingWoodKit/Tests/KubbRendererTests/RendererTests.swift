import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import KubbEngine
import KubbPitch
import Testing
import simd

@testable import KubbRenderer

private func bitmap(_ w: Int, _ h: Int) -> CGContext {
  CGContext(
    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

private struct Fixture: Decodable {
  let width, height: Int, scene: PitchScene, camera: Camera
}
private func url(_ name: String, _ ext: String) -> URL {
  Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures")!
}
private func fixture(_ name: String) throws -> Fixture {
  try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url(name, "json")))
}

// ci-reads: PitchRenderer
struct RendererTests {
  @Test(arguments: ["grass", "sand", "snow", "mid-match", "plan"])
  func snapshot(name: String) throws {
    let f = try fixture(name)
    let ctx = bitmap(f.width, f.height)
    let size = CGSize(width: f.width, height: f.height)
    ctx.translateBy(x: 0, y: size.height)
    ctx.scaleBy(x: 1, y: -1)
    PitchRenderer.draw(in: ctx, size: size, camera: f.camera, scene: f.scene)
    let image = try #require(ctx.makeImage())
    #if os(macOS)
      if let output = ProcessInfo.processInfo.environment["PITCH_RENDER_OUT"] {
        let dest = URL(fileURLWithPath: output).appendingPathComponent(name + "-ios.png")
        let writer = try #require(
          CGImageDestinationCreateWithURL(dest as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(writer, image, nil)
        #expect(CGImageDestinationFinalize(writer))
      }
    #endif
    let source = try #require(CGImageSourceCreateWithURL(url(name + "-ios", "png") as CFURL, nil))
    let reference = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(reference.width == f.width && reference.height == f.height)
    let expected = bitmap(f.width, f.height)
    expected.draw(reference, in: CGRect(origin: .zero, size: size))
    let a = ctx.data!.assumingMemoryBound(to: UInt8.self)
    let b = expected.data!.assumingMemoryBound(to: UInt8.self)
    // Tile-local tolerance keeps a lost distant kubb from hiding in all the grass.
    for y in stride(from: 0, to: f.height, by: 16) {
      for x in stride(from: 0, to: f.width, by: 16) {
        var error = 0
        for row in y..<min(y + 16, f.height) {
          for col in x..<min(x + 16, f.width) {
            let off = (row * f.width + col) * 4
            for i in off..<off + 3 { error += abs(Int(a[i]) - Int(b[i])) }
          }
        }
        try #require(Double(error) / (16 * 16 * 3) < 4, "Tile at \(x),\(y) differs")
      }
    }
  }

  // An optional local build exercises the untagged contract without touching Vendor.
  @Test(.enabled(if: ProcessInfo.processInfo.environment["KUBB_DEVELOPMENT_ENGINE"] != nil, "needs the trial engine it was written for (KUBB_DEVELOPMENT_ENGINE)"))
  func developmentPieceProfile() throws {
    let folder = try #require(ProcessInfo.processInfo.environment["KUBB_DEVELOPMENT_ENGINE"])
    let engine = try Engine(directory: URL(fileURLWithPath: folder), appVersion: "test")
    let profiles = try #require(engine.geometry)
    let kubb = try #require(profiles["kubb"])
    #expect(kubb.outline.count > 16)
    let king = try #require(profiles["king"])
    let profile = try #require(king.crownProfile)
    let width = try #require(king.w)
    let valleys = profile.filter { $0.y == 1 }
    let tips = profile.filter { $0.y == 0 && $0.x > 0.3 && $0.x < 0.7 }
    try #require(valleys.count == 2 && tips.count == 2)
    #expect(abs((valleys[1].x - valleys[0].x) * width - 0.0405) < 1e-9)
    #expect(abs((tips[1].x - tips[0].x) * width - 0.006) < 1e-9)
    #expect(engine.kubbChamfer == 0)
    let view = try engine.call("new", json: #"{"mode":"practice","surface":"grass"}"#)
    #expect(view.contains("kubb"))
    if ProcessInfo.processInfo.environment["KUBB_FIELD_PRACTICE"] == "1" {
      struct Aim: Decodable {
        struct Target: Decodable {
          struct Plan: Decodable { let dist, powerLo, powerHi, release: Double }
          let plan: Plan
        }
        let aim: Target
      }
      struct Frame: Decodable {
        struct Recording: Decodable {
          struct Result: Decodable {
            let down: Int
            let hit: String
            let toppled: [String]
          }
          struct Timeline: Decodable {
            struct Contact: Decodable { let idB: String? }
            let contacts: [Contact]
          }
          let timeline: Timeline
          let result: Result
        }
        struct Action: Decodable {
          struct Launch: Decodable { let loft, tip, tumble, swivel, speed: Double }
          let launch: Launch
        }
        let action: Action
        let recording: Recording
      }
      enum TestFailure: Error { case missedRelease }
      func taps(distance: Double, delay: Double = 0) throws -> Frame {
        let json = try engine.call("aim")
        let target = try JSONDecoder().decode(Aim.self, from: Data(json.utf8))
        let plan = target.aim.plan
        #expect(abs(plan.dist - distance) < 1e-8)
        var stroke = TimedThrow(descentAt: 0, level: "standard")
        let power = TimedThrow.descentAt(back: (plan.powerLo + plan.powerHi) / 2, descent: stroke.descent)
        stroke.powerTap(at: power)
        let tap = power + (stroke.back + plan.release) / stroke.sweep + delay
        guard case .thrown(let back, let stop) = stroke.release(at: tap) else {
          throw TestFailure.missedRelease
        }
        let frame = try engine.call("frame", json: TimedThrow.frame(back: back, stop: stop))
        return try JSONDecoder().decode(Frame.self, from: Data(frame.utf8))
      }
      let blast = try taps(distance: 1)
      #expect(blast.recording.result.hit == "k1")
      // Same current meter center as the web fixture, with the 250 g baton.
      #expect(abs(blast.action.launch.speed - 7) < 0.000001)
      #expect(blast.recording.result.down == 5)
      #expect(blast.recording.result.toppled == ["k1", "k2", "k3", "k4", "k5"])
      #expect(blast.action.launch.tumble == 0)
      #expect(blast.action.launch.tip == Double.pi / 2)

      // Mirror the web field-practice check across the old ARC discontinuity.
      var lines: [Double] = []
      for arc in [89.99, 90, 90.01] {
        for delay in [-0.01, 0, 0.01] {
          _ = try engine.call("reset")
          _ = try engine.call("setStance", json: #"{"x":1.32,"y":2.35}"#)
          _ = try engine.call("setArc", json: #"{"deg":\#(arc)}"#)
          let f = try taps(distance: 1.8, delay: delay)
          let launch = f.action.launch
          #expect(abs(launch.loft - 28.8) < 0.004)
          #expect(abs(launch.tip - Double.pi / 2) < 0.001)
          #expect(launch.tumble >= 0 && launch.tumble < 0.001)
          #expect(f.recording.timeline.contacts.first?.idB == "k1")
          if arc == 90 { lines.append(launch.swivel) }
        }
      }
      #expect(lines[0] > lines[1] && lines[1] > lines[2])
    }
    let f = try fixture("grass")
    var scene = f.scene
    scene.geometry = profiles
    let ctx = bitmap(f.width, f.height)
    let size = CGSize(width: f.width, height: f.height)
    ctx.translateBy(x: 0, y: size.height)
    ctx.scaleBy(x: 1, y: -1)
    PitchRenderer.draw(in: ctx, size: size, camera: f.camera, scene: scene)
    #expect(ctx.makeImage() != nil)
  }

  @Test func projectedOutlineComesFromTheEngine() throws {
    let camera = try fixture("grass").camera
    let json = #"{"w":0.08,"h":0.16,"outline":[[0.02,0.01,0.08],[-0.02,0.01,-0.08]]}"#
    let profile = try JSONDecoder().decode(PieceGeometry.self, from: Data(json.utf8))
    let piece = Piece(id: "field", kind: "kubb", team: nil, x: 1, y: 2, z: 3,
                      qw: 0, qx: 1, qy: 0, qz: 0)
    let shape = Solid(piece, camera, profile: profile)
    #expect(shape.extents == V3(0.04, 0.04, 0.08))
    #expect(shape.outline == [V3(1.02, 1.99, 2.92), V3(0.98, 1.99, 3.08)])
    #expect(Solid(piece, camera).outline == nil)
  }

  @Test func restingKubbUsesTheLoadedEnginesContactFace() throws {
    let camera = try fixture("grass").camera
    let turn = simd_quatd(angle: .pi / 2, axis: V3(0, 1, 0))
      * simd_quatd(angle: .pi / 4, axis: V3(0, 0, 1))
    // Engine 3.2's rounded kubb (docs/PIECES.md; core/piece.lua `sideRadius` 0.006): lying
    // on a long edge it rests on that edge's quarter circle, its centre (a - r) sqrt 2 + r
    // up. The 3.1 bevel (a flat 7 mm cut, 16 corners) is gone: the outline is the
    // engine's own, `wood.geometry`, and no chamfer is read.
    let a = 0.035, r = 0.006
    let position = (a - r) * sqrt(2) + r
    var kubb = Piece(id: "field", kind: "kubb", team: nil, x: 0, y: 5, z: position,
                     qw: turn.real, qx: turn.imag.x, qy: turn.imag.y, qz: turn.imag.z)
    for minor in Engine.carried {
      let engine = try Engine(minor: minor, appVersion: "test")
      #expect(engine.kubbChamfer == 0)
      kubb.chamfer = engine.kubbChamfer
      let profile = try #require(engine.geometry?["kubb"])
      let points = try #require(Solid(kubb, camera, profile: profile).outline)
      #expect(points.count > 16)
      // on the ground and not through it: the lowest point within the tessellation's
      // chord error of it
      #expect(points.allSatisfy { $0.z > -1e-9 })
      #expect(try #require(points.map(\.z).min()) < 1e-4)
    }
  }

  @Test func portraitScaleAndPanKeepFarTargetsVisible() throws {
    let f = try fixture("grass")
    for size in [CGSize(width: 390, height: 844), CGSize(width: 440, height: 956)] {
      let reference = PitchProjection(size: CGSize(width: 400, height: 240), camera: f.camera)
      for kubb in f.scene.items where kubb.kind == "kubb" && kubb.y == 8 {
        let base = V3(kubb.x, kubb.y, 0)
        let fx = try #require(reference.project(base)).x
        let p = PitchProjection(size: size, camera: f.camera, focusX: Double(fx))
        let bottom = try #require(p.project(base))
        let top = try #require(p.project(base + V3(0, 0, 0.15)))
        #expect(CGRect(origin: .zero, size: size).insetBy(dx: 12, dy: 14).contains(top))
        let g = try #require(p.ground(bottom))
        #expect(simd_distance(g, base) < 1e-9)
        let height = bottom.y - top.y
        #expect(height > 10 && height < 23)
        if kubb.x == 0 { print("Far base kubb at", size, "points high", height) }
      }
    }
  }

  @Test func projectionRoundTripsAcrossAspectRatios() throws {
    let f = try fixture("plan")
    for size in [CGSize(width: 320, height: 700), CGSize(width: 800, height: 280)] {
      let p = PitchProjection(size: size, camera: f.camera)
      let world = V3(0.4, 6.7, 0)
      let screen = try #require(p.project(world))
      let recovered = try #require(p.ground(screen))
      #expect(abs(world.x - recovered.x) < 1e-10 && abs(world.y - recovered.y) < 1e-10)
      #expect(p.project(f.camera.eye - f.camera.forward) == nil)
    }
  }
}

@MainActor struct PracticeTests {
  private let dt = 1.0 / 60

  /// Exercise STAND, ARC and the displayed bands through the phone's session.
  /// Compare the first strike in Apple playback with an independent checkpoint replay.
  @Test(.enabled(if: ProcessInfo.processInfo.environment["KUBB_FIELD_PRACTICE"] == "1", "needs KUBB_FIELD_PRACTICE=1 and the trial engine it was written for (KUBB_DEVELOPMENT_ENGINE)"), arguments: [1.0, 1.5, 1.8, 2.0])
  func developmentPieceProfileSession(distance: Double) throws {
    let env = ProcessInfo.processInfo.environment
    let folder = try #require(env["KUBB_DEVELOPMENT_ENGINE"])
    let catalog = EngineCatalog(newest: URL(fileURLWithPath: folder))
    let pitch = try PitchSession(appVersion: "test", catalog: catalog)
    // The separate Simulator product checks this before opening practice.
    try #require(pitch.railAt == "FIELD 5")
    if distance == 1 {
      let line = try #require(pitch.advantageText)
      try pitch.practiceDrill(true)
      #expect(pitch.drilling && pitch.advantageText == nil)
      try pitch.practiceDrill(false)
      #expect(!pitch.drilling && pitch.advantageText == line && pitch.railAt == "FIELD 5")
    }
    pitch.sliceBudgetMs = 0.5  // Keep the release in flight even on a fast host.
    let profile = try #require(pitch.engine.geometry?["kubb"])
    var arcs: [Double?] = distance == 1 ? [nil] : [nil, 45, 90, 165]
    if distance == 1.8 { arcs += [89.99, 90.01] }  // Both sides of the old half-turn jump.
    var shots = arcs.map { (arc: $0, offset: 0.0) }
    if distance == 1.8 { shots += [(nil, -0.015), (90, 0.015)] }
    for (arc, offset) in shots {
      try pitch.practice(scene: "day")
      #expect(pitch.scene.geometry?["kubb"]?.outline == profile.outline)
      #expect(pitch.railAt == "FIELD 5")
      let mark = try #require(pitch.scene.marker)
      if offset != 0 {
        // Move 7.5 points in the pitch's lateral direction using the
        // actual camera, then lift before changing stance and ARC.
        let lens = AimLens(camera: pitch.shownCamera)
        let points = offset / 0.002
        let drag = CGVector(dx: points * lens.right.x, dy: -points * lens.forward.x)
        try pitch.nudgeAim(by: drag, speed: 40, lens: lens)
        try pitch.settleAim()
      }
      if distance > 1 {
        let place = pitch.standSpan.fraction(x: mark.x, y: mark.y - distance)
        pitch.stand(fx: place.fx, fy: place.fy, phase: .down)
        pitch.stand(fx: place.fx, fy: place.fy, phase: .up)
      }
      let control = try #require(pitch.arcControl)
      if let arc {
        pitch.slide(.arc, to: control.fraction(arc), phase: .down)
        pitch.slide(.arc, to: control.fraction(arc), phase: .up)
        for _ in 0..<60 where pitch.showsSide { try pitch.tick(dt) }
      }
      let requested = try #require(arc ?? control.default)
      let loft = try #require(pitch.loft)
      #expect(abs(try #require(pitch.distance) - hypot(distance, offset)) < 1e-8)
      #expect(abs(hypot(mark.x - pitch.standPoint.x, mark.y - pitch.standPoint.y) - distance) < 1e-8)
      #expect(abs(try #require(pitch.release) - requested) < 1e-8)
      let contact = try #require(pitch.beginMeterInput())
      let dial = pitch.dial
      let back = (try #require(dial.powerLo) + #require(dial.powerHi)) / 2
      let target = (try #require(dial.releaseLo) + #require(dial.releaseHi)) / 2
      #expect(abs(target - requested) < 1e-8)
      var stroke = TimedThrow(descentAt: 0, level: "standard")
      let power = TimedThrow.descentAt(back: back, descent: stroke.descent)
      stroke.powerTap(at: power, dial: dial)
      guard case .thrown(let b, let stop) = stroke.release(at: power + (stroke.back + target) / stroke.sweep) else {
        Issue.record("The displayed release mark did not allow a throw")
        return
      }
      try #require(try pitch.applyTimedThrow(back: b, stop: dial.timedSampleStop(stop), contact: contact))
      #expect(pitch.inFlight && pitch.trail.actions.isEmpty)
      for _ in 0..<1200 where pitch.inFlight { try pitch.tick(dt, budgetMs: Engine.sliceBudgetMs) }
      try #require(!pitch.inFlight)
      try #require(pitch.trail.actions.count == 1)
      let action = pitch.trail.actions[0].text
      let throwAction = try JSONNode.parse(action)
      #expect(throwAction["input"]?.string == "touch")
      #expect(abs(try #require(throwAction["target"]?["x"]?.double) - mark.x - offset) < 1e-8)
      #expect(abs(try #require(throwAction["target"]?["y"]?.double) - mark.y) < 1e-8)
      #expect(abs(try #require(throwAction["plan"]?["release"]?.double) - requested) < 1e-8)
      // The synthesized stroke is recorded in 1/1024° ticks.
      #expect(abs(try #require(throwAction["swing"]?["back"]?.double) - back) < 0.001)
      #expect(abs(try #require(throwAction["swing"]?["stop"]?.double) - target) < 0.001)
      let launch = try #require(throwAction["launch"])
      let swivel = try #require(launch["swivel"]?.double)
      #expect(abs(tan(swivel) * distance - offset) < 0.00001)
      #expect(abs(try #require(launch["loft"]?.double) - loft) < 1e-8)
      if distance == 1 {
        #expect(launch["tumble"]?.double == 0)
        #expect(launch["tip"]?.double == Double.pi / 2)
      } else if distance == 1.8, abs(requested - 90) < 0.02 {
        #expect(abs(loft - 28.8) < 0.004)
      }
      let playback = try #require(pitch.playback)
      let recorded = playback.recording
      let first = try #require(recorded.timeline.contacts?.first)
      #expect(first.idA == recorded.projectile.id && first.idB == "k1")
      // Ground contact is recorded separately from the piece-pair list.
      let landing = try #require(recorded.timeline.batonLanding)
      #expect(first.t < landing.t)
      let before = pitch.landings
      for _ in 0..<1200 where pitch.playing { try pitch.tick(dt) }
      #expect(!pitch.playing && pitch.landings == before + 1)
      #expect(pitch.result == recorded.result)
      #expect(pitch.scene.geometry?["kubb"]?.outline == profile.outline)
      let report = try pitch.captureReport(size: CGSize(width: 390, height: 844), scale: 3)
      #expect(report.fields.contains { $0.0 == "language" && $0.1 == .string("en") })
      let checkpoint = try #require(report.practiceBefore)
      let replay = try Engine(minor: nil, appVersion: "test", catalog: catalog)
      _ = try replay.call("setImpacts", json: #"{"on":true}"#)
      _ = try replay.call("restorePractice", json: JS.object([("checkpoint", .string(checkpoint))]).json.text)
      _ = try replay.call("apply", json: action)
      let original = try pitch.engine.call("recording")
      let down = try #require(try JSONNode.parse(original)["result"]?["down"]?.int)
      if distance == 1 { #expect(down == 5) }
      #expect(pitch.railAt == "FIELD \(5 - down)")
      #expect(try SHA256.hash(data: Data(replay.call("recording").utf8)) == SHA256.hash(data: Data(original.utf8)))
      struct Frame: Decodable { let items: [Piece] }
      let raw = try replay.call("showAt", json: #"{"t":\#(first.t)}"#)
      let expected = try JSONDecoder().decode(Frame.self, from: Data(raw.utf8))
      let actual = playback.pieces(at: first.t)
      for id in [recorded.projectile.id, first.idB] {
        let ours = try #require(actual.first { $0.id == id })
        let theirs = try #require(expected.items.first { $0.id == id })
        #expect(simd_distance(ours.center, theirs.center) < 0.000011)
        #expect(abs(dot(ours.rotation.vector, theirs.rotation.vector)) > 0.99997)
      }
    }
  }

  private func armPoints(_ d: DialState) throws -> [CGPoint] {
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

  @Test func dialToRestAgreesWithIndependentEngine() throws {
    let pitch = try PracticePitch(appVersion: "test")
    var inputCues: [PitchHaptic] = []
    pitch.onFeedback = { if let h = $0.haptic { inputCues.append(h) } }
    let reference = try Engine(appVersion: "test")
    // the session asks for ground impacts, as the app does (PitchSession.askForImpacts):
    // they ride in the recording and nowhere else
    _ = try reference.call("setImpacts", json: #"{"on":true}"#)
    _ = try reference.call("new", json: #"{"mode":"practice","drill":false,"surface":"grass"}"#)
    try pitch.surface(.sand)
    _ = try reference.call("setSurface", json: #"{"surface":"sand"}"#)
    for point in try armPoints(pitch.dial) {
      pitch.sample(point)
      try pitch.tick(dt)
      let angle = atan2(point.x, point.y) * 180 / .pi
      _ = try reference.call("frame", json: #"{"dt":\#(dt),"arm":\#(angle)}"#)
    }
    pitch.sample(nil)
    try pitch.tick(dt)
    _ = try reference.call("frame", json: #"{"dt":\#(dt)}"#)
    #expect(inputCues == [.band, .band, .band, .release])
    // (engine 1.7.0) the throw is computed a slice a frame: completed here at once
    try pitch.finishFlight()
    let playback = try #require(pitch.playback)
    #expect(playback.recording.duration > 0.5)
    struct Frame: Decodable { let items: [Piece], camera: Camera }
    var samples = 0
    for _ in 0..<2000 where pitch.playing {
      let before = try #require(pitch.playback)
      try pitch.tick(1 / 120)
      if !before.finished && samples.isMultiple(of: 12) {
        let raw = try reference.call("showAt", json: #"{"t":\#(before.nextTime)}"#)
        let expected = try JSONDecoder().decode(Frame.self, from: Data(raw.utf8))
        #expect(pitch.camera.eye == expected.camera.eye)
        #expect(pitch.scene.items.map(\.id) == expected.items.map(\.id))
        for (ours, theirs) in zip(pitch.scene.items, expected.items) {
          #expect(simd_distance(ours.center, theirs.center) < 0.000011)
          #expect(abs(dot(ours.rotation.vector, theirs.rotation.vector)) > 0.99997)
        }
      }
      samples += 1
    }
    #expect(!pitch.playing && samples > 60)
    // and where it first touched, which the session puts there as it lands
    var landed = playback.recording.result
    let spot = try #require(playback.recording.timeline.firstContact)
    landed.contact = CGPoint(x: spot.x, y: spot.y)
    // and whose hand it left, so a throw you only watch is never coached
    landed.thrownHere = true
    #expect(pitch.result == landed)
    #expect(!landed.words.isEmpty)
    landed.thrownHere = false
    #expect(landed.words.isEmpty)
    // this device's own throw: the coach's slow flick is its power verdict
    #expect(pitch.result?.verdicts != nil)
    #expect(pitch.coachSlow == (pitch.result?.verdicts?.power == "SLOW"))
    // Engine v0.3.0 defines hash() for matches only. Hash its canonical raw practice outputs.
    for method in ["recording", "view"] {
      let actual = SHA256.hash(data: Data(try pitch.engine.call(method).utf8))
      let expected = SHA256.hash(data: Data(try reference.call(method).utf8))
      #expect(actual == expected)
    }
    let capture = try pitch.captureReport(size: CGSize(width: 390, height: 844), scale: 3)
    let id = playback.recording.projectile.id
    // A long session that selected sand repeatedly before this throw.
    let sand = try #require(pitch.trail.actions.first)
    pitch.trail.actions.insert(contentsOf: Array(repeating: sand, count: 2500), at: 0)
    let large = try pitch.captureReport(size: CGSize(width: 390, height: 844), scale: 3)
    let compact = try JSONNode.parse(large.message(happened: "Stopped", should: ""))
    let checkpoint = try #require(compact["practice"]?["before"]?.string)
    #expect(compact["practice"]?["ops"]?.isNull == true)
    let replay = try Engine(appVersion: "test")
    _ = try replay.call("setImpacts", json: #"{"on":true}"#)  // as the device drew it
    _ = try replay.call("restorePractice", json: JS.object([("checkpoint", .string(checkpoint))]).json.text)
    _ = try replay.call("apply", json: #require(compact["lastThrow"]?["action"]?.raw.text))
    #expect(try replay.call("recording") == reference.call("recording"))
    try pitch.practice()
    let paint = ReportPaint(brush: 0.3, strokes: [[CGPoint(x: 0, y: 6), CGPoint(x: 0.2, y: 6.1)]])
    let report = try JSONNode.parse(capture.message(happened: "Stopped", should: "", paint: paint))
    #expect(report["mode"]?.string == "practice")
    #expect(report["practice"]?["ops"]?.items.compactMap { $0["type"]?.string } == ["surface", "throw"])
    // painted over the throw's rest: the pieces are the picture's, the baton among them
    #expect(report["selectedPieces"] == nil)
    #expect(report["paint"]?["strokes"]?.items.first?.items.count == 2)
    #expect(report["pieces"]?.items.compactMap { $0["id"]?.string } == capture.candidates.map(\.id))
    #expect(capture.candidates.contains { $0.id == id })
    #expect(report["pitch"] == nil && report["room"] == nil)
    #expect(report["kind"]?.string == "throw")
    #expect(capture.hasLastThrow)
    // Anything else: one trimmed text, the same game, never a throw's answers or pieces.
    let long = String(repeating: "é", count: 2100)
    let feedback = try JSONNode.parse(capture.feedback("  \n" + long + " \n"))
    #expect(feedback["kind"]?.string == "feedback")
    #expect(feedback["text"]?.string?.unicodeScalars.count == 2000)
    for key in ["happened", "should", "selectedPieces", "paint"] { #expect(feedback[key] == nil) }
    #expect(feedback["mode"]?.string == "practice")
    #expect(feedback["client"]?.string == "ios")
    #expect(feedback["lastThrow"]?["action"] != nil)
    #expect(try JSONNode.parse(capture.feedback("Hi"))["text"]?.string == "Hi")
    #expect(throws: PitchError.self) { try capture.feedback(" \n ") }
  }

  @Test func reviewFlightShadow() throws {
    let pitch = try PracticePitch(appVersion: "test")
    let size = CGSize(width: 390, height: 844)
    let m = try #require(pitch.marker(in: size))
    try pitch.target(CGPoint(x: m.x + size.width * 0.22, y: m.y), size: size, snap: true)
    for p in try armPoints(pitch.dial) {
      pitch.sample(p)
      try pitch.tick(dt)
    }
    pitch.sample(nil)
    try pitch.tick(dt)
    // (engine 1.7.0) completed at the release, so the 22 frames are the recording's own
    try pitch.finishFlight()
    for _ in 0..<22 { try pitch.tick(dt) }
    let piece = try #require(pitch.scene.items.first { $0.kind == "baton" })
    let shadow = V3(piece.x + 0.55 * piece.z, piece.y - 0.3 * piece.z, 0)
    let reference = PitchProjection(size: CGSize(width: 400, height: 240), camera: pitch.camera)
    let old = try #require(reference.project(shadow))
    // Check the 16e shadow in the original centred framing for the tuned release
    // (engine 0.13: the default arc goes by distance since 0.10, and the person's
    // throw is on the one meter, so the baton is elsewhere 22 frames in; engine 1.4's
    // baton flight moved it 2.8 pt; engine 1.5's square arrival, the baton leaving the
    // hand leaning with the release, about 9 pt more; engine 1.7's faithful pieces, a
    // baton of 320 g in the air's drag those masses give, 1.5 pt lower; engine 3.2's
    // rounded pieces, the nominal 250 g baton and its new contact, 1.15 pt higher, at
    // 633.15: kubb-engine docs/PIECES.md).
    #expect(abs(old.x * 0.975 - 265.00) < 1)
    #expect(abs((old.y - 120) * 0.975 + 422 - 633.15) < 1)
    let center = try #require(pitch.scene.projection(size, pitch.camera).project(shadow))
    var ground = pitch.scene
    ground.items.removeAll { $0.kind == "baton" }
    func raster(_ scene: PitchScene) -> CGContext {
      let ctx = bitmap(390, 844)
      ctx.translateBy(x: 0, y: 844)
      ctx.scaleBy(x: 1, y: -1)
      PitchRenderer.draw(in: ctx, size: size, camera: pitch.camera, scene: scene)
      return ctx
    }
    let withBaton = raster(pitch.scene)
    let without = raster(ground)
    let a = withBaton.data!.assumingMemoryBound(to: UInt8.self)
    let b = without.data!.assumingMemoryBound(to: UInt8.self)
    // the baton itself (since the far baseline stands at 41% of the height, 2026-11-22,
    // it is drawn inside the scanned rows too): only its shadow is counted
    let baton = try #require(pitch.scene.projection(size, pitch.camera).project(piece.center))
    var shadowPixels = 0
    for y in 400..<844 {
      for x in 0..<390 {
        let i = (y * 390 + x) * 4
        if a[i] == b[i] && a[i + 1] == b[i + 1] { continue }
        if hypot(Double(x) - baton.x, Double(y) - baton.y) < 45 { continue }
        shadowPixels += 1
        try #require(hypot(Double(x) - center.x, Double(y) - center.y) < 60)
      }
    }
    #expect(shadowPixels > 20)
  }

  @Test func cancellingAWindupLeavesTheDialReady() throws {
    let pitch = try PracticePitch(appVersion: "test")
    for p in try armPoints(pitch.dial).prefix(12) {
      pitch.sample(p)
      try pitch.tick(dt)
    }
    try pitch.cancelInput()
    #expect(pitch.dial.phase == "idle" && !pitch.playing)
    for p in try armPoints(pitch.dial) {
      pitch.sample(p)
      try pitch.tick(dt)
    }
    pitch.sample(nil)
    try pitch.tick(dt)
    #expect(pitch.playing)
  }

  #if targetEnvironment(simulator)
    @Test func simulatorFrameBudget() throws {
      let scale = 2.0
      let pitch = try PracticePitch(appVersion: "test")
      let size = CGSize(width: 390, height: 844)
      let ctx = bitmap(Int(size.width * scale), Int(size.height * scale))
      ctx.scaleBy(x: scale, y: scale)
      for p in try armPoints(pitch.dial) {
        pitch.sample(p)
        try pitch.tick(dt)
      }
      pitch.sample(nil)
      let release = CFAbsoluteTimeGetCurrent()
      try pitch.tick(dt)
      let releaseMS = (CFAbsoluteTimeGetCurrent() - release) * 1000
      var update = [Double]()
      var total = [Double]()
      // (engine 1.7.0) the throw is computed a slice a frame: its frames in flight count
      var inFlight = 0
      for _ in 0..<2000 {
        guard pitch.inFlight || pitch.playback?.finished == false else { break }
        if pitch.inFlight { inFlight += 1 }
        let start = CFAbsoluteTimeGetCurrent()
        try pitch.tick(1 / 120)
        update.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
        PitchRenderer.draw(in: ctx, size: size, camera: pitch.camera, scene: pitch.scene)
        ctx.flush()
        total.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
      }
      #expect(total.count > 60)
      func distribution(_ values: [Double]) -> String {
        let s = values.sorted()
        return [0.5, 0.95, 0.99, 1].map { String(format: "%.3f", s[Int(Double(s.count - 1) * $0)]) }
          .joined(separator: "/")
      }
      print(
        "Pitch frames \(total.count) (\(inFlight) in flight), release ms \(releaseMS), update p50/p95/p99/max \(distribution(update)), update+\(scale)x raster \(distribution(total))"
      )
    }
  #endif
}

import CoreGraphics
import Foundation
import ImageIO
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

private func bitmap(_ w: Int, _ h: Int) -> CGContext {
  let ctx = CGContext(
    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.translateBy(x: 0, y: Double(h))
  ctx.scaleBy(x: 1, y: -1)
  return ctx
}
private struct Fixture: Decodable {
  let width, height: Int, camera: Camera
  var scene: PitchScene
}
private func fixture(_ name: String) throws -> Fixture {
  let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")!
  return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
}
private func bytes(_ ctx: CGContext) -> [UInt8] {
  let n = ctx.bytesPerRow * ctx.height
  return Array(UnsafeBufferPointer(start: ctx.data!.assumingMemoryBound(to: UInt8.self), count: n))
}
/// PITCH_RENDER_OUT=<dir> writes the picture for a look at it.
private func keep(_ ctx: CGContext, _ name: String) {
  #if os(macOS)
    guard let dir = ProcessInfo.processInfo.environment["PITCH_RENDER_OUT"], let image = ctx.makeImage()
    else { return }
    let dest = URL(fileURLWithPath: dir).appendingPathComponent(name + ".png")
    if let w = CGImageDestinationCreateWithURL(dest as CFURL, "public.png" as CFString, 1, nil) {
      CGImageDestinationAddImage(w, image, nil)
      CGImageDestinationFinalize(w)
    }
  #endif
}
private func render(_ f: Fixture, look: String?, effects: SceneEffects? = nil, time: Double = 0)
  -> CGContext
{
  let ctx = bitmap(f.width, f.height)
  PitchRenderer.draw(
    in: ctx, size: CGSize(width: f.width, height: f.height), camera: f.camera, scene: f.scene,
    look: look, effects: effects, time: time)
  return ctx
}

// ci-reads: PitchRenderer
struct SceneTests {
  // Ground and initial wood from engine 9247990, pointer match, scene night, seed 77. A buried root lifts the ground at (1.25, 7).
  /// The fire is decoration (Jamie, 2026-12-04): its light never moves and casts no
  /// shadow; only the flame's tip sways.
  @Test func theCampfireLightsNothingThatMoves() throws {
    struct Camping: Decodable { let ground: PitchGround, scene: PitchScene, camera: Camera }
    let url = try #require(Bundle.module.url(forResource: "camping", withExtension: "json", subdirectory: "Fixtures/ground"))
    let fixture = try JSONDecoder().decode(Camping.self, from: Data(contentsOf: url))
    var scene = fixture.scene
    scene.terrain = fixture.ground
    let size = CGSize(width: 960, height: 640)
    let a = scene.projection(size, fixture.camera)
    let light = a.campfireLight()
    #expect(light.x == -3.8 && light.y == 4)
    #expect(a.campfire(time: 0.3) != a.campfire(time: 0))
    scene.frameSide = "B"
    let b = scene.projection(size, fixture.camera)
    let lightB = b.campfireLight()
    #expect(lightB.x == 3.8 && lightB.y == 4)

    scene.frameSide = "A"
    let camera = FreeCam.lookAt(px: 2.8, py: -4.7, pz: 2.5, tx: 0, ty: 3.7, tz: 0, f: 280, cx: 200, cy: 120)
    let ctx = bitmap(960, 640)
    PitchRenderer.draw(in: ctx, size: size, camera: camera, scene: scene, look: "night", time: 0.3)
    keep(ctx, "camping-seed77")
    scene.frameSide = "B"
    scene.items = scene.items.map { item in
      var turned = item
      turned.x = -item.x
      turned.y = 8 - item.y
      (turned.qw, turned.qx, turned.qy, turned.qz) = (-item.qz, -item.qy, item.qx, item.qw)
      return turned
    }
    let back = bitmap(960, 640)
    PitchRenderer.draw(in: back, size: size, camera: camera, scene: scene, look: "night", time: 0.3)
    keep(back, "camping-seed77-b")
    // The bright inner flame is present in both views of the seeded clearing.
    for image in [ctx, back] {
      let pixels = bytes(image)
      #expect(stride(from: 0, to: pixels.count, by: 4).contains { i in
        pixels[i] == 255 && pixels[i + 1] == 231 && pixels[i + 2] == 161
      })
    }
  }

  /// Beach is uniform loose sand (engine 1.10.0): no footprints or craters to draw, the
  /// same drawing from either end.
  @Test func beachSeed77RenderedFromBothEnds() throws {
    struct Beach: Decodable { let ground: PitchGround, scene: PitchScene }
    let url = try #require(Bundle.module.url(forResource: "beach", withExtension: "json", subdirectory: "Fixtures/ground"))
    let fixture = try JSONDecoder().decode(Beach.self, from: Data(contentsOf: url))
    var scene = fixture.scene
    scene.terrain = fixture.ground
    let size = CGSize(width: 960, height: 640)
    let camera = FreeCam.lookAt(px: 0.1, py: -0.45, pz: 2.7, tx: 0, ty: 4.2, tz: 0, f: 290, cx: 200, cy: 120)
    for side in ["A", "B"] {
      scene.frameSide = side
      if side == "B" {
        scene.items = scene.items.map { item in
          var turned = item
          turned.x = -item.x
          turned.y = 8 - item.y
          (turned.qw, turned.qx, turned.qy, turned.qz) = (-item.qz, -item.qy, item.qx, item.qw)
          return turned
        }
      }
      let ctx = bitmap(960, 640)
      PitchRenderer.draw(in: ctx, size: size, camera: camera, scene: scene, look: "beach")
      keep(ctx, "beach-seed77-" + side)
      #expect(bytes(ctx).contains { $0 != 0 })
    }
  }

  @Test func sceneIds() {
    #expect(SceneID.shown(nil) == "day")
    #expect(SceneID.shown("day") == "day")
    #expect(SceneID.shown("night") == "night")
    #expect(SceneID.shown("neon") == "neon")
    #expect(SceneID.shown("sunset") == "day")
    #expect(SceneID.shown("Night") == "day")
  }

  /// The app's copy of the catalogue is the vendored engine's (`scenes()`): ids, names,
  /// surfaces, sets and flags, in its order.
  @Test func theCatalogueIsTheEnginesOwn() throws {
    let engine = try Engine(appVersion: "test")
    let c = try JSONNode.parse(engine.call("scenes"))
    let list = try #require(c["scenes"]?.items)
    #expect(list.count == SceneID.catalogue.count)
    for (e, mine) in zip(list, SceneID.catalogue) {
      #expect(e["id"]?.string == mine.id && e["name"]?.string == mine.name)
      #expect(e["group"]?.string == mine.group, "\(mine.id)")
      #expect(e["surfaces"]?.items.compactMap(\.string) == mine.surfaces.map(\.rawValue), "\(mine.id)")
      #expect(e["sets"]?.items.compactMap(\.string) == mine.sets, "\(mine.id)")
      #expect(e["dark"]?.bool == mine.dark && e["ring"]?.bool == mine.ring && e["mono"]?.bool == mine.mono, "\(mine.id)")
    }
    #expect(c["default"]?.string == "day" && SceneID.entry("sunset").id == "day")
  }

  /// The day, an unknown scene and no scene are the same picture, byte for byte.
  @Test(arguments: ["grass", "mid-match"])
  func unknownSceneIsTheDay(name: String) throws {
    let f = try fixture(name)
    let day = bytes(render(f, look: nil))
    #expect(bytes(render(f, look: "day")) == day)
    #expect(bytes(render(f, look: "sunset")) == day)
    var carried = f
    carried.scene.look = "sunset"
    #expect(bytes(render(carried, look: nil)) == day)
  }

  /// Each scene draws every surface, and differs from the day and from the other.
  @Test(arguments: ["grass", "sand", "snow", "mid-match", "plan"])
  func scenesDraw(name: String) throws {
    let f = try fixture(name)
    let day = bytes(render(f, look: "day"))
    let nightCtx = render(f, look: "night")
    let neonCtx = render(f, look: "neon")
    keep(nightCtx, name + "-night")
    keep(neonCtx, name + "-neon")
    let night = bytes(nightCtx)
    let neon = bytes(neonCtx)
    func share(_ a: [UInt8], _ b: [UInt8]) -> Double {
      var n = 0
      for i in stride(from: 0, to: a.count, by: 4) where a[i] != b[i] || a[i + 1] != b[i + 1] { n += 1 }
      return Double(n) / Double(a.count / 4)
    }
    #expect(share(day, night) > 0.5)
    #expect(share(day, neon) > 0.5)
    #expect(share(night, neon) > 0.5)
    // a scene's world is dark: most of the picture is under the day's darkest ground
    func meanLuma(_ a: [UInt8]) -> Double {
      var sum = 0.0
      for i in stride(from: 0, to: a.count, by: 4) {
        sum += 0.2126 * Double(a[i]) + 0.7152 * Double(a[i + 1]) + 0.0722 * Double(a[i + 2])
      }
      return sum / Double(a.count / 4)
    }
    if f.scene.surface != .snow { #expect(meanLuma(night) < meanLuma(day) * 0.6) }
    #expect(meanLuma(neon) < meanLuma(day) * 0.5)
  }

  @Test func theDayHasNoEffects() {
    #expect(SceneEffects(look: "day", reduced: false) == nil)
    #expect(SceneEffects(look: "sunset", reduced: false) == nil)
    #expect(SceneEffects(look: "night", reduced: true)?.look == "night")
    #expect(SceneEffects(look: "neon", reduced: false)?.look == "neon")
  }
}

@MainActor struct SceneEffectsTests {
  private let dt = 1.0 / 60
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

  /// One practice throw in `look`: the most dust alive at once, and whether the
  /// pieces come to rest where the day's do (a scene is a look only).
  private func throwIn(_ look: String, reduced: Bool, keepAs: String? = nil) throws -> (
    peak: Int, hash: String, settled: Bool
  ) {
    let pitch = try PracticePitch(appVersion: "test")
    pitch.useLook(look, reduced: reduced)
    for p in try armPoints(pitch.dial) {
      pitch.sample(p)
      try pitch.tick(dt)
    }
    pitch.sample(nil)
    try pitch.tick(dt)
    #expect(pitch.playing)
    var frames = 0
    let size = CGSize(width: 390, height: 844)
    while pitch.playing && frames < 2000 {
      try pitch.tick(dt)
      frames += 1
      if let keepAs, frames == 40 {
        let ctx = bitmap(390, 844)
        PitchRenderer.draw(
          in: ctx, size: size, camera: pitch.camera, scene: pitch.scene, look: look,
          effects: pitch.effects, time: pitch.lookTime, reduced: reduced)
        keep(ctx, keepAs)
      }
    }
    // the last dust settles while the next throw is aimed, then the display may sleep
    for _ in 0..<300 where pitch.wantsFrames { try pitch.tick(dt) }
    let rest = pitch.scene.items.map { "\($0.id) \($0.x) \($0.y) \($0.z) \($0.qw)" }.joined(separator: ";")
    return (pitch.effects?.peak ?? 0, rest, !(pitch.effects?.active ?? false))
  }

  @Test func effectsFollowTheThrowAndChangeNothing() throws {
    let day = try throwIn("day", reduced: false)
    let night = try throwIn("night", reduced: false, keepAs: "throw-night")
    let calm = try throwIn("night", reduced: true, keepAs: "throw-night-reduced")
    let neon = try throwIn("neon", reduced: false, keepAs: "throw-neon")
    #expect(day.peak == 0)
    #expect(night.peak > 20)
    #expect(calm.peak < night.peak / 2)
    #expect(neon.peak >= 0)
    #expect(night.hash == day.hash && neon.hash == day.hash && calm.hash == day.hash)
    #expect(night.settled && neon.settled && calm.settled)
  }

  /// Techno's rings: impacts are on, a throw's recording lists them, and a ring starts at
  /// each as the playback reaches its time, grows as it ages and fades; under Reduce
  /// Motion it holds its size. The pieces come to rest as anywhere (a look only).
  @Test(arguments: [false, true])
  func technoRingsAtEachImpact(reduced: Bool) throws {
    let pitch = try PracticePitch(appVersion: "test")
    try pitch.practice(scene: "neon")
    #expect(pitch.scene.surface == .grid)
    pitch.useLook("neon", reduced: reduced)
    #expect(pitch.effects?.rings == true)
    for p in try armPoints(pitch.dial) {
      pitch.sample(p)
      try pitch.tick(dt)
    }
    pitch.sample(nil)
    try pitch.tick(dt)
    try pitch.finishFlight()  // (engine 1.7.0) the sliced throw completed at once
    let impacts = try #require(pitch.playback?.recording.timeline.impacts)
    #expect(!impacts.isEmpty)
    // a light tap with each ring of any strength, in Techno only
    func taps(_ p: Playback) -> Int { p.feedback.filter { if case .impact = $0.cue.haptic { true } else { false } }.count }
    let rec = try #require(pitch.playback?.recording)
    #expect(taps(try #require(pitch.playback)) > 0)
    #expect(taps(Playback(rec)) == 0)
    var seen = Set<Double>()
    var radii: [Double: [Double]] = [:]
    var frames = 0
    var kept = false
    while pitch.playing && frames < 2000 {
      try pitch.tick(dt)
      frames += 1
      for l in pitch.effects?.impacts?.live ?? [] {
        seen.insert(l.impact.t)
        radii[l.impact.t, default: []].append(pitch.effects!.impacts!.ring(l).r)
      }
      if !reduced, !kept, let l = pitch.effects?.impacts?.live.first, l.age > 0.25 {
        kept = true
        let ctx = bitmap(390, 844)
        PitchRenderer.draw(
          in: ctx, size: CGSize(width: 390, height: 844), camera: pitch.camera, scene: pitch.scene, look: "neon",
          effects: pitch.effects, time: pitch.lookTime)
        keep(ctx, "throw-neon-rings")
      }
    }
    // every impact the throw showed rang
    #expect(seen.count == impacts.filter { $0.t <= pitch.playback?.recording.duration ?? .infinity }.count || seen.count == impacts.count)
    for (_, r) in radii where r.count > 2 {
      if reduced { #expect(r.min() == r.max()) } else { #expect(r.last! > r.first!) }
    }
  }

  @Test func marsDustUsesTheRecordingClock() throws {
    let impacts: [Recording.Impact] = [
      .init(t: 0.1, x: 0, y: 4, id: "b1", with: "kubb", thrown: false, speed: 0.8, strength: nil),
      .init(t: 0.85, x: 0, y: 5, id: "b2", with: "kubb", thrown: true, speed: 2, strength: nil),
    ]
    let rec = Recording(
      projectile: .init(id: "b2"), frameDt: 1 / 60, duration: 2, poseScale: 1, items: [], bodies: [],
      timeline: .init(bursts: [], touches: nil, contacts: nil, batonLanding: nil, impacts: impacts),
      result: .init(flag: nil, restText: nil, verdicts: nil, ruling: nil))
    let fx = try #require(SceneEffects(look: "mars", reduced: false))
    fx.watch(rec)
    fx.observe([], 0.72)
    #expect(fx.impacts?.live.map { $0.impact.t } == [0.1])
    fx.observe([], 0.99)
    #expect(fx.impacts?.live.map { $0.impact.t } == [0.85])
    let reduced = try #require(SceneEffects(look: "mars", reduced: true))
    reduced.watch(rec)
    reduced.observe([], 0.72)
    #expect(!reduced.active)
  }

  /// A ring's size follows how hard the piece came down; it fades over its life.
  @Test func aRingIsSizedByItsStrike() {
    let fx = Impacts(style: .ring, reduced: false, colors: (1, 2, 3, 4))
    func ring(_ speed: Double, age: Double) -> (r: Double, alpha: Double) {
      fx.ring(.init(impact: .init(t: 0, x: 0, y: 0, id: "b1", with: "kubb", thrown: false, speed: speed, strength: 0.2), age: age))
    }
    #expect(ring(3.8, age: 0.74).r > ring(1.0, age: 0.74).r)
    #expect(ring(1, age: 0).r == Impacts.Tune.ringFrom)
    #expect(ring(9, age: 0.75).r == Impacts.Tune.ringMax)
    #expect(ring(1, age: 0.6).alpha < ring(1, age: 0.1).alpha)
    #expect(fx.color(of: .init(t: 0, x: 0, y: 0, id: "a3", with: "kubb", thrown: false, speed: 1, strength: 0)) == 1)
    #expect(fx.color(of: .init(t: 0, x: 0, y: 0, id: "baton1", with: "baton", thrown: true, speed: 1, strength: 0)) == 4)
    #expect(fx.color(of: .init(t: 0, x: 0, y: 0, id: "king", with: "king", thrown: false, speed: 1, strength: 0)) == 3)
  }

  /// PITCH_SCENE_TIMING=1: each scene's draw of a practice throw at 3x, every
  /// frame into a phone-sized bitmap, timed (not in CI: it only prints).
  @Test(.enabled(if: ProcessInfo.processInfo.environment["PITCH_SCENE_TIMING"] != nil, "a measurement, on request"))
  func sceneDrawTiming() throws {
    for look in ["day", "night", "neon"] {
      let pitch = try PracticePitch(appVersion: "test")
      pitch.useLook(look, reduced: false)
      for p in try armPoints(pitch.dial) {
        pitch.sample(p)
        try pitch.tick(dt)
      }
      pitch.sample(nil)
      try pitch.tick(dt)
      let size = CGSize(width: 390, height: 844)
      let ctx = bitmap(1170, 2532)
      ctx.scaleBy(x: 3, y: 3)
      var ms: [Double] = []
      while pitch.playing && ms.count < 2000 {
        try pitch.tick(dt)
        let t0 = DispatchTime.now().uptimeNanoseconds
        PitchRenderer.draw(
          in: ctx, size: size, camera: pitch.camera, scene: pitch.scene, look: look,
          effects: pitch.effects, time: pitch.lookTime, reduced: false)
        ms.append(Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
      }
      let sorted = ms.sorted()
      let q = [0.5, 0.95, 1].map { String(format: "%.2f", sorted[Int(Double(sorted.count - 1) * $0)]) }
      print("scene timing \(look): \(ms.count) frames at 3x, p50/p95/max ms \(q.joined(separator: "/"))")
    }
  }

  /// The practice menu's Scene: a new practice in it, on the same surface.
  @Test func practiceTakesAScene() throws {
    let pitch = try PracticePitch(appVersion: "test")
    #expect(pitch.scene.look == "day")
    // the scene decides the ground (engine 0.14): Camping is grass, Techno the grid
    try pitch.practice(scene: "night", surface: .sand)
    #expect(pitch.scene.look == "night")
    #expect(pitch.scene.surface == .grass)
    try pitch.practice(scene: "neon")
    #expect(pitch.scene.look == "neon" && pitch.scene.surface == .grid)
    try pitch.practice(scene: "sunset")
    #expect(pitch.scene.look == "day")
    try pitch.practice()
    #expect(pitch.scene.look == "day")
  }

  @Test func aSkippedThrowDropsItsDust() throws {
    let pitch = try PracticePitch(appVersion: "test")
    pitch.useLook("night", reduced: false)
    for p in try armPoints(pitch.dial) {
      pitch.sample(p)
      try pitch.tick(dt)
    }
    pitch.sample(nil)
    try pitch.tick(dt)
    // Keep the same 30 frames regardless of how much CPU the flight gets on a busy Mac.
    for _ in 0..<30 { try pitch.tick(dt, budgetMs: 60_000) }
    try #require(pitch.playing && pitch.effects?.active == true)
    try pitch.skipPlayback()
    #expect(pitch.effects?.active == false)
    pitch.useLook("neon", reduced: false)
    #expect(pitch.effects?.look == "neon")
    pitch.useLook("sunset", reduced: false)
    #expect(pitch.effects == nil)
  }
}

struct SceneSkinTests {
  /// Every word a scene's controls show reads at 7:1 or better (WCAG AAA).
  @Test(arguments: ["night", "neon", "bw"])
  func textContrastIsSevenToOne(id: String) {
    let skin = SceneSkin.of(id)
    #expect(skin.id == id)
    for pair in skin.textPairs {
      let ratio = SkinPaint.contrast(pair.fg, pair.bg)
      #expect(ratio >= 7, "\(id) \(pair.name): \(ratio)")
    }
  }

  /// The closed plates and the rail's steps carry their own ground (web 3.1.30): their
  /// words read at 7:1 on it, laid over black or white grass alike.
  @Test(arguments: ["day", "night", "neon", "bw"])
  func thePlatesReadOnTheirOwnGround(id: String) {
    let skin = SceneSkin.of(id)
    let g = skin.lookPlate
    for under in [SkinPaint(0x000000), SkinPaint(0xffffff)] {
      let shown = SkinPaint(
        r: g.r * g.a + under.r * (1 - g.a), g: g.g * g.a + under.g * (1 - g.a), b: g.b * g.a + under.b * (1 - g.a))
      let ratio = SkinPaint.contrast(skin.lookPlateInk, shown)
      #expect(ratio >= 7, "\(id) over \(under): \(ratio)")
    }
    // THROW has an edge where its face is the ground's own colour
    #expect((skin.lookHintEdge != nil) == (id != "day"))
  }

  /// The status bar reads over every scene's sky (the 2026-11-22 review pictures: Black
  /// & White took the dark look, white type on its white sky): light where the sky is
  /// light, dark under Camping's and Techno's.
  @Test func theStatusBarReadsOverTheSky() {
    for id in ["day", "beach", "minnesota", "tournament", "bw"] { #expect(SceneSkin.of(id).light, "\(id)") }
    for id in ["night", "neon"] { #expect(!SceneSkin.of(id).light, "\(id)") }
  }

  @Test func theDayIsTheAppsOwn() {
    #expect(SceneSkin.of(nil) == .day)
    #expect(SceneSkin.of("sunset") == .day)
    #expect(SceneSkin.day.isDay && !SceneSkin.night.isDay)
    // the day's plates' insides as they were before scenes (the 1.0 system's baton;
    // its paper, for cards and plain buttons, is DesignTests')
    #expect(SceneSkin.day.baton == SkinPaint(r: 251 / 255, g: 246 / 255, b: 234 / 255))
    #expect(SkinPaint.contrast(SceneSkin.day.ink, SceneSkin.day.paper) >= 7)
    // the web's figures (docs/SCENES.md): ink on paper
    #expect(abs(SkinPaint.contrast(SceneSkin.night.ink, SceneSkin.night.paper) - 14.98) < 0.05)
    #expect(abs(SkinPaint.contrast(SceneSkin.neon.ink, SceneSkin.neon.paper) - 18.42) < 0.05)
    // the daylight scenes keep the day's controls
    for id in ["beach", "minnesota", "tournament"] { #expect(SceneSkin.of(id) == .day) }
  }

  /// Black & White's controls are black and white: every paint the skin has is pure black
  /// or pure white (the dimming's alpha aside, drawn as a checker), and the dimming is the
  /// checker.
  @Test func blackAndWhitesSkinIsOneBit() {
    let m = SceneSkin.of("bw")
    #expect(m == .mono && m.mono && !m.isDay)
    let all = Mirror(reflecting: m).children.compactMap { $0.value as? SkinPaint } + m.chip
    #expect(all.count > 40)
    for p in all { #expect((p.r == 0 && p.g == 0 && p.b == 0) || (p.r == 1 && p.g == 1 && p.b == 1), "\(p)") }
  }
}

/// The host's last lobby options, kept for the next pitch they host (the web's
/// `pitchOptions`): every option they pick, a scene only when it is a Scene row value,
/// and the scene kept before 0.5 (`pitch.hostScene`) carried over.
@Suite @MainActor struct HostOptionsTests {
  private func fresh() throws -> (UserDefaults, String) {
    let name = "host-options-\(UUID().uuidString)"
    return (try #require(UserDefaults(suiteName: name)), name)
  }

  @Test func onlyARowSceneIsKeptForTheNextPitch() throws {
    let (defaults, name) = try fresh()
    defer { defaults.removePersistentDomain(forName: name) }
    #expect(OnlinePitch.keptOptions(defaults).isEmpty)
    for v in ["day", "night", "neon"] {
      OnlinePitch.keep("scene", v, in: defaults)
      #expect(OnlinePitch.keptOptions(defaults) == ["scene": v])
    }
    OnlinePitch.keep("scene", "aurora", in: defaults)
    #expect(OnlinePitch.keptOptions(defaults).isEmpty)
  }

  @Test func everyPickIsKeptTogether() throws {
    let (defaults, name) = try fresh()
    defer { defaults.removePersistentDomain(forName: name) }
    OnlinePitch.keep("wind", "strong", in: defaults)
    OnlinePitch.keep("computer", "pro", in: defaults)
    OnlinePitch.keep("wind", "light", in: defaults)
    OnlinePitch.keep("scene", "night", in: defaults)
    #expect(
      OnlinePitch.keptOptions(defaults) == ["wind": "light", "computer": "pro", "scene": "night"])
  }

  /// A player who picked a scene as a host on 0.4 keeps it, and the old key goes once
  /// the new one is written.
  @Test func theOlderSceneIsCarriedOver() throws {
    let (defaults, name) = try fresh()
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set("neon", forKey: OnlinePitch.hostSceneKey)
    #expect(OnlinePitch.keptOptions(defaults) == ["scene": "neon"])
    OnlinePitch.keep("opening", "six", in: defaults)
    #expect(OnlinePitch.keptOptions(defaults) == ["scene": "neon", "opening": "six"])
    #expect(defaults.string(forKey: OnlinePitch.hostSceneKey) == nil)
  }
}

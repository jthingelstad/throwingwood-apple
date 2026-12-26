import CoreGraphics
import Foundation
import ImageIO
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// Every scene of the engine's catalogue drawn on a real pitch: the thrower's view upright
/// and on its side, the side view (ARC open) and the watcher's wide view.
/// `SCENE_LOOKS_OUT=<dir>` writes each picture (`<scene>-<view>.png`) for a look at it.
@MainActor struct SceneLooksTests {
  static let upright = CGSize(width: 390, height: 844), side = CGSize(width: 844, height: 390)

  static func picture(_ size: CGSize, scale: Double = 2, _ draw: (CGContext) -> Void) -> CGContext {
    let w = Int(size.width * scale), h = Int(size.height * scale)
    let ctx = CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: Double(h))
    ctx.scaleBy(x: scale, y: -scale)
    draw(ctx)
    return ctx
  }
  static func keep(_ ctx: CGContext, _ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["SCENE_LOOKS_OUT"], let image = ctx.makeImage() else { return }
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let dest = URL(fileURLWithPath: dir).appendingPathComponent(name + ".png")
    if let w = CGImageDestinationCreateWithURL(dest as CFURL, "public.png" as CFString, 1, nil) {
      CGImageDestinationAddImage(w, image, nil)
      CGImageDestinationFinalize(w)
    }
  }
  static func pixels(_ ctx: CGContext) -> [UInt8] {
    Array(UnsafeBufferPointer(start: ctx.data!.assumingMemoryBound(to: UInt8.self), count: ctx.bytesPerRow * ctx.height))
  }

  /// A match in `scene` with its first hand-off closed, at the aim.
  static func match(_ scene: String, surface: String? = nil) throws -> PitchSession {
    let app = try PitchSession(appVersion: "test")
    var chosen = app.options.choosing(scene: scene, app.options.withoutTogo)
    if let surface { chosen["surface"] = surface }
    try app.startSolo(name: "Mighty Maple", selections: chosen, save: nil)
    app.dismissHandoff()
    return app
  }

  static func draw(_ app: PitchSession, _ size: CGSize, look: String? = nil) -> CGContext {
    picture(size) { ctx in
      PitchRenderer.draw(
        in: ctx, size: size, camera: app.shownCamera, scene: app.scene, look: look ?? app.scene.look,
        effects: app.effects, time: app.lookTime)
    }
  }

  /// Paint the fallback floor with two different stripe colours. Only mown tournament
  /// grass can use either colour. Court has its own separate two-tone paint.
  @Test(arguments: [
    ("day", Surface.grass), ("day", .sand), ("beach", .sand), ("snow", .snow),
    ("minnesota", .snow), ("tournament", .grass), ("tournament", .sand),
  ])
  func onlyTournamentGrassHasMownRows(_ example: (String, Surface)) {
    let (id, surface) = example
    let scene = PitchScene(surface: surface, set: SceneID.kubbs(of: id), items: [], look: id)
    let size = CGSize(width: 400, height: 240)
    let projection = scene.projection(size, PitchScene.postcard)
    func paint(_ stripe: Int) -> [UInt8] {
      var colors = GroundColors(scene.surface)
      colors.stripe = stripe
      return Self.pixels(Self.picture(size, scale: 1) { ctx in
        Painter(ctx: ctx, projection: projection).ground(scene, colors: colors)
      })
    }
    #expect((paint(0xff00ff) != paint(0x00ffff)) == (id == "tournament" && surface == .grass))
  }

  @Test func beachShoreStaysBeyondTheSameBaseline() throws {
    let paint = try #require(DayPaint.beach)
    let sea = paint("sea.near")
    // A solo match randomizes its pitch. Hold the ground and the sight line
    // fixed so only the end from which we look can change the sea.
    let beach = PitchScene(surface: .sand, set: SceneID.kubbs(of: "beach"), items: [], look: "beach")
    let size = Self.side
    func shorePixels(_ frame: String) -> Int {
      var scene = beach
      scene.frameSide = frame
      let ctx = Self.picture(size, scale: 1) { ctx in
        PitchRenderer.draw(in: ctx, size: size, camera: PitchScene.postcard, scene: scene, look: "beach",
          time: 0, reduced: true)
      }
      Self.keep(ctx, "beach-shore-" + frame)
      let pixels = Self.pixels(ctx)
      return stride(from: 0, to: pixels.count, by: 4).filter {
        // The postcard looks past the far baseline to the sea.
        Int(pixels[$0]) << 16 | Int(pixels[$0 + 1]) << 8 | Int(pixels[$0 + 2]) == sea
      }.count
    }
    #expect(shorePixels("A") > 100)
    #expect(shorePixels("B") == 0)
  }

  @Test func snowBreathMovesWithTheThrowerAndRespectsReducedMotion() throws {
    let app = try Self.match("snow")
    let size = Self.upright
    func draw(time: Double, stance: Bool, reduced: Bool = false) -> [UInt8] {
      var scene = app.scene
      if !stance { scene.thrower = nil }
      let ctx = Self.picture(size, scale: 1) { ctx in
        PitchRenderer.draw(in: ctx, size: size, camera: app.shownCamera, scene: scene, look: "snow",
          time: time, reduced: reduced)
      }
      if stance && !reduced { Self.keep(ctx, "snow-breath-\(time)") }
      return Self.pixels(ctx)
    }
    // At each time both frames carry identical flakes. The thrower's ground
    // mark is present at both times. Count pixels that only the exhale changes.
    let exhale = draw(time: 0.72, stance: true), background = draw(time: 0.72, stance: false)
    let pause = draw(time: 2, stance: true), ground = draw(time: 2, stance: false)
    var changed = 0
    for i in stride(from: 0, to: exhale.count, by: 4) {
      if exhale[i] != background[i] && pause[i] == ground[i] { changed += 1 }
    }
    #expect(changed > 30)
    #expect(draw(time: 0.72, stance: true, reduced: true) == draw(time: 2, stance: true, reduced: true))
  }

  @Test func snowWindMovesFlakesAndRespectsReducedMotion() throws {
    let app = try Self.match("snow")
    func draw(_ wind: Double, reduced: Bool, exhale: Bool) throws -> [UInt8] {
      var scene = app.scene
      scene.weatherWind = V2(wind, 0)
      if !exhale { scene.thrower = nil }
      let fx = try #require(SceneEffects(look: "snow", reduced: reduced))
      let size = Self.upright
      _ = fx.snowOffset(time: 0.62, crosswind: 0)
      return Self.pixels(Self.picture(size, scale: 1) { ctx in
        PitchRenderer.draw(in: ctx, size: size, camera: app.shownCamera, scene: scene, look: "snow",
          effects: fx, time: 0.72, reduced: reduced)
      })
    }
    let east = try draw(4, reduced: false, exhale: false)
    let west = try draw(-4, reduced: false, exhale: false)
    #expect(east != west)
    let stillEast = try draw(4, reduced: true, exhale: true)
    let stillWest = try draw(-4, reduced: true, exhale: true)
    #expect(stillEast == stillWest)
    let fx = try #require(SceneEffects(look: "snow", reduced: false))
    _ = fx.snowOffset(time: 0, crosswind: 0)
    let first = fx.snowOffset(time: 0.1, crosswind: 4)
    #expect(abs(first - 0.0128) < 1e-8)
    #expect(fx.snowOffset(time: 0.1, crosswind: -4) == first)
    #expect(abs(fx.snowOffset(time: 0.2, crosswind: -4)) < 1e-8)
  }

  /// Across the former mowing boundary, this far corner of Camping is outside
  /// the campfire's light and away from the real pitch lines.
  @Test func campingClearingHasOneGroundColour() {
    let scene = PitchScene(surface: .grass, set: "classic", items: [], look: "night")
    let size = CGSize(width: 400, height: 240)
    let camera = FreeCam.lookAt(px: 1.5, py: 6, pz: 1, tx: 1.5, ty: 7, tz: 0, f: 300, cx: 200, cy: 120)
    let ctx = Self.picture(size, scale: 1) { ctx in
      PitchRenderer.draw(in: ctx, size: size, camera: camera, scene: scene)
    }
    let pixels = Self.pixels(ctx)
    let floor = Night.ground(.grass).pitch
    for x in [180, 220] {
      let offset = ctx.bytesPerRow * 120 + x * 4
      #expect(Array(pixels[offset..<offset + 3]) == [UInt8(floor >> 16), UInt8((floor >> 8) & 255), UInt8(floor & 255)])
    }
  }

  /// Each scene's views, kept for review; each differs from the day's.
  @Test(arguments: SceneID.catalogue.map(\.id))
  func everySceneDrawsEveryView(scene: String) throws {
    let app = try Self.match(scene)
    #expect(app.scene.look == scene)
    let aim = Self.draw(app, Self.upright)
    let wide = Self.draw(app, Self.side)
    Self.keep(aim, "\(scene)-aim")
    Self.keep(wide, "\(scene)-aim-landscape")
    if scene != "day" {
      let day = Self.pixels(Self.draw(app, Self.upright, look: "day"))
      let mine = Self.pixels(aim)
      var differ = 0
      for i in stride(from: 0, to: mine.count, by: 4) where mine[i] != day[i] || mine[i + 1] != day[i + 1] { differ += 1 }
      #expect(Double(differ) / Double(mine.count / 4) > 0.2, "\(scene) looks like the day")
    }
    try app.togglePlan()
    for _ in 0..<60 { try app.tick(1.0 / 60) }
    Self.keep(Self.draw(app, Self.upright), "\(scene)-side")
    try app.togglePlan()
    for _ in 0..<60 { try app.tick(1.0 / 60) }
    #expect(try app.watchWide(size: Self.side, safe: ScreenInsets()))
    Self.keep(Self.draw(app, Self.side), "\(scene)-wide")
  }

  /// Black & White draws every pixel pure black or pure white, on the one surface it
  /// allows (grass alone from engine 1.10.0).
  @Test(arguments: ["grass"])
  func blackAndWhiteIsOneBit(surface: String) throws {
    let app = try Self.match("bw", surface: surface)
    #expect(app.scene.surface.rawValue == surface)
    let ctx = Self.draw(app, Self.upright)
    Self.keep(ctx, "bw-\(surface)")
    let px = Self.pixels(ctx)
    Self.expectBlackAndWhite(px)
  }

  /// Black & White: no colour anywhere, and grey only where a piece's edge is smoothed
  /// over the 1-bit world, as on the web.
  nonisolated static func expectBlackAndWhite(_ px: [UInt8], _ at: SourceLocation = #_sourceLocation) {
    var grey = 0, coloured = 0, all = 0
    for i in stride(from: 0, to: px.count, by: 4) where px[i + 3] == 255 {
      all += 1
      if px[i] != px[i + 1] || px[i + 1] != px[i + 2] { coloured += 1 }
      if px[i] != 0 && px[i] != 255 { grey += 1 }
    }
    #expect(coloured == 0, sourceLocation: at)
    #expect(all > 0 && grey * 20 < all, "\(grey) of \(all) pixels neither black nor white", sourceLocation: at)
  }

  /// Every daylight scene's ground is the engine's (`wood.palette`, the web's colours:
  /// Jamie, 2026-12-04, "engine keeps the web's colours for every scene"), so the lines
  /// are the web's too: Beach's white on the sand (1.4:1), Snow's blue on the snow (4.1:1),
  /// the Tournament's white on its grass (3.1:1, 2.6:1 on the stripes). Before 1.13.7 this
  /// app kept its own, with every line at 3:1 or more.
  @Test func theGroundIsTheEnginesPalette() throws {
    for look in Daylit.looks.sorted() {
      let e = SceneID.entry(look)
      let g = Daylit.ground(look, e.surface)
      let id = ScenePalette.id(look)
      let p = try #require(ScenePalette.grounds[id], "\(id) not in wood.palette")
      for (key, value) in [
        ("pitch", g.pitch), ("rough", g.rough), ("speck", g.speck), ("sky", g.sky), ("haze", g.haze),
        ("line", g.line),
      ] {
        #expect(p[key] == value, "\(look) \(key)")
      }
    }
    #expect(ScenePalette.grounds["tournament"]?["stripe"] == Daylit.ground("tournament", .grass).stripe)
    // the plain surfaces read the scene that owns them
    #expect(GroundColors(.grass).pitch == ScenePalette.grounds["day"]?["pitch"])
    #expect(GroundColors(.foam).rough == ScenePalette.grounds["court"]?["rough"])
    #expect(GroundColors(.regolith).sky == ScenePalette.grounds["mars"]?["sky"])
  }

  /// The tournament's neighbours are drawn from their data alone: other pieces, another
  /// picture.
  @Test func theNeighboursAreData() throws {
    let app = try Self.match("tournament")
    #expect(try app.watchWide(size: Self.side, safe: ScreenInsets()))
    func draw(_ list: [NeighbourPitch]) -> [UInt8] {
      Self.pixels(Self.picture(Self.side) { ctx in
        let p = Painter(ctx: ctx, projection: app.scene.projection(Self.side, app.shownCamera))
        p.neighbours(list, marker: Tournament.marker(turned: false))
      })
    }
    let fixed = Tournament.neighbours
    var moved = fixed
    moved[0] = NeighbourPitch(number: fixed[0].number, dx: fixed[0].dx, dy: fixed[0].dy, pieces: Array(fixed[0].pieces.prefix(6)))
    #expect(draw(fixed) != draw(moved))
    #expect(draw(fixed) == draw(fixed))
  }
}

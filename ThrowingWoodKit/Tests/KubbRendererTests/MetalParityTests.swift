import CoreGraphics
import Foundation
import ImageIO
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// The GPU's picture of the pitch beside Core Graphics' of the very same calls: every scene,
/// upright and on its side, close and wide, and each mode's own place.
/// `METAL_PARITY_OUT=<folder>` keeps each pair (`<name>-cg.png`, `<name>-metal.png`) and what
/// differs (`<name>-diff.png`), and prints how much.
@MainActor @Suite(.enabled(if: MetalPitch.wanted, "this machine has no GPU to draw with")) struct MetalParityTests {
  /// How unlike two pictures are: the mean difference of a channel (of 255), and the share of
  /// pixels unlike by more than an edge's own softening.
  struct Unlike { var mean = 0.0, share = 0.0 }

  static func compare(_ name: String, _ size: CGSize, scale: CGFloat = 2, _ paint: @escaping (PitchCanvas) -> Void) throws -> Unlike {
    let old = SceneLooksTests.picture(size, scale: Double(scale)) { paint($0) }
    let image = try #require(MetalPitch.image(size: size, scale: scale, paint))
    #expect(image.width == old.width && image.height == old.height)
    let new = SceneLooksTests.picture(size, scale: Double(scale)) { ctx in
      ctx.saveGState()
      ctx.concatenate(ctx.ctm.inverted())
      ctx.interpolationQuality = .none
      ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
      ctx.restoreGState()
    }
    let a = SceneLooksTests.pixels(old), b = SceneLooksTests.pixels(new), w = old.width, h = old.height
    // a hard edge may fall half a pixel to either side: a pixel counts only where none of
    // its neighbours in the other picture is like it
    var total = 0, far = 0
    var diff = [UInt8](repeating: 0, count: a.count)
    func off(_ i: Int, _ j: Int) -> Int { max(abs(Int(a[i]) - Int(b[j])), abs(Int(a[i + 1]) - Int(b[j + 1])), abs(Int(a[i + 2]) - Int(b[j + 2]))) }
    for y in 0..<h {
      for x in 0..<w {
        let i = (y * w + x) * 4
        total += abs(Int(a[i]) - Int(b[i])) + abs(Int(a[i + 1]) - Int(b[i + 1])) + abs(Int(a[i + 2]) - Int(b[i + 2]))
        var least = off(i, i)
        if least > 24 {
          for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)]
          where x + dx >= 0 && x + dx < w && y + dy >= 0 && y + dy < h {
            least = min(least, off(i, ((y + dy) * w + x + dx) * 4))
          }
        }
        if least > 24 { far += 1 }
        diff[i] = UInt8(min(255, least * 4))
        diff[i + 3] = 255
      }
    }
    let out = Unlike(mean: Double(total) / Double(w * h * 3), share: Double(far) / Double(w * h))
    if let dir = ProcessInfo.processInfo.environment["METAL_PARITY_OUT"] {
      keep(old.makeImage(), dir, name + "-cg")
      keep(image, dir, name + "-metal")
      let changed = diff.withUnsafeMutableBytes { p in
        CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
      }
      keep(changed, dir, name + "-diff")
      print(String(format: "parity %@: mean %.2f, unlike %.3f%%", name, out.mean, out.share * 100))
    }
    return out
  }
  private static func keep(_ image: CGImage?, _ dir: String, _ name: String) {
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let url = URL(fileURLWithPath: dir).appendingPathComponent(name + ".png")
    guard let image, let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(file, image, nil)
    CGImageDestinationFinalize(file)
  }
  private func same(_ name: String, _ size: CGSize, scale: CGFloat = 2, mean: Double = 2, share: Double = 0.004, _ paint: @escaping (PitchCanvas) -> Void) throws {
    let d = try Self.compare(name, size, scale: scale, paint)
    #expect(d.mean < mean && d.share < share, "\(name): \(d)")
  }

  @Test(arguments: SceneID.catalogue.map(\.id) + ["minnesota"])
  func everySceneLooksTheSame(scene: String) throws {
    let app = try SceneLooksTests.match(scene == "minnesota" ? "snow" : scene)
    app.useLook(scene, reduced: false)
    let up = SceneLooksTests.upright, side = SceneLooksTests.side
    func look(_ size: CGSize) -> (PitchCanvas) -> Void {
      let camera = app.shownCamera, s = app.scene, effects = app.effects
      return { PitchRenderer.draw(in: $0, size: size, camera: camera, scene: s, look: scene, effects: effects, time: 1.3, scenery: true) }
    }
    try same("\(scene)-aim", up, look(up))
    try same("\(scene)-aim-side", side, look(side))
    try app.togglePlan()
    for _ in 0..<60 { try app.tick(1.0 / 60) }
    try same("\(scene)-plan", up, look(up))
    try app.togglePlan()
    for _ in 0..<60 { try app.tick(1.0 / 60) }
    #expect(try app.watchWide(size: side, safe: ScreenInsets()))
    try same("\(scene)-wide-side", side, look(side))
    #expect(try app.watchWide(size: up, safe: ScreenInsets()))
    try same("\(scene)-wide", up, look(up))
  }

  @Test(arguments: [HandGame.Mode.baseball, .power, .kingrace, .many])
  func everyModesPlaceLooksTheSame(mode: HandGame.Mode) throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer {
      defaults.removePersistentDomain(forName: suite)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try game.begin(.init(mode: mode, seed: 7))
    // a race's opponents throw, and send kubbs
    for i in 0..<(mode.racing ? 900 : 30) { try game.tick(dt: 1.0 / 30, at: Double(i) / 30) }
    let scene = game.picture(selected: mode, aiming: true), camera = game.board.shownCamera, effects = game.board.effects
    for (name, size) in [("up", SceneLooksTests.upright), ("side", SceneLooksTests.side)] {
      try same("\(mode.rawValue)-\(name)", size) {
        PitchRenderer.draw(in: $0, size: size, camera: camera, scene: scene, effects: effects, time: 1.3, scenery: true)
        scene.drawMap(in: $0, rect: CGRect(x: size.width - 90, y: 90, width: 70, height: 112))
      }
    }
    // eight lanes on a television, one picture
    if mode == .many {
      let size = CGSize(width: 1920, height: 1080), rects = PitchLane.grid(8, in: size, gap: 6)
      #expect(rects.count == 8 && rects[4].minX == 0 && rects[4].minY > 0)
      // (at one pixel a point thin lines are most of a small lane)
      try same("many-lanes", size, scale: 1, share: 0.01) { c in
        PitchRenderer.draw(in: c, lanes: rects.map { PitchLane($0, camera: camera, scene: scene, effects: effects, time: 1.3) })
      }
    }
    try game.close()
  }

  /// A baton in the air and the bursts and dust where it lands.
  @Test(arguments: ["day", "night", "neon", "bw", "mars"])
  func aThrowLooksTheSame(scene: String) throws {
    let app = try PitchSession(appVersion: "test")
    try app.restore(try SliceTests.groupOfFive(), save: nil)
    app.dismissHandoff()
    app.useLook(scene, reduced: false)
    try app.replan("setTarget", #"{"x":1.75,"y":4.45,"snap":true}"#)
    let points = try SliceTests.armPoints(app.dial), size = SceneLooksTests.upright
    var n = 0
    for p in points { app.sample(p); try app.tick(1.0 / 60) }
    app.sample(nil)
    for _ in 0..<400 {
      try app.tick(1.0 / 60)
      if n > 0, !app.playing { break }
      if app.playing { n += 1 }
      if n % 30 == 15 {
        let camera = app.shownCamera, s = app.scene, effects = app.effects, time = app.lookTime
        try same("\(scene)-throw-\(n)", size) { c in
          PitchRenderer.draw(in: c, size: size, camera: camera, scene: s, look: scene, effects: effects, time: time, scenery: true)
        }
      }
    }
    #expect(n > 20)
  }

  /// A count's number grows until it is larger than the screen. One letter filling the screen is
  /// stretched from a smaller picture (MetalCanvas.picture), so its edges are softer.
  @Test(arguments: [0.4, 1, 1.7, 3.3, 12])
  func aGrowingWordLooksTheSame(times: Double) throws {
    let word = CanvasLine("GO!", size: 90, CGColor(red: 1, green: 0.8, blue: 0.2, alpha: 1), edge: (CGColor(gray: 0, alpha: 1), 8))
    try same("word-\(times)", CGSize(width: 402, height: 874), mean: times > 10 ? 3.5 : 2, share: times > 10 ? 0.03 : 0.01) { c in
      c.setFillColor(CGColor(red: 0.3, green: 0.6, blue: 0.3, alpha: 1))
      c.fill(CGRect(x: 0, y: 0, width: 402, height: 874))
      c.translateBy(x: 201, y: 437)
      c.scaleBy(x: times, y: -times)
      word.draw(in: c, at: CGPoint(x: -word.width / 2, y: -word.capHeight / 2))
    }
  }

  @Test func theHandLooksTheSame() throws {
    let size = CGSize(width: 390, height: 400), place = HandOverlay.Place(x: 195, y: 200, k: 1)
    let dial = try PracticePitch(appVersion: "test").dial
    for (piece, k) in [(HandOverlay.Piece.baton, "baton"), (.kubb, "kubb")] {
      for mono in [false, true] {
        var hand = try #require(HandThrow(dial: dial))
        #expect(hand.press(.space, at: 1) == .started)
        for t in [1.1, 1.6] {
          let frame = try #require(hand.frame(at: t))
          try same("hand-\(k)\(mono ? "-bw" : "")-\(t)", size) { c in
            c.setFillColor(CGColor(srgbRed: 0.4, green: 0.6, blue: 0.3, alpha: 1))
            c.fill(CGRect(origin: .zero, size: size))
            HandOverlay.draw(in: c, at: place, pose: .swinging(frame), piece: piece, words: .init(languages: ["en"]), mono: mono)
          }
        }
      }
    }
    for (name, mono) in [("colour", false), ("bw", true)] {
      for since in [0.02, 0.05, 0.12] {
        try same("hand-\(name)-\(since)", size) { c in
          c.setFillColor(CGColor(srgbRed: 0.4, green: 0.6, blue: 0.3, alpha: 1))
          c.fill(CGRect(origin: .zero, size: size))
          HandOverlay.draw(in: c, at: place, pose: .thrown(stop: 40, since: since), piece: .baton, words: .init(languages: ["en"]), mono: mono)
        }
      }
    }
  }
}

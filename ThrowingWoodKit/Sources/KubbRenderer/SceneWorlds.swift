import CoreGraphics
import Foundation
import simd

// The daylight scenes (Beach, Minnesota, Tournament) and Black & White, in the game's flat
// cartoon style: the day's pitch and pieces under each scene's own ground, sky and
// scenery. The scenery stands off the pitch (outside |x| 3.5 or past y 10.5), so it never
// hides a piece or the ground a throw lands on, and is drawn before the pieces.

/// The daylight scenes' colours and scenery.
enum Daylit {
  static let looks: Set<String> = ["beach", "minnesota", "snow", "tournament"]

  /// The ground in each, from the engine's palette (ScenePalette: the web's colours, Jamie
  /// 2026-12-04): Beach's sand, Snow's packed snow with blue lines, the Tournament's mown
  /// grass with its stripes. A daylight scene on sand or snow takes that scene's ground.
  /// The values below are only what the engine does not answer (the stripes, a missing
  /// engine).
  static func ground(_ look: String, _ s: Surface) -> GroundColors {
    let (id, own): (String, GroundColors) =
      switch (look, s) {
      case ("beach", _), (_, .sand):
        ("beach", GroundColors(
          pitch: 0xe6c88c, stripe: 0xedd39c, rough: 0xf4e3b9, speck: 0xcfae72, sky: 0x9fd8f0, haze: 0xdff1f6,
          line: 0x24507a))
      case ("minnesota", _), ("snow", _), (_, .snow):
        ("snow", GroundColors(
          pitch: 0xf2f6fb, stripe: 0xfbfdff, rough: 0xdce6f1, speck: 0xb4c5da, sky: 0xc9d7e6, haze: 0xe8eff6,
          line: 0x2f6db5))
      default:
        ("tournament", GroundColors(
          pitch: 0x579a35, stripe: 0x5fa43c, rough: 0x4c8c30, speck: 0x3a7124, sky: 0xa9d6f2, haze: 0xcfe6d4,
          line: 0xffffff))
      }
    return ScenePalette.ground(id, fallback: own) ?? own
  }
}

/// A neighbouring pitch at a tournament: where it is (its own frame's origin in this
/// pitch's frame) and its pieces in its own frame, as data. Fixed (`Tournament.neighbours`)
/// under Reduce Motion and until the live field answers; live from engine 0.15.1
/// (`TournamentNeighbours`, Neighbours.swift), when only the data changes
/// (`Painter.neighbours`).
struct NeighbourPitch {
  let number: Int
  let dx, dy: Double
  /// The pieces in the neighbour's own frame (x across, y along, as this pitch's).
  let pieces: [Piece]
}

enum Tournament {
  /// The ring of eight round the player's, numbered as the live field's (the web's
  /// NEIGHBOURS): each in mid-match, some base kubbs down.
  static let neighbours: [NeighbourPitch] = [
    (-8.0, 0.0, ["b1", "b3"]), (8, 0, ["a2"]), (0, -12, ["b0", "b2", "b4"]), (0, 12, []), (-8, -12, ["a1"]),
    (-8, 12, ["b2", "b4"]), (8, -12, ["a4"]), (8, 12, ["a2", "b3"]),
  ].enumerated().map { i, n in
    NeighbourPitch(number: i + 2, dx: n.0, dy: n.1, pieces: Court.standardPieces(i + 1, n.2))
  }
  static let turnedNeighbours = neighbours.map { n in
    NeighbourPitch(number: n.number, dx: -n.dx, dy: -n.dy, pieces: n.pieces.map(NeighbourField.halfTurned))
  }

  /// The same marked corner in either team's frame, just outside both boundary lines.
  static func marker(turned: Bool) -> V3 {
    turned ? V3(-2.85, -0.35, 0) : V3(2.85, 8.35, 0)
  }
}

/// Black & White: the Playdate's 1-bit look (throwingwood-playdate's render/world.lua).
enum Mono {
  /// Pure black or pure white by lightness.
  static func of(_ rgb: Int) -> Int {
    let r = Double(rgb >> 16 & 255), g = Double(rgb >> 8 & 255), b = Double(rgb & 255)
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255 >= 0.5 ? 0xffffff : 0x000000
  }
  /// Each surface's rough, 8 rows of 8 bits (1 white, 0 black): grass tufts, sand
  /// a fine stipple, snow a sparse sprinkle on white (the web's mono.js PATTERNS).
  static let rough: [Surface: [UInt8]] = [
    .grass: [0xFF, 0xDD, 0xFF, 0xFF, 0xFF, 0x77, 0xFF, 0xFF],
    .sand: [0x7F, 0xFF, 0xF7, 0xFF, 0xBF, 0xFF, 0xFB, 0xFF],
    .snow: [0xFF, 0xFF, 0xFF, 0xEF, 0xFF, 0xFF, 0xFF, 0xFF],
    .grid: [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF],
  ]
  nonisolated(unsafe) private static var images: [[UInt8]: CGImage] = [:]
  private static let lock = NSLock()
  /// The pattern as an 8 x 8 image, white where a bit is set and clear where it is not
  /// (`opaque`: black there).
  static func image(_ bits: [UInt8], opaque: Bool = true) -> CGImage? {
    let key = bits + [opaque ? 1 : 0]
    lock.lock()
    defer { lock.unlock() }
    if let i = images[key] { return i }
    var px = [UInt8](repeating: 0, count: 64 * 4)
    for y in 0..<8 {
      for x in 0..<8 {
        let white = bits[y] >> (7 - x) & 1 == 1
        let i = (y * 8 + x) * 4
        if white {
          px[i] = 255; px[i + 1] = 255; px[i + 2] = 255; px[i + 3] = opaque ? 255 : 0
        } else {
          px[i + 3] = 255
        }
      }
    }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(
        data: &px, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
      let image = ctx.makeImage()
    else { return nil }
    images[key] = image
    return image
  }
}

extension Painter {
  // ---------- scenery helpers ----------

  /// m: scenery nearer the eye than this is not drawn.
  static let sceneryNear = 2.6

  /// Draws `body` standing on the ground at `p`, facing the eye, in metres with y up
  /// (one unit a metre at that depth), turned with the camera's roll. `u` is points per
  /// metre there, for line widths.
  func billboard(_ p: V3, _ body: (_ u: Double) -> Void) {
    let v = projection.view(p)
    // scenery the camera has come right up to (the impact camera's close shots) is left
    // out rather than filling the screen
    guard v.z > Self.sceneryNear else { return }
    let up = projection.view(p + V3(0, 0, 1))
    guard up.z > 0.05 else { return }
    let base = projection.screen(v)
    let top = projection.screen(up)
    let u = unit(v.z)
    guard u > 0.8 else { return }
    ctx.saveGState()
    ctx.translateBy(x: base.x, y: base.y)
    ctx.rotate(by: atan2(top.x - base.x, base.y - top.y))
    ctx.scaleBy(x: u, y: -u)
    body(u)
    ctx.restoreGState()
  }

  /// A shape in billboard metres, filled and outlined in ink `w` points wide.
  func cutout(_ points: [CGPoint], _ rgb: Int, _ u: Double, w: Double = 1.6) {
    let shape = path(points)
    fill(shape, rgb)
    stroke(shape, ink, w / u)
  }

  /// Scenery drawn far to near (each item's ground point and its drawing).
  func scenery(_ items: [(at: V3, draw: () -> Void)]) {
    let eye = projection.c.eye
    let f = projection.c.forward
    for item in items.sorted(by: { dot($0.at - eye, f) > dot($1.at - eye, f) }) { item.draw() }
  }

  /// The sky's gradient from the top of the screen to the horizon's lower end.
  func skyGradient(_ left: CGPoint, _ right: CGPoint, _ stops: [(t: Double, rgb: Int, a: Double)]) {
    let low = max(left.y, right.y)
    guard low > 0 else { return }
    let box = CGRect(x: -2, y: -2, width: projection.size.width + 4, height: min(projection.size.height, low) + 2)
    rowGradient(box, from: min(0, low - projection.size.height), to: low, stops)
  }

  // ---------- the daylight scenes ----------

  func daylit(
    _ scene: PitchScene, look: String, effects: SceneEffects?, time: Double, still: Bool, live: LiveNeighbours? = nil,
    scenery: Bool = false
  ) {
    let g = Daylit.ground(look, scene.surface)
    let turnedCoast = look == "beach" && scene.neighboursTurned
    let coast = turnedCoast ? Painter(ctx: ctx, projection: projection.fromOtherEnd, mono: mono) : self
    let drySandEnd = BeachTune.shore - 1.2
    let drySand = turnedCoast ? (8 - drySandEnd)...400 : -400...drySandEnd
    ground(
      scene, colors: g,
      sky: { l, r in
        switch look {
        case "beach": if let p = DayPaint.beach { coast.daySky(l, r, p, sun: BeachTune.sun) }
        case "tournament": if let p = DayPaint.tournament { daySky(l, r, p, sun: nil) }
        default: if let p = DayPaint.snow { daySky(l, r, p, sun: SnowTune.sun) }
        }
      },
      beyond: { if look == "beach", let p = DayPaint.beach { coast.beachSea(p) } },
      specksBetween: look == "beach" ? drySand : nil)
    switch look {
    case "beach":
      if scenery { coast.gulls(time: time) }
      if let p = DayPaint.beach { coast.beachThings(p, more: scenery) }
    case "minnesota", "snow":
      if scenery { winterHouses(time: time) }
      if let p = DayPaint.snow { snowThings(p, more: scenery) }
    default:
      if scenery { clubsAround(time: time) }
      if let p = DayPaint.tournament { clubTent(p) }
      let turned = scene.neighboursTurned
      let field = live?.pitches ?? (turned ? Tournament.turnedNeighbours : Tournament.neighbours)
      let marker = Tournament.marker(turned: turned)
      neighbours(field, marker: marker, live: live != nil)
      pitchNumber(1, at: marker)
    }
    marks(scene)
    kidCones(scene)
    pieces(scene, paint: .of(look))
    effects?.draw(ctx, projection)
    if (look == "minnesota" || look == "snow") && !still {
      let wind = scene.weatherWind ?? .zero
      if let thrower = scene.thrower { breath(thrower, wind: wind, time: time) }
      let cross = wind.x * projection.c.rx + wind.y * projection.c.ry
      if let p = DayPaint.snow { snowfall(p, time: time, drift: effects?.snowOffset(time: time, crosswind: cross) ?? 0) }
    }
    if let arc = scene.arc { trajectory(arc, ground: false, spot: scene.landingSpot) }
  }

  // ---------- Snow ----------

  /// Condensation at the stance, drifting forward and rising as it disperses.
  private func breath(_ thrower: GroundMark, wind: V2, time: Double) {
    let phase = time.truncatingRemainder(dividingBy: 4)
    guard phase < 1.56 else { return }
    let floor = projection.height(thrower.x, thrower.y)
    let forward = thrower.facing == -1 ? -1.0 : 1.0
    for i in 0..<3 {
      let age = (phase - 0.18 * Double(i)) / 1.2
      guard age > 0, age < 1 else { continue }
      let drift = 0.2 * age * age
      let p = V3(
        thrower.x + forward * age * (0.05 + 0.035 * Double(i)) + wind.x * drift,
        thrower.y + forward * (0.14 + 0.55 * age) + wind.y * drift,
        floor + 1.58 + age * (0.21 + 0.035 * Double(i)))
      let v = projection.view(p)
      guard v.z >= PitchProjection.near else { continue }
      let at = projection.screen(v), scale = unit(v.z)
      Glow.draw(ctx, at.x, at.y, scale * (0.065 + 0.19 * age), scale * (0.045 + 0.12 * age),
        0xedf3f7, 0.44 * sin(.pi * age))
    }
  }

  // ---------- the tournament ----------

  /// The neighbouring pitches, each from its data, the farthest first: its lines, its
  /// stakes and its pieces in the day's light and the USA set's colouring at a far pitch's
  /// detail (no shadows on the live field), and the small card with its pitch number. A pitch
  /// wholly off the screen is left out.
  func neighbours(_ list: [NeighbourPitch], marker: V3, live: Bool = false) {
    let eye = projection.c.eye, f = projection.c.forward
    func depth(_ n: NeighbourPitch) -> Double { dot(V3(n.dx, n.dy + 4, 0) - eye, f) }
    let screen = CGRect(origin: .zero, size: projection.size).insetBy(dx: -24, dy: -24)
    let nearest = middleDepth
    guard let paint = DayPaint.tournament else { return }
    for n in list.sorted(by: { depth($0) > depth($1) }) {
      // one wholly nearer the eye than the player's middle is left out, as on the web
      guard projection.view(V3(n.dx, n.dy + 8, 0)).z >= nearest else { continue }
      // Allow for the corner card and pieces in flight when culling the pitch.
      let box = path(projection.polygon([
        V3(n.dx - 3.5, n.dy - 2, 0), V3(n.dx + 3.5, n.dy - 2, 0), V3(n.dx + 3.5, n.dy + 10, 0),
        V3(n.dx - 3.5, n.dy + 10, 0), V3(n.dx - 3.5, n.dy + 10, 2), V3(n.dx + 3.5, n.dy - 2, 2),
      ]))
      guard !box.isEmpty, box.boundingBoxOfPath.intersects(screen) else { continue }
      let o = V3(n.dx, n.dy, 0)
      // its ground: a mown pitch and white lines
      fill(quad(n.dx - 2.5, n.dy, n.dx + 2.5, n.dy + 8), paint("neighbour.pitch"))
      for x in [-2.5, -0.5, 1.5] { fill(quad(n.dx + x, n.dy, n.dx + x + 1, n.dy + 8), paint("neighbour.stripe")) }
      let lines = CGMutablePath()
      func line(_ x: Double, _ y: Double, _ X: Double, _ Y: Double) {
        lines.addPath(groundLine(o + V3(x, y, 0), o + V3(X, Y, 0)))
      }
      line(-2.5, 0, -2.5, 8); line(2.5, 0, 2.5, 8); line(-2.5, 0, 2.5, 0); line(-2.5, 8, 2.5, 8)
      for i in 0..<13 {
        let x = -2.5 + Double(i) * 0.4
        line(x, 4, min(2.5, x + 0.24), 4)
      }
      stroke(lines, paint("neighbour.line"), 0.9)
      var s = PitchScene(surface: .grass, set: "usa", items: n.pieces.compactMap { p in
        var q = p
        q.x += n.dx
        q.y += n.dy
        // one under 2 points tall is left out, as on the web
        let depth = projection.view(V3(q.x, q.y, 0)).z
        let tall = p.kind == "king" || p.kind == "baton" ? 0.3 : 0.15
        return depth >= PitchProjection.near && tall * unit(depth) >= 2 ? q : nil
      })
      s.look = "tournament"
      pieces(s, paint: .of("tournament"), shadows: false)
      pitchNumber(n.number, at: o + marker)
    }
  }

  /// A small ground-level card at the corner, numbered independently of the score.
  private func pitchNumber(_ number: Int, at p: V3) {
    guard let paint = DayPaint.tournament else { return }
    billboard(p) { u in
      guard 0.3 * u >= 2 else { return }
      fill(path([CGPoint(x: -0.21, y: 0), CGPoint(x: 0.21, y: 0),
                 CGPoint(x: 0.21, y: 0.30), CGPoint(x: -0.21, y: 0.30)]), paint("card.face"))
      // The live grid can grow to 25 pitches. Two digits fit on the same card.
      if number >= 10 {
        digit(number / 10, at: CGPoint(x: -0.07, y: 0.15), height: 0.21, paint("card.digit"))
      }
      digit(number % 10, at: CGPoint(x: number >= 10 ? 0.07 : 0, y: 0.15), height: 0.21, paint("card.digit"))
    }
  }

  /// A seven-segment digit centred at `c`, `height` tall (billboard metres, y up).
  private func digit(_ n: Int, at c: CGPoint, height: Double, _ rgb: Int) {
    let segs: [[Int]] = [
      [0, 1, 2, 4, 5, 6], [2, 5], [0, 2, 3, 4, 6], [0, 2, 3, 5, 6], [1, 2, 3, 5],
      [0, 1, 3, 5, 6], [0, 1, 3, 4, 5, 6], [0, 2, 5], [0, 1, 2, 3, 4, 5, 6], [0, 1, 2, 3, 5, 6],
    ]
    let w = height * 0.5, t = height * 0.13, h = height / 2
    let rects: [CGRect] = [
      CGRect(x: c.x - w / 2, y: c.y + h - t, width: w, height: t),  // 0 top
      CGRect(x: c.x - w / 2, y: c.y, width: t, height: h),  // 1 upper left
      CGRect(x: c.x + w / 2 - t, y: c.y, width: t, height: h),  // 2 upper right
      CGRect(x: c.x - w / 2, y: c.y - t / 2, width: w, height: t),  // 3 middle
      CGRect(x: c.x - w / 2, y: c.y - h, width: t, height: h),  // 4 lower left
      CGRect(x: c.x + w / 2 - t, y: c.y - h, width: t, height: h),  // 5 lower right
      CGRect(x: c.x - w / 2, y: c.y - h, width: w, height: t),  // 6 bottom
    ]
    let shape = CGMutablePath()
    for i in segs[max(0, min(9, n))] { shape.addRect(rects[i]) }
    fill(shape, rgb)
  }

  // ---------- Black & White ----------

  /// `area` in one of the 8 x 8 patterns, a bit half a Playdate pixel across (the web's
  /// mono.js `tune.scale`) and a whole number of the screen's own pixels, so no row of dots
  /// comes out thicker than the next. Its phase follows the far baseline's middle, so the
  /// rough does not swim when the camera turns.
  func monoTile(_ area: CGPath, _ bits: [UInt8]) {
    guard let tile = Mono.image(bits) else { return }
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.addPath(area)
    ctx.clip()
    ctx.interpolationQuality = .none
    let dots = max(1, abs(ctx.userSpaceToDeviceSpaceTransform.d))
    let s = 8 * max(1, (0.5 * projection.k * dots).rounded()) / dots
    let anchor = projection.project(V3(0, 8, 0)) ?? .zero
    func start(_ v: CGFloat) -> CGFloat { ((v - (v / s).rounded(.down) * s) * dots).rounded() / dots - s }
    ctx.draw(tile, in: CGRect(x: start(anchor.x), y: start(anchor.y), width: s, height: s), byTiling: true)
  }

  /// The Playdate's look (throwingwood-playdate render/world.lua): white sky and pitch, the rough's
  /// 8 x 8 pattern on the ground round it (grass tufts, sand stipple, snow sprinkle), black
  /// lines as wide as any pitch's, and the day's pieces made 1-bit: white faces, black where
  /// they face away, solid black shadows and stakes, Team A's band a checker and Team B's
  /// solid black.
  /// `scenery`: the land round it (MoreScenery.swift's MonoLand).
  func blackAndWhite(_ scene: PitchScene, scenery: Bool = false) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.setShouldAntialias(false)
    ctx.interpolationQuality = .none
    let bounds = CGRect(origin: .zero, size: projection.size)
    ctx.setFillColor(color(0xffffff))
    ctx.fill(bounds.insetBy(dx: -2, dy: -2))
    // the rough: everything below the far edge but the pitch's own footprint
    let c = projection.c
    let hl = hypot(c.fx, c.fy)
    let roughArea = CGMutablePath()
    if hl > 0.05 {
      let far = V3(c.px, c.py, 0) + V3(c.fx, c.fy, 0) * (200 / hl)
      let side = V3(c.fy, -c.fx, 0) * (2000 / hl)
      if let a = projection.project(far - side), let b = projection.project(far + side), abs(b.x - a.x) > 1 {
        let slope = (b.y - a.y) / (b.x - a.x)
        let left = CGPoint(x: -4, y: a.y + (-4 - a.x) * slope)
        let right = CGPoint(x: bounds.width + 4, y: a.y + (bounds.width + 4 - a.x) * slope)
        roughArea.addPath(path([left, right, CGPoint(x: right.x, y: bounds.height + 4), CGPoint(x: left.x, y: bounds.height + 4)]))
      } else {
        roughArea.addPath(quad(-400, -400, 400, 400))
      }
    } else {
      roughArea.addPath(quad(-400, -400, 400, 400))
    }
    monoTile(roughArea, Mono.rough[scene.surface] ?? Mono.rough[.grass]!)
    if scenery { monoLand() }
    // only the patterns are drawn a bit at a time: edges and lines are smooth, as the web's
    ctx.setShouldAntialias(true)
    fill(quad(-2.5, 0, 2.5, 8), 0xffffff)
    pitchLines(scene, paint: 0x000000)
    marks(scene)
    kidCones(scene, KidLine.cone("bw"))
    pieces(scene, paint: .of("bw"))
    if let arc = scene.arc { trajectory(arc, ground: false, spot: scene.landingSpot) }
  }
}

/// The Kid line (a Kid match, engine 0.15): short dots across the pitch (the engine's,
/// `wood.field` since 1.13.8), told apart from the advantage line's dashes and the centre
/// line's, with a traffic cone just off each sideline, so a child sees where to stand (the
/// web's world.js `kidConeX`).
enum KidLine {
  /// m from the middle: each cone, just off its sideline.
  static let coneX = 2.85
  /// m: a cone's height.
  static let coneHeight = 0.3
  /// A cone's body, band and line in a scene: orange with a white band; Black & White's
  /// white with a black band; Techno's lit from within.
  static func cone(_ look: String) -> (body: Int, band: Int, ink: Int) {
    switch look {
    case "bw": (0xffffff, 0x000000, 0x000000)
    case "neon": (0x2a1204, 0xff9a4a, 0xff9a4a)
    case "night": (0xff7a1f, 0xf4f2e8, 0x060a13)
    default: (0xff7a1f, 0xffffff, ink)
    }
  }
}

extension PitchScene {
  /// The Kid line to draw: none where it is the advantage line itself.
  var shownKidY: Double? {
    guard let k = kidY else { return nil }
    if let a = advantageY, abs(a - k) < 1e-6 { return nil }
    return k
  }
}

extension Painter {
  /// The Kid line's two cones, standing just off the sidelines at its ends.
  func kidCones(_ scene: PitchScene, _ c: (body: Int, band: Int, ink: Int) = KidLine.cone("day")) {
    guard let y = scene.kidY else { return }
    for x in [-KidLine.coneX, KidLine.coneX] {
      billboard(V3(x, y, 0)) { u in
        let s = KidLine.coneHeight
        let w = max(1, min(2.6, s * u / 12)) / u
        let base = CGPath(ellipseIn: CGRect(x: -s * 0.42, y: -s * 0.12, width: s * 0.84, height: s * 0.24), transform: nil)
        fill(base, c.body)
        stroke(base, c.ink, w)
        let body = path([
          CGPoint(x: -s * 0.3, y: 0), CGPoint(x: -s * 0.06, y: s), CGPoint(x: s * 0.06, y: s), CGPoint(x: s * 0.3, y: 0),
        ])
        fill(body, c.body)
        fill(
          path([
            CGPoint(x: -s * 0.21, y: s * 0.38), CGPoint(x: -s * 0.15, y: s * 0.6), CGPoint(x: s * 0.15, y: s * 0.6),
            CGPoint(x: s * 0.21, y: s * 0.38),
          ]), c.band)
        stroke(body, c.ink, w)
      }
    }
  }
}

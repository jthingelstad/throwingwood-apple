import CoreGraphics
import Foundation
import simd

let ink = 0x17140f
let paper = 0xfbf6ea
let white = 0xffffff

func color(_ rgb: Int, _ alpha: Double = 1) -> CGColor {
  CGColor(
    srgbRed: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255,
    blue: Double(rgb & 255) / 255, alpha: alpha)
}

func path(_ points: [CGPoint], closed: Bool = true) -> CGPath {
  let path = CGMutablePath()
  guard let first = points.first else { return path }
  path.move(to: first)
  for p in points.dropFirst() { path.addLine(to: p) }
  if closed { path.closeSubpath() }
  return path
}

func hull(_ points: [CGPoint]) -> [CGPoint] {
  let sorted = points.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
  func half(_ seq: [CGPoint]) -> [CGPoint] {
    var chain: [CGPoint] = []
    for p in seq {
      while chain.count >= 2 {
        let a = chain[chain.count - 2]
        let b = chain[chain.count - 1]
        if (b.x - a.x) * (p.y - a.y) > (b.y - a.y) * (p.x - a.x) { break }
        chain.removeLast()
      }
      chain.append(p)
    }
    return chain
  }
  return Array(half(sorted).dropLast() + half(sorted.reversed()).dropLast())
}

struct Painter {
  let ctx: CGContext
  let projection: PitchProjection
  /// Black and white only (the Black & White scene, the Playdate's look): every paint is
  /// pure black or pure white by its lightness, and a faint one (under a quarter) is left
  /// out, so the day's own drawing of the pieces and marks comes out 1-bit.
  var mono = false

  /// `rgb` and `alpha` as this painter paints them: as given, or in `mono` black or white.
  func paint(_ rgb: Int, _ alpha: Double) -> CGColor? {
    guard mono else { return color(rgb, alpha) }
    guard alpha >= 0.25 else { return nil }
    return color(Mono.of(rgb))
  }
  func fill(_ p: CGPath, _ paint: Int, alpha: Double = 1) {
    guard let c = self.paint(paint, alpha) else { return }
    ctx.setFillColor(c)
    ctx.addPath(p)
    ctx.fillPath()
  }
  func stroke(_ p: CGPath, _ paint: Int, _ width: Double, alpha: Double = 1) {
    guard let c = self.paint(paint, alpha) else { return }
    ctx.setStrokeColor(c)
    ctx.setLineWidth(width)
    ctx.addPath(p)
    ctx.strokePath()
  }
  func outlined(_ p: CGPath, _ paint: Int, _ width: Double) {
    stroke(p, ink, width + 2.2)
    stroke(p, paint, width)
  }
  func poly(_ world: [V3]) -> CGPath { path(projection.polygon(world)) }
  /// Drape the painted boundary over the samples; the legacy plane keeps its original path.
  func groundPath(_ world: [V3], closed: Bool = true) -> CGPath {
    guard world.count >= 2 else { return CGMutablePath() }
    guard let terrain = projection.terrain, !terrain.flat else {
      return closed ? poly(world) : path(projection.polygon(world), closed: false)
    }
    var points: [V3] = []
    for i in 0..<(closed ? world.count : world.count - 1) {
      let a = world[i], b = world[(i + 1) % world.count], delta = b - a
      let count = max(1, min(96, Int(ceil(max(abs(delta.x), abs(delta.y)) / terrain.step))))
      for j in 0..<count {
        points.append(projection.surfacePoint(a + delta * (Double(j) / Double(count))))
      }
    }
    if !closed {
      points.append(projection.surfacePoint(world.last!))
      let p = CGMutablePath()
      for i in 1..<points.count {
        var a = projection.view(points[i - 1]), b = projection.view(points[i])
        let near = PitchProjection.near
        if a.z < near && b.z < near { continue }
        if a.z < near { a += (b - a) * ((near - a.z) / (b.z - a.z)) }
        if b.z < near { b += (a - b) * ((near - b.z) / (a.z - b.z)) }
        p.move(to: projection.screen(a))
        p.addLine(to: projection.screen(b))
      }
      return p
    }
    return poly(points)
  }
  func quad(_ x: Double, _ y: Double, _ X: Double, _ Y: Double) -> CGPath {
    groundPath([V3(x, y, 0), V3(X, y, 0), V3(X, Y, 0), V3(x, Y, 0)])
  }
  func ring(_ center: V3, _ r: Double) -> CGPath {
    groundPath(
      (0..<48).map { i in
        let a = Double(i) * .pi / 24
        return center + r * V3(cos(a), sin(a), 0)
      })
  }
  func line(_ a: V3, _ b: V3) -> CGPath {
    path(projection.polygon([a, b]), closed: false)
  }
  func groundLine(_ a: V3, _ b: V3) -> CGPath {
    groundPath([a, b], closed: false)
  }
}

public enum PitchRenderer {
  /// Draws in a top-left-origin context. The caller supplies the backing scale.
  /// `look`: the scene to draw (nil: the scene's own, `scene.look`); an unknown one
  /// is the day. `effects`: its stardust or sparks; `time` (s) moves the night's
  /// twinkling stars, still under Reduce Motion (`reduced`). `neighbours`: the
  /// Tournament's or the Court's live field (TournamentNeighbours), never drawn under Reduce
  /// Motion or in another scene; nil draws their fixed pitches. `scenery`: every scene's
  /// scenery round the pitch (FullerScenes.swift and MoreScenery.swift, the web's 1.36.0 and
  /// 1.40.0); off, the bare picture
  /// the snapshot tests and the app icons pin (the web's drawWorld with no look).
  public static func draw(
    in context: CGContext, size: CGSize, camera: Camera, scene: PitchScene, look: String? = nil,
    effects: SceneEffects? = nil, time: Double = 0, reduced: Bool = false, neighbours: LiveNeighbours? = nil,
    scenery: Bool = false
  ) {
    guard size.width > 0, size.height > 0 else { return }
    context.saveGState()
    defer { context.restoreGState() }
    context.setLineJoin(.round)
    context.setLineCap(.round)
    let shown = SceneID.shown(look ?? scene.look)
    // An explicit scene override also changes its ground and set. A match drawn in
    // its own look keeps its exact terrain, including practice with an unnamed pitch.
    let scene = shown == SceneID.shown(scene.look) ? scene : scene.dressed(shown)
    let p = Painter(ctx: context, projection: scene.projection(size, camera))
    if scene.speedLane != nil {
      p.speedway(scene.speedBoard, turned: scene.neighboursTurned, across: scene.rivalAcross)
      p.sidePitches(scene)
      if let field = scene.speedField { p.speedField(field, turned: scene.neighboursTurned) }
      p.finishMode(scene)
      if scene.speedField != nil { p.sentTags(scene.items) }
      return
    }
    if let power = scene.forge {
      let t = reduced ? 0 : time
      p.forgeGround(scene, time: t)
      p.forgeScenery(power.levels, near: power.opponent == "A" ? "B" : "A", time: t)
      let blasts = scene.blasts ?? [], turned = scene.neighboursTurned
      p.scorches(blasts, turned: turned)
      if let marks = scene.marks { p.powerUnder(marks, items: scene.items, turned: turned) }
      var scene = scene
      if reduced { scene.marks?.still() }
      p.finishMode(scene)
      if scene.marks?.armed == "lowg" || scene.flight?.move == "lowg" { p.powerMotes(time: t, reduced: reduced) }
      if let marks = scene.marks {
        p.powerOver(marks, items: scene.items, turned: turned)
        p.powerMoments(marks, items: scene.items, turned: turned, reduced: reduced)
      }
      if let flight = scene.flight { p.powerFlight(flight, items: scene.items, time: t) }
      p.fires(blasts, turned: turned, reduced: reduced)
      return
    }
    if scene.surface == .foam || scene.surface == .regolith {
      p.venue(
        scene, reduced: reduced, time: reduced ? 0 : time, scenery: scenery,
        live: scene.surface == .foam && !reduced && neighbours?.scene == "court" ? neighbours : nil)
      if scene.surface == .regolith, effects?.look == "mars" {
        effects?.draw(context, p.projection)
      }
      return
    }
    if Daylit.looks.contains(shown) {
      p.daylit(
        scene, look: shown, effects: effects?.look == shown ? effects : nil, time: reduced ? 0 : time, still: reduced,
        live: shown == "tournament" && !reduced && neighbours?.scene == "tournament" ? neighbours : nil,
        scenery: scenery)
      return
    }
    if shown == "bw" {
      var mono = p
      mono.mono = true
      mono.blackAndWhite(scene, scenery: scenery)
      return
    }
    if shown != "day" {
      p.scenic(
        scene, look: shown, effects: effects?.look == shown ? effects : nil, time: reduced ? 0 : time,
        scenery: scenery, still: reduced)
      return
    }
    if scenery {
      let t = reduced ? 0 : time
      if let park = scene.park, ParkPaint.read != nil {
        p.ballpark(park, scene: scene, time: t, still: reduced, cheered: scene.cheered)
      } else {
        p.ground(scene, sky: { l, r in p.parkSky(l, r, time: t, still: reduced) })
        p.parkThings()
      }
    } else {
      p.ground(scene)
    }
    p.marks(scene)
    p.kidCones(scene)
    if scene.park != nil { p.modeArc(scene) }
    p.pieces(scene)
    if let handle = scene.handle { p.handle(handle) }
    if let arc = scene.arc, scene.park == nil { p.trajectory(arc, ground: false, spot: scene.landingSpot) }
  }
}

struct GroundColors {
  var pitch, stripe, rough, speck, sky, haze, line: Int
  init(pitch: Int, stripe: Int, rough: Int, speck: Int, sky: Int, haze: Int, line: Int) {
    (self.pitch, self.stripe, self.rough, self.speck, self.sky, self.haze, self.line) = (
      pitch, stripe, rough, speck, sky, haze, line
    )
  }
  /// A surface's ground in the scene that owns it (grass the Park's, sand the Beach's, snow
  /// Snow's, foam the Court's, regolith Mars's), from the engine's palette (ScenePalette);
  /// the colours below are only the stripe and what the engine does not answer.
  init(_ s: Surface) {
    let own = GroundColors(own: s)
    let scene: String? =
      switch s {
      case .grass: "day"
      case .sand: "beach"
      case .snow: "snow"
      case .foam: "court"
      case .regolith: "mars"
      case .grid: nil
      }
    self = scene.flatMap { ScenePalette.ground($0, fallback: own) } ?? own
  }
  private init(own s: Surface) {
    switch s {
    case .grass:
      (pitch, stripe, rough, speck, sky, haze, line) = (
        0x5fa43c, 0x6bb146, 0x3f7a2a, 0x2f6120, 0xd8ecf2, 0xc4dfc0, white
      )
    case .sand:
      (pitch, stripe, rough, speck, sky, haze, line) = (
        0xe8cf98, 0xefd8a6, 0xd2b277, 0xb8955a, 0xf3e6cf, 0xeadbb9, white
      )
    case .snow:
      (pitch, stripe, rough, speck, sky, haze, line) = (
        0xeef3f8, 0xf7fafd, 0xd3dfec, 0xb4c6da, 0xc9d9ea, 0xdfe8f2, 0x4f86c6
      )
    case .foam:
      (pitch, stripe, rough, speck, sky, haze, line) = (
        0x25827f, 0x2d6383, 0x6e9e94, 0x6e9e94, 0xeceddb, 0xe0dfcc, 0xfff8dc
      )
    case .regolith:
      (pitch, stripe, rough, speck, sky, haze, line) = (
        0xbe7151, 0xbe7151, 0xaf6349, 0x91533f, 0xe9b78f, 0xda9472, 0xffddaa
      )
    case .grid:
      // Techno's floor seen by daylight: only a match from before scenes decided the
      // ground could put it here (the engine keeps a recorded surface)
      (pitch, stripe, rough, speck, sky, haze, line) = (
        0x3a4250, 0x414a59, 0x2a313c, 0x1f252e, 0xd8e2ec, 0xb9c4d0, white
      )
    }
  }
}

// Match the web's unsigned 32-bit texture seed. Immutable marks, generated once.
func woodHash(_ value: UInt32) -> Double {
  var n = (value ^ 61 ^ (value >> 16)) &* 9
  n = (n ^ (n >> 4)) &* 0x27d4_eb2d
  return Double(n ^ (n >> 15)) / 4_294_967_296
}
private func texture(_ step: Double) -> [V3] {
  var pts = [V3]()
  var n: UInt32 = 0
  var x = -12.0
  while x <= 12 {
    var y = -6.0
    while y <= 22 {
      n += 1
      let jx = x + (woodHash(n * 7 + 1) - 0.5) * step
      let jy = y + (woodHash(n * 13 + 5) - 0.5) * step
      if abs(jx) >= 2.62 || jy <= -0.12 || jy >= 8.12 {
        pts.append(V3(jx, jy, woodHash(n * 31 + 11)))
      }
      y += step
    }
    x += step
  }
  return pts
}
let grassMarks = texture(0.42)
let otherMarks = texture(0.36)

extension Painter {
  /// The ground: the sky, the rough to the horizon with its haze, the texture, the pitch,
  /// its stripes and lines. A daylight scene passes its own colours and `sky` (drawn over
  /// the sky's rows, between the horizon's two ends on the screen) and `beyond` (drawn on
  /// the rough before its texture: the sea, distant ground). The day passes none.
  func ground(
    _ scene: PitchScene, colors: GroundColors? = nil, sky: ((CGPoint, CGPoint) -> Void)? = nil,
    beyond: (() -> Void)? = nil, specksBetween: ClosedRange<Double>? = nil,
    bare: Bool = false, striped: Bool = false
  ) {
    let g = colors ?? GroundColors(scene.surface)
    let c = projection.c
    let bounds = CGRect(origin: .zero, size: projection.size)
    let horizontal = hypot(c.fx, c.fy)
    // Project both ends of the far edge so the same fit works with a rolled camera.
    let far = V3(c.px, c.py, 0) + V3(c.fx, c.fy, 0) * (200 / max(horizontal, 0.001))
    let side = V3(c.fy, -c.fx, 0) * (2000 / max(horizontal, 0.001))
    if horizontal > 0.05, let a = projection.project(far - side),
      let b = projection.project(far + side),
      abs(b.x - a.x) > 1
    {
      let slope = (b.y - a.y) / (b.x - a.x)
      let left = CGPoint(x: 0, y: a.y - a.x * slope)
      let right = CGPoint(x: bounds.width, y: left.y + bounds.width * slope)
      let skyHeight = min(bounds.height, max(left.y, right.y) + 1)
      if skyHeight > 0 {
        ctx.setFillColor(color(g.sky))
        ctx.fill(CGRect(x: 0, y: 0, width: bounds.width, height: skyHeight))
        sky?(left, right)
      }
      fill(
        path([
          left, right, CGPoint(x: right.x, y: max(right.y, bounds.height) + 4),
          CGPoint(x: 0, y: max(left.y, bounds.height) + 4),
        ]), g.rough)
      if max(left.y, right.y) + 14 * projection.k * hypot(1, slope) >= 0,
        min(left.y, right.y) <= bounds.height,
        let gradient = CGGradient(
          colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
          colors: [color(g.haze), color(g.rough)] as CFArray, locations: [0, 1])
      {
        let band = 14 * projection.k / hypot(1, slope)
        ctx.drawLinearGradient(
          gradient, start: left,
          end: CGPoint(x: left.x - band * slope, y: left.y + band), options: [])
      }
    } else {
      ctx.setFillColor(color(g.sky))
      ctx.fill(bounds)
      fill(quad(-400, -400, 400, 400), g.rough)
    }
    beyond?()

    if scene.surface != .foam, !bare {
      specks(scene.surface, g.speck, inside: specksBetween.map { (-400, 400, $0.lowerBound, $0.upperBound) })
    }
    let mown = scene.look == "tournament" && scene.surface == .grass
    patchedPitch(pitch: g.pitch, rough: g.rough, stripe: striped || mown ? g.stripe : nil, always: mown)
    if scene.surface == .foam { courtPaint(g) }
    pitchLines(scene, paint: g.line)
  }

  func pitchLines(_ scene: PitchScene, paint: Int) {
    // the lines are the engine's (`wood.field`, 1.13.8): the sidelines, the baselines, the
    // centre line's dashes, the advantage line's and a Kid match's
    let field = PitchField.field(advantageY: scene.advantageY, kidY: scene.shownKidY)
    // the Court's are tape: wider, never finer than two thirds of a frame's point
    let court = scene.surface == .foam
    let w = court ? 0.017 : field.lineWidth / 2, least = court ? 0.68 : 0.6
    func stripe(_ x: Double, _ y: Double, _ X: Double, _ Y: Double) {
      fill(quad(x - w, y - w, X + w, Y + w), paint)
      stroke(groundLine(V3(x, y, 0), V3(X, Y, 0)), paint, least * projection.k)
    }
    let plain = PitchField.plain.lines.count
    for (i, l) in field.lines.enumerated() {
      // the Court's mat has its centre line painted whole (the pitch's own lines come first)
      if scene.surface == .foam && i < plain && l.y0 == field.center && l.y1 == field.center { continue }
      stripe(l.x0, l.y0, l.x1, l.y1)
    }
    if court {
      stripe(-field.halfWidth, field.center, field.halfWidth, field.center)
      for y in 1..<8 {
        stripe(-2.68, Double(y), -2.5, Double(y))
        stripe(2.5, Double(y), 2.68, Double(y))
      }
    }
  }

  /// The rough's texture: tufts on grass, grains on sand and snow; `inside`: only
  /// those in a scene's clearing.
  func specks(
    _ surface: Surface, _ speck: Int, inside: (x0: Double, x1: Double, y0: Double, y1: Double)? = nil
  ) {
    let c = projection.c
    let bounds = CGRect(origin: .zero, size: projection.size)
    let grass = surface == .grass
    let tuftMin = c.kind == WholePitch.kind ? WholePitch.tuftMin : 1.2
    // Short batches of straight-sided ink marks avoid Quartz constructing a
    // rounded stroke outline for every blade on every display tick.
    ctx.saveGState()
    ctx.setShouldAntialias(false)
    ctx.setFillColor(color(speck))
    var count = 0
    ctx.beginPath()
    let visible = bounds.insetBy(dx: -4, dy: -4)
    for var m in grass ? grassMarks : otherMarks {
      if projection.terrain != nil, projection.turned { m = V3(-m.x, 8 - m.y, m.z) }
      if let r = inside, m.x < r.x0 || m.x > r.x1 || m.y < r.y0 || m.y > r.y1 { continue }
      let eye = projection.view(projection.surfacePoint(m))
      guard eye.z > 0.3, eye.z < 30 else { continue }
      let point = projection.screen(eye)
      guard visible.contains(point) else { continue }
      let unit = c.f * projection.k / eye.z
      let x = point.x
      let y = point.y
      if grass {
        let h = (0.035 + m.z * 0.03) * unit
        let w = h * 0.45
        guard h >= tuftMin else { continue }
        ctx.move(to: CGPoint(x: x - w - 0.45, y: y - h * 0.8))
        ctx.addLine(to: CGPoint(x: x - 0.45, y: y + 0.4))
        ctx.addLine(to: CGPoint(x: x + 0.45, y: y + 0.4))
        ctx.addLine(to: CGPoint(x: x + w * 0.6 + 0.45, y: y - h))
        ctx.addLine(to: CGPoint(x: x + 0.25, y: y - h * 0.36))
        ctx.addLine(to: CGPoint(x: x - w * 0.1, y: y - h * 1.1))
        ctx.addLine(to: CGPoint(x: x - 0.35, y: y - h * 0.30))
        ctx.closePath()
      } else {
        let w = (0.03 + m.z * 0.03) * unit
        guard w >= 1 else { continue }
        ctx.addRect(CGRect(x: x - w / 2, y: y - 0.55, width: w, height: 1.1))
      }
      count += 1
      if count.isMultiple(of: 32) { ctx.fillPath() }
    }
    ctx.fillPath()
    ctx.restoreGState()
  }

  /// `track`: the planned throw's trace on the ground (a scene's skin).
  func marks(_ scene: PitchScene, track: (rgb: Int, alpha: Double) = (ink, 0.28)) {
    for m in scene.keepOut ?? [] {
      let p = ring(m.point, m.r ?? 0)
      fill(p, 0xe5484d, alpha: 0.32)
      ctx.setLineDash(phase: 0, lengths: [5, 4])
      stroke(p, 0xc42b31, 2)
      ctx.setLineDash(phase: 0, lengths: [])
    }
    for m in scene.footprints ?? [] {
      let a = m.angle ?? 0
      let u = V3(cos(a), sin(a), 0) * 0.035
      let v = V3(-sin(a), cos(a), 0) * 0.035
      let c = m.point
      let p = groundPath([c - u - v, c + u - v, c + u + v, c - u + v])
      if m.allowed == false {
        for mark in [p, groundLine(c - u - v, c + u + v), groundLine(c - u + v, c + u - v)] {
          outlined(mark, 0xe5484d, 2.5)
        }
      } else if m.chosen == true {
        fill(p, 0xfff6c8, alpha: 0.45)
        ctx.setLineDash(phase: 0, lengths: [6, 4])
        outlined(p, 0xfff6c8, 3)
        ctx.setLineDash(phase: 0, lengths: [])
      } else {
        outlined(p, white, 2.5)
      }
    }
    if let arc = scene.arc {
      trajectory(arc, ground: true, spot: scene.landingSpot, track: track)
    }
    if let t = scene.thrower {
      outlined(ring(t.point, 0.2), white, 2.5)
      let sign = t.facing == -1 ? -1.0 : 1.0
      let p = groundPath([
        t.point + V3(0, 0.42 * sign, 0), t.point + V3(-0.12, 0.24 * sign, 0),
        t.point + V3(0.12, 0.24 * sign, 0),
      ])
      fill(p, white)
      stroke(p, ink, 2)
    }
    if let m = scene.landingSpot, let r = m.r {
      landingSpot(m.point, r)
    } else if let m = scene.marker, m.shown != false, let r = m.r {
      let p = ring(m.point, r)
      fill(p, 0xfff6c8, alpha: 0.18)
      outlined(p, 0xfff6c8, 3)
      let d = r * 0.45
      for v in [V3(d, 0, 0), V3(0, d, 0)] {
        outlined(groundLine(m.point - v, m.point + v), 0xfff6c8, 2.5)
      }
    }
  }

  /// A drilled kubb's landing spot (the web's render/world.js drawLanding): a warm disc
  /// with a ring and a solid dot in the middle, no cross. It is a place on the ground,
  /// not a sight, and never white, so it is not taken for the throw's dots or a line.
  func landingSpot(_ c: V3, _ r: Double) {
    let p = ring(c, r)
    fill(p, Self.land, alpha: 0.38)
    outlined(p, Self.land, 4)
    let dot = ring(c, r * 0.28)
    fill(dot, Self.land)
    stroke(dot, ink, 2)
  }
  static let land = 0xffc93c

  /// spot: a drill's landing spot (engine 3.3, the web's drawArc and drawArcTrack with a
  /// spot). On the ground the trace is the flight's clear shadow, from the thrower to the
  /// spot's rim. In the air the dots run all the way down, clipped out of the spot so they
  /// meet its rim, and the climb to the top of the flight is smaller and fainter, so the
  /// dots coming down into the spot read as the end of the path.
  func trajectory(
    _ arc: [V3], ground: Bool, spot: GroundMark? = nil,
    track: (rgb: Int, alpha: Double) = (ink, 0.28)
  ) {
    guard let end = arc.last else { return }
    let drill = spot?.r != nil
    // where the line stops, along the ground from its last point: a drill's shadow at the
    // spot's rim and its dots not at all (the clip ends them); otherwise the air stops short
    let stopShort: Double? = drill ? (ground ? spot?.r : nil) : (ground ? nil : 0.45)
    let top = drill && !ground ? (arc.indices.max { arc[$0].z < arc[$1].z } ?? 0) : 0
    let climb = CGMutablePath()
    let p = CGMutablePath()
    var last: V3?
    var pen = false
    for (i, original) in arc.enumerated() {
      var v = original
      var stop = false
      if let last, let stopShort {
        func distance(_ q: V3) -> Double { hypot(q.x - end.x, q.y - end.y) }
        let da = distance(last)
        let db = distance(v)
        if db <= stopShort && da > db {
          v = last + (v - last) * max(0, (da - stopShort) / (da - db))
          stop = true
        }
      }
      if ground { v.z = projection.height(v.x, v.y) }
      if let q = projection.project(v) {
        if i <= top {
          if i > 0, pen { climb.addLine(to: q) } else { climb.move(to: q) }
        }
        if i >= top {
          if pen && i > top { p.addLine(to: q) } else { p.move(to: q) }
        }
        pen = true
      } else {
        pen = false
      }
      last = v
      if stop { break }
    }
    if ground {
      if drill {
        ctx.setLineDash(phase: 0, lengths: [7, 6])
        stroke(p, track.rgb, 3.5, alpha: min(1, track.alpha * 2.2))
      } else {
        ctx.setLineDash(phase: 0, lengths: [3, 5])
        stroke(p, track.rgb, 2.5, alpha: track.alpha)
      }
      ctx.setLineDash(phase: 0, lengths: [])
      return
    }
    // the throw's path in the air: round white dots on ink (a zero dash with round caps),
    // never dashes like the pitch's lines (the web's drawArc)
    ctx.saveGState()
    if let spot, let r = spot.r {
      let hole = CGMutablePath()
      hole.addRect(CGRect(x: -1e5, y: -1e5, width: 2e5, height: 2e5))
      hole.addPath(ring(spot.point, r))
      ctx.addPath(hole)
      ctx.clip(using: .evenOdd)
    }
    ctx.setLineCap(.round)
    ctx.setLineDash(phase: 0, lengths: [0, 9])
    if top > 0 {
      stroke(climb, ink, 4.2, alpha: 0.4)
      stroke(climb, white, 2.7, alpha: 0.4)
    }
    stroke(p, ink, 7)
    stroke(p, white, 4.5)
    ctx.restoreGState()
  }
}

import CoreGraphics
import Foundation

/// The Forge, Power Kubb's own place (the web's modes/power/forge.js): a floor of ash in a
/// crater, a broken rim of basalt with lava beyond it, a storm sky with embers going up,
/// and at each end a furnace that burns as high as its side's meter. Its colours and sizes
/// are the web's, read by scripts/vendor-power-art.sh into PowerArt/look.json; the shapes
/// below are forge.js's, in its order.
enum Forge {
  /// A colour by forge.js's name for it; `i`: which of a list (`lava`, `basalt`...).
  static func paint(_ name: String, _ i: Int = 0) -> Int {
    guard let list = PowerLook.file?.forge?.colors[name], list.indices.contains(i) else { return 0 }
    return PowerLook.rgb(list[i]).rgb
  }
  static func tune(_ name: String) -> Double { PowerLook.file?.forge?.tune[name] ?? 0 }
  /// A side's fire: its edge, its body, its heart.
  static func fire(_ side: String) -> [Int] { (0..<3).map { paint(side == "B" ? "fireB" : "fireA", $0) } }
  /// A side's own colour, and its deep one.
  static func team(_ side: String, deep: Bool = false) -> Int { paint(side == "B" ? "teamB" : "teamA", deep ? 1 : 0) }
  static var ink: Int { paint("ink") }
  /// The battle floor and the pitch on it; `forgeCrater` fills the land beyond first. The
  /// pitch's ragged edge is in `rough`, so it is the floor's own (the web's PAINT.ground).
  static var ground: GroundColors {
    GroundColors(
      pitch: paint("pitch"), stripe: paint("pitch"), rough: paint("rough"), speck: paint("speck"),
      sky: paint("back"), haze: paint("crater", 1), line: paint("line"))
  }

  /// The pieces: iron with the fire still in its grain, a pale hot edge so each reads on the
  /// dark floor, the side's own band; the batons plain wood. The day's light. The day's own
  /// pieces when the file has no iron.
  static let pieces: PiecePaint = {
    var p = PiecePaint.of("day")
    guard let iron = PowerLook.file?.forge?.iron else { return p }
    func rgb(_ c: [Double]) -> Int { PowerLook.rgb(c).rgb }
    func tones(_ t: [String: [Double]], _ base: Tones) -> Tones { base.served(t.mapValues(rgb)) }
    func color(_ name: String) -> Int { iron.colors[name].map(rgb) ?? p.outline }
    p.batonWood = p.wood
    p.wood = tones(iron.wood, p.wood)
    p.kingWood = tones(iron.king, p.kingWood)
    p.stake = tones(iron.stake, p.stake)
    p.kingMark = color("kingMark")
    p.shadowFill = color("shadow")
    p.own = Paint(bands: iron.bands.map { ($0.from, $0.to, rgb($0.color)) })
    let edge = color("edge"), bevel = color("bevel")
    let none = Lit(ink: edge, bevel: bevel, band: nil, bandDeep: nil), post = Lit(ink: color("post"), bevel: color("postBevel"), band: nil, bandDeep: nil)
    let a = Lit(ink: edge, bevel: bevel, band: color("bandA"), bandDeep: color("bandDeepA"))
    let b = Lit(ink: edge, bevel: bevel, band: color("bandB"), bandDeep: color("bandDeepB"))
    p.outline = color("ink")
    p.litOf = { $0.kind == "stake" ? post : $0.kind == "king" ? none : $0.team == "A" ? a : $0.team == "B" ? b : none }
    return p
  }()

  typealias Spot = (x: Double, y: Double)
  struct Block {
    /// Its two corners on the floor's edge, and the two beyond.
    let a, b, far, farther: Spot
    let top: Double
    let dark: Bool
  }
  struct Column {
    let at: Spot
    let top: Double
  }
  struct Ember { let az, sway, speed, from, r: Double }
  struct Shape {
    var floor: [Spot] = []
    var rim: [Block] = []
    var wall: [Column] = []
    var cracks: [[Spot]] = []
    var specks: [(x: Double, y: Double, r: Double)] = []
    var embers: [Ember] = []
  }

  private static let tau = Double.pi * 2
  private static func hash(_ n: Int) -> Double { woodHash(UInt32(truncatingIfNeeded: n)) }
  static func at(_ th: Double, _ r: Double) -> Spot { (cos(th) * r, PitchField.plain.center + sin(th) * r) }

  /// What stands still, made once.
  static let shape: Shape = {
    var s = Shape()
    let points = Int(tune("points")), floor = tune("floor"), rim = tune("rim"), wall = tune("wall")
    guard points > 2 else { return s }
    let n = Double(points)
    s.floor = (0..<points).map { at(Double($0) / n * tau, floor * (0.97 + 0.06 * hash($0 * 7))) }
    // the rim's blocks: some fallen, so the lava shows between them
    s.rim = (0..<points).map { i in
      let w = tau / n
      let a = Double(i) * w + w * 0.08 * hash(i * 3), b = a + w * (0.7 + 0.28 * hash(i * 5))
      // low before the furnaces, higher at the sides
      let side = abs(cos(a))
      return Block(
        a: at(a, floor), b: at(b, floor), far: at(a, rim), farther: at(b, rim),
        top: hash(i * 11) < 0.12 ? 0.08 : 0.18 + side * (0.25 + 0.75 * hash(i * 13)), dark: hash(i * 17) > 0.5)
    }
    // the crater's wall: a ring of tall broken columns
    s.wall = (0..<points).map { i in
      let th = Double(i) / n * tau
      return Column(
        at: at(th, wall * (0.97 + 0.08 * hash(i * 19))),
        top: 2.6 + 0.9 * sin(th * 3 + 1) + 0.5 * sin(th * 7) + 0.9 * hash(i * 23))
    }
    s.cracks = (0..<18).map { i in
      let th = Double(i) / 18 * tau + hash(i) * 0.3
      return (0..<4).map { k in at(th + (hash(i * 11 + k) - 0.5) * 0.24, 4.9 + Double(k) * 1.4) }
    }
    let field = PitchField.plain
    s.specks = (0..<130).map { i in
      let p = at(hash(i * 3 + 1) * tau, 9 * hash(i * 5 + 2).squareRoot())
      let r = hash(i * 7 + 3)
      return (p.x, p.y, 0.025 + 0.06 * r * r)
    }.filter { abs($0.x) > field.halfWidth + 0.2 || $0.y < -0.4 || $0.y > field.length + 0.4 }
    let embers = Int(tune("embers"))
    s.embers = (0..<embers).map { i in
      Ember(
        az: Double(i) / Double(embers) * 360, sway: hash(i * 3) * tau, speed: 0.035 + 0.05 * hash(i * 5),
        from: hash(i * 7), r: 0.7 + 1.2 * hash(i * 9))
    }
    return s
  }()

  /// The storm's clouds: where in the sky, and how big.
  static let clouds: [(az: Double, el: Double, r: Double)] = [
    (-24, 21, 2.2), (2, 25, 2.8), (25, 19, 2), (-11, 15, 1.5), (14, 13.5, 1.7), (168, 20, 2.4), (192, 17, 2),
  ]
  /// The banners: across, along, and what its cloth waves by.
  static let banners: [(x: Double, y: Double, seed: Double)] = [-4.1, 4.1].enumerated().flatMap { i, x in
    [(x, PitchField.plain.center + 9.6, Double(i + 1)), (x, PitchField.plain.center - 9.6, Double(i + 3))]
  }
}

extension Painter {
  /// The Forge's land and sky, the pitch and its lines: everything under the scenery.
  /// `time`: s, 0 under Reduce Motion.
  func forgeGround(_ scene: PitchScene, time t: Double) {
    ground(
      scene, colors: Forge.ground, sky: { left, right in forgeSky(left, right, t) }, beyond: { forgeCrater(t) },
      // (the floor's specks are the crater's own)
      specksBetween: 1000...1000)
  }

  /// What stands on the Forge, before the pieces: the furnaces, the rim, the banners, the
  /// fire's light on the floor and the embers. `levels`: how full each side's meter is.
  func forgeScenery(_ levels: [String: Double], near: String, time t: Double) {
    let nearest = middleDepth, centre = PitchField.plain.center
    let far = near == "A" ? "B" : "A"
    let side = { (y: Double) in y < centre ? near : far }
    for y in [centre + Forge.tune("furnace"), centre - Forge.tune("furnace")] {
      guard let s = stand(0, y, nearest: nearest, size: 4) else { continue }
      furnace(s, side: side(y), level: levels[side(y)] ?? 0, time: t)
    }
    forgeRim()
    for b in Forge.banners {
      guard let s = stand(b.x, b.y, nearest: nearest, size: 4) else { continue }
      banner(s, side: side(b.y), time: t, seed: b.seed)
    }
    // the fire's light on the floor before a furnace
    for y in [centre + Forge.tune("floor"), centre - Forge.tune("floor")] {
      let a = min(0.5, 0.26 * (levels[side(y)] ?? 0))
      guard a >= 0.02, ahead(y: y, x: 0, 0, nearest) else { continue }
      let to = y > centre ? -1.0 : 1.0
      let glow = poly([
        V3(-1.1, y, 0), V3(1.1, y, 0), V3(2.6, y + to * 0.55, 0), V3(1.4, y + to * 0.95, 0),
        V3(-1.4, y + to * 0.95, 0), V3(-2.6, y + to * 0.55, 0),
      ])
      fill(glow, Forge.fire(side(y))[1], alpha: a)
    }
    // embers going up
    let embers = CGMutablePath()
    for e in Forge.shape.embers {
      let u = (e.from + t * e.speed).truncatingRemainder(dividingBy: 1)
      guard let p = skyPoint(e.az + sin(t * 0.5 + e.sway) * 3, -2 + u * 26) else { continue }
      let r = max(0, e.r * sin(.pi * u))
      embers.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
    }
    fill(embers, Forge.paint("ember"))
  }

  private func ahead(y: Double, x: Double, _ z: Double, _ nearest: Double) -> Bool {
    projection.view(V3(x, y, z)).z > nearest
  }
  private func ahead(_ p: Forge.Spot, _ nearest: Double) -> Bool { ahead(y: p.y, x: p.x, 0, nearest) }

  /// Fills of one colour, their seams closed.
  private func fillAll(_ paths: [CGPath], _ paint: Int, seam: Double = 0) {
    guard !paths.isEmpty else { return }
    let all = CGMutablePath()
    for p in paths { all.addPath(p) }
    fill(all, paint)
    if seam > 0 { stroke(all, paint, seam) }
  }
  /// A wall between two spots, from the floor up to `z1` at the first and `z2` at the second.
  private func face(_ a: Forge.Spot, _ b: Forge.Spot, _ z1: Double, _ z2: Double? = nil) -> CGPath {
    poly([V3(a.x, a.y, 0), V3(b.x, b.y, 0), V3(b.x, b.y, z2 ?? z1), V3(a.x, a.y, z1)])
  }

  private func forgeSky(_ left: CGPoint, _ right: CGPoint, _ t: Double) {
    skyGradient(left, right, [(0, Forge.paint("sky", 0), 1), (1, Forge.paint("sky", 1), 1)])
    for (i, c) in Forge.clouds.enumerated() {
      guard let p = skyPoint(c.az + sin(t * 0.03 + Double(i)) * 2, c.el) else { continue }
      let s = c.r * projection.c.f * projection.k / 26
      let lobes = CGMutablePath()
      for (dx, dy, w) in [(0, 0, 1.9), (-1.1, 0.1, 1.1), (0.9, -0.22, 1.2)] {
        lobes.addEllipse(in: CGRect(x: p.x + (dx - w) * s, y: p.y + (dy - w * 0.24) * s, width: 2 * w * s, height: 2 * w * 0.24 * s))
      }
      fill(lobes, Forge.paint("cloud", i > 2 && i != 5 ? 1 : 0))
    }
  }

  /// The land from the crater's wall inwards: the lava, the wall over it, then the floor.
  private func forgeCrater(_ t: Double) {
    let nearest = middleDepth, shape = Forge.shape, wall = shape.wall
    guard wall.count > 2 else { return }
    fill(quad(-400, -400, 400, 400), Forge.paint("crater", 1))  // the land beyond
    fill(poly(wall.map { V3($0.at.x, $0.at.y, 0) }), Forge.paint("lava", 1))
    var lit: [CGPath] = [], dark: [CGPath] = [], mid: [CGPath] = [], hot: [CGPath] = []
    let crest = CGMutablePath()
    for n in wall.indices {
      let a = wall[n], b = wall[(n + 1) % wall.count]
      guard ahead(a.at, nearest), ahead(b.at, nearest) else { continue }
      // a column's top is flat, and the next one's is not the same height
      if n % 2 == 1 { dark.append(face(a.at, b.at, a.top)) } else { lit.append(face(a.at, b.at, a.top)) }
      mid.append(face(a.at, b.at, a.top * 0.34, a.top * 0.26))
      hot.append(face(a.at, b.at, 0.3, 0.42))
      crest.addPath(line(V3(a.at.x, a.at.y, a.top), V3(b.at.x, b.at.y, a.top)))
      crest.addPath(line(V3(b.at.x, b.at.y, a.top), V3(b.at.x, b.at.y, b.top)))
    }
    fillAll(lit, Forge.paint("crater", 0), seam: 0.7)
    fillAll(dark, Forge.paint("crater", 1), seam: 0.7)
    fillAll(mid, Forge.paint("glow", 0), seam: 0.7)
    fillAll(hot, Forge.paint("glow", 1), seam: 0.7)
    stroke(crest, Forge.ink, 1.6)

    // the lava's skin: dark plates that drift, and its bright seams
    var plates: [CGPath] = [], seams: [CGPath] = []
    for i in 0..<40 {
      let th = Double(i) / 40 * .pi * 2 + 0.05 * sin(t * 0.12 + Double(i))
      let r = Forge.tune("rim") + 0.7 + 2.9 * woodHash(UInt32(i * 31))
      let w = 0.5 + 0.8 * woodHash(UInt32(i * 37))
      let p = Forge.at(th, r)
      guard ahead(p, nearest) else { continue }
      let plate = poly([
        V3(p.x - w, p.y, 0), V3(p.x - w * 0.2, p.y - w * 0.4, 0), V3(p.x + w, p.y - w * 0.05, 0), V3(p.x + w * 0.3, p.y + w * 0.35, 0),
      ])
      if i % 3 == 0 { seams.append(plate) } else { plates.append(plate) }
    }
    fillAll(plates, Forge.paint("lava", 0))
    fillAll(seams, Forge.paint("lava", 2))

    // the battle floor
    fill(poly(shape.floor.map { V3($0.x, $0.y, 0) }), Forge.paint("rough"))
    let cracks = CGMutablePath()
    for crack in shape.cracks {
      for i in 1..<crack.count { cracks.addPath(line(V3(crack[i - 1].x, crack[i - 1].y, 0), V3(crack[i].x, crack[i].y, 0))) }
    }
    stroke(cracks, Forge.paint("speck"), 1.6)
    fillAll(
      shape.specks.map { s in poly([V3(s.x - s.r, s.y, 0), V3(s.x, s.y - s.r, 0), V3(s.x + s.r, s.y, 0), V3(s.x, s.y + s.r, 0)]) },
      Forge.paint("speck"))
  }

  /// The rim's blocks round the floor.
  private func forgeRim() {
    let nearest = middleDepth
    var tops: [CGPath] = [], faces: [[CGPath]] = [[], []]
    let glow = CGMutablePath(), edges = CGMutablePath()
    for b in Forge.shape.rim {
      guard ahead(b.a, nearest), ahead(b.b, nearest) else { continue }
      if projection.c.pz > b.top {
        tops.append(poly([
          V3(b.a.x, b.a.y, b.top), V3(b.b.x, b.b.y, b.top), V3(b.farther.x, b.farther.y, b.top * 0.8),
          V3(b.far.x, b.far.y, b.top * 0.8),
        ]))
      }
      faces[b.dark ? 1 : 0].append(face(b.a, b.b, b.top))
      // the lava's light on the edge between two blocks
      glow.addPath(line(V3(b.b.x, b.b.y, 0.02), V3(b.b.x, b.b.y, b.top)))
      edges.addPath(line(V3(b.a.x, b.a.y, b.top), V3(b.b.x, b.b.y, b.top)))
    }
    fillAll(tops, Forge.paint("basalt", 2))
    fillAll(faces[0], Forge.paint("basalt", 0))
    fillAll(faces[1], Forge.paint("basalt", 1))
    stroke(edges, Forge.ink, 1.5)
    stroke(glow, Forge.paint("lava", 1), 2.2)
  }

  /// A flame, in a standing thing's metres: `w` wide at its foot (x, y), `h` tall.
  private func flame(_ s: Standing, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ seed: Double, _ paint: Int, _ t: Double) {
    guard h > 0.02 else { return }
    let lick = sin(t * 7 + seed) * 0.13 * w
    let p = CGMutablePath()
    p.move(to: s.at(x - w / 2, y))
    p.addQuadCurve(to: s.at(x + lick, y + h), control: s.at(x - w * 0.62, y + h * 0.5))
    p.addQuadCurve(to: s.at(x + w / 2, y), control: s.at(x + w * 0.62, y + h * 0.45))
    p.closeSubpath()
    fill(p, paint)
  }

  /// A furnace: an iron body with a tall window that fills with fire, two stacks that
  /// breathe it, the side's crown over the window. `level`: how full the side's meter is.
  private func furnace(_ s: Standing, side: String, level: Double, time t: Double) {
    let fire = Forge.fire(side), ink = inkFor(s.u * 2.6), line = Forge.ink
    let shape = { (pts: [(Double, Double)]) in path(pts.map { s.at($0.0, $0.1) }) }
    // the stacks and what comes out of them
    let up = 0.25 + 1.15 * level
    for x in [-1.35, 1.35] {
      if level > 0.01 {
        flame(s, x, 3.35, 0.72, up, x * 3, fire[0], t)
        flame(s, x, 3.35, 0.48, up * 0.7, x * 5 + 1, fire[1], t)
        flame(s, x, 3.35, 0.24, up * 0.4, x * 7 + 2, fire[2], t)
      }
      inked(shape([(x - 0.4, 1.6), (x + 0.4, 1.6), (x + 0.3, 3.3), (x - 0.3, 3.3)]), Forge.paint("iron", 1), line, ink)
      inked(shape([(x - 0.42, 3.2), (x + 0.42, 3.2), (x + 0.42, 3.44), (x - 0.42, 3.44)]), Forge.paint("iron", 2), line, ink)
    }
    // the body
    inked(shape([(-2.3, 0), (2.3, 0), (2, 1.75), (1.05, 2.75), (-1.05, 2.75), (-2, 1.75)]), Forge.paint("iron", 0), line, ink)
    fill(shape([(1.1, 0), (2.3, 0), (2, 1.75), (1.05, 2.75), (0.9, 2.75)]), Forge.paint("iron", 1))
    // the window: empty is black, full is white hot
    let (x0, x1, y0, y1) = (-0.82, 0.82, 0.42, 2.42)
    let arch = CGMutablePath()
    arch.move(to: s.at(x0, y0))
    arch.addLine(to: s.at(x0, y1 - 0.5))
    arch.addQuadCurve(to: s.at(0, y1), control: s.at(x0, y1))
    arch.addQuadCurve(to: s.at(x1, y1 - 0.5), control: s.at(x1, y1))
    arch.addLine(to: s.at(x1, y0))
    arch.closeSubpath()
    fill(arch, Forge.paint("window"))
    if level > 0.005 {
      ctx.saveGState()
      ctx.addPath(arch)
      ctx.clip()
      let h = (y1 - y0) * level
      for (k, paint, w) in [(1.0, fire[0], 0.62), (0.86, fire[1], 0.5), (0.5, fire[2], 0.34)] {
        fill(shape([(x0, y0 - 0.02), (x1, y0 - 0.02), (x1, y0 + h * k), (x0, y0 + h * k)]), paint)
        for x in [-0.55, 0, 0.55] { flame(s, x, y0 + h * k - 0.02, w, 0.12 + 0.3 * level * k, x * 9 + k * 4, paint, t) }
      }
      ctx.restoreGState()
    }
    stroke(arch, line, ink * 1.3)
    // bars across it, one for each fifth of the meter
    let bars = CGMutablePath()
    for i in 1..<5 {
      let y = y0 + (y1 - y0) * Double(i) / 5
      bars.move(to: s.at(x0, y))
      bars.addLine(to: s.at(x1, y))
    }
    stroke(bars, line, ink)
    // the side's crown over it
    inked(
      shape([(-0.5, 2.62), (0.5, 2.62), (0.62, 3.3), (0.27, 3.0), (0, 3.42), (-0.27, 3.0), (-0.62, 3.3)]),
      Forge.team(side), line, ink)
  }

  /// A torn banner on an iron pole, in a side's colour.
  private func banner(_ s: Standing, side: String, time t: Double, seed: Double) {
    let ink = inkFor(s.u * 2.4), wave = sin(t * 1.7 + seed * 2) * 0.07
    inked(box(s, -0.05, 0, 0.05, 3.1), Forge.paint("iron", 2), Forge.ink, ink * 0.7)
    let cloth: [(Double, Double)] = [
      (-0.5, 2.95), (0.5, 2.95), (0.5 + wave, 1.35), (0.28 + wave, 1.75), (0.1 + wave, 1.2), (-0.14 + wave, 1.62),
      (-0.34 + wave, 1.28), (-0.5 + wave, 1.6),
    ]
    inked(path(cloth.map { s.at($0.0, $0.1) }), Forge.team(side), Forge.ink, ink)
    fill(box(s, -0.5, 2.75, 0.5, 2.95), Forge.team(side, deep: true))
  }
}

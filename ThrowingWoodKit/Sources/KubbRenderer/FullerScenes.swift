import CoreGraphics
import Foundation
import simd

// Park, Techno and Camping made fuller (the web's src/render/park.js, arena.js and
// woods.js, web 1.36.0, number for number; the owner, 2026-12-04: "Park is too empty.
// Techno really needs more scenery to go with the look."). Drawing only: everything
// stands outside the field, takes its variety from the renderer's hash (`woodHash`, the
// web's `hash`), and never reaches the engine. A frame unit of the web (its 400 x 240
// frame) is `projection.k` points here, and a CSS px of the web's a point.
//
// Drawn only where `PitchRenderer.draw` is asked for the scenery (`scenery: true`, the
// app's match, home, cards and the TV); the bare day stays the picture the snapshot
// tests and the app icons pin, as the web's drawWorld with no look does.

/// The web's `hash` of a JavaScript number: its int32 (truncated toward zero), hashed.
func sceneryHash(_ n: Double) -> Double {
  woodHash(UInt32(truncatingIfNeeded: Int32(truncatingIfNeeded: Int(n.rounded(.towardZero)))))
}

/// Park's colours (the web's palette.js PARK).
extension PitchRenderer {
  /// Does this look's scenery move on its own (Park's clouds, kite and birds, Techno's trails,
  /// the Tournament's flags, Beach's gulls, Snow's chimney smoke, Mars's dust devil)? A
  /// board keeps drawing it between throws, at its calm rate, unless Reduce Motion holds it
  /// still (the web draws every frame). The Court's live neighbours keep the board drawing
  /// on their own (`TournamentNeighbours.running`).
  public static func sceneryMoves(_ look: String) -> Bool {
    ["day", "neon", "tournament", "beach", "snow", "minnesota", "mars"].contains(SceneID.shown(look))
  }
}

enum Park {
  static let skyTop = 0x5ea9e0, skyLow = 0xd6ecf4
  static let cloudFace = 0xffffff, cloudShade = 0xdbe9f2
  static let oak = (leaf: 0x3f7f35, lit: 0x559a43, trunk: 0x6b4a33)
  static let oakFar = (leaf: 0x4a8642, lit: 0x5c9a52, trunk: 0x6b4a33)
  static let pine = (leaf: 0x2f6447, trunk: 0x5a4030)
  static let path = 0xc9b98f, pathEdge = 0xb3a37a
  static let benchWood = 0xb5793f, benchIron = 0x2d2a26
  static let blanket = [0xd9473b, 0xf6efe0]
  static let coolerBody = 0x2f7fc4, coolerLid = 0xf6efe0
  static let crateWood = 0xd9b37a, crateKubb = 0xefd8a8
  static let binBody = 0x2f6b3e, binLid = 0x24522f
  static let lampPole = 0x2d2a26, lampGlass = 0xf6efc8
  static let kiteA = 0xe8463a, kiteB = 0xf2c418
  static let bird = 0x2d2a26
  static let shadow = (rgb: 0x16130f, a: 0.22)

  // the web's park.js tune
  static let trees = 120
  static let clouds = 7
  static let cloudDrift = 0.35  // degrees of azimuth a second
  static let birdEvery = 46.0  // s between flocks
  static let birdCross = 16.0  // s a flock takes across

  struct Tree { let x, y, h: Double; let pine: Bool; let seed: Int; let far: Bool }
  /// The tree line well back round the park, and four big shade trees nearer.
  static let treeList: [Tree] = {
    var out: [Tree] = []
    for i in 0..<trees {
      let a = sceneryHash(Double(i * 11 + 5)), b = sceneryHash(Double(i * 7 + 1))
      let x: Double, y: Double
      if i % 2 == 0 {
        x = -130 + a * 260
        y = 105 + b * 35
      } else {
        let side: Double = i % 4 == 1 ? 1 : -1
        x = side * (65 + b * 35)
        y = -60 + a * 170
      }
      out.append(
        Tree(
          x: x, y: y, h: 5 + sceneryHash(Double(i * 31 + 4)) * 3.5,
          pine: sceneryHash(Double(i * 23 + 9)) < 0.1, seed: i + 1, far: true))
    }
    for (x, y, h, seed) in [(-13.0, 24.0, 9.0, 101), (15, 21, 10, 102), (-18, 6, 9, 103), (19, -2, 9.5, 104)] {
      out.append(Tree(x: x, y: y, h: h, pine: false, seed: seed, far: false))
    }
    return out
  }()

  enum Thing { case bench, bin, lamp, cooler, crate }
  /// The park things outside the sidelines (Team A's frame: the thrower looks up +y).
  static let things: [(kind: Thing, x: Double, y: Double)] = [
    (.bench, -7, 9), (.bin, -7.1, 11.2), (.lamp, -9.4, 15.4), (.bench, 7.6, -1.5),
    (.cooler, 4.75, 10.05), (.crate, 5.75, 11.1),
  ]
  static let blanketBox = (x0: 4.5, y0: 10.0, x1: 6.3, y1: 11.4)

  /// The worn path across the far left corner, a ring of ground points.
  static let pathRing: [V3] = {
    let mid: [(Double, Double)] = [(-26, 4), (-17, 8.5), (-10.5, 12.8), (-6.6, 17), (-4.5, 24), (-4, 40)]
    let half = 0.8
    var left: [V3] = [], right: [V3] = []
    for i in 0..<mid.count {
      let (x, y) = mid[i]
      let (ax, ay) = mid[max(0, i - 1)], (bx, by) = mid[min(mid.count - 1, i + 1)]
      let dx = bx - ax, dy = by - ay, l = hypot(dx, dy)
      left.append(V3(x - dy / l * half, y + dx / l * half, 0))
      right.append(V3(x + dy / l * half, y - dx / l * half, 0))
    }
    return left + right.reversed()
  }()

  /// The clouds: azimuth (degrees from +y toward -x), elevation and size (degrees).
  static let cloudList: [(az: Double, el: Double, size: Double, seed: Int)] = (0..<clouds).map { i in
    let azimuth = -150 + Double(i) / Double(clouds) * 300
    let offset = sceneryHash(Double(i * 13 + 2)) * 30
    let elevation = 2.2 + sceneryHash(Double(i * 17 + 3)) * 6
    let size = 2.5 + sceneryHash(Double(i * 19 + 4)) * 3
    return (az: azimuth + offset, el: elevation, size: size, seed: i + 1)
  }
}

/// Techno's arena (the web's arena.js).
enum Arena {
  static let red = 0xff2a55, blue = 0x2f6bff
  static let ridgeTop = 0xff3df0, ridgeLow = 0x3d5bff, ridgeFill = 0x020308
  static let trailColors = [0xff2a55, 0x2f6bff, 0xff3df0, 0x2be4ff]
  static let ridgeR = 260.0, ridgeN = 120, ridgeLowZ = 3.0, ridgeHighZ = 15.0
  static let wall = (x: 6.5, y0: -4.5, y1: 12.5, h: 0.42)
  static let pylonH = 3.4
  static let wallNear = 3.0  // m: the wall's pieces nearer the camera are left out
  static let pulse = 2.4
  static let trailSpeed = 14.0, trailLen = 5.0

  static let ridge: [V3] = {
    let waves = [2.0, 5, 9, 14].enumerated().map { i, k in
      (k: k, ph: sceneryHash(Double(i * 7 + 3)) * .pi * 2, a: [0.38, 0.27, 0.2, 0.12][i])
    }
    return (0..<ridgeN).map { i in
      let th = Double(i) / Double(ridgeN) * .pi * 2
      var v = 0.5
      for w in waves { v += w.a * sin(w.k * th + w.ph) * 0.5 }
      if sceneryHash(Double(i * 13 + 1)) > 0.9 { v += 0.25 }
      v = max(0, min(1, v))
      return V3(sin(th) * ridgeR, 4 + cos(th) * ridgeR, ridgeLowZ + (ridgeHighZ - ridgeLowZ) * v)
    }
  }()

  /// The wall's pieces, about a metre long, round the field.
  static let wallPieces: [(V3, V3)] = {
    var out: [(V3, V3)] = []
    func run(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double) {
      let n = Int(ceil(hypot(bx - ax, by - ay)))
      for i in 0..<n {
        let t0 = Double(i) / Double(n), t1 = Double(i + 1) / Double(n)
        out.append((V3(ax + (bx - ax) * t0, ay + (by - ay) * t0, 0), V3(ax + (bx - ax) * t1, ay + (by - ay) * t1, 0)))
      }
    }
    run(-wall.x, wall.y0, wall.x, wall.y0)
    run(wall.x, wall.y0, wall.x, wall.y1)
    run(wall.x, wall.y1, -wall.x, wall.y1)
    run(-wall.x, wall.y1, -wall.x, wall.y0)
    return out
  }()

  static let pylons: [(Double, Double)] = [
    (-wall.x, wall.y0), (wall.x, wall.y0), (wall.x, wall.y1), (-wall.x, wall.y1),
  ]

  struct Trail { let across: Bool; let at, from, len, dir, off, speed: Double; let color: Int }
  static let trails: [Trail] = (0..<8).map { i in
    let across = i % 2 == 0
    let v = across ? 20 + 4 * floor(sceneryHash(Double(i * 3 + 1)) * 6) : 0
    let u =
      across
      ? 0 : (sceneryHash(Double(i * 5 + 2)) < 0.5 ? -1 : 1) * (12 + 4 * floor(sceneryHash(Double(i * 7)) * 4))
    return Trail(
      across: across, at: across ? v : u, from: across ? -60 : 14, len: across ? 120 : 60,
      dir: sceneryHash(Double(i * 11 + 4)) < 0.5 ? 1 : -1, off: sceneryHash(Double(i * 17 + 5)),
      speed: trailSpeed * (0.7 + sceneryHash(Double(i * 19 + 6)) * 0.6), color: trailColors[i % trailColors.count])
  }
}

/// Camping's woods (the web's woods.js).
enum Woods {
  static let rows = 3, step = 1.7, rowGap = 2.2, low = 2.4, high = 4.2, fireReach = 8.0
  /// frame units (of 240): a nearer pine, taller than this on the screen, is not drawn
  static let tallest = 200.0
  static let pine = 0x050b0c, far = 0x08110f, lit = 0x2a1a0f

  struct Pine { let x, y, h: Double; let row: Int }
  static let pines: [Pine] = {
    let C = Night.clearing
    var out: [Pine] = []
    var n = 0
    for r in 0..<rows {
      let off = 0.8 + Double(r) * rowGap
      let x0 = C.x0 - off, x1 = C.x1 + off, y0 = C.y0 - off, y1 = C.y1 + off
      for (ax, ay, bx, by) in [(x0, y1, x1, y1), (x1, y1, x1, y0), (x1, y0, x0, y0), (x0, y0, x0, y1)] {
        let len = hypot(bx - ax, by - ay)
        let k = Int(ceil(len / step))
        for i in 0..<k {
          n += 1
          let u = (Double(i) + 0.3 + sceneryHash(Double(n * 7 + 1)) * 0.4) / Double(k)
          let j = (sceneryHash(Double(n * 11 + 2)) - 0.5) * 0.9
          let nx = by - ay, ny = ax - bx
          let nl = hypot(nx, ny)
          out.append(
            Pine(
              x: ax + (bx - ax) * u + nx / nl * j * -1, y: ay + (by - ay) * u + ny / nl * j * -1,
              h: low + (high - low) * sceneryHash(Double(n * 13 + 3)) + Double(r) * 0.5, row: r))
        }
      }
    }
    return out
  }()
}

private let deg = Double.pi / 180

/// A thing standing on the ground, as the web's standAt gives it: its foot on the screen,
/// the points a metre is there, its depth and the camera's roll there.
struct Standing {
  let base: CGPoint
  let u: Double
  let depth: Double
  let cos: Double, sin: Double
  /// A point `mx` metres across and `my` up from the foot, on the screen.
  func at(_ mx: Double, _ my: Double) -> CGPoint {
    let x = mx * u, y = -my * u
    return CGPoint(x: base.x + x * cos - y * sin, y: base.y + x * sin + y * cos)
  }
}

extension Painter {
  /// The depth of the pitch's middle along the camera (the web's middleDepth): scenery
  /// nearer than this is left out, so the low cameras never look through a tree.
  var middleDepth: Double { projection.view(V3(0, 4, 0)).z }

  /// The camera's own roll, 0 with a level one. Scenery stands upright on the screen, as the
  /// web draws it: only the wood and the stakes lean out with a camera that looks down.
  var roll: Double {
    let r = projection.c.right, up = simd_cross(r, projection.c.forward)
    return up.z > 0.01 ? atan2(r.z, up.z) : 0
  }

  /// The web's standAt: nil behind the camera, nearer than `nearest`, or wholly off the
  /// screen for a thing `size` metres across.
  func stand(_ x: Double, _ y: Double, nearest: Double, size: Double) -> Standing? {
    let p = V3(x, y, 0)
    let v = projection.view(p)
    guard v.z >= max(nearest, PitchProjection.near) else { return nil }
    let base = projection.screen(v)
    let u = unit(v.z)
    let r = size * u
    let W = projection.size.width, H = projection.size.height
    if base.x + r < 0 || base.x - r > W || base.y - r * 2 > H || base.y + r < 0 { return nil }
    let a = roll
    return Standing(base: base, u: u, depth: v.z, cos: Foundation.cos(a), sin: Foundation.sin(a))
  }

  /// The web's inkFor: the ink line (pt) of a thing `tall` points high.
  func inkFor(_ tall: Double) -> Double { min(3, max(1, tall * 0.045)) }

  func inked(_ p: CGPath, _ fill: Int, _ inkColor: Int, _ w: Double) {
    self.fill(p, fill)
    if w > 0 { stroke(p, inkColor, w) }
  }

  /// A rectangle in a standing thing's metres: `x0` across, from `y0` to `y1` up.
  func box(_ s: Standing, _ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> CGPath {
    path([s.at(x0, y0), s.at(x1, y0), s.at(x1, y1), s.at(x0, y1)])
  }

  /// A direction from the eye, azimuth degrees from +y toward -x and elevation, on the
  /// screen (the web's skyPoint).
  func skyPoint(_ az: Double, _ el: Double) -> CGPoint? {
    let a = az * deg, e = el * deg
    return direction(V3(-Foundation.sin(a) * Foundation.cos(e), Foundation.cos(a) * Foundation.cos(e), Foundation.sin(e)))
  }

  /// Points across a degree of sky.
  var pointsPerDegree: Double { deg * projection.c.f * projection.k }

  // ---------- Park ----------

  /// Park's sky over the horizon: the summer gradient, the clouds drifting, the kite and
  /// now and then a few birds (none under Reduce Motion, `still`).
  func parkSky(_ left: CGPoint, _ right: CGPoint, time t: Double, still: Bool) {
    skyGradient(left, right, [(0, Park.skyTop, 1), (1, Park.skyLow, 1)])
    for c in Park.cloudList {
      let az = (c.az + t * Park.cloudDrift + 180).truncatingRemainder(dividingBy: 360) - 180
      parkCloud(c, az: az)
    }
    kite(t)
    if !still { birds(t) }
  }

  private func parkCloud(_ c: (az: Double, el: Double, size: Double, seed: Int), az: Double) {
    guard let p = skyPoint(az, c.el) else { return }
    let r = c.size * pointsPerDegree
    let puffs: [(Double, Double, Double)] = [(-0.62, 0, 0.36), (-0.22, -0.14, 0.5), (0.24, -0.2, 0.42), (0.6, -0.02, 0.32)]
    func shape(_ dy: Double) -> CGPath {
      let m = CGMutablePath()
      for (ox, oy, rr) in puffs {
        let k = 0.85 + sceneryHash(Double(c.seed * 7) + ox * 10) * 0.3
        let rad = rr * r * k
        m.addEllipse(in: CGRect(x: p.x + ox * r - rad, y: p.y + oy * r + dy - rad, width: 2 * rad, height: 2 * rad))
      }
      m.addRect(CGRect(x: p.x - r * 0.9, y: p.y + dy, width: r * 1.8, height: r * 0.18))
      return m
    }
    ctx.saveGState()
    fillNonZero(shape(r * 0.08), Park.cloudShade)
    fillNonZero(shape(0), Park.cloudFace)
    ctx.restoreGState()
    fill(path([
      CGPoint(x: p.x - r * 0.9, y: p.y + r * 0.12), CGPoint(x: p.x + r * 0.9, y: p.y + r * 0.12),
      CGPoint(x: p.x + r * 0.9, y: p.y + r * 0.26), CGPoint(x: p.x - r * 0.9, y: p.y + r * 0.26),
    ]), Park.cloudShade)
  }

  /// Fills overlapping shapes as one (the canvas's nonzero rule).
  private func fillNonZero(_ p: CGPath, _ rgb: Int) {
    guard let c = paint(rgb, 1) else { return }
    ctx.setFillColor(c)
    ctx.addPath(p)
    ctx.fillPath(using: .winding)
  }

  private func kite(_ t: Double) {
    let az = 14 + sin(t * 0.21) * 2.5, el = 8.5 + sin(t * 0.37) * 0.8
    guard let p = skyPoint(az, el) else { return }
    let s = 0.6 * pointsPerDegree
    let tilt = sin(t * 0.9) * 0.12
    let w = max(0.6, min(2, s * 0.06))
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y)
    ctx.rotate(by: tilt)
    let line = CGMutablePath()
    line.move(to: CGPoint(x: 0, y: s * 0.9))
    line.addQuadCurve(to: CGPoint(x: s * 1.4, y: s * 20), control: CGPoint(x: s * 2, y: s * 6))
    stroke(line, 0x16130f, 1, alpha: 0.45)
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: 0, y: s * 0.9))
    for i in 1...6 { tail.addLine(to: CGPoint(x: sin(t * 3 + Double(i)) * s * 0.25, y: s * (0.9 + Double(i) * 0.4))) }
    stroke(tail, Park.kiteA, w)
    for (dx, rgb) in [(-1.0, Park.kiteA), (1, Park.kiteB)] {
      inked(
        path([
          CGPoint(x: 0, y: -s), CGPoint(x: dx * s * 0.62, y: -s * 0.18), CGPoint(x: 0, y: s * 0.9),
        ]), rgb, Park.bird, w)
    }
    ctx.restoreGState()
  }

  private func birds(_ t: Double) {
    let phase = t.truncatingRemainder(dividingBy: Park.birdEvery)
    guard phase <= Park.birdCross else { return }
    let n = floor(t / Park.birdEvery)
    let dir: Double = sceneryHash(n * 3 + 1) < 0.5 ? 1 : -1
    let u = phase / Park.birdCross
    let az0 = -55 + 110 * u
    let el0 = 4 + sceneryHash(n * 5 + 2) * 4
    let s = 0.3 * pointsPerDegree
    let m = CGMutablePath()
    for i in 0..<5 {
      let odd = i % 2 == 1
      guard
        let p = skyPoint(
          dir * (az0 - (odd ? 1.6 : 0) - Double(i) * 0.9), el0 + (odd ? 0.9 : 0) + Double(i) * 0.35)
      else { continue }
      let flap = sin(t * 9 + Double(i) * 1.7) * 0.35
      m.move(to: CGPoint(x: p.x - s, y: p.y - s * (0.25 + flap)))
      m.addLine(to: p)
      m.addLine(to: CGPoint(x: p.x + s, y: p.y - s * (0.25 + flap)))
    }
    stroke(m, Park.bird, 1.3)
  }

  /// Park's things on the ground: the path, the blanket, the tree line in one go, then
  /// the shade trees, the odd pine and the park things far to near.
  func parkThings() {
    let nearest = middleDepth
    let ring = projection.polygon(Park.pathRing)
    if ring.count >= 3 {
      let p = path(ring)
      fill(p, Park.path)
      stroke(p, Park.pathEdge, 1.2)
    }
    if projection.view(V3(5.4, 10.7, 0)).z >= nearest { blanket() }
    let eye = projection.c.eye, f = projection.c.forward
    func depth(_ x: Double, _ y: Double) -> Double { dot(V3(x, y, 0) - eye, f) }
    let line = Park.treeList.filter { $0.far && !$0.pine }.sorted { depth($0.x, $0.y) > depth($1.x, $1.y) }
    var oaksFar: [(Standing, Double, Int)] = []
    for t in line {
      if let s = stand(t.x, t.y, nearest: nearest, size: t.h * 0.6) { oaksFar.append((s, t.h, t.seed)) }
    }
    oaks(oaksFar, leaf: Park.oakFar.leaf, lit: Park.oakFar.lit, trunk: Park.oakFar.trunk)
    enum Item { case tree(Park.Tree), thing(Park.Thing) }
    var items: [(x: Double, y: Double, item: Item)] = Park.treeList.filter { !$0.far || $0.pine }.map {
      (x: $0.x, y: $0.y, item: .tree($0))
    }
    items += Park.things.map { (x: $0.x, y: $0.y, item: .thing($0.kind)) }
    for i in items.sorted(by: { depth($0.x, $0.y) > depth($1.x, $1.y) }) {
      switch i.item {
      case .tree(let t):
        guard let s = stand(t.x, t.y, nearest: nearest, size: t.h * 0.6) else { continue }
        if t.pine { parkPine(s, t.h) } else { oaks([(s, t.h, t.seed)], leaf: Park.oak.leaf, lit: Park.oak.lit, trunk: Park.oak.trunk) }
      case .thing(let k):
        let size: Double = k == .bench ? 2 : k == .lamp ? 4 : 1
        guard let s = stand(i.x, i.y, nearest: nearest, size: size) else { continue }
        switch k {
        case .bench: bench(s)
        case .bin: bin(s)
        case .lamp: lamp(s)
        case .cooler: cooler(s)
        case .crate: crate(s)
        }
      }
    }
  }

  /// Round-canopy trees in four fills (the web's oaks): trunks, the crowns' ink, the
  /// crowns and their lit side up and to the left.
  func oaks(_ trees: [(Standing, Double, Int)], leaf: Int, lit: Int, trunk: Int) {
    let trunks = CGMutablePath()
    var rounds: [(c: CGPoint, r: Double, s: Standing)] = []
    var w = 0.0
    for (s, h, seed) in trees {
      let tall = s.u * h
      guard tall >= 3 else { continue }
      w = max(w, inkFor(tall))
      let tw = h * 0.055
      trunks.addPath(path([s.at(-tw * 1.3, 0), s.at(-tw, h * 0.42), s.at(tw, h * 0.42), s.at(tw * 1.3, 0)]))
      let cy = h * 0.66, R = h * 0.3
      for i in 0..<4 {
        let a = Double(i) / 4 * .pi * 2 + sceneryHash(Double(seed * 17 + i)) * 1.2
        let d = R * (0.45 + sceneryHash(Double(seed * 29 + i)) * 0.2)
        let rr = R * (0.62 + sceneryHash(Double(seed * 41 + i)) * 0.22)
        rounds.append((s.at(cos(a) * d * 1.15, cy - sin(a) * d * 0.75), rr * s.u, s))
      }
      rounds.append((s.at(0, cy + R * 0.25), R * 0.7 * s.u, s))
    }
    guard !rounds.isEmpty else { return }
    inked(trunks, trunk, ink, w)
    func circles(grow: Double, k: Double = 1, dx: Double = 0, dy: Double = 0) -> CGPath {
      let m = CGMutablePath()
      for q in rounds {
        let r = q.r * k + grow
        // dx, dy: a share of the round's own size, across and up on the screen
        let c = CGPoint(x: q.c.x + q.r * dx, y: q.c.y + q.r * dy)
        m.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
      }
      return m
    }
    fillNonZero(circles(grow: w / 2), ink)
    fillNonZero(circles(grow: 0), leaf)
    fillNonZero(circles(grow: 0, k: 0.55, dx: -0.18, dy: -0.22), lit)
  }

  /// The web's scenery.js pine, in Park's colours.
  private func parkPine(_ s: Standing, _ h: Double) {
    let tall = s.u * h
    guard tall >= 3 else { return }
    let w = inkFor(tall)
    let tw = h * 0.07
    inked(box(s, -tw, 0, tw, h * 0.16), Park.pine.trunk, ink, w)
    for i in 0..<3 {
      let base = h * (0.12 + Double(i) * 0.26), top = base + h * 0.42, half = h * (0.3 - Double(i) * 0.07)
      inked(path([s.at(-half, base), s.at(0, top), s.at(half, base)]), Park.pine.leaf, ink, w)
    }
  }

  private func shadowUnder(_ s: Standing, _ wide: Double) {
    let m = CGMutablePath()
    m.addEllipse(
      in: CGRect(x: -wide * s.u, y: -wide * s.u * 0.22, width: 2 * wide * s.u, height: 2 * wide * s.u * 0.22),
      transform: CGAffineTransform(translationX: s.base.x, y: s.base.y))
    fill(m, Park.shadow.rgb, alpha: Park.shadow.a)
  }

  private func bench(_ s: Standing) {
    guard s.u * 1.6 >= 4 else { return }
    let w = inkFor(s.u)
    let half = 0.8
    shadowUnder(s, 0.85)
    let legs = CGMutablePath()
    legs.addPath(box(s, -half * 0.86, 0, -half * 0.86 + 0.06, 0.45))
    legs.addPath(box(s, half * 0.86 - 0.06, 0, half * 0.86, 0.45))
    inked(legs, Park.benchIron, Park.benchIron, w)
    let back = CGMutablePath()
    back.addPath(box(s, -half, 0.73, half, 0.86))
    back.addPath(box(s, -half, 0.55, half, 0.68))
    inked(back, Park.benchWood, Park.bird, w)
    inked(box(s, -half * 1.02, 0.38, half * 1.02, 0.48), Park.benchWood, Park.bird, w)
  }

  private func bin(_ s: Standing) {
    guard s.u >= 4 else { return }
    let w = inkFor(s.u)
    shadowUnder(s, 0.3)
    inked(path([s.at(-0.24, 0.8), s.at(-0.2, 0), s.at(0.2, 0), s.at(0.24, 0.8)]), Park.binBody, Park.bird, w)
    inked(box(s, -0.27, 0.8, 0.27, 0.9), Park.binLid, Park.bird, w)
  }

  private func lamp(_ s: Standing) {
    guard s.u * 3.6 >= 5 else { return }
    let w = inkFor(s.u * 3.6)
    shadowUnder(s, 0.25)
    inked(box(s, -0.05, 0, 0.05, 3.3), Park.lampPole, Park.lampPole, w * 0.6)
    inked(path([s.at(-0.16, 3.3), s.at(-0.2, 3.65), s.at(0.2, 3.65), s.at(0.16, 3.3)]), Park.lampGlass, Park.bird, w)
    inked(path([s.at(-0.26, 3.65), s.at(0, 3.85), s.at(0.26, 3.65)]), Park.lampPole, Park.bird, w)
  }

  private func cooler(_ s: Standing) {
    guard s.u >= 4 else { return }
    let w = inkFor(s.u)
    inked(box(s, -0.3, 0, 0.3, 0.36), Park.coolerBody, Park.bird, w)
    inked(box(s, -0.32, 0.34, 0.32, 0.44), Park.coolerLid, Park.bird, w)
  }

  /// The kubb box, open: a low crate with the tops of a few kubbs showing.
  private func crate(_ s: Standing) {
    guard s.u >= 4 else { return }
    let w = inkFor(s.u)
    for i in 0..<4 {
      let x = -0.3 + Double(i) * 0.15
      inked(box(s, x, 0.2, x + 0.12, 0.4), Park.crateKubb, Park.bird, w * 0.7)
    }
    inked(box(s, -0.38, 0, 0.38, 0.26), Park.crateWood, Park.bird, w)
  }

  /// The picnic blanket: a gingham cloth on the grass, three by four squares.
  private func blanket() {
    let b = Park.blanketBox
    let nx = 4, ny = 3
    let dx = (b.x1 - b.x0) / Double(nx), dy = (b.y1 - b.y0) / Double(ny)
    for k in 0..<2 {
      let m = CGMutablePath()
      for i in 0..<nx {
        for j in 0..<ny where (i + j) % 2 == k {
          let ax = b.x0 + Double(i) * dx, ay = b.y0 + Double(j) * dy
          let p = projection.polygon([V3(ax, ay, 0), V3(ax + dx, ay, 0), V3(ax + dx, ay + dy, 0), V3(ax, ay + dy, 0)])
          if p.count >= 3 { m.addPath(path(p)) }
        }
      }
      fill(m, Park.blanket[k])
    }
    let edge = projection.polygon([V3(b.x0, b.y0, 0), V3(b.x1, b.y0, 0), V3(b.x1, b.y1, 0), V3(b.x0, b.y1, 0)])
    if edge.count >= 3 { stroke(path(edge), Park.bird, 1) }
  }

  // ---------- Techno ----------

  /// A segment between two world points on the screen, clipped at the near plane.
  private func segment(_ a: V3, _ b: V3, into m: CGMutablePath) {
    var va = projection.view(a), vb = projection.view(b)
    let near = PitchProjection.near
    if va.z < near && vb.z < near { return }
    if va.z < near { va += (vb - va) * ((near - va.z) / (vb.z - va.z)) }
    if vb.z < near { vb += (va - vb) * ((near - vb.z) / (va.z - vb.z)) }
    m.move(to: projection.screen(va))
    m.addLine(to: projection.screen(vb))
  }

  /// Light: the path stroked wide and faint, then thin and bright (no shadow blur).
  private func strokeTwice(_ m: CGPath, _ rgb: Int, wide: Double = 3.2, thin: Double = 1) {
    stroke(m, rgb, wide, alpha: 0.22)
    stroke(m, rgb, thin)
  }

  /// The ridge on the horizon, before the floor: a dark body and its wireframe, the
  /// crest magenta to blue at its foot.
  func arenaRidge() {
    let c = projection.c
    let N = Arena.ridge.count
    func front(_ p: V3) -> Bool { dot(p - c.eye, c.forward) > 1 }
    let body = CGMutablePath()
    let crest = CGMutablePath(), wire = CGMutablePath()
    func P(_ p: V3, _ u: Double) -> V3 { V3(p.x, p.y, p.z * u) }
    for i in 0..<N {
      let a = Arena.ridge[i], b = Arena.ridge[(i + 1) % N]
      guard front(a) || front(b) else { continue }
      let q = projection.polygon([a, b, V3(b.x, b.y, -2), V3(a.x, a.y, -2)])
      if q.count >= 3 { body.addPath(path(q)) }
      segment(P(a, 1), P(b, 1), into: crest)
      segment(P(a, 0.5), P(b, 0.5), into: wire)
      segment(P(a, 0.5), P(b, 1), into: wire)
      segment(P(a, 0.5), P(b, 0), into: wire)
      if i % 2 == 0 { segment(P(a, 0), P(a, 1), into: wire) }
    }
    guard !body.isEmpty else { return }
    fill(body, Arena.ridgeFill)
    // the gradient from the crest's colour to the foot's, over the ridge's height on screen
    guard let hz = projection.project(c.eye + V3(c.fx, c.fy, 0) * (5000 / max(hypot(c.fx, c.fy), 0.001)))
    else { return }
    let H = projection.size.height
    let g = CGGradient(
      colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
      colors: [color(Arena.ridgeTop), color(Arena.ridgeLow)] as CFArray, locations: [0, 1])
    guard let g else { return }
    func gradientStroke(_ m: CGPath, _ width: Double, _ alpha: Double) {
      ctx.saveGState()
      ctx.addPath(m)
      ctx.setLineWidth(width)
      ctx.replacePathWithStrokedPath()
      ctx.clip()
      ctx.setAlpha(alpha)
      ctx.drawLinearGradient(
        g, start: CGPoint(x: 0, y: hz.y - H * 0.14), end: CGPoint(x: 0, y: hz.y),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
      ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.setBlendMode(.plusLighter)
    gradientStroke(crest, 3.2, 0.22)
    gradientStroke(crest, 1, 1)
    gradientStroke(wire, 0.8, 0.45)
    ctx.restoreGState()
  }

  /// The trails on the far grid, the wall of light round the field and the pylons.
  func arena(_ scene: PitchScene, time t: Double, still: Bool) {
    let c = projection.c
    let nearest = middleDepth
    let turned = scene.neighboursTurned
    func colorOf(_ y: Double) -> Int { (y < 4) != turned ? Arena.red : Arena.blue }
    func nearOf(_ x: Double, _ y: Double) -> Double { dot(V3(x, y, 0) - c.eye, c.forward) }
    let h = Arena.wall.h
    ctx.saveGState()
    ctx.setBlendMode(.plusLighter)
    if !still {
      for tr in Arena.trails {
        let run = (tr.off * tr.len + t * tr.speed).truncatingRemainder(dividingBy: tr.len)
        let head = tr.dir > 0 ? tr.from + run : tr.from + tr.len - run
        for k in 0..<3 {
          let a = head - tr.dir * Double(k) * (Arena.trailLen / 3)
          let b = head - tr.dir * Double(k + 1) * (Arena.trailLen / 3)
          let m = CGMutablePath()
          if tr.across { segment(V3(a, tr.at, 0), V3(b, tr.at, 0), into: m) } else {
            segment(V3(tr.at, a, 0), V3(tr.at, b, 0), into: m)
          }
          stroke(m, tr.color, 1.6, alpha: 0.85 - Double(k) * 0.28)
        }
      }
    }
    for rgb in [Arena.red, Arena.blue] {
      let pieces = Arena.wallPieces.filter { piece in
        let (a, b) = piece
        return colorOf((a.y + b.y) / 2) == rgb && nearOf((a.x + b.x) / 2, (a.y + b.y) / 2) >= Arena.wallNear
      }
      guard !pieces.isEmpty else { continue }
      let pane = CGMutablePath(), lines = CGMutablePath()
      for (a, b) in pieces {
        let q = projection.polygon([a, b, b + V3(0, 0, h), a + V3(0, 0, h)])
        if q.count >= 3 { pane.addPath(path(q)) }
        segment(a + V3(0, 0, h), b + V3(0, 0, h), into: lines)
        segment(a, b, into: lines)
      }
      fill(pane, rgb, alpha: 0.14)
      strokeTwice(lines, rgb, wide: 4, thin: 1.4)
    }
    for (x, y) in Arena.pylons {
      guard nearOf(x, y) >= nearest, let top = projection.project(V3(x, y, Arena.pylonH)) else { continue }
      let rgb = colorOf(y)
      let post = CGMutablePath()
      segment(V3(x, y, 0), V3(x, y, Arena.pylonH), into: post)
      strokeTwice(post, rgb, wide: 6, thin: 1.8)
      let rings = CGMutablePath()
      for i in 0..<3 {
        let z = Arena.pylonH * (0.45 + Double(i) * 0.22)
        let r = 0.28 + 0.06 * sin(t * 2.2 + Double(i) * 1.3 + x)
        let q = ringPoints(x, y, z, r)
        if q.count >= 3 { rings.addPath(path(q)) }
      }
      strokeTwice(rings, rgb)
      let u = still ? 0.4 : (t + (x + y) * 0.1).truncatingRemainder(dividingBy: Arena.pulse) / Arena.pulse
      let floorRing = ringPoints(x, y, 0, 0.3 + u * 1.6)
      if floorRing.count >= 3 { stroke(path(floorRing), rgb, 1.2, alpha: 0.8 * (1 - u)) }
      let r = max(1.2, 0.12 * unit(projection.view(V3(x, y, Arena.pylonH)).z))
      let glow = CGMutablePath()
      glow.addEllipse(in: CGRect(x: top.x - r * 2.2, y: top.y - r * 2.2, width: r * 4.4, height: r * 4.4))
      fill(glow, rgb, alpha: 0.35)
      let head = CGMutablePath()
      head.addEllipse(in: CGRect(x: top.x - r * 0.8, y: top.y - r * 0.8, width: r * 1.6, height: r * 1.6))
      fill(head, 0xffffff)
    }
    ctx.restoreGState()
  }

  private func ringPoints(_ cx: Double, _ cy: Double, _ z: Double, _ r: Double) -> [CGPoint] {
    projection.polygon((0..<16).map { i in
      let a = Double(i) / 16 * .pi * 2
      return V3(cx + cos(a) * r, cy + sin(a) * r, z)
    })
  }

  // ---------- Camping ----------

  /// Pines round the clearing's rim on a dark floor of their own, so the edge reads as a
  /// wood and not a cliff; the nearest row lit warm on the side facing the fire.
  func woods(time: Double) {
    let C = Night.clearing
    let nearest = middleDepth
    let fire = projection.campfireLight()
    let fs = projection.project(fire)
    let W = 0.8 + Double(Woods.rows) * Woods.rowGap
    let floor = CGMutablePath()
    for (x0, y0, x1, y1) in [
      (C.x0 - W, C.y1, C.x1 + W, C.y1 + W), (C.x0 - W, C.y0 - W, C.x1 + W, C.y0),
      (C.x0 - W, C.y0, C.x0, C.y1), (C.x1, C.y0, C.x1 + W, C.y1),
    ] {
      let q = projection.polygon([V3(x0, y0, 0), V3(x1, y0, 0), V3(x1, y1, 0), V3(x0, y1, 0)])
      if q.count >= 3 { floor.addPath(path(q)) }
    }
    fill(floor, Woods.pine)
    let eye = projection.c.eye, f = projection.c.forward
    let sorted = Woods.pines.sorted { dot(V3($0.x, $0.y, 0) - eye, f) > dot(V3($1.x, $1.y, 0) - eye, f) }
    var lit: [(Standing, Double, Double, Double)] = []
    for row in [2, 1, 0] {
      let m = CGMutablePath()
      for p in sorted where p.row == row {
        guard let s = stand(p.x, p.y, nearest: nearest, size: p.h * 0.5) else { continue }
        let tall = s.u * p.h
        guard tall >= 3, tall / projection.k <= Woods.tallest else { continue }
        pinePath(m, s, p.h)
        let d = hypot(p.x - fire.x, p.y - fire.y)
        if row == 0, d < Woods.fireReach, let fs {
          lit.append((s, p.h, fs.x < s.base.x ? -1 : 1, 1 - d / Woods.fireReach))
        }
      }
      fill(m, row == 0 ? Woods.pine : Woods.far)
    }
    guard !lit.isEmpty else { return }
    for (lo, a) in [(0.0, 0.12), (0.33, 0.2), (0.66, 0.3)] {
      let m = CGMutablePath()
      for (s, h, side, w) in lit where w >= lo && w < lo + 0.34 {
        for i in 0..<3 {
          let base = h * (0.1 + Double(i) * 0.26), top = base + h * 0.44, half = h * (0.3 - Double(i) * 0.07)
          m.addPath(path([s.at(0, top), s.at(side * half, base), s.at(0, base)]))
        }
      }
      fill(m, Woods.lit, alpha: a)
    }
  }

  private func pinePath(_ m: CGMutablePath, _ s: Standing, _ h: Double) {
    let tw = h * 0.05
    m.addPath(path([s.at(-tw, 0), s.at(-tw, h * 0.16), s.at(tw, h * 0.16), s.at(tw, 0)]))
    for i in 0..<3 {
      let base = h * (0.1 + Double(i) * 0.26), top = base + h * 0.44, half = h * (0.3 - Double(i) * 0.07)
      m.addPath(path([s.at(-half, base), s.at(0, top), s.at(half, base)]))
    }
  }
}

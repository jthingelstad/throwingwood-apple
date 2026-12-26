import CoreGraphics
import Foundation
import simd

// The Court, Tournament, Beach, Snow, Mars and Black & White made fuller (the web's
// court.js, tournament.js, beach.js, minnesota.js, mars.js and mono.js of web 1.40.0,
// number for number; the owner, 2026-12-04: "do them all. I love the idea of court having
// a pitch on either side… both live just like in tournament… it has the feel of an indoor
// Kubb court then."). Drawing only, all of it outside the player's field, as in
// FullerScenes.swift: a web frame px is a point here, `Standing.u` the web's `s`.
//
// Drawn only where `PitchRenderer.draw` is asked for the scenery (`scenery: true`). The
// Court's hall (now the web's wider one, with its pillars and trusses) is drawn either way;
// Snow's far tree row moves back only with the scenery, so the bare picture keeps it.

/// The Court (the web's court.js): a hall of three courts, the player's in the middle.
enum Court {
  static let hall = (x: 15.5, y0: -11.0, y1: 19.0)
  struct Board { let x, y, hx, hy, hz: Double }
  /// The engine's boards (core/scenes "court"), drawn here round each neighbour.
  static let boards = [
    Board(x: -3.525, y: 4, hx: 0.025, hy: 7.55, hz: 0.15), Board(x: 3.525, y: 4, hx: 0.025, hy: 7.55, hz: 0.15),
    Board(x: 0, y: -3.525, hx: 3.5, hy: 0.025, hz: 0.15), Board(x: 0, y: 11.525, hx: 3.5, hy: 0.025, hz: 0.15),
  ]
  static let boardPaint = (x: 0xa8bbbe, y: 0xc2d0cc, top: 0xf7eedb)
  static let pitch = 0x25827f, blue = 0x2d6383, line = 0xfff8dc, enclosure = 0x6e9e94, box = 0x548b83, seam = 0x0e2228
  static let kit = [0xc8553d, 0x2d6383, 0xe0b34a, 0x3e7c4f, 0x5b4a7a]
  static let net = (x: 4.0, h: 1.1)

  struct Bench { let x, y: Double; let seed: Int }
  /// Benches against the side walls, symmetric about the pitch's centre.
  static let benches: [Bench] = [(13.9, -1.5), (13.9, 7.0), (13.9, 13.5)].enumerated().flatMap { i, b in
    [Bench(x: b.0, y: b.1, seed: i * 2 + 1), Bench(x: -b.0, y: 8 - b.1, seed: i * 2 + 2)]
  }
  /// Club banners on both end walls: a club's two colours, no words or emblems.
  static let banners: [(x: Double, c: (Int, Int))] = [-11.0, -6.5, 6.5, 11].enumerated().map { i, x in
    (x: x, c: (kit[i % kit.count], kit[(i + 2) % kit.count]))
  }

  /// The still courts, where the engine's row puts the live ones: x -8 and +8.
  static let neighbours: [NeighbourPitch] = [(-8.0, ["b1", "b3"]), (8.0, ["a2"])].enumerated().map { i, n in
    NeighbourPitch(number: i + 2, dx: n.0, dy: 0, pieces: standardPieces(i + 21, n.1))
  }
  static let turnedNeighbours = neighbours.map { n in
    NeighbourPitch(number: n.number, dx: -n.dx, dy: -n.dy, pieces: n.pieces.map(NeighbourField.halfTurned))
  }

  /// The web's standardPieces: both baselines, the king, a field kubb or two and a baton
  /// lying past the far line, with its stakes.
  static func standardPieces(_ seed: Int, _ downs: [String]) -> [Piece] {
    func kubb(_ id: String, _ team: String, _ x: Double, _ y: Double, down: Bool) -> Piece {
      down
        ? Piece(id: id, kind: "kubb", team: team, x: x, y: y, z: 0.035, qw: 0.7071, qx: 0.7071, qy: 0, qz: 0)
        : Piece(id: id, kind: "kubb", team: team, x: x, y: y, z: 0.075, qw: 1, qx: 0, qy: 0, qz: 0)
    }
    var out: [Piece] = []
    for i in 0..<5 {
      let x = Double(i - 2)
      out.append(kubb("a\(i)", "A", x, 0, down: downs.contains("a\(i)")))
      out.append(kubb("b\(i)", "B", x, 8, down: downs.contains("b\(i)")))
    }
    out.append(Piece(id: "king", kind: "king", team: nil, x: 0, y: 4, z: 0.15, qw: 1, qx: 0, qy: 0, qz: 0))
    let s = Double(seed)
    out.append(kubb("f1", "A", -1.2 + sceneryHash(s) * 2.4, 5.3, down: false))
    if sceneryHash(s * 3) > 0.4 { out.append(kubb("f2", "B", 1 - sceneryHash(s * 5) * 2, 2.6, down: false)) }
    out.append(
      Piece(id: "baton", kind: "baton", team: nil, x: 1.4 - sceneryHash(s * 7) * 2.8, y: 8.6, z: 0.022,
            qw: 0.7071, qx: 0.7071, qy: 0, qz: 0))
    for (x, y) in [(-2.5, 0.0), (2.5, 0), (-2.5, 4), (2.5, 4), (-2.5, 8), (2.5, 8)] {
      out.append(Piece(id: "stake", kind: "stake", team: nil, x: x, y: y, z: 0.075, qw: 1, qx: 0, qy: 0, qz: 0))
    }
    return out
  }
}

/// The Tournament's club canopies and flags round the grid (the web's tournament.js tune).
enum Clubs {
  /// The canopy that stands with or without the clubs' own (`tune.tent`).
  static let canopy = (x: 12.0, y: 26.0, w: 6.0, h: 2.6)
  struct Tent { let x, y, w, h: Double; let roof: (Int, Int) }
  static let tents = [
    Tent(x: -13, y: 25.5, w: 5, h: 2.5, roof: (0xffffff, 0xb8322a)),
    Tent(x: -18.5, y: 4, w: 5, h: 2.5, roof: (0xffffff, 0x2f7a3f)),
    Tent(x: 18.5, y: 10, w: 5, h: 2.5, roof: (0xf2c230, 0x1f3a7a)),
  ]
  static let flags: [Double] = [-26, -21, -16, -8, -3, 2, 7, 18, 23, 28]
  static let flagsY = 30.0, flagH = 4.2
  static let leg = 0xd7d0c2
  static let colours: [(Int, Int)] = [
    (0xb8322a, 0xffffff), (0x1f3a7a, 0xf2c230), (0x2f7a3f, 0xffffff), (0xf2c230, 0x16130f),
    (0x6b3fa0, 0xffffff), (0xe2702b, 0x1f3a7a),
  ]
}

/// Beach's lifeguard chair, sandcastle and gulls (the web's beach.js tune).
enum Shore {
  static let lifeguard = (x: -7.4, y: 10.3, h: 2.6)
  static let castle = (x: 4.3, y: 5.4)
  static let gulls = 4
  static let pole = 0xefe6d6, hull = 0xe5484d, sand = 0xe8cf98, shade = 0xdcbd80
}

/// Snow's warming hut, fish house and sled (the web's minnesota.js tune).
enum Winter {
  struct House { let w, h, pitch: Double; let wall, roof: Int; let chimney: Bool }
  static let hut = (x: -15.0, y: 29.0)
  static let fishHouse = (x: 19.0, y: 36.0)
  static let sled = (x: 4.7, y: 7.3)
  static let hutHouse = House(w: 4, h: 2.4, pitch: 0.42, wall: 0x8a5a3c, roof: 0x5d3b2a, chimney: true)
  static let fishHut = House(w: 2.2, h: 1.9, pitch: 0.3, wall: 0xc3412f, roof: 0x7b2a20, chimney: false)
}

/// Mars's Earth, lander, dome and dust devil (the web's mars.js marsTune), in Team A's
/// frame, turned with the pitch as the mesas are.
enum MarsTune {
  static let earth = (az: -26.0, el: 11.0, r: 0.5)
  static let lander = (x: -16.0, y: 38.0, h: 4.2)
  static let dome = (x: 21.0, y: 48.0, r: 5.5)
  static let devil = (r: 68.0, from: 50.0, speed: 0.6, h: 14.0)
  static let ink = 0x4e342e
}

/// Black & White's land (the web's mono.js landTune): low hills on the horizon, dithered
/// under a black ridge line, and clouds drawn as an ink line. 1-bit, still.
enum MonoLand {
  static let hillR = 110.0, hillSegs = 96, hillLow = 3.0, hillHigh = 13.0
  /// azimuth (degrees from +y toward -x), elevation, width (degrees)
  static let clouds: [(az: Double, el: Double, size: Double)] = [
    (-24, 5, 7), (14, 7.5, 5), (48, 4.2, 6), (-70, 6.5, 5.5), (120, 5.5, 6.5), (-140, 4.8, 6), (170, 7, 4.5),
  ]
  static let checker: [UInt8] = [0xaa, 0x55, 0xaa, 0x55, 0xaa, 0x55, 0xaa, 0x55]
  static let hills: [V3] = {
    let knots = 12
    let h = (0..<knots).map { i in hillLow + sceneryHash(Double(i * 37 + 11)) * (hillHigh - hillLow) }
    return (0..<hillSegs).map { i in
      let u = Double(i) / Double(hillSegs) * Double(knots)
      let a = Int(u.rounded(.down)), f = u - Double(a)
      let e = (1 - cos(f * .pi)) / 2
      let z = h[a % knots] * (1 - e) + h[(a + 1) % knots] * e + (sceneryHash(Double(i * 13 + 5)) - 0.5) * 0.6
      let ang = Double(i) / Double(hillSegs) * .pi * 2
      return V3(hillR * cos(ang), 4 + hillR * sin(ang), z)
    }
  }()
}

extension Painter {
  /// An ellipse on the screen, turned `rotation` radians.
  func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ rotation: Double = 0) -> CGPath {
    var t = CGAffineTransform(translationX: cx, y: cy).rotated(by: rotation)
    return CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry), transform: &t)
  }

  /// Overlapping shapes filled as one (the canvas's nonzero rule), at `alpha`.
  func fillWinding(_ p: CGPath, _ rgb: Int, alpha: Double = 1) {
    guard let c = paint(rgb, alpha) else { return }
    ctx.setFillColor(c)
    ctx.addPath(p)
    ctx.fillPath(using: .winding)
  }

  private func farFirst<T>(_ list: [T], _ at: (T) -> V3) -> [T] {
    let eye = projection.c.eye, f = projection.c.forward
    return list.sorted { dot(at($0) - eye, f) > dot(at($1) - eye, f) }
  }

  // ---------- the Court ----------

  /// The hall's walls, pillars, trusses and lights (the web's hall), and with the scenery
  /// the club banners on its end walls.
  func courtHall(banners: Bool) {
    let H = Court.hall
    let corners = [V2(-H.x, H.y0), V2(H.x, H.y0), V2(H.x, H.y1), V2(-H.x, H.y1)]
    for i in corners.indices {
      let a = corners[i]
      let b = corners[(i + 1) % 4]
      func wall(_ l: Double, _ r: Double, _ low: Double, _ high: Double, _ rgb: Int) {
        let p = a + (b - a) * l
        let q = a + (b - a) * r
        fill(poly([V3(p.x, p.y, low), V3(q.x, q.y, low), V3(q.x, q.y, high), V3(p.x, p.y, high)]), rgb)
      }
      wall(0, 1, 0, 7.1, 0xd7d9cb)
      wall(0, 1, 0, 0.85, 0x919f9b)
      wall(0, 1, 0.78, 0.87, 0x587477)
      wall(0, 1, 4.2, 6.15, 0x8ca6a8)
      for j in 0..<10 {
        wall((Double(j) + 0.07) / 10, (Double(j) + 0.93) / 10, 4.34, 5.99, j.isMultiple(of: 3) ? 0xeaf0de : 0xdae7df)
      }
      wall(0, 1, 6.85, 7.1, 0x687e80)
      for j in 0...10 { wall(Double(j) / 10 - 0.002, Double(j) / 10 + 0.002, 0.87, 4.2, 0xbdc6bc) }
    }
    for y in stride(from: -10.0, through: 19, by: 4) {
      fill(poly([V3(-H.x, y, 7.05), V3(H.x, y, 7.05), V3(H.x, y, 7.25), V3(-H.x, y, 7.25)]), 0x778a88)
      for x in [-8.0, 0, 8] {
        fill(poly([V3(x - 1.5, y - 0.07, 6.92), V3(x + 1.5, y - 0.07, 6.92), V3(x + 1.5, y + 0.07, 6.92),
                   V3(x - 1.5, y + 0.07, 6.92)]), 0xfffdeb)
      }
    }
    guard banners else { return }
    for wallY in [H.y0, H.y1] {
      let inY = wallY < 0 ? wallY + 0.05 : wallY - 0.05
      for b in Court.banners {
        let x = wallY < 0 ? -b.x : b.x
        func cloth(_ x0: Double, _ x1: Double, _ z0: Double, _ z1: Double, _ rgb: Int) {
          fill(poly([V3(x0, inY, z0), V3(x1, inY, z0), V3(x1, inY, z1), V3(x0, inY, z1)]), rgb)
        }
        cloth(x - 0.7, x + 0.7, 1.4, 3.9, b.c.0)
        cloth(x - 0.7, x + 0.7, 2.9, 3.25, b.c.1)
        cloth(x - 0.75, x + 0.75, 3.85, 3.98, 0x5c6466)
        fill(poly([V3(x, inY, 1.75), V3(x + 0.32, inY, 2.15), V3(x, inY, 2.55), V3(x - 0.32, inY, 2.15)]), b.c.1)
        // the swallowtail
        fill(poly([V3(x - 0.7, inY, 1.4), V3(x, inY, 1.75), V3(x + 0.7, inY, 1.4), V3(x + 0.7, inY, 1.3),
                   V3(x - 0.7, inY, 1.3)]), 0xd7d9cb)
      }
    }
  }

  /// The benches, the neighbouring courts (live, or still) and the nets between them.
  func courtThings(_ scene: PitchScene, live: LiveNeighbours?, paint: PiecePaint) {
    let nearest = middleDepth
    for b in farFirst(Court.benches, { V3($0.x, $0.y, 0) }) { courtBench(b, nearest: nearest) }
    let turned = scene.neighboursTurned
    let field = live?.pitches ?? (turned ? Court.turnedNeighbours : Court.neighbours)
    courtNeighbours(field, scene: scene, turned: turned, live: live != nil, paint: paint, nearest: nearest)
    courtNets()
  }

  private func courtBench(_ t: Court.Bench, nearest: Double) {
    guard let a = stand(t.x, t.y - 1, nearest: nearest, size: 3),
      let b = stand(t.x, t.y + 1, nearest: nearest, size: 3)
    else { return }
    let s = (a.u + b.u) / 2
    guard s * 0.45 >= 3 else { return }
    let w = inkFor(s * 0.5)
    inked(path([a.at(0, 0.45), b.at(0, 0.45), b.at(0, 0.38), a.at(0, 0.38)]), 0xc99a5e, ink, w)
    for e in [a, b] { inked(box(e, -0.03, 0, 0.03, 0.38), 0x5c6466, ink, w * 0.7) }
    func r(_ k: Int) -> Double { sceneryHash(Double(t.seed * 13 + k)) }
    func mid(_ u: Double) -> Standing {
      Standing(
        base: CGPoint(x: a.base.x + (b.base.x - a.base.x) * u, y: a.base.y + (b.base.y - a.base.y) * u),
        u: a.u + (b.u - a.u) * u, depth: a.depth + (b.depth - a.depth) * u, cos: a.cos, sin: a.sin)
    }
    func bag(_ e: Standing, onSeat: Bool, _ rgb: Int) {
      let y = onSeat ? 0.45 : 0
      let m = CGMutablePath()
      m.move(to: e.at(-0.3, y))
      m.addLine(to: e.at(-0.27, y + 0.22))
      m.addQuadCurve(to: e.at(0.27, y + 0.22), control: e.at(0, y + 0.3))
      m.addLine(to: e.at(0.3, y))
      m.closeSubpath()
      inked(m, rgb, ink, w * 0.8)
    }
    bag(mid(0.25 + r(1) * 0.2), onSeat: true, Court.kit[Int(r(2) * Double(Court.kit.count))])
    if r(3) > 0.35 { bag(mid(0.7 + r(4) * 0.2), onSeat: false, Court.kit[Int(r(5) * Double(Court.kit.count))]) }
    inked(box(mid(0.55), -0.035, 0.45, 0.035, 0.67), 0x9fd0e6, ink, w * 0.6)
  }

  /// Each neighbouring court, the farthest first: its mat, halves, boxes and lines, its
  /// far boards, its pieces (no shadows on the live field), then its near boards.
  private func courtNeighbours(
    _ list: [NeighbourPitch], scene: PitchScene, turned: Bool, live: Bool, paint: PiecePaint, nearest: Double
  ) {
    let c = projection.c
    for n in farFirst(list, { V3($0.dx, $0.dy + 4, 0) }) {
      // a court wholly nearer than the player's middle, or wholly off the frame, is left out
      guard dot(V3(n.dx, n.dy + 8, 0) - c.eye, c.forward) >= nearest else { continue }
      if projection.project(V3(n.dx, n.dy + 4, 0)) != nil, stand(n.dx, n.dy + 4, nearest: 0, size: 9) == nil {
        continue
      }
      let (x, y) = (n.dx, n.dy)
      fill(quad(x - 3.5, y - 3.5, x + 3.5, y + 11.5), Court.enclosure)
      fill(quad(x - 2.5, y, x + 2.5, y + 4), turned ? Court.blue : Court.pitch)
      fill(quad(x - 2.5, y + 4, x + 2.5, y + 8), turned ? Court.pitch : Court.blue)
      fill(quad(x - 2.5, y - 1.1, x + 2.5, y), Court.box)
      fill(quad(x - 2.5, y + 8, x + 2.5, y + 9.1), Court.box)
      let lines = CGMutablePath()
      for (a, b) in [
        ((-2.5, -1.1), (-2.5, 9.1)), ((2.5, -1.1), (2.5, 9.1)), ((-2.5, 0), (2.5, 0)), ((-2.5, 8), (2.5, 8)),
        ((-2.5, 4), (2.5, 4)), ((-2.5, -1.1), (2.5, -1.1)), ((-2.5, 9.1), (2.5, 9.1)),
      ] {
        lines.addPath(groundLine(V3(x + a.0, y + a.1, 0), V3(x + b.0, y + b.1, 0)))
      }
      stroke(lines, Court.line, 1.1)
      for b in Court.boards where !nearBoard(b, x, y) { board(b, x, y) }
      var s = PitchScene(surface: .foam, set: scene.set, items: n.pieces.map { p in
        var q = p
        q.x += n.dx
        q.y += n.dy
        return q
      })
      s.look = "court"
      pieces(s, paint: paint, shadows: !live)
      for b in Court.boards where nearBoard(b, x, y) { board(b, x, y) }
    }
  }

  /// Is a neighbour's board between the camera and its court? Drawn after its pieces.
  private func nearBoard(_ b: Court.Board, _ ox: Double, _ oy: Double) -> Bool {
    let c = projection.c
    let nx: Double = b.x > 0 ? 1 : b.x < 0 ? -1 : 0
    let ny: Double = b.y < 0 ? -1 : b.y > 8 ? 1 : 0
    return (nx != 0 || ny != 0) && (c.px - (ox + b.x)) * nx + (c.py - (oy + b.y)) * ny > 0
  }

  /// A board at its court: the faces toward the camera on each axis, then its top.
  private func board(_ b: Court.Board, _ ox: Double, _ oy: Double) {
    let c = projection.c
    let x = ox + b.x, y = oy + b.y, h = b.hz * 2
    let fx = x + (c.px > x ? 1 : -1) * b.hx, fy = y + (c.py > y ? 1 : -1) * b.hy
    fill(poly([V3(fx, y - b.hy, 0), V3(fx, y + b.hy, 0), V3(fx, y + b.hy, h), V3(fx, y - b.hy, h)]), Court.boardPaint.x)
    fill(poly([V3(x - b.hx, fy, 0), V3(x + b.hx, fy, 0), V3(x + b.hx, fy, h), V3(x - b.hx, fy, h)]), Court.boardPaint.y)
    fill(poly([V3(x - b.hx, y - b.hy, h), V3(x + b.hx, y - b.hy, h), V3(x + b.hx, y + b.hy, h),
               V3(x - b.hx, y + b.hy, h)]), Court.boardPaint.top)
  }

  /// A low net between the player's boards and each neighbour's: a faint mesh, a cord
  /// along its top and three posts. One on the camera's own side, outside it, is left out.
  private func courtNets() {
    let c = projection.c
    for x in [-Court.net.x, Court.net.x] {
      if abs(c.px) > Court.net.x && (c.px > 0) == (x > 0) { continue }
      let h = Court.net.h
      fill(poly([V3(x, -3.5, 0), V3(x, 11.5, 0), V3(x, 11.5, h), V3(x, -3.5, h)]), 0x1c3436, alpha: 0.13)
      stroke(line(V3(x, -3.5, h), V3(x, 11.5, h)), 0x3e5658, 1.4)
      let posts = CGMutablePath()
      for y in [-3.5, 4, 11.5] { posts.addPath(line(V3(x, y, 0), V3(x, y, 1.15))) }
      stroke(posts, 0x3e5658, 2.2)
    }
  }

  // ---------- the Tournament ----------

  /// The club canopies and the line of flags past the far row, far to near.
  func clubsAround(time t: Double) {
    let nearest = middleDepth
    enum Thing { case flag(Int), tent(Clubs.Tent) }
    var things: [(V3, Thing)] = Clubs.flags.enumerated().map { (V3($1, Clubs.flagsY, 0), .flag($0)) }
    things += Clubs.tents.map { (V3($0.x, $0.y, 0), .tent($0)) }
    for (p, thing) in farFirst(things, { $0.0 }) {
      switch thing {
      case .tent(let tent):
        if let s = stand(p.x, p.y, nearest: nearest, size: 8) { clubTent(s, tent) }
      case .flag(let i):
        if let s = stand(p.x, p.y, nearest: nearest, size: 5) { clubFlag(s, i, t) }
      }
    }
  }

  /// The canopy beyond the grid's far row, in the gap between two columns of pitches.
  func clubTent(_ paint: DayPaint) {
    let roof = paint.list("tent.roof"), t = Clubs.canopy
    guard roof.count == 2, let s = stand(t.x, t.y, nearest: 0, size: 8) else { return }
    clubTent(s, Clubs.Tent(x: t.x, y: t.y, w: t.w, h: t.h, roof: (roof[0], roof[1])))
  }

  private func clubTent(_ s: Standing, _ t: Clubs.Tent) {
    guard t.w * s.u >= 8 else { return }
    let w = inkFor(t.h * s.u)
    let legs = CGMutablePath()
    legs.addPath(box(s, -t.w / 2, 0, -t.w / 2 + 0.08, t.h))
    legs.addPath(box(s, t.w / 2 - 0.08, 0, t.w / 2, t.h))
    inked(legs, Clubs.leg, ink, w)
    let n = 8
    for i in 0..<n {
      let a = Double(i) / Double(n), b = Double(i + 1) / Double(n)
      fill(path([s.at(-t.w / 2 + t.w * a, t.h), s.at(-t.w / 2 + t.w * b, t.h),
                 s.at(-t.w * 0.3 + t.w * 0.6 * b, t.h + 0.9), s.at(-t.w * 0.3 + t.w * 0.6 * a, t.h + 0.9)]),
           i % 2 == 0 ? t.roof.0 : t.roof.1)
    }
    stroke(path([s.at(-t.w / 2, t.h), s.at(t.w / 2, t.h), s.at(t.w * 0.3, t.h + 0.9), s.at(-t.w * 0.3, t.h + 0.9)]),
           ink, w)
    // the valance's scallops
    let scallops = CGMutablePath()
    let r = t.w / Double(n) / 2
    for i in 0..<n {
      let cx = -t.w / 2 + t.w * (Double(i) + 0.5) / Double(n)
      scallops.addPath(path((0...8).map { k in
        let a = Double(k) / 8 * .pi
        return s.at(cx + r * cos(a), t.h - r * sin(a))
      }))
    }
    fill(scallops, t.roof.1)
  }

  /// A club flag on its pole, waving (still under Reduce Motion: `t` 0).
  private func clubFlag(_ s: Standing, _ i: Int, _ t: Double) {
    let H = Clubs.flagH
    guard H * s.u >= 6 else { return }
    let w = inkFor(H * s.u) * 0.7
    inked(box(s, -0.03, 0, 0.03, H), Clubs.leg, ink, w * 0.6)
    let fw = 1.3, fh = 0.8, top = H - 0.05
    func wave(_ u: Double) -> Double { sin(t * 2.2 + Double(i) * 1.3 - u * 3) * 0.07 * u }
    func cloth(_ v0: Double, _ v1: Double) -> CGPath {
      let m = CGMutablePath()
      m.move(to: s.at(0, top - fh * v0))
      m.addQuadCurve(to: s.at(fw, top - fh * v0 - wave(1)), control: s.at(fw * 0.5, top - fh * v0 - wave(0.5) * 2))
      m.addLine(to: s.at(fw, top - fh * v1 - wave(1)))
      m.addQuadCurve(to: s.at(0, top - fh * v1), control: s.at(fw * 0.5, top - fh * v1 - wave(0.5) * 2))
      m.closeSubpath()
      return m
    }
    let (a, b) = Clubs.colours[i % Clubs.colours.count]
    fill(cloth(0, 1), a)
    fill(cloth(0.38, 0.62), b)
    stroke(cloth(0, 1), ink, w)
  }

  // ---------- the Beach ----------

  /// Gulls wheeling slowly over the water past the far end: each a white M with an edge,
  /// on a wide circle of its own (still under Reduce Motion: `t` 0).
  func gulls(time t: Double) {
    for i in 0..<Shore.gulls {
      let speed = 0.05 + sceneryHash(Double(i * 7 + 1)) * 0.04
      let a = t * speed + sceneryHash(Double(i * 3 + 2)) * 6.28
      let az = -40 + sceneryHash(Double(i * 5 + 3)) * 70 + cos(a) * 9
      let el = 5 + sceneryHash(Double(i * 11 + 4)) * 5 + sin(a) * 1.4
      guard let p = skyPoint(az, el) else { continue }
      let r = 0.42 * pointsPerDegree
      let flap = sin(t * 5 + Double(i) * 2) * 0.25
      let m = CGMutablePath()
      m.move(to: CGPoint(x: p.x - r, y: p.y - r * (0.15 + flap)))
      m.addQuadCurve(to: p, control: CGPoint(x: p.x - r * 0.5, y: p.y - r * 0.55))
      m.addQuadCurve(to: CGPoint(x: p.x + r, y: p.y - r * (0.15 + flap)), control: CGPoint(x: p.x + r * 0.5, y: p.y - r * 0.55))
      stroke(m, 0x4b5a63, max(2.2, r * 0.35))
      stroke(m, 0xffffff, max(1, r * 0.18))
    }
  }

  /// The lifeguard's chair: four splayed white legs, a seat high up with a red back, and
  /// a striped shade over it.
  func lifeguardChair(_ s: Standing) {
    let H = Shore.lifeguard.h
    guard H * s.u >= 6 else { return }
    let w = inkFor(H * s.u)
    let seat = H * 0.62
    let pairs = [(-0.55, -0.32), (0.55, 0.32), (-0.3, -0.2), (0.3, 0.2)]
    let legs = CGMutablePath(), frame = CGMutablePath()
    for (a, b) in pairs {
      legs.move(to: s.at(a, 0))
      legs.addLine(to: s.at(b, seat))
    }
    frame.addPath(legs)
    for v in [0.25, 0.45] {
      let half = 0.55 - (0.55 - 0.32) * v
      frame.move(to: s.at(-half, seat * v))
      frame.addLine(to: s.at(half, seat * v))
    }
    stroke(frame, ink, w * 1.9)
    stroke(legs, Shore.pole, w * 0.9)
    inked(box(s, -0.42, seat - 0.04, 0.42, seat + 0.06), Shore.pole, ink, w)
    inked(box(s, -0.3, seat + 0.08, 0.3, seat + 0.6), Shore.hull, ink, w)
    inked(box(s, -0.02, seat + 0.6, 0.02, seat + 1.05), Shore.pole, ink, w * 0.6)
    let top = seat + 1.05
    for i in 0..<4 {
      fill(path([s.at(-0.55 + Double(i) * 0.275, top - 0.12), s.at(-0.55 + Double(i + 1) * 0.275, top - 0.12),
                 s.at(0, top + 0.16)]), i % 2 == 1 ? 0xffffff : Shore.hull)
    }
    stroke(path([s.at(-0.55, top - 0.12), s.at(0.55, top - 0.12), s.at(0, top + 0.16)]), ink, w)
  }

  /// A sandcastle: a keep and two towers with battlements and a little flag.
  func sandcastle(_ s: Standing) {
    guard s.u * 0.5 >= 5 else { return }
    let w = inkFor(s.u * 0.5)
    fill(ellipse(s.base.x, s.base.y, s.u * 0.45, s.u * 0.08), Shore.shade)
    func tower(_ cx: Double, _ wide: Double, _ tall: Double) {
      let l = cx - wide / 2, r = l + wide
      var pts = [s.at(l, 0), s.at(l, tall)]
      for i in 0..<3 {
        let a = l + (r - l) * Double(i) / 3, b = l + (r - l) * (Double(i) + 0.5) / 3, c = l + (r - l) * Double(i + 1) / 3
        pts += [s.at(a, tall + 0.05), s.at(b, tall + 0.05), s.at(b, tall), s.at(c, tall)]
      }
      pts.append(s.at(r, 0))
      inked(path(pts), Shore.sand, ink, w)
    }
    tower(-0.24, 0.16, 0.32)
    tower(0.24, 0.16, 0.32)
    tower(0, 0.3, 0.22)
    stroke(path([s.at(-0.24, 0.37), s.at(-0.24, 0.55)], closed: false), ink, w * 0.6)
    fill(path([s.at(-0.24, 0.55), s.at(-0.1, 0.5), s.at(-0.24, 0.45)]), Shore.hull)
  }

  // ---------- Snow ----------

  /// The warming hut (with smoke from its chimney) and the fish house far off.
  func winterHouses(time t: Double) {
    let nearest = middleDepth
    let list = [(Winter.hut.x, Winter.hut.y, Winter.hutHouse), (Winter.fishHouse.x, Winter.fishHouse.y, Winter.fishHut)]
    for (x, y, house) in farFirst(list, { V3($0.0, $0.1, 0) }) {
      if let s = stand(x, y, nearest: nearest, size: 6) { winterHouse(s, house, t) }
    }
  }

  private func winterHouse(_ s: Standing, _ c: Winter.House, _ t: Double) {
    guard c.w * s.u >= 6 else { return }
    let w = inkFor(c.h * s.u * 1.6)
    if c.chimney {
      inked(box(s, c.w * 0.18, c.h + 0.2, c.w * 0.18 + 0.35, c.h + 1.1), 0x7a4b38, ink, w)
      for i in 0..<4 {
        let u = (t * 0.12 + Double(i) / 4).truncatingRemainder(dividingBy: 1)
        let r = (0.18 + u * 0.4) * s.u
        let p = s.at(c.w * 0.18 + 0.17 + u * 1.2, c.h + 1.2 + u * 3)
        fill(ellipse(p.x, p.y, r, r), 0xecf1f6, alpha: 0.75 * (1 - u))
      }
    }
    inked(box(s, -c.w / 2, 0, c.w / 2, c.h), c.wall, ink, w)
    let planks = CGMutablePath()
    for i in 1..<4 {
      planks.move(to: s.at(-c.w / 2, c.h * Double(i) / 4))
      planks.addLine(to: s.at(c.w / 2, c.h * Double(i) / 4))
    }
    stroke(planks, 0x16130f, w * 0.4, alpha: 0.25)
    inked(box(s, -c.w * 0.12, c.h * 0.38, c.w * 0.12, c.h * 0.7), 0xffd98a, ink, w * 0.7)
    let apex = c.h + c.w * c.pitch
    inked(path([s.at(-c.w * 0.62, c.h), s.at(0, apex), s.at(c.w * 0.62, c.h)]), c.roof, ink, w)
    fill(path([s.at(-c.w * 0.62, c.h), s.at(0, apex), s.at(c.w * 0.62, c.h), s.at(c.w * 0.5, c.h - 0.12),
               s.at(0, apex - 0.18), s.at(-c.w * 0.5, c.h - 0.12)]), 0xf7fafd)
  }

  /// A red sled left by the bank: a low deck on two runners that curl up at its front.
  func sled(_ s: Standing) {
    guard s.u >= 8 else { return }
    let w = inkFor(s.u * 0.6)
    let L = 0.55, D = 0.12
    let runner = CGMutablePath()
    runner.move(to: s.at(-L, 0))
    runner.addLine(to: s.at(L * 0.75, 0))
    runner.addQuadCurve(to: s.at(L * 0.95, D * 1.6), control: s.at(L * 1.05, 0))
    stroke(runner, ink, w * 1.5)
    inked(box(s, -L * 0.95, D * 0.5, L * 0.8, D * 1.5), 0xc3412f, ink, w)
    let struts = CGMutablePath()
    for x in [-L * 0.7, L * 0.5] {
      struts.move(to: s.at(x, D * 0.5))
      struts.addLine(to: s.at(x, 0))
    }
    stroke(struts, ink, w)
  }

  // ---------- Mars ----------

  private func placed(_ x: Double, _ y: Double) -> (Double, Double) {
    projection.turned ? (-x, 8 - y) : (x, y)
  }

  /// A pale, small Earth low over Team B's end.
  func marsEarth() {
    let e = MarsTune.earth
    guard let p = skyPoint(e.az + (projection.turned ? 180 : 0), e.el) else { return }
    let r = e.r * pointsPerDegree
    fill(ellipse(p.x, p.y, r * 1.5, r * 1.5), 0xfff0e1, alpha: 0.35)
    fill(ellipse(p.x, p.y, r, r), 0x9fc3da)
    let clouds = CGMutablePath()
    clouds.addPath(ellipse(p.x - r * 0.2, p.y - r * 0.3, r * 0.5, r * 0.16, -0.3))
    clouds.addPath(ellipse(p.x + r * 0.25, p.y + r * 0.28, r * 0.45, r * 0.13, 0.2))
    fillWinding(clouds, 0xf4ede4)
    // the night side, a thin crescent of shadow
    var pts: [CGPoint] = []
    for k in 0...16 {
      let a = -Double.pi / 2 + Double(k) / 16 * .pi
      pts.append(CGPoint(x: p.x + r * cos(a), y: p.y + r * sin(a)))
    }
    for k in 0...16 {
      let a = Double.pi / 2 - Double(k) / 16 * .pi
      pts.append(CGPoint(x: p.x + r * 0.45 * cos(a), y: p.y + r * sin(a)))
    }
    fill(path(pts), 0x78606e, alpha: 0.45)
  }

  /// The far plain's things: the dust devil, the dome and the lander.
  func marsPlain(time t: Double) {
    marsDevil(t)
    let D = MarsTune.dome
    let (dx, dy) = placed(D.x, D.y)
    if let s = stand(dx, dy, nearest: 0, size: D.r * 2.6) { marsDome(s) }
    let L = MarsTune.lander
    let (lx, ly) = placed(L.x, L.y)
    if let s = stand(lx, ly, nearest: 0, size: 8) { marsLander(s) }
  }

  private func marsLander(_ s: Standing) {
    let h = MarsTune.lander.h
    guard h * s.u >= 6 else { return }
    let w = inkFor(h * s.u), I = MarsTune.ink
    let body = h * 0.55
    let legs = CGMutablePath()
    for d in [-1.0, 1] {
      legs.move(to: s.at(d * 0.9, body))
      legs.addLine(to: s.at(d * 2, 0))
      legs.move(to: s.at(d * 2.3, 0))
      legs.addLine(to: s.at(d * 1.7, 0))
    }
    legs.move(to: s.at(0, body))
    legs.addLine(to: s.at(0, 0.3))
    stroke(legs, I, w * 1.2)
    inked(path([s.at(-1.2, body), s.at(-0.9, body + h * 0.32), s.at(0.9, body + h * 0.32), s.at(1.2, body)]), 0xd9d4c6, I, w)
    inked(box(s, -1.25, body - h * 0.1, 1.25, body), 0xc9a64a, I, w)
    stroke(path([s.at(0.3, body + h * 0.32), s.at(0.45, body + h * 0.48)], closed: false), I, w * 0.7)
    let dish = s.at(0.5, body + h * 0.52)
    inked(ellipse(dish.x, dish.y, s.u * 0.35, s.u * 0.12, -0.5), 0xeeeae0, I, w * 0.7)
  }

  private func marsDome(_ s: Standing) {
    let R = MarsTune.dome.r
    guard R * s.u >= 6 else { return }
    let w = inkFor(R * s.u), I = MarsTune.ink
    inked(path((0...24).map { k in
      let a = Double(k) / 24 * .pi
      return s.at(R * cos(a), R * 0.78 * sin(a))
    }), 0xe9e2d6, I, w)
    let ribs = CGMutablePath()
    for u in [-0.5, 0, 0.5] {
      ribs.move(to: s.at(u * R, 0))
      ribs.addQuadCurve(to: s.at(0, R * 0.78), control: s.at(u * R * 0.6, R * 0.9))
    }
    stroke(ribs, I, w * 0.5, alpha: 0.35)
    fill(box(s, -R * 0.55, R * 0.23, R * 0.55, R * 0.3), 0xffe2a8)
    inked(box(s, R * 0.8, 0, R * 1.25, R * 0.28), 0xd9d0c2, I, w * 0.8)
  }

  /// A dust devil: a faint, leaning funnel of dust walking along the horizon.
  private func marsDevil(_ t: Double) {
    let D = MarsTune.devil
    let a = (D.from + t * D.speed) * .pi / 180
    let (x, y) = placed(-sin(a) * D.r, 4 + cos(a) * D.r)
    guard let s = stand(x, y, nearest: 0, size: D.h), D.h * s.u >= 8 else { return }
    let m = CGMutablePath()
    for i in 0..<7 {
      let u = Double(i) / 6
      let r = (0.6 + u * u * 2.6) * s.u
      let sway = sin(t * 0.9 + u * 3) * 0.5 * u
      let c = s.at(sway, D.h * u)
      m.addPath(ellipse(c.x, c.y, r, r * 0.35))
    }
    fillWinding(m, 0xd6a07c, alpha: 0.22)
  }

  // ---------- Black & White ----------

  /// The clouds, an ink line round white, then the hills' ring dithered at 50% under a
  /// black ridge line, in phase with the rough.
  func monoLand() {
    let puffs: [(Double, Double, Double)] = [(-0.62, 0, 0.34), (-0.22, -0.16, 0.48), (0.24, -0.2, 0.4), (0.6, -0.02, 0.3)]
    for c in MonoLand.clouds {
      guard let p = skyPoint(c.az, c.el) else { continue }
      let r = c.size * pointsPerDegree * 0.5
      let m = CGMutablePath()
      for (ox, oy, rr) in puffs { m.addPath(ellipse(p.x + ox * r, p.y + oy * r, rr * r, rr * r)) }
      m.addRect(CGRect(x: p.x - r * 0.92, y: p.y, width: r * 1.84, height: r * 0.2))
      stroke(m, 0x000000, 2.4)
      fillWinding(m, 0xffffff)
    }
    let n = MonoLand.hills.count
    let land = CGMutablePath(), ridge = CGMutablePath()
    for i in 0..<n {
      let a = MonoLand.hills[i], b = MonoLand.hills[(i + 1) % n]
      let q = projection.polygon([V3(a.x, a.y, 0), V3(b.x, b.y, 0), b, a])
      guard q.count >= 4 else { continue }
      land.addPath(path(q))
      ridge.move(to: q[2])
      ridge.addLine(to: q[3])
    }
    guard !land.isEmpty else { return }
    monoTile(land, MonoLand.checker)
    stroke(ridge, 0x000000, 1.2)
  }
}

import CoreGraphics
import CoreText
import Foundation
import simd

/// The ballpark's colours: the web's src/modes/baseball/paint.js, read from the file
/// scripts/vendor-park.sh writes. None is typed here.
struct ParkPaint: Decodable {
  struct Sky: Decodable { let top, low: Hex }
  struct Cloud: Decodable { let face: Hex }
  struct Ground: Decodable { let haze, line, pitch, stripe, rough, sky, speck: Hex }
  struct Oak: Decodable { let leaf, lit, trunk: Hex }
  struct Hex: Decodable {
    let rgb: Int
    init(from decoder: Decoder) throws {
      let text = try decoder.singleValueContainer().decode(String.self)
      guard text.count == 7, text.hasPrefix("#"), let n = Int(text.dropFirst(), radix: 16) else {
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: text))
      }
      rgb = n
    }
  }
  let sky: Sky, cloud: Cloud, ground: Ground, oak: Oak
  let mown, dirt, dirtEdge, track, chalk, bag, bagSide, wall, wallShade, dugout, cap, bench, benchLine, back: Hex
  let roof, roofShade, post, board, cell, bulb, paper, ink: Hex
  let shirts, skin: [Hex]

  private struct File: Decodable { let park: ParkPaint }
  static let web: ParkPaint = {
    guard let url = Bundle.module.url(forResource: "Ballpark", withExtension: "json"), let data = try? Data(contentsOf: url),
      let file = try? JSONDecoder().decode(File.self, from: data) else { fatalError("Ballpark.json: run scripts/vendor-park.sh sync") }
    return file.park
  }()
}

/// The park's shapes in metres, in the HOME frame: home's baseline is y = 0, the far one
/// y = 8 (the web's modes/baseball/ballpark.js, `tune` and what it makes once). Scenery only.
enum Ballpark {
  static let plateY = -2.7, plateR = 1.35
  static let middle = 3.0, dirtIn = 5.8, dirtOut = 7.3
  static let first = V2(6.45, 3.75), second = V2(0, 9.65)
  static let wallR = 9.0, wallH = 0.6, trackWide = 0.75
  static let rows = 6, rowDeep = 0.55, rowUp = 0.3, seat = 0.52, full = 0.78
  static let board = (x: 5.6, y: 17.5, w: 6.2, h: 2.3, foot: 2.5)
  static let lights: [(x: Double, y: Double)] = [(-14.5, 13), (14.5, 13), (-14, -7), (14, -7)]
  static let lightH = 8.5
  static let cheer = 1.4

  enum Part { case out, side, back }
  /// A post of the wall: where it stands, outward, and the metres along the wall to it.
  struct Post { var x, y, nx, ny, at: Double; var part: Part }
  struct Seat { let x, y, z: Double, shirt, skin: Int, when: Double }

  /// Where a foul line meets the wall.
  static let pole: V2 = {
    let b = -(plateY + middle), c = (plateY * plateY + middle * middle - wallR * wallR) / 2
    let y = (-b + (b * b - 4 * c).squareRoot()) / 2
    return V2(y - plateY, y)
  }()

  /// The wall as a closed line, counterclockwise from the right foul pole.
  static let wall: [Post] = {
    var pts: [(Double, Double, Part)] = []
    let a0 = atan2(pole.y - middle, pole.x)
    for i in 0...26 {
      let a = a0 + (.pi - 2 * a0) * Double(i) / 26
      pts.append((cos(a) * wallR, middle + sin(a) * wallR, .out))
    }
    let left: [(Double, Double, Part)] = [
      (-8.7, 4.2, .side), (-8.55, 2.6, .side), (-8.1, 1.0, .side), (-7.3, -0.6, .side), (-6.2, -2.1, .side),
      (-4.8, -3.4, .back), (-3.2, -4.3, .back), (-1.6, -4.75, .back), (0, -4.9, .back),
    ]
    pts += left
    pts += left.dropLast().reversed().map { (-$0.0, $0.1, $0.2) }
    var at = 0.0
    return pts.indices.map { i in
      let p = pts[i], a = pts[(i + pts.count - 1) % pts.count], b = pts[(i + 1) % pts.count]
      let dx = b.0 - a.0, dy = b.1 - a.1, l = hypot(dx, dy)
      if i > 0 { at += hypot(p.0 - pts[i - 1].0, p.1 - pts[i - 1].1) }
      return Post(x: p.0, y: p.1, nx: dy / l, ny: -dx / l, at: at, part: p.2)
    }
  }()

  static func wallPoint(_ at: Double) -> Post {
    for i in 0..<(wall.count - 1) where at <= wall[i + 1].at {
      let a = wall[i], b = wall[i + 1], u = (at - a.at) / (b.at - a.at)
      func mix(_ p: KeyPath<Post, Double>) -> Double { a[keyPath: p] + (b[keyPath: p] - a[keyPath: p]) * u }
      return Post(x: mix(\.x), y: mix(\.y), nx: mix(\.nx), ny: mix(\.ny), at: at, part: a.part)
    }
    return wall[wall.count - 1]
  }

  static func rowZ(_ r: Int) -> Double { wallH + 0.05 + Double(r) * rowUp }
  static func rowOut(_ r: Int) -> Double { 0.25 + Double(r) * rowDeep }

  static let crowd: [Seat] = {
    var out: [Seat] = [], n = 0
    let end = wall[wall.count - 1].at, paint = ParkPaint.web
    for r in 0..<rows {
      var s = seat * (0.4 + Double(r % 2) * 0.5)
      while s < end {
        n += 1
        let k = Double(n)
        if sceneryHash(k * 7 + 3) <= full {
          let w = wallPoint(s + (sceneryHash(k * 11 + 1) - 0.5) * 0.12), d = rowOut(r) + 0.2
          out.append(Seat(x: w.x + w.nx * d, y: w.y + w.ny * d, z: rowZ(r),
                          shirt: Int(sceneryHash(k * 13 + 5) * Double(paint.shirts.count)),
                          skin: Int(sceneryHash(k * 17 + 9) * Double(paint.skin.count)),
                          when: sceneryHash(k * 19 + 2) * .pi * 2))
        }
        s += seat
      }
    }
    return out
  }()

  static func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> [V3] {
    (0..<28).map { i in
      let a = Double(i) / 28 * .pi * 2
      return V3(x + cos(a) * rx, y + sin(a) * ry, 0)
    }
  }
  static let skin: [V3] = {
    let turn: [Double] = (0...36).map { (3 + 174 * Double($0) / 36) * Double.pi / 180 }
    func ring(_ r: Double) -> [V3] { turn.map { V3(cos($0) * r, middle + sin($0) * r, 0) } }
    return ring(dirtOut) + ring(dirtIn).reversed()
  }()
  static let track: [V3] = wall.map { V3($0.x, $0.y, 0) }
    + wall.reversed().map { V3($0.x - $0.nx * trackWide, $0.y - $0.ny * trackWide, 0) }
  static let paths: [[V3]] = [1.0, -1.0].map { s in
    let k = 0.75 * 0.5.squareRoot()
    return [V3(s * 0.5, plateY + 0.5, 0), V3(s * first.x, first.y, 0), V3(s * (first.x + k), first.y - k, 0),
            V3(s * (0.5 + k), plateY + 0.5 - k, 0)]
  }
  /// The painted distances: true metres from the plate.
  static let marks: [(Post, String)] = [0.06, 0.28, 0.5, 0.72, 0.94].map { u in
    let p = wallPoint(wall[0].at + (wall[26].at - wall[0].at) * u)
    return (p, "\(Int(hypot(p.x, p.y - plateY).rounded())) M")
  }
  static let trees: [(x: Double, y: Double, h: Double, seed: Int)] = (0..<46).map { i in
    let k = Double(i), a = k / 46 * .pi * 2 + sceneryHash(k * 5 + 1) * 0.1, r = 21 + sceneryHash(k * 7 + 2) * 7
    return (cos(a) * r, 3 + sin(a) * r, 5 + sceneryHash(k * 11 + 3) * 2.6, i + 1)
  }
  static let clouds: [(az: Double, el: Double, size: Double)] = (0..<7).map { i in
    let k = Double(i)
    return (-150 + k / 7 * 300 + sceneryHash(k * 13 + 2) * 30, 5 + sceneryHash(k * 17 + 3) * 9, 2.5 + sceneryHash(k * 19 + 4) * 3)
  }

  /// How high the crowd jumps `age` seconds after something to cheer for: 1 to 0.
  static func jump(_ age: Double?) -> Double {
    guard let u = age.map({ $0 / cheer }), u >= 0, u < 1 else { return 0 }
    return 1 - u * u
  }

  /// A run stands on every baseline kubb: flat bags at each end's five places, and under any
  /// kubb that joined the line between them. In the drawn frame.
  static func bagPlaces(_ pieces: [Piece]) -> [V2] {
    [8.0, 0.0].flatMap { y in
      var xs = [-2.0, -1, 0, 1, 2]
      for p in pieces where p.kind == "kubb" && abs(p.y - y) <= 0.03 && abs(p.rotation.act(V3(0, 0, 1)).z) >= 0.95 {
        if !xs.contains(where: { abs($0 - p.x) < 0.17 }) { xs.append(p.x) }
      }
      return xs.map { V2($0, y) }
    }
  }
}

/// What the park shows of a game: which end home bats at, and the score on the board over
/// the outfield.
struct ParkBoard: Decodable {
  var away = "B", innings = 6
  var runs: [String: [Int?]] = [:], totals: [String: Int] = [:]
  /// Until the lag's winner has chosen, no side is home: the near end is the plate's.
  var settled = false

  init() {}
  init(_ score: BaseballScore) {
    (away, innings) = (score.away, score.innings)
    runs = score.line.mapValues { $0.innings ?? [] }
    totals = score.line.mapValues(\.R)
    settled = score.phase != "lag" && score.phase != "choose"
  }
  func homeIsNear(turned: Bool) -> Bool { !settled || (turned ? "B" : "A") != away }
}

extension GroundColors {
  init(_ g: ParkPaint.Ground) {
    self.init(pitch: g.pitch.rgb, stripe: g.stripe.rgb, rough: g.rough.rgb, speck: g.speck.rgb, sky: g.sky.rgb, haze: g.haze.rgb, line: g.line.rgb)
  }
}

extension Painter {
  /// The whole park with the pitch in it. `cheered`: seconds since something to cheer for.
  func ballpark(_ board: ParkBoard, scene: PitchScene, time: Double, still: Bool, cheered: Double?) {
    let near = board.homeIsNear(turned: scene.neighboursTurned)
    let home = near ? self : Painter(ctx: ctx, projection: projection.fromOtherEnd, mono: mono)
    ground(
      scene, colors: GroundColors(ParkPaint.web.ground), sky: { l, r in home.parkSkyline(l, r, time: time) },
      beyond: { home.parkField() }, bare: true, striped: true)
    home.parkStands(board, time: time, jump: still ? 0 : Ballpark.jump(cheered))
    for at in Ballpark.bagPlaces(scene.items) { bag(at, 0.15, 0.004) }
  }
  private func park() -> ParkPaint { .web }

  func parkSkyline(_ left: CGPoint, _ right: CGPoint, time: Double) {
    let paint = park()
    skyGradient(left, right, [(0, paint.sky.top.rgb, 1), (1, paint.sky.low.rgb, 1)])
    for c in Ballpark.clouds {
      let az = (c.az + time * 0.3 + 180).truncatingRemainder(dividingBy: 360) - 180
      guard let p = skyPoint(az, c.el) else { continue }
      let r = c.size * pointsPerDegree
      guard p.x + r >= 0, p.x - r <= projection.size.width, p.y + r >= 0 else { continue }
      let m = CGMutablePath()
      for (ox, oy, rr) in [(-0.62, 0.0, 0.3), (-0.2, -0.14, 0.42), (0.26, -0.18, 0.36), (0.62, 0, 0.26)] {
        m.addEllipse(in: CGRect(x: p.x + (ox - rr) * r, y: p.y + (oy - rr) * r, width: 2 * rr * r, height: 2 * rr * r))
      }
      m.addRect(CGRect(x: p.x - r * 0.9, y: p.y, width: r * 1.8, height: r * 0.2))
      fillWinding(m, paint.cloud.face.rgb)
    }
  }

  /// The field round the pitch: the mown outfield, the track, the dirt and its chalk.
  func parkField() {
    let paint = park(), plate = Ballpark.plateY
    func land(_ shape: [V3], _ rgb: Int, edge: Double? = nil) {
      let p = poly(shape)
      fillWinding(p, rgb)
      if let edge { stroke(p, paint.dirtEdge.rgb, edge) }
    }
    func patch(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> [V3] {
      [V3(x0, y0, 0), V3(x1, y0, 0), V3(x1, y1, 0), V3(x0, y1, 0)]
    }
    for x in stride(from: -10.0, to: 10, by: 2) { land(patch(x, -5.5, x + 1, 13), paint.mown.rgb) }
    land(Ballpark.track, paint.track.rgb)
    land(Ballpark.skin, paint.dirt.rgb, edge: 1.4)
    for p in Ballpark.paths { land(p, paint.dirt.rgb) }
    land(Ballpark.oval(0, plate, Ballpark.plateR, Ballpark.plateR), paint.dirt.rgb, edge: 1.4)
    for x in [6.15, -6.15] {
      land(Ballpark.oval(x, 0.75, 0.62, 1.05), paint.dirt.rgb, edge: 1.4)
      land(patch(x - 0.3, 0.75, x + 0.3, 0.87), paint.bag.rgb)
    }
    let boxes = CGMutablePath()
    for s in [1.0, -1.0] {
      let pole = Ballpark.pole
      land([V3(s * 0.55, plate + 0.55, 0), V3(s * pole.x, pole.y, 0), V3(s * (pole.x - 0.1), pole.y, 0),
            V3(s * 0.45, plate + 0.55, 0)], paint.chalk.rgb)
      boxes.addPath(poly(patch(s * 0.32, plate - 0.75, s * 0.95, plate + 0.6)))
    }
    stroke(boxes, paint.chalk.rgb, 1.5)
    let home = poly([V3(-0.2, plate + 0.2, 0), V3(0.2, plate + 0.2, 0), V3(0.2, plate, 0), V3(0, plate - 0.2, 0), V3(-0.2, plate, 0)])
    fill(home, paint.bag.rgb)
    stroke(home, paint.ink.rgb, 1)
  }

  /// Everything that stands round the field. `jump`: how much the crowd is cheering.
  func parkStands(_ board: ParkBoard, time: Double, jump: Double) {
    let paint = park(), near = middleDepth
    let trees = Ballpark.trees.compactMap { t in
      stand(t.x, t.y, nearest: near, size: t.h * 0.6).map { ($0, t.h, t.seed) }
    }.sorted { $0.0.depth > $1.0.depth }
    oaks(trees, leaf: paint.oak.leaf.rgb, lit: paint.oak.lit.rgb, trunk: paint.oak.trunk.rgb)
    for l in Ballpark.lights {
      if let s = stand(l.x, l.y, nearest: near, size: 9) { parkLights(s) }
    }
    scoreboard(board)
    parkSeats(time: time, jump: jump)
    parkRoof()
    parkNet()
    for s in [1.0, -1.0] {
      let foot = V3(s * Ballpark.pole.x, Ballpark.pole.y, 0), depth = projection.view(foot).z
      guard depth >= near, let a = projection.project(foot), let b = projection.project(foot + V3(0, 0, 3.4)) else { continue }
      let u = unit(depth)
      inked(CGPath(rect: CGRect(x: a.x - u * 0.045, y: b.y, width: u * 0.09, height: a.y - b.y), transform: nil),
            paint.cap.rgb, paint.ink.rgb, inkFor(u * 2) * 0.6)
    }
    for b in [Ballpark.first, Ballpark.second, V2(-Ballpark.first.x, Ballpark.first.y)] { bag(b, 0.27, 0.07) }
  }

  /// A low square of canvas, a corner toward the plate.
  func bag(_ at: V2, _ r: Double, _ z: Double) {
    let paint = park(), depth = projection.view(V3(at.x, at.y, 0)).z
    guard depth >= PitchProjection.near else { return }
    let corners = [V2(at.x - r, at.y), V2(at.x, at.y + r), V2(at.x + r, at.y), V2(at.x, at.y - r)]
    let w = inkFor(unit(depth) * r * 3) * 0.6
    if z > 0.01 {
      for i in 0..<4 {
        let a = corners[i], b = corners[(i + 1) % 4], m = (a + b) / 2, eye = V2(projection.c.px, projection.c.py)
        guard dot(m - at, eye - m) > 0 else { continue }
        inked(poly([V3(a.x, a.y, 0), V3(b.x, b.y, 0), V3(b.x, b.y, z), V3(a.x, a.y, z)]), paint.bagSide.rgb, paint.ink.rgb, w)
      }
    }
    inked(poly(corners.map { V3($0.x, $0.y, z) }), paint.bag.rgb, paint.ink.rgb, w)
  }

  /// The run of wall the camera sees: from the farthest post both ways, while the posts are
  /// in front of the camera and not between it and the pitch.
  private func seenWall() -> [Ballpark.Post] {
    let wall = Ballpark.wall, n = wall.count, near = middleDepth, c = projection.c
    let high = (Ballpark.rowZ(Ballpark.rows - 1) + 0.75) * c.fz, o = Ballpark.rowOut(Ballpark.rows)
    func deep(_ x: Double, _ y: Double) -> Double { projection.view(V3(x, y, 0)).z }
    let d = wall.map { min(deep($0.x, $0.y), deep($0.x + $0.nx * o, $0.y + $0.ny * o)) + min(0, high) }
    func ok(_ i: Int) -> Bool { d[i] > 2 && (d[i] > near || abs(wall[i].x) > 6) }
    let far = d.indices.max { d[$0] < d[$1] } ?? 0
    guard ok(far) else { return [] }
    var run = [far], i = 1
    while i < n, ok((far + i) % n) { run.append((far + i) % n); i += 1 }
    i = 1
    while i < n, ok((far - i + n) % n), !run.contains((far - i + n) % n) { run.insert((far - i + n) % n, at: 0); i += 1 }
    return run.map { wall[$0] }
  }
  private func lifted(_ p: Ballpark.Post, _ out: Double, _ z: Double) -> CGPoint {
    projection.screen(projection.view(V3(p.x + p.nx * out, p.y + p.ny * out, z)))
  }
  private func open(_ points: [CGPoint]) -> CGPath {
    let m = CGMutablePath()
    m.addLines(between: points)
    return m
  }
  private func strip(_ a: [CGPoint], _ b: [CGPoint]) -> CGPath { path(a + b.reversed()) }

  private func parkSeats(time: Double, jump: Double) {
    let run = seenWall(), paint = park()
    guard run.count >= 2 else { return }
    func row(_ out: Double, _ z: Double) -> [CGPoint] { run.map { lifted($0, out, z) } }
    let last = Ballpark.rows - 1, H = Ballpark.wallH
    let foot = row(0, 0), top = row(0, H), cap = row(0, H + 0.07)
    let up = row(Ballpark.rowOut(Ballpark.rows), Ballpark.rowZ(last))
    let rail = row(Ballpark.rowOut(Ballpark.rows), Ballpark.rowZ(last) + 0.75)
    let mid = run[run.count / 2]
    let line = inkFor(unit(projection.view(V3(mid.x, mid.y, 0)).z) * 1.2)
    fillWinding(strip(up, rail), paint.back.rgb)
    stroke(open(rail), paint.ink.rgb, line)
    fillWinding(strip(top, up), paint.bench.rgb)
    let benches = CGMutablePath()
    for r in 1...last { benches.addPath(open(row(Ballpark.rowOut(r), Ballpark.rowZ(r) - 0.02))) }
    stroke(benches, paint.benchLine.rgb, line * 0.6)
    parkCrowd(time: time, jump: jump)
    // the wall, its yellow cap, the dugouts, the numbers on it
    fillWinding(strip(foot, top), paint.wall.rgb)
    for i in 0..<(run.count - 1) {
      let a = run[i], b = run[i + 1], y = (a.y + b.y) / 2
      guard a.part == .side, b.part == .side, y >= -1.4, y <= 1.9 else { continue }
      fillWinding(strip([lifted(a, 0, 0.06), lifted(b, 0, 0.06)], [lifted(a, 0, H - 0.08), lifted(b, 0, H - 0.08)]), paint.dugout.rgb)
    }
    let seams = CGMutablePath()
    for i in stride(from: 1, to: run.count - 1, by: 2) { seams.addPath(open([foot[i], top[i]])) }
    stroke(seams, paint.wallShade.rgb, line * 0.6)
    fillWinding(strip(top, cap), paint.cap.rgb)
    stroke(open(foot), paint.ink.rgb, line)
    stroke(open(top), paint.ink.rgb, line * 0.7)
    stroke(open(cap), paint.ink.rgb, line * 0.7)
    for (m, text) in Ballpark.marks {
      let at = V3(m.x, m.y, H * 0.5), depth = projection.view(at).z
      guard depth >= middleDepth, let p = projection.project(at), p.x > -40, p.x < projection.size.width + 40 else { continue }
      // seen from the side the number narrows with the wall
      let face = max(0.35, abs(m.nx * projection.c.fx + m.ny * projection.c.fy))
      print(text, at: p, height: unit(depth) * H * 0.68, paint.paper.rgb, across: face)
    }
  }

  /// People in their seats, a shirt and a head, in as few fills as there are colours.
  private func parkCrowd(time: Double, jump: Double) {
    let paint = park(), near = middleDepth, size = projection.size, c = projection.c
    let shirts = paint.shirts.map { _ in CGMutablePath() }, heads = paint.skin.map { _ in CGMutablePath() }
    for p in Ballpark.crowd {
      let ahead = (p.x - c.px) * c.fx + (p.y - c.py) * c.fy
      if ahead < 0.6 || (ahead < near && abs(p.x) < 6) { continue }
      let hop = jump > 0 ? abs(sin(time * 9 + p.when)) * 0.16 * jump : 0
      let v = projection.view(V3(p.x, p.y, p.z + hop))
      guard v.z >= PitchProjection.near else { continue }
      let q = projection.screen(v), s = unit(v.z), x = Double(q.x), y = Double(q.y), h = 0.3 * s
      if x < -s || x > size.width + s || y < -s || y - s > size.height { continue }
      shirts[p.shirt].addLines(between: [
        CGPoint(x: x - 0.17 * s, y: y + 0.06 * s), CGPoint(x: x - 0.15 * s, y: y - h * 0.8), CGPoint(x: x - 0.08 * s, y: y - h),
        CGPoint(x: x + 0.08 * s, y: y - h), CGPoint(x: x + 0.15 * s, y: y - h * 0.8), CGPoint(x: x + 0.17 * s, y: y + 0.06 * s),
      ])
      shirts[p.shirt].closeSubpath()
      heads[p.skin].addEllipse(in: CGRect(x: x - 0.1 * s, y: y - 0.48 * s, width: 0.2 * s, height: 0.2 * s))
    }
    for (i, m) in shirts.enumerated() { fillWinding(m, paint.shirts[i].rgb) }
    for (i, m) in heads.enumerated() { fillWinding(m, paint.skin[i].rgb) }
  }

  private func parkLights(_ at: Standing) {
    let paint = park(), s = at.u, x = Double(at.base.x), y = Double(at.base.y), H = Ballpark.lightH * s, w = inkFor(H) * 0.6
    inked(CGPath(rect: CGRect(x: x - s * 0.09, y: y - H, width: s * 0.18, height: H), transform: nil), paint.post.rgb, paint.ink.rgb, w)
    inked(CGPath(rect: CGRect(x: x - s * 1.1, y: y - H - s * 1.1, width: s * 2.2, height: s * 1.2), transform: nil), paint.post.rgb, paint.ink.rgb, w)
    let bulbs = CGMutablePath()
    for i in 0..<4 {
      for j in 0..<2 {
        let cx = x + s * (Double(i) - 1.5) * 0.52, cy = y - H - s * (0.24 + Double(j) * 0.52)
        bulbs.addEllipse(in: CGRect(x: cx - s * 0.2, y: cy - s * 0.2, width: s * 0.4, height: s * 0.4))
      }
    }
    fillWinding(bulbs, paint.bulb.rgb)
  }

  /// Over the outfield seats: the same line score as the header's, the two totals large.
  private func scoreboard(_ v: ParkBoard) {
    let b = Ballpark.board, paint = park()
    guard let at = stand(b.x, b.y, nearest: middleDepth, size: 7) else { return }
    let s = at.u, x = Double(at.base.x), y = Double(at.base.y), w = inkFor(s * 3), W = b.w * s, H = b.h * s, top = y - (b.foot + b.h) * s
    let legs = CGMutablePath()
    legs.addRect(CGRect(x: x - W * 0.36, y: top + H, width: s * 0.2, height: b.foot * s))
    legs.addRect(CGRect(x: x + W * 0.36 - s * 0.2, y: top + H, width: s * 0.2, height: b.foot * s))
    inked(legs, paint.post.rgb, paint.ink.rgb, w * 0.7)
    inked(CGPath(rect: CGRect(x: x - W / 2, y: top, width: W, height: H), transform: nil), paint.board.rgb, paint.ink.rgb, w)
    // the crown over it: a king's, not a club's
    let cw = s * 0.62, ch = s * 0.6
    inked(path([
      CGPoint(x: x - cw, y: top), CGPoint(x: x - cw, y: top - ch), CGPoint(x: x - cw * 0.5, y: top - ch * 0.5),
      CGPoint(x: x, y: top - ch * 1.1), CGPoint(x: x + cw * 0.5, y: top - ch * 0.5), CGPoint(x: x + cw, y: top - ch), CGPoint(x: x + cw, y: top),
    ]), paint.cap.rgb, paint.ink.rgb, w)
    let n = max(1, v.innings), cell = W * 0.594 / Double(n), x0 = x - W * 0.45, tall = H * 0.32
    for (r, side) in [v.away, v.away == "A" ? "B" : "A"].enumerated() {
      let cy = top + H * (0.29 + Double(r) * 0.42), cells = CGMutablePath()
      for i in 0..<n { cells.addRect(CGRect(x: x0 + Double(i) * cell * 1.13, y: cy - tall / 2, width: cell, height: tall)) }
      cells.addRect(CGRect(x: x + W * 0.25, y: cy - tall / 2, width: W * 0.2, height: tall))
      fillWinding(cells, paint.cell.rgb)
      if tall > 9 {
        for (i, runs) in (v.runs[side] ?? []).prefix(n).enumerated() {
          if let runs {
            print(String(runs), at: CGPoint(x: x0 + Double(i) * cell * 1.13 + cell / 2, y: cy), height: tall * 0.9, paint.paper.rgb, room: cell * 0.8)
          }
        }
      }
      print(String(v.totals[side] ?? 0), at: CGPoint(x: x + W * 0.35, y: cy), height: tall * 1.05, paint.cap.rgb)
    }
  }

  /// Words in the display face, centred. `across`: narrowed by it; `room`: no wider.
  private func print(_ text: String, at p: CGPoint, height: Double, _ rgb: Int, across: Double = 1, room: Double = .infinity) {
    guard height >= 2, let color = paint(rgb, 1) else { return }
    let font = CTFontCreateWithName("LondrinaSolid-Black" as CFString, height, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
      NSAttributedString.Key(kCTFontAttributeName as String): font,
      NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
    ]))
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y)
    ctx.scaleBy(x: across * min(1, room / max(1, width)), y: -1)
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: -width / 2, y: -CTFontGetCapHeight(font) / 2)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
  }

  /// The grandstand's roof behind the plate, on posts, and the net before it.
  private static let grandstand = Ballpark.wall.filter { $0.part == .back }
  private func behind(_ p: Ballpark.Post, _ out: Double, _ z: Double) -> Bool {
    projection.view(V3(p.x + p.nx * out, p.y + p.ny * out, z)).z < middleDepth
  }
  private func parkRoof() {
    let g = Self.grandstand, paint = park(), deep = Ballpark.rowOut(Ballpark.rows) + 0.2
    if g.contains(where: { behind($0, deep, 4.5) || behind($0, 0.9, 3.95) || behind($0, 0.9, 3.65) }) { return }
    let back = g.map { lifted($0, deep, 4.5) }, front = g.map { lifted($0, 0.9, 3.95) }, lip = g.map { lifted($0, 0.9, 3.65) }
    let m = g[4], s = unit(projection.view(V3(m.x + m.nx * 0.9, m.y + m.ny * 0.9, 3.95)).z), w = inkFor(s * 3)
    let posts = CGMutablePath()
    for i in stride(from: 0, to: g.count, by: 2) { posts.addPath(open([lifted(g[i], 0.9, Ballpark.rowZ(1)), lifted(g[i], 0.9, 3.7)])) }
    stroke(posts, paint.post.rgb, max(1, s * 0.09))
    inked(strip(front, back), paint.roof.rgb, paint.ink.rgb, w)
    inked(strip(front, lip), paint.roofShade.rgb, paint.ink.rgb, w)
  }
  private func parkNet() {
    let g = Self.grandstand.dropFirst().dropLast()
    if g.contains(where: { behind($0, 0, Ballpark.wallH) || behind($0, 0, 2.9) }) { return }
    let low = g.map { lifted($0, 0, Ballpark.wallH) }, high = g.map { lifted($0, 0, 2.9) }
    func mix(_ a: CGPoint, _ b: CGPoint, _ u: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u) }
    let m = CGMutablePath()
    for i in 0..<(low.count - 1) {
      for u in stride(from: 0.0, to: 1, by: 0.25) { m.addPath(open([mix(low[i], low[i + 1], u), mix(high[i], high[i + 1], u)])) }
    }
    for z in stride(from: 0.0, through: 1, by: 0.125) { m.addPath(open(low.indices.map { mix(low[$0], high[$0], z) })) }
    stroke(m, park().ink.rgb, 0.8, alpha: 0.35)
  }
}

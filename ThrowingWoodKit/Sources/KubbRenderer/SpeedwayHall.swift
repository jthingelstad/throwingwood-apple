import CoreGraphics
import CoreText
import Foundation
import KubbPitch

/// Speed Kubb's place, after the web's src/modes/speed/hall.js and speedway.js: a race hall
/// of glass in steel arches, one to a lane, over a foot with a chequered band and a rail,
/// long banners between the arches, and the lanes side by side on its floor. Each lane has
/// its colour down its sides, a bay behind its far baseline that its wood stands clear
/// against, and a timing board with three start lights. Measures are metres and the web's.
enum SpeedwayHall {
  /// The parts of the hall, each with a colour of its own (SpeedwayColors.hall).
  enum Part: String, CaseIterable {
    case glass, cloud, far, bar, wall, steel, steelDark, banner, foot, light, ink, rail
  }
  /// A wall's shapes in its own plane, back to front: x along it from its middle, y up it.
  struct Wall {
    let half: Double
    var layers: [(part: Part, shapes: [[CGPoint]])]
  }

  static let spacing = 6.2, wallY = 13.0, backY = -9.0, sideX = 24.0, height = 7.5, sideBay = 4.4
  static let bay = 10.4, square = 0.25, lightsFor = 3000
  static let lanes = [-2, -1, 0, 1, 2]
  static let far = setOut(length: 2 * sideX, bay: spacing)
  static let side = setOut(length: wallY - backY, bay: sideBay)

  private static let foot = 1.34, rail = 0.13, beam = 4.59, spring = 2.0, arch = 1.75, ringWidth = 0.24
  private static let column = 0.42, bars = 3, steps = 20
  private static let chequer = (from: 0.4, square: 0.3, clear: 1.45)

  private static func setOut(length: Double, bay: Double) -> Wall {
    var shapes: [Part: [[CGPoint]]] = [:]
    func add(_ part: Part, _ points: [CGPoint]) { shapes[part, default: []].append(points) }
    func p(_ u: Double, _ z: Double) -> CGPoint { CGPoint(x: u, y: z) }
    func box(_ part: Part, _ u0: Double, _ z0: Double, _ u1: Double, _ z1: Double) {
      add(part, [p(u0, z0), p(u1, z0), p(u1, z1), p(u0, z1)])
    }
    let half = length / 2, n = Int((half - bay / 2) / bay + 1e-6), r = bay / 2 - column
    let bays = (-n...n).map { Double($0) * bay }
    func curve(_ c: Double, _ rx: Double, _ rise: Double) -> [CGPoint] {
      (0...steps).map { i in
        let a = Double.pi * (1 - Double(i) / Double(steps))
        return p(c + rx * cos(a), spring + rise * sin(a))
      }
    }
    // a band between two such curves, in pieces that can each be clipped
    func band(_ part: Part, _ a: [CGPoint], _ b: [CGPoint]) {
      for i in 0..<steps { add(part, [a[i], a[i + 1], b[i + 1], b[i]]) }
    }
    for (k, c) in bays.enumerated() {
      box(.glass, c - r, foot, c + r, spring)
      add(.glass, curve(c, r, arch))
      box(.far, c - r, foot, c + r, foot + 0.34 + 0.12 * Double(k % 2))
      // a cloud in every window, not in the same place
      let at = c + Double((k * 37) % 5) * 0.55 - 1.1, z = 2.25 + Double((k * 23) % 3) * 0.28
      add(.cloud, [p(at - 0.95, z), p(at + 0.95, z), p(at + 0.6, z + 0.2), p(at + 0.3, z + 0.24),
                   p(at + 0.08, z + 0.44), p(at - 0.3, z + 0.4), p(at - 0.45, z + 0.2)])
      for i in 1...bars {
        let u = -r + 2 * r * Double(i) / Double(bars + 1)
        box(.bar, c + u - 0.035, foot, c + u + 0.035, spring + arch * (1 - (u / r) * (u / r)).squareRoot())
      }
      box(.bar, c - r, spring - 0.035, c + r, spring + 0.035)
      let outer = curve(c, r, arch), inner = curve(c, r - ringWidth, arch - ringWidth)
      band(.wall, outer, outer.map { p($0.x, height) })
      band(.steel, outer, inner)
      band(.steelDark, inner, curve(c, r - ringWidth - 0.07, arch - ringWidth - 0.07))
    }
    // the columns between the arches, their steel, and a banner down each
    for k in -1...(2 * n) {
      let c = (Double(k - n) + 0.5) * bay
      box(.wall, k < 0 ? -half : c - column, foot, k == 2 * n ? half : c + column, height)
      if abs(c) + 0.4 > half { continue }  // in a corner: bare wall
      box(.steel, c - 0.2, foot, c + 0.2, spring + 0.1)
      box(.steelDark, c - 0.3, spring + 0.1, c + 0.3, spring + 0.24)
      let top = beam - 0.09, low = 2.75
      add(.banner, [p(c - 0.4, top), p(c + 0.4, top), p(c + 0.4, low), p(c, low + 0.3)])
      add(.banner, [p(c - 0.4, top), p(c, low + 0.3), p(c - 0.4, low)])
      box(.light, c - 0.4, 3.7, c + 0.4, 4.1)
      for i in 0..<4 {
        let u = c - 0.4 + Double(i) * 0.2, z = i % 2 == 1 ? 3.7 : 3.9
        box(.ink, u, z, u + 0.2, z + 0.2)
      }
    }
    box(.steel, -half, beam, half, beam + 0.2)
    box(.steelDark, -half, beam - 0.09, half, beam)
    // the foot, its chequered band between the lanes' boards, and the rail
    let q = chequer.square, z = chequer.from
    box(.foot, -half, 0, half, foot)
    for k in 0...bays.count {
      let u0 = k > 0 ? bays[k - 1] + chequer.clear : -half, u1 = k < bays.count ? bays[k] - chequer.clear : half
      box(.light, u0, z, u1, z + 2 * q)
      let count = max(2, 2 * Int(((u1 - u0) / q / 2).rounded())), w = (u1 - u0) / Double(count)
      for i in 0..<count {
        let u = u0 + Double(i) * w, low = z + (i % 2 == 1 ? q : 0)
        box(.ink, u, low, u + w, low + q)
      }
    }
    box(.rail, -half, foot, half, foot + rail)
    // (the web's order: the wall over the glass, the foot last)
    return Wall(half: half, layers: Part.allCases.compactMap { part in shapes[part].map { (part, $0) } })
  }
}

/// What a race's timing boards show.
struct SpeedBoard: Equatable, Decodable, Sendable {
  /// ms since GO, below nothing while the count runs.
  var now: Int
  var countdown: Int
  /// The lights are dark once a race is over, however short it was.
  var over = false
  /// King Race: a lane that is done shows its own time.
  var mine: Int?, theirs: Int?
  /// Kubb 99: how many are still in, of how many.
  var still: Int?, of: Int?
  /// Kubb 99: a rival's own board over their pitch, by where the pitch stands.
  struct Side: Equatable, Decodable, Sendable { let name: String, out: Bool, cracks, colour: Int }
  var sides: [Int: Side] = [:]

  init(_ race: RaceScore, at now: Int) {
    let me = race.lane ?? "A"
    self.now = now
    over = race.phase == "over"
    countdown = race.countdown
    if race.many == nil {
      (mine, theirs) = (race.lanes[me]?.time, race.lanes[race.other(me)]?.time)
    } else {
      (still, of) = (race.lanes.values.filter { !$0.done }.count, race.lanes.count)
    }
  }

  /// How many lights are lit: 0 dark, 1 to 3 in the count, 4 green.
  var lit: Int {
    if over || now > SpeedwayHall.lightsFor { return 0 }
    if now >= 0 { return 4 }
    return min(3, max(1, (now + countdown) * 3 / max(1, countdown) + 1))
  }
}

extension Painter {
  /// The hall, its floor and its boards, under the pitch's own lines, marks and pieces.
  func speedway(_ board: SpeedBoard?, turned: Bool, across: Bool = false) {
    let S = SpeedwayHall.self, paint = SpeedwayColors.self
    let field = PitchField.plain, half = field.halfWidth
    func fy(_ y: Double) -> Double { turned ? field.length - y : y }
    func fx(_ x: Double) -> Double { turned ? -x : x }
    func strip(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ tone: Int) {
      fill(quad(x0, min(fy(y0), fy(y1)), x1, max(fy(y0), fy(y1))), tone)
    }
    ctx.setFillColor(color(paint.hall(.wall)))
    ctx.fill(projection.viewport)
    strip(-S.sideX, S.backY, S.sideX, S.wallY, paint.floor)
    // the walls that face the camera, the far one last: the boards stand before it
    wall(S.far, V3(fx(-S.sideX), fy(S.backY), 0), V3(fx(S.sideX), fy(S.backY), 0))
    wall(S.side, V3(fx(-S.sideX), fy(S.backY), 0), V3(fx(-S.sideX), fy(S.wallY), 0))
    wall(S.side, V3(fx(S.sideX), fy(S.backY), 0), V3(fx(S.sideX), fy(S.wallY), 0))
    wall(S.far, V3(fx(-S.sideX), fy(S.wallY), 0), V3(fx(S.sideX), fy(S.wallY), 0))
    for i in -3...3 {
      let x = fx((Double(i) + 0.5) * S.spacing)
      stroke(line(V3(x, fy(-6), 0), V3(x, fy(S.wallY - 0.5), 0)), paint.floorLine, 2)
    }
    for n in S.lanes {
      let x = fx(Double(across ? -n : n) * S.spacing), tone = board?.sides[n]?.colour ?? paint.lane(n)
      for i in 0..<5 {
        let x0 = x - half + Double(i) * half * 2 / 5
        strip(x0, 0, x0 + half * 2 / 5, field.length, i % 2 == 0 ? paint.turfStripe : paint.turf)
      }
      strip(x - half, -1.3, x + half, -0.7, tone)
      strip(x - half, field.length, x + half, S.bay, paint.bay)
      strip(x - half, S.bay + 2 * S.square, x + half, S.wallY, tone)
      strip(x - half, S.bay, x + half, S.bay + 2 * S.square, paint.hall(.light))
      let count = Int((half * 2 / S.square).rounded()), squares = CGMutablePath()
      for i in 0..<count {
        let u = x - half + Double(i) * S.square, y = S.bay + (i % 2 == 1 ? S.square : 0)
        squares.addPath(quad(u, min(fy(y), fy(y + S.square)), u + S.square, max(fy(y), fy(y + S.square))))
      }
      fill(squares, paint.hall(.ink))
      for at in [-2.98, 2.76] { strip(x + at, -6, x + at + 0.22, S.wallY, tone) }
      if n != 0 {
        let box = [V3(x - half, 0, 0), V3(x + half, 0, 0), V3(x + half, field.length, 0), V3(x - half, field.length, 0)]
        stroke(poly(box), paint.floorLine, 1.2)
      }
    }
    // Kubb 99's own board goes once its lights have: the tiles stand in front of it and say
    // who is in. A TV has the room for both.
    #if os(tvOS)
    let said = false
    #else
    let said = board?.still != nil && board?.lit == 0
    #endif
    for n in S.lanes where n != 0 || !said {
      timingBoard(n, at: V3(fx(Double(across ? -n : n) * S.spacing), fy(12.2), 0), board, turned: turned)
    }
  }

  /// One wall, standing from `a` to `b`: a path to a colour, of what is in the picture.
  private func wall(_ wall: SpeedwayHall.Wall, _ a: V3, _ b: V3) {
    let middle = (a + b) * 0.5, along = (b - a) / (2 * wall.half), view = projection.viewport
    // facing away or all behind the camera
    let up = V3(0, 0, SpeedwayHall.height), whole = projection.polygon([a, b, b + up, a + up])
    guard whole.count > 2, path(whole).boundingBoxOfPath.intersects(view) else { return }
    for (part, shapes) in wall.layers {
      let seen = CGMutablePath()
      for shape in shapes {
        let points = projection.polygon(shape.map { middle + along * Double($0.x) + V3(0, 0, Double($0.y)) })
        guard points.count > 2, !points.allSatisfy({ $0.x < view.minX }), !points.allSatisfy({ $0.x > view.maxX }),
          !points.allSatisfy({ $0.y < view.minY }), !points.allSatisfy({ $0.y > view.maxY }) else { continue }
        seen.addLines(between: points)
        seen.closeSubpath()
      }
      guard !seen.isEmpty else { continue }
      ctx.setFillColor(color(SpeedwayColors.hall(part)))
      ctx.addPath(seen)
      ctx.fillPath(using: .winding)
    }
  }

  private func upright(_ at: V3, _ x0: Double, _ z0: Double, _ x1: Double, _ z1: Double, _ tone: Int) -> CGRect {
    let p = poly([at + V3(x0, 0, z0), at + V3(x1, 0, z0), at + V3(x1, 0, z1), at + V3(x0, 0, z1)])
    guard !p.isEmpty else { return .null }
    fill(p, tone)
    return p.boundingBoxOfPath
  }

  /// A lane's timing board: its time, or how many are in, and its three start lights.
  private func timingBoard(_ n: Int, at: V3, _ board: SpeedBoard?, turned: Bool) {
    let half = 1.15, foot = 0.3, top = 0.86, lights = 0.5, housing = 0.3, e = 0.045, paint = SpeedwayColors.self
    _ = upright(at, -half - e, foot - e, half + e, top + e, paint.cream)
    _ = upright(at, -lights - e, top, lights + e, top + housing + e, paint.cream)
    let face = upright(at, -half, foot, half, top, paint.board)
    _ = upright(at, -lights, top, lights, top + housing, paint.board)
    guard !face.isNull else { return }
    let side = board?.sides[n]
    if let side, face.height > 5 {
      digits(side.name, in: face, size: 0.6, side.out ? paint.bulb.red : paint.digits)
    } else if let board, face.height > 5 {
      let done = n == 0 ? board.mine : n == 1 ? board.theirs : nil
      if let still = board.still, let of = board.of {
        if n == 0 { digits(gameText("\(still) of \(of) in"), in: face, size: 0.6, paint.digits) }
      } else if n == 0 || n == 1 {
        digits(RaceWords.clock(done ?? max(0, board.now)), in: face, size: 0.72, done == nil ? paint.digits : paint.lane(n))
      }
    }
    _ = upright(at, -half, foot, half, foot + 0.06, side?.colour ?? paint.lane(n))
    // once the race runs, a rival's lights count their cracks
    let cracks = (board?.now ?? 0) > SpeedwayHall.lightsFor ? side?.cracks : nil
    let lit = cracks ?? board?.lit ?? 0, r = housing * 0.36, z = top + housing / 2
    for i in 0..<3 {
      let x = (turned ? 1.0 : -1) * Double(i - 1) * housing * 0.95
      guard let c = projection.project(at + V3(x, 0, z)), let edge = projection.project(at + V3(x + r, 0, z)) else { continue }
      let radius = abs(edge.x - c.x)
      guard radius >= 1 else { continue }
      let tone = cracks == nil && lit == 4 ? paint.bulb.green : i < lit ? paint.bulb.red : paint.bulb.off
      ctx.setFillColor(color(tone))
      ctx.fillEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
    }
  }

  private func digits(_ text: String, in box: CGRect, size: CGFloat, _ tone: Int) {
    let font = CTFontCreateWithName("LondrinaSolid-Black" as CFString, box.height * size, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
      NSAttributedString.Key(kCTFontAttributeName as String): font,
      NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(tone),
    ]))
    let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)), fit = min(1, box.width * 0.86 / max(1, width))
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.textMatrix = .identity
    ctx.translateBy(x: box.midX, y: box.midY)
    ctx.scaleBy(x: fit, y: -1)
    ctx.textPosition = CGPoint(x: -width / 2, y: -CTFontGetCapHeight(font) / 2)
    CTLineDraw(line, ctx)
  }
}

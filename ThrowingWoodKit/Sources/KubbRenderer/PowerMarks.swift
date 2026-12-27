import CoreGraphics
import Foundation

/// A list the engine sends as an array, or as `{}` when it is empty (a Lua table has no
/// kind until it holds something).
struct PowerList<T: Decodable & Equatable>: Decodable, Equatable {
  let list: [T]
  init(_ list: [T] = []) { self.list = list }
  init(from decoder: Decoder) throws { list = (try? [T](from: decoder)) ?? [] }
}

/// What stands in a game of Power Kubb (the engine's `effects`): a shield on a kubb, a
/// boulder on its spot, a stolen baton. Places are in the Power view's `frame`.
struct PowerEffect: Decodable, Equatable {
  let id: Int?
  let move: String
  let side: String?
  /// The engine turns it counts in.
  let starts, ends: Int?
  let kubb: String?
  let x, y, r: Double?
}

/// What the last action caused, in order (the engine's `events`): `earn` (side, amount,
/// why, kubb), `buy` (side, move, cost), `effect` (move, kubb or x and y), `blast`, `ended`.
struct PowerEvent: Decodable, Equatable {
  let kind: String
  let side, move, why, kubb: String?
  let amount, cost: Int?
  let x, y, r, t: Double?
}

/// The boulder's size, the engine's.
struct PowerBoulder: Decodable, Equatable { let r, hx, hy, hz: Double? }

/// Power Kubb's moves on the pitch (the web's modes/power/fx.js): a shield on its kubb,
/// and the boulder, marked where it will come down and standing from the other side's
/// next turn. Places are kept as Team A sees the pitch, as the blasts are. A picture
/// only: what a shield stops and a boulder turns aside is the engine's.
struct PowerMarks: Decodable, Equatable {
  /// A boulder's drop, s (fx.js `LIFE.fall`), and from how high, m.
  static var fall: Double { PowerLook.life("fall") }
  static let drop = 2.4

  struct Shield: Decodable, Equatable {
    let kubb: String?
    let x, y: Double?
  }
  struct Rock: Decodable, Equatable {
    let id: Int
    let x, y: Double
    /// Half its side, and half its height, m.
    let half, hz: Double
    /// It stands; until its turn comes only its place is marked.
    var up: Bool
    /// Seconds since it came down; nil: it stood when this game was opened.
    var age: Double?
    /// How far over the floor it still is.
    func lift(reduced: Bool) -> Double {
      guard let age, !reduced, age < PowerMarks.fall else { return 0 }
      let u = age / PowerMarks.fall
      return PowerMarks.drop * (1 - u * u)
    }
  }
  /// What just happened, for a moment: a shield flies apart (`broke`), a kubb is stood
  /// back up (`stood`), the boulder comes down (`landed`).
  struct Moment: Decodable, Equatable {
    let kind: String
    let kubb: String?
    let x, y, r: Double?
    var age = 0.0
    var life: Double { PowerLook.life(kind) }
  }
  var shields: [Shield] = []
  /// Every boulder in play: one side's may stand while the other's is only marked.
  var rocks: [Rock] = []
  var rock: Rock? { rocks.first }
  var moments: [Moment] = []
  /// The move the baton in hand carries.
  var armed: String?
  /// The events these marks have shown, and the totals that tell one action's from the
  /// last's though they read the same.
  private var events: [PowerEvent] = []
  private var totals: [Int] = []
  /// Nothing to draw.
  var isEmpty: Bool { shields.isEmpty && rocks.isEmpty && moments.isEmpty }

  static func turn(_ x: Double, _ y: Double, _ turned: Bool) -> (x: Double, y: Double) {
    turned ? (-x, PitchField.plain.length - y) : (x, y)
  }

  /// `turn`: the engine's turn now. `was`: the marks before this view; nil for the first
  /// view of a game, whose boulder stood already and does not drop.
  init?(_ power: PowerScore?, turn: Int?, was: PowerMarks?, first: Bool) {
    guard let power else { return nil }
    let back = power.frame == "B"
    let effects = power.effects?.list ?? []
    shields = effects.filter { $0.move == "shield" }.map { e in
      let p = e.x.flatMap { x in e.y.map { Self.turn(x, $0, back) } }
      return Shield(kubb: e.kubb, x: p?.x, y: p?.y)
    }
    armed = power.armed
    moments = was?.moments ?? []
    for e in effects where e.move == "boulder" {
      guard let x = e.x, let y = e.y else { continue }
      let p = Self.turn(x, y, back)
      let r = e.r ?? power.boulder?.r ?? 0.354
      let up = !((turn ?? .max) < (e.starts ?? 0))
      let id = e.id ?? 0
      // it stood already: its drop goes on; else it comes down now
      let stood = was?.rocks.first { $0.id == id && $0.up }
      let age: Double? = up && !first ? (stood != nil ? stood?.age : 0) : nil
      let rock = Rock(
        id: id, x: p.x, y: p.y, half: power.boulder?.hx ?? r / 2.0.squareRoot(), hz: power.boulder?.hz ?? 0.22, up: up, age: age)
      if up, !first, stood == nil {
        moments.append(Moment(kind: "landed", kubb: nil, x: rock.x, y: rock.y, r: rock.half * 2.0.squareRoot()))
      }
      rocks.append(rock)
    }
    events = power.events?.list ?? []
    totals = ["A", "B"].flatMap { [power.totals?[$0]?.earned ?? 0, power.totals?[$0]?.spent ?? 0] }
    guard !first, let was, was.events != events || was.totals != totals else { return }
    // (hud.js `release`) a healed kubb stands; a shield's effect with no purchase is its end
    let buys = events.contains { $0.kind == "buy" }
    for event in events where event.kind == "effect" {
      let p = event.x.flatMap { x in event.y.map { Self.turn(x, $0, back) } }
      if event.move == "heal", buys {
        moments.append(Moment(kind: "stood", kubb: event.kubb, x: p?.x, y: p?.y, r: nil))
      } else if event.move == "shield", !buys {
        moments.append(Moment(kind: "broke", kubb: event.kubb, x: p?.x, y: p?.y, r: nil))
      }
    }
  }

  /// For a reader who asked for less motion: the boulder stands at once.
  mutating func still() { for i in rocks.indices { rocks[i].age = nil } }

  /// True while the picture changes.
  mutating func tick(_ dt: Double) -> Bool {
    guard dt > 0 else { return false }
    var changed = false
    for i in rocks.indices {
      guard let age = rocks[i].age, age < Self.fall else { continue }
      rocks[i].age = age + dt
      changed = true
    }
    if !moments.isEmpty {
      for i in moments.indices { moments[i].age += dt }
      moments.removeAll { $0.age >= $0.life }
      changed = true
    }
    return changed
  }
}

extension PowerLook {
  /// A colour by its name in look.json, as the pitch's painter takes one.
  /// How long a moment on the pitch lasts, s (fx.js `LIFE`).
  static func life(_ kind: String) -> Double { file?.life?[kind] ?? 0 }
  static func rgb(_ list: [Double]?) -> (rgb: Int, alpha: Double) {
    guard let c = list, c.count == 4 else { return (0, 0) }
    return ((Int(c[0]) << 16) | (Int(c[1]) << 8) | Int(c[2]), c[3])
  }
  static func rgb(_ name: String) -> (rgb: Int, alpha: Double) {
    guard let c = file?.colors[name], c.count == 4 else { return (0, 0) }
    return ((Int(c[0]) << 16) | (Int(c[1]) << 8) | Int(c[2]), c[3])
  }
}

extension Painter {
  private var inkOfPower: Int { PowerLook.rgb("ink").rgb }

  /// Where a shield is: its kubb as shown, else its own spot.
  private func place(_ s: PowerMarks.Shield, _ items: [Piece], turned: Bool) -> V3? {
    if let id = s.kubb, let it = items.first(where: { $0.id == id }) { return V3(it.x, it.y, 0) }
    guard let x = s.x, let y = s.y else { return nil }
    let p = PowerMarks.turn(x, y, turned)
    return V3(p.x, p.y, 0)
  }

  /// Under the pieces: the ground a shield covers, and where a boulder will come down
  /// (fx.js `drawUnder`, `drawGhost`).
  func powerUnder(_ marks: PowerMarks, items: [Piece], turned: Bool) {
    let shield = PowerLook.rgb("shield")
    for s in marks.shields {
      guard let at = place(s, items, turned: turned) else { continue }
      let disc = ring(at, 0.2)
      fill(disc, shield.rgb, alpha: 0.55)
      stroke(disc, inkOfPower, 1.6)
    }
    for rock in marks.rocks where !rock.up {
      let p = PowerMarks.turn(rock.x, rock.y, turned), a = rock.half
      let square = groundPath([V3(p.x - a, p.y - a, 0), V3(p.x + a, p.y - a, 0), V3(p.x + a, p.y + a, 0), V3(p.x - a, p.y + a, 0)])
      let cross = CGMutablePath()
      for s in [-1.0, 1.0] {
        guard let from = projection.project(V3(p.x - a * 0.55, p.y - a * 0.55 * s, 0)),
          let to = projection.project(V3(p.x + a * 0.55, p.y + a * 0.55 * s, 0))
        else { continue }
        cross.move(to: from)
        cross.addLine(to: to)
      }
      let ghost = PowerLook.rgb("ghost")
      fill(square, ghost.rgb, alpha: ghost.alpha)
      for (tone, width) in [(inkOfPower, 6.0), (PowerLook.rgb("paper").rgb, 2.8)] {
        stroke(square, tone, width)
        stroke(cross, tone, width)
      }
    }
  }

  /// A moment's place: its kubb as shown, else its own spot.
  private func place(_ m: PowerMarks.Moment, _ items: [Piece], turned: Bool) -> V3? {
    place(PowerMarks.Shield(kubb: m.kubb, x: m.x, y: m.y), items, turned: turned)
  }
  private func eased(_ u: Double) -> Double { 1 - pow(1 - max(0, min(1, u)), 3) }
  private func chance(_ i: Int) -> Double { woodHash(UInt32(truncatingIfNeeded: i)) }

  /// Over the pieces, the moments (fx.js `draw_broke`, `draw_stood`, `draw_landed`).
  func powerMoments(_ marks: PowerMarks, items: [Piece], turned: Bool, reduced: Bool) {
    let paper = PowerLook.rgb("paper").rgb, smoke = PowerLook.rgb("smoke").rgb, tone = PowerLook.rgb("shield").rgb
    let hot = PowerLook.rgb(PowerLook.file?.fire.last).rgb
    for m in marks.moments {
      guard m.life > 0, let at = place(m, items, turned: turned) else { continue }
      let life = m.age / m.life
      let v = projection.view(at + V3(0, 0, m.kind == "broke" ? 0.12 : 0))
      guard v.z >= PitchProjection.near else { continue }
      let p = projection.screen(v), side = projection.screen(v + V3(1, 0, 0))
      let metre = abs(side.x - p.x)
      switch m.kind {
      case "broke":
        let s = max(metre, 55), bits = CGMutablePath()
        for i in 0..<10 {
          let th = Double(i) / 10 * 2 * .pi + chance(i) * 0.4
          let d = s * (0.12 + 0.55 * eased(life) * (0.6 + 0.6 * chance(i * 3)))
          let x = p.x + cos(th) * d, y = p.y + sin(th) * d * 0.9 + s * 0.35 * life * life
          let r = s * 0.075, a = th + life * 5
          for k in 0..<3 {
            let b = a + Double(k) * 2 * .pi / 3
            let q = CGPoint(x: x + cos(b) * r, y: y + sin(b) * r * (k == 0 ? 1.3 : 0.7))
            if k == 0 { bits.move(to: q) } else { bits.addLine(to: q) }
          }
          bits.closeSubpath()
        }
        stroke(bits, inkOfPower, 1.8, alpha: 1 - life * life)
        fill(bits, tone, alpha: 1 - life * life)
      case "stood":
        let s = max(metre, 70)
        stroke(ring(at, 0.15 + 0.35 * eased(life)), paper, 4, alpha: 1 - life)
        let crosses = CGMutablePath()
        for i in 0..<5 {
          let x = p.x + Double(i - 2) * s * 0.11, y = p.y - s * (0.1 + (0.35 + 0.3 * chance(i + 4)) * eased(life))
          let r = s * 0.042, w = r * 0.36
          crosses.addRect(CGRect(x: x - w, y: y - r, width: w * 2, height: r * 2))
          crosses.addRect(CGRect(x: x - r, y: y - w, width: r * 2, height: w * 2))
        }
        let alpha = max(0, min(1, (1 - life) * 2))
        stroke(crosses, inkOfPower, 2.2, alpha: alpha)
        fill(crosses, hot, alpha: alpha)
      case "landed":
        // dust runs out from under it once it is down
        let drop = reduced ? 0 : PowerMarks.fall / m.life
        guard life >= drop else { continue }
        let u = (life - drop) / (1 - drop), r = m.r ?? 0.2
        let alpha = max(0, min(1, (1 - u) * 1.6))
        for i in 0..<9 {
          let th = Double(i) / 9 * 2 * .pi
          let c = CGPoint(
            x: p.x + cos(th) * metre * r * (1 + 1.3 * eased(u)),
            y: p.y + sin(th) * metre * r * 0.45 * (1 + eased(u)) - metre * 0.06 * u)
          let size = metre * r * 0.42 * (1 - u * 0.6)
          let puff = CGPath(ellipseIn: CGRect(x: c.x - size, y: c.y - size, width: size * 2, height: size * 2), transform: nil)
          stroke(puff, inkOfPower, 1.4, alpha: alpha)
          fill(puff, smoke, alpha: alpha)
        }
      default: break
      }
    }
  }

  /// Over the pieces: a shield before the kubb it is on (fx.js `drawShield`).
  func powerOver(_ marks: PowerMarks, items: [Piece], turned: Bool) {
    let tone = PowerLook.rgb("shield"), glass = PowerLook.rgb("shieldGlass")
    for s in marks.shields {
      guard let at = place(s, items, turned: turned) else { continue }
      let v = projection.view(at + V3(0, 0, 0.1))
      guard v.z >= PitchProjection.near else { continue }
      let c = projection.screen(v), side = projection.screen(v + V3(1, 0, 0))
      let m = abs(side.x - c.x)
      let path = PowerMarks.shield(c, max(0.15 * m, 7), max(0.2 * m, 9))
      fill(path, glass.rgb, alpha: glass.alpha)
      stroke(path, inkOfPower, 4.6)
      stroke(path, tone.rgb, 2.2)
    }
  }

}

extension PowerMarks {
  /// The small map (fx.js `drawMarks`): the boulder where it stands, an outline until it
  /// does, and a shield on the kubb it is on. `point`: metres as shown to the map's pt.
  func map(in ctx: PitchCanvas, items: [Piece], turned: Bool, scale s: Double, point: (Double, Double) -> CGPoint) {
    let ink = PowerLook.rgb("ink").rgb
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.setLineJoin(.round)
    for rock in rocks {
      let at = Self.turn(rock.x, rock.y, turned), c = point(at.x, at.y)
      let a = max(3.5, rock.half * s)
      let p = CGMutablePath()
      p.addLines(between: [
        CGPoint(x: c.x - a, y: c.y + a), CGPoint(x: c.x - a, y: c.y - a * 0.4), CGPoint(x: c.x - a * 0.3, y: c.y - a),
        CGPoint(x: c.x + a, y: c.y - a * 0.6), CGPoint(x: c.x + a, y: c.y + a),
      ])
      p.closeSubpath()
      ctx.setLineWidth(1.2)
      if rock.up {
        ctx.setFillColor(color(PowerLook.rgb("rock").rgb))
        ctx.addPath(p)
        ctx.fillPath()
        ctx.setStrokeColor(color(ink))
      } else {
        ctx.setLineDash(phase: 0, lengths: [2, 1.5])
        ctx.setStrokeColor(color(PowerLook.rgb("paper").rgb))
      }
      ctx.addPath(p)
      ctx.strokePath()
      ctx.setLineDash(phase: 0, lengths: [])
    }
    for shield in shields {
      var at: (x: Double, y: Double)?
      if let id = shield.kubb, let it = items.first(where: { $0.id == id }) { at = (it.x, it.y) }
      else if let x = shield.x, let y = shield.y { at = Self.turn(x, y, turned) }
      guard let at else { continue }
      let c = point(at.x, at.y), r = max(6.5, s * 0.42)
      let path = Self.shield(c, r * 0.9, r)
      ctx.setFillColor(color(PowerLook.rgb("shield").rgb))
      ctx.addPath(path)
      ctx.fillPath()
      ctx.setStrokeColor(color(ink))
      ctx.setLineWidth(1.4)
      ctx.addPath(path)
      ctx.strokePath()
    }
  }

  /// A shield's outline round `c`, `w` and `h` from its middle to its edges.
  static func shield(_ c: CGPoint, _ w: Double, _ h: Double) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: c.x, y: c.y - h))
    p.addLine(to: CGPoint(x: c.x + w, y: c.y - h * 0.72))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + h), control: CGPoint(x: c.x + w, y: c.y + h * 0.55))
    p.addQuadCurve(to: CGPoint(x: c.x - w, y: c.y - h * 0.72), control: CGPoint(x: c.x - w, y: c.y + h * 0.55))
    p.closeSubpath()
    return p
  }
}

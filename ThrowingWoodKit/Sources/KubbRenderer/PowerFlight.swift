import CoreGraphics
import Foundation

/// What a powered baton looks like (the web's modes/power/fx.js `drawFlight`,
/// `drawMotes`): the trail of a floating or a giant one, a bomb's red band, lit fuse and
/// smoke, and the grit that lifts off the floor while Low G's is in hand. A picture only.
struct PowerFlight: Decodable, Equatable {
  struct Spot: Decodable, Equatable {
    let x, y, z: Double
    var age = 0.0
  }
  let move: String
  let ids: [String]
  var trail: [Spot] = []

  /// The baton as shown now.
  mutating func observe(_ items: [Piece]) {
    guard let it = items.first(where: { ids.contains($0.id) }) else { return }
    if let last = trail.last, hypot(hypot(it.x - last.x, it.y - last.y), it.z - last.z) <= 0.12 { return }
    trail.append(Spot(x: it.x, y: it.y, z: it.z))
    if trail.count > 40 { trail.removeFirst() }
  }
  mutating func tick(_ dt: Double) { for i in trail.indices { trail[i].age += dt } }
}

extension Painter {
  private func grain(_ i: Int) -> Double { woodHash(UInt32(truncatingIfNeeded: i)) }

  /// Low gravity: grit lifts off the floor.
  func powerMotes(time: Double, reduced: Bool) {
    let bits = CGMutablePath()
    for i in 0..<46 {
      let u = reduced ? grain(i) : (time * (0.1 + 0.1 * grain(i * 3)) + grain(i)).truncatingRemainder(dividingBy: 1)
      let v = projection.view(V3((grain(i * 5 + 1) - 0.5) * 6.4, grain(i * 7 + 2) * 9, u * 1.7))
      guard v.z >= PitchProjection.near else { continue }
      let p = projection.screen(v), r = max(1.1, 0.035 * metre(v)) * sin(u * .pi)
      bits.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
    }
    stroke(bits, PowerLook.rgb("ink").rgb, 1)
    fill(bits, PowerLook.rgb("paper").rgb)
  }

  /// A metre at a point of the view, pt.
  private func metre(_ v: V3) -> Double { abs(projection.screen(v + V3(1, 0, 0)).x - projection.screen(v).x) }

  func powerFlight(_ f: PowerFlight, items: [Piece], time: Double) {
    guard let it = items.first(where: { f.ids.contains($0.id) }) else { return }
    let bomb = f.move == "bomb"
    var path: [Ribbon.Point?] = []
    ctx.setLineCap(.round)
    for (i, t) in f.trail.enumerated() {
      let v = projection.view(V3(t.x, t.y, t.z + (bomb ? t.age * 0.25 : 0)))
      guard v.z >= PitchProjection.near else { path.append(nil); continue }
      let p = projection.screen(v)
      if bomb {
        guard t.age <= 0.75, i.isMultiple(of: 2) else { continue }
        let r = (0.03 + t.age * 0.11) * metre(v)
        fill(CGPath(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2), transform: nil),
          PowerLook.rgb("smoke").rgb, alpha: 0.8 * (1 - t.age / 0.75))
      } else {
        path.append(.init(p, half: (f.move == "giant" ? 0.1 : 0.05) * metre(v) / 2))
      }
    }
    for (quad, age) in Ribbon.stretches(path, ages: f.trail.map(\.age)) where !bomb {
      let shape = CGMutablePath()
      shape.addLines(between: quad)
      shape.closeSubpath()
      fill(shape, PowerLook.rgb(f.move == "lowg" ? "paper" : "gold").rgb, alpha: 0.6 * (1 - age / Ribbon.life))
    }
    guard bomb else { return }
    let along = it.rotation.act(V3(0, 0, 1))
    func at(_ d: Double) -> V3 { projection.view(it.center + d * along) }
    let a = at(-0.105), b = at(0.105), tip = at(0.2)
    guard min(a.z, b.z) >= PitchProjection.near else { return }
    let band = CGMutablePath()
    band.move(to: projection.screen(a))
    band.addLine(to: projection.screen(b))
    ctx.setLineCap(.butt)
    stroke(band, PowerLook.rgb(PowerLook.file?.fire.last).rgb, max(3, 0.046 * metre(a)))
    ctx.setLineCap(.round)
    guard tip.z >= PitchProjection.near else { return }
    // the fuse
    let beat = Int(time * 24)
    let spark = star(projection.screen(tip), max(5, 0.07 * metre(tip)) * (0.8 + 0.4 * grain(beat)), points: 5, seed: beat, inner: 0.4)
    stroke(spark, PowerLook.rgb("ink").rgb, 1.2)
    fill(spark, PowerLook.rgb(PowerLook.file?.fire.dropFirst().first).rgb)
  }
}

/// A see-through trail as one ribbon: neighbouring stretches share their edge, so nothing
/// is painted twice (the web's `ribbon`, src/modes/power/fx.js).
enum Ribbon {
  static let life = 0.45
  struct Point {
    let at: CGPoint, half: Double
    init(_ at: CGPoint, half: Double) { (self.at, self.half) = (at, half) }
  }
  /// The four corners and age of each stretch younger than `life`; nil is a point behind
  /// the camera.
  static func stretches(_ points: [Point?], ages: [Double]) -> [([CGPoint], Double)] {
    var normal = CGPoint(x: 0, y: 1)
    let edges = points.indices.map { i -> (CGPoint, CGPoint)? in
      guard let p = points[i] else { return nil }
      let a = (i > 0 ? points[i - 1] : nil)?.at ?? p.at, b = (i + 1 < points.count ? points[i + 1] : nil)?.at ?? p.at
      let long = hypot(b.x - a.x, b.y - a.y)
      if long > 0.01 { normal = CGPoint(x: (a.y - b.y) / long, y: (b.x - a.x) / long) }
      let (x, y) = (normal.x * p.half, normal.y * p.half)
      return (CGPoint(x: p.at.x + x, y: p.at.y + y), CGPoint(x: p.at.x - x, y: p.at.y - y))
    }
    return edges.indices.dropFirst().compactMap { i in
      guard let was = edges[i - 1], let now = edges[i], ages[i] < life else { return nil }
      return ([was.0, now.0, now.1, was.1], ages[i])
    }
  }
}

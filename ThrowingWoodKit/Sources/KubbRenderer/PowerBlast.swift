import CoreGraphics
import Foundation
import simd

/// A Bomb Baton going off on the pitch (the web's modes/power/fx.js `blast`): a flash and
/// a ragged ball of fire over a ring that runs out to the blast's true edge, smoke that
/// rolls up and goes, stones thrown out, and a scorch that fades over the match. The
/// engine says when and how wide (`recording.result.blast`); the place is where the baton
/// stands on the screen at that moment. Presentation only.
struct PowerBlast: Decodable, Equatable {
  static let most = 8
  /// How long the fire burns and the scorch stays, s, and the colours: the web's, from
  /// PowerArt/look.json (fx.js `LIFE`, `FIRE`, `SMOKE`), the fire's coolest first.
  static let life = PowerLook.life("blast"), scorch = PowerLook.life("scorch")
  static let fire: [Int] = (PowerLook.file?.fire ?? []).reversed().map { PowerLook.rgb($0).rgb }
  static let smoke = PowerLook.rgb("smoke").rgb, paper = PowerLook.rgb("paper").rgb
  static let ash = PowerLook.rgb("scorch").rgb, stone = PowerLook.rgb("stone").rgb
  /// On the pitch as Team A sees it, m.
  let x, y, r: Double
  var age = 0.0
  /// Set once the fire is out: only the scorch is left.
  var burning: Bool { age < Self.life }

  init(x: Double, y: Double, r: Double, turned: Bool) {
    (self.x, self.y, self.r) = turned ? (-x, PitchField.plain.length - y, r) : (x, y, r)
  }
  func place(turned: Bool) -> V3 { turned ? V3(-x, PitchField.plain.length - y, 0) : V3(x, y, 0) }
}

/// The blasts of a match: fed by the playback as the ground impacts are.
struct PowerBlasts {
  private(set) var list: [PowerBlast] = []
  private var next: ThrowResult.Blast?
  private var ids: Set<String> = []

  mutating func watch(_ rec: Recording) { watch(rec.result.blast, ids: rec.projectileIds) }
  mutating func watch(_ blast: ThrowResult.Blast?, ids: [String]) {
    next = blast
    self.ids = Set(ids)
  }
  /// The pieces as shown at `t` of the throw's clock.
  mutating func observe(_ items: [Piece], _ t: Double, turned: Bool) {
    guard let blast = next, t >= blast.t else { return }
    next = nil
    guard blast.r > 0, let baton = items.first(where: { ids.contains($0.id) }) else { return }
    list.append(PowerBlast(x: baton.x, y: baton.y, r: blast.r, turned: turned))
    if list.count > PowerBlast.most { list.removeFirst() }
  }
  /// True while the picture changes.
  mutating func tick(_ dt: Double) -> Bool {
    guard dt > 0, !list.isEmpty else { return false }
    let burning = list.contains(where: \.burning)
    for i in list.indices { list[i].age += dt }
    list.removeAll { $0.age >= PowerBlast.scorch }
    return burning
  }
  mutating func clear() { self = PowerBlasts() }
}

extension Painter {
  private func clamp(_ v: Double) -> Double { max(0, min(1, v)) }
  private func out(_ u: Double) -> Double { 1 - pow(1 - clamp(u), 3) }
  private func noise(_ i: Int) -> Double { woodHash(UInt32(truncatingIfNeeded: i)) }

  /// Under the pieces.
  func scorches(_ blasts: [PowerBlast], turned: Bool) {
    for b in blasts {
      let u = b.age / PowerBlast.scorch
      fill(ring(b.place(turned: turned), b.r * 0.92), PowerBlast.ash, alpha: 0.42 * (1 - u * u * u) * clamp(b.age * 8))
    }
  }

  /// Over the pieces.
  func fires(_ blasts: [PowerBlast], turned: Bool, reduced: Bool) {
    for b in blasts where b.burning { fire(b, at: b.place(turned: turned), reduced: reduced) }
  }

  func star(_ c: CGPoint, _ r: Double, points: Int, seed: Int, inner: Double = 0.62) -> CGPath {
    let p = CGMutablePath()
    for i in 0..<points * 2 {
      let t = Double(i) / Double(points * 2) * 2 * .pi - .pi / 2
      let l = (i % 2 == 1 ? inner : 0.85 + 0.3 * noise(seed + i)) * r
      let q = CGPoint(x: c.x + cos(t) * l, y: c.y + sin(t) * l * 0.88)
      if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
    }
    p.closeSubpath()
    return p
  }

  private func fire(_ b: PowerBlast, at: V3, reduced: Bool) {
    let v = projection.view(at + V3(0, 0, 0.12))
    guard v.z >= PitchProjection.near else { return }
    let p = projection.screen(v)
    let side = projection.screen(v + V3(b.r * 1.05, 0, 0))
    let R = max(hypot(side.x - p.x, side.y - p.y), 26)
    let u = b.age / PowerBlast.life, seed = Int((at.x * 91 + at.y * 37).rounded())
    if u < 0.4 {
      stroke(ring(at, b.r * max(0.05, reduced ? 1 : out(u / 0.25))), PowerBlast.paper, 3, alpha: 1 - u / 0.4)
    }
    for i in 0..<11 {
      let t = clamp((u - 0.12 - 0.02 * Double(i)) / 0.8)
      if t <= 0 || t >= 1 { continue }
      let a = Double(i) / 11 * 2 * .pi + noise(seed + i)
      let rise = reduced ? 0.5 : t
      let far = R * (0.35 + 0.6 * out(rise))
      let r = R * (0.2 + 0.2 * noise(seed + i * 3)) * sin(.pi * min(1, t * 0.72 + 0.28))
      let c = CGPoint(x: p.x + cos(a) * far, y: p.y + sin(a) * far * 0.45 - R * 0.9 * rise)
      let puff = CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), transform: nil)
      stroke(puff, ink, 1.8, alpha: clamp((1 - t) * 2.2))
      fill(puff, PowerBlast.smoke, alpha: clamp((1 - t) * 2.2))
    }
    if u < 0.42 {
      let w = clamp(u / 0.2) - 1
      let grown = reduced ? 1 : 1 + 2.7 * w * w * w + 1.7 * w * w
      let g = grown * (1 - clamp((u - 0.26) / 0.16))
      let c = CGPoint(x: p.x, y: p.y - R * 0.25)
      for (i, tone) in PowerBlast.fire.enumerated() {
        let flame = star(c, max(0, R * g * (1.12 - Double(i) * 0.27)), points: 11 - i, seed: seed + i * 40)
        if i == 0 { stroke(flame, ink, 6) }
        fill(flame, tone)
      }
    }
    if reduced || u > 0.75 { return }
    let t = u / 0.75, stones = CGMutablePath()
    for i in 0..<12 {
      let a = noise(seed + i * 9) * 2 * .pi, far = b.r * (0.5 + 2.2 * noise(seed + i * 5)) * out(t)
      let up = max(0, (2.4 + 1.6 * noise(seed + i)) * t * (1 - t))
      let v = projection.view(at + V3(cos(a) * far, sin(a) * far, up))
      guard v.z >= PitchProjection.near else { continue }
      let q = projection.screen(v), edge = projection.screen(v + V3(0.035, 0, 0))
      let r = max(1.6, edge.x - q.x)
      stones.move(to: CGPoint(x: q.x + r, y: q.y))
      stones.addLine(to: CGPoint(x: q.x, y: q.y + r))
      stones.addLine(to: CGPoint(x: q.x - r, y: q.y + r * 0.2))
      stones.addLine(to: CGPoint(x: q.x - r * 0.2, y: q.y - r))
      stones.closeSubpath()
    }
    stroke(stones, ink, 1.4)
    fill(stones, PowerBlast.stone)
  }
}

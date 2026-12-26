import CoreGraphics

/// A kubb a game mode asks a player to put down by hand, anywhere legal on a line: Baseball's
/// kubb left standing (`need.variant.place`; the web's src/game/placement.js). It is Kubb's
/// punishment kubb's screen, but for where the kubb may go and the ring round it.
struct ModePlace: Decodable, Equatable {
  struct Span: Decodable, Equatable { let x0, y0, x1, y1: Double }
  struct Spot: Decodable, Equatable { let x, y: Double }
  let side, kubb: String, left: Int, at: Spot
  /// The stretches of the line it may stand in, in the view's frame.
  let free: [Span]

  /// The nearest place on the line to x that is free. `from` is where the kubb is now, given
  /// for a step (the arrows, a stick): a step into a taken stretch goes on past it, where the
  /// nearest free place would be the one it came from.
  func onLine(_ x: Double, from: Double? = nil) -> Spot {
    let spans = free.map { (a: min($0.x0, $0.x1), b: max($0.x0, $0.x1), y: $0.y0) }.sorted { $0.a < $1.a }
    var best = at, off = Double.infinity
    for s in spans {
      let to = max(s.a, min(s.b, x))
      if abs(to - x) < off { (best, off) = (Spot(x: to, y: s.y), abs(to - x)) }
    }
    guard let from, x != from, off > 0 else { return best }
    let right = x > from
    guard right ? best.x <= from + 1e-9 : best.x >= from - 1e-9 else { return best }
    if right, let next = spans.first(where: { $0.a > from + 1e-9 }) { return Spot(x: next.a, y: next.y) }
    if !right, let next = spans.last(where: { $0.b < from - 1e-9 }) { return Spot(x: next.b, y: next.y) }
    return best
  }
}

/// The kubb in hand: from this high it is a few points wide and looks like the ones that
/// stand already, so a ring goes round it, with an arrow each way it can still go.
struct PlaceHandle: Decodable, Sendable {
  let x, y: Double, left, right: Bool, violet: Bool
  init(_ place: ModePlace, x: Double, y: Double) {
    (self.x, self.y) = (x, y)
    let ends = place.free.flatMap { [$0.x0, $0.x1] }
    left = ends.contains { $0 < x - 0.005 }
    right = ends.contains { $0 > x + 0.005 }
    violet = place.side == "B"
  }
}

extension Painter {
  func handle(_ h: PlaceHandle) {
    guard let foot = projection.project(V3(h.x, h.y, 0)) else { return }
    #if os(tvOS)
    let scale = 1.8
    #else
    let scale = 1.0
    #endif
    let ring = 21 * scale, arrow = 7 * scale
    let c = CGPoint(x: foot.x, y: foot.y - 4 * scale) // its middle, not its foot
    let team = h.violet ? SceneSkin.day.teamB : SceneSkin.day.teamA
    let paint = Int((team.r * 255).rounded()) << 16 | Int((team.g * 255).rounded()) << 8 | Int((team.b * 255).rounded())
    let circle = CGPath(ellipseIn: CGRect(x: c.x - ring, y: c.y - ring, width: ring * 2, height: ring * 2), transform: nil)
    stroke(circle, ink, 6 * scale)
    stroke(circle, paint, 3 * scale)
    for way in [h.left ? -1.0 : 0, h.right ? 1.0 : 0] where way != 0 {
      let tip = c.x + way * (ring + 6 * scale + arrow)
      let p = CGMutablePath()
      p.addLines(between: [
        CGPoint(x: tip, y: c.y), CGPoint(x: tip - way * arrow, y: c.y - arrow), CGPoint(x: tip - way * arrow, y: c.y + arrow),
      ])
      p.closeSubpath()
      stroke(p, ink, 4 * scale)
      fill(p, paint)
    }
  }
}

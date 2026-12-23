import CoreGraphics
import Foundation

/// Distinct worlds for the two mode pitches. All decoration is outside
/// the play surface and projected by the same camera as the engine pieces.
// The 4.1 modes name dark venues, with no separate palette entries yet.
// Use the tagged engine's neon and mars looks, including any served
// replacements. Swift arranges the decorations but owns no colour table.
enum ModePaint {
  static let colors: [String: Int] = {
    guard let raw = try? WoodEngine.shared.call("wood.palette", [:]),
      let root = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
    else { return [:] }
    var colors: [String: Int] = [:]
    func visit(_ object: [String: Any], prefix: String) {
      for (key, item) in object {
        if let next = item as? [String: Any] { visit(next, prefix: prefix + key + ".") }
        else if let n = item as? NSNumber { colors[prefix + key] = n.intValue }
      }
    }
    visit(root["scenes"] as? [String: Any] ?? [:], prefix: "")
    return colors
  }()
  private static func tone(_ route: String, fallback: Int) -> Int { colors[route] ?? fallback }
  static let dark = tone("neon.ground.floor", fallback: ink)
  static let shade = tone("neon.ground.sheen", fallback: dark)
  static let cyan = tone("neon.ground.glow", fallback: white)
  static let amber = tone("neon.team.A.lit", fallback: paper)
  static let violet = tone("neon.team.B.lit", fallback: white)
  static let red = tone("neon.scenery.arena.red", fallback: amber)
  static let green = tone("day.ground.pitch", fallback: cyan)
  static let line = tone("speedway.ground.line", fallback: tone("neon.ground.line", fallback: paper))
  static let flame = tone("snow.cone.cone", fallback: amber)
  static let stone = tone("mars.ground.speck", fallback: ink)
  static let stripes = tone("speedway.ground.stripe", fallback: shade)
  static let floor = tone("speedway.ground.pitch", fallback: tone("neon.ground.pitch", fallback: dark))
  static let ash = tone("forge.ground.pitch", fallback: tone("neon.team.B.dimDeep", fallback: stone))
  static let beam = tone("forge.ground.line", fallback: tone("mars.ground.line", fallback: paper))
}

extension Painter {
  func finishMode(_ scene: PitchScene) {
    pitchLines(scene, paint: scene.forge == nil ? ModePaint.line : ModePaint.beam)
    marks(scene, track: (white, 0.25))
    modeArc(scene)
    // Keep the wood legible even when looking directly down the arc.
    pieces(scene)
  }

  func modeArc(_ scene: PitchScene) {
    guard let arc = scene.arc else { return }
    ctx.saveGState()
    defer { ctx.restoreGState() }
    // The projected arc can cross the entire target even after stopping
    // short in world space. Keep the air dots outside the aiming ring.
    if scene.landingSpot == nil, let mark = scene.marker, mark.shown != false,
       let center = projection.project(mark.point),
       let edge = projection.project(mark.point + V3(mark.r ?? 0.25, 0, 0)) {
      let radius = max(14, abs(edge.x - center.x) * 1.2)
      ctx.addRect(projection.viewport)
      ctx.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
      ctx.clip(using: .evenOdd)
    }
    trajectory(arc, ground: false, spot: scene.landingSpot)
  }

  private func panel(_ x: Double, _ y: Double, _ z: Double, _ width: Double, _ height: Double, _ paint: Int) {
    let p = V3(x - width * 0.5, y, z)
    let dx = V3(width, 0, 0), dz = V3(0, 0, height)
    fill(poly([p, p + dx, p + dx + dz, p + dz]), paint)
  }

  /// Speedway. The lane's cyan or amber line runs right up to its timing
  /// gate, with three red lamps turning green together on GO.
  func speedway(lane: String, lights: Int) {
    ctx.setFillColor(color(ModePaint.dark))
    ctx.fill(projection.viewport)
    let cyan = ModePaint.cyan, amber = ModePaint.amber
    let field = PitchField.plain, half = PitchField.plain.halfWidth
    let own = lane == "B" ? amber : cyan
    for n in -2...2 {
      let x = Double(n) * (half * 2 + 1.5)
      let tone = n == 0 ? own : own == cyan ? amber : cyan
      fill(quad(x - half - 0.65, -field.length, x + half + 0.65, field.length + 6), ModePaint.shade)
      for i in -2...5 {
        let y = Double(i * 2)
        fill(quad(x - half, y, x + half, y + 2), i % 2 == 0 ? ModePaint.floor : ModePaint.stripes)
      }
      for sign in [-1.0, 1.0] {
        let edge = x + sign * (half + 0.22)
        fill(quad(edge - 0.08, -7, edge + 0.08, 11.9), tone, alpha: 0.28)
        fill(quad(edge - 0.025, -7, edge + 0.025, 11.9), tone)
        panel(edge, 12, 0, 0.075, 4, tone)
        panel(edge + 0.13 * sign, 12, 0, 0.06, 4, ModePaint.shade)
      }
      panel(x, 12.1, 0, 5.35, 4, ModePaint.dark)
      for j in 0..<8 { panel(x, 12.08, Double(j) * 0.45, 5.35, 0.012, ModePaint.shade) }
      panel(x, 12, 0, 5.36, 0.045, tone)
      panel(x, 12, 1.75, 5.36, 0.09, tone)
      panel(x, 11.82, 0.55, 2, 0.77, ModePaint.dark)
      for j in 0...2 {
        let dx = Double(j - 1) * 0.56
        let light = lights <= 0 ? ModePaint.green : j < lights ? ModePaint.red : ModePaint.shade
        panel(x + dx, 11.8, 0.68, 0.44, 0.47, ModePaint.shade)
        panel(x + dx, 11.79, 0.72, 0.36, 0.39, light)
      }
      let delta = half / 14
      for i in -14..<14 {
        let px = x + Double(i) * delta
        fill(quad(px, field.length + 0.52, px + delta, field.length + 0.70), i % 2 == 0 ? ModePaint.line : ModePaint.dark)
        fill(quad(px, field.length + 0.70, px + delta, field.length + 0.88), i % 2 == 0 ? ModePaint.dark : ModePaint.line)
      }
    }
  }

  /// Forge. Packed ash inside a ring of basalt, lava just beyond, with
  /// the opposing furnace lit to its real current power.
  func forge(_ score: PowerScore) {
    ctx.setFillColor(color(ModePaint.dark))
    ctx.fill(projection.viewport)
    let field = PitchField.plain
    let middle = V3(0, field.center, 0)
    for (radius, tone) in [(8.4, ModePaint.red), (8.1, ModePaint.flame), (7.6, ModePaint.amber),
                           (7.48, ModePaint.stone), (7.20, ModePaint.dark), (6.85, ModePaint.ash)] {
      fill(ring(middle, radius), tone)
    }
    for i in 0..<48 {
      let a = Double(i) * Double.pi / 24
      let x = 7.4 * cos(a), y = field.center + 7.4 * sin(a)
      if y < 0 { continue }
      let h = Double((i * 19 + 7) % 8) * 0.15 + 0.36
      let p = poly([V3(x - 0.58, y, 0), V3(x - 0.51, y, h), V3(x + 0.2, y, h + 0.3),
                    V3(x + 0.56, y, h * 0.73), V3(x + 0.6, y, 0)])
      fill(p, i % 2 == 1 ? ModePaint.ash : ModePaint.dark)
      stroke(p, ModePaint.stone, 1.6)
    }
    let opponent = score.frame == "B" ? "A" : "B"
    let fraction = Double(score.power[opponent] ?? 0) / Double(max(score.cap, 1))
    panel(0, 10.4, 0, 2.6, 1.65, ModePaint.dark)
    panel(0, 10.32, 0.1, 2.38, 1.48, ModePaint.stone)
    panel(0, 10.28, 0.18, 2.21, 1.22, ModePaint.dark)
    panel(0, 10.24, 0.18, 2.21, 0.12 + fraction, ModePaint.flame)
    for i in -4...4 { panel(Double(i) * 0.25, 10.17, 0.14, 0.046, 1.26, ModePaint.stone) }
    for sign in [-1.0, 1.0] {
      let stripe = opponent == "A" ? ModePaint.amber : ModePaint.violet
      let x = sign * 2.1
      panel(x, 10.2, 0, 0.08, 2.3, ModePaint.dark)
      fill(poly([V3(x - 0.35, 10.1, 2.24), V3(x + 0.35, 10.1, 2.24),
                 V3(x + 0.35, 10.1, 1.2), V3(x, 10.1, 0.9), V3(x - 0.35, 10.1, 1.2)]), stripe)
      panel(x, 10, 1.32, 0.1, 0.7, ModePaint.stone)
      let edge = sign * (field.halfWidth + 0.16)
      fill(quad(edge - 0.035, -0.2, edge + 0.035, field.length + 0.24), ModePaint.flame)
    }
  }
}

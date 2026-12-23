import CoreGraphics
import Foundation

/// Distinct worlds for the two mode pitches. All decoration is outside
/// the play surface and projected by the same camera as the engine pieces.
extension Painter {
  func finishMode(_ scene: PitchScene) {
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
    ctx.setFillColor(color(0x0b1225))
    ctx.fill(projection.viewport)
    let cyan = 0x50f5ed, amber = 0xffbe4a
    let own = lane == "B" ? amber : cyan
    for n in -2...2 {
      let x = Double(n) * 6.5
      let tone = n == 0 ? own : own == cyan ? amber : cyan
      fill(quad(x - 3.15, -8, x + 3.15, 14), 0x1d2b46)
      for i in -2...5 {
        let y = Double(i * 2)
        fill(quad(x - 2.5, y, x + 2.5, y + 2), i % 2 == 0 ? 0x263957 : 0x233551)
      }
      for sign in [-1.0, 1.0] {
        let edge = x + sign * 2.72
        fill(quad(edge - 0.08, -7, edge + 0.08, 11.9), tone, alpha: 0.28)
        fill(quad(edge - 0.025, -7, edge + 0.025, 11.9), tone)
        panel(edge, 12, 0, 0.075, 4, tone)
        panel(edge + 0.13 * sign, 12, 0, 0.06, 4, 0x596c8a)
      }
      panel(x, 12.1, 0, 5.35, 4, 0x111c37)
      for j in 0..<8 { panel(x, 12.08, Double(j) * 0.45, 5.35, 0.012, 0x283654) }
      panel(x, 12, 0, 5.36, 0.045, tone)
      panel(x, 12, 1.75, 5.36, 0.09, tone)
      panel(x, 11.82, 0.55, 2, 0.77, 0x060e1c)
      for j in 0...2 {
        let dx = Double(j - 1) * 0.56
        let light = lights <= 0 ? 0x4bfa9d : j < lights ? 0xff5447 : 0x394665
        panel(x + dx, 11.8, 0.68, 0.44, 0.47, 0x26334d)
        panel(x + dx, 11.79, 0.72, 0.36, 0.39, light)
      }
      for i in -14..<14 {
        let px = x + Double(i) * 0.18
        fill(quad(px, 8.52, px + 0.18, 8.70), i % 2 == 0 ? 0xb8ccdc : 0x121b30)
        fill(quad(px, 8.70, px + 0.18, 8.88), i % 2 == 0 ? 0x121b30 : 0xb8ccdc)
      }
    }
  }

  /// Forge. Packed ash inside a ring of basalt, lava just beyond, with
  /// the opposing furnace lit to its real current power.
  func forge(_ score: PowerScore) {
    ctx.setFillColor(color(0x21172b))
    ctx.fill(projection.viewport)
    let middle = V3(0, 4, 0)
    for (radius, tone) in [(8.4, 0x872831), (8.1, 0xff5727), (7.6, 0xffb32d),
                           (7.48, 0x542432), (7.20, 0x392c38), (6.85, 0x463946)] {
      fill(ring(middle, radius), tone)
    }
    for i in 0..<48 {
      let a = Double(i) * Double.pi / 24
      let x = 7.4 * cos(a), y = 4 + 7.4 * sin(a)
      if y < 0 { continue }
      let h = Double((i * 19 + 7) % 8) * 0.15 + 0.36
      let p = poly([V3(x - 0.58, y, 0), V3(x - 0.51, y, h), V3(x + 0.2, y, h + 0.3),
                    V3(x + 0.56, y, h * 0.73), V3(x + 0.6, y, 0)])
      fill(p, i % 2 == 1 ? 0x312333 : 0x201e2b)
      stroke(p, 0x9e473d, 1.6)
    }
    let opponent = score.frame == "B" ? "A" : "B"
    let fraction = Double(score.power[opponent] ?? 0) / Double(max(score.cap, 1))
    panel(0, 10.4, 0, 2.6, 1.65, 0x251d29)
    panel(0, 10.32, 0.1, 2.38, 1.48, 0x612733)
    panel(0, 10.28, 0.18, 2.21, 1.22, 0x140f21)
    panel(0, 10.24, 0.18, 2.21, 0.12 + fraction, 0xff6f21)
    for i in -4...4 { panel(Double(i) * 0.25, 10.17, 0.14, 0.046, 1.26, 0x523040) }
    for sign in [-1.0, 1.0] {
      let stripe = opponent == "A" ? 0xffba25 : 0xcc6fff
      let x = sign * 2.1
      panel(x, 10.2, 0, 0.08, 2.3, 0x181421)
      fill(poly([V3(x - 0.35, 10.1, 2.24), V3(x + 0.35, 10.1, 2.24),
                 V3(x + 0.35, 10.1, 1.2), V3(x, 10.1, 0.9), V3(x - 0.35, 10.1, 1.2)]), stripe)
      panel(x, 10, 1.32, 0.1, 0.7, 0x3d2531)
      let edge = sign * 2.66
      fill(quad(edge - 0.035, -0.2, edge + 0.035, 8.24), 0xe8753c)
    }
  }
}

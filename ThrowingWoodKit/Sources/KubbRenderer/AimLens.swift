import CoreGraphics
import Foundation
import simd

/// Ground-space magnifier. Both the drag and the inset use the axes at the
/// start of the gesture, even while the main camera tracks the marker.
public struct AimLens {
  let right: V2
  var centre: CGPoint?
  var radius = 75.0
  var forward: V2 { V2(-right.y, right.x) }

  public init(camera: Camera) {
    let r = V2(camera.rx, camera.ry)
    right = simd_length(r) > 0.2 ? simd_normalize(r) : V2(1, 0)
  }

  static func scale(distance: Double, speed: Double) -> Double {
    let t = max(0, min(1, max((speed - 80) / 260, (distance - 0.10) / 0.15)))
    return 0.002 + 0.008 * t * t * (3 - 2 * t)
  }

  public mutating func place(size: CGSize, marker: CGPoint, finger: CGPoint, pitch: CGRect? = nil) {
    let area = pitch ?? CGRect(origin: .zero, size: size)
    let r = min(75, area.width / 5, size.height / 5)
    if let c = centre, r == radius, area.insetBy(dx: r, dy: r).contains(c),
      hypot(c.x - finger.x, c.y - finger.y) >= r + 30,
      hypot(c.x - marker.x, c.y - marker.y) >= r + 34
    {
      return
    }
    radius = r
    let left = area.minX + r + 14
    let right = area.maxX - r - 14
    let top = min(size.height / 2, r + min(230, size.height * 0.30))
    let bottom = max(top, min(size.height - 134, area.maxY - 12) - r)
    let x = min(right, max(left, marker.x))
    let y = min(bottom, max(top, marker.y))
    let choices = [
      (x, y - r - 76), (x, y + r + 76), (left, y), (right, y), (left, top), (right, top),
      (left, bottom), (right, bottom),
    ]
    var high = -Double.infinity
    for (cx, cy) in choices {
      let q = min(bottom, max(top, cy))
      let hand = hypot(cx - finger.x, q - finger.y)
      let group = hypot(cx - marker.x, q - marker.y)
      let score = min(hand - r - 52, group - r - 66, 0) * 10 - group
      if score > high {
        high = score
        centre = CGPoint(x: cx, y: q)
      }
    }
  }

  public func draw(in ctx: CGContext, scene: PitchScene, camera: Camera, alpha: Double) {
    guard let c = centre, let m = scene.marker, m.shown != false, alpha > 0 else { return }
    let r = radius
    let scale = 2 * r / 0.35
    func point(_ p: V3) -> CGPoint {
      let d = V2(p.x - m.x, p.y - m.y)
      return CGPoint(x: scale * simd_dot(d, right), y: -scale * simd_dot(d, forward))
    }
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.translateBy(x: c.x, y: c.y)
    ctx.setAlpha(alpha)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    func ring(_ radius: Double, _ rgb: Int, _ width: Double) {
      ctx.setLineWidth(width)
      ctx.setStrokeColor(color(rgb))
      ctx.strokeEllipse(in: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius))
    }
    ring(r, 0x1b2926, 7)
    ring(r, 0xfff4d2, 3)
    ctx.addEllipse(in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
    ctx.clip()
    let gradient = CGGradient(
      colorsSpace: nil, colors: [color(0x498364), color(0x204f42)] as CFArray, locations: nil)!
    ctx.drawRadialGradient(
      gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: r, options: [])
    func line(_ x: Double, _ y: Double, _ u: Double, _ v: Double, _ paint: CGColor, _ width: Double)
    {
      ctx.move(to: CGPoint(x: x, y: y))
      ctx.addLine(to: CGPoint(x: u, y: v))
      ctx.setStrokeColor(paint)
      ctx.setLineWidth(width)
      ctx.strokePath()
    }
    for i in -3...3 {
      let q = Double(i) * scale * 0.05
      line(q, -r, q, r, color(white, 0.11), 1)
      line(-r, q, r, q, color(white, 0.11), 1)
    }
    let all = scene.items.contains { $0.kind == "stake" } ? scene.items : scene.items + pitchStakes
    ctx.setLineJoin(.round)
    for p in all where hypot(p.x - m.x, p.y - m.y) <= 0.36 {
      let extents = p.kind == "stake" ? V3(0.0095, 0.0095, 0.075) : nil
      let wood = Solid(p, camera, halfSize: extents)
      ctx.addPath(path(hull(wood.corners.map(point))))
      let fallen = p.kind == "baton" || wood.axes[2].z < 0.9
      let fill =
        p.kind == "stake" ? 0xef6246 : p.kind == "king" ? 0xffb344 : fallen ? 0xc09264 : 0xffe0a0
      ctx.setFillColor(color(fill))
      ctx.setStrokeColor(color(0x222720))
      ctx.setLineWidth(1.8)
      ctx.drawPath(using: .fillStroke)
      if p.kind == "king" {
        let h = point(p.center)
        let a = color(0x382315)
        line(h.x - 4, h.y - 6, h.x - 4, h.y + 6, a, 2)
        line(h.x - 4, h.y + 1, h.x + 4, h.y - 6, a, 2)
        line(h.x - 1, h.y - 1, h.x + 5, h.y + 6, a, 2)
      }
    }
    if let thrower = scene.thrower {
      let p = point(thrower.point)
      let d = hypot(p.x, p.y)
      if d > 7 {
        ctx.setLineDash(phase: 0, lengths: [4, 4])
        line(7 * p.x / d, 7 * p.y / d, p.x, p.y, color(0xfff7be), 2)
        ctx.setLineDash(phase: 0, lengths: [])
      }
    }
    for (rgb, width) in [(0x142925, 4.0), (0xfffdf1, 2.0)] {
      for s in [-1.0, 1.0] {
        line(5 * s, 0, 15 * s, 0, color(rgb), width)
        line(0, 5 * s, 0, 15 * s, color(rgb), width)
      }
      ring(5, rgb, width)
    }
    ctx.endTransparencyLayer()
  }
}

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

  /// A steep perspective from the player's side. Keep the ground point
  /// under the crosshair. Match the web's lensCamera in aim-lens.js.
  func projection(at m: GroundMark) -> PitchProjection {
    let pitch = 65 * Double.pi / 180
    let distance = 2.0
    let back = distance * cos(pitch)
    let camera = FreeCam.lookAt(
      px: m.x - back * forward.x, py: m.y - back * forward.y, pz: distance * sin(pitch),
      tx: m.x, ty: m.y, tz: 0, f: 2 * radius * distance / 0.45, cx: 0, cy: 0)
    // At the reference size the projection is 1:1 in the centred lens context.
    var view = PitchProjection(size: CGSize(width: 400, height: 240), camera: camera)
    view.viewport = CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius)
    return view
  }

  // Same ground projection and clearances as blockerPoint in aim-lens.js.
  func blockerPoint(_ marker: GroundMark, view: PitchProjection) -> CGPoint? {
    guard let b = marker.blocker, let p = view.project(V3(b.x, b.y, 0)) else { return nil }
    let d = hypot(p.x, p.y)
    if d < 0.001 { return CGPoint(x: 0, y: 27) }
    let scale = min(radius - 14, max(27, d)) / d
    return CGPoint(x: p.x * scale, y: p.y * scale)
  }

  public func draw(in ctx: CGContext, scene: PitchScene, alpha: Double) {
    guard let c = centre, let m = scene.marker, m.shown != false, alpha > 0 else { return }
    let r = radius
    let view = projection(at: m)
    func point(_ x: Double, _ y: Double) -> CGPoint {
      let pos = V2(m.x, m.y) + x * right + y * forward
      return view.screen(view.view(V3(pos.x, pos.y, 0)))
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
    func grid(_ a: CGPoint, _ b: CGPoint) {
      line(a.x, a.y, b.x, b.y, color(white, 0.11), 1)
    }
    for i in -5...5 {
      let q = Double(i) * 0.05
      grid(point(q, -0.3), point(q, 0.3))
      grid(point(-0.3, q), point(0.3, q))
    }
    // Short shadows keep narrow gaps readable at this scale.
    var paint = PiecePaint.of("day")
    paint.shadowX = 0.18
    paint.shadowY = -0.1
    paint.shadowFill = 0x214738
    Painter(ctx: ctx, projection: view).pieces(scene, paint: paint, near: m)
    if let thrower = scene.thrower {
      // The thrower can be behind the lens. Project the ground direction.
      let delta = V2(thrower.x - m.x, thrower.y - m.y)
      let x = simd_dot(delta, right)
      let y = simd_dot(delta, forward) * view.c.fz
      let d = hypot(x, y)
      if d > 0 {
        ctx.setLineDash(phase: 0, lengths: [4, 4])
        line(7 * x / d, 7 * y / d, r * x / d, r * y / d, color(0xfff7be), 2)
        ctx.setLineDash(phase: 0, lengths: [])
      }
    }
    if let warning = blockerPoint(m, view: view) {
      ctx.saveGState()
      ctx.translateBy(x: warning.x, y: warning.y)
      ctx.setFillColor(color(0xffbd42))
      ctx.fillEllipse(in: CGRect(x: -10, y: -10, width: 20, height: 20))
      ring(10, 0x20211c, 2)
      line(0, -6, 0, 1, color(0x20211c), 3)
      ctx.setFillColor(color(0x20211c))
      ctx.fillEllipse(in: CGRect(x: -1.7, y: 3.3, width: 3.4, height: 3.4))
      ctx.restoreGState()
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

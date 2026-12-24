import CoreGraphics
import Foundation

/// The whole pitch in the thrower's view (the web's game/pitch-view.js `pitchCamera`): a
/// level camera behind the middle of the thrower's baseline, its lens and principal point
/// fitted so the whole pitch, the far kubbs' tops and a band of land and sky beyond fall
/// inside the screen. Drawing only: the engine is never told, and a touch is un-projected
/// through the same camera as the picture. Power aims a move through it (PowerAim.swift).
enum WholePitch {
  /// The web's `tune`.
  static let backMin = 2.0, backMax = 10.0, backStep = 0.25
  static let low = 1.7, high = 10.0, step = 0.1
  /// The least share of the box's height the pitch takes, near line to far.
  static let depth = 0.6
  static let kubbTop = 0.3, pad = 0.3, sky = 0.12
  /// pt kept clear: over the pitch (the score and its plates), under the near line, at each side.
  static let top = 96.0, bottom = 24.0, side = 12.0
  static let fMax = 2400.0
  static let kind = "pitch"

  /// The part of the 400 x 240 frame the pitch is fitted in.
  struct Box: Equatable { var left, right, top, skyTop, bottom: Double }

  private static var keep: [V3] {
    let field = PitchField.plain
    let w = field.halfWidth + pad, y0 = -pad, y1 = field.length + pad
    return [V3(-w, y0, 0), V3(w, y0, 0), V3(-w, y1, 0), V3(w, y1, 0), V3(-w, y1, kubbTop), V3(w, y1, kubbTop)]
  }

  /// A level camera at eyes (0, ey, ez) fitted to the box: the pitch between `top` and
  /// `bottom`, the horizon and its sky under `skyTop`.
  private static func fit(_ ey: Double, _ ez: Double, _ points: [V3], _ box: Box) -> (f: Double, cx: Double, cy: Double) {
    var umin = Double.infinity, umax = -Double.infinity, vmin = Double.infinity, vmax = -Double.infinity
    for p in points {
      let d = p.y - ey
      if d < 0.05 { continue }
      let u = p.x / d, v = (p.z - ez) / d
      umin = min(umin, u); umax = max(umax, u); vmin = min(vmin, v); vmax = max(vmax, v)
    }
    // the horizon is v = 0 on a level camera; the sky a share above it
    let vs = -vmin * sky
    let f = min(
      fMax, max(1, box.right - box.left) / max(1e-6, umax - umin),
      max(1, box.bottom - box.top) / max(1e-6, vmax - vmin),
      max(1, box.bottom - box.skyTop) / max(1e-6, vs - vmin))
    let lo = max(box.top + f * vmax, box.skyTop + f * vs), hi = box.bottom + f * vmin
    // the room left over goes half above and half below
    return (f, (box.left + box.right) / 2 - f * (umin + umax) / 2, (lo + hi) / 2)
  }

  /// The camera for `box`: eyes between `backMin` and `backMax` m behind the baseline and
  /// `low` and `high` m up, whichever shows the far kubbs largest while the pitch keeps
  /// `depth` of the box's height.
  static func camera(_ box: Box) -> Camera {
    let points = keep
    let need = depth * (box.bottom - box.top)
    var best: (f: Double, cx: Double, cy: Double, ey: Double, ez: Double, size: Double)?
    var back = backMin
    while back <= backMax + 1e-9 {
      let ey = -back
      var ez = low
      while ez <= high + 1e-9 {
        let r = fit(ey, ez, points, box)
        let deep = r.f * ez * (1 / (points[0].y - ey) - 1 / (points[2].y - ey))
        let size = r.f / (points[2].y - ey)
        if deep >= need, best == nil || size > best!.size * 1.0001 { best = (r.f, r.cx, r.cy, ey, ez, size) }
        ez += step
      }
      back += backStep
    }
    let b = best ?? { let r = fit(-backMin, high, points, box); return (r.f, r.cx, r.cy, -backMin, high, 0) }()
    var c = FreeCam.lookAt(px: 0, py: b.ey, pz: b.ez, tx: 0, ty: b.ey + 10, tz: b.ez, f: b.f, cx: b.cx, cy: b.cy)
    c.kind = kind
    return c
  }

  /// The camera for a screen of `size` as `scene` fits a frame in it (beside the rail on a
  /// wide one), clear of `safe`.
  static func camera(size: CGSize, safe: ScreenInsets, scene: PitchScene) -> Camera? {
    guard size.width > 0, size.height > 0 else { return nil }
    var probe = FreeCam.lookAt(px: 0, py: -4, pz: 2, tx: 0, ty: 6, tz: 2, f: 100, cx: 200, cy: 120)
    probe.kind = kind
    let p = scene.projection(size, probe)
    guard p.k > 0 else { return nil }
    let k = p.k, w = Double(size.width), h = Double(size.height)
    return camera(Box(
      left: (-p.origin.x + side + Double(safe.left)) / k,
      right: (w - p.origin.x - side - Double(safe.right)) / k,
      top: (-p.origin.y + min(top, h * 0.3) + Double(safe.top)) / k,
      skyTop: -p.origin.y / k,
      bottom: (h - p.origin.y - bottom - Double(safe.bottom)) / k))
  }
}

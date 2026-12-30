import CoreGraphics
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// The whole pitch in the thrower's view (the web's game/pitch-view.js `pitchCamera`): a
/// level camera behind the middle of the thrower's baseline, its lens and principal point
/// fitted so the whole pitch, the far kubbs' tops and a band of land and sky beyond fall
/// inside the screen. Drawing only: the engine is never told, and a touch is un-projected
/// through the same camera as the picture. A Mac and an iPad show the thrower's own aim and
/// throw through it (`PitchSession.wholePitch`); on every screen Power aims a move through it
/// (PowerAim.swift).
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
  /// pt: the smallest grass tuft drawn through it (the web's `tuftMin`; 1.2 through the
  /// engine's cameras). The land to the horizon holds thousands more, a point or two tall.
  static let tuftMin = 3.0
  /// pt: a screen whose short side is under this keeps the engine's close camera, as a phone
  /// does on the web.
  static let phoneUnder = 500.0
  /// s the swing out to ARC's and TILT's side view takes, and back (the web's `planSwing`).
  static let swing = 0.4

  /// The player's own choice with V (the web's `game.pitchView`): nil for the screen's own,
  /// kept until the app is opened again.
  @MainActor static var chosen: Bool?

  /// Whether the thrower's own aim and throw show the whole pitch in a view of `size`: on a
  /// Mac and an iPad, upright and in a narrow window too, since the web reads the screen and
  /// not the window. An Apple TV keeps the engine's camera.
  @MainActor static func shows(on size: CGSize) -> Bool {
    #if os(tvOS)
    return false
    #else
    #if DEBUG
    if BoardBench.phone { return false } // the benchmark's phone window: a phone's close camera
    #endif
    if let chosen { return chosen }
    #if targetEnvironment(macCatalyst)
    return true
    #else
    #if os(iOS)
    if UIDevice.current.userInterfaceIdiom == .pad { return true }
    #endif
    return min(size.width, size.height) >= phoneUnder
    #endif
    #endif
  }

  /// The camera `s` (0 to 1, before its ease) of the way from the whole pitch to the engine's
  /// side view (the web's `blendCams`): the lens by ratio, the rest straight.
  static func blend(_ a: Camera, _ b: Camera, _ s: Double) -> Camera {
    let s = max(0, min(1, s)), e = s * s * (3 - 2 * s)
    func m(_ p: Double, _ q: Double) -> Double { p + (q - p) * e }
    func at(_ c: Camera) -> V3 { V3(c.lx ?? c.px + c.fx, c.ly ?? c.py + c.fy, c.lz ?? c.pz + c.fz) }
    let p = at(a), q = at(b)
    var c = FreeCam.lookAt(
      px: m(a.px, b.px), py: m(a.py, b.py), pz: m(a.pz, b.pz), tx: m(p.x, q.x), ty: m(p.y, q.y), tz: m(p.z, q.z),
      f: a.f * pow(b.f / a.f, e), cx: m(a.cx, b.cx), cy: m(a.cy, b.cy))
    c.kind = kind
    return c
  }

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

  /// The camera for a race's tile on a large screen (RaceWall): the half thrown at, from the
  /// player's end, in the middle, with `head` pt at its top for the player's name.
  static func tile(size: CGSize, head: CGFloat, scene: PitchScene) -> Camera? {
    guard size.width > 0, size.height > 0 else { return nil }
    var probe = FreeCam.lookAt(px: 0, py: -4, pz: 2, tx: 0, ty: 6, tz: 2, f: 100, cx: 200, cy: 120)
    probe.kind = kind
    let p = scene.projection(size, probe)
    guard p.k > 0 else { return nil }
    let field = PitchField.plain
    // a high camera well back: the far baseline fills the width, and the wood in the field
    // before it keeps its size
    let back = 8.0, far = field.length + back, near = 2.5 + back, fall = 1 / near - 1 / far
    let w = Double(size.width), room = max(1, Double(size.height - head)), deep = room * 0.7
    let f = min(w * 0.42 * far / (field.halfWidth + 0.1), deep / (3 * fall))
    let z = min(12, max(3, deep / (f * fall)))
    let line = Double(head) + room * 0.2 // where the far baseline is drawn
    var c = FreeCam.lookAt(px: 0, py: -back, pz: z, tx: 0, ty: 10 - back, tz: z, f: f / p.k,
                           cx: (w / 2 - p.origin.x) / p.k, cy: (line - f * z / far - p.origin.y) / p.k)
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
    // beside the rail, whose width has its side's safe area in it (the web's roomW)
    let room = scene.railRoom ?? 0...w
    let x0 = room.lowerBound > 0 ? room.lowerBound : Double(safe.left)
    let x1 = room.upperBound < w ? room.upperBound : w - Double(safe.right)
    return camera(Box(
      left: (x0 + side - p.origin.x) / k,
      right: (x1 - side - p.origin.x) / k,
      top: (-p.origin.y + min(top, h * 0.3) + Double(safe.top)) / k,
      skyTop: -p.origin.y / k,
      bottom: (h - p.origin.y - bottom - Double(safe.bottom)) / k))
  }
}

extension PitchScene {
  /// One lane's picture in its tile (RaceWall): the hall and `items`, without what belongs to
  /// the player's own view. Its rail's room goes too: it would push the lane aside.
  func lane(_ items: [Piece]) -> PitchScene {
    var pitch = self
    pitch.items = items
    (pitch.sidePitches, pitch.speedField, pitch.speedBoard) = (nil, nil, nil)
    (pitch.arc, pitch.marker, pitch.thrower, pitch.railRoom) = (nil, nil, nil, nil)
    return pitch
  }
}

extension PitchSession {
  /// The board's view as laid out, `rail` where the page has the web's rail beside the pitch
  /// but does not set `railRoom` itself. On a Mac and an iPad the thrower's own aim and throw
  /// are then drawn, and touched, through the whole pitch's camera.
  public func wholePitch(size: CGSize, safe: ScreenInsets, rail: Bool = false) {
    let shows = WholePitch.shows(on: size)
    if rail {
      let room = shows && WideLayout.isWide(size) ? MatchLook.fitRoom(size: size, safe: safe, side: .right) : nil
      if railRoom != room { railRoom = room }
    }
    guard size != wholeScreen?.size || safe != wholeScreen?.safe else { return }
    wholeScreen = (size, safe)
    fitWhole()
  }

  /// V on your own turn (the web's `setPitchView`): the whole pitch, or the engine's camera
  /// behind the thrower.
  public func flipWhole() {
    guard let wholeScreen else { return }
    WholePitch.chosen = !WholePitch.shows(on: wholeScreen.size)
    fitWhole()
  }

  /// The camera for the screen and the room beside the rail; both change with a window.
  func fitWhole() {
    let was = fittedWhole != nil
    // the canvas alone decides it, whatever stands on the pitch or is watched now
    var plain = PitchScene(surface: scene.surface, set: scene.set, items: [])
    plain.railRoom = railRoom
    fittedWhole = wholeScreen.flatMap { s in
      WholePitch.shows(on: s.size) ? WholePitch.camera(size: s.size, safe: s.safe, scene: plain) : nil
    }
    if was || fittedWhole != nil { revision += 1 }
  }

  /// The whole pitch in place of `camera`, where that is the thrower's own (the aim, the
  /// flight and the impact carry no kind); never a raise's or a punishment kubb's close look,
  /// the other side's throw from this end, or the watcher's wide view.
  var standingIn: Camera? {
    guard let whole = fittedWhole ?? whole, camera.kind == nil, !scene.wide, scene.stillZoom == nil,
      need?.kind != "raise", need?.kind != "punish"
    else { return nil }
    return sideSwing > 0 ? WholePitch.blend(whole, camera, sideSwing) : whole
  }

  /// The swing has further to go.
  var swinging: Bool { fittedWhole != nil && sideSwing != (showsSide ? 1 : 0) }

  /// A tick of the swing toward ARC's and TILT's side view: true while it moves.
  func swingSide(_ dt: Double) -> Bool {
    guard fittedWhole != nil else { sideSwing = 0; return false }
    let was = sideSwing, step = dt / WholePitch.swing
    sideSwing = showsSide ? min(1, was + step) : max(0, was - step)
    return sideSwing != was
  }
}

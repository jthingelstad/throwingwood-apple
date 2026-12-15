import CoreGraphics
import Foundation

/// The match screens of the new look on a screen held upright (the web's 3.1 look, web
/// #473 and #484: layout.js `layoutFor` with `barParts`, the MReady and WPower boards).
///
/// - The score strip across the top, `railTop` under the safe top: your face and kubbs
///   standing as pips, "vs", the other side's, then MENU round beside it, and the status
///   pill under them. The app measures its foot (`headerBottom`).
/// - The minimap under the strip's right end (`WideLayout.uprightMinimap`).
/// - The throw tray at the foot: a dark band `barH` over the safe bottom, with ARC and TILT
///   (or SPIN) as two small plates at its left, the hint (the THROW button) beside them and
///   the emote button at its right; all mirrored when the bar is at the left, so the plates
///   keep away from the thumb that throws.
/// - The steps (1 THROW, 2 POWER, 3 RELEASE) under the strip at the left.
/// - The throw's bar at its home at the meter's edge, over the tray.
///
/// Pure: the app places its views on these frames and the tests hold them to the web's.
public enum MatchLook {
  /// The web's layout.js tune for these parts, its CSS px as points.
  public struct Tune: Sendable {
    public var barH: CGFloat = 80
    /// The tray's padding at its foot: the parts are centred in what is left.
    public var barFoot: CGFloat = 8
    public var plateW: CGFloat = 58
    public var plateH: CGFloat = 48
    public var plateGap: CGFloat = 8
    /// In from the safe edge: the strip, the plates, the emote button, the steps.
    public var plateEdge: CGFloat = 12
    public var emote: CGFloat = 56
    public var hintH: CGFloat = 44
    public var stepsH: CGFloat = 30
    public var stepsGap: CGFloat = 6
    public var stepsW: CGFloat = 150
    public var mapGap: CGFloat = 8
    public var railTop: CGFloat = 10
    /// The strip and its pill before the app has measured them (the web's railBox, 112
    /// with its 10 off the top).
    public var stripBox: CGFloat = 102
    /// An open ARC plate's least width, and TILT's and STAND's (the web's openArcW,
    /// openSideW.phone).
    public var openArcW: CGFloat = 86
    public var openSideW: CGFloat = 200
    /// The bar's box (linearBox): of the width, between its least and most; of the
    /// height, never under `dialHMin` where there is the room, at most `dialHMax`;
    /// `margin` its distance from the edge (half of it), from the minimap (0.7 of it) and
    /// from the tray (half).
    public var dialW: CGFloat = 0.2
    public var dialWMin: CGFloat = 64
    public var dialWMax: CGFloat = 96
    public var dialH: CGFloat = 0.47
    public var dialHMin: CGFloat = 390
    public var dialHMax: CGFloat = 450
    public var margin: CGFloat = 14
    public init() {}
  }
  public static let tune = Tune()

  /// The strip's foot (the pill's) before it is measured.
  public static func headerFoot(safe: ScreenInsets, tune t: Tune = tune) -> CGFloat {
    safe.top + t.railTop + t.stripBox
  }

  /// The dark band at the foot (the web's L.bar), down through the safe bottom.
  public static func bar(size: CGSize, safe: ScreenInsets, tune t: Tune = tune) -> CGRect {
    CGRect(x: 0, y: size.height - safe.bottom - t.barH, width: size.width, height: t.barH + safe.bottom)
  }

  /// The upright screen's parts.
  public struct Tall: Equatable, Sendable {
    /// The dark band.
    public var bar: CGRect
    /// ARC and TILT in their row (`TrayFrames.row`), open ones grown up to under the strip.
    public var plates: TrayFrames
    public var emote: CGRect
    /// The hint, which is the THROW button while this player's throw waits or runs.
    public var hint: CGRect
    /// The steps' column (three chips).
    public var steps: CGRect
    /// The bar at its home (the linear meter's box).
    public var dial: CGRect
    /// The minimap under the strip's right end.
    public var minimap: CGRect
    /// The plates at the right and the emote at the left (the bar at the left).
    public var mirror: Bool
  }

  /// The parts of an upright screen: `side` the meter's (Settings, Meter side),
  /// `headerBottom` the strip's foot as measured (nil: `headerFoot`), `cornerFoot` the
  /// foot of a row of plates under the strip at the left (practice's), the steps under it.
  public static func tall(
    size: CGSize, safe: ScreenInsets, side: MeterSide, headerBottom: CGFloat? = nil, cornerFoot: CGFloat? = nil,
    tune t: Tune = tune
  ) -> Tall {
    let head = headerBottom ?? headerFoot(safe: safe, tune: t)
    let band = bar(size: size, safe: safe, tune: t)
    let inner = t.barH - t.barFoot
    let mirror = side == .left
    let rowW = 2 * t.plateW + t.plateGap
    let x0 = mirror ? size.width - safe.right - t.plateEdge - rowW : safe.left + t.plateEdge
    let py = band.minY + (inner - t.plateH) / 2
    let ceiling = head + t.mapGap
    let keepLo = safe.left + t.plateEdge, keepHi = size.width - safe.right - t.plateEdge
    let plates = TrayFrames(
      column: CGRect(x: x0, y: py, width: rowW, height: t.plateH), edge: mirror ? .right : .left,
      ceiling: ceiling, wide: false, sideWidth: min(t.openSideW, max(t.plateW, keepHi - keepLo)),
      plate: CGSize(width: t.plateW, height: t.plateH), row: true, keep: keepLo...max(keepLo, keepHi))
    let emote = CGRect(
      x: mirror ? safe.left + t.plateEdge : size.width - safe.right - t.plateEdge - t.emote,
      y: band.minY + (inner - t.emote) / 2, width: t.emote, height: t.emote)
    let hx = mirror ? emote.maxX + t.plateGap : x0 + rowW + t.plateGap
    let hEnd = mirror ? x0 - t.plateGap : emote.minX - t.plateGap
    let hint = CGRect(x: hx, y: py + (t.plateH - t.hintH) / 2, width: max(0, hEnd - hx), height: t.hintH)
    let map = WideLayout.uprightMinimap(size: size, safe: safe, headerBottom: head)
    let steps = CGRect(
      x: safe.left + t.plateEdge, y: cornerFoot.map { $0 + t.mapGap } ?? ceiling,
      width: max(0, min(t.stepsW, map.minX - t.mapGap - safe.left - t.plateEdge)),
      height: 3 * t.stepsH + 2 * t.stepsGap)
    return Tall(
      bar: band, plates: plates, emote: emote, hint: hint, steps: steps,
      dial: dial(size: size, safe: safe, side: side, headerBottom: head, tune: t), minimap: map, mirror: mirror)
  }

  /// The bar's home upright (the web's linearBox): the linear meter's box at the meter's
  /// edge, its foot over the tray, its top under the minimap; at the right edge its body's
  /// outer edge lines up with the minimap's.
  public static func dial(
    size: CGSize, safe: ScreenInsets, side: MeterSide, headerBottom: CGFloat? = nil, tune t: Tune = tune
  ) -> CGRect {
    let head = headerBottom ?? headerFoot(safe: safe, tune: t)
    let map = WideLayout.uprightMinimap(size: size, safe: safe, headerBottom: head)
    let w = max(t.dialWMin, min(t.dialWMax, size.width * t.dialW))
    let top = map.maxY + t.margin * 0.7
    let bottom = bar(size: size, safe: safe, tune: t).minY - t.margin * 0.5
    let h = max(0, min(bottom - top, max(size.height * t.dialH, t.dialHMin), t.dialHMax))
    var box = CGRect(
      x: side == .left ? safe.left + t.margin * 0.5 : size.width - safe.right - t.margin * 0.5 - w,
      y: bottom - h, width: w, height: h)
    if side != .left {
      let body = LinearMeter(box: box, side: .right)
      box.origin.x += map.maxX - (body.right + body.shadow)
    }
    return box
  }
}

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
    // The wide screen's rail (railParts, headerBox, skipPlace, verdictBox, cornerRow).
    /// The rail's width inside the safe edge: a phone, a wide screen (an iPad).
    public var railWPhone: CGFloat = 236
    public var railWWide: CGFloat = 280
    public var railPadPhone: CGFloat = 12
    public var railPadWide: CGFloat = 18
    /// A closed plate's height in the rail of a wide screen (52; a phone's is `plateH`).
    public var plateHWide: CGFloat = 52
    /// The steps show in the rail only on a screen this tall inside its safe area.
    public var stepsFrom: CGFloat = 480
    /// The strip's widest and least on a wide screen.
    public var stripW: CGFloat = 372
    public var stripLeast: CGFloat = 218
    public var headerGap: CGFloat = 8
    public var skipW: CGFloat = 80
    public var skipRowW: CGFloat = 140 // the bot's speed and skip, the wider of the two rows there
    /// The strip's row holds the verdict and SKIP side by side only where the verdict keeps this.
    public var verdictBesideW: CGFloat = 300
    /// The corner's row of plates (practice's BATONS | KUBBS and RESET), and its gap
    /// from the rail.
    public var cornerW: CGFloat = 232
    /// The same row holding a watcher's view button alone.
    public var watchW: CGFloat = 95
    public var cornerH: CGFloat = 51
    public var trayRight: CGFloat = 12
    public var verdictGap: CGFloat = 8
    public var verdictFootW: CGFloat = 420
    public var verdictRow: CGFloat = 74
    public var verdictCompactW: CGFloat = 260
    public var verdictAdv: CGFloat = 34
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

  // MARK: A wide screen (a phone on its side, an iPad): the rail

  /// A screen on its side or an iPad (the web's 3.1 rail, web #473: layout.js `railParts`,
  /// `headerBox`, `minimapBox`, the WPower board):
  ///
  /// - The rail: a dark band down the meter's edge, `railW` wide inside the safe edge
  ///   (236 on a phone, 280 on a wide screen) and through it. In it the steps as a row at
  ///   its top (on a screen tall enough), the throw's bar, the hint (the THROW button) over
  ///   ARC and TILT, and the emote button at its foot.
  /// - The pitch is framed in the room beside it (`fit`, the web's railFit).
  /// - The minimap at the pitch's top left, the score strip beside it (or under it where
  ///   the pitch is too narrow for both).
  public struct Wide: Equatable, Sendable {
    public var phone: Bool
    /// The dark band, from the screen's top to its foot, through the safe edge.
    public var rail: CGRect
    /// The pitch's room beside the rail: its xs and its foot (the safe bottom).
    public var pitchX0: CGFloat, pitchX1: CGFloat, pitchY1: CGFloat
    /// The rail's inside: the safe width, at its x.
    public var railInside: CGRect
    public var plates: TrayFrames
    public var emote: CGRect
    public var hint: CGRect
    /// The steps' row (three chips wrapping to two rows), nil on a short screen.
    public var steps: CGRect?
    /// The bar's home (the linear meter's box).
    public var dial: CGRect
    public var minimap: CGRect
    /// The strip's box; `stacked` under the minimap where the pitch beside the rail is
    /// too narrow for both.
    public var header: CGRect
    public var stacked: Bool
    /// Practice's row of plates in the corner (`corner` given).
    public var corner: CGRect?
    public var cornerUnder: Bool
    public var side: MeterSide
  }

  /// How far under the safe top the emote button stands on a wide screen whose rail is away
  /// (the web's `.emote-bar`).
  public static let raisedEmoteTop: CGFloat = 92

  /// The minimap's width on a wide screen: 8.5% of the width, 56 to 118, at most 16% of
  /// the height; it is 1.95 times as tall.
  public static func wideMapWidth(_ size: CGSize) -> CGFloat {
    max(56, min(118, size.width * 0.085, size.height * 0.16))
  }

  /// The parts of a wide screen: `side` the meter's, `stripHeight` the strip's as
  /// measured (nil: before it is), `corner` practice's row of plates in the corner, or a
  /// watcher's view button there (`watch`).
  public static func wide(
    size: CGSize, safe: ScreenInsets, side: MeterSide, stripHeight: CGFloat? = nil, corner: Bool = false,
    watch: Bool = false, tune t: Tune = tune
  ) -> Wide {
    let W = size.width, H = size.height
    let phone = min(W, H) < 520
    let rw = phone ? t.railWPhone : t.railWWide
    let pad = phone ? t.railPadPhone : t.railPadWide
    let ph = phone ? t.plateH : t.plateHWide
    let right = side != .left
    let rail = right
      ? CGRect(x: W - safe.right - rw, y: 0, width: rw + safe.right, height: H)
      : CGRect(x: 0, y: 0, width: rw + safe.left, height: H)
    let x0 = right ? safe.left : rail.maxX, x1 = right ? rail.minX : W - safe.right
    let y1 = H - safe.bottom
    let railH = stripHeight ?? t.stripBox
    // the minimap at the pitch's top left, the strip beside it
    let mw = wideMapWidth(size)
    let map = CGRect(x: x0 + t.plateEdge, y: safe.top + t.railTop, width: mw, height: mw * WideLayout.mapTall)
    let hx = map.maxX + t.mapGap
    let cornerW = watch ? t.watchW : t.cornerW
    func cornerAt(_ header: CGRect) -> (CGRect, Bool) {
      let x = x1 - t.trayRight - cornerW
      if x < header.maxX + t.headerGap {
        return (CGRect(x: header.minX, y: header.maxY + t.mapGap, width: cornerW, height: t.cornerH), true)
      }
      return (CGRect(x: x, y: header.minY, width: cornerW, height: t.cornerH), false)
    }
    var end = x1 - t.plateEdge
    if corner || watch {
      let rowX = x1 - t.trayRight - cornerW
      if rowX - t.headerGap - hx >= t.stripLeast { end = min(end, rowX - t.headerGap) }
    }
    let header: CGRect, stacked: Bool
    if x1 - t.plateEdge - hx < t.stripLeast {
      let sx = x0 + t.plateEdge
      header = CGRect(
        x: sx, y: map.maxY + t.mapGap, width: max(0, min(t.stripW, x1 - t.plateEdge - sx)), height: railH)
      stacked = true
    } else {
      header = CGRect(x: hx, y: safe.top + t.railTop, width: max(t.stripLeast, min(t.stripW, end - hx)), height: railH)
      stacked = false
    }
    let row = corner || watch ? cornerAt(header) : nil
    // the rail's parts
    let cx = right ? rail.minX : safe.left
    let inside = CGRect(x: cx, y: 0, width: rw, height: H)
    let emote = CGRect(x: cx + rw - pad - t.emote, y: y1 - pad - t.emote, width: t.emote, height: t.emote)
    let pw = floor((rw - 2 * pad - t.emote - 2 * t.plateGap) / 2)
    let py = emote.minY + (t.emote - ph) / 2
    let hint = CGRect(x: cx + pad, y: emote.minY - 12 - t.hintH, width: rw - 2 * pad, height: t.hintH)
    let steps: CGRect? = H - safe.top - safe.bottom >= t.stepsFrom
      ? CGRect(x: cx + pad, y: safe.top + pad, width: rw - 2 * pad, height: 2 * t.stepsH + t.stepsGap) : nil
    let top = steps.map { $0.maxY + t.margin } ?? safe.top + pad
    let bottom = hint.minY - t.margin
    let dial = CGRect(x: cx + (rw - t.dialWMax) / 2, y: top, width: t.dialWMax, height: max(0, min(bottom - top, 520)))
    var ceiling = steps.map { $0.maxY + t.mapGap } ?? safe.top + pad
    // an open plate beside the rail stands under the minimap where they meet
    let besideX = right ? cx : cx + rw
    let reach = t.plateGap + max(t.openArcW, Tray.openWidth(wide: !phone))
    if right ? map.maxX > besideX - reach : map.minX < besideX + reach { ceiling = max(ceiling, map.maxY + t.mapGap) }
    let keepLo = safe.left + t.plateEdge, keepHi = W - safe.right - t.plateEdge
    let plates = TrayFrames(
      column: CGRect(x: cx + pad, y: py, width: 2 * pw + t.plateGap, height: ph), edge: side, ceiling: ceiling,
      wide: !phone, sideWidth: min(Tray.openWidth(wide: !phone), max(pw, keepHi - keepLo)),
      plate: CGSize(width: pw, height: ph), row: true, keep: keepLo...max(keepLo, keepHi), beside: besideX)
    return Wide(
      phone: phone, rail: rail, pitchX0: x0, pitchX1: x1, pitchY1: y1, railInside: inside, plates: plates,
      emote: emote, hint: hint, steps: steps, dial: dial, minimap: map, header: header, stacked: stacked,
      corner: row?.0, cornerUnder: row?.1 ?? false, side: side)
  }

  /// The world's room beside the rail (the web's railFit): the xs the 400 x 240 frame is
  /// fitted in, so nothing aimed at or picked sits under the rail.
  public static func fitRoom(size: CGSize, safe: ScreenInsets, side: MeterSide, tune t: Tune = tune) -> ClosedRange<Double> {
    let rw = (min(size.width, size.height) < 520 ? t.railWPhone : t.railWWide) + (side == .left ? safe.left : safe.right)
    return side == .left ? Double(rw)...Double(size.width) : 0...Double(max(0, size.width - rw))
  }
}

extension MatchLook.Wide {
  /// Where SKIP (and the bot's speed and skip in its place) stands (the web's skipPlace):
  /// its top right corner beside the rail, or under the strip's right end where the strip
  /// reaches over that corner or leaves the verdict no room before it, or under the corner's row where they meet. The frame is
  /// `skipW` wide at the pitch's right, its top the y.
  /// `width`: the row's own width where it is wider than SKIP (the bot's speed and skip).
  public func skip(safe: ScreenInsets, width: CGFloat? = nil, tune t: MatchLook.Tune = MatchLook.tune)
    -> (top: CGFloat, under: Bool)
  {
    let w = max(t.skipW, width ?? 0)
    let x0 = pitchX1 - t.plateEdge - w
    var y: CGFloat? = nil
    // The strip row's room for the verdict, with SKIP in it too (at the pitch's foot, where
    // it is narrower than verdictCompactW, the two never meet).
    let room = pitchX1 - t.plateEdge - (header.maxX + t.verdictGap)
    let crowded = room >= t.verdictCompactW && room - t.skipRowW - t.verdictGap < t.verdictBesideW
    if header.maxX + t.headerGap + w > pitchX1 - t.plateEdge || crowded { y = header.maxY + t.mapGap }
    if let row = corner {
      let top = y ?? safe.top + t.railTop
      if row.maxX + t.headerGap > x0 && row.minY < top + header.height && top < row.maxY { y = row.maxY + t.mapGap }
    }
    return (y ?? safe.top + t.railTop, y != nil)
  }

  /// The verdict's box (the web's verdictBox, wide): beside the strip in its row, centred
  /// on the pitch where it can be; where the rail leaves that row too narrow (a phone on
  /// its side), at the pitch's foot, centred, its foot `bottom` (`foot` true).
  public func verdict(
    size: CGSize, adv: Bool = false, tune t: MatchLook.Tune = MatchLook.tune
  ) -> (box: CGRect, foot: Bool) {
    let a = header.maxX + t.verdictGap
    var b = pitchX1 - t.plateEdge
    if let row = corner, row.minX < b { b = min(b, row.minX - t.verdictGap) }
    // short of SKIP and the bot's buttons, where they stand in the same row
    if b - a >= t.verdictCompactW, !skip(safe: ScreenInsets()).under { b -= t.skipRowW + t.verdictGap }
    if b - a < t.verdictCompactW {
      let room = pitchX1 - pitchX0 - 2 * (t.plateEdge + t.skipW + t.verdictGap)
      let width = max(0, min(t.verdictFootW, room))
      let foot = pitchY1 - t.plateEdge - (adv ? t.verdictAdv : 0)
      return (CGRect(x: (pitchX0 + pitchX1 - width) / 2, y: foot - t.verdictRow, width: width, height: t.verdictRow), true)
    }
    let half = (pitchX0 + pitchX1) / 2 - a
    let width = half >= 160 && a + 2 * half <= b ? 2 * half : b - a
    return (CGRect(x: a, y: header.minY, width: max(0, width), height: header.height), false)
  }
}

import CoreGraphics
import CoreText
import Foundation

/// What the hand shows: the swing now running, or the empty hand for a moment once it has
/// let go. A throw let down shows none.
public enum HandPose: Sendable {
  case swinging(HandThrow.Frame)
  /// The arm the release stopped at, and the seconds since.
  case thrown(stop: Double, since: TimeInterval)

  /// The web's game.js drawHand: a quarter of a second.
  static let flight = 0.25

  public init?(_ frame: HandThrow.Frame?, stop: Double? = nil, at released: TimeInterval = 0, now: TimeInterval = 0) {
    if let frame { self = .swinging(frame); return }
    guard let stop, now >= released, now - released < Self.flight else { return nil }
    self = .thrown(stop: stop, since: now - released)
  }
}

/// The hand growing as the swing starts (the web's game.js drawHand): from 0.72 of its size
/// to the whole of it, about its foot; at once under Reduce Motion.
public struct HandGrowth: Equatable, Sendable {
  private var size = 0.0
  private var last: TimeInterval?
  static let ease = 0.18, rest: CGFloat = 0.72

  public init() {}

  /// How large it is now, of its full size. Call it for every picture.
  public mutating func scale(shown: Bool, at now: TimeInterval, reduceMotion: Bool) -> CGFloat {
    guard shown else { size = 0; return Self.rest }
    let dt = min(0.1, max(0, now - (last ?? now)))
    last = now
    size = reduceMotion ? 1 : min(1, size + dt / Self.ease)
    let f = size * size * (3 - 2 * size)
    return Self.rest + (1 - Self.rest) * f
  }
}

/// The 4.x hand (the web's src/render/throw-hand.js), in a top-left-origin context like
/// PitchRenderer: a hand holding the baton or the kubb hangs from a shoulder nobody sees,
/// swings back to the white stripes and forward to the gold. The marks stand at the tip, so
/// the hand never covers them, and a thin line from the tip says exactly where it is.
public enum HandOverlay {
  public enum Piece: Sendable { case baton, kubb }

  /// From the shoulder, in points at full size: the grip, the tip, the marks' depth and the
  /// gap to them.
  static let hand: CGFloat = 54, tip: CGFloat = 138, band: CGFloat = 30, gap: CGFloat = 5
  static let reach = tip + gap + band
  private static let mark = tip + gap + band / 2

  /// The shoulder, and the size.
  public struct Place: Equatable, Sendable {
    public var x, y, k: CGFloat
    public var reach: CGFloat { HandOverlay.reach * k }
    public var box: CGRect { CGRect(x: x - reach, y: y - reach, width: 2 * reach, height: 2 * reach) }

    public init(x: CGFloat, y: CGFloat, k: CGFloat) { (self.x, self.y, self.k) = (x, y, k) }

    /// Smaller about the shoulder's foot, so it stays low, clear of the kubbs.
    public func grown(_ scale: CGFloat) -> Place { Place(x: x, y: y + reach * (1 - scale), k: k * scale) }

    /// A point `r` from the shoulder at arm angle `a`: 0 hangs down, back is to the left,
    /// forward to the right.
    func at(_ a: Double, _ r: CGFloat) -> CGPoint {
      CGPoint(x: x + sin(a * radians) * r * k, y: y + cos(a * radians) * r * k)
    }
  }

  /// Where the swing stands (the web's handBox). Upright: the middle of the pitch, over the
  /// controls. Wide: beside the pitch, over the THROW button, a little wider than the rail.
  /// `lesson`: a short upright lesson aims at a much nearer kubb, and keeps the whole swing
  /// between its words and its target.
  public static func place(
    size: CGSize, safe: ScreenInsets, side: MeterSide = .right, over button: CGRect, lesson: Bool = false, scale: CGFloat = 1
  ) -> Place {
    if WideLayout.isWide(size) {
      let floor = button.minY - 12
      let rail = scale > 1 ? 280 * scale : MatchLook.wide(size: size, safe: safe, side: side).rail.width
      let k = max(0, min(1.25, min(rail * 0.66, (floor - safe.top - 8) / 2) / reach))
      let r = reach * k
      return Place(x: side == .left ? safe.left + 10 + r : size.width - safe.right - 10 - r, y: floor - r, k: k)
    }
    if lesson && size.height <= 680 {
      return Place(x: size.width / 2, y: 0.45 * size.height, k: 0.13 * size.height / reach)
    }
    let floor = min(MatchLook.bar(size: size, safe: safe).minY, button.minY) - 8
    let room = max(120, floor - max(safe.top, floor * 0.3))
    let k = max(0, min(1.25, (size.width / 2 - 8) / reach, room / (2 * reach)))
    return Place(x: size.width / 2, y: floor - reach * k - 6, k: k)
  }

  public static func draw(
    in c: CGContext, at b: Place, pose: HandPose?, piece: Piece = .baton, words: HandWords, mono: Bool = false
  ) {
    guard let pose, b.k > 0, let paint = HandPaint.read else { return }
    c.saveGState()
    defer { c.restoreGState() }
    c.setLineJoin(.round)
    guard case .swinging(let frame) = pose else {
      guard case .thrown(let arm, let since) = pose else { return }
      // the empty hand goes on forward as it fades
      let swing = arm + (max(arm, 105) - arm) * (1 - exp(-since * 7))
      grip(c, b, paint, held: nil, angle: swing, open: min(1, since * 9), alpha: max(0, 1 - since / HandPose.flight), mono: mono)
      return
    }
    let t = frame.timing, arm = frame.arm, forward = frame.step == .release
    let ink = mono ? ThrowHud.rgb(0) : paint.ink.cg, white = ThrowHud.rgb(0xffffff)
    func arc(_ lo: Double, _ hi: Double, _ width: CGFloat, _ color: CGColor, _ alpha: CGFloat = 1) {
      c.saveGState()
      c.setAlpha(alpha)
      c.setLineCap(.butt)
      c.setStrokeColor(color)
      c.setLineWidth(width)
      c.addArc(center: CGPoint(x: b.x, y: b.y), radius: mark * b.k, startAngle: (90 - hi) * radians,
               endAngle: (90 - lo) * radians, clockwise: false)
      c.strokePath()
      c.restoreGState()
    }
    // the path the tip takes
    let lo = frame.showsPower ? -min(178, t.powerHi + 22) : LatencyCheck.tune.from, hi = min(120, t.releaseHi + 25)
    arc(lo, hi, 9 * b.k, ink, mono ? 1 : 0.25)
    arc(lo, hi, 5 * b.k, white, mono ? 1 : 0.6)
    func zone(_ lo: Double, _ hi: Double, _ color: CGColor, hot: Bool) {
      let edge = 3 / Double(mark * b.k) / radians, depth = band * b.k + (hot ? 8 : 0)
      arc(lo - edge, hi + edge, depth + 6, ink)
      arc(lo, hi, depth, color)
    }
    func line(_ from: CGPoint, _ to: CGPoint, _ width: CGFloat, _ color: CGColor) {
      c.setLineWidth(width)
      c.setStrokeColor(color)
      c.move(to: from)
      c.addLine(to: to)
      c.strokePath()
    }
    if frame.showsPower {
      zone(-t.powerHi, -t.powerLo, white, hot: !forward)
      // its stripes, so it is not told from the gold by colour alone
      let n = max(1, Int(((t.powerHi - t.powerLo) / 4).rounded()))
      for i in 1..<max(2, n) where i < n {
        let a = -t.powerLo - (t.powerHi - t.powerLo) * Double(i) / Double(n)
        line(b.at(a, tip + gap), b.at(a, tip + gap + band), 2, ink)
      }
    }
    zone(t.releaseLo, t.releaseHi, mono ? white : paint.release.cg, hot: forward)

    grip(c, b, paint, held: piece, angle: arm, open: 0, alpha: 1, mono: mono)

    // where the tip is, exactly
    c.setLineCap(.round)
    for (width, color) in [(6.0, ink), (2.5, white)] {
      line(b.at(arm, tip - 6), b.at(arm, tip + gap + band + 5), width, color)
    }
    // where the POWER tap fell: a tick in its mark, or a cross
    if forward, frame.back > 0 {
      let ok = frame.back >= t.powerLo && frame.back <= t.powerHi
      let p = b.at(-frame.back, mark)
      let dot = CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22)
      c.setFillColor(mono ? (ok ? white : ink) : (ok ? paint.good : paint.bad).cg)
      c.fillEllipse(in: dot)
      c.setLineWidth(3)
      c.setStrokeColor(mono && ok ? ink : white)
      c.strokeEllipse(in: dot)
      if ok {
        c.addLines(between: [CGPoint(x: p.x - 5, y: p.y), CGPoint(x: p.x - 1, y: p.y + 4), CGPoint(x: p.x + 5, y: p.y - 4)])
      } else {
        c.move(to: CGPoint(x: p.x - 4, y: p.y - 4))
        c.addLine(to: CGPoint(x: p.x + 4, y: p.y + 4))
        c.move(to: CGPoint(x: p.x + 4, y: p.y - 4))
        c.addLine(to: CGPoint(x: p.x - 4, y: p.y + 4))
      }
      c.strokePath()
    }
    // the marks' names, inside the path, the next one larger; a small hand has the button's
    guard b.k >= 0.95 else { return }
    func name(_ step: HandThrow.Step, _ a: Double, next: Bool) {
      word(words.button(step), in: c, at: b.at(a, tip - (next ? 34 : 30)), size: max(14, (next ? 25 : 19) * b.k), fill: white, ink: ink)
    }
    if !forward { name(.power, -(t.powerLo + t.powerHi) / 2 - 27, next: true) }
    name(.release, (t.releaseLo + t.releaseHi) / 2 + 35, next: forward)
  }

  private static let radians = Double.pi / 180

  private static func word(_ text: String, in c: CGContext, at p: CGPoint, size: CGFloat, fill: CGColor, ink: CGColor) {
    let font = CTFontCreateWithName("LondrinaSolid-Black" as CFString, size, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
      NSAttributedString.Key(kCTFontAttributeName as String): font,
      NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
    ]))
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    c.saveGState()
    let saved = c.textMatrix
    c.translateBy(x: p.x - width / 2, y: p.y + (CTFontGetAscent(font) - CTFontGetDescent(font)) / 2)
    c.scaleBy(x: 1, y: -1)
    c.textMatrix = .identity
    c.setLineWidth(5)
    c.setStrokeColor(ink)
    c.setFillColor(fill)
    for mode in [CGTextDrawingMode.stroke, .fill] {
      c.setTextDrawingMode(mode)
      c.textPosition = .zero
      CTLineDraw(line, c)
    }
    c.textMatrix = saved
    c.restoreGState()
  }

  /// The whole grip, then blended over the pitch once: finger over finger would otherwise
  /// make the target more opaque.
  private static func grip(
    _ c: CGContext, _ b: Place, _ paint: HandPaint, held: Piece?, angle: Double, open: Double, alpha: CGFloat, mono: Bool
  ) {
    let p = b.at(angle, hand)
    c.saveGState()
    c.translateBy(x: p.x, y: p.y)
    c.rotate(by: -angle * radians)
    c.scaleBy(x: b.k * 0.96, y: b.k * 0.96)
    c.setAlpha(alpha * 0.68)
    c.beginTransparencyLayer(in: CGRect(x: -40, y: -80, width: 80, height: 180), auxiliaryInfo: nil)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    Grip(c: c, paint: paint, ink: mono ? ThrowHud.rgb(0) : paint.ink.cg, mono: mono).draw(held, angle: angle, open: open)
    c.endTransparencyLayer()
    c.restoreGState()
  }

  /// The forearm and the fist hanging down, the wrist at 0,0, round a baton or a kubb: the
  /// palm behind it, four fingers across it and the thumb over them.
  private struct Grip {
    let c: CGContext, paint: HandPaint, ink: CGColor, mono: Bool

    func draw(_ held: Piece?, angle: Double, open: Double) {
      part(paint.parts.arm, paint.skin, 3)
      if let held {
        if mono { part(held == .kubb ? paint.parts.kubb : paint.parts.baton, nil, 3) }
        else { wood(kubb: held == .kubb, angle) }
      }
      // from the knuckles at the back, their tips toward the front
      let w: CGFloat = held == .kubb ? 4 : 0, h: CGFloat = 5.6
      for finger in paint.fingers where finger.count == 3 {
        let y = finger[0], a = finger[1] - w / 2
        let b = finger[2] + w + open * (12 + (27 - y) / 5)
        turned(about: CGPoint(x: a, y: y), open * (y - 11) * 0.009) {
          fill(CGPath(roundedRect: CGRect(x: a, y: y - h, width: b - a, height: 2 * h), cornerWidth: h, cornerHeight: h, transform: nil),
               paint.skin, shade: CGPath(rect: CGRect(x: a - 2, y: y + 2.6, width: b - a + 4, height: 5.4), transform: nil), 2.4)
        }
      }
      turned(about: CGPoint(x: 11, y: -17), -open * 1.1) { part(paint.parts.thumb, paint.skin, 2.6) }
      part(paint.parts.sleeve, paint.sleeve, 3)
      part(paint.parts.cuff, paint.sleeve, 2.6)
    }

    private func turned(about p: CGPoint, _ angle: Double, _ body: () -> Void) {
      c.saveGState()
      c.translateBy(x: p.x, y: p.y)
      c.rotate(by: angle)
      c.translateBy(x: -p.x, y: -p.y)
      body()
      c.restoreGState()
    }

    private func part(_ part: HandPaint.Part, _ skin: HandPaint.Skin?, _ width: CGFloat) {
      fill(part.d.path, skin, shade: part.by?.path, width)
    }

    private func fill(_ path: CGPath, _ skin: HandPaint.Skin?, shade: CGPath?, _ width: CGFloat) {
      if !mono, let skin {
        blend(path, zip(skin.across, [0, 0.48, 1]).map { ($0.cg, $1) }, from: CGPoint(x: -18, y: -8), to: CGPoint(x: 20, y: 7))
        if let shade {
          c.saveGState()
          c.addPath(path)
          c.clip()
          flat(shade, skin.shade.cg)
          c.restoreGState()
        }
      } else {
        flat(path, ThrowHud.rgb(0xffffff))
      }
      edge(path, width)
    }

    private func flat(_ path: CGPath, _ color: CGColor) {
      c.setFillColor(color)
      c.addPath(path)
      c.fillPath()
    }

    private func edge(_ path: CGPath, _ width: CGFloat, _ color: CGColor? = nil) {
      c.setStrokeColor(color ?? ink)
      c.setLineWidth(width)
      c.addPath(path)
      c.strokePath()
    }

    private func blend(_ path: CGPath, _ stops: [(CGColor, CGFloat)], from: CGPoint, to: CGPoint) {
      guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let gradient = CGGradient(colorsSpace: space, colors: stops.map(\.0) as CFArray, locations: stops.map(\.1)) else { return }
      c.saveGState()
      c.addPath(path)
      c.clip()
      c.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
      c.restoreGState()
    }

    /// An inclined cylinder, or a squared post, along the grip: its end tilts toward us
    /// through the swing, its far edge always at the tip.
    private func wood(kubb: Bool, _ angle: Double) {
      let w: CGFloat = kubb ? 15 : 9
      let d = w * sin((16 + 8 * cos(angle * radians)) * radians), y = 87 - d
      let light = cos((angle - 35) * radians), wood = paint.wood
      func shape(_ points: [(CGFloat, CGFloat)]) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        p.closeSubpath()
        return p
      }
      if kubb {
        let x = 7 + 3 * sin(angle * radians)
        let side = shape([(-18, 0), (18, 0), (18, y), (x, 87), (-18, y)])
        flat(side, wood.light.cg)
        edge(side, 3)
        flat(shape([(x, 0), (17, 0), (17, y), (x, 86)]), wood.shade.cg)
        let end = shape([(-17, y), (-x, y - d), (17, y), (x, 86)])
        flat(end, wood.end.cg)
        edge(end, 1.5)
        flat(CGPath(rect: CGRect(x: x - 2, y: 34, width: 2, height: max(0, y - 36)), transform: nil), wood.bevel.cg)
      } else {
        let side = CGMutablePath()
        side.move(to: CGPoint(x: -9, y: 0))
        side.addLine(to: CGPoint(x: 9, y: 0))
        side.addLine(to: CGPoint(x: 9, y: y))
        side.addArc(center: .zero, radius: 1, startAngle: 0, endAngle: .pi, clockwise: false,
                    transform: CGAffineTransform(a: 9, b: 0, c: 0, d: d, tx: 0, ty: y))
        side.closeSubpath()
        blend(side, [(wood.shade.cg, 0), (wood.top.cg, 0.4 - light * 0.24), (wood.light.cg, 0.57 - light * 0.23), (wood.endShade.cg, 1)],
              from: CGPoint(x: -w, y: 0), to: CGPoint(x: w, y: 0))
        edge(side, 3)
        flat(wood.lines.path, wood.grain.cg)
        let end = CGPath(ellipseIn: CGRect(x: -8.6, y: y - d, width: 17.2, height: 2 * d), transform: nil)
        flat(end, wood.end.cg)
        edge(end, 1.6)
        edge(CGPath(ellipseIn: CGRect(x: -5, y: y - d * 0.45, width: 8, height: d * 0.9), transform: nil), 1.6, wood.ring.cg)
      }
      // the fingers' own shadow on it
      let under = CGPath(rect: CGRect(x: kubb ? -16 : -8, y: 28, width: kubb ? 32 : 16, height: 10), transform: nil)
      flat(under, wood.under.cg.copy(alpha: wood.underAlpha) ?? wood.under.cg)
    }
  }
}

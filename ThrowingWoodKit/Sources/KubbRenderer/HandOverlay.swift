import CoreGraphics
import CoreText
import Foundation

/// The 4.x hand, in a top-left-origin context like PitchRenderer. No plate
/// behind it. Only the moving tip and the two marks need a solid outline.
public enum HandOverlay {
  public enum Piece: Sendable { case baton, kubb }

  /// Keep the button fixed and the upper pitch clear. Wide screens put the
  /// hand over the throwing thumb's side, with room for the target beside it.
  public static func bounds(
    size: CGSize, safe: ScreenInsets, side: MeterSide = .right, button b: ThrowHud.Button = ThrowHud.button
  ) -> CGRect {
    bounds(size: size, safe: safe, side: side, over: ThrowHud.throwButton(size: size, safe: safe, side: side, button: b))
  }

  /// `button`: where the THROW button really stands. Kubb's wide screens lift it over the
  /// ARC and TILT row.
  public static func bounds(size: CGSize, safe: ScreenInsets, side: MeterSide = .right, over button: CGRect) -> CGRect {
    let floor = button.minY - 10
    let wide = WideLayout.isWide(size)
    let width = size.width - safe.left - safe.right - 20
    let top = wide ? safe.top + 8 : max(safe.top, 0.3 * size.height)
    let span = max(0, min(width, floor - top, wide ? min(size.width * 0.32, 432) : 432))
    let x = wide ? (side == .left ? safe.left + 10 : size.width - safe.right - 10 - span)
      : safe.left + 10 + (width - span) / 2
    return CGRect(x: x, y: floor - span, width: span, height: span)
  }

  public static func draw(
    in c: CGContext, bounds: CGRect, frame: HandThrow.Frame?, piece: Piece = .baton,
    words: HandWords, reduceMotion: Bool = false
  ) {
    guard let frame, min(bounds.width, bounds.height) > 0 else { return }
    c.saveGState()
    defer { c.restoreGState() }
    let scale = min(bounds.width, bounds.height) / 360
    c.translateBy(x: bounds.midX, y: bounds.midY)
    c.scaleBy(x: scale, y: scale)
    c.setLineJoin(.round)
    c.setLineCap(.butt)
    let t = frame.timing
    let power = frame.step == .power
    let white = color(0xffffff)
    let gold = color(0xffd23f)
    func arc(_ lo: Double, _ hi: Double, _ width: CGFloat, _ paint: CGColor) {
      c.setStrokeColor(paint)
      c.setLineWidth(width)
      c.addArc(center: .zero, radius: 158, startAngle: (90 - hi) * radians,
        endAngle: (90 - lo) * radians, clockwise: false)
      c.strokePath()
    }
    let lo = -min(178, t.powerHi + 22)
    let hi = min(120, t.releaseHi + 25)
    arc(lo, hi, 9, color(0x17140f, alpha: 0.32))
    arc(lo, hi, 5, color(0xffffff, alpha: 0.68))
    func zone(_ lo: Double, _ hi: Double, _ active: Bool, _ fill: CGColor) {
      let depth: CGFloat = active ? 36 : 28
      arc(lo - 1.1, hi + 1.1, depth + 6, ink)
      arc(lo, hi, depth, fill)
    }
    zone(-t.powerHi, -t.powerLo, power, white)
    zone(t.releaseLo, t.releaseHi, !power, gold)
    // Even a narrow power band gets a stripe. Gold is solid.
    let count = max(2, Int(((t.powerHi - t.powerLo) / 4).rounded()))
    for i in 1..<count {
      let mid = -t.powerLo - (t.powerHi - t.powerLo) * Double(i) / Double(count)
      arc(mid - 0.35, mid + 0.35, power ? 36 : 28, ink)
    }

    c.saveGState()
    c.rotate(by: -frame.arm * radians)
    c.setLineCap(.round)
    // Blend the assembled fist once, including the overlapped fingers.
    c.saveGState()
    c.translateBy(x: 0, y: 54)
    c.scaleBy(x: 0.96, y: 0.96)
    c.setAlpha(0.68)
    c.beginTransparencyLayer(in: CGRect(x: -36, y: -80, width: 72, height: 180), auxiliaryInfo: nil)
    grip(c, piece: piece, angle: reduceMotion ? 0 : frame.arm)
    c.endTransparencyLayer()
    c.restoreGState()
    for (width, paint) in [(6.0, ink), (2.5, white)] {
      c.setLineWidth(width)
      c.setStrokeColor(paint)
      c.move(to: CGPoint(x: 0, y: 132))
      c.addLine(to: CGPoint(x: 0, y: 177))
      c.strokePath()
    }
    c.restoreGState()

    // A fixed one-word prompt clear of the marks. The host button and
    // accessibility label use the same catalog even on small TV layouts.
    label(words.button(frame.step), in: c, color: power ? white : gold, scale: scale)
  }

  private static let radians = Double.pi / 180
  private static var ink: CGColor { color(0x17140f) }

  private static func color(_ rgb: Int, alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
      blue: CGFloat(rgb & 255) / 255, alpha: alpha)
  }

  private static func label(_ text: String, in c: CGContext, color: CGColor, scale: CGFloat) {
    let size = min(34, max(25, 15 / scale))
    let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)!
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
      NSAttributedString.Key(kCTFontAttributeName as String): font,
      NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
    ]))
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    let factor = min(1, 188 / max(1, width))
    let saved = c.textMatrix
    defer { c.textMatrix = saved }
    c.translateBy(x: 0, y: -126)
    c.scaleBy(x: factor, y: -factor)
    c.textMatrix = .identity
    c.setTextDrawingMode(.fillStroke)
    c.setStrokeColor(ink)
    c.setFillColor(color)
    c.setLineWidth(4)
    c.textPosition = CGPoint(x: -width / 2, y: -size * 0.35)
    CTLineDraw(line, c)
    c.setTextDrawingMode(.fill)
    c.textPosition = CGPoint(x: -width / 2, y: -size * 0.35)
    CTLineDraw(line, c)
  }

  private static func grip(_ c: CGContext, piece: Piece, angle: Double) {
    let skin = [color(0xffdfb8), color(0xf3c79c), color(0xdba377)]
    let cloth = [color(0xffdd75), color(0xf2b705), color(0xd39a00)]
    let wood = [color(0xc5935a), color(0xffdda3), color(0xe6bd80)]
    c.setStrokeColor(ink)
    func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
      CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
    }
    func part(_ path: CGPath, _ colors: [CGColor], edge: CGFloat = 2.6) {
      let box = path.boundingBox
      let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil)!
      c.saveGState()
      c.addPath(path)
      c.clip()
      c.drawLinearGradient(gradient, start: CGPoint(x: box.minX, y: box.minY),
        end: CGPoint(x: box.maxX, y: box.midY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
      c.restoreGState()
      c.setLineWidth(edge)
      c.addPath(path)
      c.strokePath()
    }
    part(rounded(-12, -52, 24, 64, 10), skin)
    part(rounded(-18, -70, 36, 38, 14), cloth)
    part(rounded(-18, -43, 36, 12, 4), cloth)
    part(rounded(-20, -22, 40, 57, 17), skin)

    // A changing view of the end grain, with the far edge always at the tip.
    let block = piece == .kubb
    let w: CGFloat = block ? 17 : 9
    let depth = w * sin((16 + 8 * cos(angle * radians)) * radians)
    let end = 87 - depth
    part(rounded(-w, -8, 2 * w, end + 8, 1), wood)
    if block {
      let corner = 7 + 3 * sin(angle * radians)
      c.setFillColor(color(0xc5935a))
      c.fill(CGRect(x: corner, y: 2, width: w - corner - 1, height: end - 2))
      let face = CGMutablePath()
      face.addLines(between: [CGPoint(x: -w, y: end), CGPoint(x: -corner, y: end - depth),
        CGPoint(x: w, y: end), CGPoint(x: corner, y: 87)])
      face.closeSubpath()
      part(face, wood, edge: 1.6)
    } else {
      let face = CGRect(x: -w, y: end - depth, width: 2 * w, height: depth * 2)
      part(CGPath(ellipseIn: face, transform: nil), wood, edge: 1.6)
      c.setLineWidth(1.1)
      c.setStrokeColor(color(0x976835))
      c.strokeEllipse(in: face.insetBy(dx: 4, dy: depth * 0.52))
      c.setStrokeColor(ink)
    }
    for (i, w) in [31, 34, 33, 26].enumerated() {
      let width = CGFloat(w + (block ? 5 : 0))
      part(rounded(-width / 2 - 3, CGFloat(i) * 10.5 - 10, width, 11.2, 5.6), skin, edge: 2.2)
    }
    c.translateBy(x: 12, y: -18)
    c.rotate(by: 0.46)
    part(rounded(-7, -4, 15, 30, 7), skin)
  }
}

#if canImport(UIKit)
import UIKit

/// THROW in the throw tray or the rail (the web's .look-hint): paper, marigold while POWER
/// and RELEASE run, round 22, a 2 pt line in the scenes that ask for one
/// (SceneSkin.lookHintEdge), Londrina. Pressed: in a little, with a light ring.
public enum LookHint {
  /// `baton`: the web's small baton at the left, while the throw with the hand waits;
  /// `stripes`: its POWER, the white mark's stripes.
  @MainActor public static func draw(
    in ctx: CGContext, _ frame: CGRect, words: String, gold: Bool, pressed: Bool = false, wide: Bool,
    skin: SceneSkin, baton: Bool = false, stripes: Bool = false, keyed: Bool = true
  ) {
    guard frame.width > 0 else { return }
    let paint = HandPaint.read?.button, gold = gold && !stripes
    let face = UIColor(paint: gold ? skin.accent : skin.paper)
    let text = UIColor(paint: gold ? skin.onAccent : skin.ink)
    ctx.saveGState()
    defer { ctx.restoreGState() }
    var f = frame
    let radius: CGFloat = 22
    if pressed {
      f = frame.offsetBy(dx: 0, dy: 1).insetBy(dx: frame.width * 0.015, dy: frame.height * 0.015)
      ctx.setStrokeColor(UIColor(white: 1, alpha: 0.55).cgColor)
      ctx.setLineWidth(5)
      ctx.addPath(UIBezierPath(roundedRect: f.insetBy(dx: -2.5, dy: -2.5), cornerRadius: radius + 2.5).cgPath)
      ctx.strokePath()
    }
    ctx.setFillColor(face.cgColor)
    ctx.addPath(UIBezierPath(roundedRect: f, cornerRadius: min(radius, f.height / 2)).cgPath)
    ctx.fillPath()
    if stripes, let paint { striped(ctx, f, radius: min(radius, f.height / 2), paint.stripes.map(\.cg)) }
    if !gold, let edge = skin.lookHintEdge {
      ctx.setStrokeColor(UIColor(paint: edge).cgColor)
      ctx.setLineWidth(2)
      ctx.addPath(UIBezierPath(roundedRect: f.insetBy(dx: -1, dy: -1), cornerRadius: min(radius, f.height / 2) + 1).cgPath)
      ctx.strokePath()
    }
    // 19 in the rail (the web's .look-rail .look-hint), 18 in the tray
    var size: CGFloat = wide ? 19 : 18
    var attrs: [NSAttributedString.Key: Any] = [.foregroundColor: text, .kern: 0.36]
    var w = CGSize.zero
    #if os(tvOS)
    let mark: String? = nil, keys = false
    #else
    let mark = keyed ? InputMarks.shared.throwMark : nil, keys = InputMarks.shared.kind == .keys
    #endif
    let key = mark.map { word -> (word: NSString, attrs: [NSAttributedString.Key: Any], size: CGSize, width: CGFloat) in
      let font = UIFont.systemFont(ofSize: keys ? 14 : 16, weight: .heavy)
      let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(paint: skin.paper)]
      let s = (word as NSString).size(withAttributes: attrs)
      return (word as NSString, attrs, s, max(26, s.width + 14))
    }
    let lead = key.map { $0.width + 12 } ?? 0
    let room = f.width - (baton ? 68 : 20) - lead
    repeat {
      attrs[.font] = UIFont(name: "LondrinaSolid-Black", size: size) ?? .boldSystemFont(ofSize: size)
      w = (words as NSString).size(withAttributes: attrs)
      size -= 1
    } while w.width > room && size >= 14
    UIGraphicsPushContext(ctx)
    let left = f.midX - (w.width + lead) / 2 + (key != nil && baton ? 12 : 0)
    if let key {
      let box = CGRect(x: left, y: f.midY - 13, width: key.width, height: 26)
      let radius: CGFloat = keys ? 6 : 13
      for (out, color) in [(2.0, skin.ink), (0, skin.paper), (-2, skin.ink)] {
        UIColor(paint: color).setFill()
        UIBezierPath(roundedRect: box.insetBy(dx: -out, dy: -out), cornerRadius: radius + out).fill()
      }
      key.word.draw(at: CGPoint(x: box.midX - key.size.width / 2, y: box.midY - key.size.height / 2), withAttributes: key.attrs)
    }
    (words as NSString).draw(at: CGPoint(x: left + lead, y: f.midY - w.height / 2), withAttributes: attrs)
    UIGraphicsPopContext()
    guard baton, let paint else { return }
    // the web's `.look-hint[data-hand="throw"]::after`: two woods and the ring between them
    ctx.translateBy(x: f.minX + f.width * 0.08 + 4, y: f.midY)
    ctx.rotate(by: 23 * .pi / 180)
    let box = CGRect(x: -4, y: -12, width: 8, height: 24)
    let wood = UIBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), cornerRadius: 3)
    ctx.saveGState()
    ctx.addPath(wood.cgPath)
    ctx.clip()
    for (color, from, to) in [(paint.baton[0].cg, 0.0, 0.49), (UIColor(paint: skin.ink).cgColor, 0.49, 0.58), (paint.baton[1].cg, 0.58, 1.0)] {
      ctx.setFillColor(color)
      ctx.fill([CGRect(x: box.minX, y: box.minY + box.height * from, width: box.width, height: box.height * (to - from))])
    }
    ctx.restoreGState()
    ctx.addPath(wood.cgPath)
    ctx.setStrokeColor(UIColor(paint: skin.ink).cgColor)
    ctx.setLineWidth(2)
    ctx.strokePath()
  }

  /// The web's repeating-linear-gradient(115deg, … 0 5px, … 5px 8px).
  private static func striped(_ ctx: CGContext, _ f: CGRect, radius: CGFloat, _ colors: [CGColor]) {
    guard colors.count == 2 else { return }
    ctx.saveGState()
    ctx.addPath(UIBezierPath(roundedRect: f, cornerRadius: radius).cgPath)
    ctx.clip()
    ctx.setFillColor(colors[0])
    ctx.fill([f])
    let angle = 115 * CGFloat.pi / 180
    let half = (abs(f.width * sin(angle)) + abs(f.height * cos(angle))) / 2, wide = f.width + f.height
    ctx.translateBy(x: f.midX, y: f.midY)
    ctx.rotate(by: angle - .pi / 2)
    ctx.setFillColor(colors[1])
    for x in stride(from: 5 - half, to: half, by: 8) { ctx.fill([CGRect(x: x, y: -wide, width: 3, height: 2 * wide)]) }
    ctx.restoreGState()
  }
}
#endif

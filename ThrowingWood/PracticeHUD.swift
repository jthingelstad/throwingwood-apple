import KubbPitch
import KubbRenderer
import UIKit

@MainActor struct PracticeHUD {
  let context: CGContext, size: CGSize
  /// The scene's skin (Skin.swift): the day's colours are the HUD's as they always were.
  let skin = SkinStore.shared.skin
  /// The meters' lines and type, and their faces (the web's HUD frame and face).
  var ink: UIColor { UIColor(skin.frame) }
  var paper: UIColor { UIColor(skin.face) }
  /// A prompt plate's type and face.
  var type: UIColor { UIColor(skin.promptInk) }
  var plateFace: UIColor { UIColor(skin.prompt) }
  private var drop: UIColor { skin.isDay ? ink : UIColor(skin.drop) }

  /// Dynamic Type for the words drawn on the meter (the prompt, the distance and WATCH
  /// tabs, the coach chip): the body style's scale, at most 1.3 so they keep their place.
  static var textScale: CGFloat { min(1.3, max(1, UIFontMetrics(forTextStyle: .body).scaledValue(for: 100) / 100)) }

  func disk(_ p: CGPoint, _ r: CGFloat, _ paint: UIColor) {
    context.setFillColor(paint.cgColor)
    context.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
  }
  func line(_ a: CGPoint, _ b: CGPoint, _ color: UIColor, _ width: Double) {
    context.setStrokeColor(color.cgColor)
    context.setLineWidth(width)
    context.beginPath()
    context.move(to: a)
    context.addLine(to: b)
    context.strokePath()
  }
  /// `fill`: the plate's own face and type (an inverted tab: ink with paper type; the
  /// WATCH tab: the thrower's team colour).
  func text(
    _ word: String, at p: CGPoint, size: Double, color: UIColor, plate: Bool = false,
    outlined: Bool = false, fill: UIColor? = nil
  ) {
    let font =
      UIFont(name: "LondrinaSolid-Black", size: size) ?? UIFont.boldSystemFont(ofSize: size)
    var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    if outlined {
      attributes[.strokeColor] = skin.isDay ? ink : UIColor(skin.star)
      attributes[.strokeWidth] = -5
    }
    let s = (word as NSString).size(withAttributes: attributes)
    let rect = CGRect(x: p.x - s.width / 2, y: p.y - s.height / 2, width: s.width, height: s.height)
    if plate {
      let box = rect.insetBy(dx: -9, dy: -3)
      drop.setFill()
      UIBezierPath(roundedRect: box.offsetBy(dx: 2, dy: 3), cornerRadius: 4).fill()
      (fill ?? plateFace).setFill()
      let path = UIBezierPath(roundedRect: box, cornerRadius: 4)
      path.fill()
      (fill == nil ? type : ink).setStroke()
      path.lineWidth = 2
      path.stroke()
    }
    (word as NSString).draw(in: rect, withAttributes: attributes)
  }

  /// An end's number beside its footprint on the raise screen (the web's drawEndLabels):
  /// gold when lit (a drag past half way, or the allowed end's hint), grey when refused.
  /// A lying kubb that may be picked to raise next (engine 1.4.0): a dashed ink outline a
  /// little outside its drawn shape, on a paper halo so it reads on every ground.
  func pickOutline(_ outline: [CGPoint]) {
    guard outline.count >= 3 else { return }
    let c = CGPoint(
      x: outline.map(\.x).reduce(0, +) / CGFloat(outline.count), y: outline.map(\.y).reduce(0, +) / CGFloat(outline.count))
    let path = CGMutablePath()
    let grown = outline.map { p -> CGPoint in
      let dx = p.x - c.x, dy = p.y - c.y
      let l = max(1, hypot(dx, dy))
      return CGPoint(x: p.x + dx / l * 6, y: p.y + dy / l * 6)
    }
    path.addLines(between: grown)
    path.closeSubpath()
    context.saveGState()
    context.setLineJoin(.round)
    context.addPath(path)
    context.setStrokeColor(paper.cgColor)
    context.setLineWidth(5)
    context.strokePath()
    context.addPath(path)
    context.setStrokeColor(ink.cgColor)
    context.setLineWidth(2.5)
    context.setLineDash(phase: 0, lengths: [6, 4])
    context.strokePath()
    context.restoreGState()
  }

  func endLabel(_ e: RaiseEndPoint) {
    let r = RaiseTouch.numberR
    let p = e.label
    disk(CGPoint(x: p.x + 3, y: p.y + 3), r, drop)
    let fill = UIColor(!e.ok ? skin.endRefused : e.lit ? skin.endLit : skin.face)
    disk(p, r, fill)
    context.setStrokeColor(ink.cgColor)
    context.setLineWidth(3)
    context.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    // a scene's lit end is light: its number the skin's on-accent
    let number = e.ok && e.lit && !skin.isDay ? UIColor(skin.onAccent) : skin.isDay ? ink : UIColor(skin.ink)
    text(String(e.index + 1), at: CGPoint(x: p.x, y: p.y + 1), size: 22, color: number, plate: false)
  }
}

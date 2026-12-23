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

  func burst(_ b: HitBurst, at anchor: CGPoint) {
    let width = max(90, min(size.width, size.height) * 0.3)
    // the day's: an ink star round a yellow inside; a scene's its own (BURST)
    let ink = skin.isDay ? self.ink : UIColor(skin.star)
    let paper = skin.isDay ? self.paper : UIColor(skin.flash)
    let yellow = UIColor(skin.inner)
    let crownFill = UIColor(skin.crown)
    func polygon(_ points: [CGPoint], _ color: UIColor) {
      let path = UIBezierPath()
      path.move(to: points[0])
      for p in points.dropFirst() { path.addLine(to: p) }
      path.close()
      color.setFill()
      path.fill()
    }
    func star(_ word: String, age: Double, tip: CGPoint, w: Double, seed: UInt32) {
      guard age >= 0, age < 0.6 else { return }
      var state = seed
      func random() -> Double {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        return Double(state % 10000) / 10000
      }
      let c = CGPoint(x: tip.x - w * 0.42, y: tip.y - w * 0.5)
      if age < 2.0 / 30 {
        let r = w * (0.25 + 0.35 * age * 15)
        disk(tip, r, ink)
        disk(tip, r - max(2, w * 0.03), paper)
        for i in 0..<8 {
          let a = Double(i) * .pi / 4 + 0.2
          func ray(_ scale: Double) -> CGPoint {
            CGPoint(x: tip.x + cos(a) * r * scale, y: tip.y + sin(a) * r * scale)
          }
          line(ray(1.15), ray(1.6), ink, max(2, w * 0.03))
        }
      } else if age < 14.0 / 30 {
        let grow = min(1, 0.7 + 0.3 * (age - 2.0 / 30) / 0.06)
        let direction = atan2(tip.y - c.y, tip.x - c.x)
        var points = [tip]
        for i in 1..<22 {
          let a = direction + Double(i) * .pi / 11
          let r =
            w * 0.5 * grow * (i.isMultiple(of: 2) ? 0.86 + random() * 0.16 : 0.58 + random() * 0.08)
          points.append(CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r * 0.78))
        }
        let shadow = max(2, w * 0.035) * 1.6
        polygon(points.map { CGPoint(x: $0.x + shadow, y: $0.y + shadow) }, ink)
        polygon(points, ink)
        polygon(
          points.map { CGPoint(x: c.x + ($0.x - c.x) * 0.84, y: c.y + ($0.y - c.y) * 0.84) },
          b.kind == "king" ? UIColor(skin.kingInner) : yellow
        )
        text(word, at: c, size: w * 0.27 * grow, color: UIColor(skin.word), outlined: true)
        if b.kind == "king" {
          let by = c.y - w * 0.14
          let side = w * 0.14
          let h = side * 1.1
          let crown = [
            CGPoint(x: c.x - side, y: by), CGPoint(x: c.x - side, y: by - h),
            CGPoint(x: c.x - side / 2, y: by - h / 2), CGPoint(x: c.x, y: by - h * 1.1),
            CGPoint(x: c.x + side / 2, y: by - h / 2), CGPoint(x: c.x + side, y: by - h),
            CGPoint(x: c.x + side, y: by),
          ]
          polygon(crown, ink)
          polygon(
            crown.map {
              CGPoint(x: c.x + ($0.x - c.x) * 0.77, y: by - h * 0.40 + ($0.y - by + h * 0.4) * 0.77)
            }, crownFill)
        }
      } else {
        let k = (age - 14.0 / 30) * 7.5
        for i in 0..<9 {
          let a = random() * 2 * .pi
          let d = w * (0.25 + random() * 0.35) * (0.5 + k)
          let side = w * (0.05 + random() * 0.05) * (1 - k * 0.6)
          context.saveGState()
          context.translateBy(x: c.x + cos(a) * d, y: c.y + sin(a) * d * 0.8 + k * k * w * 0.25)
          context.rotate(by: random() * .pi + k * (random() - 0.5) * 6)
          let chip = skin.isDay ? (i.isMultiple(of: 3) ? ink : UIColor.brown) : UIColor(skin.chip[i % skin.chip.count])
          context.setFillColor(chip.cgColor)
          context.fill(CGRect(x: -side / 2, y: -side * 0.35, width: side, height: side * 0.7))
          context.restoreGState()
        }
      }
    }
    if b.kind == "double" {
      star("KLAK", age: b.age, tip: anchor, w: width * 0.82, seed: 11)
      star(
        "KLAK!", age: b.age - 0.1,
        tip: CGPoint(x: anchor.x + width * 0.5, y: anchor.y - width * 0.3), w: width * 0.82,
        seed: 23)
    } else {
      let king = b.kind == "king"
      if king && b.age < 2.0 / 30 {
        context.saveGState()
        // the day inverts the screen; a scene lights it a moment instead
        context.setBlendMode(skin.kingFlashInverts ? .difference : .plusLighter)
        context.setFillColor(skin.kingFlashInverts ? UIColor.white.cgColor : UIColor(skin.flash).withAlphaComponent(0.22).cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        context.restoreGState()
      }
      star(king ? gameText("KING!") : "TOK!", age: b.age, tip: anchor, w: width, seed: king ? 31 : 7)
    }
  }
}

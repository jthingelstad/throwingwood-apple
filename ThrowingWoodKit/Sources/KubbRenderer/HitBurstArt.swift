#if canImport(UIKit)
import KubbPitch
import UIKit

extension HitBurst {
  /// The comic burst where wood is hit: TOK!, KLAK KLAK! and the king's (the web's
  /// render/burst.js), on Kubb's pitch and on every mode's.
  @MainActor public func draw(in context: PitchCanvas, size: CGSize, camera: Camera, skin: SceneSkin) {
    guard let at = point(size: size, camera: camera) else { return }
    HitBurstArt(context: context, size: size, skin: skin, burst: self).draw(at: at)
  }
}

@MainActor private struct HitBurstArt {
  let context: PitchCanvas, size: CGSize, skin: SceneSkin, burst: HitBurst

  private func disk(_ p: CGPoint, _ r: CGFloat, _ paint: UIColor) {
    context.setFillColor(paint.cgColor)
    context.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
  }
  private func line(_ a: CGPoint, _ b: CGPoint, _ color: UIColor, _ width: Double) {
    context.setStrokeColor(color.cgColor)
    context.setLineWidth(width)
    context.beginPath()
    context.move(to: a)
    context.addLine(to: b)
    context.strokePath()
  }
  private func text(_ word: String, at p: CGPoint, size: Double) {
    // it grows as it comes: made at one size
    let made = 60.0
    let attributes: [NSAttributedString.Key: Any] = [
      .font: UIFont(name: "LondrinaSolid-Black", size: made) ?? UIFont.boldSystemFont(ofSize: made),
      .foregroundColor: UIColor(paint: skin.word),
      .strokeColor: UIColor(paint: skin.isDay ? skin.frame : skin.star), .strokeWidth: -5,
    ]
    let s = (word as NSString).size(withAttributes: attributes)
    context.saveGState()
    context.translateBy(x: p.x, y: p.y)
    context.scaleBy(x: size / made, y: size / made)
    context.words(word, at: CGPoint(x: -s.width / 2, y: -s.height / 2), attributes)
    context.restoreGState()
  }

  func draw(at anchor: CGPoint) {
    let b = burst
    let width = max(90, min(size.width, size.height) * 0.3)
    // the day's: an ink star round a yellow inside; a scene's its own (BURST)
    let ink = skin.isDay ? UIColor(paint: skin.frame) : UIColor(paint: skin.star)
    let paper = skin.isDay ? UIColor(paint: skin.face) : UIColor(paint: skin.flash)
    let yellow = UIColor(paint: skin.inner)
    let crownFill = UIColor(paint: skin.crown)
    func polygon(_ points: [CGPoint], _ color: UIColor) {
      let path = UIBezierPath()
      path.move(to: points[0])
      for p in points.dropFirst() { path.addLine(to: p) }
      path.close()
      context.fill(path, color)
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
          b.kind == "king" ? UIColor(paint: skin.kingInner) : yellow
        )
        text(word, at: c, size: w * 0.27 * grow)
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
          let chip = skin.isDay ? (i.isMultiple(of: 3) ? ink : UIColor.brown) : UIColor(paint: skin.chip[i % skin.chip.count])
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
        context.setFillColor(skin.kingFlashInverts ? UIColor.white.cgColor : UIColor(paint: skin.flash).withAlphaComponent(0.22).cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        context.restoreGState()
      }
      star(king ? gameText("KING!") : "TOK!", age: b.age, tip: anchor, w: width, seed: king ? 31 : 7)
    }
  }
}
#endif

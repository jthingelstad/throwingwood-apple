import KubbPitch
import KubbRenderer
import UIKit

/// The engine's prompts are the crank's; on the linear meter they read as its own motion.
func linearWords(_ prompt: String?) -> String? {
  switch prompt {
  case "WIND BACK": gameText("DRAW BACK")
  case "FLICK!": gameText("FLING!")
  case "CRANK DOWN": gameText("BACK TO MIDDLE")
  default: prompt.map(ScreenWords.shared.label)
  }
}

/// The engine's idle prompt as the timed throw reads it (the web trial's timedDial): its
/// WIND BACK is the clock's, so the meter says PULL, LET GO, TAP; the rest as each meter
/// words them.
func timedWords(_ prompt: String?, linear: Bool) -> String? {
  if prompt == "WIND BACK" { return TimedThrow.idlePrompt }
  return linear ? linearWords(prompt) : prompt.map(ScreenWords.shared.label)
}

extension PracticeHUD {
  /// The heads-up display's words (ThrowHud.swift; the web's throw-hud.js): white with a
  /// black outline and no plate, beside the knob away from the finger, laid out by
  /// `ThrowHud.wordsLayout` (the other side, or two smaller lines, where there is no room).
  func hudWords(
    _ g: LinearMeter, _ d: DialState, lines: [String], width: CGFloat, alpha: CGFloat, fill paint: UIColor = .white
  ) {
    guard alpha > 0 else { return }
    let scale = Self.textScale
    func font(_ size: CGFloat) -> UIFont {
      let s = (size * scale).rounded()
      return UIFont(name: "LondrinaSolid-Black", size: s) ?? .boldSystemFont(ofSize: s)
    }
    guard
      let w = ThrowHud.wordsLayout(
        g, d, lines: lines, width: width,
        measure: { text, size in (text as NSString).size(withAttributes: [.font: font(size)]).width })
    else { return }
    let f = font(w.size)
    // the web's 3.5 px stroke under the fill: strokeWidth is a percent of the font's size
    let outline: [NSAttributedString.Key: Any] = [
      .font: f, .strokeColor: UIColor.black, .strokeWidth: 3.5 / f.pointSize * 100,
    ]
    context.saveGState()
    context.setAlpha(alpha)
    context.setLineJoin(.round)
    for (i, text) in w.rows.enumerated() {
      // the thrower's colour is the first row's only (the prompt, or WATCH)
      let fill: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: i == 0 ? paint : UIColor.white]
      let s = (text as NSString).size(withAttributes: fill)
      let p = w.points[i]
      let origin = CGPoint(x: w.right ? p.x - s.width : p.x, y: p.y - s.height / 2)
      (text as NSString).draw(at: origin, withAttributes: outline)
      (text as NSString).draw(at: origin, withAttributes: fill)
    }
    context.restoreGState()
  }

  /// Words at a point (the foot line): white with a black outline, ending at `p` when
  /// `right`.
  func hudWords(_ text: String, at p: CGPoint, right: Bool, alpha: CGFloat, fill paint: UIColor = .white) {
    guard !text.isEmpty, alpha > 0 else { return }
    let size = (ThrowHud.tune.text * Self.textScale).rounded()
    let font = UIFont(name: "LondrinaSolid-Black", size: size) ?? .boldSystemFont(ofSize: size)
    let outline: [NSAttributedString.Key: Any] = [
      .font: font, .strokeColor: UIColor.black, .strokeWidth: 3.5 / size * 100,
    ]
    let fill: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: paint]
    let s = (text as NSString).size(withAttributes: fill)
    let origin = CGPoint(x: right ? p.x - s.width : p.x, y: p.y - s.height / 2)
    context.saveGState()
    context.setAlpha(alpha)
    context.setLineJoin(.round)
    (text as NSString).draw(at: origin, withAttributes: outline)
    (text as NSString).draw(at: origin, withAttributes: fill)
    context.restoreGState()
  }

}

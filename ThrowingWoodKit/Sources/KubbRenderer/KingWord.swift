#if canImport(UIKit)
import UIKit

// Toppling the king (web 3.1.29, KingMoment in the kit): the word KING! over the pitch and
// the picture's shake, for every board that draws a session's playback (the iPhone and
// iPad's BoardView, a mode's HandBoard, the TV's own match and the pitch display). The board keeps a
// `KingMoment.Clock`, syncs it each frame and asks for frames while it is `live`.

/// KING! in the verdict flag's style, larger: an ink box, paper letters, Londrina Solid,
/// tilted 3°, its centre 38% down the board. Not touchable and not read by VoiceOver.
@MainActor public final class KingWordView: UIView {
  private let label = UILabel()

  public init() {
    super.init(frame: .zero)
    isUserInteractionEnabled = false
    isAccessibilityElement = false
    accessibilityElementsHidden = true
    isHidden = true
    layer.cornerRadius = 8
    layer.borderWidth = 4
    layer.shadowOffset = CGSize(width: 6, height: 6)
    layer.shadowRadius = 0
    layer.shadowOpacity = 0.45
    label.text = KingMoment.word
    label.textAlignment = .center
    addSubview(label)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Shows the word at its pose on a board of `size` (hidden for nil), in the scene's ink
  /// and paper.
  public func show(_ pose: (scale: Double, opacity: Double, degrees: Double)?, in size: CGSize, skin: SceneSkin) {
    guard let pose, size.width > 0 else {
      if !isHidden { isHidden = true }
      return
    }
    let fontSize = CGFloat(KingMoment.fontSize(width: Double(size.width)))
    if label.font?.pointSize != fontSize {
      label.font = UIFont(name: "LondrinaSolid-Black", size: fontSize) ?? .systemFont(ofSize: fontSize, weight: .black)
      label.attributedText = NSAttributedString(
        string: KingMoment.word, attributes: [.kern: fontSize * 0.03, .font: label.font as Any])
    }
    let ink = UIColor(paint: skin.ink), paper = UIColor(paint: skin.paper)
    label.textColor = paper
    backgroundColor = ink
    layer.borderColor = ink.cgColor
    layer.shadowColor = UIColor(red: 22 / 255, green: 19 / 255, blue: 15 / 255, alpha: 1).cgColor
    let text = label.intrinsicContentSize
    // the web's padding: 6 above, 26 at the sides, 10 below, inside a 4 pt border
    let box = CGSize(width: text.width + 2 * (26 + 4), height: text.height + 6 + 10 + 2 * 4)
    transform = .identity
    bounds = CGRect(origin: .zero, size: box)
    label.frame = CGRect(x: 30, y: 10, width: text.width, height: text.height)
    center = CGPoint(x: size.width / 2, y: size.height * KingMoment.wordTop)
    transform = CGAffineTransform(rotationAngle: pose.degrees * .pi / 180).scaledBy(x: pose.scale, y: pose.scale)
    alpha = CGFloat(min(1, max(0, pose.opacity)))
    isHidden = false
  }
}

extension UIColor {
  fileprivate convenience init(paint p: SkinPaint) { self.init(red: p.r, green: p.g, blue: p.b, alpha: p.a) }
}

extension KingMoment.Clock {
  /// Draws `body` (the picture, not the controls over it) shaken as the moment says, about
  /// the board's centre, grown so no edge shows.
  public func shaken(_ ctx: CGContext, size: CGSize, now: Double, reduced: Bool, _ body: () -> Void) {
    guard let s = shake(now: now, reduced: reduced) else { return body() }
    ctx.saveGState()
    ctx.translateBy(x: size.width / 2 + s.x, y: size.height / 2 + s.y)
    ctx.scaleBy(x: s.scale, y: s.scale)
    ctx.translateBy(x: -size.width / 2, y: -size.height / 2)
    body()
    ctx.restoreGState()
  }
}
#endif

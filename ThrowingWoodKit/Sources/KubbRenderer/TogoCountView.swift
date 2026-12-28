#if canImport(UIKit)
import SwiftUI
import KubbPitch
import UIKit

/// The throw to go's 3, 2, 1 and GO over the pitch (the web's .togo-count): red numbers, a
/// green GO, inked round the edge. Each lands large and settles; under Reduce Motion it is
/// simply there. Not touchable; VoiceOver hears each one.
@MainActor public final class TogoCountView: UIView {
  private let ink = UILabel(), face = UILabel()
  private var shown: Int?

  public init() {
    super.init(frame: .zero)
    isUserInteractionEnabled = false
    isAccessibilityElement = false
    isHidden = true
    for label in [ink, face] {
      label.textAlignment = .center
      addSubview(label)
    }
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Shows `number` (0 is GO, nil nothing) on a board of `size`, `safeTop` from its top.
  /// `scale` is the TV's larger type.
  public func show(_ number: Int?, in size: CGSize, safeTop: CGFloat = 0, scale: CGFloat = 1, calm: Bool, skin: SceneSkin) {
    guard let number, size.width > 0 else {
      if shown != nil || !isHidden { (shown, isHidden) = (nil, true); layer.removeAllAnimations() }
      return
    }
    let low = size.height <= 520 * scale
    let type = (low ? 96 : 120) * scale, box = CGSize(width: 300 * scale, height: type * 1.2)
    let top = max(size.height * 0.42, safeTop + (low ? 222 : 322) * scale) - (low ? 48 : 60) * scale
    // (never past the bottom of a small board)
    let y = min(top, size.height - box.height)
    bounds = CGRect(origin: .zero, size: box)
    center = CGPoint(x: size.width / 2, y: y + box.height / 2)
    guard number != shown else { return }
    shown = number
    let text = number == 0 ? gameText("GO") : String(number)
    let font = UIFont(name: "LondrinaSolid-Black", size: type) ?? .systemFont(ofSize: type, weight: .black)
    // a stroke is drawn on both sides of the edge: the ink under it is twice as wide
    ink.attributedText = NSAttributedString(string: text, attributes: [
      .font: font, .foregroundColor: UIColor(paint: skin.ink), .strokeColor: UIColor(paint: skin.ink),
      .strokeWidth: -12 * scale / type * 100,
    ])
    face.attributedText = NSAttributedString(
      string: text, attributes: [.font: font, .foregroundColor: UIColor(number == 0 ? countGo : countNumbers)])
    (ink.frame, face.frame) = (bounds, bounds)
    isHidden = false
    UIAccessibility.post(notification: .announcement, argument: text)
    layer.removeAllAnimations()
    guard !calm else { return }
    let grow = CABasicAnimation(keyPath: "transform.scale"), fade = CABasicAnimation(keyPath: "opacity")
    (grow.fromValue, grow.toValue) = (number == 0 ? 1.12 : 1.5, 1)
    (fade.fromValue, fade.toValue) = (0.2, 1)
    for a in [grow, fade] {
      a.duration = 0.25
      a.timingFunction = CAMediaTimingFunction(name: .easeOut)
      layer.add(a, forKey: a.keyPath)
    }
  }
}
#endif

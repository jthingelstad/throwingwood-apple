#if canImport(UIKit) && !os(tvOS)
import GameController
import KubbPitch
import SwiftUI

/// What the player last played with, for the marks on the buttons (the web's `data-input` and
/// inputs.ts `glyph`): the keyboard's keys, a controller's buttons, or none with the mouse.
/// Only the Mac sets it.
@MainActor @Observable public final class InputMarks {
  public static let shared = InputMarks()
  public enum Kind: Equatable, Sendable { case keys, xbox, playStation, nintendo, plain }
  public enum Action: Sendable { case select, back, menu, view, moves, previous, next }

  public private(set) var kind: Kind?
  /// The slider a controller's D-pad turns: ARC, or the one beside it.
  public var arc = true
  /// The board under the marks draws its own (THROW).
  @ObservationIgnored public var changed: () -> Void = {}

  public func use(_ kind: Kind?) {
    guard self.kind != kind else { return }
    self.kind = kind
    changed()
  }

  public static func family(_ pad: GCController?) -> Kind {
    let name = "\(pad?.productCategory ?? "") \(pad?.vendorName ?? "")".lowercased()
    if name.contains("dualshock") || name.contains("dualsense") || name.contains("playstation") { return .playStation }
    if name.contains("switch") || name.contains("joy-con") || name.contains("nintendo") { return .nintendo }
    if name.contains("xbox") { return .xbox }
    return .plain
  }

  public func mark(_ action: Action) -> String? { kind.map { Self.mark(action, $0) } }
  /// THROW and SKIP: Space, or the bottom button.
  public var throwMark: String? { kind == .keys ? "Space" : mark(.select) }

  static func mark(_ action: Action, _ kind: Kind) -> String {
    let row: [String] = switch action {
    case .select: ["Enter", "A", "×", "B", "●"]
    case .back: ["Esc", "B", "○", "A", "▶"]
    case .menu: ["Esc", "☰", "☰", "+", "☰"]
    case .view: ["V", "Y", "△", "X", "▲"]
    case .moves: ["P", "X", "□", "Y", "■"]
    case .previous: ["PgUp", "LB", "L1", "L", "L"]
    case .next: ["PgDn", "RB", "R1", "R", "R"]
    }
    return switch kind {
    case .keys: row[0]
    case .xbox: row[1]
    case .playStation: row[2]
    case .nintendo: row[3]
    case .plain: row[4]
    }
  }
}

/// Tab and Shift-Tab, taken before the system's own focus has them.
@MainActor public enum KeyTab {
  public static func commands(_ action: Selector) -> [UIKeyCommand] {
    [UIKeyModifierFlags(), .shift].map { shift in
      let key = UIKeyCommand(input: "\t", modifierFlags: shift, action: action)
      key.wantsPriorityOverSystemBehavior = true
      return key
    }
  }
}

/// A key's or a button's mark (the web's `.focus-glyph`): paper on ink with a paper line and
/// an ink one round it, square for a key and round for a controller's button.
public struct InputMark: View {
  let action: InputMarks.Action?
  /// Nil: THROW's and SKIP's.
  public init(_ action: InputMarks.Action?) { self.action = action }
  public var body: some View {
    let marks = InputMarks.shared
    if let word = action.map({ marks.mark($0) }) ?? marks.throwMark {
      let shape = RoundedRectangle(cornerRadius: marks.kind == .keys ? 6 : 13)
      Text(verbatim: word).font(.system(size: marks.kind == .keys ? 14 : 16, weight: .heavy))
        .foregroundStyle(Color.setupPaper).lineLimit(1).fixedSize()
        .padding(.horizontal, 5).frame(minWidth: 26).frame(height: 26)
        .background(Color.setupInk, in: shape)
        .overlay(shape.strokeBorder(Color.setupPaper, lineWidth: 2))
        .padding(2)
        .background(Color.setupInk, in: RoundedRectangle(cornerRadius: marks.kind == .keys ? 8 : 15))
        .allowsHitTesting(false).accessibilityHidden(true)
        .dynamicTypeSize(.large)
    }
  }
}

/// Words on the button that Back presses, after its key.
public struct BackLabel: View {
  let words: String
  public init(_ words: String) { self.words = words }
  public var body: some View {
    HStack(spacing: 8) {
      InputMark(.back)
      Text(words)
    }
  }
}

extension View {
  /// The round MENU's key, at its top right corner.
  public func menuMark() -> some View { overlay { InputMark(.menu).offset(x: 20, y: -19) } }
  /// Back's key before the link that does the same, clear of the link's own line.
  func backMark() -> some View {
    HStack(spacing: 0) {
      InputMark(.back)
      self
    }
  }
  /// The camera's key beside MENU, where a wide window has room for it.
  public func viewMark(_ shown: Bool) -> some View {
    overlay(alignment: .leading) { if shown { ViewKey().fixedSize().offset(x: 68) } }
  }
}

/// The ring round the button that has the focus, and its key at the corner: ink with a light
/// line inside it, so that one or the other shows on yellow, on cream and on a dark scene.
@MainActor public final class ButtonRing {
  private let ink = CALayer(), light = CALayer()
  private let mark = UILabel()
  public init() {}

  public func show(_ on: Bool, in view: UIView) {
    guard on else {
      ink.removeFromSuperlayer()
      light.removeFromSuperlayer()
      mark.removeFromSuperview()
      return
    }
    ink.borderColor = UIColor(Color.setupInk).cgColor
    light.borderColor = UIColor(Color.setupPaper).cgColor
    (ink.borderWidth, light.borderWidth) = (3, 3)
    view.layer.addSublayer(ink)
    view.layer.addSublayer(light)
    mark.textAlignment = .center
    mark.textColor = UIColor(Color.setupPaper)
    mark.backgroundColor = UIColor(Color.setupInk)
    mark.layer.borderColor = UIColor(Color.setupPaper).cgColor
    mark.layer.borderWidth = 2
    mark.clipsToBounds = true
    mark.isAccessibilityElement = false
    view.addSubview(mark)
    place(in: view)
  }

  public func place(in view: UIView) {
    guard ink.superlayer != nil else { return }
    let bounds = view.bounds, round = min(bounds.height / 2, 12)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    light.frame = bounds.insetBy(dx: -3, dy: -3)
    light.cornerRadius = round + 3
    ink.frame = bounds.insetBy(dx: -6, dy: -6)
    ink.cornerRadius = round + 6
    CATransaction.commit()
    let marks = InputMarks.shared, keys = marks.kind == .keys
    mark.text = marks.mark(.select)
    mark.isHidden = mark.text == nil
    mark.font = .systemFont(ofSize: keys ? 14 : 16, weight: .heavy)
    mark.layer.cornerRadius = keys ? 6 : 13
    let width = max(26, mark.intrinsicContentSize.width + 14)
    mark.frame = CGRect(x: bounds.maxX - 4 - width / 2, y: bounds.minY - 11, width: width, height: 26)
    if let window = view.window {
      let edge = view.convert(mark.frame, to: window).maxX - window.bounds.width + 8
      if edge > 0 { mark.frame.origin.x -= edge }
    }
  }
}

/// The camera's key on a plate, "V  VIEW".
public struct ViewKey: View {
  public init() {}
  public var body: some View {
    if let key = InputMarks.shared.mark(.view) {
      Text(verbatim: key + "  " + LobbyWords.view).font(.setup(15).weight(.heavy))
        .foregroundStyle(Color.setupInk).fixedSize()
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Color.setupPaper, in: Capsule()).overlay(Capsule().strokeBorder(Color.setupInk, lineWidth: 2))
        .allowsHitTesting(false).accessibilityHidden(true).dynamicTypeSize(.large)
    }
  }
}
#elseif os(tvOS)
import SwiftUI
extension View {
  // The Siri Remote has no key to name.
  func backMark() -> some View { self }
  func viewMark(_ shown: Bool) -> some View { self }
}
#endif

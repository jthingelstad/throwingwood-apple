#if targetEnvironment(macCatalyst)
import KubbPitch
import KubbRenderer
import SwiftUI

/// What a key does where no pitch and no text field has the keyboard (INPUTS.md; the web's
/// `menuKeys`, inputs.ts).
enum MacKey {
  case left, right, up, down, tab, reverse, select, back, previous, next
  init?(_ code: UIKeyboardHIDUsage) {
    switch code {
    case .keyboardLeftArrow: self = .left
    case .keyboardRightArrow: self = .right
    case .keyboardUpArrow: self = .up
    case .keyboardDownArrow: self = .down
    case .keyboardReturnOrEnter, .keypadEnter, .keyboardSpacebar: self = .select
    case .keyboardEscape: self = .back
    case .keyboardPageUp: self = .previous
    case .keyboardPageDown: self = .next
    default: return nil
    }
  }
}

extension GameModel {
  /// Moves the focus, presses the button that has it, turns the tabs or goes back. On an open
  /// pitch only Tab, and a press of the button it chose. False: the key is not ours.
  @discardableResult func macKey(_ key: MacKey) -> Bool {
    guard error == nil, notice == nil, !mac.hasPresentation, !mac.showControls, mac.window?.isKeyWindow == true else { return false }
    InputMarks.shared.use(.keys)
    if mac.free() {
      switch key {
      case .tab: mac.stepFocus(1)
      case .reverse: mac.stepFocus(-1)
      case .select where mac.holds: mac.activate()
      default: return false
      }
      return true
    }
    switch key {
    case .left, .right:
      let by = key == .left ? -1 : 1
      if !mac.turnModes(dx: by, dy: 0) { mac.moveFocus(dx: by, dy: 0) }
    case .up: mac.moveFocus(dx: 0, dy: -1)
    case .down: mac.moveFocus(dx: 0, dy: 1)
    case .tab: mac.stepFocus(1)
    case .reverse: mac.stepFocus(-1)
    case .select: mac.activate()
    case .previous, .next: turnTab(key == .next ? 1 : -1)
    case .back:
      if emoteOpen { emoteOpen = false }
      else if canMacCommand(.back) { macCommand(.back) }
      else if screen == .home, homePath.isEmpty, shownTab != .play { showTab(.play) }
      else { return false }
    }
    return true
  }

  /// The home's tabs, round the end.
  func turnTab(_ by: Int) {
    guard screen == .home, macUnobstructed, !settingsOver, homePath.isEmpty,
      let index = homeTabs.firstIndex(of: shownTab) else { return }
    mac.resetFocus()
    showTab(homeTabs[(index + by + homeTabs.count) % homeTabs.count])
  }
}

/// Page Up and Page Down either side of the tabs (the web's `.lk-pill::before`): beside them
/// where the window has the room, else at their foot.
struct TabKeys: View {
  var body: some View {
    let marks = InputMarks.shared
    if let previous = marks.mark(.previous), let next = marks.mark(.next) {
      GeometryReader { g in
        let wide = (g.size.width + 2 * g.frame(in: .global).minX) >= 1280
        HStack {
          key(previous).alignmentGuide(.leading) { $0.width }.offset(x: wide ? -64 : 18)
          Spacer()
          key(next).offset(x: wide ? 64 : -18)
        }
        .frame(width: g.size.width, height: g.size.height).offset(y: wide ? 0 : 38)
      }
      .allowsHitTesting(false).accessibilityHidden(true)
    }
  }
  private func key(_ word: String) -> some View {
    let shape = RoundedRectangle(cornerRadius: 8)
    return Text(verbatim: word).font(.system(size: 14, weight: .heavy)).foregroundStyle(Color.woodInk).fixedSize()
      .padding(.horizontal, 9).padding(.vertical, 5)
      .background(Color.woodPaper, in: shape).overlay(shape.strokeBorder(Color.woodInk, lineWidth: 2))
      .background(shape.fill(Color.woodInk).offset(y: 2))
  }
}

/// The slider a controller's Left and Right turn, ringed (the web's `data-plan`).
struct PadPlan: ViewModifier {
  let arc: Bool
  func body(content: Content) -> some View {
    let marks = InputMarks.shared
    content.overlay {
      if let kind = marks.kind, kind != .keys, marks.arc == arc {
        RoundedRectangle(cornerRadius: 14).strokeBorder(Color(SkinStore.shared.skin.accent), lineWidth: 3)
          .padding(-5).allowsHitTesting(false)
      }
    }
  }
}
#endif

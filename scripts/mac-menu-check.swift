// Linked only into the local Debug smoke test. Use the app's own menu and window
// without desktop automation, an accessibility grant or access to other apps.
import AppKit

@objc(MacMenuCheck) @MainActor final class MacMenuCheck: NSObject {
  private var window: NSWindow? { NSApp.keyWindow ?? NSApp.windows.first { $0.canBecomeKey && $0.isVisible } }

  @objc func checkShortcuts() -> NSNumber {
    guard let bar = NSApp.mainMenu,
      let game = bar.items.first(where: { $0.title == "Game" })?.submenu else { return false }
    let keys = game.items.filter { !$0.isSeparatorItem }.map(\.keyEquivalent)
    return NSNumber(value: keys == ["b", "p", "1", "p", "g", "[", "t", "k"]
      && bar.items.contains { menu in
        menu.submenu?.items.contains { $0.keyEquivalent == "f" && $0.keyEquivalentModifierMask == [.control, .command] } == true
      })
  }

  @objc func settings() {
    guard let window, let menu = NSApp.mainMenu,
      let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, characters: ",", charactersIgnoringModifiers: ",", isARepeat: false,
        keyCode: 43) else { return }
    _ = menu.performKeyEquivalent(with: event)
  }

  @objc func activateGame() {
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }

  @objc func toggleIfActive() -> NSNumber {
    guard NSApp.isActive, let window else { return false }
    window.toggleFullScreen(nil)
    return true
  }

  /// An arrow key into this app's own window: -1 Left, 1 Right.
  @objc func arrow(_ by: NSNumber) {
    guard let window else { return }
    for down in [true, false] {
      guard let e = CGEvent(keyboardEventSource: nil, virtualKey: by.intValue < 0 ? 123 : 124, keyDown: down) else { return }
      e.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(window.windowNumber))
      guard let event = NSEvent(cgEvent: e) else { return }
      window.sendEvent(event)
    }
  }

  /// A scroll over the middle of the window, sent through AppKit as the trackpad's or a
  /// mouse's would be: `style` 0 a trackpad's two fingers scrolling right (pixels, in
  /// phases; the web's positive deltaX), 1 shift and a mouse's wheel down (lines), 2 a
  /// trackpad's two fingers scrolling down.
  @objc func scroll(_ style: NSNumber) {
    guard let window, let content = window.contentView else { return }
    let mid = NSPoint(x: content.bounds.midX, y: content.bounds.midY)
    let screen = window.convertPoint(toScreen: content.convert(mid, to: nil))
    let top = NSScreen.screens.first?.frame.maxY ?? 0
    let kind = style.intValue
    let steps = kind == 1 ? 3 : 8
    for i in 0..<steps {
      let line = kind == 1
      guard let e = CGEvent(scrollWheelEvent2Source: nil, units: line ? .line : .pixel, wheelCount: 2,
        wheel1: kind == 0 ? 0 : (line ? -1 : -12), wheel2: kind == 0 ? -12 : 0, wheel3: 0) else { return }
      e.location = CGPoint(x: screen.x, y: top - screen.y)
      if line {
        e.flags = .maskShift
      } else {
        e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        e.setIntegerValueField(.scrollWheelEventScrollPhase, value: i == 0 ? 1 : (i == steps - 1 ? 4 : 2))
      }
      e.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(window.windowNumber))
      e.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(window.windowNumber))
      guard let event = NSEvent(cgEvent: e) else { return }
      window.sendEvent(event)
    }
  }
}

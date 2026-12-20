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
}

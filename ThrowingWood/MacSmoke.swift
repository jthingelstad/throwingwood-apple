#if DEBUG && targetEnvironment(macCatalyst)
import KubbPitch
import KubbRenderer
import UIKit

/// Driven by scripts/mac-smoke.py with a dedicated bundle ID and a loopback account service.
@MainActor enum MacSmoke {
  private static func board(_ view: UIView) -> BoardView? {
    if let board = view as? BoardView { return board }
    for child in view.subviews { if let found = board(child) { return found } }
    return nil
  }

  static func check(_ model: GameModel) async {
    guard Bundle.main.bundleIdentifier == "com.throwingwood.app.mac-check",
      let folder = ProcessInfo.processInfo.environment["TW_MAC_SMOKE"] else { return }
    do {
      guard [PitchEndpoints.api, PitchEndpoints.site, PitchEndpoints.server, PitchEndpoints.game]
        .allSatisfy({ $0.host == "127.0.0.1" }) else { throw Failure.endpoints }
      try await Task.sleep(for: .seconds(5))
      guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
        model.homeWho == .out, model.error == nil else { throw Failure.home }
      func capture(_ name: String) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = UIGraphicsImageRenderer(bounds: window.bounds, format: format).pngData { _ in
          window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try data.write(to: URL(filePath: folder).appending(path: name + ".png"))
      }
      try capture("home")
      model.openAccount()
      try await Task.sleep(for: .milliseconds(650))
      guard case .signIn = model.accountSheet else { throw Failure.signIn }
      try capture("sign-in")
      let address = "player" + "@example.invalid"
      let api = model.account.api
      try await api.start(email: address, newsletter: false)
      let player = try await api.verify(email: address, code: "123456")
      model.account.signedIn(player)
      model.closeAccountSheet()
      await model.account.refresh()
      guard player.id == "fixture", model.account.account?.id == player.id, model.homeTabs.contains(.you),
        model.homeTabs.contains(.pitches), api.holdsSession else { throw Failure.account }
      model.showTab(.you)
      try await Task.sleep(for: .milliseconds(650))
      try capture("profile")
      model.showTab(.play)
      try await Task.sleep(for: .milliseconds(600))
      try capture("signed-in")
      try await model.account.signOut()
      guard model.homeWho == .out, !api.holdsSession else { throw Failure.signOut }
      model.openPractice()
      try await Task.sleep(for: .milliseconds(700))
      guard let view = board(window), view.isFirstResponder, model.pitch?.canAim == true else { throw Failure.board }
      try capture("practice")
      let time = CACurrentMediaTime()
      let power = time + TimedThrow.descentAt(back: 70, descent: TimedThrow.descent(for: model.timedThrowLevel))
      let release = power + 105 / TimedThrow.sweep(for: model.timedThrowLevel)
      guard view.desktopKey(.keyboardRightArrow, at: time),
        view.desktopKey(.keyboardSpacebar, at: time), model.throwStep == "power",
        view.desktopKey(.keyboardSpacebar, at: power), model.throwStep == "release",
        view.desktopKey(.keyboardSpacebar, at: release), model.throwStep == nil,
        model.pitch?.playing == true, model.error == nil else { throw Failure.throwing }
      try await Task.sleep(for: .milliseconds(200))
      try capture("flight")
      guard view.desktopKey(.keyboardEscape, at: CACurrentMediaTime()), model.screen == .practiceMenu
      else { throw Failure.menu }
      exit(0)
    } catch {
      print("Mac check failed at \(error)")
      exit(1)
    }
  }

  private enum Failure: Error { case endpoints, home, signIn, account, signOut, board, throwing, menu }
}
#endif

import KubbPitch
import KubbRenderer
import SwiftUI

/// Kubb: Throwing Wood for Apple TV: on a shared pitch the TV shows the match and the
/// players throw on their own phones; off one it plays practice and matches against the
/// computer with the remote (docs/TVOS.md).
@main
struct ThrowingWoodTVApp: App {
  @State private var model = DisplayModel()
  @Environment(\.scenePhase) private var phase
  var body: some Scene {
    WindowGroup {
      #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-TW4") {
        DevelopmentGameView(lag: TVLatency.stored ?? 0)
      } else {
        display
      }
      #else
      display
      #endif
    }
  }

  private var display: some View {
      DisplayRoot(model: model)
        .throwingWoodOpening(onHome: model.screen == .start)
        .onChange(of: model.account.language.effective, initial: true) { _, language in
          ScreenWords.shared.use(language)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)) { _ in
          model.account.language.systemChanged()
        }
        .onChange(of: phase, initial: true) { _, phase in
          if phase == .active {
            model.account.language.systemChanged()
            Task { await model.modes.refresh(); await model.modes.history(api: model.account.api) { model.account.account?.id } }
          }
          model.phase(phase)
        }
        .onChange(of: model.account.account?.id) { _, _ in
          Task { await model.modes.history(api: model.account.api) { model.account.account?.id } }
        }
  }
}

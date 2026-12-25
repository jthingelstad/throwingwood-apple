import KubbPitch
import KubbRenderer
import SwiftUI

/// Kubb: Throwing Wood for Apple TV: it opens on a pitch, whose code the room scans to play
/// from their phones; and it plays practice and games against the computer with the remote
/// (docs/TVOS.md).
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
        .onChange(of: model.language.effective, initial: true) { _, language in
          ScreenWords.shared.use(language)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)) { _ in
          model.language.systemChanged()
        }
        .onChange(of: phase, initial: true) { _, phase in
          if phase == .active {
            model.language.systemChanged()
            Task { await model.modes.refresh() }
          }
          model.phase(phase)
        }
        // before 4.0 this TV could be signed in; it no longer asks who anybody is
        .task { await DisplayModel.forgetAccount() }
  }
}

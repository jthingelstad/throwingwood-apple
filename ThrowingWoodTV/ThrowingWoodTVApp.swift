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
      DisplayRoot(model: model)
        .throwingWoodOpening(onHome: model.screen == .start)
        .onChange(of: phase, initial: true) { _, phase in model.phase(phase) }
    }
  }
}

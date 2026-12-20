import SwiftUI

@main
struct ThrowingWoodApp: App {
  /// The APNs token for Watch a pitch's alerts (PushAlerts.swift).
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  var body: some Scene {
    WindowGroup {
      GameView()
    }
    #if targetEnvironment(macCatalyst)
    .commands { MacGameCommands() }
    #endif
  }
}

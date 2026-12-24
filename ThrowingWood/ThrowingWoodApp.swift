import KubbPitch
import KubbRenderer
import SwiftUI
import UIKit

@main
struct ThrowingWoodApp: App {
  /// The APNs token for Watch a pitch's alerts (PushAlerts.swift).
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  init() {
    // the device the api and the pitch are told (AppleDevice): the iPhone build on an
    // iPad says ipados, on a Mac mac; Mac Catalyst is the Mac app by its build
    #if !targetEnvironment(macCatalyst)
      if ProcessInfo.processInfo.isiOSAppOnMac {
        AppleDevice.current = .mac
      } else if UIDevice.current.userInterfaceIdiom == .pad {
        AppleDevice.current = .ipados
      }
    #endif
  }
  var body: some Scene {
    WindowGroup {
      #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-TW4") {
        DevelopmentGameView()
      } else {
        GameView()
      }
      #else
      GameView()
      #endif
    }
    #if targetEnvironment(macCatalyst)
    .commands { MacGameCommands() }
    #endif
  }
}

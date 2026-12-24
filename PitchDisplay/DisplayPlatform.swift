import KubbPitch
import SwiftUI

// The pitch display is built into two apps (docs/TVOS.md; docs/ONLINE.md "An iPad as
// the pitch display"): the Apple TV app, where it is the whole app and the remote drives it,
// and the iPhone and iPad app, where an iPad opens it from Play online and a finger drives
// it. This file is what differs between the two; everything else in this folder is shared.

/// The device the pitch display runs on: its name in the words, and its counts.
enum DisplayDevice {
  #if os(tvOS)
    static let isTV = true
    /// "Start a pitch for this TV", "The TV throws for the bots."
    static let word = "TV"
    /// "Update it in the App Store on this Apple TV."
    static let full = "Apple TV"
  #elseif targetEnvironment(macCatalyst)
    static let isTV = false
    static let word = "Mac"
    static let full = "Mac"
  #else
    static let isTV = false
    static let word = "iPad"
    static let full = "iPad"
  #endif

  /// The screens (docs/ANALYTICS.md): the TV's own, or the iPad display's. A match on the
  /// display's pitch starts and finishes under the shared names every client counts
  /// (match_started_online, match_finished_online; the web's docs/ANALYTICS.md), so one
  /// dashboard adds them up; the screens and the platform say where it was. The other
  /// actions (pitch_hosted, play_again, computer_added, attract_started, kiosk_joined) are
  /// the same names on both, told apart by the platform.
  static let startScreen: CountedScreen = isTV ? .tvStart : .displayStart
  static let lobbyScreen: CountedScreen = isTV ? .tvLobby : .displayLobby
  static let matchScreen: CountedScreen = isTV ? .tvMatch : .displayMatch
  static let matchStarted: CountedAction = .matchStartedOnline
  static let matchFinished: CountedAction = .matchFinishedOnline
}

#if os(tvOS)
  extension View {
    /// The remote moves within this before it leaves it.
    func remoteSection() -> some View { focusSection() }
    func remoteFocusScope(_ namespace: Namespace.ID) -> some View { focusScope(namespace) }
    func remoteDefaultFocus(in namespace: Namespace.ID) -> some View { prefersDefaultFocus(true, in: namespace) }
    func onRemoteExit(_ action: @escaping () -> Void) -> some View { onExitCommand(perform: action) }
    /// Menu does this while it is set; nil leaves Menu to the system (the app's start).
    func onRemoteExitIf(_ action: (() -> Void)?) -> some View { onExitCommand(perform: action) }
    func onRemotePlayPause(_ action: @escaping () -> Void) -> some View { onPlayPauseCommand(perform: action) }
    func onRemoteMove(_ action: @escaping () -> Void) -> some View { onMoveCommand { _ in action() } }
    /// The screens are drawn for the TV's 1920 by 1080 points: as they are.
    func displayScaled() -> some View { self }
  }
#else
  extension View {
    // an iPad has no remote: a finger presses the buttons themselves
    func remoteSection() -> some View { self }
    func remoteFocusScope(_ namespace: Namespace.ID) -> some View { self }
    func remoteDefaultFocus(in namespace: Namespace.ID) -> some View { self }
    func onRemoteExit(_ action: @escaping () -> Void) -> some View { self }
    func onRemoteExitIf(_ action: (() -> Void)?) -> some View { self }
    func onRemotePlayPause(_ action: @escaping () -> Void) -> some View { self }
    func onRemoteMove(_ action: @escaping () -> Void) -> some View { self }
    /// The TV's screens, drawn for 1920 by 1080 points, scaled whole to the iPad's window
    /// (`DisplayScale`), so the iPad shows the TV's layout, words and proportions.
    func displayScaled() -> some View { modifier(DisplayScale()) }
  }

  /// Lays its content out at the TV's size, at least 1920 by 1080 points and the window's
  /// shape, then scales it down to the window: on a 13-inch iPad on its side about 0.71,
  /// on an iPad mini 0.59 (the TV's 30 pt words at 18 to 21 pt). Upright the scale is the
  /// width's, and the screens have the extra height under them.
  struct DisplayScale: ViewModifier {
    static let design = CGSize(width: 1920, height: 1080)
    static func scale(_ size: CGSize) -> CGFloat {
      guard size.width > 0, size.height > 0 else { return 1 }
      return min(size.width / design.width, size.height / design.height)
    }
    func body(content: Content) -> some View {
      GeometryReader { g in
        let s = Self.scale(g.size)
        content
          .frame(width: g.size.width / s, height: g.size.height / s)
          .scaleEffect(s, anchor: .topLeading)
          .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
      }
    }
  }
#endif

#if !os(tvOS)
  /// The pitch display on an iPad, over the game (GameView): the TV's root, told the app's
  /// phase as the TV app tells it.
  struct DisplayHost: View {
    let model: DisplayModel
    @Environment(\.scenePhase) private var phase
    var body: some View {
      DisplayRoot(model: model)
        .onChange(of: phase, initial: true) { _, phase in model.phase(phase) }
    }
  }
#endif

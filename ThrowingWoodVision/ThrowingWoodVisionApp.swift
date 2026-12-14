import KubbPitch
import KubbRenderer
import SwiftUI

@main
struct ThrowingWoodVisionApp: App {
  @State private var game = Game()

  var body: some SwiftUI.Scene {
    WindowGroup(id: "home") {
      Navigator(game: game) { nav in
        HomeView(game: game, enter: nav.enter, inspectSet: nav.inspectSet)
          .throwingWoodOpening(onHome: game.kind == nil && !game.canResume)
          .onAppear { AppCounter.shared.count(.screen(.visionHome)) }
      }
    }
    .windowResizability(.contentSize)
    // Home is what opens when nothing else is: a launch never comes back to a lone table or set
    .defaultLaunchBehavior(.presented)

    WindowGroup(id: "table") {
      Navigator(game: game) { nav in
        TabletopView(game: game, switchPlace: nav.switchPlace, goHome: nav.goHome)
          .onAppear { game.count(.visionTabletop) }
          .onDisappear { nav.closed(.table) }
      }
    }
    .windowStyle(.volumetric)
    .defaultSize(width: 0.72, height: 0.42, depth: 0.95, in: .meters)
    .restorationBehavior(.disabled)

    ImmersiveSpace(id: "life") {
      Navigator(game: game) { nav in
        LifeSizeView(game: game, switchPlace: nav.switchPlace, goHome: nav.goHome)
          .onAppear { game.count(.visionLifeSize) }
          .onDisappear { nav.closed(.life) }
      }
    }
    .immersionStyle(selection: .constant(.mixed), in: .mixed)

    WindowGroup(id: "set", for: String.self) { $scene in
      SetInspectorView(scene: scene ?? "day")
        .onAppear { AppCounter.shared.count(.screen(.visionSetInspector)) }
    }
    .windowStyle(.volumetric)
    .defaultSize(width: 0.8, height: 0.5, depth: 0.4, in: .meters)
    .restorationBehavior(.disabled)
    // beside Home, never on top of its buttons
    .defaultWindowPlacement { _, context in
      if let home = context.windows.first(where: { $0.id == "home" }) { return WindowPlacement(.trailing(home)) }
      return WindowPlacement()
    }
  }
}

/// Moves between home, the table and life size. One presentation of a match is open at a time.
struct Nav {
  let enter: () -> Void
  let switchPlace: () -> Void
  let goHome: () -> Void
  let inspectSet: (String) -> Void
  /// A presentation the system closed (the Digital Crown, a window's close button): home again.
  let closed: (Game.Place) -> Void
}

struct Navigator<Content: View>: View {
  let game: Game
  @ViewBuilder let content: (Nav) -> Content
  @Environment(\.openWindow) private var openWindow
  @Environment(\.dismissWindow) private var dismissWindow
  @Environment(\.openImmersiveSpace) private var openSpace
  @Environment(\.dismissImmersiveSpace) private var dismissSpace

  var body: some View { content(Nav(enter: enter, switchPlace: switchPlace, goHome: goHome, inspectSet: inspectSet, closed: closed)) }

  /// Into a match or a practice: at life size, the table if the space cannot open.
  func enter() {
    guard game.kind != nil else { return }
    Task { @MainActor in
      game.place = .life
      if case .opened = await openSpace(id: "life") {
        dismissWindow(id: "home")
      } else {
        game.place = .table
        openWindow(id: "table")
        dismissWindow(id: "home")
      }
    }
  }

  func switchPlace() {
    Task { @MainActor in
      if game.place == .life {
        game.place = .table
        openWindow(id: "table")
        await dismissSpace()
      } else {
        game.place = .life
        if case .opened = await openSpace(id: "life") {
          dismissWindow(id: "table")
        } else {
          game.place = .table
        }
      }
    }
  }

  func goHome() {
    Task { @MainActor in
      let wasLife = game.place == .life
      game.leave()
      openWindow(id: "home")
      if wasLife { await dismissSpace() } else { dismissWindow(id: "table") }
    }
  }

  func closed(_ place: Game.Place) {
    // switching sets the new place first, and going home leaves the match first
    guard game.kind != nil, game.place == place else { return }
    game.leave()
    openWindow(id: "home")
  }

  func inspectSet(_ scene: String) {
    openWindow(id: "set", value: scene)
  }
}

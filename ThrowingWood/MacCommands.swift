#if targetEnvironment(macCatalyst)
import KubbPitch
import SwiftUI

/// Keep commands scoped to the front game window. The system owns View > Enter Full Screen,
/// the standard editing commands and the menu bar's reveal in full screen.
struct MacGameCommands: Commands {
  @FocusedValue(GameModel.self) private var game

  var body: some Commands {
    CommandGroup(replacing: .appSettings) {
      Button(gameText("Settings…")) { game?.macCommand(.settings) }
        .keyboardShortcut(",", modifiers: .command)
        .disabled(game?.canMacCommand(.settings) != true)
    }
    CommandMenu(gameText("Game")) {
      Button(gameText("Play Backyard")) { game?.macCommand(.play) }
        .keyboardShortcut("b", modifiers: .command)
        .disabled(game?.canMacCommand(.play) != true)
      Button(gameText("Practice")) { game?.macCommand(.practice) }
        .keyboardShortcut("p", modifiers: [.command, .shift])
        .disabled(game?.canMacCommand(.practice) != true)
      Button(gameText("Pitches")) { game?.macCommand(.pitches) }
        .keyboardShortcut("1", modifiers: .command)
        .disabled(game?.canMacCommand(.pitches) != true)
      Divider()
      Button(game?.atPitchMenu == true ? gameText("Resume") : gameText("Game Menu")) { game?.macCommand(.menu) }
        .keyboardShortcut("p", modifiers: .command)
        .disabled(game?.canMacCommand(.menu) != true)
      Button(gameText("Score Sheet")) { game?.macCommand(.score) }
        .keyboardShortcut("g", modifiers: [.command, .shift])
        .disabled(game?.canMacCommand(.score) != true)
      Button(gameText("Back")) { game?.macCommand(.back) }
        .keyboardShortcut("[", modifiers: .command)
        .disabled(game?.canMacCommand(.back) != true)
      Divider()
      Button(gameText("How to Throw")) { game?.macCommand(.howTo) }
        .keyboardShortcut("t", modifiers: [.command, .shift])
        .disabled(game?.canMacCommand(.howTo) != true)
      Button(gameText("Controls & Timing…")) { game?.macCommand(.controls) }
        .keyboardShortcut("k", modifiers: .command)
        .disabled(game?.canMacCommand(.controls) != true)
    }
    // the app has no help book: the system's own Help item would open nothing
    CommandGroup(replacing: .help) {
      Button(gameText("Throwing Wood Support")) {
        UIApplication.shared.open(PitchEndpoints.productionSite.appending(path: "support/"))
      }
    }
  }
}

enum MacCommand { case settings, play, practice, pitches, menu, score, back, howTo, controls }

extension GameModel {
  var atPitchMenu: Bool { screen == .menu || screen == .practiceMenu }
  var onPitch: Bool { screen == .match || screen == .practice }
  var macUnobstructed: Bool {
    // PitchSession is not observable. Re-evaluate the menu and controller hints
    // when a throw finishes or the server hands the turn to this player.
    _ = (revision, onlineRevision, playing)
    return modeLaunch == nil && pitch != nil && error == nil && notice == nil && accountSheet == nil && display == nil &&
      replayRefusal == nil && !replayLoading && update != .updateToKeepPlaying && online?.versionCard == nil &&
      !emoteOpen && !mac.showControls && mac.layers.isEmpty && !mac.hasPresentation
  }

  func canMacCommand(_ command: MacCommand) -> Bool {
    if command == .back, mac.showControls || !mac.layers.isEmpty { return !mac.hasPresentation }
    guard macUnobstructed else { return false }
    let home = screen == .home && homePath.isEmpty && !settingsOver
    let live = onPitch && pitch?.handoff == nil && pitch?.need?.winner == nil
    switch command {
    case .play, .practice: return home
    case .pitches: return home // Games stands there in a mode
    case .controls: return home || atPitchMenu || live || (screen == .home && settingsOver) || screen == .settings
    case .settings, .howTo: return home || atPitchMenu || live
    case .score: return screen == .menu || (live && screen == .match)
    case .menu: return live || atPitchMenu
    case .back:
      return atPitchMenu || live || (screen == .home && !home) || screen == .options ||
        screen == .settings || screen == .sheet || screen == .howTo
    }
  }

  func macCommand(_ command: MacCommand) {
    guard canMacCommand(command) else { return }
    mac.resetFocus()
    switch command {
    case .settings: openSettings()
    case .play: playBackyard()
    case .practice: openPractice()
    case .pitches: showTab(.pitches)
    case .score: showSheet()
    case .howTo:
      if pitch?.engine.minor == "4.1" {
        // over the pause menu, so a match waits and a practice opens again after the lesson
        if screen == .match { screen = .menu }
        if screen == .practice { screen = .practiceMenu }
        openHowTo()
      } else {
        howToReturn = screen
        screen = .howTo
      }
    case .controls:
      mac.showControls = true
    case .menu, .back:
      if mac.showControls { mac.showControls = false; return }
      if let top = mac.layers.last { top.dismiss(); return }
      switch screen {
      case .practice: screen = .practiceMenu
      case .match: screen = .menu
      case .practiceMenu: screen = .practice
      case .menu: if askingResign { askingResign = false } else { screen = .match }
      case .home:
        if !homePath.isEmpty { popPage() } else { closeSettingsOver() }
      case .options: home()
      case .howTo: screen = howToReturn
      case .settings: screen = settingsReturn
      case .sheet: screen = sheetReturn
      default: break
      }
    }
  }
}
#endif

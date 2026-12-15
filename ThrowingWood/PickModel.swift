import Foundation
import KubbPitch
import KubbRenderer

/// What Pick a pitch asks of the model (3.0 polish; PickAPitch.swift).
extension GameModel {
  /// A page over the tabs: pushed when the home is the screen, else the home first. Your
  /// profile and the emotes' shop are tabs while those tabs show (You, the Locker): the
  /// tab is chosen instead, as the web's `go` does.
  func push(_ page: HomePage) {
    if screen != .home { screen = .home }
    switch page {
    case .profile where homeTabs.contains(.you): showTab(.you)
    case .emotes where homeTabs.contains(.locker): showTab(.locker)
    default: homePath.append(page)
    }
  }
  func popPage() {
    if !homePath.isEmpty { homePath.removeLast() }
  }
  /// Settings' back: over the tab it closes (the bars never left); pushed as a page, it
  /// pops.
  func closeSettingsOver() {
    if homePath.last == .settings { return popPage() }
    settingsOver = false
  }

  /// The house pitches' names, the newest engine's (`pitch.houseNames`).
  var houseNames: [String: String] {
    guard let engine = pitch?.names.engine else { return [:] }
    return PitchNaming.houseNames(engine)
  }

  /// A tag typed in the field: its page (a player, a pitch's card or a game).
  func openTag(_ tag: String) { push(.tag(tag)) }

  /// JOIN or WATCH on a row (a house pitch's row joins at once): the pitch by its code.
  func joinRow(_ row: PitchRow, watch: Bool) {
    guard let link = PitchLink(row.code) else {
      screen = .invalidLink
      return
    }
    homePath = []
    join(watch ? link.observing(true) : link)
  }

  /// The Backyard row: its lobby (you and the bots, the scene at the top).
  func openBackyard() {
    leaveOnline()  // a dead link's row: off the pitch first
    homePath = []
    screen = .options
  }
  /// PLAY on the Backyard row: the kept match carried on, else a new one as chosen.
  func playBackyard() {
    leaveOnline()
    homePath = []
    perform {
      if let pitch, let text = try save.read(), !PitchSession.isKidMatch(text), try resumeKept(text, on: pitch) {
        screen = .match
      } else {
        start()
      }
    }
  }
}

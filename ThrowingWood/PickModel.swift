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

  /// The player's own Backyard, kept with Home's answer.
  func loadBackyard() async {
    let player = account.signedIn && socialOn(.accounts) ? account.player?.id : nil
    if backyardPlayer != player { (ownBackyard, backyardPlayer) = (nil, player) }
    guard player != nil else { return }
    let found = try? await account.api.backyard()
    // a Backyard once known stays through a call that failed
    if account.player?.id == player, let found { ownBackyard = found }
  }

  /// Settings' Hide my Backyard: off everybody's list, only its link brings people.
  func hideBackyard(_ hidden: Bool) async throws {
    let player = account.player?.id
    let now = try await account.api.hideBackyard(hidden)
    if account.player?.id == player, let now { ownBackyard = now }
  }

  /// INVITE and Play a friend: onto the player's own Backyard, to play the mode picked, with
  /// its link ready to send. An account with none makes a pitch; a guest is asked to sign in there.
  func inviteToBackyard() {
    guard let code = ownBackyard?.code, let link = PitchLink(code) else { return startPitch(friend: true) }
    homePath = []
    making = nil
    join(link)
    coming = Coming(games: pickedGames, invite: true)
  }

  /// The Backyard row: its lobby (you and the bots, the scene at the top).
  func openBackyard() {
    leaveOnline()  // a dead link's row: off the pitch first
    homePath = []
    askKept()
    screen = .options
  }
  /// PLAY on the Backyard row: the kept match's card, else a new one as chosen. A button that
  /// says Resume (`leftGame`) has answered the card already: the match goes on.
  func playBackyard() {
    leaveOnline()
    homePath = []
    askKept()
    if keptWaits, !leftGame { screen = .options; return }
    keptWaits = false
    perform {
      // one that is over goes straight to its winner card
      if let pitch, let text = try save.read(), !PitchSession.isKidMatch(text), try resumeKept(text, on: pitch) {
        screen = .match
      } else {
        start()
      }
    }
  }
}

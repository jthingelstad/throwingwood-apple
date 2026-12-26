import KubbPitch
import KubbRenderer
import SwiftUI
import UIKit

// Telling the player to update (the owner, 2026-11-28: "make sure that Throwing Wood is
// able to push users to update so we can push old Kubb Engines out ASAP"): what
// /versions.json says (UpdateCheck, KubbPitch), taught on the surface where it matters, in
// three calm states (docs/ONLINE.md "Telling a player to update"):
//
// - an update is available: a quiet line on Home and on Pitches, with UPDATE; it never
//   stands in the way of play;
// - update to play online: PLAY ONLINE opens one card that says why, with UPDATE and HOME;
//   the computer and practice play on;
// - update to keep playing (only if the owner sets it, off by default): one card on
//   launch with UPDATE and nothing else.
//
// UPDATE opens the app's App Store page.

extension GameModel {
  /// Asks the site, when it is time to (at launch, on returning to the app and on PLAY
  /// ONLINE; UpdateCheck keeps to a few asks a day), and shows what it says. Quiet on
  /// every failure: what was shown stays.
  func checkForUpdate() {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = Self.reviewUpdate {
        update = review
        settings = updates.settings
        return
      }
    #endif
    update = updates.state
    settings = updates.settings
    // and the served name words, on the same few asks a day (NamesWordsCheck)
    Task { await NamesWordsCheck.shared.ask() }
    // and the served look, kept for the next launch (LookCheck)
    Task { await LookCheck.shared.ask() }
    // and the served badge list (BadgeCheck)
    Task { await BadgeDefs.check.ask() }
    Task { [weak self] in
      guard let self else { return }
      await updates.ask()
      update = updates.state
      if settings != updates.settings { settings = updates.settings }
      askForFirstSettings()
    }
  }

  /// No file was ever read (a first launch with no network): Sign in is not on Home until
  /// one is, so the app goes on asking, ever more slowly, instead of waiting for a return.
  private func askForFirstSettings() {
    guard updates.settings == nil, firstSettings == nil else { return }
    firstSettings = Task { [weak self] in
      var failures = 0
      while self?.updates.settings == nil {
        guard (try? await Task.sleep(for: .seconds(UpdateCheck.firstWait(failures)))) != nil else { break }
        await self?.updates.ask()
        failures += 1
      }
      guard let self else { return }
      firstSettings = nil
      update = updates.state
      if settings != updates.settings { settings = updates.settings }
    }
  }

  /// The app's App Store page.
  func openAppStore() {
    UIApplication.shared.open(PitchConfiguration.appStore)
  }

  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    /// The review pictures' state (`UPDATE_REVIEW`: available, online or keep), with no ask.
    static var reviewUpdate: UpdateState? {
      switch ProcessInfo.processInfo.environment["UPDATE_REVIEW"] {
      case "available": .available
      case "online": .updateToPlayOnline
      case "keep": .updateToKeepPlaying
      default: nil
      }
    }
  #endif
}

/// UPDATE: the one way to the App Store, plain or (where it is the card's way on) go.
struct UpdateButton: View {
  let model: GameModel
  var accent = false
  var body: some View {
    Button(UpdateWords.button, action: model.openAppStore)
      .buttonStyle(WoodButton(accent: accent, side: accent ? 14 : 10))
      .accessibilityHint(UpdateWords.hint)
  }
}

/// PLAY's notices, the first screen's: a newer version in the App Store and the site's
/// announcement, on one card above the shown mode's (a phone) or under the hello (wide).
/// Nothing to say, nothing there.
struct HomeNotices: View {
  let model: GameModel
  let wide: Bool
  var body: some View {
    let update = model.update == .available
    if update || model.announcement != nil {
      VStack(alignment: .leading, spacing: 6) {
        if update { HomeUpdateLine(model: model) }
        if let text = model.announcement { HomeAnnouncementLine(model: model, text: text) }
      }
      .modifier(HomeCard(wide: wide))
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("home-notices")
    }
  }
}

/// A quiet line on Home and under Pick a pitch's head: the words in the muted body type,
/// UPDATE plain beside them.
struct HomeUpdateLine: View {
  let model: GameModel
  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 10) {
        words
        Spacer(minLength: 0)
        UpdateButton(model: model).fixedSize()
      }
      VStack(alignment: .leading, spacing: 8) {
        words
        UpdateButton(model: model)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .accessibilityElement(children: .contain)
  }
  private var words: some View {
    Text(UpdateWords.available)
      .font(bodyFont(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// Home's announcement (versions.json's `announcement`, the web's docs/VERSIONS.md): one
/// plain line in the update line's quiet place, with a close that hides that exact text on
/// this device for good. Shown verbatim: no Markdown, no links.
struct HomeAnnouncementLine: View {
  let model: GameModel
  let text: String
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      Text(verbatim: text)
        .font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      Button(action: model.closeAnnouncement) {
        Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
          .frame(minWidth: 48, minHeight: 48)
          .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain).foregroundStyle(Color.woodMuted)
      .accessibilityLabel(UpdateWords.closeAnnouncement)
      .accessibilityIdentifier("close-announcement")
    }
    .accessibilityElement(children: .contain)
  }
}

/// The card in place of online play, for a build older than the oldest that plays online.
struct UpdateOnlineRows: View {
  var body: some View {
    Text(UpdateWords.onlineTitle).cardTitle()
    Text(UpdateWords.onlineText).fixedSize(horizontal: false, vertical: true)
      .onAppear { AppCounter.shared.count(.action(.updateRequiredShown)) }
  }
}

/// The one card on launch, for a build older than the oldest supported at all: UPDATE and
/// nothing else.
struct UpdateKeepCard: View {
  let model: GameModel
  var body: some View {
    CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: 12) {
        Text(UpdateWords.keepTitle).cardTitle()
        Text(UpdateWords.keepText).fixedSize(horizontal: false, vertical: true)
          .onAppear { AppCounter.shared.count(.action(.updateRequiredShown)) }
      }
    } buttons: {
      ButtonRow {
        EmptyView()
      } trailing: {
        UpdateButton(model: model, accent: true)
      }
    }
  }
}

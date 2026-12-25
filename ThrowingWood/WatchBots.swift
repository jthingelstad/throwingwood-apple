import KubbPitch
import KubbRenderer
import SwiftUI

/// Watch bots, Kubb's third tile on Home (the web's /p/<code>?watch=1): the bots play each
/// other on the match's own screen, in the wide view or the thrower's, match after match.
/// It pays nothing, earns no badge and stays on the device (the web also sends each match,
/// as nobody's).
extension GameModel {
  func watchBots() {
    guard let offline else { return }
    perform {
      feedback.silence()
      let match = try BotsMatch(selections: selections, appVersion: Self.version, catalog: offline.catalog)
      feedback.attach(match.board)
      try match.play()
      #if targetEnvironment(simulator)
        // the end card's tests: the first match is given up after a few throws
        if ProcessInfo.processInfo.environment["BOTS_REVIEW"] == "over" { try match.reviewOver() }
      #endif
      bots = match
      screen = .match
      count(.watchStarted)
    }
  }

  /// The screens the bots play on under; any other leaves them.
  func leaveBots() {
    switch screen {
    case .match, .menu, .sheet, .settings, .report, .howTo: return
    default:
      feedback.silence()
      closeBots()
    }
  }

  /// Their board goes: they are left, or a shared match opens in their place.
  func closeBots() {
    bots?.close()
    bots = nil
  }
}

/// WIDE VIEW or THROWER'S VIEW, by the view it changes to (the web's watch-view.js), for
/// anyone who watches: the bots, or a match on a pitch. None where the pitch has no room
/// for the wide one.
struct WatchViewButton: View {
  /// `wide`: the view shown (`PitchSession.wideOn`, which nothing observes).
  let model: GameModel, wide: Bool
  var body: some View {
    if wide || !model.watchWide {
      Button(wide ? gameText("THROWER'S VIEW") : gameText("WIDE VIEW")) {
        model.watchWide.toggle()
        model.refresh()
      }
      .buttonStyle(WoodButton(side: 11, size: 17))
      .accessibilityIdentifier("watch-view")
    }
  }
}

/// MENU's View, for a watcher.
struct WatchViewSetting: View {
  @Bindable var model: GameModel
  var body: some View {
    FormRow(gameText("View")) { full in
      Segmented(
        label: gameText("View"), choices: [(true, gameText("Wide")), (false, gameText("Thrower's"))],
        value: $model.watchWide, full: full)
    }
  }
}

/// The end of a match between the bots (the web's winner card, src/ui/cards.js): the next
/// one starts by itself unless it is stopped.
struct BotsEndCard: View {
  let model: GameModel, bots: BotsMatch, need: MatchNeed, winner: MatchNeed.Winner

  var body: some View {
    CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: 10) {
        Text(EndWords.kicker(need)).labelStyle().foregroundStyle(Color.woodMuted)
        Text(EndWords.wins(winner.winnerName)).cardTitle(40).accessibilityIdentifier("bots-title")
        Text(EndWords.how(need.how ?? "")).font(bodyFont(17)).accessibilityIdentifier("bots-how")
        Text(verbatim: EndWords.stats(winner)).font(bodyFont(16, .heavy)).accessibilityIdentifier("bots-stats")
        if bots.waits {
          Text(gameText("The next match starts in \(Int(BotsTune.next)) seconds.")).font(bodyFont(16))
            .foregroundStyle(Color.woodMuted).accessibilityIdentifier("bots-note")
        }
      }
      .fixedSize(horizontal: false, vertical: true)
    } buttons: {
      VStack(spacing: 10) {
        Button { model.perform { try bots.play() } } label: {
          Text(gameText("NEXT MATCH")).font(displayFont(24)).frame(maxWidth: .infinity, minHeight: 60 - 2 * TW.line)
        }
        .buttonStyle(WoodButton(accent: true)).accessibilityIdentifier("bots-next")
        HStack(spacing: 10) {
          Button(action: model.showSheet) { Text(gameText("SCORE SHEET")).frame(maxWidth: .infinity) }
            .accessibilityIdentifier("bots-sheet")
          if bots.waits {
            Button(action: bots.stop) { Text(gameText("STOP THE BOTS")).frame(maxWidth: .infinity) }
              .accessibilityIdentifier("bots-stop")
          }
        }
        .buttonStyle(WoodButton(side: 8)).lineLimit(1).minimumScaleFactor(0.7)
        QuietButton(EndWords.home, action: model.home).accessibilityIdentifier("bots-home")
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("bots-end")
  }
}

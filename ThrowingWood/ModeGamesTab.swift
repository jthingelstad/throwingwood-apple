import KubbPitch
import KubbRenderer
import SwiftUI

// The Games tab, in Pitches' place while a game mode is picked on Home (the web's
// src/ui/look/modes.jsx GamesScreen and bars.jsx GamesArt, src/styles/game/modes.css
// "lk-games"): the mode's games to finish and the last ones finished, and the "your turn"
// notices under them. It stands on the sky with no paper, as the web's.

extension GameModel {
  /// This device's games of the open modes again, then the account's (the web's askOnline).
  func loadModeGames(_ modes: [HomeMode]) async {
    let open = modes.filter { !$0.isKubb && !$0.locked }.map(\.id)
    let player = account.player
    modeGames.refresh(open, player: player, names: offline?.names)
    for id in open where !Task.isCancelled { await modeGames.load(id, api: account.api, player: player) }
  }

  /// The count on the Games tab.
  var gamesToFinish: Int { gamesMode.map(modeGames.toFinish) ?? 0 }

  func openGame(_ place: ModeGameRow.Place, of mode: String) {
    switch place {
    case .kept(let game): showMode(mode, resume: game)
    case .replay(let game): showMode(mode, replay: game)
    case .pitch(let code): showMode(mode, link: PitchLink(code))
    case .game(let code, let n): showMode(mode, again: (code, n))
    }
  }
}

struct ModeGamesTab: View {
  let model: GameModel
  let mode: HomeMode
  @State private var failed = false
  @State private var busy = false

  var body: some View {
    let games = model.modeGames.rows(mode.id)
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        PopTitle(text: ModeGamesWords.title, size: 44).accessibilityIdentifier("games-title")
        if games.isEmpty {
          VStack(alignment: .leading, spacing: 34) {
            Text(ModeGamesWords.none(mode.name)).font(bodyFont(17)).fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("games-none")
            Button { model.showMode(mode.id) } label: {
              Text(mode.go).font(displayFont(22, relativeTo: .title3)).frame(maxWidth: .infinity, minHeight: 56 - 2 * TW.line)
            }
            .buttonStyle(WoodButton(accent: true)).accessibilityIdentifier("games-play")
          }
          .padding(.top, 34)
        } else {
          let waits = games.contains(where: \.open)
          part(games.filter(\.open), ModeGamesWords.open, id: "games-open", top: 14)
          part(games.filter { !$0.open }, ModeGamesWords.done, id: "games-done", top: waits ? 24 : 14)
        }
        notices
      }
      .foregroundStyle(Color.woodInk)
      .padding(EdgeInsets(top: 20, leading: 16, bottom: 28, trailing: 16))
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .scrollBounceBehavior(.basedOnSize)
    .task(id: mode.id) {
      await PushAlerts.shared.refresh()
      await model.loadModeGames([mode])
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("mode-games")
  }

  @ViewBuilder private func part(_ rows: [ModeGameRow], _ title: String, id: String, top: CGFloat) -> some View {
    if !rows.isEmpty {
      Text(title).font(displayFont(22, relativeTo: .title3)).accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(id)
        .padding(.top, top).padding(.bottom, 8)
      line
      ForEach(rows) { game in
        if let place = game.place {
          Button { model.openGame(place, of: mode.id) } label: { row(game) }.buttonStyle(.gamePlain)
            .accessibilityIdentifier("mode-game")
        } else {
          row(game).accessibilityElement(children: .combine).accessibilityIdentifier("mode-game")
        }
        line
      }
    }
  }

  private var line: some View { Rectangle().fill(Color.woodInk).frame(height: 2).accessibilityHidden(true) }

  private func row(_ game: ModeGameRow) -> some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 0) {
        Text(game.name).font(displayFont(20, relativeTo: .headline))
        Text(game.words).font(bodyFont(15, relativeTo: .subheadline))
      }
      .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      if !game.go.isEmpty, game.open || game.place != nil { word(game.go) }
    }
    .padding(.vertical, 6)
    .frame(minHeight: 60).contentShape(Rectangle())
  }

  private func word(_ text: String) -> some View {
    Text(text).font(displayFont(18, relativeTo: .headline)).underline().lineLimit(1).fixedSize()
  }

  // MARK: The notices

  private var state: TurnNotices? {
    let alerts = PushAlerts.shared
    return .now(account: model.account.account?.turnNotices, allowed: !alerts.canAsk, refused: alerts.refused)
  }

  @ViewBuilder private var notices: some View {
    if let state {
      HStack(spacing: 12) {
        Text(failed ? ModeGamesWords.noticesFailed : said(state)).font(bodyFont(16))
          .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityAddTraits(.updatesFrequently)
          .accessibilityIdentifier("mode-notices")
        if state != .denied {
          Button { turn(state != .on) } label: {
            word(state == .on ? ModeGamesWords.turnOff : ModeGamesWords.turnOn)
              .padding(.horizontal, 4).frame(minHeight: TW.touch).contentShape(Rectangle())
          }
          .buttonStyle(.gamePlain).disabled(busy)
          .accessibilityIdentifier("mode-notices-set")
        }
      }
      .padding(.top, 24)
    }
  }

  private func said(_ state: TurnNotices) -> String {
    switch state {
    case .on: ModeGamesWords.noticesOn
    case .off: ModeGamesWords.noticesOff
    case .denied: ModeGamesWords.noticesDenied
    }
  }

  /// This device is asked first, while the tap still counts.
  private func turn(_ on: Bool) {
    guard !busy, let player = model.account.account?.id else { return }
    busy = true
    Task {
      defer { busy = false }
      failed = false
      if on, await !PushAlerts.shared.ask() { return }
      do { try await model.account.setTurnNotices(on, player: player) } catch { failed = true }
    }
  }
}

/// The Games tab's picture: a score board, its lines and one gold square.
struct GamesArt: View {
  let height: CGFloat
  var body: some View {
    Canvas { ctx, size in
      let k = size.height / 36
      let board = Path(roundedRect: CGRect(x: 2 * k, y: 4 * k, width: 26 * k, height: 28 * k), cornerRadius: 3 * k)
      ctx.fill(board, with: .color(.woodInk))
      ctx.stroke(board, with: .color(.woodPaper), lineWidth: 2 * k)
      var lines = Path()
      for y in [14.0, 23] { lines.move(to: CGPoint(x: 2 * k, y: y * k)); lines.addLine(to: CGPoint(x: 28 * k, y: y * k)) }
      for x in [12.0, 20] { lines.move(to: CGPoint(x: x * k, y: 4 * k)); lines.addLine(to: CGPoint(x: x * k, y: 32 * k)) }
      ctx.stroke(lines, with: .color(.woodPaper), lineWidth: 1.5 * k)
      ctx.fill(Path(CGRect(x: 20.5 * k, y: 14.5 * k, width: 7 * k, height: 8 * k)), with: .color(.woodGold))
    }
    .frame(width: height * 30 / 36, height: height)
    .accessibilityHidden(true)
  }
}

/// How many games wait, on the tab.
struct GamesCount: View {
  let n: Int
  var body: some View {
    if n > 0 {
      Text(ModeGamesWords.count(n)).font(.custom("Inter", fixedSize: 14).weight(.bold)).foregroundStyle(Color.woodInk)
        .padding(.horizontal, 4).frame(minWidth: 22, minHeight: 22, maxHeight: 22)
        .background(Color.woodGold, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.woodInk, lineWidth: 2))
        .fixedSize()
        .accessibilityHidden(true)
    }
  }
}

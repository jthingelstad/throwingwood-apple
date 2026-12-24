import KubbPitch
import KubbRenderer
import SwiftUI

/// No Games setting (2.1.2; the canvas's "A pitch over time"; the web's #336,
/// src/ui/games-list.js): every START is one game, and the pitch keeps the evening's
/// score. Tonight's line under the lobby's and the watch card's title, and THIS PITCH'S
/// GAMES once the pitch has a game, which opens "<Pitch>'s games" over the card.

/// "Tonight: Team A 2 · Team B 1", while tonight's last game ended under an hour ago.
struct TonightLine: View {
  let online: OnlinePitch
  var body: some View {
    if let line = online.tonight() {
      Text(line).font(bodyFont(16, .bold)).fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("lobby-tonight")
    }
  }
}

/// THIS PITCH'S GAMES, from one game (in place of the web's WATCH THE LAST MATCH).
struct PitchGamesButton: View {
  let online: OnlinePitch
  var record: PitchRecord? = nil
  @State private var open = false
  var body: some View {
    if !online.games.isEmpty {
      Button(PitchGames.open) { open = true }
        .buttonStyle(WoodButton())
        .accessibilityIdentifier("pitch-games-open")
        .fullScreenCover(isPresented: $open) { PitchGamesSheet(online: online, record: record) { open = false } }
        .onAppear {
          // the review pictures' sheet (simulator only)
          #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
            if ProcessInfo.processInfo.environment["GAMES_REVIEW"] == "sheet" { open = true }
          #endif
        }
    }
  }
}

/// "<Pitch>'s games" with DONE, its scene and how long it stays open, then each evening
/// under its heading, newest first: each game its number, who won (STREAK on the game that
/// ends a run of three or more by one side), who played and how long, REPLAY and SHARE.
/// REPLAY is the web's replay of that game in a Safari sheet, the game's own link (the
/// app has no replay viewer; the coordinator, 2026-12-09); SHARE shares that link.
struct PitchGamesSheet: View {
  let online: OnlinePitch
  let record: PitchRecord?
  let close: () -> Void
  @State private var replay: WebReplay?
  var body: some View {
    let now = Int(Date().timeIntervalSince1970 * 1000)
    let marks = PitchGames.streaks(online.games)
    let head = PitchGames.head(
      scene: online.lobbySceneName, quick: record?.quick == true && record?.faded == nil,
      fadesAt: record?.faded == nil ? record?.fadesAt : nil)
    CardScreen(width: 520) {
      VStack(alignment: .leading, spacing: 10) {
        HStack(alignment: .firstTextBaseline) {
          Text(PitchGames.title(online.pitchName)).cardTitle()
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
          Spacer(minLength: 8)
          QuietButton(PitchGames.done, action: close).accessibilityIdentifier("pitch-games-done")
        }
        // the pitch's scene as a picture, then "Park · open until 8 Jan" (the board's head)
        HStack(spacing: 10) {
          ScenePostcard(scenery: online.board.scene.scenery, id: online.lobbyScene)
            .frame(width: 64, height: 37)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: 2))
          if !head.isEmpty {
            Text(head).font(bodyFont(15)).foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
          }
        }
        ForEach(Array(PitchGames.evenings(online.games).enumerated()), id: \.offset) { _, e in
          Text(PitchGames.eveningTitle(e, now: now)).labelStyle().foregroundStyle(Color.woodInk)
            .padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
          ForEach(Array(e.lines.enumerated()), id: \.element.n) { i, line in
            row(line, streak: marks[line.n], last: i == e.lines.count - 1)
          }
        }
      }
    }
    .presentationBackground(.clear)
    .sheet(item: $replay) { WebReplaySheet(url: $0.url).ignoresSafeArea() }
  }

  private func row(_ line: GameLine, streak: Int?, last: Bool) -> some View {
    // REPLAY plays the web's replay in Safari (the embed, as Your games does); SHARE gives
    // the game's page, /t/<TAG>, when it has a tag (3.0, the web's CLIENT.md "Tags"), else
    // its own link, /p/<code>#<n>, which opens the app where it is installed
    let url = PitchLink.replayURL(code: online.link.code, n: line.n)
    let link = Tags.link(line.tag) ?? PitchLink.gameURL(code: online.link.code, n: line.n)
    let words = VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 6) {
        // "**Team A** won"
        if let w = line.winner {
          (Text(gameText("Team \(w)")).font(bodyFont(16, .bold)) + Text(gameText(" won")).font(bodyFont(16)))
        } else {
          Text(PitchGames.won(line)).font(bodyFont(16))
        }
        if let streak {
          Text(PitchGames.streak(streak)).font(bodyFont(14, .heavy, relativeTo: .subheadline))
            .foregroundStyle(Color.woodOnGold).padding(.horizontal, 5)
            .background(Color.woodGold, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.woodInk, lineWidth: 1))
            .accessibilityIdentifier("pitch-streak")
        }
      }
      Text(PitchGames.who(line, shown: OnlinePitch.shownSide)).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
        .fixedSize(horizontal: false, vertical: true)
      // the game's tag (3.0), with COPY
      TagLine(tag: line.tag, id: "pitch-game-tag")
    }
    // REPLAY on the right as the board draws it, the game's own SHARE under it, quiet
    let buttons = VStack(alignment: .trailing, spacing: 0) {
      Button(PitchGames.replay) { replay = WebReplay(url: url) }.buttonStyle(WoodButton())
        .accessibilityLabel(gameText("\(PitchGames.replay), game \(line.n)"))
      ShareLink(item: link) {
        Text(PitchGames.share).font(displayFont(18, relativeTo: .headline)).underline(true, color: .woodInk)
          .foregroundStyle(Color.woodInk).padding(.horizontal, 4).frame(minWidth: TW.touch, minHeight: 44)
          .contentShape(Rectangle())
      }
        .accessibilityLabel(gameText("\(PitchGames.share), game \(line.n)"))
    }
    .lineLimit(1).fixedSize()
    return HStack(alignment: .center, spacing: 10) {
      Text("\(line.n)").font(bodyFont(15)).foregroundStyle(Color.woodMuted).frame(minWidth: 22, alignment: .leading)
        .accessibilityLabel(gameText("Game \(line.n)"))
      words.frame(maxWidth: .infinity, alignment: .leading)
      buttons
    }
    .accessibilityElement(children: .contain)
    .hairlineRow(last: last)
  }
}

import KubbPitch
import KubbRenderer
import SwiftUI

// Another player's page (the 3.0 polish, the Player board; the web's src/ui/you.js
// `openPlayer`): their face, name, "Snow king · Bemidji, MN" (the city only when they set
// one), "14 games with you" when there is one, the tag with COPY, their earned badges
// newest first, and the Open pitches they play on (at most 3, SEE ALL), each opening the
// pitch's card. From `GET tag/<TAG>`. Reached from their tag, Made by, every Played here
// row, and the lobby's VIEW PROFILE.

struct PlayerPage: View {
  let model: GameModel
  /// Their tag: the page asks `tag/<TAG>` for the whole card unless `given` is it already.
  let tag: String?
  /// What is known already: the tag's own answer (whole), or a lobby member's card
  /// (drawn at once, then replaced by the tag's answer).
  var given: MemberCard? = nil
  /// The given card is the tag's answer: nothing more to ask.
  var whole = false
  /// Pitch rows open the pitch's card: true on Pick a pitch's pages, false in a sheet.
  var opensPitches = true
  /// DONE in the head (a sheet); nil on a page, whose back closes it.
  var close: (() -> Void)? = nil

  private enum Stage: Equatable { case loading, shown(MemberCard), said(String, again: Bool) }
  @State private var stage = Stage.loading
  @State private var mine: Set<String> = []
  @State private var badges: BadgeOpen?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        switch stage {
        case .loading:
          head(nil)
          Text(YouWords.loading).helperText().padding(18)
        case .said(let words, let again):
          head(nil)
          VStack(alignment: .leading, spacing: 12) {
            Text(words).helperText().accessibilityIdentifier("player-page-said")
            if again {
              Button(YouWords.tryAgain) { Task { await load() } }.buttonStyle(WoodButton())
                .accessibilityIdentifier("player-page-again")
            }
          }
          .padding(18)
        case .shown(let card):
          head(card)
          body(card).padding(.horizontal, 18).padding(.vertical, 14)
        }
      }
      .frame(maxWidth: PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .background(Color.woodPaper)
    .navigationTitle("")  // the band names it
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("player-page")
    .task { await load() }
    .sheet(item: $badges) { o in
      if let board = board(shownCard) {
        BadgesSheet(board: board, start: o.start) { badges = nil }
      }
    }
  }

  private struct BadgeOpen: Identifiable {
    let start: String?
    var id: String { start ?? "all" }
  }

  private var shownCard: MemberCard? {
    if case .shown(let c) = stage { return c }
    return nil
  }

  // MARK: the top

  @ViewBuilder private func head(_ card: MemberCard?) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        SectionHead(YouWords.player)
        if let close { QuietButton(YouWords.done, action: close).accessibilityIdentifier("player-done") }
      }
      if let card {
        HStack(spacing: 14) {
          AvatarPicture(king: card.king.isEmpty ? "day" : card.king, size: 76).accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text(card.name).font(displayFont(34, relativeTo: .title)).foregroundStyle(Color.woodInk)
              .lineLimit(1).minimumScaleFactor(0.6)
              .accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier("player-page-top-name")
            let line = YouWords.kingLine(avatar: Art.avatarName(card.king), city: card.cityLine)
            if !line.isEmpty {
              Text(line).font(bodyFont(15)).foregroundStyle(Color.woodMuted)
                .accessibilityIdentifier("player-page-top-line")
            }
            if card.withYou > 0 {
              Text(YouWords.withYou(card.withYou)).font(bodyFont(15)).foregroundStyle(Color.woodMuted)
                .accessibilityIdentifier("player-page-top-with-you")
            }
          }
          .accessibilityElement(children: .contain)
        }
        if let tag = card.tag ?? tag { TagCopy(tag: tag, id: "player-page-top-tag")}
      }
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.woodHeader)
    .overlay(alignment: .bottom) { Rectangle().fill(Color.woodInk).frame(height: TW.line) }
  }

  // MARK: badges and pitches

  @ViewBuilder private func body(_ card: MemberCard) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      if let board = board(card) {
        BadgeShelf(board: board, own: false) { badges = BadgeOpen(start: $0) }
      } else {
        VStack(alignment: .leading, spacing: 8) {
          SectionHead(YouWords.badges)
          Text(YouWords.noBadgesTheirs).helperText()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("you-badges")
      }
      // their three most used emotes (3.0), while emotes are shown
      if model.emotesShown {
        MostUsedSection(list: card.emotes, id: "tag-page-emotes")
      }
      // their Backyard, unless they hide it: the way to go and play them
      if let link = card.backyard.flatMap({ PitchLink($0) }) {
        Rule()
        VStack(alignment: .leading, spacing: 8) {
          SectionHead(PickWords.backyard)
          Button { model.homePath = []; model.join(link) } label: {
            Text(card.backyardHere ? "\(PickWords.join) · \(PickWords.here)" : PickWords.join)
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(WoodButton(accent: true))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tag-page-backyard")
      }
      Rule()
      VStack(alignment: .leading, spacing: 4) {
        SectionHead(YouWords.playsOn, right: card.pitchesTotal > 0 ? YouWords.pitchCount(card.pitchesTotal) : nil)
        if card.pitchList.isEmpty {
          Text(YouWords.noPitchesTheirs).helperText().accessibilityIdentifier("player-page-no-pitches")
        } else {
          ForEach(Array(card.pitchList.enumerated()), id: \.element.id) { n, p in
            pitchRow(p).hairlineRow(last: n == card.pitchList.count - 1)
          }
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("player-page-pitches")
    }
  }

  @ViewBuilder private func pitchRow(_ p: PlayerPitch) -> some View {
    let line = YouWords.playerPitchLine(
      p, sceneName: p.scene.flatMap { SceneWords.info[$0] != nil ? SceneID.entry($0).name : nil },
      youPlay: p.code.map(mine.contains) ?? false)
    let row = YouPitchRow(
      model: model, scene: p.scene, name: p.name, tag: p.tag, line: line, chevron: opensPitches && p.code != nil)
    if opensPitches, let code = p.code {
      Button { model.push(.pitch(code)) } label: { row }.buttonStyle(.gamePlain)
        .accessibilityIdentifier("player-page-pitch")
    } else {
      row.accessibilityIdentifier("player-page-pitch")
    }
  }

  /// Their badges as the board draws them: the card's counts with the api's earned times
  /// (the web's `mineShape`), newest first.
  private func board(_ card: MemberCard?) -> BadgeBoard? {
    guard let card, let list = BadgeDefs.current else { return nil }
    return BadgeBoard(card: card, list: list)
  }

  // MARK: asking

  private func load() async {
    if let given { stage = .shown(given) }
    async let codes = yourCodes()
    if !whole {
      if let tag, Tags.read(tag) != nil {
        if given == nil { stage = .loading }
        #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
          if let review = PlayerPageReview.card(tag) {
            stage = .shown(review)
            mine = await codes
            return
          }
        #endif
        switch await model.account.api.lookUpTag(tag) {
        case .found(.player(let card)): stage = .shown(card)
        case .none: if given == nil { stage = .said(YouWords.gone, again: false) }
        default: if given == nil { stage = .said(YouWords.failed, again: true) }
        }
      } else if given == nil {
        stage = .said(YouWords.gone, again: false)
      }
    }
    mine = await codes
  }

  /// The codes of the pitches you play on, for "you play here too": none for a guest or
  /// on a failure.
  private func yourCodes() async -> Set<String> {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if PlayerPageReview.mode != nil { return ["abcdefghjkmn"] }
    #endif
    guard model.account.signedIn else { return [] }
    let list = (try? await model.account.api.accountPitches()) ?? []
    return Set(list.filter { $0.plays > 0 }.map(\.code))
  }
}

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  /// The Player board's two players, invented (PLAYER_PAGE_REVIEW regular or new).
  enum PlayerPageReview {
    static var mode: String? { ProcessInfo.processInfo.environment["PLAYER_PAGE_REVIEW"] }
    static func card(_ tag: String) -> MemberCard? {
      guard let mode else { return nil }
      let text: String
      if mode == "new" {
        text = ##"{"kind":"player","player":{"name":"Quiet Heron","king":"beach-king","tag":"#R2DW8KMF","withYou":1}}"##
      } else {
        let day = 86_400_000
        let now = Int(Date().timeIntervalSince1970 * 1000)
        text = ##"""
          {"kind":"player","player":{"name":"Jolly Pine","king":"snow-king","tag":"#K7QM3RXT","city":{"name":"Bemidji","region":"MN"},"withYou":14,
          "badges":{"triple":[4,2],"regular":[60,3],"host":[12,2],"tester":[1,1],"rivals":[3,1],"double":[30,2],"played":[80,3],"winner":[20,2],"kingHit":[1,1],"winStreak":[3,1],"helper":[2,1],"nearby":[1,1]},
          "earned":{"triple":\##(now),"regular":\##(now - day),"host":\##(now - 2 * day),"tester":\##(now - 3 * day),"rivals":\##(now - 4 * day)},
          "pitchesTotal":7,"pitchList":[
          {"code":"abcdefghjkmn","name":"Kelp Cove","scene":"beach","games":14},
          {"code":"b4cdf6ghjk2m","name":"Frosty Lantern","scene":"snow","games":22,"made":true},
          {"code":"x9rtv3wqpm7n","tag":"#PK7MPQ2R","scene":"camping","games":4}]}}
          """##
      }
      guard let node = try? JSONNode.parse(text), case .player(let card)? = TagAnswer.read(node) else { return nil }
      return card
    }
  }
#endif

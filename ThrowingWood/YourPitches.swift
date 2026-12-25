import KubbPitch
import KubbRenderer
import SwiftUI

// A pitch's card (Throwing Wood 3.0; the web's src/ui/pitch-card.js): a sheet over a
// match's screens, and a page pushed over Pick a pitch (3.0 polish, `page`).

/// A pitch's card to open, by its code.
struct PitchCardCode: Identifiable, Equatable {
  let code: String
  var id: String { code }
}

/// A pitch's card (the 3.0 polish's PitchCard board; the web's src/ui/pitch-card.js), a
/// page pushed over Pick a pitch: the head (picture, name, "Beach · Nearby · PIN", the tag
/// with COPY and SHARE, the facts), a faded pitch's box, Made by, Played here (the top 4,
/// SEE ALL), Following (signed in only), the owner's band (CHANGE SCENE, the PIN, PULL UP
/// STAKES, asking first) and OPEN, or OPEN AGAIN on a faded pitch for its maker.
struct PitchCardSheet: View {
  @Bindable var model: GameModel
  let code: String
  /// A card already had (a tag's answer): shown as it is, the record not asked again.
  /// Its foot is OPEN for `joinCode` (an Open pitch that has not faded), else nothing.
  var given: PitchRecord? = nil
  var joinCode: String? = nil
  /// Pushed as a page over Pick a pitch: the page's back closes it, no DONE.
  var page = false
  /// The pitch has faded (pulled up here): the list lets it go.
  var faded: (String) -> Void = { _ in }
  let close: () -> Void

  private enum Stage: Equatable {
    case loading, none, failed
    case shown
  }
  @State private var stage = Stage.loading
  @State private var p: PitchRecord?
  @State private var first: PitchPlayersPage?
  /// Whether the player follows it: nil for a guest (or not known).
  @State private var follows: Bool?
  @State private var said = ""
  @State private var sceneSaid = ""
  @State private var followSaid = ""
  @State private var busy = false
  @State private var asking = false
  @State private var picking = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        HStack {
          Text(PitchCardWords.kicker).font(bodyFont(16, .semibold)).foregroundStyle(Color.woodMuted)
          Spacer()
          if !page { QuietButton(PitchCardWords.done, action: close).accessibilityIdentifier("pitch-card-done") }
        }
        .padding(.bottom, 12)
        switch stage {
        case .loading:
          Text(PitchCardWords.loading).helperText().accessibilityIdentifier("pitch-card-said")
        case .none:
          Text(PitchCardWords.none).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("pitch-card-said")
        case .failed:
          VStack(alignment: .leading, spacing: 12) {
            Text(PitchCardWords.failed).accessibilityIdentifier("pitch-card-said")
            Button { Task { await load() } } label: { Text(PitchCardWords.tryAgain) }.buttonStyle(WoodButton())
              .accessibilityIdentifier("pitch-card-again")
          }
        case .shown:
          if let p { shown(p) }
        }
      }
      .padding(.horizontal, 18).padding(.top, page ? 8 : 24).padding(.bottom, 18)
      .frame(maxWidth: PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) { foot }
    .background(Color.woodPaper)
    .presentationBackground(Color.woodPaper)  // the whole sheet, wider than its column on an iPad
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
    .presentationCornerRadius(20)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pitch-card")
    .task { await load() }
    .sheet(isPresented: $asking) {
      if let p {
        AskFirst(
          title: PitchCardWords.stakesTitle(name(p)),
          lines: [PitchCardWords.stakesStops, PitchCardWords.stakesStays(p.games)],
          act: PitchCardWords.stakes, test: "stakes"
        ) {
          try await pullUp(p)
        } sayFail: { error in
          (error as? PitchError)?.code == "not-owner" ? PitchCardWords.stakesNotOwner : PitchCardWords.stakesFailed
        }
      }
    }
    .fullScreenCover(isPresented: $picking) {
      if let p, let row = sceneRow, let scenery = model.pitch?.scene.scenery {
        PickAScene(scenery: scenery, row: row, value: p.scene ?? "day", go: { _ in SceneWords.done }) { picked in
          picking = false
          if let picked, picked != p.scene { Task { await setScene(picked) } }
        }
      }
    }
  }

  private var sceneRow: MatchOption? {
    GameModel.newestOptions?.cardRows([:]).first { $0.id == "scene" }
  }

  private func name(_ p: PitchRecord) -> String { p.title ?? YourPitchesWords.aPitch }

  private func sceneName(_ id: String?) -> String? {
    guard let id, SceneWords.info[id] != nil else { return nil }
    return SceneID.entry(id).name
  }

  // MARK: the card

  @ViewBuilder private func shown(_ p: PitchRecord) -> some View {
    let isFaded = p.faded != nil
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 14) {
        PitchPicture(model: model, scene: p.scene ?? "day", size: CGSize(width: 96, height: 66))
        VStack(alignment: .leading, spacing: 2) {
          if p.name == nil, let tag = p.tag {
            Text(tag).font(displayFont(30, relativeTo: .title)).foregroundStyle(Color.woodInk)
              .lineLimit(1).minimumScaleFactor(0.6)
              .accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier("pitch-card-name")
          } else {
            Text(name(p)).font(displayFont(30, relativeTo: .title)).foregroundStyle(Color.woodInk)
              .lineLimit(2).minimumScaleFactor(0.6)
              .accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier("pitch-card-name")
          }
          lineText(p).font(bodyFont(15)).foregroundStyle(Color.woodMuted)
            .accessibilityIdentifier("pitch-card-line")
        }
      }
      .accessibilityElement(children: .combine)
      // the tag with COPY under a name, and SHARE (the pitch's link); a Quick Pitch
      // shows no tag, a faded pitch no SHARE
      if !p.quick, let tag = p.tag, !isFaded || p.name != nil {
        HStack(spacing: 8) {
          if p.name != nil { TagCopy(tag: tag, id: "pitch-card-tag") }
          Spacer(minLength: 0)
          if !isFaded, !p.code.isEmpty {
            ShareLink(item: PitchEndpoints.link(p.code), subject: Text(name(p))) {
              Text(PitchCardWords.share).font(displayFont(16, relativeTo: .callout)).underline()
                .foregroundStyle(Color.woodInk)
                .frame(minWidth: TW.touch, minHeight: TW.touch).contentShape(Rectangle())
            }
            .buttonStyle(.gamePlain)
            .accessibilityIdentifier("pitch-card-share")
          }
        }
      }
      let facts = PitchCardWords.facts(p)
      (Text(facts.games).bold() + Text(facts.rest.map { " · " + $0 }.joined()))
        .font(bodyFont(16)).foregroundStyle(Color.woodInk)
        .accessibilityIdentifier("pitch-card-games")
      if isFaded {
        VStack(alignment: .leading, spacing: 4) {
          Text(PitchCardWords.fadedTitle).font(displayFont(20)).foregroundStyle(Color.woodInk)
          Text(said.isEmpty ? PitchCardWords.fadedText : said).font(bodyFont(15))
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.woodHeader, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pitch-card-faded")
      }
    }
    .padding(.bottom, 14)
    if !p.mine, let maker = p.maker {
      section {
        SectionHead(PitchCardWords.madeBy)
        personLink(
          name: maker.name, king: maker.king, tag: maker.tag,
          line: PitchCardWords.madeIt(p.made.map { YouWords.ago(ms: $0) } ?? ""), id: "pitch-card-maker-row")
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("pitch-card-maker")
    }
    if !p.quick { playedHere(p) }
    // the pitch's three most used emotes (3.0), while emotes are shown
    if !p.quick, model.emotesShown, !EmoteRules.topUsed(p.emotes, EmoteStore.shared.catalog).isEmpty {
      section {
        MostUsedSection(list: p.emotes, title: EmoteWords.mostUsedHere, id: "pitch-card-emotes")
      }
    }
    if let follows, model.account.signedIn, !p.mine, !p.quick, !isFaded { followBand(follows, p) }
    if p.mine, !isFaded { ownerBand(p) }
  }

  /// "Beach · Nearby · 🔒 PIN"
  private func lineText(_ p: PitchRecord) -> Text {
    var t = Text(PitchCardWords.line(p, sceneName: sceneName(p.scene)))
    if p.pin {
      t = t + Text(" · ") + Text(Image(systemName: "lock.fill")) + Text(" " + PitchCardWords.pin)
    }
    return t
  }

  @ViewBuilder private func section<C: View>(@ViewBuilder _ content: () -> C) -> some View {
    VStack(alignment: .leading, spacing: 4) { content() }
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .overlay(alignment: .top) { Rectangle().fill(Color.woodLine).frame(height: 2) }
  }

  /// A player's row: opens their page when they have a tag (never your own).
  @ViewBuilder private func personLink(
    name: String, king: String?, tag: String?, line: String? = nil, note: String? = nil, you: Bool = false,
    chevron: Bool = true, id: String
  ) -> some View {
    let row = PersonRow(name: name, king: king, line: line, note: note, chevron: chevron && !you && tag != nil)
    if !you, let tag {
      Button { model.push(.tag(tag)) } label: { row }.buttonStyle(.gamePlain).accessibilityIdentifier(id)
    } else {
      row.accessibilityIdentifier(id)
    }
  }

  // Played here: the top 4, the maker first, then SEE ALL
  @ViewBuilder private func playedHere(_ p: PitchRecord) -> some View {
    let rows: [PitchPlayersPage.Row] =
      first?.players
      ?? p.players.map { PitchPlayersPage.Row(name: $0.name, king: $0.king, tag: $0.tag, games: $0.games, last: nil, maker: false, you: false) }
    let total = first?.total ?? rows.count
    section {
      SectionHead(PitchCardWords.playedHere, right: total > 0 ? PitchCardWords.players(total) : nil)
      if rows.isEmpty {
        Text(hidden(p) ? PitchCardWords.playedHidden : PitchCardWords.playedNone).helperText()
      } else {
        VStack(spacing: 0) {
          let shown = Array(rows.prefix(PitchCardWords.cardPlayers))
          ForEach(Array(shown.enumerated()), id: \.offset) { n, r in
            personLink(
              name: r.you ? PitchCardWords.you : r.name, king: r.king, tag: r.tag,
              note: PitchCardWords.games(r.games), you: r.you, chevron: false, id: "pitch-card-regular")
              .hairlineRow(last: n == shown.count - 1)
          }
        }
      }
      if total > PitchCardWords.cardPlayers {
        QuietButton(PitchCardWords.seeAll(total)) {
          model.push(.played(PlayedHere(code: p.code, title: name(p), games: p.games)))
        }
        .accessibilityIdentifier("pitch-card-players-all")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pitch-card-regulars")
  }

  /// The pitch has a PIN and has not let this player in.
  private func hidden(_ p: PitchRecord) -> Bool { first?.hidden == true || p.playersHidden }

  // Following: signed in only; a guest sees nothing here. The api refuses a follow while the
  // pitch is hidden, so the card says why, with nothing to tap (web #881).
  private func followBand(_ on: Bool, _ p: PitchRecord) -> some View {
    let shut = !on && hidden(p)
    return section {
      HStack(alignment: .center, spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(on ? PitchCardWords.following : PitchCardWords.notFollowing).font(bodyFont(16, .bold))
          Text(on ? PitchCardWords.followingNote : shut ? PitchCardWords.followPin : PitchCardWords.notFollowingNote)
            .helperText()
          if !followSaid.isEmpty { Text(followSaid).helperText().accessibilityIdentifier("pitch-card-follow-said") }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !shut {
          Button { Task { await follow(!on, p) } } label: { Text(on ? PitchCardWords.unfollow : PitchCardWords.follow) }
            .buttonStyle(WoodButton())
            .disabled(busy)
            .accessibilityIdentifier("pitch-card-follow")
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(on ? "pitch-card-following" : "pitch-card-not-following")
  }

  // The owner's wood band: the scene with CHANGE SCENE, the PIN, what is fixed, PULL UP
  // STAKES
  private func ownerBand(_ p: PitchRecord) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(PitchCardWords.yours).font(bodyFont(16, .bold)).foregroundStyle(Color.woodInk)
      if !p.quick, p.made != nil, let scene = sceneName(p.scene), sceneRow != nil {
        HStack(alignment: .top, spacing: 12) {
          VStack(alignment: .leading, spacing: 2) {
            Text(PitchCardWords.scene(scene)).font(bodyFont(16, .bold))
            Text(PitchCardWords.sceneNote).font(bodyFont(14)).foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
            if !sceneSaid.isEmpty {
              Text(sceneSaid).font(bodyFont(14, .semibold)).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("pitch-card-scene-said")
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          Button { picking = true } label: { Text(PitchCardWords.changeScene) }
            .buttonStyle(WoodButton(side: 10))
            .accessibilityIdentifier("pitch-card-scene")
        }
      }
      if let digits = p.pinCode {
        VStack(alignment: .leading, spacing: 2) {
          Text(PitchCardWords.pinDigits(digits)).font(bodyFont(16, .bold))
          Text(PitchCardWords.pinNote).font(bodyFont(14))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pitch-card-pin")
      }
      Text(PitchCardWords.fixed).font(bodyFont(14)).foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
      QuietButton(PitchCardWords.stakes) { asking = true }
        .accessibilityIdentifier("pitch-card-stakes")
    }
    .foregroundStyle(Color.woodInk)
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.woodHeader)
    .overlay(alignment: .top) { Rectangle().fill(Color.woodInk).frame(height: TW.line) }
    .padding(.horizontal, -18)
    .padding(.top, 4)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pitch-card-owner")
  }

  /// OPEN, the go button; on a faded pitch OPEN AGAIN for its maker alone, and nothing
  /// for anyone else. A tag's card opens only an Open pitch (`joinCode`).
  @ViewBuilder private var foot: some View {
    if let p, stage == .shown {
      let faded = p.faded != nil
      let openCode = given != nil ? joinCode : (faded ? nil : p.code)
      if faded && p.mine && given == nil {
        footBar {
          if !said.isEmpty { Text(said).helperText().frame(maxWidth: .infinity, alignment: .leading) }
          Spacer(minLength: 0)
          Button { Task { await openAgain(p) } } label: { Text(PitchCardWords.openAgain).frame(minWidth: 120) }
            .buttonStyle(WoodButton(accent: true))
            .disabled(busy)
            .accessibilityIdentifier("pitch-card-reopen")
        }
      } else if let openCode, !openCode.isEmpty {
        footBar {
          Spacer(minLength: 0)
          Button { open(openCode) } label: { Text(PitchCardWords.open).frame(minWidth: 120) }
            .buttonStyle(WoodButton(accent: true))
            .accessibilityIdentifier(given != nil ? "tag-page-join" : "pitch-card-open")
        }
      }
    }
  }

  private func footBar<C: View>(@ViewBuilder _ content: () -> C) -> some View {
    HStack(spacing: 12) { content() }
      .padding(.horizontal, 18).padding(.vertical, 10)
      .frame(maxWidth: PickLayout.width)
      .frame(maxWidth: .infinity)
      .background(alignment: .top) {
        Color.woodPaper.ignoresSafeArea(edges: .bottom)
          .overlay(alignment: .top) { Rectangle().fill(Color.woodInk).frame(height: TW.line) }
      }
  }

  // MARK: asking the api

  private func load() async {
    if let given {
      // the tag's answer is the record; whether you follow it is still asked (a card with
      // no code, an Invite only pitch's, has nothing to follow)
      p = given
      stage = .shown
      if model.account.signedIn, !given.code.isEmpty, !given.quick, given.faded == nil {
        let list = try? await WatchCalls(send: model.account.api.sendCall).watching()
        follows = list.map { $0.contains { $0.code == given.code } }
      }
      return
    }
    if p == nil { stage = .loading }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = PitchCardReview.record(code) {
        p = review
        first = PitchCardReview.players(code)
        follows = PitchCardReview.follows(code)
        stage = .shown
        if PitchCardReview.mode == "stakes" { asking = true }
        return
      }
    #endif
    let api = model.account.api
    let rec: PitchRecord?
    do {
      rec = try await api.pitchRecord(code: code)
    } catch {
      if p == nil { stage = .failed }
      return
    }
    guard let rec else {
      stage = .none
      return
    }
    // who played here and whether you follow it, side by side; either may fail and the
    // card still draws from the record
    async let players = rec.quick ? nil : try? await api.pitchPlayers(code: code)
    async let watching: Bool? =
      model.account.signedIn
      ? (try? await WatchCalls(send: api.sendCall).watching()).map { $0.contains { $0.code == rec.code } } : nil
    let (got, follow) = await (players, watching)
    p = rec
    first = got
    follows = follow
    stage = .shown
  }

  private func follow(_ on: Bool, _ p: PitchRecord) async {
    busy = true
    followSaid = ""
    defer { busy = false }
    do {
      let calls = WatchCalls(send: model.account.api.sendCall)
      if on { try await calls.watch(p.code) } else { try await calls.unwatch(p.code) }
      follows = on
    } catch {
      followSaid = PitchCardWords.followRefused((error as? PitchError)?.code)
    }
  }

  private func setScene(_ scene: String) async {
    guard let p else { return }
    sceneSaid = ""
    do {
      let got = try await model.account.api.setScene(code: p.code, scene: scene)
      self.p = got.map { r in r.code.isEmpty ? p : r } ?? p.withScene(scene)
      if self.p?.scene != scene { self.p = self.p?.withScene(scene) }
      sceneSaid = PitchCardWords.sceneChanged(sceneName(scene) ?? scene)
    } catch {
      sceneSaid = (error as? PitchError)?.code == "not-owner" ? PitchCardWords.sceneNotOwner : PitchCardWords.sceneFailed
    }
  }

  private func pullUp(_ p: PitchRecord) async throws {
    try await model.account.api.pullUpStakes(code: p.code)
    faded(p.code)
    model.pickList.forget(p.code)
    self.p = p.fadedNow()
    said = PitchCardWords.stakesDone
  }

  private func openAgain(_ p: PitchRecord) async {
    busy = true
    defer { busy = false }
    do {
      let got = try await model.account.api.openAgain(code: p.code)
      self.p = got ?? p.openedAgain()
      said = ""
    } catch {
      said = PitchCardWords.againFailed
    }
  }

  private func open(_ code: String) {
    guard let link = PitchLink(code) else { return }
    model.homePath = []
    model.join(link)
  }
}

/// Who played here, all of them (the board's "See all"): a page under the card, Most
/// games or Last played, 20 at a time.
struct PlayedHere: Hashable {
  let code: String
  let title: String
  let games: Int
}

struct PlayedHerePage: View {
  let model: GameModel
  let of: PlayedHere
  @State private var sort = "games"
  @State private var rows: [PitchPlayersPage.Row] = []
  @State private var next: String?
  @State private var total = 0
  @State private var status = ""
  @State private var asked = 0
  @State private var loading = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 10) {
        Text(PitchCardWords.playedTitle(of.title)).font(bodyFont(16, .semibold)).foregroundStyle(Color.woodMuted)
          .accessibilityIdentifier("pitch-players-title")
        Text(PitchCardWords.playedFacts(players: total, games: of.games)).font(bodyFont(16, .bold))
        Segmented(
          label: PitchCardWords.playedHere,
          choices: [("games", PitchCardWords.sortGames), ("last", PitchCardWords.sortLast)], value: $sort, full: true)
      }
      .padding(.horizontal, 18).padding(.vertical, 12)
      .frame(maxWidth: PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
      .overlay(alignment: .bottom) { Rectangle().fill(Color.woodInk).frame(height: TW.line) }
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          ForEach(Array(rows.enumerated()), id: \.offset) { n, r in
            let row = PersonRow(
              name: r.you ? PitchCardWords.you : r.name, king: r.king, line: PitchCardWords.playerLine(r),
              chevron: !r.you && r.tag != nil)
            Group {
              if !r.you, let tag = r.tag {
                Button { model.push(.tag(tag)) } label: { row }.buttonStyle(.gamePlain)
              } else {
                row
              }
            }
            .accessibilityIdentifier("pitch-players-row")
            .hairlineRow(last: n == rows.count - 1)
          }
          if !status.isEmpty { Text(status).helperText().padding(.vertical, 10) }
          if next != nil {
            Button { Task { await page(reset: false) } } label: {
              Text(PitchCardWords.showMore(min(20, max(0, total - rows.count)).nonZero ?? 20)).frame(maxWidth: .infinity)
            }
            .buttonStyle(WoodButton())
            .disabled(loading)
            .padding(.top, 12)
            .accessibilityIdentifier("pitch-players-more")
          }
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
        .frame(maxWidth: PickLayout.width, alignment: .leading)
        .frame(maxWidth: .infinity)
      }
    }
    .background(Color.woodPaper)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pitch-players")
    .task { await page(reset: true) }
    .onChange(of: sort) { Task { await page(reset: true) } }
  }

  // a newer sort wins: an answer for an older ask is dropped
  private func page(reset: Bool) async {
    asked += 1
    let ask = asked
    if reset {
      rows = []
      next = nil
    }
    status = PitchCardWords.loading
    loading = true
    defer { if ask == asked { loading = false } }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = PitchCardReview.players(of.code) {
        rows = review.players
        total = review.total
        next = review.next
        status = ""
        return
      }
    #endif
    do {
      let got = try await model.account.api.pitchPlayers(code: of.code, sort: sort, cursor: reset ? nil : next)
      guard ask == asked else { return }
      rows += got.players
      next = got.next
      total = got.total
      status = ""
    } catch {
      guard ask == asked else { return }
      status = PitchCardWords.failed
    }
  }
}

extension Int {
  fileprivate var nonZero: Int? { self == 0 ? nil : self }
}

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  /// PITCH_CARD_REVIEW (simulator only, with REVIEW_ACCOUNT and SOCIAL=accounts,pitches):
  /// Your pitches and the card with invented pitches, no api asked. `list`: the list
  /// alone; `mine`: the owner's card with its PIN; `theirs`: someone else's; `stakes`: the
  /// owner's, asked to pull up.
  extension PitchRecord {
    fileprivate func faded(_ on: Bool) -> PitchRecord { on ? fadedNow() : self }
  }

  enum PitchCardReview {
    static var mode: String? { ProcessInfo.processInfo.environment["PITCH_CARD_REVIEW"] }
    static let day = 86_400_000
    static var now: Int { Int(Date().timeIntervalSince1970 * 1000) }
    static func list() -> [PitchRecord]? {
      guard mode != nil else { return nil }
      let three = [
        fake("k7mpq2rstwxz", "Kelp Cove", "beach", .nearby, mine: true, pin: "4071", last: now - 3_600_000, plays: 9)
          .faded(mode == "faded"),
        fake("b4cdf6ghjk2m", "Frosty Lantern", "snow", .open, last: now - day, plays: 4, followed: true),
        fake("x9rtv3wqpm7n", "Salty Moss", "day", .invite, last: now - 9 * day, plays: 1, followed: true),
      ]
      if mode == "pin" {
        var shut = fake("p7nqd3wkhx2m", "Quiet Elm", "night", .open, pin: "4071", last: now - day, plays: 0)
        shut.playersHidden = true
        return [shut] + three
      }
      return mode == "many" ? three + many : three
    }
    /// `many`: a host's long list (the YourPitches board): twelve more made (one fading in
    /// 9 days, one with no games), five more played on and two only followed.
    static var many: [PitchRecord] {
      let scenes = ["night", "court", "mars", "neon", "snow", "beach", "day"]
      let words = ["Lake Night", "Red Dust", "Grid Garden", "Ink Yard", "Gym Night", "Saturday Six", "Quiet Elm",
        "Bold Rook", "Sunny Alder", "Calm Heron", "Mighty Maple", "Quick Fern", "Jolly Pine", "Brave Birch",
        "Pine Otter", "Lucky Wren", "Tall Reed", "Ember Hill", "Glow Pond"]
      return words.enumerated().map { n, name in
        // a code of the code alphabet alone (no i, l, o, 0 or 1)
        let code = String(("q" + name.lowercased().filter { "abcdefghjkmnpqrstuvwxyz".contains($0) } + "2345678923456").prefix(12))
        let scene = scenes[n % scenes.count]
        if n < 12 {
          var r = fake(code, name, scene, n % 3 == 0 ? .open : .invite, mine: true, last: now - (n + 2) * day, plays: n)
          if n == 1 { r.fadesAt = now + 9 * day - 3_600_000 }
          return r
        }
        return fake(code, name, scene, .open, last: now - (n - 10) * day, plays: n < 17 ? n - 10 : 0, followed: n >= 17)
      }
    }
    static func record(_ code: String) -> PitchRecord? {
      list()?.first { $0.code == code }
    }
    /// Who played on an invented pitch: six invented players, you among them, the maker first.
    static func players(_ code: String) -> PitchPlayersPage? {
      guard let p = record(code) else { return nil }
      if p.playersHidden { return PitchPlayersPage(hidden: true) }
      let names: [(String, String, Int, Bool, Bool)] = [
        ("Jolly Pine", "snow-king", 14, true, false), ("Brave Birch", "day-king", 9, false, true),
        ("Mighty Maple", "mars-king", 6, false, false), ("Quick Fern", "beach-king", 4, false, false),
        ("Sunny Alder", "night-king", 2, false, false), ("Calm Heron", "day-king", 1, false, false),
      ]
      let rows = names.enumerated().map { n, r in
        JS.object([
          ("name", .string(r.0)), ("king", .string(r.1)), ("games", .int(r.2)), ("maker", .bool(r.3 && !p.mine)),
          ("you", .bool(r.4)), ("last", .int(now - n * day)),
          ("tag", .string("#Q" + String(r.0.uppercased().filter { Tags.alphabet.contains($0) }.prefix(5)) + "2345".prefix(2))),
        ])
      }
      let total = mode == "few" ? 2 : rows.count
      return (try? JSONNode.parse(
        ASCIIJSON.encode(JS.object([("players", .array(Array(rows.prefix(total)))), ("total", .int(total))]))))
        .map(PitchPlayersPage.read)
    }
    /// Whether you follow an invented pitch.
    static func follows(_ code: String) -> Bool? { record(code)?.followed }
    /// The card the review opens at once: the owner's, or someone else's for `theirs`.
    static var opened: String? {
      guard let mode, mode != "list", mode != "many", let list = list() else { return nil }
      return list[mode == "theirs" ? 1 : 0].code
    }
    static func fake(
      _ code: String, _ name: String, _ scene: String, _ mode: PitchVisibility, mine: Bool = false, pin: String? = nil,
      last: Int, plays: Int, followed: Bool = false
    ) -> PitchRecord {
      PitchRecord.read(
        try? JSONNode.parse(
          ASCIIJSON.encode(JS.object([
            ("code", .string(code)), ("name", .string(name)), ("scene", .string(scene)), ("mode", .string(mode.rawValue)),
            ("mine", .bool(mine)), ("pin", .bool(pin != nil)), ("pinCode", pin.map(JS.string) ?? .null),
            ("last", .int(last)), ("games", .int(plays * 3)), ("plays", .int(plays)),
            ("played", .bool(plays > 0)), ("followed", .bool(followed)), ("regulars", .int(3)),
            ("made", .int(now - 40 * day)), ("on", .int(mine ? 2 : 0)),
            ("you", .object([("games", .int(plays))])),
            (
              "maker",
              mine
                ? .object([("name", .string("Brave Birch")), ("king", .string("day-king"))])
                : .object([("name", .string("Jolly Pine")), ("king", .string("snow-king")), ("tag", .string("#QJ7MYP23"))])
            ),
            // an invented tag, from the pitch's code
            ("tag", .string("#P" + code.uppercased().filter { Tags.alphabet.contains($0) }.prefix(7))),
            (
              "players",
              .array([
                .object([("name", .string("Jolly Pine")), ("king", .string("snow-king")), ("games", .int(14))]),
                .object([("name", .string("Brave Birch")), ("king", .string("day-king")), ("games", .int(9))]),
                .object([("name", .string("Mighty Maple")), ("king", .string("mars-king")), ("games", .int(2))]),
              ])
            ),
          ]))))!
    }
  }
#endif

/// Your pitches from `account/pitches` (made, played on, followed; the web's you.js),
/// loaded by your profile and Your pitches: none while pitches are off or signed out, and
/// none on a failure.
enum AccountPitches {
  /// What the load depends on: the account, and whether pitches are on.
  struct Load: Equatable {
    let account: String?
    let on: Bool
    @MainActor init(_ model: GameModel) {
      account = model.account.account?.id
      on = model.socialOn(.pitches)
    }
  }

  /// The kept answer at once (KeptAnswers), asked again behind it when stale: `onFresh`
  /// hears that a newer one is kept (load again to have it).
  @MainActor static func load(_ model: GameModel, onFresh: (@MainActor () -> Void)? = nil) async -> [PitchRecord] {
    guard model.socialOn(.pitches), model.account.account != nil else { return [] }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = PitchCardReview.list() { return review }
    #endif
    return (try? await model.account.api.accountPitches(onFresh: onFresh)) ?? []
  }
}

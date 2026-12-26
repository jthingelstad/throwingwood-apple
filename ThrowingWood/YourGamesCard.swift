import KubbPitch
import KubbRenderer
import SwiftUI

// Your games: who you played and where (the 3.0 polish's Games board, Jamie, 2026-12-11;
// the web's src/ui/your-games.js, word for word through the kit's `GamesWords`). YOUR
// GAMES at the foot of Pick a pitch pushes it.
//
//   The log       signed in: `account/games`, newest first, 20 a page with SHOW 20 MORE.
//                 A row is the pitch (its scene's picture and name, a Quick Pitch's tag,
//                 "Backyard" for a game on a device) and the people, and the day; a tap
//                 pushes the one game.
//   One game      `OneGamePage`.
//   No games yet  one line and the Backyard row with PLAY.
//   A guest       the pitch games this device played today, and one wood strip: "Sign in
//                 to keep your games." SIGN IN keeps each of them for the new account
//                 (`claimSeat`, the member key's proof, as the badge moment's SIGN IN does).

/// A game of the list (the web's .games-row): on a phone a white box with the pitch's
/// picture, its title (or its tag), the people and the day at the right; on a wide page a
/// card, the picture across its top. The picture is faded with the pitch.
struct GameRow: View {
  let model: GameModel
  let game: PlayedGame
  var card = false
  private var scene: String { game.pitch?.scene ?? game.scene ?? "day" }
  private var faded: Double { game.pitch?.faded == true ? 0.4 : 1 }
  var body: some View {
    Group {
      if card {
        VStack(alignment: .leading, spacing: 10) {
          CardPicture(model: model, scene: scene).opacity(faded)
          words(name: 22, ink: true)
          Spacer(minLength: 0)
          day.frame(maxWidth: .infinity, alignment: .trailing).padding(.bottom, 4)
        }
        .modifier(CardPlate())
      } else {
        HStack(spacing: 12) {
          PitchPicture(model: model, scene: scene, size: PickLayout.square).opacity(faded)
          words(name: 20, ink: false)
          day
        }
        .modifier(PickRowPlate())
      }
    }
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  private func words(name: CGFloat, ink: Bool) -> some View {
    VStack(alignment: .leading, spacing: ink ? 4 : 2) {
      Text(game.pitch?.name == nil ? game.pitch?.tag ?? game.pitchTitle : game.pitchTitle)
        .font(displayFont(name, relativeTo: .title3)).foregroundStyle(Color.woodInk)
        .lineLimit(1).minimumScaleFactor(0.6)
      Text(game.rowWords).font(bodyFont(14)).foregroundStyle(ink ? Color.woodInk : Color.woodMuted)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var day: some View {
    Text(GamesWords.day(ms: game.at)).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
  }
}

/// The games one under the other on a phone, two across on a wide page (the web's
/// .games-list: 10 apart, 16 between cards).
private struct GamesGrid<Rows: View>: View {
  let wide: Bool
  @ViewBuilder let rows: Rows
  var body: some View {
    if wide {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) { rows }
        .padding(.trailing, 3)
    } else {
      LazyVStack(spacing: PickLayout.gap) { rows }
    }
  }
}

struct YourGamesPage: View {
  @Bindable var model: GameModel
  @State private var games: [PlayedGame] = []
  @State private var next: String?
  @State private var loaded = false
  @State private var failed = false
  @State private var asking = false
  @State private var status = ""
  @State private var guest: [OnlineGame] = []
  /// A guest's Backyard games of today (GuestBackyardGames), beside the pitch games.
  @State private var backyard: [GuestBackyardGame] = []
  @State private var keeping = false
  /// A first page asked for while another load is out (the refresh after SIGN IN's
  /// claims): asked again once that load ends, so the log is never the one from before.
  @State private var again = false
  @Environment(\.screenGeometry) private var screen
  private var wide: Bool { HomeTabs.wide(width: screen.size.width, height: screen.size.height) }

  private var signedIn: Bool { model.account.signedIn && model.socialOn(.accounts) }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Text(GamesWords.title).cardTitle(wide ? 41 : 30).accessibilityAddTraits(.isHeader).padding(.bottom, wide ? 22 : 16)
        if signedIn { log } else { guestLog }
        if !status.isEmpty {
          Text(status).helperText().padding(.vertical, 10).accessibilityIdentifier("games-status")
        }
      }
      .padding(.horizontal, PickLayout.side).padding(.vertical, 12)
      .frame(maxWidth: wide ? 716 : PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .background(Color.woodPaper.ignoresSafeArea())
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("games-page")
    // the list again from its first page each time the page opens or the account changes
    .task(id: model.account.account?.id) {
      guest = GuestGames.today()
      backyard = GuestGames.backyard()
      if signedIn { await more(first: true) }
    }
  }

  // MARK: signed in

  @ViewBuilder private var log: some View {
    if !loaded {
      if failed && !asking {
        Button(GamesWords.tryAgain) { Task { await more(first: true) } }
          .buttonStyle(WoodButton())
          .accessibilityIdentifier("games-retry")
      }
    } else if games.isEmpty {
      empty
    } else {
      GamesGrid(wide: wide) {
        ForEach(games) { g in
          Group {
            if g.tag != nil {
              Button { model.push(.game(g)) } label: { GameRow(model: model, game: g, card: wide) }.buttonStyle(.gamePlain)
            } else {
              GameRow(model: model, game: g, card: wide)
            }
          }
          .accessibilityIdentifier("games-row")
        }
      }
      if next != nil {
        Button(GamesWords.more) { Task { await more(first: false) } }
          .buttonStyle(WoodButton())
          .frame(maxWidth: .infinity)
          .padding(.top, 12)
          .disabled(asking)
          .accessibilityIdentifier("games-more")
      }
    }
  }

  private func more(first: Bool) async {
    guard !asking else {
      if first { again = true }
      return
    }
    asking = true
    defer {
      asking = false
      if again {
        again = false
        Task { await more(first: true) }
      }
    }
    if first { status = "" }
    do {
      let page: PlayedGamesPage
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        if let review = GamesReview.page(first ? nil : next) {
          page = review
        } else {
          page = try await model.account.api.games(cursor: first ? nil : next)
        }
      #else
        page = try await model.account.api.games(cursor: first ? nil : next)
      #endif
      games = first ? page.games : games + page.games
      next = page.next
      loaded = true
      failed = false
      status = ""
    } catch {
      // a first load that failed is not an empty log: it says so, with TRY AGAIN
      if first || !loaded { failed = true }
      status = GamesWords.failed
    }
  }

  // MARK: empty and guest

  /// No games yet: one line and the Backyard row, so the empty page still has a game on it.
  private var empty: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(GamesWords.empty).font(bodyFont(16)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("games-empty")
      let scene = SceneID.shown(model.selections["scene"])
      let yard = model.lineup
      HStack(spacing: 12) {
        Button(action: model.openBackyard) {
          HStack(spacing: 12) {
            PitchPicture(model: model, scene: scene, size: CGSize(width: 64, height: 40))
            VStack(alignment: .leading, spacing: 2) {
              Text(GamesWords.backyard).font(displayFont(20, relativeTo: .title3)).foregroundStyle(Color.woodInk)
              Text(yard.line(sceneName: sceneWord(scene) ?? scene)).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        PickAct(words: GamesWords.play, label: "\(GamesWords.play), \(GamesWords.backyard)", action: model.playBackyard)
          .accessibilityIdentifier("games-backyard-play")
      }
      .padding(.vertical, 6)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("games-backyard")
    }
  }

  /// Today's guest games, newest first: a pitch game opens its replay, a Backyard game
  /// (kept on this device) opens nothing, as on the web.
  private var guestRows: [(id: String, game: PlayedGame, open: (() -> Void)?)] {
    let pitches = guest.map { g in
      (id: "p-\(g.id)", game: GuestGames.row(g, passes: passes), open: Optional { model.openGame(code: g.code, n: g.n) })
    }
    let yard = backyard.map { g in (id: "d-\(g.at)", game: g.row, open: (() -> Void)?.none) }
    return (pitches + yard).sorted { $0.game.at > $1.game.at }
  }

  @ViewBuilder private var guestLog: some View {
    let rows = guestRows
    if rows.isEmpty {
      empty
    } else {
      GamesGrid(wide: wide) {
        ForEach(rows, id: \.id) { r in
          Group {
            if let open = r.open {
              Button(action: open) { GameRow(model: model, game: r.game, card: wide) }.buttonStyle(.gamePlain)
            } else {
              GameRow(model: model, game: r.game, card: wide)
            }
          }
          .accessibilityIdentifier("games-row")
        }
      }
    }
    // signing in keeps them: shown only while accounts are on
    if model.socialOn(.accounts) {
      VStack(alignment: .leading, spacing: 8) {
        Text(GamesWords.guestStrip).font(bodyFont(16, .bold)).foregroundStyle(Color.woodInk)
        if !rows.isEmpty { Text(GamesWords.guestCome(rows.count)).font(bodyFont(16)).foregroundStyle(Color.woodInk) }
        Button(GamesWords.signIn) { Task { await signInAndKeep() } }
          .buttonStyle(WoodButton())
          .disabled(keeping)
          .accessibilityIdentifier("games-signin")
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.woodHeader)
      .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .clipShape(RoundedRectangle(cornerRadius: 8))
      .padding(.top, 16)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("games-guest")
    }
  }

  private func passes(_ name: String) -> Bool { model.offline?.names.teamPasses(name, players: 1) ?? false }

  /// SIGN IN, then today's games kept for the account (`sendGuestGames`: the Backyard's
  /// sent, the pitches' claimed by their seats' proof); the log follows.
  private func signInAndKeep() async {
    keeping = true
    defer { keeping = false }
    guard await model.signIn() else { return }
    await model.sendGuestGames()
    backyard = GuestGames.backyard()
    await more(first: true)
  }
}

/// A guest's games (the web's src/net/guest-games.js `guestGamesToday`): this device's
/// pitch games of Kubb that ended today, from the kept list (`OnlineGames`), newest first (a
/// mode's are in its own Games).
@MainActor enum GuestGames {
  static func today(now: Date = Date(), calendar: Calendar = .current) -> [OnlineGame] {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = GamesReview.guest() { return review }
    #endif
    return OnlineGames.list().filter { g in
      guard g.variant == nil, let end = g.end else { return false }
      return calendar.isDate(Date(timeIntervalSince1970: Double(end) / 1000), inSameDayAs: now)
    }
  }

  /// Today's Backyard games played as a guest on this device.
  static func backyard(now: Date = Date()) -> [GuestBackyardGame] {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = GamesReview.backyard() { return review }
    #endif
    return GuestBackyardGames().today(now: now)
  }

  /// A kept game as a Your games row: "Won vs Brave Birch" (the other side as the match
  /// showed it; a game kept before 4.0 has its team name alone, judged again by the engine's `passes`; one that fails is the side's default,
  /// "Team B", as `OnlineGameWords.teams` says it).
  static func row(_ g: OnlineGame, passes: (String) -> Bool) -> PlayedGame {
    let other = g.side == "A" ? "B" : g.side == "B" ? "A" : nil
    let them = other.map { k in [PlayedGame.Person(name: g.shown?[k] ?? g.names[k].flatMap { passes($0) ? $0 : nil } ?? gameText("Team \(k)"))] } ?? []
    let won: Bool? = g.winner == nil || g.side == nil ? nil : g.winner == g.side
    return PlayedGame(tag: nil, at: g.end ?? g.at, kind: .pitch, won: won, vs: them)
  }
}

// MARK: one game

/// One game (the Games board's "One game"): its pitch at the top (a tap opens the pitch's
/// card; FOLLOW for a pitch you do not follow yet), "You won", "Today at 7:40 PM · 2 v 2 ·
/// king down on turn 11.", the players by team ("You", "14 games with you"; a tap on a
/// player opens their profile; a guest, a bot or a deleted account has no chevron), then
/// REPLAY, SHARE and PLAY HERE AGAIN. A pitch that faded shows its picture faded, with no
/// FOLLOW and no PLAY HERE AGAIN; REPLAY still works.
struct OneGamePage: View {
  @Bindable var model: GameModel
  let game: PlayedGame
  @State private var found: TagGame?
  @State private var attempt = 0
  @State private var record: PitchRecord?
  @State private var status = ""
  @State private var follows: Bool?
  @State private var following = false
  @Environment(\.screenGeometry) private var screen

  private var faded: Bool { game.pitch?.faded == true }
  private var code: String? { faded ? nil : game.pitch?.code }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        if let found {
          head
          VStack(alignment: .leading, spacing: 4) {
            Text(GamesWords.result(found, mySide: mySide(found))).cardTitle(HomeTabs.wide(width: screen.size.width, height: screen.size.height) ? 41 : 30)
              .accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier("games-result")
            Text(GamesWords.line(found)).font(bodyFont(16)).foregroundStyle(Color.woodInk)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("games-line")
          }
          team("A", found)
          team("B", found)
          acts(found)
        } else if !status.isEmpty {
          Text(status).helperText().accessibilityIdentifier("games-status")
          if status == GamesWords.failed {
            Button(GamesWords.tryAgain) {
              status = ""
              attempt += 1
            }
            .buttonStyle(WoodButton())
            .accessibilityIdentifier("games-retry")
          }
        }
      }
      .padding(.horizontal, PickLayout.side).padding(.vertical, 12)
      .frame(maxWidth: HomeTabs.wide(width: screen.size.width, height: screen.size.height) ? 716 : PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .background(Color.woodPaper.ignoresSafeArea())
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("games-one")
    .task(id: attempt) { await load() }
  }

  /// The pitch at the top: a tap opens its card, FOLLOW at the right.
  private var head: some View {
    let scene = game.pitch?.scene ?? record?.scene
    let line = [sceneWord(scene), record?.maker.map { GamesWords.madeBy($0.name) }].compactMap { $0 }
      .joined(separator: " · ")
    let top = HStack(spacing: 12) {
      PitchPicture(model: model, scene: scene ?? "day", size: CGSize(width: 88, height: 56))
        .opacity(faded ? 0.4 : 1)
      VStack(alignment: .leading, spacing: 2) {
        Text(game.pitch?.name == nil ? game.pitch?.tag ?? game.pitchTitle : game.pitchTitle)
          .font(displayFont(26, relativeTo: .title3)).foregroundStyle(Color.woodInk)
          .lineLimit(1).minimumScaleFactor(0.6)
        if !line.isEmpty { Text(line).font(bodyFont(14)).foregroundStyle(Color.woodInk) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .contentShape(Rectangle())
    return HStack(spacing: 8) {
      if let code {
        Button { model.push(.pitch(code)) } label: { top }.buttonStyle(.gamePlain)
          .accessibilityIdentifier("games-pitch")
      } else {
        top.accessibilityIdentifier("games-pitch")
      }
      if follows == false || following {
        Button(following ? GamesWords.following : GamesWords.follow) { Task { await follow() } }
          .buttonStyle(WoodButton(side: 8))
          .disabled(following)
          .accessibilityIdentifier("games-follow")
      }
    }
  }

  private func mine(_ g: TagGame) -> TagGame.Seat? {
    guard let me = model.account.account?.tag else { return nil }
    return g.players.first { $0.tag != nil && $0.tag == me }
  }
  private func mySide(_ g: TagGame) -> String? { game.kind == .watched ? nil : mine(g)?.side }

  @ViewBuilder private func team(_ side: String, _ g: TagGame) -> some View {
    let seats = g.players.filter { $0.side == side }
    if !seats.isEmpty {
      let me = mine(g)
      let faces = Dictionary(
        (game.with + game.vs).compactMap { p in p.tag.flatMap { t in p.king.map { (t, $0) } } },
        uniquingKeysWith: { a, _ in a })
      VStack(alignment: .leading, spacing: 0) {
        SectionHead(GamesWords.team(side)).padding(.bottom, 2)
        ForEach(Array(seats.enumerated()), id: \.offset) { _, p in
          let isMe = me != nil && p == me
          let link = !p.bot && !p.gone && p.tag != nil && !isMe
          let row = PersonRow(
            name: Self.name(p), king: nil, face: face(p, isMe: isMe, faces: faces),
            line: isMe ? GamesWords.you : p.withYou.map(GamesWords.withYou), chevron: link)
          Group {
            if link, let tag = p.tag {
              Button { model.push(.tag(tag)) } label: { row }.buttonStyle(.gamePlain)
            } else {
              row
            }
          }
          .accessibilityIdentifier("games-person-\(side)")
          .hairlineRow()
        }
      }
    }
  }

  /// A seat as a row says them: a bot by its name, a deleted account by its tag.
  private static func name(_ p: TagGame.Seat) -> String {
    if p.bot { return p.name ?? gameText("Bot") }
    if p.gone { return p.tag ?? TagWords.aPlayer }
    return p.name ?? p.tag ?? TagWords.aGuest
  }

  /// A bot's face at its level, yours, a player's from the row's people, else a guest's.
  private func face(_ p: TagGame.Seat, isMe: Bool, faces: [String: String]) -> PitchFace {
    if p.bot { return .bot(level: p.level ?? "club") }
    if isMe { return .card(king: model.account.account?.card?.king ?? "day-king") }
    if let tag = p.tag, let king = faces[tag] { return .card(king: king) }
    return .guest
  }

  @ViewBuilder private func acts(_ g: TagGame) -> some View {
    let canReplay = !g.expired && g.replay
    VStack(spacing: 10) {
      HStack(spacing: 10) {
        if canReplay {
          Button {
            if let code = game.pitch?.code, let n = g.n {
              model.openGame(code: code, n: n, tag: g.tag)
            } else if let kept = g.kept {
              model.openKept(kept, link: Tags.link(g.tag))
            }
          } label: {
            Text(GamesWords.replay).frame(maxWidth: .infinity)
          }
          .buttonStyle(WoodButton())
          .accessibilityIdentifier("games-replay")
        }
        if let link = Tags.link(g.tag) {
          ShareLink(item: link) { Text(GamesWords.share).frame(maxWidth: .infinity) }
            .buttonStyle(WoodButton())
            .accessibilityIdentifier("games-share")
        }
      }
      if let code {
        Button {
          guard let link = PitchLink(code) else { return }
          model.homePath = []
          model.join(link)
        } label: {
          Text(GamesWords.again).frame(maxWidth: .infinity)
        }
          .buttonStyle(WoodButton(accent: true))
          .accessibilityIdentifier("games-again")
      }
    }
    .padding(.top, 6)
  }

  // MARK: asking

  private func load() async {
    guard let tag = game.tag else {
      status = GamesWords.gone
      return
    }
    var outcome: TagOutcome?
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      outcome = GamesReview.lookUp(tag)
    #endif
    if outcome == nil { outcome = await model.account.api.lookUpTag(tag) }
    guard case .found(.game(let g))? = outcome else {
      status = outcome == TagOutcome.none ? GamesWords.gone : GamesWords.failed
      return
    }
    if let code = game.pitch?.code {
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        record = GamesReview.record(code)
      #endif
      if record == nil { record = (try? await model.account.api.pitchRecord(code: code)) ?? nil }
    }
    found = g
    status = ""
    // FOLLOW for a lasting pitch you do not follow yet, signed in
    if let code, model.account.signedIn, model.socialOn(.pitches), record?.quick != true {
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        if GamesReview.mode != nil {
          follows = false
          return
        }
      #endif
      follows = (try? await WatchCalls(send: model.account.api.sendCall).watching()).map { $0.contains { $0.code == code } }
    }
  }

  private func follow() async {
    guard let code else { return }
    following = true
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if GamesReview.mode != nil { return }
    #endif
    do {
      try await WatchCalls(send: model.account.api.sendCall).watch(code)
    } catch {
      following = false
    }
  }
}

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  /// GAMES_REVIEW (simulator only, with REVIEW_ACCOUNT and SOCIAL=accounts,pitches): Your
  /// games with invented games and people, no api asked. `log`: the log and its games;
  /// `empty`: no games yet; `guest`: a guest's games of today, two on pitches and one in the Backyard.
  enum GamesReview {
    static var mode: String? { ProcessInfo.processInfo.environment["GAMES_REVIEW"] }
    static let day = 86_400_000
    static var now: Int { Int(Date().timeIntervalSince1970 * 1000) }

    static func page(_ cursor: String?) -> PlayedGamesPage? {
      guard let mode else { return nil }
      if mode == "empty" { return PlayedGamesPage() }
      let p = { (name: String?, tag: String?, scene: String, code: String?, faded: Bool) -> JS in
        .object([
          ("name", name.map(JS.string) ?? .null), ("tag", tag.map(JS.string) ?? .null), ("scene", .string(scene)),
          ("code", code.map(JS.string) ?? .null), ("faded", .bool(faded)),
        ])
      }
      let who = { (names: [String]) -> JS in
        .array(names.map { n in
          n.hasSuffix(gameText(" Bot"))
            ? .object([("name", .string(n)), ("bot", .string(n.split(separator: " ")[0].lowercased()))])
            : .object([
              ("name", .string(n)), ("king", .string("snow-king")),
              ("tag", .string(tag(n))),
            ])
        })
      }
      let g = { (tag: String, at: Int, kind: String, won: Bool?, pitch: JS?, with: [String], vs: [String]) -> JS in
        .object([
          ("tag", .string(tag)), ("at", .int(at)), ("kind", .string(kind)), ("won", won.map(JS.bool) ?? .null),
          ("pitch", pitch ?? .null), ("with", who(with)), ("vs", who(vs)),
        ])
      }
      let games: [JS] = [
        g("#G4MEZ7WX", now - 3_600_000, "pitch", true, p("Frosty Lantern", "#PB4CDF6G", "snow", "b4cdf6ghjk2m", false),
          ["Kai Halvorsen"], ["Jo Berg", "Noor Haddad"]),
        g("#G7KQ2MXA", now - 5_400_000, "device", true, nil, [], [gameText("Club Bot")]),
        g("#G9RT3WQP", now - day, "pitch", false, p("Kelp Cove", "#PK7MPQ2R", "beach", "k7mpq2rstwxz", false), [], ["Sam Ortiz"]),
        g("#G2PM5PQ9", now - 2 * day, "pitch", true, p(nil, "#PM5PQ9BJ", "day", nil, false), [], ["Brave Birch"]),
        g("#G3XD8ZNR", now - 4 * day, "watched", nil, p("Cup Final", "#PX9RTV3W", "night", nil, true), [], ["Ana Moreau", "Lukas Brandt"]),
        g("#G5HT6BCD", now - 9 * day, "pitch", true, p("Gym Night", "#PG3HJK4M", "neon", "x9rtv3wqpm7n", false),
          ["Jo Berg"], ["Kai Halvorsen", "Sam Ortiz"]),
      ]
      return (try? JSONNode.parse(
        ASCIIJSON.encode(JS.object([("games", .array(games)), ("next", cursor == nil ? .string("more") : .null)]))
      )).map(PlayedGamesPage.read)
    }

    /// An invented player's tag, from their name.
    static func tag(_ name: String) -> String {
      "#Q" + String((name.uppercased().filter { Tags.alphabet.contains($0) } + "234567").prefix(5)) + "23"
    }

    static func lookUp(_ tag: String) -> TagOutcome? {
      guard mode != nil else { return nil }
      if mode == "gone" { return TagOutcome.none }
      if mode == "offline" { return .failed }
      let text = ##"""
        {"kind":"game","game":{"tag":"\##(tag)","n":3,"at":\##(now - 3_600_000),
        "pitch":{"tag":"#PB4CDF6G","name":"Frosty Lantern"},
        "result":{"winner":"A","turn":11,"how":"king"},
        "players":[{"side":"A","name":"Brave Birch","tag":"#K7QM3RXT"},
        {"side":"A","name":"Kai Halvorsen","tag":"\##(Self.tag("Kai Halvorsen"))","withYou":14},
        {"side":"B","name":"Jo Berg","tag":"\##(Self.tag("Jo Berg"))","withYou":9},
        {"side":"B","name":"Noor Haddad","tag":"\##(Self.tag("Noor Haddad"))","withYou":1}]},"replay":{"v":1}}
        """##
      return (try? JSONNode.parse(text)).flatMap(TagAnswer.read).map(TagOutcome.found)
    }

    static func record(_ code: String) -> PitchRecord? {
      guard mode != nil else { return nil }
      return PitchCardReview.list()?.first { $0.code == code } ?? PitchCardReview.fake(
        code, "Frosty Lantern", "snow", .open, last: now - 3_600_000, plays: 4)
    }

    static func guest() -> [OnlineGame]? {
      guard mode == "guest" else { return nil }
      return [
        OnlineGame(
          code: "k7mpq2rstwxz", n: 2, at: now - 3_000_000, side: "A", names: ["A": "Salty Moss", "B": "Brave Birch"],
          winner: "A", end: now - 2_400_000),
        OnlineGame(
          code: "b4cdf6ghjk2m", n: 5, at: now - 7_000_000, side: "B", names: ["A": "Lucky Larch", "B": "Salty Moss"],
          winner: "A", end: now - 6_000_000),
      ]
    }
    /// Beside them, a Backyard game played as the guest (GuestBackyardGames).
    static func backyard() -> [GuestBackyardGame]? {
      guard mode == "guest" else { return nil }
      return [
        GuestBackyardGame(
          at: now - 4_500_000, won: false, vs: [gameText("Pro Bot"), "Pro Bot 2"], with: [gameText("Club Bot")], scene: "night",
          key: nil, message: nil)
      ]
    }
  }
#endif

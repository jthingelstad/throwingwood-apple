import Foundation
import KubbPitch
import Observation

// A mode's games, for the Games tab that stands in Pitches' place while a mode is picked
// (the web's src/ui/look/modes.jsx GamesScreen, src/modes/saves.js and online-games.js, its
// docs/MODES.md "Games"): the game kept on this device and the last ones finished here,
// with those the account has with other people and its pitches nobody has come to yet.

/// One game, as the list says it.
public struct ModeGameRow: Identifiable, Equatable, Sendable {
  /// Where a row leads: this device's kept game or the replay of one finished here (a
  /// `HandGame.Mode`), a pitch by its code, or the replay of one of its games.
  public enum Place: Equatable, Sendable { case kept(String), replay(String), pitch(String), game(String, Int) }
  public let id: String
  public let at: Date
  public let open: Bool
  /// It waits for this player; an open game that does not is no part of the tab's count.
  public var yours = true
  public let name: String
  let line: String
  /// The word at the right: of an open game, and of one whose replay is on this device.
  public let go: String
  /// Nil for one that only says how it ended.
  public let place: Place?

  /// "Bottom of the 4th, 3 to 3 · 9 innings · Dec 24".
  public var words: String { [line, ModeGamesWords.day(at)].filter { !$0.isEmpty }.joined(separator: " · ") }
}

public enum ModeGamesWords {
  public static var title: String { gameText("Games") }
  public static func label(_ n: Int) -> String { n > 0 ? gameText("Pitches: \(n) to finish") : BarWords.tab(.pitches) }
  /// On the tab's mark.
  public static func count(_ n: Int) -> String { n > 9 ? "9+" : String(n) }
  public static var open: String { gameText("To finish") }
  public static var done: String { gameText("Finished") }
  public static var resume: String { gameText("RESUME") }
  public static func none(_ name: String) -> String { gameText("No games of \(name) yet.") }
  public static var noticesOff: String { gameText("Get a note when it is your turn.") }
  public static var noticesOn: String { gameText("You get a note when it is your turn.") }
  /// The web's line names the browser; Settings says it this way for a device.
  public static var noticesDenied: String { gameText("Allow notifications for Throwing Wood in Settings to get reminders here.") }
  public static var noticesFailed: String { gameText("That did not work. Try again.") }
  public static var turnOn: String { gameText("TURN ON") }
  public static var turnOff: String { gameText("TURN OFF") }

  static func versus(_ name: String) -> String { gameText("You vs \(name)") }
  /// "You vs Kai and 2 more" (the web's online-games.js): the people in it, or the
  /// computers when nobody else was there.
  static func versus(_ names: [String]) -> String {
    let line = versus(names.first ?? gameText("somebody"))
    return names.count > 1 ? line + " " + LobbyWords.more(names.count - 1) : line
  }
  static func bots(level: String?, rivals: Int?) -> String {
    let bot = SeatWords.botName(level)
    if let rivals, rivals > 1 { return gameText("You vs \(rivals) \(bot)s") }
    return versus(bot)
  }
  static func day(_ at: Date) -> String {
    at.formatted(.dateTime.month(.abbreviated).day().locale(ScreenWords.shared.locale(english: "en_US")))
  }
}

/// The "your turn" notices as this device has them (the web's src/modes/turn-notices.js).
public enum TurnNotices: Equatable, Sendable {
  case on, off, denied
  /// Nil where there is nothing to offer. `account`: the account's own switch, for all its
  /// devices; this one must be allowed to show them too.
  public static func now(account: Bool?, allowed: Bool, refused: Bool) -> TurnNotices? {
    guard let account else { return nil }
    if refused { return .denied }
    return account && allowed ? .on : .off
  }
}

/// A game finished on this device, kept for the list.
struct FinishedModeGame: Codable, Equatable {
  /// The game's last hash.
  let id: String
  let at: Date
  let brief: String
  var level: String?
  var rivals: Int?
  /// The api's id for it, once it has the game: the account's list has it too then.
  var sent: String?
}

@MainActor enum ModeGamesStore {
  static let most = 12
  static func file(_ variant: String, in directory: URL) -> URL { directory.appending(path: variant + ".games") }

  static func finished(_ variant: String, in directory: URL) -> [FinishedModeGame] {
    guard let data = try? Data(contentsOf: file(variant, in: directory)) else { return [] }
    return (try? JSONDecoder().decode([FinishedModeGame].self, from: data)) ?? []
  }
  private static func write(_ games: [FinishedModeGame], _ variant: String, in directory: URL) {
    try? JSONEncoder().encode(games).write(to: file(variant, in: directory), options: .atomic)
  }

  static func add(_ game: FinishedModeGame, to variant: String, in directory: URL) {
    let rest = finished(variant, in: directory).filter { $0.id != game.id }
    write(Array(([game] + rest).prefix(most)), variant, in: directory)
  }

  static func sent(_ game: String, as id: String, _ variant: String, in directory: URL) {
    var games = finished(variant, in: directory)
    guard let i = games.firstIndex(where: { $0.id == game }) else { return }
    games[i].sent = id
    write(games, variant, in: directory)
  }

  /// The api has taken a recorded game, at once or on a later visit (SoloRecordings).
  static func sent(owner: String, message: String, id: String) {
    guard let g = try? JSONNode.parse(message), let last = g["hashes"]?.items.last?.string,
      let start = g["start"]?.string, let variant = try? JSONNode.parse(start)["opts"]?["variant"]?.string
    else { return }
    sent(last, as: id, variant, in: ModeLaunch.directory(owner: owner))
  }

  /// The computers of a snapshot's match: their level, and how many where they are many.
  private static func bots(_ opts: JSONNode?) -> (level: String?, rivals: Int?) {
    let many = opts?["variantOptions"]?["players"]?.items ?? []
    let level = opts?["computer"]?.string ?? many.last?["level"]?.string
      ?? opts?["teams"]?["B"]?["players"]?.items.first?["level"]?.string
    return (level, many.count > 1 ? many.count - 1 : nil)
  }

  /// The games finished here, and which of them can be played again: each game of a mode
  /// keeps its last one whole (`MatchSave.finishedMatch`), a guest's too. One from before
  /// this list was kept is added to it.
  static func done(_ variant: String, in directory: URL) -> (games: [FinishedModeGame], replays: [String: String]) {
    var games = finished(variant, in: directory), replays: [String: String] = [:]
    for mode in HandGame.Mode.allCases where mode.variant == variant {
      let save = MatchSave(file: directory.appending(path: mode.rawValue + ".json"))
      guard let match = save.finishedMatch(), match.complete, let id = match.finalHash else { continue }
      replays[id] = mode.rawValue
      guard !games.contains(where: { $0.id == id }) else { continue }
      let (level, rivals) = bots((try? JSONNode.parse(match.start))?["opts"])
      let at = try? FileManager.default.attributesOfItem(atPath: save.finishedFile.path)[.modificationDate] as? Date
      games.append(FinishedModeGame(
        id: id, at: at ?? .distantPast, brief: match.winner == "A" ? GamesWords.youWon : GamesWords.youLost,
        level: level, rivals: rivals))
    }
    return (games, replays)
  }

  /// The games under way here, King Race's and Kubb 99's apart.
  static func kept(_ variant: String, in directory: URL) -> [ModeGameRow] {
    HandGame.Mode.allCases.filter { $0.variant == variant }.compactMap { mode in
      let save = MatchSave(file: directory.appending(path: mode.rawValue + ".json"))
      guard (try? save.holdsUnfinished()) == true, let text = try? save.read() else { return nil }
      let opts = (try? JSONNode.parse(text))?["opts"], (level, rivals) = bots(opts)
      let brief = try? String(contentsOf: directory.appending(path: mode.rawValue + ".brief"), encoding: .utf8)
      let at = try? FileManager.default.attributesOfItem(atPath: save.file.path)[.modificationDate] as? Date
      return ModeGameRow(
        id: "kept-" + mode.rawValue, at: at ?? .distantPast, open: true,
        name: ModeGamesWords.bots(level: level, rivals: rivals),
        line: brief ?? "", go: ModeGamesWords.resume, place: .kept(mode.rawValue))
    }
  }
}

/// What the api lists of a mode for this account.
struct OnlineModeGames {
  var games: [JSONNode] = []
  var pitches: [JSONNode] = []

  /// Both lists: the games decide, a pitch list that fails is left out. The newest five
  /// pages, since a game that waits for this player may have begun long before the last.
  @MainActor static func load(_ variant: String, api: AccountAPI) async throws -> OnlineModeGames {
    // (every mode's pitches are one answer, kept: only this mode's show here)
    async let pitches = try? api.keptRead(AccountAPI.pitchesKey)
    var games: [JSONNode] = [], next: String?
    for page in 0..<5 {
      var query = [URLQueryItem(name: "variant", value: variant)]
      if let next { query.append(.init(name: "cursor", value: next)) }
      let answer: JSONNode
      do {
        answer = page == 0 ? try await api.keptRead(AccountAPI.gamesKey(variant), young: true)
          : try await api.send("account/games", query: query)
      } catch {
        if page == 0 { throw error }
        break
      }
      games += answer["games"]?.items ?? []
      guard let more = answer["next"]?.string, more != next else { break }
      next = more
    }
    return OnlineModeGames(games: games, pitches: (await pitches?["pitches"]?.items ?? []).filter { $0["variant"]?.string == variant })
  }

  /// The rows, newest first. A finished one is played again (as on Android). Of the others
  /// only a pitch's newest match opens, and none on a pitch that has faded. A game against the computer is on no pitch; one of `listed`, the api's ids of
  /// those this device lists itself, is left to it.
  func rows(listed: Set<String> = []) -> [ModeGameRow] {
    func code(_ node: JSONNode?) -> String? { node?["code"]?.string.flatMap { PitchLink($0)?.code == $0 ? $0 : nil } }
    func date(_ ms: Double) -> Date { Date(timeIntervalSince1970: ms / 1000) }
    var newest: [String: Int] = [:]
    for g in games {
      guard let c = code(g["pitch"]), let n = g["n"]?.int else { continue }
      newest[c] = max(n, newest[c] ?? n)
    }
    var rows: [ModeGameRow] = games.compactMap { g in
      guard let at = g["at"]?.double ?? g["started"]?.double else { return nil }
      let over = g["over"]?.bool == true
      var line = ""
      if over {
        line = g["won"]?.bool.map { $0 ? GamesWords.youWon : GamesWords.youLost } ?? ModeGamesWords.done
        if g["old"]?.bool == true { line = gameText("\(line) · Old rules, no chips") }
      }
      func said(_ line: String) -> String {
        guard let innings = g["options"]?["innings"]?.int else { return line }
        return line + " · " + ScreenWords.shared.label("\(innings) innings")
      }
      let vs = g["vs"]?.items ?? [], other = vs.first
      // everybody else in it who is a person, else its computers
      let people = vs.filter { $0["bot"]?.string == nil }.compactMap { $0["name"]?.string }
      let against = !people.isEmpty ? people : vs.compactMap { $0["bot"]?.string.map { SeatWords.botName($0) } }
      guard let c = code(g["pitch"]) else {
        guard let id = g["id"]?.string, over, !listed.contains(id) else { return nil }
        return ModeGameRow(
          id: id, at: date(at), open: false, yours: false,
          name: ModeGamesWords.versus(SeatWords.botName(other?["bot"]?.string)), line: said(line), go: "", place: nil)
      }
      let n = g["n"]?.int, name = people.first ?? gameText("somebody")
      let here = g["pitch"]?["faded"]?.bool != true && n != nil && newest[c] == n
      let turn = g["turn"]?.string, yours = !over && turn != nil && turn == g["side"]?.string
      if !over { line = yours ? gameText("Your turn") : turn != nil ? gameText("\(name)'s turn") : gameText("Under way") }
      let again = over && (n ?? 0) > 0
      return ModeGameRow(
        id: c + ":" + String(n ?? 0), at: date(at), open: !over && here, yours: yours,
        name: ModeGamesWords.versus(against), line: said(line),
        go: again ? GamesWords.replay : yours ? gameText("PLAY") : gameText("OPEN"),
        place: again ? .game(c, n ?? 0) : here ? .pitch(c) : nil)
    }
    for p in pitches {
      guard let c = code(p), p["faded"]?.double == nil, p["faded"]?.bool != true, newest[c] == nil,
        (p["games"]?.int ?? 0) == 0 else { continue }
      rows.append(.waiting(c, at: date(p["made"]?.double ?? 0)))
    }
    return rows.sorted { $0.at > $1.at }
  }
}

/// A guest's games with other people, which are on no account's list: this device's own
/// (`OnlineGames`), and the pitch nobody else has come to yet.
struct GuestModeGames {
  var games: [OnlineGame] = []
  var waiting: String?

  @MainActor static func here(_ variant: String, player: Account?, defaults: UserDefaults) -> GuestModeGames {
    let games = OnlineGames.list(defaults).filter { $0.variant == variant && $0.guest == true }
    // once a player has a profile their own list has theirs, and here stay those to finish
    guard player?.card == nil else { return GuestModeGames(games: games.filter { $0.end == nil }) }
    let recent = player == nil ? BaseballPlayer.recent(variant, owner: nil, defaults: defaults)?.code : nil
    return GuestModeGames(games: games, waiting: games.contains { $0.code == recent } ? nil : recent)
  }

  /// The pitches there may be something to go back to on, newest first.
  var open: [String] {
    var seen = Set<String>()
    return (waiting.map { [$0] } ?? []) + games.filter { seen.insert($0.code).inserted && $0.end == nil }.map(\.code)
  }

  /// As `OnlineModeGames.rows` says the account's. `gone`: pitches that are there no more.
  @MainActor func rows(gone: Set<String>, names: Names?) -> [ModeGameRow] {
    let open = Set(open).subtracting(gone)
    func date(_ ms: Int) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
    var rows: [ModeGameRow] = games.compactMap { g in
      // everybody else in it who is a person: one, or in Kubb 99 up to seven, or none
      let others = g.names.filter { $0.key != (g.side ?? "B") }.sorted { $0.key < $1.key }
        .map { names?.teamPasses($0.value, players: 1) == true ? $0.value : gameText("somebody") }
      let against = !others.isEmpty || g.names.isEmpty ? others : [gameText("Computers")]
      let over = g.end != nil, here = !over && open.contains(g.code) && g.n == games.first { $0.code == g.code }?.n
      guard over || here else { return nil }
      let line = !over ? gameText("Under way")
        : g.winner == nil || g.side == nil ? ModeGamesWords.done : g.winner == g.side ? GamesWords.youWon : GamesWords.youLost
      return ModeGameRow(
        id: g.code + ":" + String(g.n), at: date(g.end ?? g.at), open: here, yours: false, name: ModeGamesWords.versus(against),
        line: line, go: over ? GamesWords.replay : gameText("OPEN"), place: over ? .game(g.code, g.n) : .pitch(g.code))
    }
    if let waiting, open.contains(waiting) { rows.append(.waiting(waiting, at: Date())) }
    return rows
  }
}

extension ModeGameRow {
  /// A pitch of this player's nobody else has come to yet.
  static func waiting(_ code: String, at: Date) -> ModeGameRow {
    ModeGameRow(id: code, at: at, open: true, yours: false, name: gameText("Waiting for a friend"),
                line: gameText("Send the link again, or play when they come."), go: gameText("OPEN"), place: .pitch(code))
  }
}

/// The modes' games as Home has them now: this device's read again whenever Home is back,
/// the account's as the api last listed them.
@Observable @MainActor public final class ModeGames {
  private var owner: String?
  private var online: [String: OnlineModeGames] = [:]
  private var here: [String: (kept: [ModeGameRow], finished: [FinishedModeGame], replays: [String: String])] = [:]
  private var guest: [String: GuestModeGames] = [:]
  /// A guest's pitches the api says are there no more.
  private var gone: Set<String> = []
  @ObservationIgnored private var names: Names?
  @ObservationIgnored private let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    SoloRecordings.shared.taken = { ModeGamesStore.sent(owner: $0, message: $1, id: $2) }
  }

  public func rows(_ variant: String) -> [ModeGameRow] {
    let (kept, finished, replays) = here[variant] ?? ([], [], [:])
    let done = finished.map { game in
      let replay = replays[game.id]
      return ModeGameRow(
        id: game.id, at: game.at, open: false, yours: false,
        name: ModeGamesWords.bots(level: game.level, rivals: game.rivals), line: game.brief,
        go: replay == nil ? "" : GamesWords.replay, place: replay.map { .replay($0) })
    }
    let others = online[variant]?.rows(listed: Set(finished.compactMap(\.sent))) ?? []
    let theirs = Set(others.map(\.id)), mine = guest[variant]?.rows(gone: gone, names: names) ?? []
    return (kept + done + others + mine.filter { !theirs.contains($0.id) }).sorted { $0.at > $1.at }
  }

  /// The tab's count: those that wait for this player.
  public func toFinish(_ variant: String) -> Int { rows(variant).count { $0.open && $0.yours } }

  /// This device's games of these modes again, and nothing of another player's.
  public func refresh(_ variants: [String], player: Account?, names: Names? = nil) {
    self.names = names
    if owner != player?.id {
      owner = player?.id
      online = [:]
      here = [:]
    }
    let directory = ModeLaunch.directory(player: player)
    for id in variants {
      let (games, replays) = ModeGamesStore.done(id, in: directory)
      here[id] = (ModeGamesStore.kept(id, in: directory), games, replays)
      guest[id] = .here(id, player: player, defaults: defaults)
    }
  }

  /// The account's games of a mode, and which of a guest's pitches are still there. What
  /// was there stays when the api does not answer.
  public func load(_ variant: String, api: AccountAPI, player: Account?) async {
    #if DEBUG
      if let made = Self.review?[variant] {
        online[variant] = OnlineModeGames(games: made["games"]?.items ?? [], pitches: made["pitches"]?.items ?? [])
        return
      }
    #endif
    for code in guest[variant]?.open.prefix(5) ?? [] where !gone.contains(code) {
      do {
        let answer = try await api.send("pitch/\(code)", query: [.init(name: "variant", value: "any")])
        guard PitchRecord.read(answer["pitch"])?.faded != nil else { continue }
      } catch {
        guard (error as? PitchError)?.code == "no-pitch" else { continue }
      }
      gone.insert(code)
      BaseballPlayer.forget(code, variant, owner: nil, defaults: defaults)
    }
    guard let id = player?.id, id == owner, let got = try? await OnlineModeGames.load(variant, api: api), id == owner
    else { return }
    online[variant] = got
  }

  #if DEBUG
    /// A screen test's games with other people, by mode, as the api would list them.
    private static let review = ProcessInfo.processInfo.environment["MODE_GAMES_REVIEW"].flatMap { try? JSONNode.parse($0) }
  #endif
}

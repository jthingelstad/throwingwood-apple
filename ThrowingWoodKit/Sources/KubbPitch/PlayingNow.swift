import Foundation

/// Playing now (Throwing Wood 2.1, the plan's "Finding a game"; the web's
/// src/net/finding.js `readOpen` and src/ui/playing-now.js, their words and rules): the
/// pitch server's `GET /open` with the sections 2.1 added beside `games` (PROTOCOL.md
/// section 5 "open" and section 4b "House pitches").
///
/// - `house`: the three house pitches, Beginner, Club and Pro, each as the copy a
///   newcomer should open, with how many are on it now. OPEN goes there.
/// - `join`: open games waiting for players, with the bots' level and the seats free.
/// - `watch`: open games under way, with the score so far; WATCH opens it as an observer.
///
/// A section is nil when the server sent none (its switch off, or a server before 2.1):
/// the screen then shows the older `games` list (`OpenGames`). Never a name, a member id
/// or a place: rows the server sends out of shape are left out.
public struct OpenList: Equatable, Sendable {
  public var now: Int
  public var games: [OpenGame]
  public var house: [HousePitch]?
  public var join: [ListedGame]?
  public var watch: [ListedGame]?
  public init(
    now: Int, games: [OpenGame], house: [HousePitch]? = nil, join: [ListedGame]? = nil, watch: [ListedGame]? = nil
  ) {
    self.now = now
    self.games = games
    self.house = house
    self.join = join
    self.watch = watch
  }
  /// The server sent any 2.1 section: Playing now takes the place of the older list.
  public var isPlayingNow: Bool { house != nil || join != nil || watch != nil }
}

/// One house pitch as `GET /open` names it: the copy of the house a newcomer should open.
public struct HousePitch: Equatable, Sendable, Identifiable {
  public let pitch: String
  public let level: String
  public let players, watchers: Int
  public let playing: Bool
  public var id: String { level }
  public init(pitch: String, level: String, players: Int, watchers: Int, playing: Bool) {
    self.pitch = pitch
    self.level = level
    self.players = players
    self.watchers = watchers
    self.playing = playing
  }
}

/// One open game in Playing now's Join or Watch section.
public struct ListedGame: Equatable, Sendable, Identifiable {
  public let pitch: String
  public let players, seats, free: Int
  /// The bots' level there (`beginner`, `club`, `pro` or `mixed`), nil when no bot plays.
  public let level: String?
  /// The host's country, once player cards exist.
  public let country: String?
  /// The score so far (Watch), as the host last sent it.
  public let score: (a: Int, b: Int)?
  /// The pitch's scene, when the server lists it (an id like the engine's, else nil):
  /// Playing now's picture (2.1.2, scene first; the web's finding.js `SCENE_ID`).
  public let scene: String?
  /// The pitch has a PIN (PROTOCOL.md 4c, the entry's `pin: true`; anything else is
  /// false): Playing now shows a lock, and its link's join asks for the PIN.
  public let pin: Bool
  public var id: String { pitch }
  public init(
    pitch: String, players: Int, seats: Int, free: Int, level: String?, country: String?, score: (a: Int, b: Int)?,
    scene: String? = nil, pin: Bool = false
  ) {
    self.scene = scene
    self.pin = pin
    self.pitch = pitch
    self.players = players
    self.seats = seats
    self.free = free
    self.level = level
    self.country = country
    self.score = score
  }
  public static func == (x: Self, y: Self) -> Bool {
    x.pitch == y.pitch && x.players == y.players && x.seats == y.seats && x.free == y.free && x.level == y.level
      && x.country == y.country && x.scene == y.scene && x.pin == y.pin && x.score?.a == y.score?.a && x.score?.b == y.score?.b
  }
}

public enum PlayingNow {
  /// What Playing now shows (the 2.1.2 States board; the web's `listState`): grey rows
  /// shaped like real ones while the first answer is out; the list; `empty` when nobody
  /// is on a pitch to join or watch (the house pitches still show); `offline` when the
  /// device is, with nothing kept; `failed` when a load failed; `stale` when one failed
  /// with the last good list kept (shown dimmed, with its time).
  public enum ListState: Equatable, Sendable { case loading, list, empty, offline, failed, stale }
  public static func listState(_ open: OpenList?, failed: Bool, online: Bool = true) -> ListState {
    if failed { return open != nil ? .stale : online ? .failed : .offline }
    guard let open else { return .loading }
    if let join = open.join, let watch = open.watch, join.isEmpty, watch.isEmpty { return .empty }
    return .list
  }
  /// The URL errors that mean the device has no connection at all.
  static let offlineCodes: Set<URLError.Code> = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed]
  /// The house levels, in the order the list shows them.
  public static let houseLevels = ["beginner", "club", "pro"]
  static var levelWord: [String: String] { ["beginner": gameText("Beginner"), "club": gameText("Club"), "pro": gameText("Pro"), "mixed": gameText("Mixed")] }

  // MARK: - The words (the web's FIND_WORDS)

  public static var title: String { gameText("Playing now") }
  public static var houseTitle: String { gameText("House pitches") }
  public static var houseLead: String {
    gameText("Always open, with bots ready at each level. Open one and play at once; people play together and bots fill the empty seats.")
  }
  public static var joinTitle: String { gameText("Join a pitch") }
  public static var joinNone: String { gameText("No open games want players right now.") }
  public static var watchTitle: String { gameText("Watch a pitch") }
  public static var watchNone: String { gameText("No open games are under way right now.") }
  public static var open: String { gameText("OPEN") }
  public static var join: String { gameText("JOIN") }
  public static var watch: String { gameText("WATCH") }
  public static var offline: String { gameText("Couldn't load pitches.") }
  public static var offlineNow: String { gameText("You're offline. Practice and bots still work.") }
  /// A failed load with the last good list kept, dimmed: its time.
  public static func staleSince(_ at: Date) -> String {
    gameText("Couldn't load pitches. This list is from \(at.formatted(date: .omitted, time: .shortened)).")
  }
  public static var tryAgain: String { gameText("TRY AGAIN") }
  public static var nobodyOn: String { gameText("Nobody is on a pitch right now. The house pitches always have bots.") }
  public static var startPitch: String { gameText("START A PITCH") }
  public static var looking: String { gameText("Loading pitches") }
  public static var aPitch: String { gameText("A pitch") }
  /// The bot mark beside a bot seat's name, and what VoiceOver says for it.
  public static var bot: String { gameText("BOT") }
  public static var botSpoken: String { gameText("bot") }
  /// A signed-in member's mark beside its card in the lobby.
  public static var signedIn: String { gameText("Signed in") }

  /// A house pitch's mark in its lobby: "HOUSE · CLUB".
  public static func houseTag(_ level: String) -> String { gameText("HOUSE · \(Self.level(level).uppercased())") }
  /// A level's word: "Beginner", "Club", "Pro", "Mixed".
  public static func level(_ level: String) -> String { levelWord[level] ?? level.capitalized }
  /// A house's line: its name and level ("Clubhouse Green · Club"), or the level alone.
  public static func houseLine(_ name: String?, _ level: String) -> String {
    name.map { "\($0) · \(Self.level(level))" } ?? Self.level(level)
  }
  public static func onNow(_ n: Int) -> String {
    n == 0 ? gameText("Nobody on now") : n == 1 ? gameText("1 on now") : gameText("\(n) on now")
  }
  public static func seatsFree(_ n: Int) -> String { n == 1 ? gameText("1 seat free") : gameText("\(n) seats free") }
  public static func bots(_ level: String?) -> String { level.map { gameText("\(Self.level($0)) bots") } ?? gameText("No bots") }
  public static func score(_ s: (a: Int, b: Int)?) -> String { s.map { gameText("\($0.a) to \($0.b)") } ?? gameText("Score not shown") }
  public static func players(_ n: Int) -> String { n == 1 ? gameText("1 player") : gameText("\(n) players") }

  /// A house row's words: "Clubhouse Green · Club · 2 on now".
  public static func line(_ h: HousePitch, name: String?) -> String {
    [houseLine(name, h.level), onNow(h.players)].joined(separator: " · ")
  }
  /// A Join row's words: "Club bots · 8 seats free · Sweden".
  public static func joinLine(_ g: ListedGame) -> String {
    [bots(g.level), seatsFree(g.free), g.country].compactMap { $0 }.joined(separator: " · ")
  }
  /// A Watch row's words: "3 to 1 · Pro bots · 2 players".
  public static func watchLine(_ g: ListedGame) -> String {
    [score(g.score), bots(g.level), players(g.players), g.country].compactMap { $0 }.joined(separator: " · ")
  }

  // MARK: - Reading the answer (the web's readOpen)

  /// A country as a card carries it: a few words of letters, at most 60 characters.
  static func country(_ v: JSONNode?) -> String? {
    guard let s = v?.string,
      s.range(of: #"^\p{L}[\p{L}\p{M} .'()-]{0,59}$"#, options: .regularExpression) != nil
    else { return nil }
    return s
  }
  static func whole(_ v: JSONNode?, max: Double) -> Int? {
    guard let d = v?.double, d >= 0, d <= max, d.rounded() == d else { return nil }
    return Int(d)
  }
  static func row(_ r: JSONNode, scored: Bool) -> ListedGame? {
    guard r.kind == .object, let code = r["pitch"]?.string, OpenGames.isCode(code) else { return nil }
    let players = whole(r["players"], max: 64) ?? 0
    let seats = whole(r["seats"], max: 64) ?? 0
    let level = r["level"]?.string.flatMap { houseLevels.contains($0) || $0 == "mixed" ? $0 : nil }
    var score: (a: Int, b: Int)?
    if scored, let s = r["score"], s.kind == .object, let a = whole(s["A"], max: 999), let b = whole(s["B"], max: 999) {
      score = (a, b)
    }
    return ListedGame(
      pitch: code, players: players, seats: seats, free: whole(r["free"], max: 64) ?? max(0, seats - players),
      level: level, country: country(r["country"]), score: score,
      scene: r["scene"]?.string.flatMap { $0.range(of: "^[a-z]{2,16}$", options: .regularExpression) != nil ? $0 : nil },
      pin: r["pin"]?.bool == true)
  }

  /// The whole `/open` answer, checked row by row; nil when it is not an answer at all
  /// (no `games` list).
  public static func read(_ reply: JSONNode, fallback: Int) -> OpenList? {
    guard let older = OpenGames.decode(reply, fallback: fallback) else { return nil }
    var out = OpenList(now: older.now, games: older.games)
    if let rows = reply["house"], rows.kind == .array {
      var by: [String: HousePitch] = [:]
      for h in rows.items {
        guard h.kind == .object, let level = h["level"]?.string, houseLevels.contains(level),
          let code = h["pitch"]?.string, OpenGames.isCode(code), by[level] == nil
        else { continue }
        by[level] = HousePitch(
          pitch: code, level: level, players: whole(h["players"], max: 64) ?? 0,
          watchers: whole(h["watchers"], max: 100_000) ?? 0, playing: h["state"]?.string == "playing")
      }
      out.house = houseLevels.compactMap { by[$0] }
    }
    if let rows = reply["join"], rows.kind == .array {
      out.join = rows.items.compactMap { row($0, scored: false) }.filter { $0.free > 0 }
    }
    if let rows = reply["watch"], rows.kind == .array {
      out.watch = rows.items.compactMap { row($0, scored: true) }
    }
    return out
  }
}

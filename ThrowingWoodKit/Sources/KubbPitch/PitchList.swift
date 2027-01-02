import Foundation

/// Pick a pitch (Throwing Wood 3.0 polish; the web's src/net/pitch-list.js, word for word,
/// Jamie, 2026-12-11: "You just pick a pitch"): the pure half of the game's first screen.
/// The list is the api's ranked one, `GET pitches/list` (backend/api/API.md "The list of
/// pitches"); the app never reorders a row. The Backyard, the device's own pitch, is the
/// client's row, first under All only (`Backyard`).
public enum PickFilter: String, CaseIterable, Sendable, Identifiable {
  // the board's order (the web's `FILTERS`): the first `shown` in the joined bar, the
  // rest in MORE's card
  case all, playing, yours, need, following, played, house, near, new, scene
  public var id: String { rawValue }
  /// The filter's words, as the web's `FILTERS` says them.
  public var words: String {
    switch self {
    case .all: gameText("All")
    case .playing: gameText("Playing")
    case .yours: gameText("Yours")
    case .need: gameText("Need players")
    case .following: gameText("Following")
    case .played: gameText("Played on")
    case .house: gameText("House")
    case .near: gameText("Near me")
    case .new: gameText("New")
    case .scene: gameText("By scene")
    }
  }
  /// Signed out these ask to sign in instead of asking the api (its 401 signed-out).
  public var needsSignIn: Bool { self == .yours || self == .following || self == .played }
  /// How many stand in the joined bar (the web's `FILTERS_SHOWN`): All, Playing, Yours.
  public static let shown = 3
  /// The joined bar's filters, and the ones in MORE's card.
  public static let bar = Array(allCases.prefix(shown))
  public static let more = Array(allCases.dropFirst(shown))
  /// In MORE's card, not in the bar: MORE is pressed and wears this filter's words.
  public var isMore: Bool { !Self.bar.contains(self) }
  /// What the MORE button says while `picked` is the filter: "More", or the picked
  /// filter's own words when it is one from the card (the web's `pressFilter`).
  public static func moreWords(_ picked: PickFilter) -> String {
    picked.isMore ? picked.words : PickWords.moreFilters
  }
  /// The Apple TV's filters (the TV board): never Near me.
  public static let tv: [PickFilter] = allCases.filter { $0 != .near }
}

/// The words of Pick a pitch (the web's `PICK_WORDS`).
public enum PickWords {
  public static var title: String { gameText("Pitches") }
  public static var newPitch: String { gameText("New pitch") }
  public static var signIn: String { gameText("Sign in") }
  public static var field: String { gameText("Name, code or #tag") }
  public static var backyard: String { gameText("Backyard") }
  public static var play: String { gameText("Play") }
  public static var join: String { gameText("Join") }
  public static var watch: String { gameText("Watch") }
  public static var more: String { gameText("Show 20 more") }
  /// The button beside the joined bar, and its card's title.
  public static var moreFilters: String { gameText("More") }
  public static var moreTitle: String { gameText("More filters") }
  public static var yourGames: String { gameText("Your games") }
  public static let pin = "PIN"
  public static var house: String { gameText("House") }
  public static var loading: String { gameText("Finding pitches…") }
  public static var failed: String { gameText("Can't reach the pitches right now.") }
  public static var failedMore: String { gameText("Your Backyard still works.") }
  public static var offline: String { gameText("No signal.") }
  public static var offlineMore: String { gameText("The other pitches come back when you are online.") }
  public static var tryAgain: String { gameText("Try again") }
  public static var aPitch: String { gameText("A pitch") }
  /// A Backyard whose player is in the game now, with nobody on it yet.
  public static var here: String { gameText("here now") }
  /// The way to the player's own Backyard with friends.
  public static var invite: String { gameText("Invite") }
  public static var quick: String { gameText("Quick Pitch") }
  public static func youVs(_ bot: String) -> String { gameText("you vs \(bot)") }
  public static func sidesWithBots(_ a: Int, _ b: Int) -> String { gameText("\(a) v \(b) with bots") }
  public static func playing(_ names: String) -> String { gameText("\(names) playing") }
  public static func playingCount(_ n: Int) -> String { gameText("\(n) playing") }
  public static func needs(_ n: Int) -> String { gameText("needs \(n) more") }
  public static func watching(_ n: Int) -> String { gameText("\(n) watching") }
  public static var playedHere: String { gameText("you played here") }
  public static func lastGame(_ when: String) -> String { gameText("last game \(when)") }
  public static var noGames: String { gameText("no games yet") }
  public static func games(_ n: Int) -> String { n == 1 ? gameText("1 game") : gameText("\(n) games") }
  public static func fadesIn(_ n: Int) -> String { n <= 1 ? gameText("closes tomorrow") : gameText("closes in \(n) days") }
  public static func km(_ n: Int) -> String { gameText("\(n) km") }
  /// A wide screen's card (PitchRow.card): the badge over its picture, the seats left.
  public static var live: String { gameText("Live") }
  public static var waiting: String { gameText("Waiting") }
  public static func seatsFree(_ n: Int) -> String { n == 1 ? gameText("1 spot open") : gameText("\(n) spots open") }
  public static func noMatch(_ q: String) -> String { gameText("No pitch called \"\(q)\".") }
  public static var noMatchMore: String { gameText("A pitch with a PIN opens from its link. Ask its maker.") }
  public static var badTag: String { gameText("That isn't a tag. A tag is # and 8 letters and numbers.") }
  public static var nearAsk: String { gameText("Share your location to see pitches near you.") }
  public static var nearAskMore: String { gameText("Allow it for this app, or add a city to your profile, then try again.") }
  public static func pitchCount(_ n: Int) -> String { n == 1 ? gameText("1 pitch.") : gameText("\(n) pitches.") }
  /// The Apple TV's "Enter a code" (the TV board).
  public static var enterCode: String { gameText("Enter a code") }
}

/// One row of the list as the screen reads it (the web's `readRow`).
public struct PitchRow: Equatable, Sendable, Identifiable {
  public enum Why: String, Sendable { case friends, yours, following, need, house, busy, played, new, open, here }
  public struct Friend: Equatable, Sendable {
    public let name: String
    public let tag: String?
  }
  public var code: String
  public var tag: String?
  public var name: String?
  public var scene: String
  /// The mode played there now, and which of its games; nil where Kubb is.
  public var variant: String?
  public var game: String?
  /// A player's own pitch, and whether they are in the game now.
  public var backyard = false
  public var here = false
  public var mode: PitchVisibility?
  /// A house's level ("beginner", "club", "pro"); nil for any other pitch.
  public var house: String?
  public var level: String?
  public var pin = false
  public var quick = false
  public var players = 0
  public var watchers = 0
  public var seats: Int?
  public var free: Int?
  public var state: String?
  /// The score so far of a game under way, the pitch server's `{ A, B }` (API.md "The
  /// list of pitches"), nil when it has none.
  public var score: (a: Int, b: Int)? {
    get { scoreA.flatMap { a in scoreB.map { (a, $0) } } }
    set { (scoreA, scoreB) = (newValue?.a, newValue?.b) }
  }
  var scoreA: Int?
  var scoreB: Int?
  public var friends: [Friend] = []
  public var games = 0
  /// Epoch ms of the last game, when it was made, when it fades.
  public var playedAt: Int?
  public var last: Int?
  public var made: Int?
  public var fadesAt: Int?
  public var km: Double?
  public var mine = false
  public var followed = false
  public var played = false
  public var why: Why = .open
  public var id: String { code }

  public init(code: String, scene: String = "day", why: Why = .open) {
    (self.code, self.scene, self.why) = (code, scene, why)
  }

  static let levels = ["beginner", "club", "pro"]

  /// nil for a row the screen cannot use (no good code).
  public static func read(_ r: JSONNode?) -> PitchRow? {
    guard let r, r.kind == .object, let code = r["code"]?.string, OpenGames.isCode(code) else { return nil }
    let str = { (k: String) -> String? in r[k]?.string.flatMap { $0.isEmpty ? nil : $0 } }
    // a mode this app does not carry
    if let v = str("variant"), PitchClient.modeScenes[v] == nil { return nil }
    let num = { (k: String) -> Double? in r[k]?.double.flatMap { $0.isFinite ? $0 : nil } }
    let int = { (k: String) -> Int? in num(k).map { Int($0) } }
    let ms = { (k: String) -> Int? in
      if let n = num(k) { return Int(n) }
      // an ISO date, as the api may send `fadesAt`
      guard let s = str(k) else { return nil }
      let f = ISO8601DateFormatter()
      f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      let d = f.date(from: s) ?? ISO8601DateFormatter().date(from: s)
      return d.map { Int($0.timeIntervalSince1970 * 1000) }
    }
    var row = PitchRow(code: code, scene: str("scene") ?? "day")
    row.variant = str("variant")
    row.game = row.variant == nil ? nil : str("game")
    row.backyard = r["backyard"]?.bool == true
    row.here = row.backyard && r["here"]?.bool == true
    row.tag = Tags.read(str("tag"))
    row.name = str("name")
    row.mode = str("mode").flatMap(PitchVisibility.init(rawValue:))
    if r["house"]?.bool == true {
      row.house = str("level").flatMap { levels.contains($0) ? $0 : nil } ?? "club"
    } else if let h = str("house"), levels.contains(h) {
      row.house = h
    }
    row.level = str("level")
    row.pin = r["pin"]?.bool == true
    row.quick = r["quick"]?.bool == true
    row.players = int("players") ?? 0
    row.watchers = int("watchers") ?? 0
    row.seats = int("seats")
    row.free = int("free")
    row.state = str("state")
    if let s = r["score"], s.kind == .object, let a = s["A"]?.double, let b = s["B"]?.double,
      [a, b].allSatisfy({ $0 == $0.rounded() && $0 >= 0 && $0 <= 999 })
    {
      row.score = (Int(a), Int(b))
    }
    row.friends = (r["friends"]?.items ?? []).compactMap { f -> Friend? in
      guard f.kind == .object, let name = f["name"]?.string, !name.isEmpty else { return nil }
      return Friend(name: name, tag: Tags.read(f["tag"]?.string))
    }.prefix(3).map { $0 }
    row.games = int("games") ?? 0
    row.last = ms("last")
    row.playedAt = ms("playedAt")
    row.made = ms("made")
    row.fadesAt = ms("fadesAt")
    row.km = num("km")
    row.mine = r["mine"]?.bool == true
    row.followed = r["followed"]?.bool == true
    row.played = r["played"]?.bool == true
    row.why = str("why").flatMap(Why.init(rawValue:)) ?? .open
    return row
  }

  /// What a row goes by (the web's `rowTitle`; Jamie, 2026-12-10: a pitch is its name,
  /// else its tag, never a spun name): a Quick Pitch's words, the typed name, a house's
  /// name from the engine (`houseNames`, by level), else the tag (`isTag`: shown as a tag
  /// chip).
  public func title(houseNames: [String: String] = [:]) -> (text: String, isTag: Bool) {
    if quick { return (PickWords.quick, false) }
    if let name { return (name, false) }
    if let house, let n = houseNames[house] { return (n, false) }
    if let tag { return (tag, true) }
    return (PickWords.aPitch, false)
  }

  /// One part of the line under a row's name: words, or the lock and PIN.
  public enum Part: Equatable, Sendable {
    case words(String)
    case pin
  }

  /// The line under a row's name (the web's `rowLine`, the Pitches and Filters boards):
  /// what is played there (a mode's game, or Kubb's scene), the lock and PIN, House and its
  /// level, then why the row is here. A Backyard goes by its player's name, so its line says
  /// what it is.
  /// Near me adds the distance.
  public func line(
    sceneName: (String) -> String, now: Date = Date(), calendar: Calendar = .current, filter: PickFilter? = nil
  ) -> [Part] {
    typealias W = PickWords
    let place = PitchGame.name(variant: variant, game: game) ?? (backyard ? nil : sceneName(scene))
    var parts: [Part] = [backyard ? W.backyard : nil, place].compactMap { $0.map(Part.words) }
    if pin { parts.append(.pin) }
    if let house { parts += [.words(W.house), .words(Backyard.levelWord(house))] }
    let playing = players > 0
    let lastWhen = last.map { PickDates.when(ms: $0, now: now, calendar: calendar) }
    func lived() -> [String] {
      playing ? [W.playingCount(players)] : lastWhen.map { [W.lastGame($0)] } ?? [W.noGames]
    }
    var why: [String]
    // nobody on a Backyard, and its player about: that is the reason to go
    switch here && !playing ? .here : self.why {
    case .here:
      why = [playing ? W.playingCount(players) : W.here]
    case .friends:
      why = !friends.isEmpty ? [W.playing(friends.map(\.name).joined(separator: ", "))] : playing ? [W.playingCount(players)] : []
    case .need:
      // seats free beside a match under way: who plays, not how many it "needs"
      let on = playing && (state == "playing" || state == "match")
      why = [on ? W.playingCount(players) : W.needs(max(1, free ?? 1))]
      if house == nil, let mode { why.append(Self.modeWord(mode)) }
    case .busy:
      // who plays, then who watches: "1 watching" alone read as nobody playing
      why = [playing ? W.playingCount(players) : nil, watchers > 0 ? W.watching(watchers) : nil]
        .compactMap { $0 }
    case .played:
      why = [W.playedHere] + (playedAt.map { [PickDates.ago(ms: $0, now: now, calendar: calendar)] } ?? [])
    case .yours, .following:
      why = fadeDays(now: now).map { [W.fadesIn($0)] } ?? lived()
    case .house:
      why = playing ? [W.playingCount(players)] : []
    case .new:
      why = playing ? [W.playingCount(players)] : games > 0 ? [W.games(games)] : [W.noGames]
    case .open:
      why = playing ? [W.playingCount(players)] : games > 0 ? [W.games(games)] + (lastWhen.map { [W.lastGame($0)] } ?? []) : [W.noGames]
    }
    parts += why.map(Part.words)
    if filter == .near, let km { parts.append(.words(W.km(max(1, Int(km.rounded()))))) }
    return parts
  }

  /// A wide screen's card (the web's `rowCard`; Jamie, 2026-12-20: "a grid of cards with
  /// more display per pitch"): the badge over the picture while someone is on (Live and
  /// the score during a game, else Waiting), and the facts the line leaves out: who is on
  /// (friends by name), watchers, seats free, games and the last game. Faces are not
  /// here: the list's rows carry no kings.
  public struct Card: Equatable, Sendable {
    public struct Badge: Equatable, Sendable {
      public let live: Bool
      public let words: String
      public let score: String?
    }
    public let badge: Badge?
    public let facts: [String]
  }

  public func card(
    sceneName: (String) -> String, now: Date = Date(), calendar: Calendar = .current, filter: PickFilter? = nil
  ) -> Card {
    typealias W = PickWords
    let playing = players > 0
    var badge: Card.Badge?
    if playing {
      badge =
        state == "playing" || state == "match"
        ? Card.Badge(live: true, words: W.live, score: score.map { "\($0.a)\u{2013}\($0.b)" })
        : Card.Badge(live: false, words: W.waiting, score: nil)
    }
    let lastWhen = last.map { PickDates.when(ms: $0, now: now, calendar: calendar) }
    let facts: [String?] = [
      !friends.isEmpty ? W.playing(friends.map(\.name).joined(separator: ", ")) : playing ? W.playingCount(players) : nil,
      watchers > 0 ? W.watching(watchers) : nil,
      playing && (free ?? 0) > 0 ? W.seatsFree(free ?? 0) : nil,
      games > 0 ? W.games(games) : playing ? nil : W.noGames,
      !playing ? lastWhen.map(W.lastGame) : nil,
    ]
    let said = Set(
      line(sceneName: sceneName, now: now, calendar: calendar, filter: filter).compactMap { p -> String? in
        if case .words(let w) = p { return w }
        return nil
      })
    return Card(badge: badge, facts: facts.compactMap { $0 }.filter { !said.contains($0) })
  }

  /// The line as one string, the lock as "🔒 PIN" (for VoiceOver and tests).
  public func lineText(sceneName: (String) -> String, now: Date = Date(), filter: PickFilter? = nil) -> String {
    line(sceneName: sceneName, now: now, filter: filter).map {
      switch $0 {
      case .words(let w): w
      case .pin: PickWords.pin
      }
    }.joined(separator: " · ")
  }

  static func modeWord(_ m: PitchVisibility) -> String {
    switch m {
    case .open: gameText("Open")
    case .nearby: gameText("Nearby")
    case .invite: gameText("Invite")
    }
  }

  /// A pitch you made shows "closes in N days" once it is this close to fading.
  public static let fadeWarnDays = 14
  func fadeDays(now: Date) -> Int? {
    guard mine, let fadesAt else { return nil }
    let d = Int(((Double(fadesAt) / 1000 - now.timeIntervalSince1970) / 86_400).rounded(.up))
    return d >= 0 && d <= Self.fadeWarnDays ? max(1, d) : nil
  }

  /// The row's word (the web's `rowAction`): JOIN when a seat is open, WATCH when the
  /// seats are full and a game is on, else a chevron (the row opens the pitch's card).
  public enum Action: String, Sendable { case join, watch, open }
  public var action: Action {
    let live = house != nil || players > 0 || here
    if live && (free.map { $0 > 0 } ?? (house != nil || here)) { return .join }
    if free == 0 && (state == "playing" || state == "match") { return .watch }
    return .open
  }
}

public enum PitchList {
  /// The list names one copy of each house, the one a newcomer should open: any copy is the
  /// house's twelve letters, and two more past the first (the web's `sameHouse`).
  static func sameHouse(_ listed: String, _ code: String) -> Bool {
    listed == code || ((code.count == 12 || code.count == 14) && listed.prefix(12) == code.prefix(12))
  }
}

/// The list's answer, checked: rows the screen cannot use are dropped, never the answer.
public struct PitchListPage: Equatable, Sendable {
  public var pitches: [PitchRow]
  public var next: String?
  public var total: Int?
  /// The house at the level, given only when Need players found none.
  public var fallback: [PitchRow]
  public init(pitches: [PitchRow] = [], next: String? = nil, total: Int? = nil, fallback: [PitchRow] = []) {
    (self.pitches, self.next, self.total, self.fallback) = (pitches, next, total, fallback)
  }
  public static func read(_ a: JSONNode) -> PitchListPage {
    let rows = { (n: JSONNode?) -> [PitchRow] in
      guard let n else { return [] }
      if n.kind == .array { return n.items.compactMap(PitchRow.read) }
      if n.kind == .object { return PitchRow.read(n).map { [$0] } ?? [] }
      return []
    }
    return PitchListPage(
      pitches: rows(a["pitches"]), next: a["next"]?.string.flatMap { $0.isEmpty ? nil : $0 },
      total: a["total"]?.int, fallback: rows(a["fallback"]))
  }
}

/// What the list asks (the web's `listQuery`): only what is set. By scene asks
/// `filter=all` with the scene; Near me sends the device's point rounded to 0.01.
public struct PitchListQuery: Equatable, Sendable {
  public var filter: PickFilter = .all
  public var q = ""
  public var scene: String?
  public var level: String?
  public var point: PitchPoint?
  public var cursor: String?
  public init(
    filter: PickFilter = .all, q: String = "", scene: String? = nil, level: String? = nil, point: PitchPoint? = nil,
    cursor: String? = nil
  ) {
    (self.filter, self.q, self.scene, self.level, self.point, self.cursor) = (filter, q, scene, level, point, cursor)
  }
  /// The nine scenes in the By scene tiles' order (the Filters board).
  public static let sceneOrder = ["day", "beach", "night", "tournament", "court", "snow", "neon", "mars", "bw"]

  public var items: [URLQueryItem] {
    // a pitch is listed whatever is played on it
    var out = [URLQueryItem(name: "variant", value: "any")]
    let f = filter == .scene ? PickFilter.all : filter
    if f != .all { out.append(URLQueryItem(name: "filter", value: f.rawValue)) }
    let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
    if !text.isEmpty { out.append(URLQueryItem(name: "q", value: String(text.prefix(40)))) }
    if filter == .scene, let scene, Self.sceneOrder.contains(scene) {
      out.append(URLQueryItem(name: "scene", value: scene))
    }
    if let level, PitchRow.levels.contains(level) { out.append(URLQueryItem(name: "level", value: level)) }
    if f == .near, let point, point.lat.isFinite, point.lon.isFinite {
      out.append(URLQueryItem(name: "lat", value: String(format: "%.2f", (point.lat * 100).rounded() / 100)))
      out.append(URLQueryItem(name: "lon", value: String(format: "%.2f", (point.lon * 100).rounded() / 100)))
    }
    if let cursor { out.append(URLQueryItem(name: "cursor", value: cursor)) }
    return out
  }
}

/// The list's numbers (the web's `PAGE`, `LIST_EVERY_MS` and the field's search wait).
public enum PickTiming {
  public static let page = 20
  /// The first page is asked again this often while it is on screen and not paged.
  public static let every: Duration = .seconds(30)
  /// How long the field waits after a key before it searches.
  public static let search: Duration = .milliseconds(300)
}

/// What the one field was given (the web's `fieldIntent`).
public enum FieldIntent: Equatable, Sendable {
  case tag(String)
  case code(String)
  case name(String)
  case badTag

  /// A pitch's code in what was typed or pasted (a link's `/p/<code>` or the code alone,
  /// spaces and dashes dropped, lower case), else nil.
  public static func code(in text: String) -> String? {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !t.isEmpty else { return nil }
    var raw = t
    if let r = t.range(of: "/p/([^/?#\\s]+)", options: [.regularExpression, .caseInsensitive]) {
      raw = String(t[r].dropFirst(3))
    }
    raw = raw.replacingOccurrences(of: "[\\s-]+", with: "", options: .regularExpression).lowercased()
    return OpenGames.isCode(raw) ? raw : nil
  }

  /// A code as the api makes them, twelve letters and digits: what the list offers to open
  /// as it is typed (the web's `madeCode`). "Sunny Bay" could be a code and is likelier a name.
  public static func madeCode(in text: String) -> String? {
    code(in: text).flatMap { $0.count == 12 && $0.contains(where: \.isNumber) ? $0 : nil }
  }

  /// A word that could be a code or a name is a code only when `rows` (the search's rows
  /// for it) is empty, so a name of eight letters still finds its pitch.
  public static func of(_ text: String, rows: [PitchRow]? = nil) -> FieldIntent {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.isEmpty { return .name("") }
    if t.hasPrefix("#") { return Tags.read(t).map(FieldIntent.tag) ?? .badTag }
    if t.range(of: "/p/", options: .caseInsensitive) != nil, let c = code(in: t) { return .code(c) }
    if let r = t.range(of: "/t/([^/?#\\s]+)", options: [.regularExpression, .caseInsensitive]),
      let tag = Tags.read(String(t[r].dropFirst(3)))
    {
      return .tag(tag)
    }
    if let c = code(in: t), rows == nil || rows?.isEmpty == true { return .code(c) }
    return .name(t)
  }

  /// The live search's text: a "#" or a link is not searched as a name.
  public static func searchText(_ text: String) -> String {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.hasPrefix("#") || t.range(of: "/[pt]/", options: [.regularExpression, .caseInsensitive]) != nil { return "" }
    return t
  }
}

/// A list with no rows says why in one line, and at most one way on (the web's
/// `emptyWords`, the States and Filters boards).
public struct PickEmpty: Equatable, Sendable {
  public let title: String
  public let text: String?
  public var signIn = false
  public var make = false
  /// A friend's code typed in whole, with no pitch of that name: the pitch it opens.
  public var code: String?

  public static func of(
    _ filter: PickFilter, q: String = "", signedIn: Bool = true, scene: String? = nil,
    sceneName: (String) -> String = { $0 }
  ) -> PickEmpty {
    typealias W = PickWords
    if let code = FieldIntent.madeCode(in: q) { return PickEmpty(title: JoinWords.found(code), text: nil, code: code) }
    if !q.isEmpty { return PickEmpty(title: W.noMatch(q), text: W.noMatchMore) }
    if !signedIn && filter.needsSignIn {
      let title =
        switch filter {
        case .yours: gameText("Sign in to keep pitches.")
        case .following: gameText("Sign in to follow pitches.")
        default: gameText("Sign in to see where you played.")
        }
      return PickEmpty(title: title, text: nil, signIn: true)
    }
    switch filter {
    case .playing: return PickEmpty(title: gameText("Nobody is playing right now."), text: gameText("Try a house pitch. There are always bots to play."))
    case .need: return PickEmpty(title: gameText("No open spots right now."), text: gameText("Try a house pitch. There's always a spot."))
    case .yours: return PickEmpty(title: gameText("No pitches yet."), text: gameText("Pitches you make show here."), make: true)
    case .following:
      return PickEmpty(title: gameText("No pitches you follow yet."), text: gameText("Follow a pitch from its card and it shows here."))
    case .played:
      return PickEmpty(title: gameText("No pitches played on yet."), text: gameText("Play a game signed in and its pitch shows here."))
    case .near: return PickEmpty(title: gameText("No pitches near you yet."), text: gameText("Make one with New pitch and pick Nearby."))
    case .new: return PickEmpty(title: gameText("No new pitches right now."), text: nil)
    case .house: return PickEmpty(title: gameText("No house pitches right now."), text: nil)
    case .scene:
      return PickEmpty(title: scene.map { gameText("No \(sceneName($0)) pitches right now.") } ?? gameText("Pick a scene."), text: nil)
    case .all: return PickEmpty(title: gameText("No pitches right now."), text: nil)
    }
  }

  /// The line under a whole list a filter or search narrowed (the web's `countWords`);
  /// none under All.
  public static func count(_ filter: PickFilter, _ n: Int?, q: String = "") -> String? {
    guard let n, n >= 1 else { return nil }
    if !q.isEmpty { return PickWords.pitchCount(n) }
    let one = n == 1
    switch filter {
    case .following: return one ? gameText("1 pitch you follow.") : gameText("\(n) pitches you follow.")
    case .yours: return one ? gameText("1 pitch you made.") : gameText("\(n) pitches you made.")
    case .played: return one ? gameText("1 pitch you played on.") : gameText("\(n) pitches you played on.")
    case .all: return nil
    default: return PickWords.pitchCount(n)
    }
  }
}

/// When things were, as Pick a pitch says it (the web's `whenWords` and `agoWords`).
public enum PickDates {
  static func days(ms: Int, now: Date, calendar: Calendar) -> Int {
    let at = Date(timeIntervalSince1970: Double(ms) / 1000)
    return calendar.dateComponents([.day], from: calendar.startOfDay(for: at), to: calendar.startOfDay(for: now)).day ?? 0
  }
  static func format(_ ms: Int, _ pattern: String, calendar: Calendar) -> String {
    let f = DateFormatter()
    f.calendar = calendar
    f.timeZone = calendar.timeZone
    f.locale = ScreenWords.shared.locale(english: "en_US")
    f.dateFormat = pattern
    return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
  }
  /// "today", "yesterday", "Sunday" within the week, the month within the year, else
  /// the year.
  public static func when(ms: Int, now: Date = Date(), calendar: Calendar = .current) -> String {
    let d = days(ms: ms, now: now, calendar: calendar)
    if d <= 0 { return gameText("today") }
    if d == 1 { return gameText("yesterday") }
    if d < 7 { return format(ms, "EEEE", calendar: calendar) }
    if d < 330 { return format(ms, "LLLL", calendar: calendar) }
    return format(ms, "yyyy", calendar: calendar)
  }
  /// "today", "yesterday", "3 days ago" within the week, else as `when`.
  public static func ago(ms: Int, now: Date = Date(), calendar: Calendar = .current) -> String {
    let d = days(ms: ms, now: now, calendar: calendar)
    if d <= 0 { return gameText("today") }
    if d == 1 { return gameText("yesterday") }
    if d < 7 { return gameText("\(d) days ago") }
    return when(ms: ms, now: now, calendar: calendar)
  }
}

extension PitchListPage {
  /// Keep the first rank when pages overlap during a server rollout.
  public func appending(to previous: [PitchRow]) -> [PitchRow] {
    var seen = Set(previous.map(\.code))
    return previous + pitches.filter { seen.insert($0.code).inserted }
  }
}

extension AccountAPI {
  /// `GET pitches/list`: one page of the ranked list (a session makes it personal; a guest
  /// is ranked as one). Throws `signed-out` for Yours, Following and Played on signed out,
  /// `bad-place` for Near me with no place.
  /// A filter's first page is kept (`KeptAnswers.listKey`: no search, no place).
  public func pitchList(_ query: PitchListQuery) async throws -> PitchListPage {
    let stamp = kept.stamp
    let node = try await send("pitches/list", query: query.items)
    // not kept when a write forgot the answers while it was asked (Codex on #299)
    if let key = KeptAnswers.listKey(query) { kept.put(key, node, since: stamp) }
    return PitchListPage.read(node)
  }

  /// A filter's first page as it was last heard, nil when none is kept.
  public func keptPitchList(_ query: PitchListQuery) -> PitchListPage? {
    KeptAnswers.listKey(query).flatMap { kept.peek($0) }.map(PitchListPage.read)
  }
}

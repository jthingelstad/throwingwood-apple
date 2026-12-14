import Foundation

// Emotes (Throwing Wood 3.0; Jamie, 2026-12-14), the web's src/net/emotes.js and
// docs/EMOTES.md: short animated reactions a signed-in player or watcher sends from the
// pitch, bought with chips in the shop on the profile. They replace the Holler. This file
// is the part with no drawing: the catalog as the app reads it, the account's calls, the
// rules the picker, the shop and the pitch share, and the words. The catalog and its art
// are the site's (`EmoteStore`), never bundled, so a new emote needs no App Store build.

/// The web's `emoteTune`.
public enum EmoteTune {
  /// An emote plays this long, once (the catalog's `playback` says the same).
  public static let playMs = 2500
  /// The button rests after a send: the pitch takes one every 2 s a connection.
  public static let cooldownMs = 2000
  /// The picker's first row, and the favorites at most.
  public static let quick = 8
  public static let favMax = 8
  /// Most used.
  public static let top = 3
  /// A refused emote asks for a new card at most this often (the web's emoteCardGapMs).
  public static let cardGapMs = 10_000
  /// An emote's duration is never longer than this, whatever the catalog says.
  static let longestMs = 10_000
}

/// Where an emote plays (the web's `placeOf`): near, the bottom of this view's side; far,
/// the other side; crowd, a watcher's.
public enum EmotePlace: String, Sendable, CaseIterable {
  case near, far, crowd

  /// A sender's side ("A", "B", or anything else for a watcher), against the side at the
  /// bottom of this view.
  public static func of(_ by: String?, near: String) -> EmotePlace {
    guard by == "A" || by == "B" else { return .crowd }
    return by == near ? .near : .far
  }
}

/// One emote as the catalog gives it, its art's addresses made whole.
public struct Emote: Equatable, Sendable, Identifiable {
  public let id: String
  /// Its number in the catalog: the card's `e` bit and the order ties fall in.
  public let n: Int
  public let name: String
  /// `beginner`, `club` or `pro`; nil for a flag (or a tier this build does not know).
  public let tier: String?
  public let flag: Bool
  /// One of the free eight, every account's.
  public let free: Bool
  public let still: URL
  public let anim: URL
  /// The animation's SHA-256 (hex) and size, when the catalog gives them: a fetched
  /// animation that does not match is not kept.
  public let sha256: String?
  public let bytes: Int?
  /// How long it plays.
  public let ms: Int
}

/// The served catalog (`/art/emotes/catalog.json`, the web's `readCatalog`), read as
/// strictly: schema 1 only; an emote whose id, number or art is not right is left out;
/// a path with a scheme, `//` or `..` is no path. Nil for anything this build cannot read,
/// or a catalog with no emote left.
public struct EmoteCatalog: Equatable, Sendable {
  public static let schema = 1
  /// The catalog is a few dozen KB; anything past this is not it.
  public static let maxBytes = 1 << 20

  public let url: URL
  public let revision: String
  public let list: [Emote]
  public let byId: [String: Emote]
  /// The free eight's ids, in catalog order.
  public let free: [String]
  /// The bubble's shell under the emote at each place (the catalog's `bubbleShells`:
  /// `you` near, `opponent` far, `spectator` the crowd).
  public let shells: [EmotePlace: URL]
  /// The artboard every emote and shell is drawn on (164 by 124).
  public let board: (width: Double, height: Double)
  /// The button's art and accessible name, and its size in points.
  public let button: (url: URL?, name: String, width: Double, height: Double)
  public let playMs: Int

  public static func == (a: EmoteCatalog, b: EmoteCatalog) -> Bool {
    a.url == b.url && a.revision == b.revision && a.list == b.list && a.shells == b.shells
      && a.board == b.board && a.button.url == b.button.url && a.button.name == b.button.name
      && a.playMs == b.playMs
  }

  /// The chips' icons beside a price and the shop's balance: the web's fixed paths, beside
  /// the catalog (not in it).
  public var chipIcon: URL? { Self.at("chips/inline.png", url) }
  public var chipCounter: URL? { Self.at("chips/counter.png", url) }

  public func emote(_ id: String) -> Emote? { byId[id] }
  public func knows(_ id: String) -> Bool { byId[id] != nil }

  public static func read(_ data: Data, url: URL) -> EmoteCatalog? {
    guard data.count <= maxBytes, let text = String(data: data, encoding: .utf8) else { return nil }
    return read(text, url: url)
  }

  public static func read(_ text: String, url: URL) -> EmoteCatalog? {
    guard let json = try? JSONNode.parse(text), json.kind == .object, json["schemaVersion"]?.int == schema,
      let emotes = json["emotes"], emotes.kind == .array
    else { return nil }
    var list: [Emote] = []
    var byId: [String: Emote] = [:]
    for e in emotes.items {
      guard e.kind == .object, let id = e["id"]?.string, isId(id), byId[id] == nil,
        let nd = e["n"], nd.kind == .number, let n = nd.int, n >= 1,
        let still = at(e["still"]?.string, url), let anim = at(e["asset"]?.string, url)
      else { continue }
      let tier = e["tier"]?.string.flatMap { ["beginner", "club", "pro"].contains($0) ? $0 : nil }
      let ms = e["durationMs"]?.double.flatMap { $0.isFinite && $0 > 0 ? Int(min($0, Double(EmoteTune.longestMs))) : nil }
      let sha = e["sha256"]?.string.flatMap { $0.count == 64 && $0.allSatisfy(\.isHexDigit) ? $0.lowercased() : nil }
      let emote = Emote(
        id: id, n: n, name: e["name"]?.string.flatMap { $0.isEmpty ? nil : $0 } ?? id, tier: tier,
        flag: e["collection"]?.string == "country-flags", free: e["defaultAvailable"]?.bool == true,
        still: still, anim: anim, sha256: sha, bytes: e["byteLength"]?.int.flatMap { $0 > 0 ? $0 : nil },
        ms: ms ?? EmoteTune.playMs)
      list.append(emote)
      byId[id] = emote
    }
    guard !list.isEmpty else { return nil }
    let shells = json["bubbleShells"]
    var shellAt: [EmotePlace: URL] = [:]
    for (place, key) in [(EmotePlace.far, "opponent"), (.near, "you"), (.crowd, "spectator")] {
      if let u = at(shells?[key]?.string, url) { shellAt[place] = u }
    }
    let board = json["artboard"]
    let b = json["button"]
    let scale = b?["scale"]?.double.flatMap { $0 > 0 ? $0 : nil } ?? 3
    let playMs = json["playback"]?["durationMs"]?.double.flatMap { $0.isFinite && $0 > 0 ? Int($0) : nil }
    return EmoteCatalog(
      url: url, revision: json["catalogRevision"]?.string ?? "", list: list, byId: byId,
      free: list.filter(\.free).map(\.id), shells: shellAt,
      board: (positive(board?["width"]) ?? 164, positive(board?["height"]) ?? 124),
      button: (
        at(b?["asset"]?.string, url),
        b?["accessibleName"]?.string ?? EmoteWords.button,
        (positive(b?["width"]) ?? 120) / scale, (positive(b?["height"]) ?? 108) / scale
      ),
      playMs: playMs ?? EmoteTune.playMs)
  }

  /// An emote id as the pitch takes it: 1 to 40 of a-z, 0-9 and "-".
  public static func isId(_ id: String) -> Bool {
    (1...40).contains(id.utf8.count)
      && id.utf8.allSatisfy { ($0 >= 0x61 && $0 <= 0x7a) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2d }
  }

  /// A catalog path made whole against the catalog's own address; nil for one with a
  /// scheme, one starting `//`, or one with `..` (the web's `at`).
  static func at(_ path: String?, _ base: URL) -> URL? {
    guard let path, !path.isEmpty, !path.contains(".."), !path.hasPrefix("//"),
      path.range(of: "^[A-Za-z]+:", options: .regularExpression) == nil
    else { return nil }
    return URL(string: path, relativeTo: base)?.absoluteURL
  }

  private static func positive(_ v: JSONNode?) -> Double? {
    v?.double.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
  }
}

/// The chips each kind of emote costs (the account answer's `prices`).
public struct EmotePrices: Equatable, Sendable {
  public var beginner, club, pro, flags: Int?
  public init(beginner: Int? = nil, club: Int? = nil, pro: Int? = nil, flags: Int? = nil) {
    self.beginner = beginner
    self.club = club
    self.pro = pro
    self.flags = flags
  }
  /// An emote's price: a flag's, else its tier's; nil when the answer names none.
  public func of(_ e: Emote) -> Int? {
    if e.flag { return flags }
    switch e.tier {
    case "beginner": return beginner
    case "club": return club
    case "pro": return pro
    default: return nil
    }
  }
}

/// `GET account/emotes` (backend/api/API.md "Emotes"): `{ catalogRevision, owned, fav,
/// prices, balance, used }`, and a purchase's answer with `bought`.
public struct MyEmotes: Equatable, Sendable {
  public var owned: [String]
  public var fav: [String]
  public var prices: EmotePrices
  public var balance: Int
  public var used: [String: Int]
  /// A purchase's answer: whether this one charged (false: owned already).
  public var bought: Bool?

  public init(
    owned: [String] = [], fav: [String] = [], prices: EmotePrices = .init(), balance: Int = 0,
    used: [String: Int] = [:], bought: Bool? = nil
  ) {
    self.owned = owned
    self.fav = fav
    self.prices = prices
    self.balance = balance
    self.used = used
    self.bought = bought
  }

  static func read(_ node: JSONNode) -> MyEmotes? {
    guard node.kind == .object else { return nil }
    let ids = { (k: String) -> [String] in (node[k]?.items ?? []).compactMap(\.string).filter(EmoteCatalog.isId) }
    let p = node["prices"]
    var used: [String: Int] = [:]
    for (id, n) in node["used"]?.members ?? [] { if let n = n.int { used[id] = n } }
    return MyEmotes(
      owned: ids("owned"), fav: ids("fav"),
      prices: EmotePrices(
        beginner: p?["beginner"]?.int, club: p?["club"]?.int, pro: p?["pro"]?.int, flags: p?["flags"]?.int),
      balance: max(0, node["balance"]?.int ?? 0), used: used,
      bought: node["bought"]?.bool)
  }
}

/// One emote and how often it was sent (`emotes: [{ id, count }]` on an account, a player
/// and a pitch).
public struct EmoteCount: Equatable, Sendable {
  public let id: String
  public let count: Int
  public init(id: String, count: Int) {
    self.id = id
    self.count = count
  }

  /// The api's list as it came, every entry with an id and a whole count (at most 20).
  public static func list(_ node: JSONNode?) -> [EmoteCount] {
    Array(
      (node?.items ?? []).compactMap { x -> EmoteCount? in
        guard x.kind == .object, let id = x["id"]?.string, EmoteCatalog.isId(id), let n = x["count"]?.int else {
          return nil
        }
        return EmoteCount(id: id, count: n)
      }.prefix(20))
  }
}

/// The rules (the web's mineOf, quickEight, pickerOrder, toggleFav, topUsed).
public enum EmoteRules {
  /// What the account answer says, read against this catalog: only ids it knows, the
  /// free eight always owned, at most eight favorites that are owned, counts above 0.
  public static func mine(_ cat: EmoteCatalog?, _ mine: MyEmotes?) -> (owned: Set<String>, fav: [String], used: [String: Int]) {
    let known = { (id: String) in cat?.knows(id) == true }
    var owned = Set((mine?.owned ?? []).filter(known))
    for id in cat?.free ?? [] { owned.insert(id) }
    var fav: [String] = []
    for id in mine?.fav ?? [] where owned.contains(id) && !fav.contains(id) && fav.count < EmoteTune.favMax {
      fav.append(id)
    }
    let used = (mine?.used ?? [:]).filter { known($0.key) && $0.value > 0 }
    return (owned, fav, used)
  }

  /// The picker's first eight: the favorites in their order, or the free eight until any
  /// are chosen.
  public static func quickEight(_ cat: EmoteCatalog?, _ mine: MyEmotes?) -> [String] {
    let m = Self.mine(cat, mine)
    return Array((m.fav.isEmpty ? (cat?.free ?? []) : m.fav).prefix(EmoteTune.quick))
  }

  /// The picker: the quick eight, then every other emote owned, the player's own most
  /// used first (ties in catalog order).
  public static func pickerOrder(_ cat: EmoteCatalog?, _ mine: MyEmotes?) -> (quick: [String], rest: [String]) {
    guard let cat else { return ([], []) }
    let m = Self.mine(cat, mine)
    let quick = quickEight(cat, mine)
    let rest = cat.list.filter { m.owned.contains($0.id) && !quick.contains($0.id) }
      .sorted { a, b in
        let ua = m.used[a.id] ?? 0, ub = m.used[b.id] ?? 0
        return ua != ub ? ua > ub : a.n < b.n
      }
      .map(\.id)
    return (quick, rest)
  }

  /// The shop's star: on adds it at the end (at most eight), off takes it out. `full`: not
  /// added, eight are starred already.
  public static func toggleFav(_ fav: [String], _ id: String, owned: Set<String>) -> (fav: [String], full: Bool) {
    let list = Array(fav.prefix(EmoteTune.favMax))
    if list.contains(id) { return (list.filter { $0 != id }, false) }
    guard owned.contains(id) else { return (list, false) }
    guard list.count < EmoteTune.favMax else { return (list, true) }
    return (list + [id], false)
  }

  /// Most used: known ids (any well-made id with no catalog), a count above 0, most first,
  /// at most three.
  public static func topUsed(_ list: [EmoteCount], _ cat: EmoteCatalog?) -> [EmoteCount] {
    let kept = list.filter { x in x.count > 0 && (cat?.knows(x.id) ?? true) }
    // a stable sort: equal counts keep the api's order
    return Array(
      kept.enumerated().sorted { $0.element.count != $1.element.count ? $0.element.count > $1.element.count : $0.offset < $1.offset }
        .map(\.element).prefix(EmoteTune.top))
  }

  /// The shop's order: yours first (the favorites in their order), then by price, then by
  /// the catalog's number.
  public static func shopOrder(_ cat: EmoteCatalog, _ mine: MyEmotes, filter: EmoteShopFilter) -> [Emote] {
    let m = Self.mine(cat, mine)
    let favAt = { (id: String) in m.fav.firstIndex(of: id) ?? 99 }
    return cat.list.filter { e in
      switch filter {
      case .all: return true
      case .yours: return m.owned.contains(e.id)
      case .flags: return e.flag
      case .beginner, .club, .pro: return e.tier == filter.rawValue
      }
    }
    .sorted { a, b in
      let oa = m.owned.contains(a.id), ob = m.owned.contains(b.id)
      if oa != ob { return oa }
      if favAt(a.id) != favAt(b.id) { return favAt(a.id) < favAt(b.id) }
      let pa = mine.prices.of(a) ?? 0, pb = mine.prices.of(b) ?? 0
      if pa != pb { return pa < pb }
      return a.n < b.n
    }
  }
}

/// The shop's filters, in the web's order.
public enum EmoteShopFilter: String, Sendable, CaseIterable {
  case all, yours, beginner, club, pro, flags
  public var word: String {
    switch self {
    case .all: return "All"
    case .yours: return "Yours"
    case .beginner: return "Beginner"
    case .club: return "Club"
    case .pro: return "Pro"
    case .flags: return "Flags"
    }
  }
}

/// The account's calls (backend/api/API.md "Emotes"), through its one door
/// (`AccountAPI.send`).
public struct EmotesCalls: Sendable {
  public typealias Send = WatchCalls.Send
  private let send: Send
  public init(send: @escaping Send) { self.send = send }

  /// `GET account/emotes`; nil signed out, or while badges (and so chips) are off.
  public func mine() async throws -> MyEmotes? {
    do {
      return try Self.answer(try await send("account/emotes", "GET", nil))
    } catch let error as PitchError where ["signed-out", "badges-off"].contains(error.code) {
      return nil
    }
  }
  /// `POST account/emotes/buy { id }`: the mine answer with `bought`. Throws `chips`
  /// (not enough), `chips-off`, `bad-emote`.
  public func buy(_ id: String) async throws -> MyEmotes {
    guard EmoteCatalog.isId(id) else { throw PitchError("bad-emote") }
    return try Self.answer(try await send("account/emotes/buy", "POST", .object([("id", .string(id))])))
  }
  /// `PUT account/emotes/fav { fav }`: the mine answer. Throws `bad-fav`.
  public func setFav(_ fav: [String]) async throws -> MyEmotes {
    try Self.answer(try await send("account/emotes/fav", "PUT", .object([("fav", .array(fav.map(JS.string)))])))
  }

  private static func answer(_ node: JSONNode) throws -> MyEmotes {
    guard let mine = MyEmotes.read(node) else { throw PitchError("unexpected-reply") }
    return mine
  }
}

/// Whether this device sees emotes before the switch is on: what the chips answer last
/// said (`preview`), remembered, and forgotten on signing out (the web's notePreview).
public enum EmotePreview {
  static let key = "emotes.preview"
  public static func on(_ store: UserDefaults = .standard) -> Bool { store.bool(forKey: key) }
  /// A chips answer (nil: signed out). True when what is remembered changed.
  @discardableResult public static func note(_ chips: MyChips?, _ store: UserDefaults = .standard) -> Bool {
    let now = chips?.preview == true
    guard now != on(store) else { return false }
    if now { store.set(true, forKey: key) } else { store.removeObject(forKey: key) }
    return true
  }
}

/// The words (the web's EMOTES_TEXT in src/ui/emotes.js, docs/SYSTEM.md "Words", Emotes).
public enum EmoteWords {
  public static let button = "Emotes"
  public static let title = "Emotes"
  public static let close = "CLOSE"
  public static let allYours = "ALL YOURS"
  public static let more = "Get more in the shop. It's on your profile."
  public static let shop = "Emotes"
  public static let shopKicker = "EMOTES"
  public static let shopRow = "Emotes"
  public static func balance(_ n: Int) -> String { "\(ChipsWords.count(n)) \(n == 1 ? "chip" : "chips")" }
  public static func price(_ n: Int) -> String { ChipsWords.count(n) }
  public static let yours = "YOURS"
  public static let buy = "BUY"
  public static func buyAsk(_ name: String, _ n: Int) -> String { "Buy \(name) for \(ChipsWords.count(n)) chips?" }
  public static let buyLine = "It's yours for good."
  public static let noChips = "Not enough chips yet. Play a match to earn more."
  public static let shopShut = "The shop is not open yet."
  public static let failed = "That did not work. Try again."
  public static let favHelp = "Star up to eight. They come first when you tap Emotes."
  public static let favFull = "You have eight stars. Take one off first."
  public static func star(_ name: String) -> String { "Star \(name)" }
  public static let loading = "Loading..."
  public static let tiers = ["beginner": "Beginner", "club": "Club", "pro": "Pro"]
  public static let flag = "Flag"
  public static let mostUsed = "Most used"
  public static let mostUsedHere = "Most used here"
  public static func times(_ n: Int) -> String { n == 1 ? "1 time" : "\(ChipsWords.count(n)) times" }
  public static let crowd = "CROWD"
  /// Cancel on the purchase's question (the web's confirm sheet).
  public static let cancel = "CANCEL"

  /// An emote's tier word: "Flag" for a flag.
  public static func tier(_ e: Emote) -> String { e.flag ? flag : tiers[e.tier ?? ""] ?? "" }

  /// A purchase refused (the web's sayFail).
  public static func buyRefused(_ code: String?) -> String {
    switch code {
    case "chips": return noChips
    case "chips-off": return shopShut
    default: return failed
    }
  }

  /// The name over an emote: none for your own, "CROWD · NAME" for a watcher's, else the
  /// name in capitals.
  public static func tag(_ name: String?, place: EmotePlace) -> String? {
    guard let name, !name.isEmpty else { return nil }
    return place == .crowd ? "\(crowd) · \(name.uppercased())" : name.uppercased()
  }
}

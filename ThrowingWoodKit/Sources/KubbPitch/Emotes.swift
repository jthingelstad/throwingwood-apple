import Foundation

// Emotes (Throwing Wood 3.0; Jamie, 2026-12-14), the web's src/net/emotes.js and
// docs/EMOTES.md: short animated reactions a signed-in player or watcher sends from the
// pitch, bought with chips in the shop on the profile. This file
// is the part with no drawing: the catalog as the app reads it, the account's calls, the
// rules the picker, the Collection, the Shop and the pitch share, and the words. The catalog and its art
// are the site's (`EmoteStore`), never bundled, so a new emote needs no App Store build.

/// The web's `emoteTune`.
public enum EmoteTune {
  /// An emote plays this long, once (the catalog's `playback` says the same).
  public static let playMs = 2500
  /// The button rests after a send: the pitch takes one every 2 s a connection.
  public static let cooldownMs = 2000
  /// The emotes' opacity while the throw's ring runs, POWER and RELEASE (the web's
  /// `.look-swing .emote-bar`, web 3.1).
  public static let swingDim = 0.35
  /// The picker: the favorites, 4 by 2.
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

/// The side of the screen a watcher's emotes come in from (web 3.2.22, PROTOCOL.md
/// section 12 item 20; Jamie, 2026-12-19: "those emotes should notably come from the
/// sides of the screen to make it clear that it isn't from a player").
public enum CrowdSide: String, Sendable {
  case left, right

  /// The same side for the same member on every screen (the web's `crowdSide`): n = 0, then
  /// for each UTF-16 unit c of the id n = (n × 31 + c) mod 2³²; odd is left, even right.
  public static func of(_ member: String) -> CrowdSide {
    var n: UInt32 = 0
    for c in member.utf16 { n = n &* 31 &+ UInt32(c) }
    return n % 2 == 1 ? .left : .right
  }
}

/// One emote as the catalog gives it, its art's addresses made whole.
public struct Emote: Equatable, Sendable, Identifiable {
  public let id: String
  /// Its number in the catalog: the card's `e` bit and the order ties fall in.
  public let n: Int
  public let name: String
  public var displayName: String { ScreenWords.shared.label(name) }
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
  /// The animation's revision (the catalog's `revision`): a sound plays only when the
  /// sound index says it was made for this one (`EmoteSoundIndex.sound(for:in:)`).
  public var revision: String? = nil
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
  /// The tail-free bubble every list of emotes draws under each still (`bubbleShells`'
  /// `collection`); a catalog without it gives the crowd's, so a still is never shown on
  /// nothing (the web's `shells.list`).
  public let plainListShell: URL?
  /// The same for each tier the catalog's `bubbleShellsByTier` names (Club and Pro have
  /// their own outline), each missing one taken from the plain set (the web's
  /// `tierShells`).
  public let tierShells: [String: [EmotePlace: URL]]
  public let tierListShells: [String: URL]
  /// The artboard every emote and shell is drawn on (164 by 124).
  public let board: (width: Double, height: Double)
  /// The button's art and accessible name, and its size in points.
  public let button: (url: URL?, name: String, width: Double, height: Double)
  public let playMs: Int

  public static func == (a: EmoteCatalog, b: EmoteCatalog) -> Bool {
    a.url == b.url && a.revision == b.revision && a.list == b.list && a.shells == b.shells
      && a.plainListShell == b.plainListShell && a.tierShells == b.tierShells && a.tierListShells == b.tierListShells
      && a.board == b.board && a.button.url == b.button.url && a.button.name == b.button.name
      && a.playMs == b.playMs
  }

  public func emote(_ id: String) -> Emote? { byId[id] }

  /// The bubble at a place, in the emote's tier's outline (docs/EMOTES.md; the plain one
  /// for Beginner, a flag, or a catalog with no tier map).
  public func shell(_ place: EmotePlace, for e: Emote?) -> URL? {
    e?.tier.flatMap { tierShells[$0]?[place] } ?? shells[place]
  }

  /// The tail-free bubble a list draws under a still (the web's `listShell`): the tier's,
  /// else the plain one, else the crowd's, else the one served beside the catalog; never
  /// none. With no emote (an empty favorite's place) the plain one.
  public func listShell(for e: Emote?) -> URL? {
    e?.tier.flatMap { tierListShells[$0] } ?? plainListShell ?? Self.at(Self.listShellPath, url)
  }
  /// The tail-free bubble's own address beside the catalog (the web's `LIST_SHELL`).
  static let listShellPath = "bubbles/bubble-collection.png"

  /// Every bubble the catalog names (kept in the device's cache).
  public var allShells: [URL] {
    Array(shells.values) + [plainListShell].compactMap { $0 } + tierShells.values.flatMap(\.values)
      + Array(tierListShells.values)
  }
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
        ms: ms ?? EmoteTune.playMs,
        revision: e["revision"]?.string.flatMap { $0.isEmpty || $0.count > 64 ? nil : $0 })
      list.append(emote)
      byId[id] = emote
    }
    guard !list.isEmpty else { return nil }
    let roles = [(EmotePlace.far, "opponent"), (.near, "you"), (.crowd, "spectator")]
    let shells = json["bubbleShells"]
    var shellAt: [EmotePlace: URL] = [:]
    for (place, key) in roles {
      if let u = at(shells?[key]?.string, url) { shellAt[place] = u }
    }
    let plainList = at(shells?["collection"]?.string, url) ?? shellAt[.crowd]
    var tierShells: [String: [EmotePlace: URL]] = [:]
    var tierList: [String: URL] = [:]
    if let byTier = json["bubbleShellsByTier"], byTier.kind == .object {
      for tier in ["beginner", "club", "pro"] {
        guard let set = byTier[tier], set.kind == .object else { continue }
        var own: [EmotePlace: URL] = [:]
        for (place, key) in roles { own[place] = at(set[key]?.string, url) ?? shellAt[place] }
        tierShells[tier] = own
        if let list = at(set["collection"]?.string, url) ?? plainList ?? own[.crowd] { tierList[tier] = list }
      }
    }
    let board = json["artboard"]
    let b = json["button"]
    let scale = b?["scale"]?.double.flatMap { $0 > 0 ? $0 : nil } ?? 3
    let playMs = json["playback"]?["durationMs"]?.double.flatMap { $0.isFinite && $0 > 0 ? Int($0) : nil }
    return EmoteCatalog(
      url: url, revision: json["catalogRevision"]?.string ?? "", list: list, byId: byId,
      free: list.filter(\.free).map(\.id), shells: shellAt, plainListShell: plainList,
      tierShells: tierShells, tierListShells: tierList,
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

/// The rules (the web's mineOf, quickEight, collectionOrder, marketOrder, toggleFav, topUsed).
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

  /// The favorites: what the picker shows in a match and the Collection's top grid, in
  /// their order. Until the player chooses any they are the free eight, so the picker is
  /// never empty and the Collection starts from what the picker shows.
  public static func quickEight(_ cat: EmoteCatalog?, _ mine: MyEmotes?) -> [String] {
    let m = Self.mine(cat, mine)
    return Array((m.fav.isEmpty ? (cat?.free ?? []) : m.fav).prefix(EmoteTune.quick))
  }

  /// The Collection: the favorites, then every other emote owned in the catalog's order
  /// (the favorites are not repeated).
  /// The picker's pages (the web's `pickerPages`, web 3.2.22; Jamie, 2026-12-19: "the
  /// favorite 8 are the first options I should see however I should be able to swipe to
  /// see all the emotes I own and send any of them"): the quick eight first, then every
  /// other emote owned, in the catalog's order, eight to a page. Any owned emote sends.
  public static func pickerPages(_ cat: EmoteCatalog?, _ mine: MyEmotes?) -> [[String]] {
    let (fav, rest) = collectionOrder(cat, mine)
    var pages = [cat == nil ? quickEight(cat, mine) : fav]
    var i = 0
    while i < rest.count {
      pages.append(Array(rest[i..<min(rest.count, i + EmoteTune.quick)]))
      i += EmoteTune.quick
    }
    return pages
  }

  public static func collectionOrder(_ cat: EmoteCatalog?, _ mine: MyEmotes?) -> (fav: [String], rest: [String]) {
    guard let cat else { return ([], []) }
    let m = Self.mine(cat, mine)
    let fav = quickEight(cat, mine)
    return (fav, cat.list.filter { m.owned.contains($0.id) && !fav.contains($0.id) }.map(\.id))
  }

  /// The Shop's groups, in the web's order.
  public static let marketTiers = ["beginner", "club", "pro", "flags"]

  /// The Shop: every emote not owned, in groups by price (Beginner, Club, Pro, then Flags),
  /// each in the catalog's order; a group with none is left out.
  public static func marketOrder(_ cat: EmoteCatalog?, _ mine: MyEmotes?) -> [(tier: String, ids: [String])] {
    guard let cat else { return [] }
    let m = Self.mine(cat, mine)
    let tierOf = { (e: Emote) in e.flag ? "flags" : e.tier }
    return marketTiers.map { tier in
      (tier, cat.list.filter { !m.owned.contains($0.id) && tierOf($0) == tier }.map(\.id))
    }.filter { !$0.ids.isEmpty }
  }

  /// A tap in the Collection: on adds the emote at the end (at most eight), off takes it
  /// out. `full`: not added, eight are chosen already. The Collection passes the quick
  /// eight, so the first tap starts from the free eight the picker showed.
  public static func toggleFav(_ fav: [String], _ id: String, owned: Set<String>) -> (fav: [String], full: Bool) {
    let list = Array(fav.prefix(EmoteTune.favMax))
    if list.contains(id) { return (list.filter { $0 != id }, false) }
    guard owned.contains(id) else { return (list, false) }
    guard list.count < EmoteTune.favMax else { return (list, true) }
    return (list + [id], false)
  }

  /// What a tap in the Collection does (the web's `star`): the new favorites to save, or
  /// a line instead. At eight nothing is added; the last one stays, since an empty list is
  /// "not chosen" to the api and the picker, which would quietly bring back the free eight.
  public enum FavTap: Equatable, Sendable {
    case save([String])
    case full
    case last
  }

  public static func tapFav(_ cat: EmoteCatalog?, _ mine: MyEmotes?, _ id: String) -> FavTap {
    let next = toggleFav(quickEight(cat, mine), id, owned: Self.mine(cat, mine).owned)
    if next.full { return .full }
    if next.fav.isEmpty { return .last }
    return .save(next.fav)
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
  public static var button: String { gameText("Emotes") }
  public static var title: String { gameText("Emotes") }
  /// The picker's pages (the web's EMOTE_TEXT, web 3.2.22).
  public static var pagePrevious: String { gameText("Previous emotes") }
  public static var pageNext: String { gameText("More emotes") }
  public static func page(_ i: Int, _ n: Int) -> String { gameText("Page \(i) of \(n)") }
  public static var shopKicker: String { gameText("EMOTES") }
  public static var shopRow: String { gameText("Emotes") }
  public static func balance(_ n: Int) -> String { ChipsWords.balance(n) }
  public static func price(_ n: Int) -> String { ChipsWords.count(n) }
  /// The sheet's two tabs.
  public static var collection: String { gameText("Collection") }
  public static var market: String { gameText("Shop") }
  public static var favorites: String { gameText("Favorites") }
  public static func favCount(_ n: Int) -> String { gameText("\(n) of 8") }
  public static var favHelp: String { gameText("You send these in a match. Tap one to take it off.") }
  public static var more: String { gameText("More of yours") }
  public static var moreHelp: String { gameText("Tap one to make it a favorite.") }
  public static var noMore: String { gameText("Get more in the Shop.") }
  public static var favFull: String { gameText("You have eight favorites. Take one off first.") }
  public static var favLast: String { gameText("Keep at least one favorite.") }
  public static var buy: String { gameText("BUY") }
  /// The Shop card's foot once it is yours, and when the balance does not cover it.
  public static var owned: String { gameText("Owned") }
  /// just bought, on the card (web 3.1.25)
  public static var got: String { gameText("Yours!") }
  /// bought on this visit, on its tile in Your emotes (web 3.1.25)
  public static var fresh: String { gameText("NEW") }
  public static func short(_ n: Int) -> String { gameText("Need \(ChipsWords.count(n)) more") }
  /// The card's button that plays it again (spoken).
  public static var replay: String { gameText("Replay") }
  /// A Shop card's spoken name.
  public static func card(_ name: String, _ n: Int) -> String { gameText("\(name), \(ChipsWords.count(n)) chips") }
  public static var allBought: String { gameText("You have every emote. Nice!") }
  public static var noChips: String { gameText("Need more chips") }
  public static var shopShut: String { gameText("Shop closed") }
  public static var failed: String { gameText("That did not work. Try again.") }
  public static var loading: String { gameText("Loading...") }
  /// The Shop's group heads.
  public static var tiers: [String: String] { ["beginner": gameText("Beginner"), "club": gameText("Club"), "pro": gameText("Pro"), "flags": gameText("Flags")] }
  public static var mostUsed: String { gameText("Most used") }
  public static var mostUsedHere: String { gameText("Most used here") }
  public static func times(_ n: Int) -> String { n == 1 ? gameText("1 time") : gameText("\(ChipsWords.count(n)) times") }
  public static var crowd: String { gameText("CROWD") }

  /// A purchase refused (the web's sayFail).
  public static func buyRefused(_ code: String?) -> String {
    switch code {
    case "chips": return noChips
    case "chips-off": return shopShut
    case "active-elsewhere": return ActiveWords.shop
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

/// The Locker tab's words (3.1, the web's src/ui/look/locker.jsx `LOCKER_TEXT`).
public enum LockerWords {
  public static var title: String { gameText("Locker") }
  public static var shop: String { gameText("SHOP") }
  public static var shopTitle: String { gameText("Shop") }
  public static var back: String { gameText("Back to the Locker") }
  public static func chips(_ n: Int) -> String { n == 1 ? gameText("chip") : gameText("chips") }
  /// How many of today's games still earn chips: "3 more chip games today", or "More at
  /// midnight" once all are paid.
  public static func today(left: Int, of: Int, paid: Int) -> String {
    guard left > 0 else { return gameText("More at midnight") }
    return paid == 0
      ? (left == 1 ? gameText("1 chip game today") : gameText("\(left) chip games today"))
      : (left == 1 ? gameText("1 more chip game today") : gameText("\(left) more chip games today"))
  }
  /// The chips card's line: "chips · 3 more chip games today" (no chips answer: "chips").
  public static func cardLine(_ balance: Int, _ chips: MyChips?) -> String {
    guard let chips else { return Self.chips(balance) }
    return "\(Self.chips(balance)) · \(today(left: chips.allLeft, of: chips.allOf, paid: chips.allPaid))"
  }
  public static var yours: String { gameText("Your emotes") }
  public static func yoursNote(_ n: Int, of: Int) -> String { gameText("\(n) of \(of)") }
  public static func favCount(_ n: Int) -> String { gameText("\(n) of \(EmoteTune.favMax) favorites") }
  public static var newIn: String { gameText("New in the shop") }
  /// How many New in the shop shows (SHOP has the rest).
  public static let newInShop = 3
}

/// The game's small moments (web 3.1.25, src/ui/motion.js; Jamie, 2026-12-15: "We need to
/// add some animation and impact to certain game events"): how long a number counts to
/// its new value, the web's `countMs`, how long a bought emote's card says Yours! before it
/// closes (`BOUGHT_MS`), and how the emote then flies (`flyTo`).
public enum Moments {
  /// Seconds a count runs: none for no change, quick for a few chips, never past 1.4.
  public static func countSeconds(from: Int, to: Int) -> Double {
    let d = abs(Double(to) - Double(from))
    guard d > 0 else { return 0 }
    return (min(1400, 450 + 180 * log10(1 + d))).rounded() / 1000
  }
  public static let boughtSeconds = 1.1
  public static let flySeconds = 0.65

  /// A picture `p` (0 to 1) of the way from `from` to `to`, moved from where it stood and
  /// scaled about its middle: up a little and half shrunk at 0.4, then small in its place.
  public static func flight(_ p: Double, from: CGRect, to: CGRect) -> (x: Double, y: Double, scale: Double, opacity: Double) {
    guard from.width > 0, from.height > 0 else { return (0, 0, 1, 1) }
    let dx = Double(to.midX - from.midX), dy = Double(to.midY - from.midY)
    let small = max(0.12, min(Double(to.width / from.width), Double(to.height / from.height)))
    let half = 0.5 + small / 2
    let mid = (
      x: dx * 0.35 - Double(from.width) * (1 - half) / 2, y: dy * 0.35 - 40 - Double(from.height) * (1 - half) / 2)
    func way(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
    if p < 0.4 {
      let t = p / 0.4
      return (way(0, mid.x, t), way(0, mid.y, t), way(1, half, t), 1)
    }
    let t = (p - 0.4) / 0.6
    return (way(mid.x, dx, t), way(mid.y, dy, t), way(half, small, t), way(1, 0.6, t))
  }
}

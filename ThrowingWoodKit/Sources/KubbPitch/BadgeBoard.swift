import Foundation
import KubbEngine

// The Badges board (Throwing Wood 2.1.2; the design's Badges board), the web's
// src/ui/badges-board.js and the moment's parts of src/ui/badge-moment.js: every badge
// with its coin, its pips and the way to its next level. The rules and counts are the
// engine's (`badges.list`) and the api's (`account/badges`); this only arranges them.

/// One badge as a list names it: the site's served `/badges.json` (3.0; the web's
/// docs/VERSIONS.md "/badges.json") or the engine's `badges.list`.
public struct BadgeDef: Sendable, Equatable {
  public let id, family, name: String
  public let words: String?
  /// `play` (the engine's), or one of the api's kinds (`count`, `event`, `first`,
  /// `build`), or one no build knows yet: every kind is drawn the same.
  public let kind: String
  /// Its levels in order: Beginner, Club and Pro, or `one` ("Got it") for a badge had
  /// or not (`Badges.order`).
  public let steps: [String]
  /// What each of `steps` takes (nil: the list names none).
  public let levels: [Int?]
  /// The served icon's path template (`/art/badges/<id>-{level}-{size}.png`), for a
  /// badge the app has no art for.
  public let icon: String?

  public init(
    id: String, family: String, name: String, words: String? = nil, kind: String = "play",
    steps: [String] = Badges.levels, levels: [Int?], icon: String? = nil
  ) {
    self.id = id
    self.family = family
    self.name = name
    self.words = words
    self.kind = kind
    self.steps = steps
    self.levels = levels
    self.icon = icon
  }
}

/// A list of badges: in its order, with its families and their names. The served one when
/// the site's `/badges.json` could be had, else the engine's (`BadgeDefs` in the app).
public struct BadgeList: Sendable, Equatable {
  public let badges: [BadgeDef]
  public let families: [String]
  public let familyNames: [String: String]
  /// The levels' names the list gives ("Got it" for `one`).
  public let levelNames: [String: String]
  /// The icons' sizes in pixels (`icons.sizes`).
  public let iconSizes: [Int]

  public static let maxBytes = 64 * 1024
  public static let maxBadges = 40

  public init(
    badges: [BadgeDef], families: [String], familyNames: [String: String],
    levelNames: [String: String] = Badges.levelNames, iconSizes: [Int] = [64, 128, 256, 512]
  ) {
    self.badges = badges
    self.families = families
    self.familyNames = familyNames
    self.levelNames = levelNames
    self.iconSizes = iconSizes
  }

  /// The engine's `badges.list`: every badge `play`, three levels.
  public static func read(_ node: JSONNode) -> BadgeList {
    let defs: [BadgeDef] = (node["badges"]?.items ?? []).compactMap { d in
      guard let id = d["id"]?.string, let family = d["family"]?.string else { return nil }
      return BadgeDef(
        id: id, family: family, name: d["name"]?.string ?? id, words: d["words"]?.string,
        levels: Badges.levels.map { d["levels"]?[$0]?.int })
    }
    var names: [String: String] = [:]
    for (k, v) in node["familyNames"]?.members ?? [] { if let s = v.string { names[k] = s } }
    let families = (node["families"]?.items ?? []).compactMap(\.string)
    return BadgeList(badges: defs, families: families, familyNames: names)
  }

  /// The site's `/badges.json`, checked as the web's `readBadgeList` checks it
  /// (docs/VERSIONS.md "What the Apple apps mirror"): version 1 and at most 40 badges, or
  /// nil. Each badge kept needs an id of 1 to 24 letters, a name of 1 to 32 characters and
  /// at least one level as a whole number; the rest, and a badge listed twice after its
  /// first, are dropped. Words over 140 characters are left out; a family the list does
  /// not name is added after its families.
  public init?(json text: String) {
    guard text.utf8.count <= Self.maxBytes, let x = try? JSONNode.parse(text), x.kind == .object,
      x["v"]?.int == 1, let list = x["badges"], list.kind == .array, list.items.count <= Self.maxBadges
    else { return nil }
    func str(_ v: JSONNode?, _ max: Int) -> String? {
      guard let s = v?.string, !s.isEmpty, s.count <= max else { return nil }
      return s
    }
    var defs: [BadgeDef] = []
    for b in list.items where b.kind == .object {
      guard let id = b["id"]?.string, Badges.isId(id), let name = str(b["name"], 32),
        !defs.contains(where: { $0.id == id })
      else { continue }
      var steps: [String] = []
      var levels: [Int?] = []
      for l in Badges.order {
        if let v = b["levels"]?[l], v.kind == .number, let n = v.int, Double(n) == v.double, n >= 0 {
          steps.append(l)
          levels.append(n)
        }
      }
      guard !steps.isEmpty else { continue }
      let icon = str(b["icon"], 80).flatMap { Badges.isIcon($0) ? $0 : nil }
      defs.append(
        BadgeDef(
          id: id, family: str(b["family"], 24) ?? "special", name: name, words: str(b["words"], 140),
          kind: str(b["kind"], 24) ?? "play", steps: steps, levels: levels, icon: icon))
    }
    guard !defs.isEmpty else { return nil }
    var families = (x["families"]?.items ?? []).compactMap { str($0, 24) }
    for d in defs where !families.contains(d.family) { families.append(d.family) }
    func names(_ node: JSONNode?) -> [String: String] {
      var out: [String: String] = [:]
      for (k, v) in node?.members ?? [] where (1...24).contains(k.count) {
        if let s = str(v, 32) { out[k] = s }
      }
      return out
    }
    let sizes = (x["icons"]?["sizes"]?.items ?? []).compactMap(\.int)
    self.init(
      badges: defs, families: families, familyNames: names(x["familyNames"]),
      levelNames: Badges.levelNames.merging(names(x["levelNames"])) { $1 },
      iconSizes: !sizes.isEmpty && sizes.allSatisfy({ $0 > 0 }) ? sizes : [64, 128, 256, 512])
  }

  /// The list from an engine with badges (2.1 and later), or nil.
  public static func of(_ engine: Engine) -> BadgeList? {
    guard let raw = try? engine.call("badges.list", json: "{}"), let node = try? JSONNode.parse(raw),
      node["badges"]?.kind == .array
    else { return nil }
    return read(node)
  }

  public func badge(_ id: String) -> BadgeDef? { badges.first { $0.id == id } }

  /// A served icon's path for a badge at a level, drawn `px` pixels across: the smallest
  /// size that covers it. Nil for a badge with no icon in the list.
  public func iconPath(_ id: String, level: String, px: Double) -> String? {
    guard let template = badge(id)?.icon else { return nil }
    let size = iconSizes.sorted().first { Double($0) >= px } ?? iconSizes.max() ?? 512
    return template.replacingOccurrences(of: "{level}", with: level)
      .replacingOccurrences(of: "{size}", with: String(size))
  }
}

/// One badge on the board: what it is, and where a player stands on it.
public struct BoardBadge: Sendable, Equatable, Identifiable {
  public let id, family, name: String
  public let words: String?
  public var displayName: String { ScreenWords.shared.label(name) }
  public var detail: String? { words.map(ScreenWords.shared.label) }
  public var kind: String = "play"
  /// Its levels in order (three, or `one`).
  public var steps: [String] = Badges.levels
  public let levels: [Int?]
  public let count: Int
  /// 0 not yet, then 1 for its first level, up to `steps.count`.
  public let level: Int
  /// When each level came (the api's seconds), by level name.
  public let earned: [String: Double]

  public init(
    id: String, family: String, name: String, words: String?, kind: String = "play",
    steps: [String] = Badges.levels, levels: [Int?], count: Int, level: Int, earned: [String: Double]
  ) {
    self.id = id
    self.family = family
    self.name = name
    self.words = words
    self.kind = kind
    self.steps = steps
    self.levels = levels
    self.count = count
    self.level = level
    self.earned = earned
  }

  /// A badge had or not ("Got it").
  public var oneLevel: Bool { steps.count == 1 }
  /// Its level's name ("club", "one"), nil for none.
  public var levelName: String? { level > 0 && level <= steps.count ? steps[level - 1] : nil }
}

/// The way from a badge's level to its next: "12 of 20 to Club".
public struct BadgeProgress: Sendable, Equatable {
  /// 0 to 100.
  public let pct: Int
  /// The next level's name ("club"), nil at Pro.
  public let next: String?
  public let toNext: String?
  public let more: String?
}

public struct BadgeBoard: Sendable, Equatable {
  public struct Family: Sendable, Equatable, Identifiable {
    public let id, name: String
    public let badges: [BoardBadge]
  }
  public let badges: [BoardBadge]
  /// Levels earned, and of how many (each badge's own: three, or one).
  public let levels, of: Int
  /// Badges with a count or a level.
  public let started: Int
  public let families: [Family]

  /// The board from the engine's list and what a player is known to have, with the days
  /// each level came.
  public init(list: BadgeList, known: [String: BadgeCount], earned: [String: [String: Double]] = [:]) {
    let badges = list.badges.map { d -> BoardBadge in
      let had = known[d.id] ?? BadgeCount(0, 0)
      // a level once shown never goes (the api's rule): the higher of the two
      let level = min(d.steps.count, max(had.level, Badges.reached(d.levels, had.count)))
      return BoardBadge(
        id: d.id, family: d.family, name: d.name, words: d.words, kind: d.kind, steps: d.steps, levels: d.levels,
        count: had.count, level: level, earned: earned[d.id] ?? [:])
    }
    self.badges = badges
    levels = badges.reduce(0) { $0 + $1.level }
    // each badge's own levels: three, or one
    of = badges.reduce(0) { $0 + $1.steps.count }
    started = badges.filter { $0.count > 0 || $0.level > 0 }.count
    let order = list.families.isEmpty ? badges.map(\.family).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } } : list.families
    families = order.compactMap { f in
      let these = badges.filter { $0.family == f }
      return these.isEmpty ? nil : Family(id: f, name: ScreenWords.shared.label(list.familyNames[f] ?? f).uppercased(), badges: these)
    }
  }

  /// Another player's badges as their card gives them (a tag lookup's `player`: each
  /// `id: [count, level]` and the api's one time it reached its level, `earned`, in ms),
  /// the web's `mineShape`: the time goes under the level reached ("club", or "one" for a
  /// badge of one level), so the shelf orders by it (`newest`) and the detail shows it.
  public init(card: MemberCard, list: BadgeList) {
    let earned = Dictionary(uniqueKeysWithValues: card.earned.map { id, ms -> (String, [String: Double]) in
      let at = Double(ms) / 1000
      var e = ["one": at]
      if let level = card.badges?[id]?.level, (1...3).contains(level) { e[Badges.levels[level - 1]] = at }
      return (id, e)
    })
    self.init(list: list, known: card.badges ?? [:], earned: earned)
  }

  public func badge(_ id: String) -> BoardBadge? { badges.first { $0.id == id } }

  /// The badges whose newest level came last, newest first.
  public func newest(_ n: Int = 4) -> [BoardBadge] {
    struct Row { let b: BoardBadge; let t: Double; let i: Int }
    var rows: [Row] = []
    for (i, b) in badges.enumerated() where b.level > 0 {
      rows.append(Row(b: b, t: b.earned.values.max() ?? 0, i: i))
    }
    rows.sort { x, y in
      if x.t != y.t { return x.t > y.t }
      if x.b.level != y.b.level { return x.b.level > y.b.level }
      return x.i < y.i
    }
    return rows.prefix(n).map(\.b)
  }

  /// ALSO CLOSER: the `n` badges this match did not change that are nearest their next level.
  public func alsoCloser(_ changes: [BadgeChange], _ n: Int = 2) -> [(badge: BoardBadge, way: BadgeProgress)] {
    let changed = Set(changes.map(\.id))
    var rows: [(badge: BoardBadge, way: BadgeProgress, i: Int)] = []
    for (i, b) in badges.enumerated() where !changed.contains(b.id) && b.level < b.steps.count && b.count > 0 {
      let way = BadgeBoard.progress(b)
      if way.toNext != nil { rows.append((b, way, i)) }
    }
    rows.sort { a, b in a.way.pct != b.way.pct ? a.way.pct > b.way.pct : a.i < b.i }
    return rows.prefix(n).map { (badge: $0.badge, way: $0.way) }
  }

  /// The way from this level to the next; a Pro badge has none, and a one-level badge
  /// has no way to show: it is had or not.
  public static func progress(_ b: BoardBadge) -> BadgeProgress {
    if b.level >= b.steps.count { return BadgeProgress(pct: 100, next: nil, toNext: nil, more: nil) }
    let next = b.steps[b.level]
    guard b.steps.count > 1, b.level < b.levels.count, let at = b.levels[b.level] else {
      return BadgeProgress(pct: 0, next: next, toNext: nil, more: nil)
    }
    let from = b.level == 0 ? 0 : (b.levels[b.level - 1] ?? 0)
    let span = max(1, at - from)
    let pct = max(0, min(100, Int((100 * Double(b.count - from) / Double(span)).rounded())))
    return BadgeProgress(
      pct: pct, next: next, toNext: BadgeWords.toNext(b.count, at, next), more: BadgeWords.more(max(0, at - b.count), next))
  }

  /// The change a card leads with: the highest level reached, the first of those.
  public static func topChange(_ changes: [BadgeChange]) -> BadgeChange? {
    var best: BadgeChange?
    var bestLevel = -2
    for c in changes {
      let l = Badges.levels.firstIndex(of: c.to) ?? -1
      if l > bestLevel { best = c; bestLevel = l }
    }
    return best
  }
}

/// The board's and the moment's words, the web's BADGE_TEXT and MOMENT_TEXT.
public enum BadgeWords {
  public static var title: String { gameText("Badges") }
  public static var done: String { gameText("DONE") }
  public static var back: String { gameText("BADGES") }
  public static var all: String { gameText("ALL BADGES") }
  public static var row: String { gameText("BADGES") }
  public static var notYet: String { gameText("Not yet") }
  /// A one-level badge's level (`levelNames.one`).
  public static var gotIt: String { gameText("Got it") }
  public static var reached: String { gameText("Reached") }
  public static var allThree: String { gameText("All three levels") }
  public static var none: String { gameText("No badges yet. Play a match to start one.") }
  public static var newLevel: String { gameText("NEW LEVEL") }
  public static var newLevels: String { gameText("NEW LEVELS") }
  public static var closer: String { gameText("ALSO CLOSER") }
  public static var signIn: String { gameText("SIGN IN TO KEEP THESE") }

  public static func levels(_ n: Int, of: Int) -> String { gameText("\(n) of \(of) levels") }
  public static func started(_ n: Int, of: Int) -> String { gameText("\(n) of \(of) badges started") }
  public static func toNext(_ n: Int, _ at: Int, _ level: String) -> String {
    gameText("\(n) of \(at) to \(Badges.levelNames[level] ?? level)")
  }
  public static func more(_ n: Int, _ level: String) -> String { gameText("\(n) more to \(Badges.levelNames[level] ?? level)") }
  /// "Beginner", or "Not yet" for no level.
  public static func level(_ level: Int) -> String {
    level > 0 ? Badges.levelNames[Badges.levels[level - 1]] ?? "" : notYet
  }
  /// A badge's level in words: "Club", "Got it", or "Not yet".
  public static func level(_ b: BoardBadge) -> String {
    b.levelName.map { Badges.levelNames[$0] ?? $0 } ?? notYet
  }
  /// What a row says under a badge with no way left to show: "Got it" (or its words while
  /// not yet) for a one-level badge, else "25 doubles · all three levels".
  public static func done(_ b: BoardBadge) -> String {
    b.oneLevel ? (b.level > 0 ? gotIt : b.detail ?? "") : "\(count(b.id, b.count)) · \(allThree.lowercased())"
  }
  /// "Double · Club"
  public static func title(_ name: String, _ level: String) -> String { "\(name) · \(Badges.levelNames[level] ?? level)" }
  /// "Your 20th double."
  public static func nth(_ n: Int, _ unit: String) -> String { gameText("Your \(ordinal(n)) \(unit).") }
  /// "The bar starts again toward Pro."
  public static func again(_ level: String) -> String { gameText("The bar starts again toward \(Badges.levelNames[level] ?? level).") }

  public static func ordinal(_ n: Int) -> String {
    switch ScreenWords.shared.language.rawValue {
    // "Tu doble n.º 20" and "Tu victoria n.º 20" share the same number label.
    case "es", "fr": return String(n)
    case "de", "da": return "\(n)."
    case "nl": return "\(n)e"
    case "sv":
      let suffix = [1, 2].contains(n % 10) && ![11, 12].contains(n % 100) ? "a" : "e"
      return "\(n):\(suffix)"
    default: break
    }
    let t = n % 100
    let s = (11...13).contains(t) ? "th" : ["th", "st", "nd", "rd"].indices.contains(n % 10) ? ["th", "st", "nd", "rd"][n % 10] : "th"
    return "\(n)\(s)"
  }

  /// What each badge counts, one and many (the web's BADGE_UNITS, until the engine
  /// carries them; docs/CLIENT.md "Badges").
  public static let units: [String: (String, String)] = [
    "double": ("double", "doubles"), "triple": ("triple", "triples"), "firstBase": ("match", "matches"),
    "eightMetres": ("kubb", "kubbs"), "kingsEnd": ("win", "wins"), "cleanTurn": ("turn", "turns"),
    "tightDrill": ("drill", "drills"), "played": ("match", "matches"), "winner": ("win", "wins"),
    "comeback": ("comeback", "comebacks"), "winStreak": ("in a row", "in a row"), "beatPro": ("win", "wins"),
    "fullPitch": ("game", "games"), "regular": ("game", "games"), "threeCountries": ("match", "matches"),
    "host": ("game", "games"), "rivals": ("game", "games"), "kubbNight": ("night", "nights"),
    "allScenes": ("scene", "scenes"), "everySurface": ("surface", "surfaces"), "yearOfKubb": ("season", "seasons"),
  ]

  /// "25 doubles", "1 double", or the number alone for a badge with no words.
  public static func count(_ id: String, _ n: Int) -> String {
    guard let u = units[id] else { return "\(n)" }
    return "\(n) \(ScreenWords.shared.label(n == 1 ? u.0 : u.1))"
  }

  /// "Reached 21 Nov" from the api's seconds; "Reached" without a day.
  public static func reachedOn(_ seconds: Double?) -> String {
    guard var seconds, seconds.isFinite, seconds > 0 else { return reached }
    // a row the api kept in milliseconds before 2026-12-10
    if seconds > 1e11 { seconds /= 1000 }
    let f = DateFormatter()
    f.locale = ScreenWords.shared.locale(english: "en_GB")
    f.dateFormat = "d MMM"
    return "\(reached) \(f.string(from: Date(timeIntervalSince1970: seconds)))"
  }
}

/// Private mode achievements from GET account/badges?variant=any. Kubb's
/// totals, ranks, profile cards and Next card deliberately stay separate.
public struct ModeBadgeGroup: Sendable, Equatable, Identifiable {
  public let id, name: String
  public let badges: [BoardBadge]
  public var displayName: String { ScreenWords.shared.label(name) }
  public var earned: Int { badges.filter { $0.level > 0 }.count }

  public static func read(_ reply: JSONNode) -> [ModeBadgeGroup] {
    var seen = Set<String>()
    var families = Set<String>()
    let rows = reply["badges"]?.items ?? []
    return (reply["groups"]?.items ?? []).compactMap { group in
      guard let id = group["id"]?.string, Badges.isId(id), families.insert(id).inserted,
            let title = group["name"]?.string, !title.isEmpty else { return nil }
      let badges: [BoardBadge] = rows.compactMap { row in
        guard row["group"]?.string == id,
              let key = row["id"]?.string, Badges.isId(key),
              let name = row["name"]?.string, !name.isEmpty,
              let words = row["words"]?.string else { return nil }
        let targets = Badges.levels.map { row["levels"]?[$0]?.int }
        guard targets.allSatisfy({ ($0 ?? 0) > 0 }), seen.insert(key).inserted else { return nil }
        // The server grants each level. A lower count can be better, and
        // crossing a threshold before verification must not grant a badge.
        let index = row["level"]?.string.flatMap { Badges.levels.firstIndex(of: $0) }
        var dates = [String: Double]()
        for step in Badges.levels { dates[step] = row["earned"]?[step]?.double }
        return BoardBadge(id: key, family: id, name: name, words: words,
                          kind: row["best"]?.bool == true ? "mode-best" : "mode",
                          levels: targets, count: max(0, row["count"]?.int ?? 0),
                          level: index.map { $0 + 1 } ?? 0, earned: dates)
      }
      return badges.isEmpty ? nil : ModeBadgeGroup(id: id, name: title, badges: badges)
    }
  }

  /// Never fetch an arbitrary URL supplied in an account reply.
  public static func icon(_ id: String, level: String, px: Double) -> String? {
    guard Badges.isId(id), Badges.levels.contains(level) else { return nil }
    let size = [64, 128, 256, 512].first { Double($0) >= px } ?? 512
    return "/art/modes/\(id)-\(level)-\(size).png"
  }
}

extension BoardBadge {
  public var modeBadge: Bool { kind == "mode" || best }
  public var best: Bool { kind == "mode-best" }
  public var bestLine: String {
    guard count > 0 else { return BadgeWords.notYet }
    return gameText("Best · \(count) batons")
  }
  /// What a level asks: "25 doubles", or where fewer is better "12 batons or fewer".
  public func target(_ n: Int) -> String {
    best ? gameText("\(n) \(gameText("batons")) or fewer") : BadgeWords.count(id, n)
  }
}

extension AccountAPI {
  public func modeBadges() async throws -> [ModeBadgeGroup] {
    let reply = try await send("account/badges", query: [URLQueryItem(name: "variant", value: "any")])
    return ModeBadgeGroup.read(reply)
  }
}

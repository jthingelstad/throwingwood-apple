import Foundation
import KubbEngine

// Generated names (kubb-engine docs/NAMES.md, its docs/SESSION.md "Names"; the owner,
// 2026-11-21: no typed name anywhere): every player and team name is made from the
// engine's word lists, never typed. This is the app's door to the engine's `names.*`
// calls, and the one place a name that arrives from outside (a pitch, a kept match, a
// shared replay) is checked before it is shown. The web's src/game/names.js, call for
// call.
//
// A name is kept and sent as its text. Slots are 0-based and parts `{ shape, words }`,
// as the engine has them. A side of one player is named after that player, so a team
// name there is checked as a player's (`teamPasses`).

/// A name's words as the engine gives them: its shape's id (`adj`; for a team also
/// `wood` or `the`) and one word per slot.
public struct NameParts: Equatable, Sendable {
  public var shape: String
  public var words: [String]
  public init(shape: String, words: [String]) {
    self.shape = shape
    self.words = words
  }
  var js: JS { .object([("shape", .string(shape)), ("words", .array(words.map(JS.string)))]) }
  init?(_ node: JSONNode?) {
    guard let node, let shape = node["shape"]?.string, node["words"]?.kind == .array else { return nil }
    self.shape = shape
    words = node["words"]!.items.map { $0.string ?? "" }
  }
}

/// What `names.valid` says of a text: a generated name of the kind (`ok`, with its
/// parts), or one of the engine's own names for no name (`isDefault`: "Computer",
/// "Team A", "Player 1" and so on).
public struct NameCheck: Equatable, Sendable {
  public let ok: Bool
  public let isDefault: Bool
  public let parts: NameParts?
  /// A bot name ("Club Bot", engine 3.0.3): a computer's only, never a person's (`ok`
  /// stays false for it).
  public var bot: Bool = false
  /// What a boundary takes: a generated name or a default.
  public var passes: Bool { ok || isDefault }
}

public enum NameKind: String, Sendable { case player, team }

@MainActor public final class Names {
  public let engine: Engine
  private let seed: () -> Int
  private var checked: [NameKind: [String: NameCheck]] = [:]
  private var prefixes: [String: String?]?

  /// `seed` is this device's own randomness (the system's generator) unless a test
  /// gives its own.
  public init(engine: Engine, seed: @escaping () -> Int = Names.randomSeed) {
    self.engine = engine
    self.seed = seed
  }

  /// A whole-number seed from the system's random source (arc4random on Apple's
  /// platforms), as the web takes one from crypto.getRandomValues.
  nonisolated public static func randomSeed() -> Int {
    var g = SystemRandomNumberGenerator()
    return Int(g.next() & 0x7fff_ffff)
  }

  /// The engine's names for no name (its names.words `defaults`): "Player n" for a
  /// member, n its place on its side (1 to 6), and "Team A" / "Team B" for a side.
  nonisolated public static func playerDefault(_ n: Int) -> String { "Player \(max(1, min(6, n)))" }
  /// A computer seat with no name the engine passes (the engine's docs/PITCH.md: "shown as
  /// `Computer`").
  nonisolated public static let computer = "Computer"
  nonisolated public static func teamDefault(_ side: String) -> String { "Team \(side == "B" ? "B" : "A")" }

  private func call(_ name: String, _ args: [(String, JS)]) throws -> JSONNode {
    try JSONNode.parse(engine.call("names." + name, json: JS.object(args).ascii))
  }

  /// A name drawn from this device's randomness; `keep` holds locked words (a nil word is
  /// open). Nil only when the kept words make no name.
  public func roll(_ kind: NameKind, keep: (shape: String, words: [String?])? = nil) throws
    -> (text: String, parts: NameParts)?
  {
    var args: [(String, JS)] = [("kind", .string(kind.rawValue)), ("seed", .int(seed()))]
    if let keep {
      args.append(
        ("keep", .object([("shape", .string(keep.shape)), ("words", .array(keep.words.map { $0.map(JS.string) ?? .null }))])))
    }
    let r = try call("roll", args)
    guard let text = r["text"]?.string, let parts = NameParts(r["parts"]) else { return nil }
    return (text, parts)
  }

  /// The next word in `slot` that makes a name with the others (`dir` 1 or -1).
  public func step(_ kind: NameKind, _ parts: NameParts, slot: Int, dir: Int = 1) throws -> (text: String, parts: NameParts)? {
    let r = try call("step", [("kind", .string(kind.rawValue)), ("parts", parts.js), ("slot", .int(slot)), ("dir", .int(dir))])
    guard r["moved"]?.bool == true, let text = r["text"]?.string, let p = NameParts(r["parts"]) else { return nil }
    return (text, p)
  }

  /// Every word `slot` can take with the other words as they are, in `step`'s order.
  /// `whole` (engine 2.1.0 on): the themes' words too, as the name picker offers them.
  public func choices(_ kind: NameKind, _ parts: NameParts, slot: Int, whole: Bool = false) throws -> [String] {
    var args: [(String, JS)] = [("kind", .string(kind.rawValue)), ("parts", parts.js), ("slot", .int(slot))]
    if whole { args.append(("whole", .bool(true))) }
    return try call("choices", args)["words"]?.items.compactMap(\.string) ?? []
  }

  /// The text for parts, or nil when they make no name.
  public func make(_ kind: NameKind, _ parts: NameParts) throws -> String? {
    try call("make", [("kind", .string(kind.rawValue)), ("parts", parts.js)])["text"]?.string
  }

  /// `names.valid`, kept per text.
  public func valid(_ kind: NameKind, _ text: String?) -> NameCheck {
    guard let text else { return NameCheck(ok: false, isDefault: false, parts: nil) }
    if let v = checked[kind]?[text] { return v }
    let r = try? call("valid", [("kind", .string(kind.rawValue)), ("text", .string(text))])
    var v = NameCheck(ok: r?["ok"]?.bool == true, isDefault: r?["default"]?.bool == true, parts: NameParts(r?["parts"]))
    v.bot = r?["bot"]?.bool == true
    if (checked[kind]?.count ?? 0) > 512 { checked[kind] = [:] }
    checked[kind, default: [:]][text] = v
    return v
  }

  /// A generated name or a default: what a boundary takes.
  public func passes(_ kind: NameKind, _ text: String?) -> Bool { valid(kind, text).passes }

  /// A computer player's name by its level (engine 3.0.3, `names.botName`): "Club Bot",
  /// "Club Bot 2". Nil on an engine before 3.0.3, which takes only "Computer".
  public func botName(level: String, n: Int = 1) -> String? {
    (try? call("botName", [("level", .string(level)), ("n", .int(n))]))?["name"]?.string
  }

  /// A team's name: a team name, or on a side of one player that player's name, a bot's
  /// "Club Bot" too (engine 3.0.3; Codex on #251: Your online games showed "Team B").
  public func teamPasses(_ text: String?, players: Int = 2) -> Bool {
    passes(.team, text) || (players == 1 && (passes(.player, text) || valid(.player, text).bot))
  }

  /// The text when it passes, else the fallback (the default for its place).
  public func shown(_ kind: NameKind, _ text: String?, fallback: String) -> String {
    passes(kind, text) ? text! : fallback
  }

  /// Every name of a kind (`names.all`): for measuring, never on a screen.
  public func all(_ kind: NameKind) throws -> [String] {
    try call("all", [("kind", .string(kind.rawValue))])["names"]?.items.compactMap(\.string) ?? []
  }

  /// The literal first word of a shape ("The" for a team's `the`), or nil: shown as text,
  /// not a slot.
  public func prefix(_ kind: NameKind, shape: String) -> String? {
    readShapes()
    return prefixes?[kind.rawValue + "/" + shape] ?? nil
  }

  /// The list each slot of a shape draws from ("adjectives", "woods", "teams"), in
  /// order: what a word is (the name picker's "Describing word", "Tree").
  public func slotLists(_ kind: NameKind, shape: String) -> [String] {
    readShapes()
    return slotsOf[kind.rawValue + "/" + shape] ?? []
  }
  private var slotsOf: [String: [String]] = [:]
  private func readShapes() {
    guard prefixes == nil else { return }
    var out: [String: String?] = [:]
    if let shapes = try? call("words", [])["shapes"] {
      for k in [NameKind.player, .team] {
        for s in shapes[k.rawValue]?.items ?? [] {
          guard let id = s["id"]?.string else { continue }
          out[k.rawValue + "/" + id] = s["prefix"]?.string
          slotsOf[k.rawValue + "/" + id] = (s["slots"]?.items ?? []).compactMap(\.string)
        }
      }
    }
    prefixes = out
  }

  // MARK: - Themes and the whole-name draw (engine 2.1.0; kubb-engine docs/SESSION.md
  // "Names", docs/NAMES.md sections 12 and 13)

  /// A theme: its id (`wood`), the name it is shown by ("Wood") and its words by list
  /// (`adjectives`, `woods`, `teams`): the name picker's headings.
  public struct Theme: Equatable, Sendable {
    public let id: String
    public let name: String
    public var lists: [String: [String]] = [:]
  }

  /// A name as the builder's reels: the shape's literal ("The", `slot` nil: shown as
  /// text, never spun), then one reel per slot.
  public struct Reel: Equatable, Sendable {
    public let word: String
    public let slot: Int?
  }

  /// What `names.parts` and `names.spin` give: the text, its parts, its reels, and the
  /// slots whose word a spin changed.
  public struct Reels: Equatable, Sendable {
    public let text: String
    public let parts: NameParts
    public let reels: [Reel]
    public let spun: [Int]
    init?(_ r: JSONNode) {
      guard let text = r["text"]?.string, let parts = NameParts(r["parts"]) else { return nil }
      self.text = text
      self.parts = parts
      reels = (r["reels"]?.items ?? []).compactMap { n in
        n["word"]?.string.map { Reel(word: $0, slot: n["slot"]?.int) }
      }
      spun = (r["spun"]?.items ?? []).compactMap(\.int)
    }
  }

  /// A name as reels, or nil when it is not a name of the kind (or the engine is before
  /// 2.1.0).
  public func parts(_ kind: NameKind, _ text: String) -> Reels? {
    (try? call("parts", [("kind", .string(kind.rawValue)), ("text", .string(text))])).flatMap(Reels.init)
  }

  /// A turn of the reels from this device's randomness (the web's names.spin): every slot
  /// of `parts` not in `lock` gets another word, from one theme's words when `theme` is
  /// given; `surprise` (or no `parts`) is a whole new name of any shape. Nil when the held
  /// words leave no name.
  public func spin(
    _ kind: NameKind, parts: NameParts? = nil, lock: [Int] = [], theme: String? = nil, surprise: Bool = false
  ) -> Reels? {
    var args: [(String, JS)] = [("kind", .string(kind.rawValue)), ("seed", .int(seed()))]
    if let parts {
      args.append(("parts", parts.js))
      args.append(("lock", .array(lock.map(JS.int))))
    }
    if let theme { args.append(("theme", .string(theme))) }
    if surprise || parts == nil { args.append(("surprise", .bool(true))) }
    return (try? call("spin", args)).flatMap(Reels.init)
  }

  /// The themes, in order (`names.themes`), kept; none on an engine before 2.1.0.
  public func themes() -> [Theme] {
    if let kept = themesKept { return kept }
    let list = ((try? call("themes", []))?["themes"]?.items ?? []).compactMap { t -> Theme? in
      guard let id = t["id"]?.string, let name = t["name"]?.string else { return nil }
      var lists: [String: [String]] = [:]
      for list in ["adjectives", "woods", "teams"] {
        lists[list] = (t["lists"]?[list]?.items ?? []).compactMap(\.string)
      }
      return Theme(id: id, name: name, lists: lists)
    }
    themesKept = list
    return list
  }
  private var themesKept: [Theme]?

  /// The same name in classic words (`names.fallback`; kubb-engine docs/NAMES.md "Older
  /// clients"): a name with a themed word is one no 1.13 engine can read (the App Store's
  /// 2.0 refuses its match), so it never goes on a pitch that may play on one. A classic
  /// name comes back as it is; so does anything that is not a name of the kind, and every
  /// name on an engine before 2.1.0. The web's names.classic.
  public func classic(_ kind: NameKind, _ text: String) -> String {
    (try? call("fallback", [("kind", .string(kind.rawValue)), ("text", .string(text))]))?["text"]?.string ?? text
  }

  /// (3.0.1) A name a person typed, held to the engine's shape (`names.typed`, kubb-engine
  /// docs/NAMES.md section 13): ok with its clean text, else why. The web's names.typed.
  public func typed(_ kind: TypedKind, _ text: String) -> TypedCheck {
    guard let r = try? call("typed", [("kind", .string(kind.rawValue)), ("text", .string(text))]) else {
      return TypedCheck(ok: false, text: nil, why: "never")
    }
    return TypedCheck(ok: r["ok"]?.bool == true, text: r["text"]?.string, why: r["why"]?.string)
  }

  /// The first engine that takes typed names (3.0).
  nonisolated public static let typedFrom = (major: 3, minor: 0)
  nonisolated public static func typedEngine(_ mm: String?) -> Bool {
    guard let parts = mm?.split(separator: "."), parts.count == 2,
      let major = Int(parts[0]), let minor = Int(parts[1])
    else { return false }
    return (major, minor) >= typedFrom
  }

  /// The first engine with the themed words (and the reels).
  nonisolated public static let themesFrom = (major: 2, minor: 1)
  /// Whether engine major.minor `mm` ("2.1", "1.13") has the themed words.
  nonisolated public static func themedEngine(_ mm: String?) -> Bool {
    guard let parts = mm?.split(separator: "."), parts.count == 2,
      let major = Int(parts[0]), let minor = Int(parts[1])
    else { return false }
    return (major, minor) >= themesFrom
  }

  /// What the engine's `names.check` says of a whole snapshot, replay or pitch document
  /// (kubb-engine docs/SESSION.md "A match from outside"): `allowed` when every name and
  /// sentence it could ever show passes and its copies agree. `refusedFrom` holds the raw
  /// paths of what is refused, to match against this client's own paths (a lobby's
  /// `members[i].me.name`, `teamNames.A`), never to show: a forged path can carry
  /// submitted text. `places` are the safe paths, for a log line.
  public struct MatchCheck: Sendable {
    public let allowed: Bool
    public let refusedFrom: Set<String>
    public let places: [String]
    /// The typed names in it (a typed name's shape, not a name the game makes), which the
    /// check passes on their shape alone (engine 3.0).
    public var typed: [String] = []

    /// Every typed name in a pitch's snapshot is a name of its match header's players
    /// (`{ A: [{ id, name }], B: [...] }`), which the pitch server checked against the
    /// members' signed cards; the snapshot itself is opaque to the server, so a forged
    /// start could carry any typed name (the web's `typedFromPlayers`).
    public func typedFrom(players: JSONNode?) -> Bool {
      guard !typed.isEmpty else { return true }
      let known = Set(["A", "B"].flatMap { (players?[$0]?.items ?? []).compactMap { $0["name"]?.string } })
      return typed.allSatisfy(known.contains)
    }
  }

  private func check(_ args: [(String, JS)]) -> MatchCheck {
    guard let r = try? call("check", args) else {
      return MatchCheck(allowed: false, refusedFrom: [], places: [])
    }
    let refused = (r["refused"]?.items ?? []) + (r["mismatches"]?.items ?? [])
    return MatchCheck(
      allowed: r["allowed"]?.bool == true,
      refusedFrom: Set(refused.compactMap { $0["from"]?.string }),
      places: refused.compactMap { $0["place"]?.string },
      typed: (r["names"]?.items ?? []).filter { $0["typed"]?.bool == true }.compactMap { $0["text"]?.string })
  }

  /// `restore`'s strict door for a snapshot someone else sent (kubb-engine docs/SESSION.md
  /// "A match from outside"): `{ snap, names: "check" }`, refused by the engine before
  /// anything changes when `names.check` does not allow it. The device's own kept match
  /// uses the plain `restore`. `strict` (engine 1.5.0, an engine that `checksSharedMatches`)
  /// also refuses a top-level field the engine never writes; every 1.5 restore holds the
  /// snapshot's shape and engine first (kubb-engine docs/SESSION.md "The snapshot names its
  /// engine"). An older engine reads no `strict` and is never sent one.
  nonisolated public static func checkedRestore(_ snap: String, strict: Bool = false) -> String {
    var fields: [(String, JS)] = [("snap", .string(snap)), ("names", .string("check"))]
    if strict { fields.append(("strict", .bool(true))) }
    return JS.object(fields).ascii
  }

  /// A snapshot from outside (a pitch's), its text: the engine walks it whole.
  public func check(snap: String) -> MatchCheck { check([("snap", .string(snap))]) }
  /// A replay or kept match from outside (a sealed pitch's kept replay, a share's start
  /// and log), as raw JSON: its `start` or `setup`, and `snap`, `players`, `log` when it
  /// has them.
  public func check(replay: JSONText) -> MatchCheck { check([("replay", .raw(replay))]) }
  /// A pitch's document and members (`[{ id, me }]`): the host's `teamNames`, the match
  /// header's players and every member's name.
  public func check(document: JSONText, members: JSONText) -> MatchCheck {
    check([("document", .raw(document)), ("members", .raw(members))])
  }


  /// Two members with one name told apart in a lobby: the second shows "II", the third
  /// "III", by the order given (the web's apartNames). Never changes a name.
  nonisolated public static func apart(_ list: [(id: String, name: String)]) -> [String: String] {
    let numerals = ["", " II", " III", " IV", " V", " VI", " VII", " VIII"]
    var seen: [String: Int] = [:]
    var out: [String: String] = [:]
    for (id, name) in list {
      let k = seen[name, default: 0]
      seen[name] = k + 1
      out[id] = name + (k < numerals.count ? numerals[k] : " \(k + 1)")
    }
    return out
  }
}

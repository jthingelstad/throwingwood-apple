import Foundation
import KubbEngine
import KubbPitch

public struct MatchOption: Decodable, Identifiable, Sendable {
  public let id: String
  private let title: String
  private let options: [[String]]
  // Row and choice IDs go back to Lua unchanged. Cached rows can outlive a
  // language change, so translate only their visible labels when read.
  public var label: String { ScreenWords.shared.label(SeatWords.bot(title)) }
  public var choices: [[String]] {
    options.map { pair in
      guard pair.count == 2 else { return pair }
      return [pair[0], ScreenWords.shared.label(pair[1])]
    }
  }
  public init(id: String, label: String, choices: [[String]]) {
    self.id = id
    title = label
    options = choices
  }
  public init(from decoder: Decoder) throws {
    var row = try decoder.unkeyedContainer()
    id = try row.decode(String.self)
    // the engine's "Computer" row reads "Bot" (2.1, SeatWords.bot)
    title = try row.decode(String.self)
    options = try row.decode([[String]].self)
  }
  /// Every scene the engine lists (SceneID.catalogue, its own order and names) as a Scene
  /// row, for a picker shown before any card (the TV's START A PITCH HERE and PLAY A BOT).
  public static var catalogueScenes: MatchOption {
    MatchOption(id: "scene", label: gameText("Scene"), choices: SceneID.catalogue.map { [$0.id, $0.name] })
  }
  /// This row with the choices in `group` alone, labelled by the group's word (the scene
  /// picker's labelled rows: the engine's own `group`, SceneEntry.group), in the row's
  /// order.
  public func scenes(in group: String) -> MatchOption {
    let ids = Set(SceneID.catalogue.filter { $0.group == group }.map(\.id))
    let word = SceneWords.groups.first { $0.id == group }?.word ?? label
    return MatchOption(id: id, label: word, choices: choices.filter { ids.contains($0.first ?? "") })
  }
}

/// The options card for one scene (the engine's `pitch.optionRows({ scene })`, since
/// 0.14): the Scene row first with the engine's names, a Surface row only where the
/// scene leaves one (Black & White), no Kubbs row while no scene allows two sets, and
/// the scene's own surface and set (`defaults`) for a card that changes scene.
public struct SceneCard: Sendable {
  public let scene: String
  public let rows: [MatchOption]
  public let defaults: [String: String]

  /// The nine-scene card comes in three rows of three, in engine order.
  public static func columns(count: Int, width: CGFloat) -> Int {
    count == 9 || width < 600 ? 3 : 4
  }
}

public struct SoloOptions {
  /// Every option the engine takes (`MATCH_OPTIONS`: the Scene row first since 0.14, and
  /// every surface and set it plays), as values a match may be started with.
  public let rows: [MatchOption], defaults: [String: String]
  public let nameLimit: Int
  /// The throw levels (`LEVELS`): the computer's: Beginner, Club, Pro since engine 2.1 (Kid
  /// first from 0.15 to 1.13; Kid mode is gone from the apps since 2.1). A person has
  /// none (engine 0.13).
  public let levels: [String]
  /// A person's throw levels (engine 1.3's `THROW_LEVELS`: easy, standard, hard); empty
  /// on an engine before it, which has one meter for everyone.
  public let throwLevels: [String]
  /// The engine takes the computer's level as a match option (`computer`, since 0.9).
  public let takesComputer: Bool
  /// The engine takes a scene (`scene` in OPTION_DEFAULTS, since 0.9): the Scene row shows.
  public let takesScene: Bool
  /// Each scene's card, from the engine (`pitch.optionRows`), by scene id.
  public let cards: [String: SceneCard]
  public init(engine: Engine) throws {
    struct Constants: Decodable {
      let MATCH_OPTIONS: [MatchOption], LEVELS: [String], OPTION_DEFAULTS: [String: String],
        NAME_MAX: Int
      let THROW_LEVELS: [String]?
    }
    struct Reply<T: Decodable>: Decodable { let value: T }
    struct Card: Decodable {
      let scene: String, rows: [MatchOption], defaults: [String: String]
    }
    let c = try JSONDecoder().decode(Reply<Constants>.self, from: Data(engine.call("pitch.constants").utf8))
      .value
    levels = c.LEVELS
    takesComputer = c.MATCH_OPTIONS.contains { $0.id == "computer" }
    takesScene = SceneID.taken(by: c.OPTION_DEFAULTS)
    rows = c.MATCH_OPTIONS
    // the throw to go is on by default (the product's default; the engine's is off, so
    // its older matches and hashes stay as they were: kubb-engine docs/SESSION.md)
    // and a Beginner bot unless the player chose another (the web's 3.2.3; Jamie,
    // 2026-12-17: "Make Beginner the default in both places"); the engine's is Club
    defaults = c.OPTION_DEFAULTS.filter { d in c.MATCH_OPTIONS.contains { $0.id == d.key } }
      .merging(["scene": "day"]) { old, _ in old }
      .merging(c.MATCH_OPTIONS.contains { $0.id == "computer" } ? ["computer": "beginner"] : [:]) { _, new in new }
      .merging(c.MATCH_OPTIONS.contains { $0.id == "togo" } ? ["togo": "on"] : [:]) { _, new in new }
      // Kubb Stacking (engine 3.3.0) is off unless the player turns it on, as on the web
      .merging(c.MATCH_OPTIONS.contains { $0.id == "stacking" } ? ["stacking": "off"] : [:]) { _, new in new }
    throwLevels = c.THROW_LEVELS ?? []
    nameLimit = c.NAME_MAX
    var cards = [String: SceneCard]()
    for scene in c.MATCH_OPTIONS.first(where: { $0.id == "scene" })?.choices.map({ $0[0] }) ?? [] {
      let card = try JSONDecoder().decode(
        Reply<Card>.self,
        from: Data(engine.call("pitch.optionRows", json: JS.object([("scene", .string(scene))]).ascii).utf8)
      ).value
      cards[scene] = SceneCard(scene: card.scene, rows: card.rows, defaults: card.defaults)
    }
    self.cards = cards
  }

  /// The card for `scene`; an id the engine does not list is Park's, as it reads it.
  public func card(_ scene: String?) -> SceneCard? {
    cards[scene ?? "day"] ?? cards["day"]
  }

  /// The order of the rows on an options card (the 1.0 design, direction A, scene first):
  /// Scene (its picture tiles), Surface right under it where the scene leaves one (it is
  /// part of the scene's choice), then Throw to go (engine 1.4.0, the engine's place for it,
  /// just before Computer), Computer, Opening, Raising and Wind. A row the engine adds that
  /// is not named here goes last; there is no Kubbs row while no scene allows two sets.
  /// Throw to go (engine 1.4.0) beside Opening, both say how the match begins; under
  /// Computer, so picking Kid (which takes it away) never moves the row being touched. A
  /// shared pitch's Games row (engine 1.13.1) comes first after the Scene, as on the web.
  /// Kubb Stacking (engine 3.3.0) right after Throw to go, as on the web's card.
  public static let cardOrder = [
    "scene", "surface", "games", "computer", "opening", "togo", "stacking", "raising", "wind", "set",
  ]
  public static func ordered(_ rows: [MatchOption]) -> [MatchOption] {
    rows.sorted { (cardOrder.firstIndex(of: $0.id) ?? 99) < (cardOrder.firstIndex(of: $1.id) ?? 99) }
  }
  /// The card's rows for the chosen scene, in `cardOrder`.
  ///
  /// A Kid match has no throw to go (the engine never plays one there), so its row goes
  /// while Computer is Kid rather than offer a choice that does nothing.
  public func cardRows(_ selections: [String: String]) -> [MatchOption] {
    let kid = (selections["computer"] ?? defaults["computer"]) == "kid"
    return Self.ordered(card(selections["scene"])?.rows ?? []).filter { !(kid && $0.id == "togo") }
  }
  /// The selections a match starts with: through the scene (core/scenes' resolve), so a
  /// surface or set the scene does not allow is its own. `PitchSession.startSolo` applies
  /// it, and `keep` and `load` write and read it.
  public func starting(_ selections: [String: String]) -> [String: String] {
    var s = selections
    guard takesScene else { return s }
    guard let card = card(s["scene"]) else { return s }
    s["scene"] = card.scene
    for (key, fallback) in card.defaults {
      let allowed = card.rows.first { $0.id == key }?.choices ?? []
      if !allowed.contains(where: { $0.first == s[key] }) { s[key] = fallback }
    }
    return s
  }
  /// The selections after the player picks scene `id` on a card: the new scene's rows,
  /// and its surface and set, the ones chosen kept where it allows them, else its defaults
  /// (the web's throughScene: Black & White keeps the sand a player chose before Beach).
  public func choosing(scene id: String, _ selections: [String: String]) -> [String: String] {
    var s = selections
    s["scene"] = id
    return starting(s)
  }

  /// The card's selections kept on the device (`solo.option.<id>`): the defaults, then
  /// each kept value this engine still offers (the computer's level was kept as
  /// `solo.option.level` before it was the engine's `computer` option, 0.9), all through
  /// the scene (a surface or set kept from before may come back as the scene's).
  public func load(_ defaults: UserDefaults) -> [String: String] {
    var selections = self.defaults
    for row in rows {
      let keys = row.id == "computer" ? ["solo.option.computer", "solo.option.level"] : ["solo.option." + row.id]
      if let saved = keys.lazy.compactMap({ defaults.string(forKey: $0) }).first,
        row.choices.contains(where: { $0.first == saved })
      {
        selections[row.id] = saved
      }
    }
    return starting(selections)
  }

  /// A started match's selections kept for the next card, as it started (through the
  /// scene, so an older kept surface or set does not linger unseen).
  public func keep(_ selections: [String: String], in defaults: UserDefaults) {
    for (key, value) in starting(selections) { defaults.set(value, forKey: "solo.option." + key) }
  }
}

public struct MatchNeed: Decodable {
  public struct Setup: Decodable {
    /// The thrower: since engine 0.17 a computer player in a team has `cpu` and its
    /// `level` ("Bold Birch · computer · Pro"); `key` is its member id (a seat's id).
    public struct Player: Decodable {
      public let name: String
      public let cpu: Bool?
      public let level, key: String?
      /// A person's throw level (engine 1.3): "easy" or "hard", absent for standard: the
      /// width of the meter's bars (ThrowChoice).
      public let `throw`: String?
      /// The player's id in the match (engine 1.4's togo `throwers`, a raise's `players`).
      public let id: String?
    }
    public let n, of: Int
    public let projectile, label: String
    /// A kubb thrown again (engine 0.17.0): `n` and `of` count the rethrows.
    public let rethrow: Bool?
    public let thrower: Player?
    /// The king shot (from the baseline, even in a Kid match).
    public let kingShot: Bool?
    /// The aim the engine offered this person's baton could not keep the king out of the
    /// line to a field kubb (engine 1.13.0, kubb-engine docs/SESSION.md "The king out of
    /// the line"); absent otherwise. The aim's own `kingInLine` says the same from the
    /// start, and follows every move after it.
    public let kingInLine: Bool?
    /// What the engine raised and placed itself just before this throw (engine 0.16.0,
    /// kubb-engine docs/SESSION.md "need"): on the first throw need after it, else nil.
    let settled: Settled?
  }
  /// The engine's own raises and the punishment kubbs it placed, in the order done
  /// (`setup.settled`). Every pose is in the raiser's view frame (raiseInfo's frame and
  /// shape), or, in the wide view, the world frame (`frame: "world"`): drawn as given,
  /// never compared with the pitch or turned.
  struct Settled: Decodable {
    struct Entry: Decodable {
      /// "raise" or "punish".
      let kind: String
      let id: String
      /// The side that raised or placed it (the defender).
      let side: String?
      /// The end it stands on, as a raise action names it: 1 the +axis end, 2 the -axis.
      let which: Int?
      let lying, standing, pose: Pose?
      /// "world" in the wide view.
      let frame: String?
      /// The pitch round it in the same frame (the engine's next release; 0.16.0 gives
      /// none, and the board draws the king alone round the kubbs meanwhile).
      let others: [Other]?
      let king: Pose?
      /// The orientation it stands at in the next throw's world, in the same frame (engine
      /// 1.0.0, up to 3 degrees off plumb in its seat in the turf).
      let seat: Seat?
      /// Absolute centre height of the prepared standing piece (1.8.1; every pitch is flat
      /// from 1.11.0).
      let restZ: Double?
    }
    struct Seat: Decodable {
      let qw, qx, qy, qz: Double
    }
    let list: [Entry]?
  }
  public struct Handoff: Decodable {
    public struct Taken: Decodable { public let base, field: Int }
    public let toName: String, turn, kubbs, batons: Int, baseText: [String]
    public let fromName: String?, took: Taken?
    /// The sides the card goes to and from, and the base kubbs standing: { from's, to's }.
    public let to, from: String?, base: [Int]?
    /// The turn opens with a computer player (engine 0.17): its name and level.
    public let thrower: String?, throwerCpu: Bool?, throwerLevel: String?
  }
  /// The baton passes inside a team of two or more: who throws now, and what (from the
  /// `from`th baton to the `to`th, or the kubbs in).
  public struct Pass: Decodable, Equatable {
    public let name, team, kind: String, from, to: Int?, level: String?
  }
  /// Before a raise or a punishment kubb by hand (the engine's cards.settle): whose it is,
  /// and how many of each.
  public struct Settle: Decodable, Equatable {
    public let toName: String, side: String?, raise, punish: Int?
  }
  public struct Card: Decodable { public let handoff: Handoff?, pass: Pass?, settle: Settle? }
  public struct Winner: Decodable {
    public let winner, winnerName: String, turns: Int, hits, thrown, minutes: Int?
    /// Each player's batons (a replay's end card says them).
    public var players: [Player]? = nil
    public struct Player: Decodable, Sendable { public let name: String, hits, thrown: Int }
  }
  public struct Pose: Decodable {
    let x, y: Double, angle: Double?, standing: Bool?
    init(x: Double, y: Double, angle: Double?, standing: Bool?) {
      (self.x, self.y, self.angle, self.standing) = (x, y, angle, standing)
    }
  }
  public struct End: Decodable {
    let pose: Pose
    public let which: Int, ok: Bool?, why: String?
  }
  struct Other: Decodable { let id: String, pose: Pose }
  /// A field kubb still lying in a raise (engine 1.4.0, `lying`, in id order, the first
  /// being `kubb`): any of them may be raised next, each with its own ends and choice.
  public struct Lying: Decodable {
    public let id: String
    let pose: Pose
    let choices, ends: [End]?
    let `default`: Int?
  }
  struct Bounds: Decodable { let xMin, xMax, yMin, yMax: Double }
  struct Last: Decodable { let short: String? }
  public let resignPending: String?
  /// The practice pitch's throw need (`practice`), and whether it throws a
  /// kubb to drill (`drill`, the web's BATONS | KUBBS: hud.js's "Kubbs" in the pill).
  public let practice: Bool?, drill: Bool?
  /// A Kid match (engine 0.15): the Kid rules for both sides, the Kid meter for a person.
  public let kid: Bool?
  public let kind: String, side, team: String?, cpu: Bool?, setup: Setup?
  var variant: ModeView? = nil
  /// A finished mode game in the engine's own words.
  var lines: [String]? = nil
  public let turn, n, of: Int?, teams: [String: String]?, standing: [String: Int]?
  public let card: Card?, winner: Winner?, how, short: String?
  public internal(set) var ends: [End]?
  var choices: [End]?, others: [Other]?, pose: Pose?, kubb: String?
  let king: Pose?
  /// The engine's choice when no end is named (a one-based index into `choices`): the end
  /// an automatic raise stands the kubb on.
  var `default`: Int?
  let cursor: GroundMark?, bounds: Bounds?, keepOut: [GroundMark]?, last: Last?
  /// Engine 1.4.0: every field kubb still lying (a raise in any order), the one camera the
  /// whole raise is drawn through (kind "raise" at the raiser's end, "end" at the viewer's
  /// for the other side's), and the frame every pose is in (the viewer's with `setView`).
  public let lying: [Lying]?
  let camera: Camera?
  public let frame: String?
  /// The raising side's players (engine 1.4.0): any of them may raise.
  public let players: [Setup.Player]?
  /// The throw to go (engine 1.4.0, kind "togo"): the round, the sides still to throw,
  /// whose baton is in, each side's thrower, the sides the engine throws for, and the last
  /// round's verdict when this round is a rethrow.
  public let round: Int?, owe: [String]?, thrown: [String: Bool]?
  public let throwers: [String: Setup.Player]?, computer: [String: Bool]?
  /// The throw level of the one who throws to go.
  public var togoLevel: String? { side.flatMap { throwers?[$0]?.throw } }
  public let again: ThrowResult?
  /// Both sides throw to go on one count (engine 4.3): its length in ms, and the side whose
  /// baton this device has thrown and not had back.
  public struct Together: Decodable, Equatable, Sendable {
    public let count: Int?, held: String?
  }
  public let together: Together?

  /// A baton is aimed under this need: a throw, or a baton to go set up on this device
  /// (engine 1.4.0; while it waits for the other team's, `side` is nil and nothing aims).
  public var aims: Bool { kind == "throw" || (kind == "togo" && side != nil) }

  /// The raise need as it is for lying kubb `id` (engine 1.4.0's `lying`): its pose, ends,
  /// choices and default in the top-level fields the raise screen reads. Itself when `id`
  /// is the first or not lying.
  func picking(_ id: String?) -> MatchNeed {
    guard let id, id != kubb, let e = lying?.first(where: { $0.id == id }) else { return self }
    var n = self
    // the first kubb lies among the others now, and the picked one leaves them
    n.others = (others ?? []).filter { $0.id != id } + (kubb.flatMap { k in pose.map { Other(id: k, pose: $0) } }.map { [$0] } ?? [])
    n.kubb = e.id
    n.pose = e.pose
    n.ends = e.ends
    n.choices = e.choices
    n.default = e.default
    return n
  }
}

/// The match's game file as the engine writes it, but for a Duration that cannot be true
/// (the web's sheet.js UNKNOWN_DURATION): a stamped match ended within its first minute
/// says `[Duration "0m"]`, and a stamp from a clock gone wrong says more than
/// `MatchClock.maxMinutes`; those lines are left out of what is shown, copied and saved.
/// A match no action stamped has no Duration line at all (engine 0.18.0).
public struct ScoreSheet: Decodable {
  public let shown: [String], text, name: String, done: Bool
  enum CodingKeys: CodingKey { case shown, text, name, done }
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    shown = try c.decode([String].self, forKey: .shown).filter { !Self.unknownDuration($0) }
    text = try c.decode(String.self, forKey: .text).split(separator: "\n", omittingEmptySubsequences: false)
      .filter { !Self.unknownDuration(String($0)) }.joined(separator: "\n")
    name = try c.decode(String.self, forKey: .name)
    done = try c.decode(Bool.self, forKey: .done)
  }
  /// `[Duration "<n>m"]` with n under 1 or over `MatchClock.maxMinutes`.
  static func unknownDuration(_ line: String) -> Bool {
    guard line.hasPrefix("[Duration \""), line.hasSuffix("m\"]") else { return false }
    let n = Int(line.dropFirst(11).dropLast(3)) ?? 0
    return n < 1 || n > MatchClock.maxMinutes
  }
}

public struct PlacementCheck: Decodable {
  public let ok: Bool, label: String?
  /// Why a raise was refused (engine 1.4.0: "not raising", "not lying", "no end", "that end").
  public var why: String? = nil
}

/// The local save contains precisely the tagged session's snapshot text.
public struct MatchSave {
  public let file: URL
  public init(file: URL) { self.file = file }
  var directPlanFile: URL { file.appendingPathExtension("direct-plan") }
  public func read() throws -> String? {
    do { return try String(contentsOf: file, encoding: .utf8) } catch let e as CocoaError
      where e.code == .fileReadNoSuchFile
    { return nil }
  }
  /// Whether a kept snapshot's match is over: its winner card stays kept until HOME or the
  /// next match. Read from the text alone (`save.game.phase`, which every engine has
  /// written); anything unreadable counts as in progress.
  public static func isOver(_ snapshot: String) -> Bool {
    guard let snap = try? JSONNode.parse(snapshot), snap.kind == .object else { return false }
    if let race = snap["race"] { return race["phase"]?.string == "over" }
    let game = snap["save"]?["game"]
    return game?["phase"]?.string == "over" || game?["winner"]?.string != nil
  }
  /// Whether PLAY in the Backyard lobby would replace a match the player can still go on
  /// with: not one that is over (PLAY AGAIN on its winner card), nor a Kid match, which is
  /// never carried on.
  public func holdsUnfinished() throws -> Bool {
    guard let kept = try read() else { return false }
    return !Self.isOver(kept) && !PitchSession.isKidMatch(kept)
  }
  public func write(_ snapshot: String) throws {
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(snapshot.utf8).write(to: file, options: .atomic)
  }
  /// Home after a win: the save and its trail go; the finished match stays.
  public func clear() throws {
    clearTrail()
    try? FileManager.default.removeItem(at: directPlanFile)
    do { try FileManager.default.removeItem(at: file) } catch let e as CocoaError
      where e.code == .fileNoSuchFile
    { return }
  }
}

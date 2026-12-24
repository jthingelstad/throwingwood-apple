import Foundation

/// The Backyard (Throwing Wood 3.0 polish; the Backyard board, Jamie, 2026-12-11; the
/// web's src/game/backyard.js, rule for rule): your own pitch on this device, you and bots
/// only. It is the engine's match against the computer with its two teams drawn as seats:
/// Team A is you and 0 to 5 bots, Team B 1 to 6 bots, each bot at its own level. SIDES
/// makes the teams even; ADD A BOT may leave them one apart. No added players, no typed
/// guest names, no signal needed, and no pass-and-play (Jamie).
public struct Backyard: Equatable, Sendable, Codable {
  /// The SIDES choices.
  public static let sides = [1, 2, 3, 6]
  /// The most on a team (the engine takes 1 to 6, core/match.lua).
  public static let maxSide = 6
  public static let levels = ["beginner", "club", "pro"]

  public var sides: Int
  /// Team A's bots (you are Team A's first seat, never listed here).
  public var a: [String]
  /// Team B's bots, at least one.
  public var b: [String]

  public init(sides: Int = 1, a: [String] = [], b: [String] = ["beginner"]) {
    (self.sides, self.a, self.b) = (sides, a, b)
  }

  static func level(_ v: String?, _ fallback: String = "beginner") -> String {
    v.flatMap { levels.contains($0) ? $0 : nil } ?? fallback
  }
  /// "Beginner", "Club", "Pro".
  public static func levelWord(_ level: String) -> String {
    ["beginner": gameText("Beginner"), "club": gameText("Club"), "pro": gameText("Pro")][level] ?? gameText("Club")
  }

  /// The kept lineup, or a 1 v 1 against the kept computer level (the web's `lineupOf`).
  public static func of(computer: String?, a: [String]?, b: [String]?) -> Backyard {
    let c = level(computer)
    if let a, let b, !b.isEmpty {
      let bb = b.prefix(maxSide).map { level($0, c) }
      let aa = a.prefix(maxSide - 1).map { level($0, c) }
      return Backyard(sides: max(bb.count, aa.count + 1), a: Array(aa), b: Array(bb))
    }
    return Backyard(sides: 1, a: [], b: [c])
  }

  /// The lineup kept on the device beside the solo options (the web keeps `bots` in its
  /// prefs "solo"), else a 1 v 1 against the kept computer level.
  public static func load(computer: String?, from defaults: UserDefaults) -> Backyard {
    of(computer: computer, a: defaults.stringArray(forKey: "solo.bots.A"), b: defaults.stringArray(forKey: "solo.bots.B"))
  }
  public func keep(in defaults: UserDefaults) {
    defaults.set(a, forKey: "solo.bots.A")
    defaults.set(b, forKey: "solo.bots.B")
  }

  /// One against one bot: the match against the computer as it always was.
  public var isOneOnOne: Bool { a.isEmpty && b.count == 1 }
  /// The computer level the match is kept with (Team B's first bot).
  public var computer: String { b.first ?? "beginner" }

  /// The lineup at n a side, a seat added taking its team's last bot's level.
  public func withSides(_ n: Int) -> Backyard {
    let n = min(Self.maxSide, max(1, n))
    func grow(_ list: [String], _ len: Int, _ at: String) -> [String] {
      var out = Array(list.prefix(len))
      while out.count < len { out.append(out.last ?? at) }
      return out
    }
    let bb = grow(b, n, "club")
    return Backyard(sides: n, a: grow(a, n - 1, bb[0]), b: bb)
  }

  /// The team ADD A BOT seats on: the one with fewer players, you counted on Team A, and
  /// Team A when they are even.
  public var addSide: String { b.count < a.count + 1 ? "B" : "A" }
  public var canAdd: Bool { a.count + 1 < Self.maxSide || b.count < Self.maxSide }
  public func addBot(_ lvl: String) -> Backyard {
    guard canAdd else { return self }
    var out = self
    if addSide == "B" { out.b.append(Self.level(lvl)) } else { out.a.append(Self.level(lvl)) }
    out.sides = max(out.a.count + 1, out.b.count)
    return out
  }
  /// LEVEL on a bot's seat.
  public func setBot(side: String, at i: Int, level lvl: String) -> Backyard {
    var out = self
    if side == "A", a.indices.contains(i) { out.a[i] = Self.level(lvl, a[i]) }
    if side == "B", b.indices.contains(i) { out.b[i] = Self.level(lvl, b[i]) }
    return out
  }
  /// SIDES shows a choice only while the teams are even and on one of `sides`.
  public var evenSides: Int? { a.count + 1 == b.count && Self.sides.contains(b.count) ? b.count : nil }

  /// Engine names belong to the match and the saved game. Their spelling
  /// must remain valid for core/botnames regardless of the screen language.
  public var names: (a: [String], b: [String]) {
    botNames { (["beginner": "Beginner", "club": "Club", "pro": "Pro"][$0] ?? "Club") + " Bot" }
  }

  public var displayNames: (a: [String], b: [String]) {
    botNames { gameText("\(Self.levelWord($0)) Bot") }
  }

  /// Number duplicate bots on the same side, e.g. "Club Bot 2".
  private func botNames(_ nameFor: (String) -> String) -> (a: [String], b: [String]) {
    func named(_ list: [String]) -> [String] {
      var seen: [String: Int] = [:]
      return list.map { v in
        seen[v, default: 0] += 1
        let name = nameFor(v)
        return seen[v]! > 1 ? "\(name) \(seen[v]!)" : name
      }
    }
    return (named(a), named(b))
  }

  /// The Backyard row's line: "Beach · you vs Club Bot", "Park · 2 v 2 with bots".
  public func line(sceneName: String) -> String {
    let vs = isOneOnOne ? PickWords.youVs(displayNames.b[0]) : PickWords.sidesWithBots(a.count + 1, b.count)
    return "\(sceneName) · \(vs)"
  }

  /// The engine's `newMatch` teams (the web's `matchTeams`), as JSON: 1 v 1 is the match
  /// against the computer exactly as before (Team B "Computer", cpu "B"); bigger sides
  /// seat each bot as a computer player and leave the team names to the engine (a
  /// player's name passes as a team's only on a side of one). `you` is the player's own
  /// seat, as the app already writes it.
  public func teams(you: JS) -> (teams: JS, cpu: String?) {
    if isOneOnOne {
      return (
        .object([
          ("A", .object([("players", .array([you]))])),
          (
            "B",
            .object([
              ("name", .string("Computer")),
              ("players", .array([.object([("name", .string("Computer")), ("level", .string(b[0]))])])),
            ])
          ),
        ]), "B"
      )
    }
    let n = names
    let seat = { (v: String, name: String) -> JS in
      .object([("cpu", .bool(true)), ("level", .string(v)), ("name", .string(name))])
    }
    return (
      .object([
        ("A", .object([("players", .array([you] + zip(a, n.a).map(seat)))])),
        ("B", .object([("players", .array(zip(b, n.b).map(seat)))])),
      ]), nil
    )
  }
}

/// The Backyard lobby's words (the web's src/ui/backyard.js `BACKYARD_WORDS` and
/// `BOT_ROWS`); a button shows them in capitals.
public enum BackyardWords {
  public static var title: String { gameText("Backyard") }
  public static var back: String { gameText("Back") }
  public static var changeScene: String { gameText("Change scene") }
  public static var teamA: String { gameText("Team A") }
  public static var teamB: String { gameText("Team B") }
  public static var you: String { gameText("You") }
  public static var level: String { gameText("Level") }
  public static var addBot: String { gameText("Add a bot") }
  public static var sides: String { gameText("Sides") }
  public static func sidesChoice(_ n: Int) -> String { "\(n) v \(n)" }
  public static var thisGame: String { gameText("This game") }
  public static var options: String { gameText("Options") }
  public static var play: String { gameText("Play") }
  public static var done: String { gameText("Done") }
  public static var cancel: String { gameText("Cancel") }
  public static var yourThrow: String { gameText("Your throw") }
  public static func raise(_ v: String) -> String { gameText("raise \(v.lowercased())") }
  public static func wind(_ v: String) -> String { gameText("wind \(v.lowercased())") }
  /// "Easy swings slower. Hard has smaller targets. This game only."
  public static var throwNote: String { gameText("Easy swings slower. Hard has smaller targets. This game only.") }
  /// The match's rows This game shows, in order, with the Pickers board's words over the
  /// engine's labels.
  public static let optionKeys = ["opening", "raising", "wind", "togo", "stacking"]
  public static var optionLabel: [String: String] {
    [
      "opening": gameText("First turns"), "raising": gameText("Raise kubbs"), "wind": gameText("Wind"), "togo": gameText("Throw for first"),
      "stacking": gameText("Kubb Stacking"),
    ]
  }
  public static var optionNote: [String: String] {
    [
      "opening": gameText("The first team throws 2 batons, the next 4, then 6 each."),
      "togo": gameText("A throw at the king picks who goes first."),
      // Jamie's words for the setting (2026-12-20)
      "stacking": LobbyWords.stackingNote,
    ]
  }
  /// The three bots as the Add a bot sheet says them (the Pickers board).
  public static var bots: [(level: String, name: String, line: String)] {
    [
      ("beginner", gameText("Beginner Bot"), gameText("Tosses its kubbs and misses plenty. Good for learning.")),
      ("club", gameText("Club Bot"), gameText("Hits its share and drops its kubbs in loose groups.")),
      ("pro", gameText("Pro Bot"), gameText("Rarely misses. Drops tight groups. Bring your best.")),
    ]
  }
}

/// A pitch's link that skips the PIN (the 3.0 polish's Join board; the web's
/// src/ui/share-pitch.js): the owner's SHARE puts `#pin=NNNN` after the link, which never
/// reaches a server or a preview. An app opening such a link answers the first `pin`
/// refusal with it, once, and never shows or keeps it.
public enum SharePitch {
  /// The four digits in a link's "#pin=4821", else nil.
  public static func pin(in link: String) -> String? {
    guard let hash = link.range(of: "#") else { return nil }
    let frag = link[hash.upperBound...]
    guard frag.hasPrefix("pin="), frag.count == 8 else { return nil }
    let digits = frag.dropFirst(4)
    return digits.allSatisfy(\.isASCII) && digits.allSatisfy(\.isNumber) ? String(digits) : nil
  }
  /// The link with its PIN fragment (the owner's "Let the link skip the PIN").
  public static func link(_ link: String, pin: String?) -> String {
    guard let pin, PinWords.isPin(pin) else { return link }
    return "\(link)#pin=\(pin)"
  }
  public static func title(_ name: String?) -> String { name.map { gameText("Share \($0)") } ?? gameText("Share this pitch") }
  public static func message(_ name: String?) -> String {
    name.map { gameText("Come throw some wood on \($0).") } ?? gameText("Come throw some wood with me.")
  }
  public static var skip: String { gameText("Let the link skip the PIN") }
  public static var skipOn: String { gameText("Anyone with this link gets in. Turn it off to make them ask you for the PIN.") }
  public static var skipOff: String { gameText("They will need the PIN from you.") }
  public static func askMaker(_ maker: String?) -> String {
    maker.map { gameText("They will need the PIN from \($0).") } ?? gameText("They will need the PIN from the pitch's owner.")
  }
  public static var share: String { gameText("SHARE") }
  public static var close: String { gameText("CLOSE") }
}

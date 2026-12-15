import Foundation

// Chips (Throwing Wood 3.0; Jamie, 2026-12-13), the web's src/net/chips.js and
// src/ui/chips.js: what a signed-in player earns by playing. The api keeps and pays them
// (backend/api/API.md "Chips") whatever the site's switch says; the apps only show them, on
// your profile under the badges' shelf, while `/versions.json`'s `social.chips` is on or
// for an account the api's answer marks `preview`. Today they are only a balance; later
// they buy looks. The day of chips runs midnight to midnight in the player's time zone,
// which every signed-in call carries (`ChipsZone`).

/// The player's time zone, sent as `x-throwing-wood-tz` on every signed-in call of the
/// api (the web's src/net/api.js zoneHeaders): the api keeps it for the day chips run in.
public enum ChipsZone {
  public static let header = "x-throwing-wood-tz"

  /// The device's IANA zone ("America/Chicago"), or nil where it cannot say (the web's
  /// localZone: 1 to 64 characters).
  public static func name(_ zone: TimeZone = .current) -> String? {
    let id = zone.identifier
    return (1...64).contains(id.count) ? id : nil
  }
}

/// One payment as `account/chips` lists it: a match, a badge level or a spend (an emote
/// bought in the Shop, its amount negative; web #482). Any kind this build does not know
/// is left out.
public struct ChipsPayment: Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    /// `opponent` (`beginner`, `club`, `pro`, `person`, or nil), whether it was won, and
    /// what the amount was made of (`parts`).
    case match(opponent: String?, won: Bool, parts: Parts)
    /// The badge's id and the level (`beginner`, `club`, `pro`, `one`).
    case badge(id: String, level: String)
    /// An emote bought, by its catalog id.
    case emote(id: String)
  }

  /// `{ played, won, standing, streak, beta }`: `beta` a TestFlight build's bonus (web #476).
  public struct Parts: Equatable, Sendable {
    public var played = 0
    public var won = 0
    public var standing = 0
    public var streak = 0
    public var beta = 0
    public init(played: Int = 0, won: Int = 0, standing: Int = 0, streak: Int = 0, beta: Int = 0) {
      self.played = played
      self.won = won
      self.standing = standing
      self.streak = streak
      self.beta = beta
    }
  }

  public let at: Double
  public let amount: Int
  public let kind: Kind

  public init(at: Double, amount: Int, kind: Kind) {
    self.at = at
    self.amount = amount
    self.kind = kind
  }

  static func read(_ node: JSONNode) -> ChipsPayment? {
    guard node.kind == .object, let amount = node["amount"]?.int else { return nil }
    let at = node["at"]?.double ?? 0
    switch node["kind"]?.string {
    case "match":
      let p = node["parts"]
      let parts = Parts(
        played: p?["played"]?.int ?? 0, won: p?["won"]?.int ?? 0, standing: p?["standing"]?.int ?? 0,
        streak: p?["streak"]?.int ?? 0, beta: p?["beta"]?.int ?? 0)
      return ChipsPayment(
        at: at, amount: amount,
        kind: .match(opponent: node["opponent"]?.string, won: node["won"]?.bool == true, parts: parts))
    case "badge":
      return ChipsPayment(
        at: at, amount: amount,
        kind: .badge(id: node["badge"]?.string ?? "", level: node["level"]?.string ?? ""))
    case "emote":
      return ChipsPayment(at: at, amount: amount, kind: .emote(id: node["emote"]?.string ?? ""))
    default:
      return nil
    }
  }
}

/// `GET account/chips`: `{ balance, today: { paid, of, until }, streak, zone, recent,
/// preview }`.
public struct MyChips: Equatable, Sendable {
  public let balance: Int
  /// Matches paid in the running day.
  public let paid: Int
  /// How many a day pay (five).
  public let of: Int
  /// The wins in a row.
  public let streak: Int
  /// The newest payments, newest first.
  public let recent: [ChipsPayment]
  /// This account sees chips before the switch is on.
  public let preview: Bool
  /// When the player's day ends (ms; `today.until`), nil where the answer has none.
  public let until: Double?

  public init(
    balance: Int, paid: Int, of: Int = 5, streak: Int = 0, recent: [ChipsPayment] = [], preview: Bool = false,
    until: Double? = nil
  ) {
    self.balance = balance
    self.until = until
    self.of = of
    self.paid = min(of, max(0, paid))
    self.streak = streak
    self.recent = recent
    self.preview = preview
  }

  static func read(_ node: JSONNode) -> MyChips? {
    guard node.kind == .object else { return nil }
    let today = node["today"]
    let of = today?["of"]?.int ?? 5
    return MyChips(
      balance: node["balance"]?.int ?? 0, paid: today?["paid"]?.int ?? 0, of: max(0, of),
      streak: node["streak"]?.int ?? 0,
      recent: (node["recent"]?.items ?? []).compactMap(ChipsPayment.read),
      preview: node["preview"]?.bool == true, until: today?["until"]?.double)
  }

  /// Today's matches that still earn: the baseline kubbs still standing.
  public var left: Int { of - paid }

  /// The profile shows chips while the switch is on, or for a preview account (the web's
  /// chipsShown).
  public func shown(switchOn: Bool) -> Bool { switchOn || preview }

  /// The payments the profile lists (the web's CHIPS_RECENT).
  public static let listed = 5

  /// The payment of a match that ended at `since` (ms) among the newest payments (the
  /// web's end-chips.jsx `matchPayment`): the newest match payment, if it was paid since
  /// that match ended (5 s of clock between the device and the api). Badge payments
  /// written after it are passed over; a match that paid nothing writes no row, and an
  /// older match's payment is before the window. Nil when there is none.
  public func matchPayment(since: Double) -> ChipsPayment? {
    guard let row = recent.first(where: { if case .match = $0.kind { true } else { false } }),
      row.at >= since - 5_000
    else { return nil }
    return row
  }
}

/// The calls, through the account's door (`AccountAPI.send`).
public struct ChipsCalls: Sendable {
  public typealias Send = WatchCalls.Send
  private let send: Send
  public init(send: @escaping Send) { self.send = send }

  /// `GET account/chips`; nil signed out, or while badges (and so chips) are off on the
  /// server.
  public func mine() async throws -> MyChips? {
    do {
      guard let mine = MyChips.read(try await send("account/chips", "GET", nil)) else {
        throw PitchError("unexpected-reply")
      }
      return mine
    } catch let error as PitchError where ["signed-out", "badges-off"].contains(error.code) {
      return nil
    }
  }
}

/// The words (the web's CHIPS_TEXT in src/ui/chips.js, docs/SYSTEM.md "Words", Chips).
public enum ChipsWords {
  public static let title = "Chips"
  public static func balance(_ n: Int) -> String { "\(count(n)) \(n == 1 ? "chip" : "chips")" }
  public static func fresh(_ of: Int) -> String { "\(of) matches today earn chips." }
  public static func left(_ n: Int) -> String {
    n == 1 ? "1 more match earns chips today." : "\(n) more matches earn chips today."
  }
  public static func down(_ of: Int) -> String {
    of == 5 ? "All five down. More at midnight." : "All down. More at midnight."
  }
  public static func streak(_ n: Int) -> String { "\(n) wins in a row" }
  public static func won(_ who: String) -> String { "Won against \(who)" }
  public static func lost(_ who: String) -> String { "Played \(who)" }
  public static func badge(_ name: String, _ level: String) -> String { "\(name) badge, \(level)" }
  public static func bought(_ name: String) -> String { "Bought \(name)" }
  public static let empty = "Play a match to earn your first chips."
  public static func kubbs(_ left: Int, _ of: Int) -> String { "\(left) of \(of) kubbs standing" }

  static let opponents = ["beginner": "Beginner Bot", "club": "Club Bot", "pro": "Pro Bot", "person": "a player"]

  /// The line under today's kubbs.
  public static func today(_ chips: MyChips) -> String {
    chips.paid == 0 ? fresh(chips.of) : chips.left > 0 ? left(chips.left) : down(chips.of)
  }

  /// The run of wins beside the title, from two.
  public static func streakLine(_ chips: MyChips) -> String? { chips.streak >= 2 ? streak(chips.streak) : nil }

  /// "+36".
  public static func plus(_ amount: Int) -> String { "+\(count(amount))" }
  /// A payment's amount: "+36", or a spend's "-250" with a minus sign (the web's earned
  /// and spent).
  public static func amount(_ amount: Int) -> String { amount < 0 ? "\u{2212}\(count(-amount))" : plus(amount) }
  /// The end card's line (the web's END_TEXT.chips): "+40 chips".
  public static func paid(_ n: Int) -> String { "+\(count(n)) chips" }
  /// The end card's balance: "1,240".
  public static func number(_ n: Int) -> String { count(n) }

  /// "10 played + 10 win + 6 standing + 5 streak" (the web's chipsPartsLine).
  public static func parts(_ p: ChipsPayment.Parts) -> String {
    var bits: [String] = []
    if p.played != 0 { bits.append("\(p.played) played") }
    if p.won != 0 { bits.append("\(p.won) win") }
    if p.standing != 0 { bits.append("\(p.standing) standing") }
    if p.streak != 0 { bits.append("\(p.streak) streak") }
    // a match played on a TestFlight build (backend/api/API.md "Chips")
    if p.beta != 0 { bits.append("\(p.beta) beta bonus") }
    return bits.joined(separator: " + ")
  }

  /// A payment's name and its line: "Won against Club Bot" over "10 played + 10 win",
  /// "Matches badge, Club" or "Bought Wave". `badgeName` gives a badge's name from the
  /// badge list, `emoteName` an emote's from the catalog.
  public static func row(
    _ p: ChipsPayment, emoteName: (String) -> String? = { _ in nil }, badgeName: (String) -> String?
  ) -> (name: String, line: String) {
    switch p.kind {
    case .match(let opponent, let won, let parts):
      let who = opponent.flatMap { opponents[$0] } ?? opponents["beginner"]!
      return (won ? self.won(who) : lost(who), self.parts(parts))
    case .badge(let id, let level):
      return (badge(badgeName(id) ?? id, Badges.levelNames[level] ?? level), "")
    case .emote(let id):
      return (bought(emoteName(id) ?? "an emote"), "")
    }
  }

  /// 1,240 (the web's toLocaleString("en-US")).
  static func count(_ n: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    return f.string(from: NSNumber(value: n)) ?? String(n)
  }
}

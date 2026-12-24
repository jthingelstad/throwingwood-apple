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
    /// A gift (API.md "Gifts"): its id, and the emote it gave, if any.
    case gift(id: String, emote: String?)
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
  /// A pitch match's pitch code and match number, from its ledger key (API.md "Chips",
  /// web 3.2.23): what the end card asks for (`PitchChips`). Nil for a device match.
  public let pitch: String?, n: Int?
  /// The game mode a match was of ("baseball"), nil for Kubb's.
  public let variant: String?

  public init(
    at: Double, amount: Int, kind: Kind, pitch: String? = nil, n: Int? = nil, variant: String? = nil
  ) {
    self.variant = variant
    self.at = at
    self.amount = amount
    self.kind = kind
    self.pitch = pitch
    self.n = n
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
        kind: .match(opponent: node["opponent"]?.string, won: node["won"]?.bool == true, parts: parts),
        pitch: node["pitch"]?.string, n: node["n"]?.int, variant: node["variant"]?.string)
    case "badge":
      return ChipsPayment(
        at: at, amount: amount,
        kind: .badge(id: node["badge"]?.string ?? "", level: node["level"]?.string ?? ""))
    case "emote":
      return ChipsPayment(at: at, amount: amount, kind: .emote(id: node["emote"]?.string ?? ""))
    case "gift":
      return ChipsPayment(
        at: at, amount: amount, kind: .gift(id: node["gift"]?.string ?? "", emote: node["emote"]?.string))
    default:
      return nil
    }
  }
}

/// A game mode's own day of chips (`modes` in `account/chips?variant=any`).
public struct ModeChips: Equatable, Sendable, Identifiable {
  public let id: String
  public let paid, of: Int
  public var left: Int { of - paid }

  public init(id: String, paid: Int, of: Int) {
    self.id = id
    self.of = max(0, of)
    self.paid = min(self.of, max(0, paid))
  }

  /// A mode with no limit, or one this app does not carry, is left out.
  static func read(_ node: JSONNode) -> ModeChips? {
    guard let id = node["variant"]?.string, ModeAccess.modes.contains(id), let of = node["today"]?["of"]?.int
    else { return nil }
    return ModeChips(id: id, paid: node["today"]?["paid"]?.int ?? 0, of: of)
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
  /// The game modes' own days, and the newest payments of Kubb and the modes together
  /// (`recent` is Kubb's alone); empty and nil from an answer that has none.
  public let modes: [ModeChips]
  public let payments: [ChipsPayment]?

  public init(
    balance: Int, paid: Int, of: Int = 5, streak: Int = 0, recent: [ChipsPayment] = [], preview: Bool = false,
    until: Double? = nil, modes: [ModeChips] = [], payments: [ChipsPayment]? = nil
  ) {
    self.balance = balance
    self.modes = modes
    self.payments = payments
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
      preview: node["preview"]?.bool == true, until: today?["until"]?.double,
      modes: (node["modes"]?.items ?? []).compactMap(ModeChips.read),
      payments: node["payments"]?.items.compactMap(ChipsPayment.read))
  }

  /// The same day with another balance (a purchase's answer).
  public func with(balance: Int) -> MyChips {
    MyChips(
      balance: balance, paid: paid, of: of, streak: streak, recent: recent, preview: preview, until: until,
      modes: modes, payments: payments)
  }

  /// The newest payments of every game this account plays.
  public var newest: [ChipsPayment] { payments ?? recent }
  /// Today's games of Kubb and every mode together: still earning, already paid, in all.
  public var allLeft: Int { modes.reduce(left) { $0 + $1.left } }
  public var allPaid: Int { modes.reduce(paid) { $0 + $1.paid } }
  public var allOf: Int { modes.reduce(of) { $0 + $1.of } }

  /// Today's matches that still earn: the baseline kubbs still standing.
  public var left: Int { of - paid }

  /// The profile shows chips while the switch is on, or for a preview account (the web's
  /// chipsShown).
  public func shown(switchOn: Bool) -> Bool { switchOn || preview }

  /// The payments the profile lists (the web's CHIPS_RECENT).
  public static let listed = 5
}

/// What a match on a shared pitch paid, for its end card's chips row (the web's
/// src/net/pitch-chips.js, web 3.2.23; playtest 2026-12-19: "After a multiplayer game on an
/// online pitch the game doesn't display the chips and badges earned"). A device match's
/// payment comes back with `POST game`; a pitch's match is paid by the api when it
/// verifies the result the pitch server pushed, seconds to half a minute after the end, and
/// nothing tells the app. So the end card asks `account/chips` a few times for the match
/// payment that names this pitch and match (`pitch` and `n`), never one guessed by time.
public enum PitchChips {
  /// Seconds between the asks (the web's `pitchChipsTune.waits`, 75 s in all): long enough
  /// for a long match's verification (32 s for a 229-action match), few enough to stay far
  /// inside the api's day caps.
  public static let waits: [Double] = [2, 3, 5, 8, 10, 12, 15, 20]

  /// Match `n` of pitch `pitch`'s payment and the balance in `chips`; nil when it has none
  /// (the web's `paymentFor`).
  public static func payment(in chips: MyChips, pitch: String, n: Int) -> (amount: Int, balance: Int)? {
    guard chips.balance >= 0,
      let hit = chips.recent.first(where: {
        if case .match = $0.kind { return $0.pitch == pitch && $0.n == n && $0.amount > 0 }
        return false
      })
    else { return nil }
    return (hit.amount, chips.balance)
  }

  /// Use the immutable room key when supplied. Earlier servers use the
  /// original list of payments. A zero receipt is final, even on the first try.
  @MainActor public static func receipt(
    calls: ChipsCalls, owner: String, pitch: String, made: Int?, n: Int,
    waits: [Double] = waits, still: @MainActor () -> Bool
  ) async -> MatchReceipt? {
    guard let made else {
      guard let p = await paid(pitch: pitch, n: n, waits: waits, still: still, mine: { try await calls.mine() })
      else { return nil }
      return MatchReceipt(amount: p.amount, balance: p.balance, preview: p.chips.preview)
    }
    for wait in waits {
      do {
        try await Task.sleep(for: .seconds(wait))
        guard !Task.isCancelled, still() else { return nil }
        let answer = try await calls.match(owner: owner, pitch: pitch, made: made, n: n)
        guard !Task.isCancelled, still() else { return nil }
        switch answer["status"]?.string {
        case "pending", "unavailable": continue
        case "paid":
          guard let amount = answer["amount"]?.int, amount > 0,
            let balance = answer["balance"]?.int, balance >= 0 else { return nil }
          return MatchReceipt(amount: amount, balance: balance, preview: answer["preview"]?.bool == true)
        default: return nil
        }
      } catch is CancellationError { return nil }
      catch let error as PitchError where ["signed-out", "account-changed", "badges-off"].contains(error.code) {
        return nil
      } catch { continue }
    }
    return nil
  }

  /// Asks `mine` after each wait until it names the match's payment (the web's
  /// `pitchPayment`): nil signed out, nothing paid (the sixth match of the day), or not
  /// paid within the asks, or once `still` says the end card is no longer this match's.
  /// A refused call is asked again at the next wait.
  public static func paid(
    pitch: String, n: Int, waits: [Double] = waits,
    sleep: @Sendable (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) },
    still: @MainActor () -> Bool = { true },
    mine: @MainActor () async throws -> MyChips?
  ) async -> (amount: Int, balance: Int, chips: MyChips)? {
    for wait in waits {
      await sleep(wait)
      guard !Task.isCancelled, await still() else { return nil }
      let chips: MyChips?
      do { chips = try await mine() } catch { continue }
      // signed out (or badges off): nothing is paid
      guard let chips, !Task.isCancelled, await still() else { return nil }
      if let p = payment(in: chips, pitch: pitch, n: n) { return (p.amount, p.balance, chips) }
    }
    return nil
  }
}

/// The calls, through the account's door (`AccountAPI.send`).
public struct ChipsCalls: Sendable {
  public typealias Send = WatchCalls.Send
  /// The call for Kubb and every mode, with its query (`AccountAPI.request`).
  public static let every = "account/chips?variant=any"
  private let send: Send
  public init(send: @escaping Send) { self.send = send }

  func match(owner: String, pitch: String, made: Int, n: Int) async throws -> JSONNode {
    try await send("account/chips/match", "POST", .object([
      ("forAccount", .string(owner)), ("pitch", .string(pitch)), ("made", .int(made)), ("n", .int(n)),
    ]))
  }

  /// `GET account/chips`; nil signed out, or while badges (and so chips) are off on the
  /// server.
  /// `every`: the game modes' days and payments with them (the Locker); an api from before
  /// them (`bad-variant`) is asked for Kubb's.
  public func mine(every: Bool = false) async throws -> MyChips? {
    do {
      let answer: JSONNode
      do {
        answer = try await send(every ? Self.every : "account/chips", "GET", nil)
      } catch let error as PitchError where every && error.code == "bad-variant" {
        answer = try await send("account/chips", "GET", nil)
      }
      guard let mine = MyChips.read(answer) else {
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
  public static var title: String { gameText("Chips") }
  public static func balance(_ n: Int) -> String {
    n == 1 ? gameText("1 chip") : gameText("\(count(n)) chips")
  }
  public static func fresh(_ of: Int) -> String { gameText("\(of) matches today earn chips.") }
  public static func left(_ n: Int) -> String {
    n == 1 ? gameText("1 more match earns chips today.") : gameText("\(n) more matches earn chips today.")
  }
  public static func down(_ of: Int) -> String {
    of == 5 ? gameText("All five down. More at midnight.") : gameText("All down. More at midnight.")
  }
  public static func streak(_ n: Int) -> String { gameText("\(n) wins in a row") }
  public static func won(_ who: String) -> String { gameText("Won against \(who)") }
  public static func lost(_ who: String) -> String { gameText("Played \(who)") }
  public static func badge(_ name: String, _ level: String) -> String { gameText("\(name) badge, \(level)") }
  public static func bought(_ name: String) -> String { gameText("Bought \(name)") }
  /// A gift's row (the web's CHIPS_TEXT gift and giftEmote).
  public static var gift: String { gameText("A gift") }
  public static func giftEmote(_ name: String) -> String { gameText("With \(name)") }
  public static var empty: String { gameText("Play a match to earn your first chips.") }
  public static func kubbs(_ left: Int, _ of: Int) -> String { gameText("\(left) of \(of) kubbs standing") }

  static var opponents: [String: String] { ["beginner": gameText("Beginner Bot"), "club": gameText("Club Bot"), "pro": gameText("Pro Bot"), "person": gameText("a player")] }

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
  /// A row's amount, nil for a gift that carried only an emote: nothing to add up, so
  /// nothing shown or spoken.
  public static func amount(_ payment: ChipsPayment) -> String? {
    if case .gift = payment.kind, payment.amount == 0 { return nil }
    return amount(payment.amount)
  }
  /// The end card's line (the web's END_TEXT.chips): "+40 chips".
  public static func paid(_ n: Int) -> String { gameText("+\(count(n)) chips") }
  /// The end card's balance: "1,240".
  public static func number(_ n: Int) -> String { count(n) }

  /// "10 played + 10 win + 6 standing + 5 streak" (the web's chipsPartsLine).
  public static func parts(_ p: ChipsPayment.Parts) -> String {
    var bits: [String] = []
    if p.played != 0 { bits.append(gameText("\(p.played) played")) }
    if p.won != 0 { bits.append(gameText("\(p.won) win")) }
    if p.standing != 0 { bits.append(gameText("\(p.standing) standing")) }
    if p.streak != 0 { bits.append(gameText("\(p.streak) streak")) }
    // a match played on a TestFlight build (backend/api/API.md "Chips")
    if p.beta != 0 { bits.append(gameText("\(p.beta) beta bonus")) }
    return bits.joined(separator: " + ")
  }

  /// A mode by name in the Locker (names, never translated); nil for one this app lacks.
  public static func modeName(_ id: String) -> String? {
    ["baseball": "Baseball Kubb", "speed": "Speed Kubb", "power": "Power Kubb"][id]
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
      // a game mode's says which
      let line = [p.variant.flatMap(modeName), self.parts(parts)].compactMap { $0 }.filter { !$0.isEmpty }
      return (won ? self.won(who) : lost(who), line.joined(separator: " · "))
    case .badge(let id, let level):
      return (badge(badgeName(id).map(ScreenWords.shared.label) ?? id, Badges.levelNames[level] ?? level), "")
    case .emote(let id):
      return (bought(emoteName(id).map(ScreenWords.shared.label) ?? gameText("an emote")), "")
    case .gift(_, let emote):
      return (gift, emote.map { giftEmote(emoteName($0).map(ScreenWords.shared.label) ?? gameText("an emote")) } ?? "")
    }
  }

  /// 1,240 (the web's toLocaleString("en-US")).
  static func count(_ n: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = ScreenWords.shared.locale(english: "en_US")
    return f.string(from: NSNumber(value: n)) ?? String(n)
  }
}

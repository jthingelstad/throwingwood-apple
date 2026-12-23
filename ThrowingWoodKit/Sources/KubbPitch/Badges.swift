import CryptoKit
import Foundation
import KubbEngine

// Badges on the iPhone and iPad (Throwing Wood 2.1; the plan's "Badges", Jamie, 2026-12-08),
// the web's src/net/badges.js and src/game/badge-flow.js: the rules are the engine's
// (`badges.*`, kubb-engine docs/BADGES.md), the api keeps the counts (backend/api/API.md
// "Badges"). Shown only while versions.json's `social` names both `accounts` and `badges`,
// only for a match on an engine with badges (2.1 and later), never for a Kid match, a
// replay or a watcher.
//
// What is new at a match's end is worked out here, at once, with no wait for the server:
// the match's own facts on its own engine (`badges.facts`), the badges they add to Throws
// and Matches on top of the counts the player is known to have, and `badges.diff` between.
// The badges counted across matches (Together, Rhythm and range) are the api's alone and
// show from the next list load.

/// One badge as the api or a card gives it: its count and level (0 none, 1 Beginner, 2
/// Club, 3 Pro).
public struct BadgeCount: Sendable, Equatable {
  public var count: Int
  public var level: Int
  public init(_ count: Int, _ level: Int) {
    self.count = count
    self.level = level
  }
}

/// `GET account/badges`: every badge's count and level, the levels earned summed, and the
/// king's adornment step (0 to 3).
public struct MyBadges: Sendable, Equatable {
  public let known: [String: BadgeCount]
  public let levels: Int
  public let adornment: Int
  /// When each level came, the api's seconds by level name (`earned`), for the Badges
  /// board's "Reached 21 Nov" and its newest coins.
  public let earned: [String: [String: Double]]
  public init(known: [String: BadgeCount], levels: Int, adornment: Int, earned: [String: [String: Double]] = [:]) {
    self.known = known
    self.levels = levels
    self.adornment = adornment
    self.earned = earned
  }

  static func read(_ node: JSONNode) -> MyBadges {
    var earned: [String: [String: Double]] = [:]
    for b in node["badges"]?.items ?? [] {
      guard let id = b["id"]?.string, let e = b["earned"], e.kind == .object else { continue }
      var days: [String: Double] = [:]
      for (level, t) in e.members { if let n = t.double, n.isFinite { days[level] = n } }
      if !days.isEmpty { earned[id] = days }
    }
    return MyBadges(
      known: Badges.known(node), levels: max(0, node["levels"]?.int ?? 0),
      adornment: min(3, max(0, node["adornment"]?.int ?? 0)), earned: earned)
  }
}

/// `POST account/claim`'s answer: kept (and counted, unless the match waits to be
/// verified), with the account's badges when it was counted at once.
public struct ClaimAnswer: Sendable, Equatable {
  public let pending: Bool
  public let badges: MyBadges?
}

public enum Badges {
  public static let levels = ["beginner", "club", "pro"]
  /// Every level a badge can have, in order (3.0): a badge has Beginner, Club and Pro, or
  /// `one`, had or not.
  public static let order = ["beginner", "club", "pro", "one"]
  public static var levelNames: [String: String] { ["beginner": gameText("Beginner"), "club": gameText("Club"), "pro": gameText("Pro"), "one": gameText("Got it")] }

  /// A badge's id: letters only, 1 to 24 (the pitch server's card rule).
  public static func isId(_ id: String) -> Bool {
    (1...24).contains(id.count) && id.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("A"..."Z").contains($0) }
  }

  /// A served icon's template: `/art/badges/<id>-{level}-{size}.png`.
  static func isIcon(_ path: String) -> Bool {
    let head = "/art/badges/", tail = "-{level}-{size}.png"
    guard path.hasPrefix(head), path.hasSuffix(tail), path.count > head.count + tail.count else { return false }
    return isId(String(path.dropFirst(head.count).dropLast(tail.count)))
  }

  /// A level's rank from the api's name: `one` is 1 (a one-level badge's), Beginner 1,
  /// Club 2, Pro 3; anything else 0.
  public static func rank(_ level: String?) -> Int {
    guard let level else { return 0 }
    if level == "one" { return 1 }
    return levels.firstIndex(of: level).map { $0 + 1 } ?? 0
  }
  /// The families a match's own facts add up (the engine's `badges.DEVICE_FAMILIES`).
  static let localFamilies: Set<String> = ["throws", "matches"]
  /// Badges whose count is not a sum, so one match's count cannot be added to the known one:
  /// Win streak (engine 2.1.2) is the best run of wins, which only the api's whole history
  /// knows (Codex on #211). The moment leaves them out; they show from the next list load.
  static let notAdditive: Set<String> = ["winStreak"]

  /// Whether an engine version ("2.1.0" or "2.1") has badges: 2.1 and later.
  public static func engineHas(_ version: String?) -> Bool {
    guard let version else { return false }
    let parts = version.split(separator: ".").prefix(2).compactMap { Int($0) }
    guard parts.count == 2 else { return false }
    return parts[0] > 2 || (parts[0] == 2 && parts[1] >= 1)
  }

  /// The day a match was played, as the engine and the api date facts: "YYYY-MM-DD", UTC.
  public static func today(_ now: Date = Date()) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let c = calendar.dateComponents([.year, .month, .day], from: now)
    return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
  }

  /// The proof of a seat (backend/api/API.md "Claiming a match"): sha256 hex of
  /// "throwing-wood seat <code> <n> <member key>". The member key never leaves the device.
  public static func seatProof(code: String, n: Int, key: String) -> String {
    SHA256.hash(data: Data("throwing-wood seat \(code) \(n) \(key)".utf8))
      .map { String(format: "%02x", $0) }.joined()
  }

  /// `{ id: count and level }` from the api's list (`{ badges: [{ id, count, level }] }`)
  /// or a card's `badges` (`{ id: [count, level 0...3] }`).
  public static func known(_ node: JSONNode?) -> [String: BadgeCount] {
    guard let node, node.kind == .object else { return [:] }
    var out: [String: BadgeCount] = [:]
    if let list = node["badges"], list.kind == .array {
      for b in list.items {
        guard let id = b["id"]?.string else { continue }
        let level = rank(b["level"]?.string)
        out[id] = BadgeCount(max(0, b["count"]?.int ?? 0), level)
      }
      return out
    }
    for (id, v) in node.members where v.kind == .array && v.items.count == 2 {
      out[id] = BadgeCount(v.items[0].int ?? 0, v.items[1].int ?? 0)
    }
    return out
  }

  static func levelMap(_ known: [String: BadgeCount]) -> JS {
    .object(
      known.sorted { $0.key < $1.key }.compactMap { id, c in
        (1...3).contains(c.level) ? (id, .string(levels[c.level - 1])) : nil
      })
  }

  /// The level a count reaches on a badge whose levels take `need` (beginner, club, pro).
  static func reached(_ need: [Int?], _ n: Int) -> Int {
    var level = 0
    for (i, take) in need.enumerated() where take.map({ n >= $0 }) == true { level = i + 1 }
    return level
  }

  /// "Triple, Club"
  public static func changeWords(_ c: BadgeChange) -> String {
    "\(ScreenWords.shared.label(c.name)), \(levelNames[c.to] ?? c.to)"
  }
}

/// The signed-in calls of badges, through the account's one door (`AccountAPI.send`).
public struct BadgeCalls: Sendable {
  public typealias Send = WatchCalls.Send
  private let send: Send
  public init(send: @escaping Send) { self.send = send }

  /// `GET account/badges`; nil signed out (and while badges are off on the server).
  public func mine() async throws -> MyBadges? {
    do {
      return MyBadges.read(try await send("account/badges", "GET", nil))
    } catch let error as PitchError where ["signed-out", "badges-off"].contains(error.code) {
      return nil
    }
  }

  /// Who the badge moment's person on this device is (the web's momentSelf, #407): the
  /// account state first, then the api's answer. Signed out on this device: a guest with
  /// nothing known. Signed in: `account/badges` is asked, and once more if it fails; the
  /// api saying signed out (another device signed in) is a guest. Badges off on the server,
  /// or a call that fails twice, is nil, and no moment is shown: a signed-in player is
  /// never told "Sign in to keep these" because the badges call was slow or failed.
  public func momentSelf(signedIn: Bool, tries: Int = 2) async -> (guest: Bool, mine: MyBadges?)? {
    guard signedIn else { return (true, nil) }
    for _ in 0..<max(1, tries) {
      do {
        return (false, MyBadges.read(try await send("account/badges", "GET", nil)))
      } catch let error as PitchError where error.code == "signed-out" {
        return (true, nil)
      } catch let error as PitchError where error.code == "badges-off" {
        return nil
      } catch {
        // asked again, then no moment
      }
    }
    return nil
  }

  /// `mine()` for the profile's BADGES row: a failure (the network, a bad answer) is asked
  /// again `tries` times in all, `pause(try)` between, so one bad moment never hides the
  /// row; the last failure is thrown. Signed out or badges off is an answer (nil).
  public func mine(
    tries: Int,
    pause: @Sendable (Int) async -> Void = { try? await Task.sleep(for: .seconds(2 * ($0 + 1))) }
  ) async throws -> MyBadges? {
    var tried = 0
    while true {
      do {
        return try await mine()
      } catch {
        tried += 1
        if tried >= max(1, tries) || Task.isCancelled { throw error }
        await pause(tried - 1)
      }
    }
  }

  /// `POST account/claim { pitch, n, proof }`: this seat of match `n` kept for the
  /// account. `not-yet` (the match not kept whole yet) is asked again a few times, at
  /// `pause(try)` between; `claimed` (the seat is the account's already) is an answer.
  public func claim(
    pitch: String, n: Int, key: String, forAccount: String? = nil,
    pause: @Sendable (Int) async -> Void = { try? await Task.sleep(for: .milliseconds(1500 * ($0 + 1))) }
  ) async throws -> ClaimAnswer {
    var fields: [(String, JS)] = [
      ("pitch", .string(pitch)), ("n", .int(n)),
      ("proof", .string(Badges.seatProof(code: pitch, n: n, key: key))),
    ]
    if let forAccount { fields.append(("forAccount", .string(forAccount))) }
    let body = JS.object(fields)
    var tries = 0
    while true {
      do {
        let reply = try await send("account/claim", "POST", body)
        let pending = reply["pending"]?.bool == true
        return ClaimAnswer(pending: pending, badges: pending ? nil : MyBadges.read(reply))
      } catch let error as PitchError where error.code == "not-yet" && tries < 4 {
        await pause(tries)
        tries += 1
      } catch let error as PitchError where error.code == "claimed" && forAccount == nil {
        return ClaimAnswer(pending: false, badges: nil)
      }
    }
  }
}

/// One level gained on one badge (`badges.diff`'s `changes`).
public struct BadgeChange: Sendable, Equatable, Identifiable {
  public let id: String
  public let family: String
  public let name: String
  public let from: String?
  public let to: String
  public init(id: String, family: String, name: String, from: String?, to: String) {
    self.id = id
    self.family = family
    self.name = name
    self.from = from
    self.to = to
  }
}

/// A person on the match, as the badge moment needs them: their seat (nil: the one person
/// on a device), the name and king their card shows, and what they are known to have.
public struct MomentSeat: Sendable, Equatable {
  public var side: String?
  public var seat: Int?
  public var name: String
  public var king: String?
  public var me: Bool
  public var guest: Bool
  public var known: [String: BadgeCount]
  public init(
    side: String? = nil, seat: Int? = nil, name: String, king: String? = nil,
    me: Bool, guest: Bool, known: [String: BadgeCount] = [:]
  ) {
    self.side = side
    self.seat = seat
    self.name = name
    self.king = king
    self.me = me
    self.guest = guest
    self.known = known
  }
}

/// One card of the badge moment: who, and what this match made new for them.
public struct MomentCard: Sendable, Equatable, Identifiable {
  public let side: String?
  public let seat: Int?
  public let name: String
  public let king: String?
  public let me: Bool
  public var guest: Bool
  public let changes: [BadgeChange]
  /// What the player has with this match counted (the known counts plus this match's own),
  /// for the moment's way to the next level and ALSO CLOSER.
  public let after: [String: BadgeCount]
  public var id: String { "\(side ?? "-")\(seat ?? 0)" }
  /// Whether the card has something new to show (a player with nothing new sits out).
  /// No adornment is shown (Jamie, 2026-12-09: "Approved: drop the king adornment (crown,
  /// cape, gold crown) from avatars in 2.1.2"; the web's #349).
  public var hasNews: Bool { !changes.isEmpty }

  public init(
    side: String?, seat: Int?, name: String, king: String?, me: Bool, guest: Bool, changes: [BadgeChange],
    after: [String: BadgeCount] = [:]
  ) {
    self.side = side
    self.seat = seat
    self.name = name
    self.king = king
    self.me = me
    self.guest = guest
    self.changes = changes
    self.after = after
  }
}

/// The match the moment is worked out from: its start (or, for a pitch match started
/// before the pitch kept it, its setup), the hash before the first action, and the log.
public struct MomentInputs: Sendable {
  public var start: String?
  public var setup: JSONText?
  public var h0: String?
  public var log: [(a: JSONText, h: String?)]
  /// A pitch's best-of series with this match in it (`Badges.momentSeries`), for Best of
  /// five; nil without one.
  public var series: JSONText?
  public init(
    start: String?, setup: JSONText? = nil, h0: String? = nil, log: [(a: JSONText, h: String?)],
    series: JSONText? = nil
  ) {
    self.start = start
    self.setup = setup
    self.h0 = h0
    self.log = log
    self.series = series
  }

  var args: [(String, JS)] {
    var out: [(String, JS)] = []
    if let start { out.append(("start", .string(start))) } else { out.append(("setup", .raw(setup ?? JSONText("{}")))) }
    if let h0 { out.append(("h0", .string(h0))) }
    out.append(
      ("log", .array(log.map { e in .object([("a", .raw(e.a))] + (e.h.map { [("h", JS.string($0))] } ?? [])) })))
    if let series { out.append(("series", .raw(series))) }
    return out
  }
}

extension Badges {
  /// The series `badges.facts` takes for a pitch's match (the web's `momentSeries`,
  /// src/net/badges.js): `{ of, games: [{ n, win }] }`, the document's series games before
  /// this one in order, this match's own entry put last (`n`, its winning side), the last
  /// seven kept. Nil when the document has no series, or no `of` or `games`.
  public static func momentSeries(_ series: JSONNode?, n: Int, win: String?) -> JSONText? {
    guard let series, series.kind == .object, let of = series["of"]?.int,
      let games = series["games"], games.kind == .array
    else { return nil }
    var list: [JS] = games.items.compactMap { g in
      guard let gn = g["n"]?.int, gn != n, let w = g["win"]?.string else { return nil }
      return .object([("n", .int(gn)), ("win", .string(w))])
    }
    if let win { list.append(.object([("n", .int(n)), ("win", .string(win))])) }
    return JS.object([("of", .int(of)), ("games", .array(Array(list.suffix(7))))]).json
  }

  /// The badge moment's cards (the web's `badgeMoment`): the match's facts on `engine`
  /// (a fresh engine of the match's own release: this plays the whole match again, which
  /// takes a moment, so call it off the main thread), each person seat's badges before
  /// (`players[i].known`, empty for a guest) and after this match, and what changed. Bots
  /// and Kid seats sit out; yours first, then the rest in their seats' order. Empty when
  /// the engine cannot work it out. (`botsAsPeople`: tests only, a match of bots counted as
  /// if people had played it.)
  public static func moment(
    engine: Engine, inputs: MomentInputs, where place: String, date: String, players: [MomentSeat],
    botsAsPeople: Bool = false
  ) throws -> [MomentCard] {
    func call(_ method: String, _ args: JS) throws -> JSONNode {
      try JSONNode.parse(try engine.call(method, json: args.ascii))
    }
    let facts = try call(
      "badges.facts", .object(inputs.args + [("where", .string(place)), ("date", .string(date))]))
    guard facts["ok"]?.bool == true else { return [] }
    let list = try call("badges.list", .object([]))
    var defs: [String: (family: String, levels: [Int?])] = [:]
    for d in list["badges"]?.items ?? [] {
      guard let id = d["id"]?.string, let family = d["family"]?.string else { continue }
      defs[id] = (family, levels.map { d["levels"]?[$0]?.int })
    }
    var out: [MomentCard] = []
    for rec in facts["seats"]?.items ?? [] {
      if (rec["bot"]?.bool == true && !botsAsPeople) || rec["kid"]?.bool == true { continue }
      let side = rec["side"]?.string
      let seat = rec["seat"]?.int
      // a player with no seat named stands for the one person on a device
      let p =
        players.first { $0.side != nil && $0.side == side && $0.seat == seat }
        ?? players.first { $0.side == nil }
        ?? MomentSeat(name: rec["name"]?.string ?? "", me: false, guest: true)
      let record: JS =
        botsAsPeople
        ? .object(rec.members.map { ($0.key, $0.key == "bot" ? JS.bool(false) : .raw($0.value.raw)) })
        : .raw(rec.raw)
      let own = try call("badges.count", .object([("matches", .array([record]))]))
      var after = p.known
      for b in own["badges"]?.items ?? [] {
        guard let id = b["id"]?.string, let def = defs[id], localFamilies.contains(def.family),
          !notAdditive.contains(id), let n = b["count"]?.int, n > 0
        else { continue }
        let had = p.known[id] ?? BadgeCount(0, 0)
        after[id] = BadgeCount(had.count + n, max(had.level, reached(def.levels, had.count + n)))
      }
      let diff = try call("badges.diff", .object([("before", levelMap(p.known)), ("after", levelMap(after))]))
      let changes: [BadgeChange] = (diff["changes"]?.items ?? []).compactMap { c in
        guard let id = c["id"]?.string, let to = c["to"]?.string else { return nil }
        return BadgeChange(
          id: id, family: c["family"]?.string ?? "", name: c["name"]?.string ?? id, from: c["from"]?.string, to: to)
      }
      out.append(
        MomentCard(
          side: side ?? p.side, seat: seat ?? p.seat, name: p.name, king: p.king, me: p.me,
          guest: p.guest, changes: changes, after: after))
    }
    // yours first, then the rest in their seats' order (a stable sort)
    return out.enumerated().sorted { a, b in
      a.element.me != b.element.me ? a.element.me : a.offset < b.offset
    }.map(\.element)
  }
}

/// The badge moment's words, the web's (src/ui/badge-moment.js `MOMENT_TEXT`).
public enum MomentWords {
  /// A guest's card; your own and another's say NEW LEVEL or NEW LEVELS.
  public static var kicker: String { gameText("BADGES") }
  public static var newLevel: String { gameText("NEW LEVEL") }
  public static var newLevels: String { gameText("NEW LEVELS") }
  public static var closer: String { gameText("ALSO CLOSER") }
  public static var all: String { gameText("ALL BADGES") }
  public static var wouldHave: String { gameText("This match would have given you") }
  public static var theyWouldHave: String { gameText("A guest: this match would have given") }
  public static var allThree: String { gameText("All three levels.") }
  public static var signIn: String { gameText("SIGN IN TO KEEP THESE") }
  public static var skip: String { gameText("SKIP") }
  public static var next: String { gameText("NEXT") }
  public static var kept: String { gameText("Kept. These are yours.") }
  public static var keptLater: String { gameText("Kept. Your badges are counted in a moment.") }
  /// The card's kicker: BADGES for a guest, else NEW LEVEL or NEW LEVELS.
  public static func kicker(_ card: MomentCard) -> String {
    card.guest ? kicker : card.changes.count > 1 ? newLevels : newLevel
  }
  /// The lead's line: on your own card "Your 20th double. The bar starts again toward
  /// Pro." (no count for a run, "All three levels." at Pro), else the badge's words.
  public static func said(_ card: MomentCard, lead: BoardBadge) -> String {
    guard card.me, !card.guest else { return lead.detail ?? "" }
    let way = BadgeBoard.progress(lead)
    let unit = BadgeWords.units[lead.id]?.0
    return [
      unit.flatMap { $0 == "in a row" ? nil : BadgeWords.nth(lead.count, ScreenWords.shared.label($0)) },
      way.next.map(BadgeWords.again) ?? allThree,
    ].compactMap { $0 }.joined(separator: " ")
  }
}

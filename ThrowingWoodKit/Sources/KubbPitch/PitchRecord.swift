import Foundation

/// The pitch record (Throwing Wood 3.0; the web's backend/api/API.md "The pitch record",
/// src/net/finding.js and src/net/pitch.js): a pitch is made before anyone joins it, by
/// the api (`POST pitches`), which answers its code. Its name, scene, who can find it and
/// its PIN are fixed when it is made (Jamie, 2026-12-10: "The pitch is the scene, its
/// mode, a possible PIN code. Those are not changeable."); the game's options stay the
/// host's. A signed-in maker makes a lasting pitch; a guest a Quick Pitch: Invite only,
/// no place, no PIN, never listed, ending a day after everyone leaves.
public struct PitchRecord: Equatable, Sendable, Identifiable {
  public let code: String
  public let name: String?
  public let scene: String?
  /// Who can find it, or nil for a place from before 3.0 that is not listed.
  public let mode: PitchVisibility?
  /// What the pitch server writes into the game document (nil: leave it).
  public let open: Bool?
  public let quick, listed, pin, mine: Bool
  /// The four digits, for the owner's session only.
  public let pinCode: String?
  /// Where it is, for the owner's session only.
  public let point: PitchPoint?
  /// Epoch ms: made, the last game's end, faded (nil while it has not).
  public let made, last, faded: Int?
  /// The games played there, and the signed-in players who play there.
  public let games, regulars: Int
  /// `account/pitches` only: the account plays on it, follows it, and its own games there.
  public let played, followed: Bool
  public let plays: Int
  /// `GET pitch/<code>` only: the regulars its card names, most games first.
  public let players: [Player]
  /// Its tag (3.0, "#K7QM3RXT"), a Quick Pitch's too (web #408); nil only for a pitch
  /// the api's backfill has not reached.
  public var tag: String? = nil
  /// `GET pitch/<code>` only (the 3.0 polish): who made it, from their card; nil for a
  /// Quick Pitch, a place nobody claimed or a deleted maker.
  public var maker: Maker? = nil
  /// `GET pitch/<code>` only: the session's own games there (nil signed out).
  public var yourGames: Int? = nil
  /// `GET pitch/<code>` only: how many are on it now (players and watchers), nil with no
  /// live read.
  public var on: Int? = nil
  /// `account/pitches` only: when it will fade (epoch ms); nil once it has, and for a
  /// Quick Pitch.
  public var fadesAt: Int? = nil
  /// (3.0) The pitch's most used emotes, as the api gave them (Most used here).
  public var emotes: [EmoteCount] = []
  /// `GET pitch/<code>` only: it has a PIN and has not let this player in, so the api names
  /// nobody who plays there and refuses a follow.
  public var playersHidden = false
  /// The modes played there and the games of each, the most first, as the api gave them.
  public var modes: [Played] = []
  public var id: String { code }

  public struct Played: Equatable, Sendable {
    public let mode: String
    public let games: Int
  }
  public struct Maker: Equatable, Sendable {
    public let name: String
    public let king: String?
    public let tag: String?
  }
  /// What it goes by (web #408): its typed name, else its tag. The api answers a spun
  /// name as none.
  public var title: String? { name ?? tag }

  public struct Player: Equatable, Sendable {
    public let name: String
    public let king: String?
    public let games: Int
    /// Their tag (3.0), when the answer carries one.
    public var tag: String? = nil
  }

  /// The same record, faded now (pulled up from its card: the api answers no record).
  public func fadedNow(_ at: Date = Date()) -> PitchRecord {
    copy(faded: Int(at.timeIntervalSince1970 * 1000))
  }
  /// The same record, open again (OPEN AGAIN when the api answers no record).
  public func openedAgain() -> PitchRecord { copy(faded: nil) }

  private func copy(faded: Int?) -> PitchRecord {
    PitchRecord(
      code: code, name: name, scene: scene, mode: mode, open: open, quick: quick, listed: listed, pin: pin, mine: mine,
      pinCode: pinCode, point: point, made: made, last: last, faded: faded,
      games: games, regulars: regulars, played: played, followed: followed, plays: plays, players: players,
      tag: tag, maker: maker, yourGames: yourGames, on: on, fadesAt: fadesAt, emotes: emotes, playersHidden: playersHidden, modes: modes)
  }

  /// `needsCode` false: a card that may carry no code (a tag's answer for an Invite only
  /// pitch), its `code` then "".
  public static func read(_ node: JSONNode?, needsCode: Bool = true) -> PitchRecord? {
    guard let node, node.kind == .object else { return nil }
    let given = node["code"]?.string.flatMap { OpenGames.isCode($0) ? $0 : nil }
    guard let code = given ?? (needsCode ? nil : "") else { return nil }
    let text = { (k: String) -> String? in node[k]?.string.flatMap { $0.isEmpty ? nil : $0 } }
    let flag = { (k: String) -> Bool in node[k]?.bool == true }
    let ms = { (k: String) -> Int? in node[k]?.int ?? node[k]?.double.map { Int($0) } }
    let pinCode = text("pinCode").flatMap { PinWords.isPin($0) ? $0 : nil }
    return PitchRecord(
      code: code, name: text("name"), scene: text("scene"), mode: text("mode").flatMap(PitchVisibility.init(rawValue:)),
      open: node["open"]?.bool, quick: flag("quick"), listed: flag("listed"), pin: flag("pin"), mine: flag("mine"),
      pinCode: pinCode, point: PitchPoint.read(node["point"]), made: ms("made"), last: ms("last"), faded: ms("faded"),
      games: max(0, node["games"]?.int ?? 0), regulars: max(0, node["regulars"]?.int ?? 0),
      played: flag("played"), followed: flag("followed"), plays: max(0, node["plays"]?.int ?? 0),
      players: (node["players"]?.items ?? []).prefix(12).compactMap { p in
        guard p.kind == .object, let name = p["name"]?.string, !name.isEmpty else { return nil }
        return Player(
          name: name, king: p["king"]?.string, games: max(0, p["games"]?.int ?? 0), tag: Tags.read(p["tag"]?.string))
      }, tag: Tags.read(node["tag"]?.string),
      maker: node["maker"].flatMap { m in
        guard m.kind == .object, let name = m["name"]?.string, !name.isEmpty, name.count <= 80 else { return nil }
        return Maker(name: name, king: m["king"]?.string, tag: Tags.read(m["tag"]?.string))
      },
      yourGames: node["you"]?["games"]?.int.map { max(0, $0) },
      on: (node["on"]?.int ?? node["on"]?["players"]?.int.map { $0 + (node["on"]?["watchers"]?.int ?? 0) }).map { max(0, $0) },
      fadesAt: ms("fadesAt").flatMap { $0 > 0 ? $0 : nil }, emotes: EmoteCount.list(node["emotes"]),
      playersHidden: flag("playersHidden"),
      modes: (node["modes"].map { m in m.kind == .object ? Array(zip(m.keys, m.children)) : [] } ?? []).compactMap { id, n in
        n.int.flatMap { $0 > 0 ? Played(mode: id, games: $0) : nil }
      })
  }
}

/// A pitch made through the api, as its maker's client writes it into the lobby on its
/// first join (the web's pitch.js `madeWith`): the record's scene, who can join and name.
public struct PitchMade: Equatable, Sendable {
  public let scene: String
  public let open: Bool
  public let name: String?
  /// Its tag (engine 3.0.2 writes `pitchTag` once), as the record has it: the lobby shows
  /// it at once, before the pitch server's own write.
  public var tag: String? = nil
  /// A Quick Pitch (today only): the Apple TV's lobby says so in its pill.
  public var quick = false
  public init(scene: String, open: Bool, name: String?, tag: String? = nil, quick: Bool = false) {
    (self.scene, self.open, self.name, self.tag, self.quick) = (scene, open, name, tag, quick)
  }
  /// From the record, the maker's choices standing in for what it lacks.
  public init(record: PitchRecord, making: PitchMaking) {
    self.init(
      scene: record.scene ?? "day", open: record.open ?? (making.mode != .invite),
      // only the record's: a pitch goes by its tag or a name given to it, never a spun one
      // (Jamie, 2026-12-10: "Never the name generator")
      name: record.name, tag: record.tag, quick: record.quick)
  }
}

/// What MAKE THE PITCH sends (`POST pitches`, the web's `pitchBody`): its name or none, who
/// can find it, a point only when nearby and a PIN only when given. `any`: every game is
/// played there, so it names none of its own.
public struct PitchMaking: Equatable, Sendable {
  public var name: String?
  public var mode: PitchVisibility
  public var pin: String?
  public var point: PitchPoint?
  public init(name: String?, mode: PitchVisibility = .invite, pin: String? = nil, point: PitchPoint? = nil) {
    (self.name, self.mode, self.pin, self.point) = (name, mode, pin, point)
  }
  public var body: JS {
    var fields: [(String, JS)] = [
      ("any", .bool(true)), ("name", name.map(JS.string) ?? .null), ("mode", .string(mode.rawValue)),
    ]
    if mode == .nearby, let point { fields.append(("point", point.json)) }
    if let pin, PinWords.isPin(pin) { fields.append(("pin", .string(pin))) }
    return .object(fields)
  }
  /// A pitch of one game alone, Invite only: where an app that plays one game a pitch takes
  /// everyone for another. `quick` for a guest.
  static func one(_ plays: PitchGame, quick: Bool) -> JS {
    .object([("name", .null), ("scene", .string(plays.scene))] + plays.fields
      + [quick ? ("quick", .bool(true)) : ("mode", .string(PitchVisibility.invite.rawValue))])
  }
}

extension AccountAPI {
  /// `PitchMaking.one`: the api's record as it came, with its `variant` and `game`.
  public func makeFriendPitch(_ plays: PitchGame, quick: Bool) async throws -> JSONNode? {
    try await send("pitches", method: "POST", body: PitchMaking.one(plays, quick: quick))["pitch"]
  }
  /// `POST pitches`: the new pitch's record, its `code` the api's.
  public func makePitch(_ making: PitchMaking) async throws -> PitchRecord { try await make(making.body) }
  /// A big screen's own pitch, with no account to keep it: any game is played on it, it is
  /// on no list, and it goes a day after everybody left (the screen then makes another).
  public func makeScreenPitch() async throws -> PitchRecord {
    try await make(.object([("any", .bool(true)), ("name", .null), ("quick", .bool(true))]))
  }
  private func make(_ body: JS) async throws -> PitchRecord {
    let reply: JSONNode
    do {
      reply = try await send("pitches", method: "POST", body: body)
    } catch let refusal as NameRefusal {
      // a typed name refused (3.0): the card says it under the field
      throw refusal
    } catch {
      throw MakeWords.error(error)
    }
    guard let record = PitchRecord.read(reply["pitch"]) else { throw PitchError("make-failed") }
    return record
  }
  /// A pitch plays any mode, and its record names the one played now: a call about a pitch
  /// says it knows them all (API.md "Modes"), or that pitch answers as one that is not there.
  static let anyMode = URLQueryItem(name: "variant", value: "any")
  /// `GET pitch/<code>`: the record, or nil when the code has none (a pitch from before
  /// 3.0; a 404 is read by its status alone).
  public func pitchRecord(code: String) async throws -> PitchRecord? {
    guard OpenGames.isCode(code) else { return nil }
    do {
      return PitchRecord.read(
        try await send("pitch/\(code)", query: [Self.anyMode], notFound: "no-pitch")["pitch"])
    } catch let error as PitchError where error.code == "no-pitch" {
      return nil
    }
  }
  /// Whether a typed code names a pitch, any mode's: it has a record, or is a house's, which
  /// has none. A pitch from before 3.0 has none either: its link opens it, a typed code does
  /// not. An api that does not answer says yes, and the pitch itself has the last word.
  public func knows(code: String) async -> Bool {
    do {
      _ = try await send("pitch/\(code)", query: [Self.anyMode], notFound: "no-pitch")
      return true
    } catch let error as PitchError where error.code == "no-pitch" {
      guard let houses = try? await pitchList(PitchListQuery(filter: .house)) else { return true }
      return houses.pitches.contains { PitchList.sameHouse($0.code, code) }
    } catch { return true }
  }
  /// `GET account/pitches?variant=any`: the pitches the player made, plays on and follows, the most
  /// recent game first.
  /// Kept (KeptAnswers): the kept answer at once, asked again behind it when stale.
  public func accountPitches(wait: Bool = false, onFresh: (@MainActor () -> Void)? = nil) async throws -> [PitchRecord] {
    (try await keptRead(Self.pitchesKey, wait: wait, onFresh: onFresh)["pitches"]?.items ?? []).compactMap {
      PitchRecord.read($0)
    }
  }
  /// `GET pitch/<code>/players`: who played here, 20 a page, the maker first whatever the
  /// sort; `sort` "games" or "last".
  public func pitchPlayers(code: String, sort: String = "games", cursor: String? = nil) async throws -> PitchPlayersPage {
    guard OpenGames.isCode(code) else { throw PitchError("bad-pitch") }
    var query = [Self.anyMode, URLQueryItem(name: "sort", value: sort == "last" ? "last" : "games")]
    if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
    return PitchPlayersPage.read(try await send("pitch/\(code)/players", query: query, notFound: "no-pitch"))
  }
  /// `POST pitch/<code>/open-again`: the maker opens a faded pitch again; its record.
  public func openAgain(code: String) async throws -> PitchRecord? {
    guard OpenGames.isCode(code) else { throw PitchError("bad-pitch") }
    return PitchRecord.read(
      try await send("pitch/\(code)/open-again", method: "POST", query: [Self.anyMode], body: .object([]))["pitch"])
  }
  /// `DELETE pitch/<code>`: the owner pulls up stakes; the pitch fades at once and its
  /// games stay.
  public func pullUpStakes(code: String) async throws {
    guard OpenGames.isCode(code) else { throw PitchError("bad-pitch") }
    try await send("pitch/\(code)", method: "DELETE")
  }
}

/// Who played on a pitch, a page (`GET pitch/<code>/players`).
public struct PitchPlayersPage: Equatable, Sendable {
  public struct Row: Equatable, Sendable, Identifiable {
    public let name: String
    public let king: String?
    public let tag: String?
    public let games: Int
    /// Epoch ms of their last game there.
    public let last: Int?
    public let maker: Bool
    public let you: Bool
    public var id: String { tag ?? name }
    public init(name: String, king: String?, tag: String?, games: Int, last: Int?, maker: Bool, you: Bool) {
      (self.name, self.king, self.tag, self.games, self.last, self.maker, self.you) =
        (name, king, tag, games, last, maker, you)
    }
  }
  public var players: [Row]
  public var total: Int
  public var next: String?
  /// The pitch has a PIN and has not let this player in (`PitchRecord.playersHidden`).
  public var hidden: Bool
  public init(players: [Row] = [], total: Int = 0, next: String? = nil, hidden: Bool = false) {
    (self.players, self.total, self.next, self.hidden) = (players, total, next, hidden)
  }
  public static func read(_ a: JSONNode) -> PitchPlayersPage {
    PitchPlayersPage(
      players: (a["players"]?.items ?? []).compactMap { p in
        guard p.kind == .object, let name = p["name"]?.string, !name.isEmpty, name.count <= 80 else { return nil }
        return Row(
          name: name, king: p["king"]?.string, tag: Tags.read(p["tag"]?.string), games: max(0, p["games"]?.int ?? 0),
          last: p["last"]?.int ?? p["last"]?.double.map { Int($0) }, maker: p["maker"]?.bool == true,
          you: p["you"]?.bool == true)
      }, total: max(0, a["total"]?.int ?? 0), next: a["next"]?.string.flatMap { $0.isEmpty ? nil : $0 },
      hidden: a["hidden"]?.bool == true)
  }
}

/// PLAY A FRIEND by a guest (the web's `FRIEND_WORDS`): it is played in your own Backyard.
public enum FriendWords {
  public static var title: String { gameText("Play a friend") }
  public static var text: String {
    gameText("Sign in to invite friends. They don't need an account.")
  }
}

/// The making card's words (the web's src/ui/make-pitch.js `MAKE_WORDS`), word for word.
public enum MakeWords {
  /// A guest: making a pitch needs an account, playing on one does not.
  public static var guest: String {
    gameText("Sign in to make a pitch. Your friends can play on it without an account.")
  }
  public static var kicker: String { gameText("NEW PITCH") }
  public static var title: String { gameText("New pitch") }
  public static var lead: String { gameText("You can't change who can join or the PIN later.") }
  public static var scene: String { gameText("Scene") }
  public static var name: String { gameText("Name") }
  /// Beside "Name", muted: the name is not asked for.
  public static var skip: String { gameText("(optional)") }
  /// The empty name field's example.
  public static var namePlaceholder: String { gameText("Like Lakeside Lawn") }
  public static var mode: String { gameText("Who can find it") }
  public static var pin: String { gameText("PIN to get in") }
  /// Under the typed name (3.0, web #408): an empty one is none.
  public static var nameNote: String { gameText("If you leave this empty, the pitch uses its tag.") }
  /// Who can find it, one size each in the card's bar (the web's `modes`), and the note
  /// under the bar for the one picked (`modeNote`).
  public static func modeWords(_ mode: PitchVisibility) -> String {
    switch mode {
    case .invite: gameText("Invite")
    case .open: gameText("Open")
    case .nearby: gameText("Nearby")
    }
  }
  public static func modeNote(_ mode: PitchVisibility) -> String {
    switch mode {
    case .invite: gameText("Only people with the link can join.")
    case .open: gameText("Listed for everyone. Anyone can find it and join.")
    case .nearby: gameText("Open, and listed near its place. Anyone close by can find it and join.")
    }
  }
  /// The PIN's bar: Off, or On and four boxes (the web's `pinOff`).
  public static var pinOff: String { gameText("Off") }
  public static var pinOn: String { gameText("On") }
  public static var pinNote: String {
    gameText("Needed to play or watch.")
  }
  public static var badPin: String { gameText("A PIN is four numbers. Or turn it off.") }
  /// What MAKE THE PITCH does with the PIN (the web's `make()`): off sends none; on
  /// needs exactly four numbers, else the card says `badPin` and nothing is made.
  public enum Pin: Equatable, Sendable { case none, pin(String), bad }
  public static func pin(on: Bool, typed: String) -> Pin {
    guard on else { return .none }
    return PinWords.isPin(typed) ? .pin(typed) : .bad
  }
  public static var make: String { gameText("MAKE") }
  public static var making: String { gameText("MAKING…") }
  public static var cancel: String { gameText("CANCEL") }
  public static var failed: String { gameText("Couldn't reach the server. Check the connection and try again.") }
  public static var signIn: String { gameText("SIGN IN") }
  public static var notSignedIn: String { gameText("Not signed in.") }
  /// The api's answers to MAKE THE PITCH the card says itself.
  public static var errors: [String: String] {
    [
      "make-signed-out": gameText("You were signed out. Sign in again to make this pitch."),
      "make-failed": gameText("Couldn't make the pitch. Try again."),
      "bad-pin": gameText("A PIN is four numbers. Or turn it off."),
      "slow-down": gameText("Too many new pitches from here. Try again in a while."),
    ]
  }
  /// The web's `makeError`: the api's refusal as the card's own code.
  public static func error(_ error: Error) -> PitchError {
    let code = (error as? PitchError)?.code
    switch code {
    case "bad-name", "bad-point", "slow-down", "bad-pin": return PitchError(code!)
    case "signed-out": return PitchError("make-signed-out")
    default: return PitchError("make-failed")
    }
  }
  /// What the card says for a failed MAKE THE PITCH.
  public static func said(_ error: Error) -> String {
    let code = (error as? PitchError)?.code ?? ""
    return errors[code] ?? PlaceWords.byCode[code] ?? failed
  }
}

/// A faded pitch's card (PROTOCOL.md 4d; the web's `FADED_WORDS`).
/// A dead link (the 3.0 polish's Join board, "A dead link"; the web's GONE_TEXT): a pitch
/// the pitch server closed (30 days with no game), one whose record faded (90 days, or
/// its maker pulled up stakes) or a Quick Pitch from yesterday.
public enum GoneWords {
  public enum Why: String, Sendable { case closed, faded, quick }
  public static var back: String { gameText("BACK") }
  public static var title: String { gameText("This pitch is gone.") }
  public static func why(_ why: Why) -> String {
    switch why {
    case .closed: gameText("Closed after 30 days with no games.")
    case .faded: gameText("Closed after 90 days with no games.")
    case .quick: gameText("A Quick Pitch lasts one day.")
    }
  }
  public static var more: String { gameText("Here are pitches with a game on.") }
  /// The line under the title: why, and (anyone but its maker) where to go instead.
  public static func line(_ why: Why, mine: Bool) -> String { mine ? Self.why(why) : "\(Self.why(why)) \(more)" }
  public static var pick: String { gameText("PICK A PITCH") }
  public static var openAgain: String { gameText("OPEN AGAIN") }
  public static var failed: String { gameText("It didn't open. Try again in a moment.") }
}

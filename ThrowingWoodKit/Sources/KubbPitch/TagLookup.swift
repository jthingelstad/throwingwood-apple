import Foundation

/// What a tag names (3.0; the web's src/net/tags.js `tagApi` and src/ui/tag-page.js,
/// backend/api/API.md "Tags"): `GET tag/<TAG>`, no session needed, and the answer read as
/// strictly as the web reads it. A 404 is "nothing has that tag" by its status alone
/// (through CloudFront it arrives as the site's HTML).
public enum TagAnswer: Equatable, Sendable {
  /// A player's public card: name, king, country, badges, the pitches they play on most.
  case player(MemberCard)
  /// A pitch's card; `join` its code only when it is Open and has not faded.
  case pitch(PitchRecord, join: String?)
  case game(TagGame)

  public static func read(_ a: JSONNode) -> TagAnswer? {
    switch a["kind"]?.string {
    case "player":
      guard let p = a["player"], p.kind == .object else { return nil }
      let name = p["name"]?.string.flatMap { $0.isEmpty || $0.count > 80 ? nil : $0 }
      var card = MemberCard(
        name: name ?? TagWords.aPlayer, king: p["king"]?.string ?? "", country: p["country"]?.string ?? "",
        city: MemberCard.cityOf(p["city"]), badges: MemberCard.badgesOf(p["badges"]),
        pitches: MemberCard.pitchesOf(p["pitches"]), tag: Tags.read(p["tag"]?.string ?? a["tag"]?.string))
      card.region = p["city"]?["region"]?.string.flatMap { $0.isEmpty || $0.count > 80 ? nil : $0 }
      card.earned = (p["earned"]?.members ?? []).reduce(into: [:]) { out, e in
        if let ms = e.value.int ?? e.value.double.map({ Int($0) }) { out[e.key] = ms }
      }
      card.pitchList = Array((p["pitchList"]?.items ?? []).compactMap(PlayerPitch.read).prefix(3))
      card.pitchesTotal = max(card.pitchList.count, p["pitchesTotal"]?.int ?? 0)
      card.withYou = max(0, p["withYou"]?.int ?? 0)
      card.emotes = EmoteCount.list(p["emotes"])
      card.backyard = p["backyard"]?["code"]?.string.flatMap { OpenGames.isCode($0) ? $0 : nil }
      card.backyardHere = p["backyard"]?["here"]?.bool == true
      return .player(card)
    case "pitch":
      guard var card = PitchRecord.read(a["pitch"], needsCode: false) else { return nil }
      if card.tag == nil { card.tag = Tags.read(a["tag"]?.string) }
      let join = a["pitch"]?["join"]?.bool == true && !card.code.isEmpty && card.faded == nil ? card.code : nil
      return .pitch(card, join: join)
    case "game":
      return TagGame.read(a).map(TagAnswer.game)
    default:
      return nil
    }
  }
}

/// A kept game as its tag's answer gives it: `{ game: { tag, n, at, sealed, pitch,
/// result, players, expired }, replay }`. Never a pitch code.
public struct TagGame: Equatable, Sendable {
  public struct Seat: Equatable, Sendable {
    public let side: String?
    /// The name the api kept; nil for a guest with none.
    public let name: String?
    public let tag: String?
    public let bot: Bool
    /// A bot's level ("beginner", "club", "pro").
    public var level: String? = nil
    /// A deleted account: shown by its tag, with no page to open.
    public var gone = false
    /// The games the session's account shared with them (signed in only).
    public var withYou: Int? = nil
  }
  public let tag: String?
  public let n: Int?
  /// When it was kept (ms).
  public let at: Int?
  /// "A" or "B", the verified winner, else nil.
  public let winner: String?
  public let turn: Int?
  /// The bot's level when a side was a bot.
  public let botLevel: String?
  /// Each side's team name, where the result has one.
  public let teams: [String: String]
  public let players: [Seat]
  /// The pitch it was played on, nil for a shared match.
  public let pitch: (tag: String?, name: String?)?
  /// The kept replay, while it is still served.
  public let kept: KeptReplay?
  public var replay: Bool { kept != nil }
  public let expired: Bool
  /// How it ended (`result.how`: "king", "king toppled early", "king toppled by a thrown
  /// kubb", "resigned"), when the result says.
  public var how: String? = nil

  public static func == (l: TagGame, r: TagGame) -> Bool {
    l.tag == r.tag && l.n == r.n && l.at == r.at && l.winner == r.winner && l.turn == r.turn
      && l.botLevel == r.botLevel && l.teams == r.teams && l.players == r.players
      && l.pitch?.tag == r.pitch?.tag && l.pitch?.name == r.pitch?.name && (l.pitch == nil) == (r.pitch == nil)
      && l.kept == r.kept && l.expired == r.expired && l.how == r.how
  }

  static func read(_ a: JSONNode) -> TagGame? {
    guard let g = a["game"], g.kind == .object else { return nil }
    let whole = { (v: JSONNode?, top: Double) -> Int? in
      v?.double.flatMap { $0 > 0 && $0.rounded() == $0 && $0 < top ? Int($0) : nil }
    }
    let r = g["result"]
    let w = r?["winner"]?.string
    var teams: [String: String] = [:]
    for s in ["A", "B"] {
      if let t = r?["teams"]?[s]?.string, !t.isEmpty, t.count <= 80 { teams[s] = t }
    }
    let seats = (g["players"]?.items ?? []).prefix(16).compactMap { s -> Seat? in
      guard s.kind == .object else { return nil }
      let side = s["side"]?.string
      return Seat(
        side: side == "A" || side == "B" ? side : nil,
        name: s["name"]?.string.flatMap { $0.isEmpty || $0.count > 80 ? nil : $0 },
        tag: Tags.read(s["tag"]?.string), bot: s["bot"]?.bool == true,
        level: s["level"]?.string.flatMap { Backyard.levels.contains($0) ? $0 : nil }, gone: s["gone"]?.bool == true,
        withYou: s["withYou"]?.int.flatMap { $0 > 0 && $0 < 1_000_000 ? $0 : nil })
    }
    var pitch: (tag: String?, name: String?)?
    if let p = g["pitch"], p.kind == .object {
      pitch = (Tags.read(p["tag"]?.string), p["name"]?.string.flatMap { $0.isEmpty || $0.count > 80 ? nil : $0 })
    }
    let tag = Tags.read(g["tag"]?.string ?? a["tag"]?.string)
    let kept = a["replay"].flatMap { $0.kind == .object ? KeptReplay(replay: $0, v: $0["v"]?.int ?? 0, beside: a, tag: tag) : nil }
    var game = TagGame(
      tag: tag, n: whole(g["n"], 10_000),
      at: whole(g["at"], 9_007_199_254_740_992), winner: w == "A" || w == "B" ? w : nil,
      turn: whole(r?["turn"], 100_000), botLevel: r?["computer"]?["level"]?.string, teams: teams,
      players: Array(seats), pitch: pitch, kept: kept, expired: kept == nil)
    game.how = r?["how"]?.string.flatMap { $0.isEmpty || $0.count > 40 ? nil : $0 }
    return game
  }
}

/// A lookup's outcome (the web's `tagApi().lookup`).
public enum TagOutcome: Equatable, Sendable {
  case found(TagAnswer)
  case none, slow, off, failed
}

extension AccountAPI {
  /// `GET tag/<TAG>`: what the tag names. A tag that is not one asks nothing.
  public func lookUpTag(_ tag: String) async -> TagOutcome {
    guard let code = Tags.code(tag) else { return .none }
    do {
      let answer = try await send("tag/\(code)", query: [Self.anyMode], notFound: "no-tag")
      return TagAnswer.read(answer).map(TagOutcome.found) ?? .failed
    } catch let e as PitchError {
      switch e.code {
      case "no-tag": return .none
      case "slow-down", "too-many": return .slow
      case "accounts-off": return .off
      default: return .failed
      }
    } catch {
      return .failed
    }
  }
}

/// The tag screen's and Find by tag's words (the web's `TAG_PAGE_TEXT`, `FIND_TAG_TEXT`).
public enum TagWords {
  public static var kicker: [String: String] { ["player": gameText("PLAYER"), "pitch": gameText("PITCH"), "game": gameText("GAME")] }
  public static var loading: String { gameText("Looking up the tag...") }
  public static var none: String { gameText("Nothing has that tag.") }
  public static var bad: String { gameText("That isn't a tag.") }
  public static var slow: String { AccountWords.byCode["slow-down"] ?? "" }
  public static var failed: String { gameText("Couldn't look up the tag. Check the connection and try again.") }
  public static var off: String { gameText("Looking up tags isn't open yet.") }
  public static var tryAgain: String { gameText("TRY AGAIN") }
  public static var aPlayer: String { gameText("A player") }
  public static var aGuest: String { gameText("Guest") }
  public static var regularsNone: String { gameText("No regulars yet.") }
  public static var join: String { gameText("JOIN") }
  public static var players: String { gameText("PLAYERS") }
  public static var playedOn: String { gameText("PLAYED ON") }
  public static var sharedMatch: String { gameText("A shared match, on no pitch") }
  public static var watch: String { gameText("WATCH") }
  public static var expired: String { gameText("This match is no longer available for replay.") }
  public static var over: String { gameText("Match over") }
  public static func team(_ t: String) -> String { gameText("Team \(t)") }
  public static func won(_ name: String) -> String { gameText("\(name) won") }
  public static func game(_ n: Int?) -> String { n.map { gameText("Game \($0)") } ?? gameText("A game") }
  public static func turns(_ t: Int) -> String { t == 1 ? gameText("1 turn") : gameText("\(t) turns") }
  /// "12 Dec 2026" (the web's `dayOf`, en-GB).
  public static func day(ms: Int, timeZone: TimeZone = .current) -> String {
    let f = DateFormatter()
    f.locale = ScreenWords.shared.locale(english: "en_GB")
    f.timeZone = timeZone
    f.dateFormat = "d MMM yyyy"
    return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
  }
  /// "Game 3 · 14 turns · 8 Dec 2026" (the web's `gameLineWords`).
  public static func line(_ g: TagGame, timeZone: TimeZone = .current) -> String {
    [game(g.n), g.turn.map(turns), g.at.map { day(ms: $0, timeZone: timeZone) }].compactMap { $0 }
      .joined(separator: " · ")
  }

  // Find by tag
  public static var findLabel: String { gameText("Find by tag") }
  public static let findPlaceholder = "#K7QM3RXT"
  public static var find: String { gameText("FIND") }
  public static var findBad: String { gameText("That isn't a tag. A tag is # and 8 letters and numbers, like #K7QM3RXT.") }
}

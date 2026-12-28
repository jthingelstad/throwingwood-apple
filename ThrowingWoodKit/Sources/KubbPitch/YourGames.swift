import Foundation

/// Your games (the 3.0 polish's Games board, Jamie, 2026-12-11: who you played and where;
/// the web's src/ui/your-games.js `GAMES_TEXT`, `rowWords`, `gameLine`, word for word):
/// `GET account/games` (backend/api/API.md "Your games"), newest first, 20 a page.
public struct PlayedGame: Hashable, Sendable, Identifiable {
  public enum Kind: String, Sendable { case pitch, device, watched }
  public struct Person: Hashable, Sendable {
    public let name: String?
    public let king: String?
    public let tag: String?
    /// A bot's level, nil for a person.
    public let bot: String?
    /// A deleted account: shown by the tag it had.
    public let gone: Bool
    public init(name: String?, king: String? = nil, tag: String? = nil, bot: String? = nil, gone: Bool = false) {
      (self.name, self.king, self.tag, self.bot, self.gone) = (name, king, tag, bot, gone)
    }
    /// How a row says them: a bot by its name, a deleted account by its tag, a guest by
    /// their generated name.
    public var shown: String { (gone ? tag : name) ?? tag ?? gameText("Guest") }
    static func read(_ n: JSONNode) -> Person? {
      guard n.kind == .object else { return nil }
      let s = { (k: String) -> String? in n[k]?.string.flatMap { $0.isEmpty || $0.count > 80 ? nil : $0 } }
      return Person(
        name: s("name"), king: s("king"), tag: Tags.read(s("tag")),
        bot: s("bot").flatMap { Backyard.levels.contains($0) ? $0 : nil }, gone: n["gone"]?.bool == true)
    }
  }
  public struct Pitch: Hashable, Sendable {
    public let tag: String?
    public let name: String?
    public let scene: String?
    /// Only while the pitch has not faded and is not an ended Quick Pitch.
    public let code: String?
    public let faded: Bool
  }
  public let tag: String?
  /// When it ended (epoch ms).
  public let at: Int
  public let kind: Kind
  /// Once the result is verified; always nil for `watched`.
  public let won: Bool?
  public let pitch: Pitch?
  public let with: [Person]
  public let vs: [Person]
  /// `watched` only: how many of `vs` are side A.
  public let split: Int?
  /// A game with no pitch (a guest's Backyard game on this device): its scene, for the
  /// row's picture.
  public let scene: String?
  public var id: String { "\(tag ?? "")-\(at)" }

  public init(
    tag: String?, at: Int, kind: Kind, won: Bool? = nil, pitch: Pitch? = nil, with: [Person] = [], vs: [Person] = [],
    split: Int? = nil, scene: String? = nil
  ) {
    (self.tag, self.at, self.kind, self.won, self.pitch, self.with, self.vs, self.split, self.scene) =
      (tag, at, kind, won, pitch, with, vs, split, scene)
  }

  public static func read(_ g: JSONNode) -> PlayedGame? {
    guard g.kind == .object, let at = g["at"]?.double, at > 0,
      let kind = g["kind"]?.string.flatMap(Kind.init(rawValue:))
    else { return nil }
    let people = { (k: String) -> [Person] in (g[k]?.items ?? []).prefix(12).compactMap(Person.read) }
    var pitch: Pitch?
    if let p = g["pitch"], p.kind == .object {
      let s = { (k: String) -> String? in p[k]?.string.flatMap { $0.isEmpty ? nil : $0 } }
      pitch = Pitch(
        tag: Tags.read(s("tag")), name: s("name"), scene: s("scene"), code: s("code").flatMap { OpenGames.isCode($0) ? $0 : nil },
        faded: p["faded"]?.bool == true)
    }
    return PlayedGame(
      tag: Tags.read(g["tag"]?.string), at: Int(at), kind: kind, won: kind == .watched ? nil : g["won"]?.bool,
      pitch: pitch, with: people("with"), vs: people("vs"), split: g["split"]?.int)
  }

  /// The pitch a row is: its name, a Quick Pitch's tag, "Backyard" for a game on a device.
  public var pitchTitle: String {
    pitch?.name ?? pitch?.tag ?? (pitch != nil || kind == .pitch ? GamesWords.aPitch : GamesWords.backyard)
  }

  /// "Won with Kai · vs Jo, Noor", "Lost vs Sam", "Watched · Ana vs Lukas".
  public var rowWords: String {
    typealias T = GamesWords
    if kind == .watched {
      let names = vs.map(\.shown)
      let half = split.flatMap { $0 >= 0 && $0 <= names.count ? $0 : nil } ?? (names.count + 1) / 2
      let sides = names.isEmpty ? "" : gameText("\(names[..<half].joined(separator: ", ")) vs \(names[half...].joined(separator: ", "))")
      return sides.isEmpty ? T.watched : "\(T.watched) · \(sides)"
    }
    let result = won == true ? T.won : won == false ? T.lost : T.played
    let mates = with.map(\.shown)
    let them = vs.map(\.shown).joined(separator: ", ")
    let head = mates.isEmpty ? result : gameText("\(result) with \(mates.joined(separator: ", "))")
    if them.isEmpty { return head }
    return mates.isEmpty ? gameText("\(head) vs \(them)") : gameText("\(head) · vs \(them)")
  }
}

/// A page of Your games.
public struct PlayedGamesPage: Equatable, Sendable {
  public var games: [PlayedGame]
  public var next: String?
  public init(games: [PlayedGame] = [], next: String? = nil) { (self.games, self.next) = (games, next) }
  public static func read(_ a: JSONNode) -> PlayedGamesPage {
    PlayedGamesPage(
      games: (a["games"]?.items ?? []).compactMap(PlayedGame.read),
      next: a["next"]?.string.flatMap { $0.isEmpty ? nil : $0 })
  }
}

/// Your games' words (the web's `GAMES_TEXT`, `games` in its words contract); a button shows
/// them as they are.
public enum GamesWords {
  public static var back: String { gameText("BACK") }
  public static var title: String { gameText("Your games") }
  public static var more: String { gameText("SHOW 20 MORE") }
  public static var backyard: String { gameText("Backyard") }
  public static var aPitch: String { gameText("A pitch") }
  public static var won: String { gameText("Won") }
  public static var lost: String { gameText("Lost") }
  public static var played: String { gameText("Played") }
  public static var watched: String { gameText("Watched") }
  public static var empty: String { gameText("Games you play or watch show here, with who was in them and where.") }
  public static var play: String { gameText("PLAY") }
  public static var you: String { gameText("You") }
  public static func withYou(_ n: Int) -> String { n == 1 ? gameText("1 game with you") : gameText("\(n) games with you") }
  public static func team(_ s: String) -> String { gameText("Team \(s)") }
  public static var youWon: String { gameText("You won") }
  public static var youLost: String { gameText("You lost") }
  public static func sideWon(_ s: String) -> String { gameText("Team \(s) won") }
  public static var over: String { gameText("Game over") }
  public static func madeBy(_ name: String) -> String { gameText("made by \(name)") }
  public static var follow: String { gameText("FOLLOW") }
  public static var following: String { gameText("FOLLOWING") }
  public static var replay: String { gameText("REPLAY") }
  public static var share: String { gameText("SHARE") }
  public static var again: String { gameText("PLAY HERE AGAIN") }
  public static var copied: String { gameText("Copied the link.") }
  public static var guestStrip: String { gameText("Sign in to keep your games.") }
  static let number = ["none", "one", "two", "three", "four", "five", "six", "seven", "eight"]
  public static func guestCome(_ n: Int) -> String {
    n == 1 ? gameText("Today's game comes with you.") : gameText("Today's \(number.indices.contains(n) ? ScreenWords.shared.label(number[n]) : String(n)) come with you.")
  }
  public static var signIn: String { gameText("SIGN IN") }
  public static var failed: String { gameText("Your games did not load. Try again in a moment.") }
  public static var tryAgain: String { gameText("TRY AGAIN") }
  public static var gone: String { gameText("That game is not kept any more.") }
  /// How a game ended: "king down on turn 11." and the rest (`how` the result's).
  public static func how(_ how: String?, turn: Int) -> String {
    switch how {
    case "king toppled early": gameText("king down too soon on turn \(turn)")
    case "king toppled by a thrown kubb": gameText("king down by a kubb on turn \(turn)")
    case "resigned": gameText("resigned on turn \(turn)")
    default: gameText("king down on turn \(turn)")
    }
  }

  /// "Today", "Yesterday", a weekday this week ("Tue"), else "2 Dec".
  public static func day(ms: Int, now: Date = Date(), calendar: Calendar = .current) -> String {
    let d = PickDates.days(ms: ms, now: now, calendar: calendar)
    if d <= 0 { return gameText("Today") }
    if d == 1 { return gameText("Yesterday") }
    let f = DateFormatter()
    f.calendar = calendar
    f.timeZone = calendar.timeZone
    f.locale = ScreenWords.shared.locale(english: "en_GB")
    f.dateFormat = d < 7 ? "EEE" : "d MMM"
    return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
  }
  /// "Today at 7:40 PM".
  public static func when(ms: Int, now: Date = Date(), calendar: Calendar = .current) -> String {
    let f = DateFormatter()
    f.calendar = calendar
    f.timeZone = calendar.timeZone
    f.locale = ScreenWords.shared.locale(english: "en_US")
    f.dateFormat = ScreenWords.shared.language == .en ? "h:mm a" : "HH:mm"
    return gameText("\(day(ms: ms, now: now, calendar: calendar)) at \(f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000)))")
  }
  /// "Today at 7:40 PM · 2 v 2 · king down on turn 11." from a game's tag answer.
  public static func line(_ game: TagGame, now: Date = Date(), calendar: Calendar = .current) -> String {
    let a = game.players.filter { $0.side == "A" }.count
    let b = game.players.filter { $0.side == "B" }.count
    let parts: [String?] = [
      game.at.map { when(ms: $0, now: now, calendar: calendar) },
      a > 0 && b > 0 ? "\(a) v \(b)" : nil,
      game.turn.map { how(game.how, turn: $0) },
    ]
    return parts.compactMap { $0 }.joined(separator: " · ") + "."
  }
  /// "You won", "You lost", or for a game you watched the side that won.
  public static func result(_ game: TagGame, mySide: String?) -> String {
    guard let w = game.winner else { return over }
    if let mySide { return w == mySide ? youWon : youLost }
    return sideWon(w)
  }
}

extension AccountAPI {
  /// `GET account/games`: one page of the signed-in player's games, newest first.
  /// The first is the Home call's while that is new.
  public func games(cursor: String? = nil) async throws -> PlayedGamesPage {
    guard let cursor else { return PlayedGamesPage.read(try await keptRead(Self.gamesKey("kubb"), young: true)) }
    return PlayedGamesPage.read(try await send("account/games", query: [URLQueryItem(name: "cursor", value: cursor)]))
  }
}

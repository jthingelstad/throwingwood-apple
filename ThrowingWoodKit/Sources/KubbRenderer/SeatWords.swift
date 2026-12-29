import KubbPitch
import Foundation

/// Computer seats' words (engine 0.17, kubb-engine docs/PITCH.md "Computer seats"), the
/// web's (its src/ui/lobby.js and docs/SYSTEM.md "Computer seats"): the lobby's seat rows,
/// what VoiceOver says of them, the Computer row beside them and the match's lines for a
/// computer player's throw.
public enum SeatWords {
  /// A side of several players where this device plays (the web's `sideLook`): in a list and a
  /// table by the first pair, in a sentence by the second.
  static var us: String { gameText("Us") }
  static var them: String { gameText("Them") }
  static var yourSide: String { gameText("Your side") }
  static var otherSide: String { gameText("The other side") }
  /// A level as shown: the engine's words (its Computer row's labels).
  public static func level(_ id: String?) -> String {
    switch id {
    case "kid": gameText("Kid")
    case "beginner": gameText("Beginner")
    case "club": gameText("Club")
    case "pro": gameText("Pro")
    default: id ?? ""
    }
  }
  /// "Bot" for "computer" in the words a player reads (Throwing Wood 2.1, Jamie,
  /// 2026-12-08; the web's src/ui/bot-words.js): the engine's own labels it hands the
  /// screens, "Computer" its option row's. Only words change: the engine's names
  /// (`cpu:1`, `addComputer`, the `computer` option, counts) and the name a match gives the
  /// computer's side ("Computer", the engine's default, which names.check takes) stay.
  public static var botWords: [String: String] {
    [
      "Computer": gameText("Bot"), "Computer level": gameText("Bot level"), "computer": "bot", "COMPUTER": gameText("BOT"),
    ]
  }
  public static func bot(_ words: String) -> String { botWords[words] ?? words }
  /// The side the game plays, named by its level (Jamie, 2026-12-09, the 2.1.2 Words
  /// board; the web's `botName`): "Club Bot", "Bot" with no level. Only the words a
  /// screen shows: the match still names that side "Computer" (`Names.computer`, the
  /// engine's default, which names.check, records, replays and the pitch server keep).
  public static func botName(_ level: String?) -> String {
    switch level {
    case "beginner", "club", "pro": LobbyWords.botName(level ?? "club")
    default: gameText("Bot")
    }
  }
  /// A side's name as a screen shows it (the web's `shownSide`): the match's
  /// "Computer" is its level's bot, any other name is itself.
  public static func shown(_ name: String, level: String?) -> String {
    name == "Computer" ? botName(level) : name
  }
  /// Every side's name as a screen shows it (`shown`), for the words VoiceOver reads: the
  /// counts and the map say "Club Bot", never the match's "Computer".
  public static func shownTeams(_ teams: [String: String]?, level: String?) -> [String: String]? {
    teams?.mapValues { shown($0, level: level) }
  }
  /// The levels a seat may have, in the bar's order (the engine's `SEAT_LEVELS`).
  public static let seatLevels = ["beginner", "club", "pro"]
  public static func team(_ side: String) -> String { gameText("Team \(side)") }

  /// A name that already says it is a bot (engine 3.0.3's "Club Bot", "Club Bot 2"): no
  /// "· bot ·" beside it, its level is in the name (kubb-engine docs/CLIENTS.md "3.0.3").
  public static func saysBot(_ name: String) -> Bool {
    name.range(of: #"^(Beginner|Club|Pro) Bot( [0-9]+)?$"#, options: .regularExpression) != nil
  }
  /// A computer seat's or lane's name as a screen shows it: the engine's "Beginner Bot 2" in
  /// the player's language, any other name itself (the web's `seatLabel`). Only for a
  /// computer's: the engine's name stays in saves, replays and checks.
  public static func seatLabel(_ name: String) -> String {
    guard saysBot(name) else { return name }
    let words = name.split(separator: " ")
    return botName(words[0].lowercased()) + (words.count > 2 ? " \(words[2])" : "")
  }
  /// Everyone else's row: "Bold Birch · bot · Pro"; a bot name alone ("Club Bot").
  public static func line(_ name: String, _ level: String) -> String {
    saysBot(name) ? name : gameText("\(name) · bot · \(Self.level(level))")
  }
  /// The host's row's head after the name ("" after a name that says Bot).
  public static func computerTag(_ name: String) -> String { saysBot(name) ? "" : gameText(" · bot") }
  /// The row read as one thing: "Bold Birch, bot, Pro, 2 of 3 in Team A"; "Club Bot, 2
  /// of 3 in Team A".
  public static func spoken(_ name: String, _ level: String, place: Int, of: Int, side: String) -> String {
    saysBot(name)
      ? gameText("\(name), \(place) of \(of) in \(team(side))")
      : gameText("\(name), bot, \(Self.level(level)), \(place) of \(of) in \(team(side))")
  }
  /// The host's controls, spoken.
  public static func levelLabel(_ name: String) -> String { gameText("\(name)'s level") }
  public static func upLabel(_ name: String) -> String { gameText("Move \(name) up") }
  public static func downLabel(_ name: String) -> String { gameText("Move \(name) down") }
  public static func acrossLabel(_ name: String, to side: String) -> String { gameText("Move \(name) to \(team(side))") }
  public static func removeLabel(_ name: String) -> String { gameText("Remove \(name)") }
  public static func addLabel(_ side: String) -> String { gameText("Add a bot to \(team(side))") }
  public static var add: String { gameText("ADD BOT") }
  public static var remove: String { gameText("REMOVE") }
  public static func across(_ side: String) -> String { gameText("TO \(side)") }

  /// What a change the host makes says, once, to VoiceOver.
  public enum Change: Equatable {
    case add(side: String, level: String), level(String), up, down, across(String), remove
    /// A bot named by its level took a new level, and with it a new name ("Club Bot is
    /// now Pro Bot.").
    case renamed(String)
  }
  public static func says(_ name: String, _ change: Change) -> String {
    switch change {
    case .add(let side, let level): gameText("\(name) joins \(team(side)) at \(Self.level(level)).")
    case .level(let level): gameText("\(name) now plays at \(Self.level(level)).")
    case .up: gameText("\(name) moves up.")
    case .down: gameText("\(name) moves down.")
    case .across(let side): gameText("\(name) moves to \(team(side)).")
    case .remove: gameText("\(name) is off the team.")
    case .renamed(let to): gameText("\(name) is now \(to).")
    }
  }

  /// A Kid pitch: every computer plays as Kid, whatever its seat says. Only a pitch on
  /// engine 1.13 made by a 2.0 app can be one; this app never makes one (Kid mode is gone
  /// from Throwing Wood since 2.1, Jamie, 2026-12-09), and joins a 2.0 host's as it is.
  public static var kidNote: String { gameText("Kid match: every bot plays as Kid.") }

  /// The Computer row beside seats: the level of the computer on an empty side while a
  /// side has nobody and no seat; else no row (no computer plays, or the seats carry their
  /// own levels). The Kid match switch is gone since 2.1 (this app never makes a Kid pitch).
  public enum ComputerRow: Equatable { case empty }
  public static func computerRow(emptySide: Bool, anySeat: Bool) -> ComputerRow? {
    emptySide ? .empty : nil
  }
  public static func label(_ row: ComputerRow) -> String { gameText("An empty side plays as") }
  /// The computer's levels a pitch offers: the engine's Computer row without Kid. Engine
  /// 2.1's row has none; a 1.13 pitch's still lists it, and this app never offers it.
  /// A 2.0 host's Kid pitch still plays as its host set it (the pitch server never refuses
  /// it: that would break the App Store's 2.0).
  public static func withoutKid(_ choices: [[String]]) -> [[String]] {
    choices.filter { $0.first != "kid" }
  }

  /// A side's head count, people and seats together: "3 of 6".
  public static func count(_ n: Int, of max: Int) -> String { gameText("\(n) of \(max)") }
  /// An empty side's line.
  public static func emptySide(otherHasPlayers: Bool) -> String {
    otherHasPlayers ? gameText("A bot plays this side.") : gameText("Nobody yet.")
  }

  // MARK: - In the match

  /// The header line's end while a computer player throws (`need.setup.thrower.cpu` and
  /// `.level`): " · bot · pro", as the web's hud.js writes the line (lower case after
  /// its first word).
  /// A computer seat's id on a pitch (engine 0.17: "cpu:" and a number, never a member's;
  /// the web's hud.js `isSeatKey`). A solo match's computer side has none.
  public static func isSeatKey(_ key: String?) -> Bool {
    guard let key else { return false }
    return key.range(of: #"^cpu:[1-9][0-9]?$"#, options: .regularExpression) != nil
  }
  public static func headerTail(cpu: Bool?, level: String?, name: String? = nil) -> String? {
    guard cpu == true, !saysBot(name ?? "") else { return nil }
    return gameText(" · bot") + (level.map { " · " + Self.level($0).lowercased() } ?? "")
  }
  /// The thrower's line for a computer player's throw: "Bold Birch throws". (A side the
  /// computer plays whole says "Bot throws", PitchController's `actorDescription`.)
  public static func throwing(_ name: String) -> String { gameText("\(name) throws") }
  /// The hand-off's second line when the turn opens with a computer player (the engine's
  /// `card.handoff.throwerCpu`, `throwerLevel`): "Bold Birch throws first · bot · Pro".
  public static func handoffFirst(thrower: String?, cpu: Bool?, level: String?) -> String? {
    guard cpu == true, let thrower, !thrower.isEmpty else { return nil }
    if saysBot(thrower) { return gameText("\(thrower) throws first") }
    let l = level.map(Self.level) ?? ""
    return gameText("\(thrower) throws first · bot") + (l.isEmpty ? "" : " · \(l)")
  }
}

import Foundation
import KubbEngine
import KubbPitch

// The bots' emotes (engine 3.2.1 `banter`, kubb-engine docs/SESSION.md "Banter"; the web's
// src/game/local-emotes.js and src/net/pitch.js `botEmoteFrame`, docs/EMOTES.md "Bots").
// The engine decides whether a bot reacts to what just happened in a match with a person
// in it, or to a person's emote: this asks it once after each throw has come to rest and
// hands the answer to `PitchEmotes.bot`, which shows it at the bot's place after its
// delay. The draws are the engine's, from the match seed, so every client of a pitch shows
// the same; nothing goes on the wire and a bot earns nothing.

/// One bot emote the engine chose.
public struct BotEmote: Decodable, Equatable, Sendable {
  /// The bot's side ("A" or "B"), and whether a person plays on it (a teammate).
  public let side: String
  public let withPerson: Bool?
  /// The emote.
  public let id: String
  /// The bot's name, shown over it.
  public let name: String?
  /// The bot's name as a screen shows it: the match's "Computer" is its level's bot
  /// ("Beginner Bot", the header's words; SeatWords.shown).
  public var shownName: String? { name.map { SeatWords.shown($0, level: level) } }
  /// The bot's level ("beginner", "club", "pro").
  public let level: String?
  /// What it reacts to (the engine's `banter.MOMENTS`, or "answer").
  public let moment: String?
  /// Milliseconds after the throw settled (or the person's emote) before it shows.
  public let delay: Int

  public init(side: String, withPerson: Bool? = nil, id: String, name: String?, level: String? = nil, moment: String? = nil, delay: Int) {
    self.side = side
    self.level = level
    self.withPerson = withPerson
    self.id = id
    self.name = name
    self.moment = moment
    self.delay = delay
  }
}

@MainActor public final class BotBanter {
  /// The match and the throws landed the engine was last asked about.
  private var key: String?

  public init() {}

  /// The engine offers `banter` (3.2.1 on).
  public static func offered(_ board: PitchSession) -> Bool { board.engine.features.contains("banter") }

  /// After a throw came to rest (asked each frame; only a new match or a new landing asks
  /// the engine): a bot's emote, or nil. Never while a throw plays or is in flight.
  public func after(_ board: PitchSession) -> BotEmote? {
    guard Self.offered(board), !board.playing, let start = board.matchStart else { return nil }
    let now = "\(start.hashValue)|\(board.settled)"
    guard now != key else { return nil }
    key = now
    return Self.ask(board, "{}")
  }

  /// A person's emote: a bot may answer. `side` is the sender's side; `now` the clock (ms).
  public func answer(_ board: PitchSession, emote id: String, side: String?, now: Int) -> BotEmote? {
    guard Self.offered(board), !board.inFlight, board.matchStart != nil else { return nil }
    var fields: [(String, JS)] = [("emote", .string(id)), ("now", .int(now))]
    if let side, side == "A" || side == "B" { fields.append(("side", .string(side))) }
    return Self.ask(board, JS.object(fields).ascii)
  }

  private struct Answer: Decodable { let emote: BotEmote? }

  private static func ask(_ board: PitchSession, _ json: String) -> BotEmote? {
    guard let text = try? board.engine.call("banter", json: json) else { return nil }
    return (try? JSONDecoder().decode(Answer.self, from: Data(text.utf8)))?.emote
  }
}

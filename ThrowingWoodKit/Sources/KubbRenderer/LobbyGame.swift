import Foundation
import KubbEngine
import KubbPitch

/// What a pitch's lobby shows of a game mode, as the engine lists it (`modes`): the most a
/// side takes, the options the host may pick, and what they are set to now (the web's
/// src/modes/options.ts). A mode's next option needs nothing here.
public struct LobbyGame: Equatable, Sendable {
  /// The most players on a side: six from engine 4.3.
  public let seats: Int
  public let options: [Option]

  public struct Option: Equatable, Sendable {
    public let id: String, name: String, usual: String
    public let choices: [Choice]
  }
  public struct Choice: Equatable, Sendable {
    /// The value as text, to compare, and as the engine writes it, to send.
    public let value: String, raw: String
    public let label: String, text: String
  }

  public init?(_ plays: PitchGame, engine: Engine) {
    guard let variant = plays.variant, let list = try? JSONNode.parse(engine.call("modes"))["modes"]?.items,
      let mode = list.first(where: { $0["id"]?.string == variant })
    else { return nil }
    // a mode of several games: the one played, else its first
    let games = mode["games"]?.items ?? []
    let game = plays.game.flatMap { id in games.first { $0["id"]?.string == id } } ?? games.first
    // a game with a lane each has its own seats and options on a pitch
    let lanes = game?["pitch"]
    seats = lanes?["seats"]?.int ?? game?["seats"]?.int ?? mode["seats"]?.int ?? 1
    options = ((lanes?["options"] ?? mode["options"])?.items ?? []).compactMap { o in
      guard let id = o["id"]?.string, let usual = o["default"] else { return nil }
      return Option(
        id: id, name: o["name"]?.string ?? id, usual: Self.text(usual),
        choices: (o["choices"]?.items ?? []).compactMap { c in
          guard let value = c["value"] else { return nil }
          return Choice(
            value: Self.text(value), raw: value.raw.text, label: c["label"]?.string ?? Self.text(value),
            text: c["text"]?.string ?? "")
        })
    }
  }
  private static func text(_ n: JSONNode) -> String { n.string ?? n.raw.text }

  /// The value an option has in a document: its default when nothing, or nothing offered, is.
  func value(_ o: Option, in picked: JSONNode?) -> String {
    guard let now = picked?[o.id].map(Self.text), o.choices.contains(where: { $0.value == now }) else { return o.usual }
    return now
  }
  func values(in picked: JSONNode?) -> [String: String] {
    Dictionary(options.map { ($0.id, value($0, in: picked)) }, uniquingKeysWith: { a, _ in a })
  }
  /// `variantOptions` with one option changed: what is not the default, as the engine keeps it.
  func picking(_ id: String, _ value: String, in picked: JSONNode?) -> JS {
    var now = values(in: picked)
    now[id] = value
    return .object(options.compactMap { o in
      guard now[o.id] != o.usual, let c = o.choices.first(where: { $0.value == now[o.id] }) else { return nil }
      return (o.id, .raw(JSONText(c.raw)))
    })
  }
  /// The options as the lobby's rows.
  var rows: [MatchOption] {
    options.map { o in
      MatchOption(id: o.id, label: Self.bots(o.name), choices: o.choices.map { [$0.value, $0.label] })
    }
  }
  /// What is picked, said, the defaults too: "9 innings".
  @MainActor func line(in picked: JSONNode?) -> String {
    options.compactMap { o in
      let now = value(o, in: picked)
      guard let text = o.choices.first(where: { $0.value == now })?.text, !text.isEmpty else { return nil }
      return ScreenWords.shared.label(Self.bots(text))
    }.joined(separator: " · ")
  }
  /// The engine's own words, with "bots" for its "computers": what the game calls them.
  static func bots(_ words: String) -> String {
    words.replacingOccurrences(of: "^Computers\\b", with: "Bots", options: .regularExpression)
      .replacingOccurrences(of: "\\bcomputers\\b", with: "bots", options: .regularExpression)
  }
}

/// A bot a race takes along, in a lane nobody has. Its level is the game's to set.
public struct LobbyFiller: Identifiable, Equatable, Sendable {
  public let id: String, name: String, level: String
}

import Foundation

/// What a pitch plays: Kubb, a game mode, or the second of Speed's games. A pitch keeps the
/// one it was made for; another is another pitch (PROTOCOL.md section 5 "move").
public struct PitchGame: Hashable, Sendable {
  /// Kubb 99, as the wire and the game's own list of games name it.
  public static let many = "many"
  package static let first = "kingrace"
  public static let kubb = PitchGame()

  /// Nil for Kubb.
  public let variant: String?
  /// Of a mode with several games, one that is not its first; nil for the first.
  public let game: String?

  private init() { (variant, game) = (nil, nil) }

  /// A pitch's own words for it, nil for anything this app does not know. Speed's pitches
  /// from before there were two say no game, and are King Race.
  public init?(variant: String?, game: String?) {
    guard let variant else {
      guard game == nil else { return nil }
      self = .kubb
      return
    }
    guard PitchClient.modeScenes[variant] != nil else { return nil }
    switch (variant, game) {
    case (_, nil), ("speed", Self.first): self.game = nil
    case ("speed", Self.many): self.game = game
    default: return nil
    }
    self.variant = variant
  }

  /// By the name a list of things to play has for it (`id`).
  public init?(_ id: String?) {
    guard let id, id != "kubb" else { self = .kubb; return }
    if id == Self.many { self.init(variant: "speed", game: id) } else { self.init(variant: id, game: nil) }
  }

  /// What is played on a pitch, from a row or a record of it: the game's name, its mode's where
  /// the mode is one game, nil where Kubb is (the web's `playedName`).
  public static func name(variant: String?, game: String?) -> String? {
    switch (variant, game) {
    case ("baseball", _): "Baseball Kubb"
    case ("power", _): "Power Kubb"
    case ("speed", first): "King Race"
    case ("speed", many): "Kubb 99"
    case ("speed", _): "Speed Kubb"
    default: nil
    }
  }
  /// What it is called: "King Race" and "Kubb 99" for Speed's two.
  public var name: String { Self.name(variant: variant, game: variant == "speed" ? game ?? Self.first : game) ?? "Kubb" }
  /// "kubb", the mode's name, or "many" for Kubb 99.
  public var id: String { game ?? variant ?? "kubb" }
  public var scene: String { variant.flatMap { PitchClient.modeScenes[$0] } ?? "day" }
  /// Up to eight people, each in a lane, and the host starts it.
  public var isMany: Bool { game == Self.many }

  /// A pitch document or the api's record of one, nil where the two do not go together.
  public init?(of node: JSONNode) {
    let variant = node["variant"], game = node["game"]
    for value in [variant, game] {
      if let value, value.string == nil, value.raw != .null { return nil }
    }
    self.init(variant: variant?.string, game: game?.string)
  }
  /// The api's record is of a pitch that plays this.
  public func isPlayed(on record: JSONNode) -> Bool {
    PitchGame(of: record) == self && (variant == nil || record["scene"]?.string == scene)
  }

  /// Said in full when a pitch is made.
  var fields: [(String, JS)] {
    guard let variant else { return [] }
    return [("variant", .string(variant))] + (variant == "speed" ? [("game", .string(game ?? Self.first))] : [])
  }
  /// A move names the game only where it is not the mode's first, which every server knows.
  var moved: [(String, JS)] {
    [("variant", variant.map(JS.string) ?? .null)] + (game.map { [("game", .string($0))] } ?? [])
  }
}

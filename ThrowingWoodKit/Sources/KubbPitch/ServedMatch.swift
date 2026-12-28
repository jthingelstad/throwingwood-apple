import Foundation
import KubbEngine

/// A match the pitch plays itself (PROTOCOL.md section 5c): every app sends what its own
/// people do and is told what came of it, and none of them is the one the others follow.
public struct ServedMatch: Sendable, Equatable {
  /// The throw to go, both sides at once: counted in by the pitch, one count for everybody.
  public struct Togo: Sendable, Equatable {
    public let round: Int
    /// When the swing starts, by the pitch's clock. Nil while somebody is awaited.
    public let at: Int?
    /// The sides whose baton the pitch has and keeps until the others' are in.
    public let held: [String]

    init?(_ node: JSONNode?) {
      guard let node, let round = node["round"]?.int else { return nil }
      self.round = round
      at = node["at"]?.int
      held = node["held"]?.items.compactMap(\.string) ?? []
    }
  }

  public let n: Int
  /// Everybody plays at once, each in a lane: nothing waits its turn.
  public let race: Bool
  public internal(set) var togo: Togo?

  init(n: Int, race: Bool, togo: Togo?) { (self.n, self.race, self.togo) = (n, race, togo) }

  /// The `match` of a `joined` or `state`; nil when its apps play it between them.
  init?(match: JSONNode?) {
    guard let match, match["served"]?.bool == true, let n = match["n"]?.int else { return nil }
    self.init(n: n, race: match["lanes"]?.kind == .object, togo: Togo(match["togo"]))
  }

  /// Taken wherever the match stands when it comes, whatever `seq` it was sent with.
  static func takenAnywhere(_ action: JSONText) -> Bool {
    guard let type = (try? JSONNode.parse(action))?["type"]?.string else { return false }
    return type == "resign" || type.hasPrefix("togo")
  }
}

/// An action sent and not yet answered.
public struct PendingAct: Sendable {
  public let id: String
  /// As it was sent, and as it is sent again after a reconnect.
  public let frame: JS
  var n = 0
  var seq = 0
  /// What this app made of it, to hold the pitch's answer against.
  var h = ""
  var over = false
  var served = false
  var race = false
  var anywhere = false
  var unplayed = false
  var sent = false
  /// The pitch has it and keeps it until the other side's baton is in.
  var held = false
}

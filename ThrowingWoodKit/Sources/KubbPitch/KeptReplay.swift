import Foundation

/// What identifies a finished match on a pitch: its number and, when it has one, its
/// final hash as raw JSON (the engine's `pitch.replayOf`). A pitch that has had a
/// rematch keeps a newer match under the same code.
public struct FinishedMatch: Equatable, Sendable {
  public let n: Int
  public let hash: String?
  public init(n: Int, hash: String?) {
    self.n = n
    self.hash = hash
  }
}

/// The pitch's kept replay as `GET replay` gives it (the web's backend/api/API.md
/// "replay"): its version, the match it is of, and whether the pitch is sealed.
public struct KeptReplay: Equatable, Sendable {
  public let v: Int
  public let n: Int?
  public let hash: String?
  /// The finished match's last snapshot (`snap`), when the replay carries one: a sealed
  /// pitch (a shared match) is shown from it.
  public let snap: String?
  /// The engine the match was played on (`engine`, `pitch.replayOf`'s copy of
  /// `match.engine`), when the replay names one.
  public let engine: String?
  /// A shared match against the computer: the pitch never plays again (API.md "replay").
  public let sealed: Bool
  /// The kept replay as the API sent it (its start or setup, snap, players, log), for the
  /// engine's `names.check({ replay })`: nil only for a stand-in made here.
  public let raw: JSONText?
  public init(
    v: Int, n: Int?, hash: String?, snap: String? = nil, engine: String? = nil, sealed: Bool = false,
    raw: JSONText? = nil
  ) {
    self.raw = raw
    self.sealed = sealed
    self.v = v
    self.n = n
    self.hash = hash
    self.snap = snap
    self.engine = engine
  }

  /// A replay's hash as text: a string as itself, anything else as its JSON.
  public static func hashText(_ node: JSONNode?) -> String? {
    guard let node, !node.isNull else { return nil }
    return node.string ?? node.raw.text
  }

  /// One answer: `{ pitch, v, at, sealed, replay }`. Nil when the pitch keeps none.
  /// Throws for a refusal.
  public static func read(_ reply: JSONNode, pitch code: String) throws -> KeptReplay? {
    if let code = reply["error"]?.string {
      throw PitchError(code, reply["message"]?.string ?? "")
    }
    guard reply["pitch"]?.string == code else { throw PitchError("unexpected-reply") }
    guard let v = reply["v"]?.int, v > 0, let r = reply["replay"], !r.isNull else { return nil }
    return KeptReplay(v: v, n: r["n"]?.int, hash: hashText(r["hash"]), snap: r["snap"]?.string,
      engine: r["engine"]?.string, sealed: reply["sealed"]?.bool == true, raw: r.raw)
  }
}

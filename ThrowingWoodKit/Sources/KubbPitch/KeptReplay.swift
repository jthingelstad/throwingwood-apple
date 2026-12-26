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
  /// The game's own tag, and the emotes sent during it: beside the replay in the answer,
  /// never given to the engine.
  public var tag: String? = nil
  public var emotes: [KeptEmote] = []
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
    return KeptReplay(replay: r, v: v, beside: reply)
  }

  /// The replay itself, and what the answer that carried it says beside it.
  init(replay r: JSONNode, v: Int, beside reply: JSONNode, tag: String? = nil) {
    self.init(
      v: v, n: r["n"]?.int, hash: Self.hashText(r["hash"]), snap: r["snap"]?.string,
      engine: r["engine"]?.string, sealed: reply["sealed"]?.bool == true, raw: r.raw)
    self.tag = tag ?? Tags.read(reply["tag"]?.string)
    emotes = KeptEmote.list(reply["emotes"])
  }
}

/// An emote as the replay's answer keeps it (API.md "replay"): sent `d` ms after action
/// `s` had played (0, the start), by a side or by a watcher.
public struct KeptEmote: Equatable, Sendable {
  public let s: Int, d: Double, by: String?, id: String
  /// A replay waits at most this long for one (the web's `replayCapMs`).
  static let capMs = 3000.0

  /// Seconds to wait for it at a replay's speed.
  public func wait(at speed: Double) -> Double { min(d / max(speed, 0.01), Self.capMs) / 1000 }

  static func list(_ node: JSONNode?) -> [KeptEmote] {
    (node?.items ?? []).compactMap { e in
      guard let s = e["s"]?.int, s >= 0, let id = e["id"]?.string, EmoteCatalog.isId(id) else { return nil }
      let by = e["by"]?.string
      return KeptEmote(s: s, d: max(0, e["d"]?.double ?? 0), by: by == "A" || by == "B" ? by : nil, id: id)
    }
  }
}

/// What the api answers when asked for one game of a pitch to play again.
public enum ReplayAnswer: Equatable, Sendable {
  case kept(KeptReplay)
  /// Past its 28 days: who won, where the api could verify it (a team's name).
  case expired(winner: String?)
  case none

  /// `n`: the game asked for; an answer about another one is none. `variant`: the mode it
  /// was asked in, which the answer must name too.
  public static func read(_ reply: JSONNode, pitch code: String, n: Int, variant: String? = nil) throws -> ReplayAnswer {
    let kept = try KeptReplay.read(reply, pitch: code)
    guard variant == nil || reply["variant"]?.string == variant else { return .none }
    if let kept { return kept.n == n ? .kept(kept) : .none }
    guard reply["expired"]?.bool == true, reply["n"]?.int == n else { return .none }
    let r = reply["result"], side = r?["winner"]?.string
    let name = side == "A" || side == "B" ? r?["teams"]?[side ?? ""]?.string : nil
    return .expired(winner: name.flatMap { $0.isEmpty || $0.count > 80 ? nil : $0 })
  }
}

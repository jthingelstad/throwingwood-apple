import Foundation

// A shared match you do not have to trust (engine 1.5.0; kubb-engine docs/SESSION.md and
// docs/PITCH.md "... you do not have to trust", its docs/CLIENTS.md "1.5 on top";
// docs/ONLINE.md "A match you do not have to trust"). The controller applies every action
// another member sends through the engine's `applyFrom`, makes a match it is offered again
// with `rebuild` instead of taking the snapshot. In a match the pitch plays (engine 4.2 on)
// the pitch has done that checking, and its match is the match.

/// Why a match on the pitch cannot go on here (`PitchController.outOfStep`). The match
/// stays on the last good state, nothing more is sent for it, and the screen says so
/// (`TrustWords`, KubbRenderer).
public struct OutOfStep: Equatable, Sendable {
  public enum Kind: String, Sendable {
    /// The engine refused an action another member sent (`applyFrom`: `refused` says
    /// whether it was the sender, the dial, the computer's throw or the engine's own rule).
    case refused
    /// The action was taken, but the hash after it is not the one its sender sent.
    case differs
    /// The pitch offered a state this member cannot make again from the match's start and
    /// the actions it holds (`rebuild` did not verify it, or it missed actions).
    case unverified
    /// This member joined a running match part way: it holds no log from the start, so it
    /// cannot check it (until the pitch server sends the log with a full resync).
    case partWay
    /// The match's first snapshot is not what its own options make (`rebuild`'s start).
    case start
    /// Its recorded scene is unavailable on the playing engine.
    case scene
  }
  public let kind: Kind
  /// The member whose action it was, when one was (the pitch's `m`).
  public let from: String?
  /// The engine's own words for the refusal (a fixed sentence such as "a throw for the
  /// other side"), never text a member wrote.
  public let why: String?
  /// `applyFrom`'s `refused`: "sender", "dial", "computer" or "engine".
  public let refused: String?
  /// The action's sequence number on the pitch.
  public let seq: Int?

  public init(kind: Kind, from: String? = nil, why: String? = nil, refused: String? = nil, seq: Int? = nil) {
    self.kind = kind
    self.from = from
    self.why = why
    self.refused = refused
    self.seq = seq
  }

  /// One line for the client's diagnostics (a feedback report's state, the logs).
  public var diagnostic: String {
    "out of step: \(kind.rawValue)" + (refused.map { " refused=\($0)" } ?? "")
      + (why.map { " why=\($0)" } ?? "") + (seq.map { " seq=\($0)" } ?? "")
  }
}

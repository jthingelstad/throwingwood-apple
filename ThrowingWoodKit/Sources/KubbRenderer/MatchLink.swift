import Foundation
import KubbPitch

/// SHARE's link card for a finished match (the web's `openShareCard`, its src/ui/cards.js):
/// the match's link with COPY LINK, and BACK. A finished pitch's SHARE opens it, as does a
/// shared match opened by its code, and a match against the bot once its share is answered
/// with a code (ShareCard.swift). The highlight reel the card used to make went in web
/// 3.0.24 (Jamie, 2026-12-14: "We are going to remove reels entirely and just focus on
/// replay on the web. No more making videos."); the card asks nothing of the network.
public struct MatchLink: Equatable, Sendable {
  public let code: String
  /// The match the card was opened for, when known: on a pitch, the card stays open only
  /// while the pitch is still on it (`staysOpen`).
  public let match: FinishedMatch?
  /// What COPY LINK copies: a shared match with a tag goes by its page, `/t/<TAG>` (3.0,
  /// the web's CLIENT.md "Tags"); a pitch's match by the pitch's with its number, `/p/<code>#<n>` (the web's
  /// `linkFor`); anything else by the pitch's own.
  public let link: URL

  public init(code: String, match: FinishedMatch? = nil, tag: String? = nil) {
    self.code = code
    self.match = match
    link = Tags.link(tag) ?? match.map { PitchEndpoints.link(code, game: $0.n) } ?? PitchEndpoints.link(code)
  }

  /// Whether the card stays open as the pitch behind it changes (`OnlinePitch.changed`).
  /// It stays through the pitch's own comings and goings (connecting, reconnecting:
  /// coming back from the background is one), while the room sets up a rematch (the link
  /// is still this match's, and BACK goes to the lobby), and while the pitch is still on
  /// the finished match it is for. It closes when a match starts on the pitch (a player
  /// there may be the next to throw) and when the pitch is gone (unreachable, not found,
  /// full, replaced), so the pitch's own card shows.
  public func staysOpen(on stage: OnlinePitch.Stage, finished: FinishedMatch?) -> Bool {
    switch stage {
    case .connecting, .reconnecting, .lobby: true
    case .match: finished != nil && (match == nil || finished == match)
    case .notFound, .full, .unreachable, .replaced, .sealed, .noGame, .namesRefused, .sceneUnavailable,
      .outOfStep, .kicked, .update, .faded, .elsewhere:
      false
    }
  }
}

/// The link card's words, the web's (`openShareCard`).
public enum LinkWords {
  public static var title: String { gameText("Share this match") }
  public static var copyLink: String { gameText("COPY LINK") }
  public static var copied: String { gameText("Copied the link.") }
  public static var back: String { gameText("BACK") }
}

import Foundation

// Another player (Throwing Wood 2.1.2, the design's Player board; the web's
// src/ui/player-sheet.js): tap a name, see who it is. The words and the parts worked out
// from a card; the sheet is the app's PlayerSheet.swift.

public enum PlayerWords {
  public static let close = "CLOSE"
  public static let view = "VIEW PROFILE"
  public static let done = "DONE"
  public static let kicker = "PLAYER"
  public static let badges = "BADGES"
  /// MUTE HOLLERS (the Hollers board): a person's sheet, this device's alone.
  public static let mute = "MUTE HOLLERS"
  public static let unmute = "UNMUTE HOLLERS"
  public static let muted = "Muted: their hollers stop on your screen only. They are not told."
  public static func team(_ side: String) -> String { "Team \(side)" }
  /// "31 levels of badges", or "No badges yet" (the web's #409).
  public static func levels(_ n: Int) -> String { n > 0 ? "\(n) \(n == 1 ? "level" : "levels") of badges" : "No badges yet" }
  public static func levelsOf(_ n: Int, _ of: Int) -> String { "\(n) of \(of) levels" }
  public static let guest = "Guest · no profile yet"
  public static let plays: [String: String] = [
    "beginner": "Plays like a beginner",
    "club": "Plays like a club player",
    "pro": "Plays like a pro",
  ]
  /// "Open Salty Moss's profile": what a name's button says to VoiceOver.
  public static func openLabel(_ name: String) -> String { "\(name), player" }

  /// "Beach king · Göteborg, Sweden": the avatar's name, then the card's place.
  public static func cardLine(avatar: String?, card: MemberCard) -> String {
    [avatar ?? "", card.place].filter { !$0.isEmpty }.joined(separator: " · ")
  }

  /// "Team B · 31 levels of badges".
  public static func teamLine(side: String?, levels: Int?) -> String {
    [side.map(team), levels.map(Self.levels)].compactMap { $0 }.joined(separator: " · ")
  }

  /// The five highest: level first, then the list's order (the web's `topBadges`).
  public static func top(_ board: BadgeBoard?, _ n: Int = 5) -> [BoardBadge] {
    guard let board else { return [] }
    return board.badges.enumerated().filter { $0.element.level > 0 }
      .sorted { $0.element.level != $1.element.level ? $0.element.level > $1.element.level : $0.offset < $1.offset }
      .prefix(n).map(\.element)
  }
}

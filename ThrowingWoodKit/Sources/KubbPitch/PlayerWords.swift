import Foundation

// Another player (Throwing Wood 2.1.2, the design's Player board; the web's
// src/ui/player-sheet.js): tap a name, see who it is. The words and the parts worked out
// from a card; the sheet is the app's PlayerSheet.swift.

public enum PlayerWords {
  public static var close: String { gameText("CLOSE") }
  public static var view: String { gameText("VIEW PROFILE") }
  public static var done: String { gameText("DONE") }
  public static var kicker: String { gameText("PLAYER") }
  public static var badges: String { gameText("BADGES") }
  public static func team(_ side: String) -> String { gameText("Team \(side)") }
  /// "31 levels of badges", or "No badges yet" (the web's #409).
  public static func levels(_ n: Int) -> String { n > 0 ? gameText("\(n) \(n == 1 ? gameText("level") : gameText("levels")) of badges") : gameText("No badges yet") }
  public static func levelsOf(_ n: Int, _ of: Int) -> String { gameText("\(n) of \(of) levels") }
  public static var guest: String { gameText("Guest · no profile yet") }
  public static var plays: [String: String] {
    [
      "beginner": gameText("Plays like a beginner"),
      "club": gameText("Plays like a club player"),
      "pro": gameText("Plays like a pro"),
    ]
  }
  /// "Open Salty Moss's profile": what a name's button says to VoiceOver.
  public static func openLabel(_ name: String) -> String { gameText("\(name), player") }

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

import Foundation

// The You and Badges tabs' words and numbers (3.1; the web's src/ui/look/you.jsx
// YOU_TAB_TEXT and youNumbers, and src/ui/look/badges.jsx BADGES_TAB_TEXT, badgesOrder
// and tileLine), and Settings' (src/ui/look/settings.jsx SETTINGS_TAB_TEXT).

/// The You tab's words, the web's YOU_TAB_TEXT.
public enum YouTabWords {
  public static let title = "You"
  public static let games = "games"
  public static let won = "won"
  public static let pitches = "pitches"
  /// The badges' strip: "4 BADGES", "1 BADGE", or none yet.
  public static func badges(_ n: Int) -> String { n == 1 ? "1 BADGE" : "\(n) BADGES" }
  public static let noBadges = "NO BADGES YET"
  public static let gamesRow = "Games and replays"
  public static let gamesLine = "Every game you played"
  public static let pitchesRow = "Your pitches"
  public static let noPitches = "None yet"
  public static let settingsRow = "Settings and account"
  public static let settingsLine = "Sound, throw, sign out"
  public static let edit = "EDIT"
  public static let share = "SHARE"
  /// The badges' strip shows this many coins at most (the web's STRIP_COINS; a phone's
  /// strip fits four).
  public static let stripCoins = 6
  /// The pitches the Your pitches row names.
  public static let rowPitches = 2

  /// The three numbers (the web's `youNumbers`): games and won from the badges' own
  /// counters (Played and Winner count every game and every win), pitches the account's
  /// list; nil until the badges are in, and pitches nil until the list is.
  public struct Numbers: Equatable, Sendable {
    public let games, won: String
    public let pitches: String?
  }
  public static func numbers(_ board: BadgeBoard?, pitches: [PitchRecord]?) -> Numbers? {
    guard let board, let played = board.badge("played") else { return nil }
    let games = played.count
    let won = board.badge("winner")?.count ?? 0
    let pct = games > 0 ? "\(Int((100 * Double(min(won, games)) / Double(games)).rounded()))%" : "0%"
    return Numbers(games: count(games), won: pct, pitches: pitches.map { count($0.count) })
  }

  /// The Your pitches row's line: the two pitches played on most, else "None yet".
  public static func pitchesLine(_ list: [PitchRecord]) -> String {
    let named = YouWords.playedMost(list, rowPitches).compactMap(\.name).filter { !$0.isEmpty }
    return named.isEmpty ? noPitches : named.joined(separator: ", ")
  }

  /// "1,340" (the web's `toLocaleString("en-US")`).
  static func count(_ n: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    return f.string(from: NSNumber(value: n)) ?? "\(n)"
  }
}

/// The Badges tab's words, the web's BADGES_TAB_TEXT.
public enum BadgesTabWords {
  public static let title = BadgeWords.title
  /// Beside the title: "4 of 27".
  public static func count(_ n: Int, of: Int) -> String { "\(n) of \(of)" }
  /// The Next card's head: "Next: Win streak · Beginner".
  public static func next(_ name: String, _ level: String?) -> String {
    level.map { "Next: \(name) · \($0)" } ?? "Next: \(name)"
  }
}

extension BadgeBoard {
  /// The badges had (with a level).
  public var had: Int { badges.filter { $0.level > 0 }.count }

  /// The badges with a level still to reach, nearest first: three-level badges before
  /// one-level ones, then the way's percentage, then the list's order (the web's `nextUp`).
  public func nextUp() -> [BoardBadge] {
    let rows = badges.enumerated().filter { $0.element.level < $0.element.steps.count }
      .map { (b: $0.element, i: $0.offset, pct: BadgeBoard.progress($0.element).pct) }
    return rows.sorted { x, y in
      let xm = x.b.steps.count > 1, ym = y.b.steps.count > 1
      if xm != ym { return xm }
      if x.pct != y.pct { return x.pct > y.pct }
      return x.i < y.i
    }
    .map(\.b)
  }

  /// The Badges tab's grid (the web's `badgesOrder`): had, newest first; then nearest
  /// their next level; then the rest in the list's order.
  public func tabOrder() -> [BoardBadge] {
    var seen = Set<String>()
    var out: [BoardBadge] = []
    for b in newest(badges.count) + nextUp() + badges where !seen.contains(b.id) {
      seen.insert(b.id)
      out.append(b)
    }
    return out
  }

  /// What a tile says under its name (the web's `tileLine`): its level when had, and the
  /// way to the next while there is one ("Club · 25 of 75"); the way while begun
  /// ("2 of 3"); else "Not yet".
  public static func tileLine(_ b: BoardBadge) -> String {
    let p = progress(b)
    let at: Int? = p.next.flatMap { n in b.steps.firstIndex(of: n) }.flatMap { $0 < b.levels.count ? b.levels[$0] : nil }
    let way = b.steps.count > 1 && b.count > 0 ? at.map { "\(b.count) of \($0)" } : nil
    if b.level > 0 {
      let word = BadgeWords.level(b)
      guard b.steps.count > 1, let way else { return word }
      return "\(word) · \(way)"
    }
    return way ?? BadgeWords.notYet
  }

  /// The Next card's level word: the next level's name, nil for a one-level badge's.
  public static func nextLevel(_ b: BoardBadge) -> String? {
    guard b.steps.count > 1, let next = progress(b).next else { return nil }
    return Badges.levelNames[next] ?? next
  }
}

/// Settings' words over the tabs (the web's SETTINGS_TAB_TEXT).
public enum SettingsTabWords {
  public static let title = "Settings"
  public static let back = "Back"
  public static let device = "This device"
  public static let games = "Your games"
  public static let account = "Account"
  public static let sound = "Sound"
  public static let haptics = "Haptics"
  public static let appIcon = "App icon"
  public static let `throw` = "Throw"
  public static let signedInAs = "Signed in as"
  public static let newsletter = "Newsletter"
  public static let download = "Download my data"
  public static let signOut = "SIGN OUT"
  public static let everywhere = "EVERYWHERE"
  public static let everywhereLabel = "SIGN OUT EVERYWHERE"
  public static let remove = "DELETE ACCOUNT"
  public static let on = "On"
  public static let off = "Off"
}

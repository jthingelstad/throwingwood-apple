import Foundation

// The You and Badges tabs' words and numbers (3.1; the web's src/ui/look/you.jsx
// YOU_TAB_TEXT and youNumbers, and src/ui/look/badges.jsx BADGES_TAB_TEXT, badgesOrder
// and tileLine), and Settings' (src/ui/look/settings.jsx SETTINGS_TAB_TEXT).

/// The You tab's words, the web's YOU_TAB_TEXT.
public enum YouTabWords {
  public static var title: String { gameText("You") }
  public static var games: String { gameText("games") }
  public static var won: String { gameText("won") }
  public static var pitches: String { gameText("pitches") }
  /// The badges' strip: "4 BADGES", "1 BADGE", or none yet.
  public static func badges(_ n: Int) -> String { n == 1 ? gameText("1 BADGE") : gameText("\(n) BADGES") }
  public static var noBadges: String { gameText("NO BADGES YET") }
  public static var gamesRow: String { gameText("Games and replays") }
  public static var gamesLine: String { gameText("Every game you played") }
  public static var pitchesRow: String { gameText("Your pitches") }
  public static var noPitches: String { gameText("None yet") }
  public static var settingsRow: String { gameText("Settings and account") }
  public static var settingsLine: String { gameText("Sound, throw, sign out") }
  public static var edit: String { gameText("EDIT") }
  public static var share: String { gameText("SHARE") }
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

  /// The Your pitches row's line: the two pitches played on most, one with no name by its
  /// tag (the web's `pitchTitle`), else "None yet".
  public static func pitchesLine(_ list: [PitchRecord]) -> String {
    let named = YouWords.playedMost(list, rowPitches).map { p in
      [p.name, p.tag].compactMap { $0 }.first { !$0.isEmpty } ?? PickWords.aPitch
    }
    return named.isEmpty ? noPitches : named.joined(separator: ", ")
  }

  /// "1,340" (the web's `toLocaleString("en-US")`).
  static func count(_ n: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = ScreenWords.shared.locale(english: "en_US")
    return f.string(from: NSNumber(value: n)) ?? "\(n)"
  }
}

/// The Badges tab's words, the web's BADGES_TAB_TEXT.
public enum BadgesTabWords {
  public static var title: String { BadgeWords.title }
  /// Beside the title: "4 of 27".
  public static func count(_ n: Int, of: Int) -> String { gameText("\(n) of \(of)") }
  /// The Next card's head: "Next: Win streak · Beginner".
  public static func next(_ name: String, _ level: String?) -> String {
    level.map { gameText("Next: \(name) · \($0)") } ?? gameText("Next: \(name)")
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
    if b.best { return b.level > 0 ? "\(BadgeWords.level(b)) · \(b.bestLine)" : b.bestLine }
    let p = progress(b)
    let at: Int? = p.next.flatMap { n in b.steps.firstIndex(of: n) }.flatMap { $0 < b.levels.count ? b.levels[$0] : nil }
    let way = b.steps.count > 1 && b.count > 0 ? at.map { gameText("\(b.count) of \($0)") } : nil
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
  public static var title: String { gameText("Settings") }
  public static var back: String { gameText("Back") }
  public static var device: String { gameText("This device") }
  public static var games: String { gameText("Your games") }
  public static var account: String { gameText("Account") }
  public static var sound: String { gameText("Sound") }
  public static var haptics: String { gameText("Haptics") }
  public static var appIcon: String { gameText("App icon") }
  public static var `throw`: String { gameText("Throw", sense: "heading") }
  public static var signedInAs: String { gameText("Signed in as") }
  public static var newsletter: String { gameText("Newsletter") }
  public static var hideBackyard: String { gameText("Hide my Backyard") }
  public static var hideBackyardNote: String { gameText("When it is hidden, only people with the link can come.") }
  public static var download: String { gameText("Download my data") }
  public static var signOut: String { gameText("SIGN OUT") }
  public static var everywhere: String { gameText("EVERYWHERE") }
  public static var everywhereLabel: String { gameText("SIGN OUT EVERYWHERE") }
  public static var remove: String { gameText("DELETE ACCOUNT") }
  public static var on: String { gameText("On") }
  public static var off: String { gameText("Off") }
}

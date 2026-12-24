import Foundation

// The game's tabs (3.1; the web's src/ui/look/shell.jsx and bars.jsx, docs/CLIENT.md "The
// tabs"; Jamie, 2026-12-14: "Just build it for everyone."). The home is five tabs:
// Pitches, Locker, PLAY, Badges and You, signed in; Pitches and PLAY otherwise. PLAY is
// the first tab: a hello, the Backyard card, the day's chip line and the ways more to
// play. The words and the rules are the web's; the views are the app's (HomeShell.swift).

/// One of the home's tabs, in the bar's order (the web's `TAB_IDS`).
public enum HomeTab: String, CaseIterable, Sendable, Hashable {
  case pitches, locker, play, badges, you
  /// In Pitches' place while a game mode is picked.
  case games
}

/// Who the bars show (the web's `who.state`): not heard yet (or accounts off), signed
/// out, signed in with a profile, or signed in with no profile yet.
public enum HomeWho: String, Sendable, Equatable {
  case unknown, out, signedIn = "in", noCard = "no-card"

  public var signedIn: Bool { self == .signedIn || self == .noCard }
}

public enum HomeTabs {
  /// The tabs a player has (the web's `tabsFor`, less what its switches keep off, the
  /// web's `tabsNow`): all five signed in, Pitches and PLAY otherwise. Badges goes with
  /// its switch; the Locker with badges, the chips shown and emotes (or the preview).
  /// `games`: a mode is picked and open.
  public static func tabs(_ who: HomeWho, badges: Bool = true, locker: Bool = true, games: Bool = false) -> [HomeTab] {
    let first = games ? HomeTab.games : .pitches
    guard who.signedIn else { return [first, .play] }
    return [first, .locker, .play, .badges, .you].filter { tab in
      switch tab {
      case .badges: badges
      case .locker: badges && locker
      default: true
      }
    }
  }

  /// The tab shown: the one asked for while the player has it, else PLAY (signed out
  /// from the You tab, a switch turned off).
  public static func shown(_ asked: HomeTab, in tabs: [HomeTab]) -> HomeTab {
    if tabs.contains(asked) { return asked }
    // Pitches and Games are one place
    return asked == .pitches || asked == .games ? tabs.first { $0 == .pitches || $0 == .games } ?? .play : .play
  }

  /// The line under the Backyard's PLAY (the web's `chipLine`): a guest is asked to sign
  /// in; signed in, today's chip games left; nothing while it is not known.
  public static func chipLine(_ who: HomeWho, paid: Int?, of: Int?) -> String? {
    if who == .out { return PlayWords.signIn }
    guard let of, of > 0 else { return nil }
    let left = max(0, of - (paid ?? 0))
    return left > 0 ? PlayWords.chipsLeft(left) : PlayWords.chipsDone
  }

  /// A balance as the pill says it (the web's `chipsWords`): "1,240".
  public static func chipsWords(_ n: Int) -> String {
    let f = NumberFormatter()
    f.locale = ScreenWords.shared.locale(english: "en_US")
    f.numberStyle = .decimal
    return f.string(from: NSNumber(value: n)) ?? String(n)
  }

  /// A window as wide as the web's `WIDE_QUERY` ("(min-width: 1100px) and (min-height:
  /// 600px)"): one bar at the top carries the tabs, and a page is one paper panel.
  public static func wide(width: Double, height: Double) -> Bool { width >= 1100 && height >= 600 }
}

/// The bars' words (the web's `BAR_TEXT`).
public enum BarWords {
  public static func tab(_ tab: HomeTab) -> String {
    switch tab {
    case .pitches: gameText("Pitches")
    case .locker: gameText("Locker")
    case .play: gameText("PLAY")
    case .badges: gameText("Badges")
    case .you: gameText("You")
    case .games: gameText("Games")
    }
  }
  /// Drawn in capitals (SIGN IN); the words are the head's, as Settings says them.
  public static var signIn: String { gameText("Sign in") }
  public static var settings: String { gameText("Settings") }
  public static let logo = "Throwing Wood"
  public static var main: String { gameText("Main") }
  public static func chips(_ n: Int) -> String { gameText("\(HomeTabs.chipsWords(n)) chips. Open the Locker") }
  /// Emotes off: the balance alone, with no Locker to open (the web's chipsOnly; Jamie,
  /// 2026-12-15).
  public static func chipsOnly(_ n: Int) -> String { gameText("\(HomeTabs.chipsWords(n)) chips") }
  public static func youLabel(_ name: String) -> String { gameText("\(name). Your profile") }
  public static var makeProfile: String { gameText("Make your profile") }
}

/// PLAY's words (the web's `PLAY_TEXT`).
public enum PlayWords {
  public static func hello(_ name: String?) -> String {
    if let name, !name.isEmpty { return gameText("Back for more, \(name)?") }
    return gameText("Hej! Want a game?")
  }
  public static var backyard: String { gameText("Backyard") }
  public static var change: String { gameText("CHANGE") }
  public static var changeLabel: String { gameText("Change the Backyard's game") }
  public static var play: String { gameText("PLAY") }
  public static var playLabel: String { gameText("Play the Backyard") }
  public static func chipsLeft(_ n: Int) -> String { n == 1 ? gameText("1 more chip game today") : gameText("\(n) more chip games today") }
  public static var chipsDone: String { gameText("No more chip games today") }
  public static var signIn: String { gameText("Sign in to earn chips and badges") }
  public static var friend: String { gameText("Play a friend") }
  public static var friendLine: String { gameText("Make a pitch, send the link") }
  public static var practice: String { gameText("Practice") }
  public static var practiceLine: String { gameText("Throw at the King alone") }
  public static var watch: String { gameText("Watch bots") }
  public static var watchLine: String { gameText("Sit back and watch a match") }
  public static var more: String { gameText("More ways to play") }
}

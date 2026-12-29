import Foundation

// The Apple TV as a kubb kiosk (docs/TVOS.md "Attract mode"; the owner, 2026-12-02: "you
// could imagine like a kubb kiosk sitting there that you can just come up and start playing
// a game as you wish"). Its clocks and decisions, apart from any screen, so each can be held
// by a test with a clock of its own: every function here takes `now`, seconds on any
// monotonic clock (the app's is the system's uptime).
//
// - `KioskIdle`: the start screen's buttons fade after a while with no press on the remote.
// - `KioskPitchKeeper`: one pitch kept open behind the code on the start screen, made again
//   when it dies, never in a tight loop.
// - `KioskWatch`: a pitch everyone has left goes back to the start screen.

/// Every kiosk number in one place.
public enum KioskTune {
  /// s with no press on the remote before the start screen's buttons fade: long enough to
  /// find a phone and scan the big code.
  public static let idle = 60.0
  /// s the menu takes to fade out or in (none under Reduce Motion).
  public static let fade = 0.8
  /// s with no player connected before the start screen. A locked phone is off its pitch, so
  /// a game waits a good while, and its winner card less; a lobby's code goes back on the
  /// start screen, so it need not wait.
  public static let emptyMatch = 900.0, emptyOver = 300.0, emptyLobby = 15.0
  /// s this display's own connection to a pitch may be lost before it gives up.
  public static let lostFor = 120.0
  /// The screensaver's words move this many points every `driftEvery` s, so nothing stands
  /// on one spot of the panel for hours.
  public static let driftEvery = 180.0
  public static let drift: [(x: Double, y: Double)] = [(0, 0), (6, -4), (-5, 5), (3, 6), (-6, -3), (2, -6), (-3, 2)]
  /// The kiosk pitch: at least `minGap` s between two new pitches; after a pitch that
  /// died, the next waits the next step of `backoff`; a pitch live for `settled` s
  /// clears the steps. A pitch still connecting, or reconnecting, after `patience` s is
  /// given up. A pitch the server refuses for an old build (`update`) waits `refusedWait`.
  public static let minGap = 15.0
  public static let backoff: [Double] = [15, 30, 60, 120, 300]
  public static let settled = 60.0
  public static let patience = 60.0
  public static let refusedWait = 1800.0

  /// The screensaver's offset now (points).
  public static func driftAt(_ now: Double) -> (x: Double, y: Double) {
    drift[Int(max(0, now) / driftEvery) % drift.count]
  }
}

/// What stands in front on the start screen.
public enum KioskFront: Equatable, Sendable {
  case menu
  /// A mode's own screen (Baseball, Speed or Power), or the lesson.
  case mode

  /// The waiting pitch stays joined. Not behind a mode: someone who scanned its code would
  /// start a match this TV does not show.
  public var keepsPitch: Bool { self != .mode }
  /// The TV may not sleep. `kiosk`: "Stay on as a kiosk".
  public func awake(kiosk: Bool) -> Bool { self != .menu || kiosk }
}

/// The start menu's idle clock: it is shown until `KioskTune.idle` s pass with no press.
public struct KioskIdle: Equatable, Sendable {
  public private(set) var lastInput: Double
  public init(now: Double) { lastInput = now }
  /// A press on the remote.
  public mutating func input(_ now: Double) { lastInput = max(lastInput, now) }
  /// The menu has waited long enough with no press: it fades.
  public func idle(_ now: Double, after: Double = KioskTune.idle) -> Bool { now - lastInput >= after }
  /// The same with something in front of the menu: that is no idle menu, and the wait
  /// starts again when it has gone.
  public mutating func idle(_ now: Double, behind front: KioskFront) -> Bool {
    guard front == .menu else { input(now); return false }
    return idle(now)
  }
}

/// Keeps one pitch for the code on the start screen. Tell it what the pitch is
/// doing now (`Health`) each tick; it answers what to do. It never asks for a new pitch
/// sooner than `KioskTune.minGap` s after the last, and after a pitch that died it backs
/// off (`KioskTune.backoff`), so a server that refuses or is gone is asked at most every
/// five minutes, far under the pitch server's 30 new pitches a minute an address.
public struct KioskPitchKeeper: Equatable, Sendable {
  public enum Health: Equatable, Sendable {
    /// There is no kiosk pitch.
    case none
    /// Joining it for the first time.
    case starting
    /// Joined: its code may be shown.
    case live
    /// It was live and its connection is being made again .
    case waiting
    /// Gone for good (not found, taken over, refused): another is needed.
    case dead
    /// The pitch server takes a newer build than this one.
    case refused
  }
  public enum Action: Equatable, Sendable {
    case none
    /// Make a fresh pitch and join it.
    case make
    /// Let the pitch go (leave it); a new one follows when it is due.
    case drop
  }

  /// When each pitch was asked for (the tests count them).
  public private(set) var made: [Double] = []
  public private(set) var failures = 0
  /// The earliest the next pitch may be made.
  public private(set) var nextAt = 0.0
  private var liveSince: Double?
  private var troubleSince: Double?

  public init() {}

  /// The code may be shown: only while the pitch is live.
  public static func shows(_ h: Health) -> Bool { h == .live }

  public mutating func step(_ health: Health, now: Double) -> Action {
    switch health {
    case .none:
      liveSince = nil
      troubleSince = nil
      guard now >= nextAt else { return .none }
      made.append(now)
      nextAt = now + KioskTune.minGap
      return .make
    case .live:
      troubleSince = nil
      let since = liveSince ?? now
      liveSince = since
      if now - since >= KioskTune.settled { failures = 0 }
      return .none
    case .starting, .waiting:
      liveSince = nil
      let since = troubleSince ?? now
      troubleSince = since
      guard now - since >= KioskTune.patience else { return .none }
      return fail(now)
    case .dead:
      return fail(now)
    case .refused:
      troubleSince = nil
      liveSince = nil
      nextAt = max(nextAt, now + KioskTune.refusedWait)
      return .drop
    }
  }

  /// The api would not make the pitch (3.0's Quick Pitch): the next waits as after one
  /// that died.
  public mutating func makeFailed(now: Double) { _ = fail(now) }

  /// TRY AGAIN: the wait is over now, but for the gap every two pitches keep.
  public mutating func tryNow(now: Double) {
    nextAt = min(nextAt, max(now, (made.last ?? -.infinity) + KioskTune.minGap))
  }

  private mutating func fail(_ now: Double) -> Action {
    troubleSince = nil
    liveSince = nil
    let wait = KioskTune.backoff[min(failures, KioskTune.backoff.count - 1)]
    failures += 1
    nextAt = max(nextAt, now + wait)
    return .drop
  }
}

/// A pitch on screen: when it goes back to the start.
public struct KioskWatch: Equatable, Sendable {
  public enum Stage: Equatable, Sendable {
    case lobby, match
    /// The winner card.
    case over
    /// This display's connection is being made again.
    case lost
    /// The pitch has ended for this display (not found, refused).
    case gone

    var empty: Double {
      switch self {
      case .match: KioskTune.emptyMatch
      case .over: KioskTune.emptyOver
      default: KioskTune.emptyLobby
      }
    }
  }
  private var emptySince: Double?
  private var lostSince: Double?

  public init() {}

  /// A press on the remote: someone is here, so an empty pitch waits again from now.
  public mutating func input(_ now: Double) {
    if emptySince != nil { emptySince = now }
  }

  /// Seconds left before the start screen, while nobody is on the pitch.
  public func left(_ now: Double, stage: Stage) -> Int? {
    emptySince.map { max(0, Int(($0 + stage.empty - now).rounded(.up))) }
  }

  /// True when the display should go back to the start now. `people`: the players connected.
  public mutating func update(_ now: Double, stage: Stage, people: Int) -> Bool {
    if stage == .gone { return true }
    if stage == .lost {
      let since = lostSince ?? now
      lostSince = since
      return now - since >= KioskTune.lostFor
    }
    lostSince = nil
    guard people == 0 else { emptySince = nil; return false }
    let since = emptySince ?? now
    emptySince = since
    return now - since >= stage.empty
  }
}

import Foundation

// The Apple TV as a kubb kiosk (docs/TVOS.md "Attract mode"; the owner, 2026-12-02: "you
// could imagine like a kubb kiosk sitting there that you can just come up and start playing
// a game as you wish"). Its clocks and decisions, apart from any screen, so each can be held
// by a test with a clock of its own: every function here takes `now`, seconds on any
// monotonic clock (the app's is the system's uptime).
//
// - `KioskIdle`: the start menu fades after a while with no press on the remote.
// - `KioskPitchKeeper`: one invite-only pitch kept open behind the screensaver's QR code,
//   made again when it dies, never in a tight loop.
// - `KioskCountdown`: someone scanned and took a side, nobody holds the remote: the match
//   starts by itself.
// - `KioskWatch`: a kiosk pitch that everyone has left, or whose winner card nobody acts
//   on, goes back to the screensaver.

/// Every kiosk number in one place.
public enum KioskTune {
  /// s with no press on the remote before the start menu fades to the screensaver.
  public static let idle = 20.0
  /// s the menu takes to fade out or in (none under Reduce Motion).
  public static let fade = 0.8
  /// s from someone taking a side to the match starting by itself.
  public static let countdown = 20.0
  /// ... on a pitch that has played a match here already (back in its lobby).
  public static let rematchCountdown = 30.0
  /// s on the winner card with nobody pressing anything before the screensaver.
  public static let winnerWait = 60.0
  /// s with no person connected before the screensaver: mid-match (people come back from
  /// a phone call or a lock screen), and anywhere else (the lobby, the winner card).
  public static let emptyMatch = 120.0, emptyLobby = 15.0
  /// s the TV's own connection may be lost in a kiosk session before it gives up.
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
  /// The sign-in card, while its code waits for a phone.
  case signIn
  /// A mode's own screen (Baseball, Speed or Power), or the lesson.
  case mode

  /// The screensaver's pitch stays joined. Not behind a mode: someone who scanned its code
  /// would start a match this TV does not show.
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

/// Keeps one invite-only pitch for the screensaver's QR code. Tell it what the pitch is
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
    /// In its lobby, this TV its host: its code may be shown.
    case live
    /// It was live and its connection is being made again (or its host is away).
    case waiting
    /// Gone for good (not found, taken over, refused): another is needed.
    case dead
    /// The pitch server takes a newer build than this one.
    case refused
  }
  public enum Action: Equatable, Sendable {
    case none
    /// Make a fresh pitch and join it as its host.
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

  private mutating func fail(_ now: Double) -> Action {
    troubleSince = nil
    liveSince = nil
    let wait = KioskTune.backoff[min(failures, KioskTune.backoff.count - 1)]
    failures += 1
    nextAt = max(nextAt, now + wait)
    return .drop
  }
}

/// The kiosk lobby's countdown: from the first person on a side, `length` s, begun again
/// whenever the lineup changes (someone joins, changes side, leaves, a computer player is
/// added), held while anyone on a side is away, and gone while nobody is on a side. It
/// fires once the time is up and START would be taken.
public struct KioskCountdown: Equatable, Sendable {
  /// Who would play: each side's people (their member ids, connected) and computer seats,
  /// and how many people on a side are away.
  public struct Lineup: Equatable, Sendable {
    public var people: [String: [String]]
    public var seats: [String: [String]]
    public var away: Int
    public init(people: [String: [String]], seats: [String: [String]] = [:], away: Int = 0) {
      self.people = people.mapValues { $0.sorted() }
      self.seats = seats
      self.away = away
    }
    public var anyone: Bool { people.values.contains { !$0.isEmpty } }
  }

  public private(set) var deadline: Double?
  private var lineup: Lineup?
  private var fired = false

  public init() {}

  /// The countdown on for `lineup` now. True once, when the match should start.
  public mutating func update(_ now: Double, lineup next: Lineup?, startable: Bool, length: Double) -> Bool {
    guard let next, next.anyone, next.away == 0 else {
      deadline = nil
      lineup = next
      fired = false
      return false
    }
    if next != lineup || deadline == nil && !fired {
      lineup = next
      deadline = now + length
      fired = false
    }
    guard let d = deadline, now >= d, startable, !fired else { return false }
    fired = true
    deadline = nil
    return true
  }

  /// Whole seconds left (rounded up), or nil with no countdown on; 0 while a finished
  /// countdown waits for START to be taken.
  public func left(_ now: Double) -> Int? {
    guard let d = deadline else { return nil }
    return max(0, Int((d - now).rounded(.up)))
  }
}

/// A pitch the screensaver let someone into: when it goes back to the screensaver.
public struct KioskWatch: Equatable, Sendable {
  public enum Stage: Equatable, Sendable {
    case lobby, match
    /// The winner card.
    case over
    /// This TV's connection is being made again.
    case lost
    /// The pitch has ended for this TV (not found, taken off, refused).
    case gone
  }
  private var emptySince: Double?
  private var overSince: Double?
  private var lostSince: Double?

  public init() {}

  /// A press on the remote: someone is at the TV, so the winner card and an empty room
  /// wait again from now.
  public mutating func input(_ now: Double) {
    if overSince != nil { overSince = now }
    if emptySince != nil { emptySince = now }
  }

  /// Seconds left before the screensaver comes back, when it is counting (for the line
  /// that says so); nil while it is not.
  public func left(_ now: Double, stage: Stage) -> Int? {
    var ends: [Double] = []
    if let e = emptySince { ends.append(e + (stage == .match ? KioskTune.emptyMatch : KioskTune.emptyLobby)) }
    if let o = overSince { ends.append(o + KioskTune.winnerWait) }
    guard let end = ends.min() else { return nil }
    return max(0, Int((end - now).rounded(.up)))
  }

  /// True when the TV should go back to the screensaver now. `people`: the persons
  /// connected to the pitch other than this TV (watchers not counted).
  public mutating func update(_ now: Double, stage: Stage, people: Int) -> Bool {
    if stage == .gone { return true }
    if stage == .lost {
      let since = lostSince ?? now
      lostSince = since
      return now - since >= KioskTune.lostFor
    }
    lostSince = nil
    if people == 0 {
      let since = emptySince ?? now
      emptySince = since
      let wait = stage == .match ? KioskTune.emptyMatch : KioskTune.emptyLobby
      if now - since >= wait { return true }
    } else {
      emptySince = nil
    }
    if stage == .over {
      let since = overSince ?? now
      overSince = since
      if now - since >= KioskTune.winnerWait { return true }
    } else {
      overSince = nil
    }
    return false
  }
}

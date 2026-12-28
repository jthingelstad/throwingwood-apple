import Foundation
import KubbEngine
import KubbPitch
import Observation

/// Installation-wide, independent of account, named pitches and game ids.
/// A let-down or do-over never advances the number of live batons.
@Observable @MainActor public final class HandMilestones {
  public static let shared = HandMilestones()
  /// A match finished here with the hand, or a throw made before 4.0: the modes are open on
  /// Home from then on (`ModeAccess.returning`). A throw or a lesson of 4.0's is not enough.
  public private(set) var played: Bool
  private let defaults: UserDefaults
  private let count: (CountedAction) -> Void
  public init(defaults: UserDefaults = .standard, count: @escaping (CountedAction) -> Void = {
    AppCounter.shared.count(.action($0))
  }) {
    self.defaults = defaults
    self.count = count
    played = defaults.bool(forKey: "pitch.handFinished") || defaults.integer(forKey: "pitch.throwsMade") > 0
  }

  public var taught: Bool { defaults.bool(forKey: HandGame.learned) }
  /// The lesson opens by itself only before a new player's first game on their own or first
  /// practice (the web's `newPlayer`; Jamie, 2026-12-27): never for a device that has thrown
  /// or finished a game or an account with games (`ModeAccess.finished`), and never on the
  /// way to a pitch. HOW TO THROW opens it for anybody.
  public var newPlayer: Bool { Self.newPlayer(defaults) }
  static func newPlayer(_ defaults: UserDefaults) -> Bool {
    !["pitch.handFinished", "pitch.handStarted", "pitch.finishedGame", HandGame.learned].contains { defaults.bool(forKey: $0) }
      && defaults.integer(forKey: "pitch.throwsMade") == 0
  }

  /// Nobody has thrown on this device (the web's `firstVisit`). A lesson alone leaves it so.
  /// A 3.x pitch's throws are counted elsewhere, so their count is read each time.
  public var firstVisit: Bool {
    !played && !defaults.bool(forKey: "pitch.handStarted") && defaults.integer(forKey: "pitch.throwsMade") == 0
  }

  public func lesson(skipped: Bool) {
    guard !taught else { return }
    defaults.set(true, forKey: HandGame.learned)
    count(skipped ? .handLessonSkip : .handLessonDone)
  }

  // Reserve this throw's place at release, even if playback is interrupted.
  func released() -> Int? {
    if !defaults.bool(forKey: "pitch.handStarted") {
      defaults.set(true, forKey: "pitch.handStarted")
      count(.handStarted)
    }
    let key = "pitch.handBatons"
    let n = defaults.integer(forKey: key) + 1
    guard n <= 12 else { return nil }
    defaults.set(n, forKey: key)
    return n
  }

  func landed(_ n: Int, result: ThrowResult?) {
    guard result?.legal == true, (result?.down ?? 0) > 0,
      !defaults.bool(forKey: "pitch.firstHit") else { return }
    defaults.set(true, forKey: "pitch.firstHit")
    defaults.set(12, forKey: "pitch.handBatons")
    count(n == 1 ? .handHit1 : n <= 3 ? .handHit3 : n <= 6 ? .handHit6 : .handHit12)
  }

  public func finished() {
    played = true
    guard !defaults.bool(forKey: "pitch.handFinished") else { return }
    defaults.set(true, forKey: "pitch.handFinished")
    count(.handGameFinished)
  }
}

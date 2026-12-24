import Foundation
import KubbPitch
import Observation

/// Installation-wide, independent of account, named pitches and game ids.
/// A let-down or do-over never advances the number of live batons.
@Observable @MainActor public final class HandMilestones {
  public static let shared = HandMilestones()
  /// A throw made here, a lesson finished or a match: Home shows the modes from then on
  /// (`ModeAccess.returning`). The 3.x throws count.
  public private(set) var begun: Bool
  private let defaults: UserDefaults
  private let count: (CountedAction) -> Void
  public init(defaults: UserDefaults = .standard, count: @escaping (CountedAction) -> Void = {
    AppCounter.shared.count(.action($0))
  }) {
    self.defaults = defaults
    self.count = count
    begun = ["pitch.handBegun", "pitch.handStarted", "pitch.handFinished"].contains { defaults.bool(forKey: $0) }
      || defaults.integer(forKey: "pitch.throwsMade") > 0
  }

  public var taught: Bool { defaults.bool(forKey: HandGame.learned) }
  public func shouldGuidePitch(creating: Bool, minor: String?) -> Bool {
    creating && minor == "4.1" && !taught
  }

  private func begin() {
    guard !begun else { return }
    begun = true
    defaults.set(true, forKey: "pitch.handBegun")
  }

  public func lesson(skipped: Bool) {
    if !skipped { begin() }
    guard !taught else { return }
    defaults.set(true, forKey: HandGame.learned)
    count(skipped ? .handLessonSkip : .handLessonDone)
  }

  // Reserve this throw's place at release, even if playback is interrupted.
  func released() -> Int? {
    begin()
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
    begin()
    guard !defaults.bool(forKey: "pitch.handFinished") else { return }
    defaults.set(true, forKey: "pitch.handFinished")
    count(.handGameFinished)
  }
}

import Foundation
import KubbPitch

/// Installation-wide, independent of account, named pitches and game ids.
/// A let-down or do-over never advances the number of live batons.
@MainActor public final class HandMilestones {
  public static let shared = HandMilestones()
  private let defaults: UserDefaults
  private let count: (CountedAction) -> Void
  public init(defaults: UserDefaults = .standard, count: @escaping (CountedAction) -> Void = {
    AppCounter.shared.count(.action($0))
  }) {
    self.defaults = defaults
    self.count = count
  }

  public var taught: Bool { defaults.bool(forKey: HandGame.learned) }
  public func shouldGuidePitch(creating: Bool, minor: String?) -> Bool {
    creating && minor == "4.1" && !taught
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
    guard !defaults.bool(forKey: "pitch.handFinished") else { return }
    defaults.set(true, forKey: "pitch.handFinished")
    count(.handGameFinished)
  }
}

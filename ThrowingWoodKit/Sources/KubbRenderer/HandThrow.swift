import Foundation

/// The planned marks and displayed bands from dial.timing. Both can differ from
/// the ordinary dial. Difficulty, assistance and launching belong to the engine.
public struct HandTiming: Decodable, Equatable, Sendable {
  public let back, stop, descent, sweep: Double
  public let powerLo, powerHi, releaseLo, releaseHi: Double

  init(back: Double, stop: Double, descent: Double, sweep: Double, powerLo: Double, powerHi: Double, releaseLo: Double, releaseHi: Double) {
    (self.back, self.stop, self.descent, self.sweep) = (back, stop, descent, sweep)
    (self.powerLo, self.powerHi, self.releaseLo, self.releaseHi) = (powerLo, powerHi, releaseLo, releaseHi)
  }

  /// A 3.x stroke's marks for the drawn hand: that engine's own dial has the bands, the
  /// stroke its speeds. Nil when the dial has no bands.
  init?(_ dial: DialState, _ stroke: TimedThrow) {
    guard let plan = dial.plannedTimed, let pl = dial.powerLo, let ph = dial.powerHi, let rl = dial.releaseLo, let rh = dial.releaseHi
    else { return nil }
    self.init(back: plan.back, stop: plan.stop, descent: stroke.descent, sweep: stroke.sweep,
              powerLo: pl, powerHi: ph, releaseLo: rl, releaseHi: rh)
  }
}

/// One aim, from THROW until a measured release or an interruption. Keep this
/// value while retrying a let-down. Replace it if the aim or turn changes.
/// All input times are seconds on the same monotonic clock as UITouch.timestamp.
public struct HandThrow: Sendable, Equatable {
  public struct Hand: Codable, Equatable, Sendable {
    public let back, stop: Double
    public init(back: Double, stop: Double) { self.back = back; self.stop = stop }
  }

  public enum Button: CaseIterable, Sendable {
    case touch, primaryClick, space, enter, controllerA, rightTrigger
    case remoteSelect, remoteDirection
  }

  public enum Event: Equatable, Sendable {
    case started, swinging
    case letDown(Miss)
    /// Submit exactly once as the frame's hand. Never synthesize touch samples.
    case release(Hand)
  }

  public enum Miss: String, Sendable { case start, soon, missedPower, missedRelease }
  public enum Step: String, Sendable { case `throw`, power, release }

  public struct Frame: Sendable {
    public let timing: HandTiming
    public let step: Step
    public let arm: Double
    /// The backswing POWER set, 0 before it.
    public let back: Double
    public let guided: Bool
    public let atMark: Bool
    /// The white POWER mark is drawn (the timing check has only the gold).
    public var showsPower = true
  }

  public let timing: HandTiming
  public let guided: Bool
  public let lag: TimeInterval
  private let minimum: Double
  private var held = Set<Button>()
  private var began: TimeInterval = 0
  private var back: Double = 0
  private var retryAt: TimeInterval?
  public private(set) var step: Step? = .throw

  public var aimLocked: Bool { step == .power || step == .release }

  public init?(dial: DialState, guided: Bool = false, lag: TimeInterval = 0) {
    guard let timing = dial.timing else { return nil }
    self.init(timing: timing, deadDeg: dial.deadDeg, guided: guided, lag: lag)
  }

  init?(timing: HandTiming, deadDeg: Double, guided: Bool = false, lag: TimeInterval = 0) {
    guard timing.descent > 0, timing.sweep > 0, lag.isFinite, lag >= 0 else { return nil }
    self.timing = timing
    self.guided = guided
    self.lag = lag
    minimum = deadDeg
  }

  /// Call on loss of focus, a second finger, pause, a plate opening or a turn
  /// change. Queued presses on this aim can no longer commit a throw.
  public mutating func interrupt() {
    step = nil
    held.removeAll()
  }

  public mutating func lift(_ button: Button) { held.remove(button) }

  /// A down edge, using the original event's time even if delivery was delayed.
  /// During a swing any touch and every pad direction mean the same thing.
  /// Between swings the pad directions aim and a touch must hit the button.
  public mutating func press(
    _ button: Button, at timestamp: TimeInterval, onThrowButton: Bool = false, repeating: Bool = false
  ) -> Event? {
    guard let step, timestamp.isFinite, !repeating, held.insert(button).inserted, held.count == 1 else { return nil }
    if step == .throw {
      guard button != .remoteDirection, button != .touch || onThrowButton,
        timestamp >= (retryAt ?? -.infinity)
      else { return nil }
      began = timestamp
      self.step = .power
      return .started
    }

    // Only the two presses judged against the picture get the correction.
    let t = timestamp - lag
    if guided && t < markTime { return nil }
    if let miss = expire(through: timestamp) { return miss }
    if step == .power {
      guard t >= began + minimum / timing.descent else { return miss(.start, at: timestamp) }
      back = guided ? timing.back : max(minimum, -arm(at: t))
      began = t
      self.step = .release
      return .swinging
    }
    let stop = guided ? timing.stop : arm(at: t)
    guard stop >= 1 else { return miss(.soon, at: timestamp) }
    self.step = nil
    return .release(Hand(back: back, stop: stop))
  }

  /// After delivering all events through this instant, let down an untapped
  /// swing. A frame prediction is never an input deadline.
  public mutating func expire(through timestamp: TimeInterval) -> Event? {
    guard !guided, aimLocked else { return nil }
    let t = timestamp - lag
    if step == .power {
      if t - began >= TimedThrow.tune.maxBack / timing.descent {
        return miss(.missedPower, at: timestamp)
      }
    } else if arm(at: t) > TimedThrow.tune.cap {
      return miss(.missedRelease, at: timestamp)
    }
    return nil
  }

  private mutating func miss(_ reason: Miss, at timestamp: TimeInterval) -> Event {
    step = .throw
    retryAt = timestamp + TimedThrow.tune.rearm
    return .letDown(reason)
  }

  private var markTime: TimeInterval {
    step == .power ? began + timing.back / timing.descent : began + (back + timing.stop) / timing.sweep
  }

  private func arm(at t: TimeInterval) -> Double {
    let elapsed = max(0, t - began)
    if step == .power { return -min(guided ? timing.back : TimedThrow.tune.maxBack, timing.descent * elapsed) }
    return min(guided ? timing.stop : .infinity, timing.sweep * elapsed - back)
  }

  /// Display sampling is read-only. The guide waits at white and gold.
  public func frame(at time: TimeInterval) -> Frame? {
    guard let step, aimLocked else { return nil }
    return Frame(timing: timing, step: step, arm: arm(at: time), back: step == .release ? back : 0, guided: guided, atMark: time >= markTime)
  }
}

/// UIKit reports a first-responder change back to SwiftUI immediately. Do
/// that after the view update, and only for the current run of this board.
/// A queued controller press from before a pause must expire as well.
@MainActor final class HandInputCycle {
  private(set) var running = false
  private(set) var generation: UInt64 = 0

  func setRunning(_ value: Bool, focus: @escaping @MainActor (Bool) -> Void) {
    guard running != value else { return }
    running = value
    generation &+= 1
    DispatchQueue.main.async { [weak self, generation] in
      guard self?.generation == generation else { return }
      focus(value)
    }
  }

  func accepts(_ id: UInt64) -> Bool { running && id == generation }
}

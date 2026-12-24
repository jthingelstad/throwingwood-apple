import KubbPitch
import Foundation

// The timed throw, the one way a person throws (the owner and Tyler, 2026-12-03, after
// the web's trial: "it is time for us to anchor on that and now figure out how to get to
// a single throwing mechanism (no more clock, linear)"). A port of the web's
// src/game/timed.js, its numbers and its rules: keep the two the same.
//
// Pull back for distance (the finger's travel toward the player winds the arm back),
// let go to start the swing, which sweeps forward at one tempo, and tap to release.
// The throw goes as timed touch samples for a clean full flick
// from the pulled backswing to the arm angle the sweep had reached at the tap would make
// (kubb-engine session/touch.lua), so the release's error is the player's timing alone.
// The tap is judged on the touch's own time (`UITouch.timestamp`), never a display frame.
//
// The timed backswing (Jamie, 2026-12-14; the web's beginDescent and powerTap, web 3.1):
// THROW is a tap, the ring drops on its own at one even speed, a tap sets POWER (deeper is
// farther, as a longer pull was) and the forward swing runs to the RELEASE tap. The power
// tap becomes the samples a pull of that depth makes, so the engine hears nothing new. The
// pull (`init(y:time:unit:)`, `track`, `start`) stays for the shared fixture.
//
// Speeds by throw level (Jamie, 2026-12-14: "easy slower... standard to hard should be the
// targets are smaller"): Easy sweeps 240 and drops 54 degrees a second, Standard and Hard
// 400 and 90; Hard's smaller bars are the engine's (3.1.1).
//
// Arm degrees as the dial draws them: 0 at six o'clock, the backswing negative, the
// forward swing positive. Pure, with no UIKit, so the Vision Pro and Apple TV can use it.

public struct TimedThrow: Equatable, Sendable {
  public struct Tune: Sendable {
    /// The sweep through the release, degrees a second, at Standard (and Hard).
    public var sweep = 400.0
    /// The sweep by throw level.
    public var sweeps: [String: Double] = ["easy": 240, "standard": 400, "hard": 400]
    /// The timed backswing's descent from THROW, degrees a second, by throw level.
    public var descents: [String: Double] = ["easy": 54, "standard": 90, "hard": 90]
    /// Backswing degrees per short screen edge of pull.
    public var pullPerUnit = 400.0
    public var maxBack = 175.0
    /// Legacy pull and standalone timing fixtures without a dial.
    public var minBack = 20.0
    /// The sweep past twelve o'clock: the throw is let down (too late).
    public var cap = 180.0
    /// The synthesized forward stroke: a steady full flick, degrees a second.
    public var flickDps = 1300.0
    /// Synthesized samples a second.
    public var hz = 120.0
    /// session/touch.lua: one short edge is 600 arm degrees (kubb-engine tune/touch.lua).
    public var touchDegrees = 600.0
    /// After a let-down (TOO LATE, TOO EARLY) THROW waits this long, seconds, before a new
    /// swing, so a fumbled swing's next tap is not at once a second one (the web's
    /// timedTune.rearm; Jamie, 2026-12-15). Nothing is lost: the throw is still to come.
    public var rearm = 0.5
  }
  public static let tune = Tune()

  /// May THROW start a new swing at `now`? Not within `tune.rearm` of a let-down
  /// (`letDownAt`, nil when the last stroke threw or there was none; the web's timedRearmed).
  public static func rearmed(letDownAt: TimeInterval?, now: TimeInterval) -> Bool {
    guard let at = letDownAt else { return true }
    return now - at >= tune.rearm
  }

  /// The sweep at a throw level (`ThrowChoice`'s raw value, nil for Standard).
  public static func sweep(for level: String?) -> Double {
    tune.sweeps[level ?? "standard"] ?? tune.sweep
  }

  /// The descent at a throw level.
  public static func descent(for level: String?) -> Double {
    tune.descents[level ?? "standard"] ?? tune.descents["standard"]!
  }

  /// The pull's scale for a press at `y` in a view `size` (the web's Game.pullUnit, web
  /// 1.26.0): `pullPerUnit` degrees per short screen edge, but never so slow that the
  /// whole pull (`maxBack`) needs more room than the view has under the press. Pulling
  /// from low down is quicker; a press at the very foot still has a quarter's room. `size`
  /// is the whole view, as the web's canvas: a finger can pull to the glass's edge.
  public static func pullUnit(y: Double, size: CGSize, tune t: Tune = tune) -> Double {
    let short = Double(min(size.width, size.height))
    let room = max(Double(size.height) - y - 8, short * 0.25 * (t.maxBack / t.pullPerUnit))
    return min(short, room * t.pullPerUnit / t.maxBack)
  }

  public enum Phase: String, Sendable { case pull, descent, swing }

  /// A throw to send, or why nothing is thrown.
  public enum Release: Equatable, Sendable {
    case thrown(back: Double, stop: Double)
    /// The pull was let go before the swing (or never reached `minBack`).
    case pull
    /// Past the cap: let down.
    case late
    /// Tapped before the arm passed six o'clock.
    case early
  }

  /// One touch sample for session/touch.lua: short edges, y + toward the player, t seconds.
  public struct Sample: Equatable, Sendable {
    public enum Phase: String, Sendable { case down, move, up }
    public let phase: Phase, x, y, t: Double
    // Identify the generated sweep so the engine can ignore sampling jitter.
    var json: String {
      let marker = phase == .down ? #""timed":true,"# : ""
      return #"{\#(marker)"phase":"\#(phase.rawValue)","x":\#(x),"y":\#(y),"t":\#(t)}"#
    }
  }

  public let y0: Double
  /// The screen's short edge in the same units as `y0` (points).
  public let unit: Double
  public let t0: TimeInterval
  public let sweep: Double
  /// The descent's speed (the timed backswing); Standard's for a pull.
  public let descent: Double
  public private(set) var back = 0.0
  public private(set) var phase = Phase.pull
  public private(set) var swingAt: TimeInterval?

  /// A pull (the stroke before the timed backswing; the shared fixture's).
  public init(y: Double, time: TimeInterval, unit: Double, level: String? = nil) {
    y0 = y
    t0 = time
    self.unit = max(1, unit)
    sweep = Self.sweep(for: level)
    descent = Self.descent(for: level)
  }

  /// THROW: the ring starts down on its own from six o'clock at `time` (beginDescent).
  public init(descentAt time: TimeInterval, level: String? = nil) {
    y0 = 0
    unit = 1
    t0 = time
    sweep = Self.sweep(for: level)
    descent = Self.descent(for: level)
    phase = .descent
  }

  /// A timed backswing (made by THROW), not a pull.
  public var isPower: Bool { y0 == 0 && unit == 1 && phase != .pull }

  /// How far back the descending ring is at `time`, held to `maxBack`.
  public func descentBack(at time: TimeInterval) -> Double {
    min(Self.tune.maxBack, descent * max(0, time - t0))
  }

  /// From THROW to the bottom of the descent, seconds.
  public var descentTime: Double { Self.tune.maxBack / descent }

  /// From THROW to `back` degrees down at `descent` degrees a second.
  public static func descentAt(back: Double, descent: Double = descent(for: nil)) -> Double {
    back / descent
  }

  /// What a POWER tap did.
  public enum Power: Equatable, Sendable {
    /// The swing started from this backswing.
    case swing(back: Double)
    /// The engine cannot arm a swing this short.
    case early
    /// Not descending.
    case pull
  }

  /// Use the active engine's arming threshold. Comparing timestamps avoids
  /// rejecting an exact tap when subtracting a large clock origin.
  @discardableResult public mutating func powerTap(at time: TimeInterval, dial: DialState? = nil) -> Power {
    guard phase == .descent else { return .pull }
    let minimum = dial?.deadDeg ?? Self.tune.minBack
    if time < t0 + Self.descentAt(back: minimum, descent: descent) { return .early }
    let b = max(minimum, descentBack(at: time))
    back = b
    phase = .swing
    swingAt = time
    return .swing(back: b)
  }

  /// The pull follows the finger, pausing and easing back allowed.
  public mutating func track(y: Double) {
    guard phase == .pull, y.isFinite else { return }
    let t = Self.tune
    back = max(0, min(t.maxBack, (y - y0) / unit * t.pullPerUnit))
  }

  /// Letting go of the pull: true when the swing starts, false when a short pull is let down.
  @discardableResult public mutating func start(at time: TimeInterval) -> Bool {
    guard phase == .pull, back >= Self.tune.minBack else { return false }
    phase = .swing
    swingAt = time
    return true
  }

  /// The arm at `time`: wound back while pulling, then sweeping forward.
  public func arm(at time: TimeInterval) -> Double {
    if phase == .descent { return -descentBack(at: time) }
    guard phase == .swing, let swingAt else { return -back }
    return -back + sweep * max(0, time - swingAt)
  }

  /// Too late: the forward swing past the cap, or the descent at its bottom untapped.
  public func late(at time: TimeInterval) -> Bool {
    (phase == .swing && arm(at: time) > Self.tune.cap)
      || (phase == .descent && time - t0 >= descentTime)
  }

  /// The tap at `time`.
  public func release(at time: TimeInterval) -> Release {
    guard phase == .swing else { return .pull }
    let stop = arm(at: time)
    if stop > Self.tune.cap { return .late }
    if stop < 1 { return .early }
    return .thrown(back: back, stop: stop)
  }

  /// How far the tap was from the middle of the release bar, in ms (+ late); nil without bars.
  public func offMs(stop: Double, releaseLo: Double?, releaseHi: Double?) -> Double? {
    guard let lo = releaseLo, let hi = releaseHi else { return nil }
    return (stop - (lo + hi) / 2) / sweep * 1000
  }

  /// The touch samples for session/touch.lua: down at the origin, wound back to the pull
  /// and held a moment, then a steady forward stroke at `flickDps` to the release angle,
  /// lifted there. The web's timedSamples, sample for sample.
  public static func samples(back: Double, stop: Double) -> [Sample] {
    let t = tune
    let deg = t.touchDegrees
    var out = [
      Sample(phase: .down, x: 0, y: 0, t: 0),
      Sample(phase: .move, x: 0, y: back / deg, t: 0.3),
      Sample(phase: .move, x: 0, y: back / deg, t: 0.4),
    ]
    let travel = back + stop
    let steps = max(2, Int(ceil(travel / t.flickDps * t.hz)))
    for i in 1...steps {
      let arm = -back + travel * Double(i) / Double(steps)
      out.append(
        Sample(
          phase: i == steps ? .up : .move, x: 0, y: -arm / deg,
          t: 0.4 + travel * Double(i) / Double(steps) / t.flickDps))
    }
    return out
  }

  /// The frame `PitchSession` sends: every sample in one `touch` list.
  static func frame(back: Double, stop: Double) -> String {
    #"{"dt":0,"touch":["# + samples(back: back, stop: stop).map(\.json).joined(separator: ",") + "]}"
  }
}

// MARK: - Words and the drawn meter

extension TimedThrow {
  /// The words over the meter while the stroke is held or swinging (the web's timedPrompt).
  public func prompt(dial: DialState) -> String {
    if isPower { return phase == .descent ? gameText("POWER") : gameText("RELEASE") }
    if phase == .swing { return gameText("TAP ON THE SOLID MARK!") }
    if let lo = dial.powerLo, back >= lo {
      return back > (dial.powerHi ?? lo) + 6 ? gameText("EASE OFF ↑") : gameText("LET GO TO SWING!")
    }
    return gameText("PULL DOWN ↓")
  }

  /// The words after a throw or a let-down (the web's timedWords); nil for a throw without
  /// the release bar to measure it against.
  public static func words(_ release: Release, offMs off: Double?) -> String? {
    switch release {
    case .pull: return gameText("PULL FURTHER, THEN LET GO")
    case .late: return gameText("TOO LATE")
    case .early: return gameText("TOO EARLY")
    case .thrown:
      guard let off else { return nil }
      let ms = Int(abs(off).rounded())
      return ms < 5 ? gameText("RIGHT ON TIME") : gameText("\(ms) MS \(off > 0 ? gameText("LATE") : gameText("EARLY"))")
    }
  }

  /// The idle prompt while the timed throw waits: the engine's WIND BACK is the clock's.
  public static var idlePrompt: String { gameText("THROW") }

  /// The THROW button between two throws of one turn (the web's hintFor): while the last
  /// throw's flag still shows and the next in hand is not the turn's first, NEXT KUBB in
  /// the inkast, NEXT BATON otherwise; nil when the button says its step.
  public static func nextWords(flag: String?, railN: Int?, projectile: String?) -> String? {
    guard let flag, !flag.isEmpty, let n = railN, n > 1 else { return nil }
    return projectile == "kubb" ? gameText("NEXT KUBB") : gameText("NEXT BATON")
  }
}

extension DialState {
  /// Keep an accepted tap from rounding onto the engine's sky penalty. Only the
  /// emitted stroke uses this limit. Feedback uses the actual tap time.
  public func timedSampleStop(_ stop: Double) -> Double {
    guard let timedStopMax, stop <= TimedThrow.tune.cap else { return stop }
    return min(stop, timedStopMax)
  }

  /// The dial as the timed throw draws it (the web's timedDial): the engine hears nothing
  /// until the tap, so the meter is drawn from the stroke, `arm` its arm now.
  public func timed(_ stroke: TimedThrow, arm: Double) -> DialState {
    drawn(
      phase: stroke.phase == .swing ? "swinging" : "winding", arm: arm,
      back: stroke.phase == .descent ? -arm : stroke.back,
      prompt: stroke.prompt(dial: self))
  }

  /// A copy with the drawn fields changed (the bands and marks kept).
  public func drawn(phase: String, arm: Double, back: Double, prompt: String?) -> DialState {
    DialState(
      phase: phase, arm: arm, crank: arm, back: back, deadDeg: deadDeg, overDeg: overDeg,
      timedStopMax: timedStopMax,
      powerLo: powerLo, powerHi: powerHi, releaseLo: releaseLo, releaseHi: releaseHi,
      lastBack: lastBack, lastStop: lastStop, crossings: crossings, prompt: prompt)
  }
}

extension DialState {
  /// The middle of the power band and of the release band: a throw pulled and released
  /// there is the planned throw. Nil when the dial has no bands (nothing to aim).
  public var plannedTimed: (back: Double, stop: Double)? {
    guard let pl = powerLo, let ph = powerHi, let rl = releaseLo, let rh = releaseHi else { return nil }
    return ((pl + ph) / 2, (rl + rh) / 2)
  }
}

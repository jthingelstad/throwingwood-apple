import Foundation
import KubbPitch

/// Toppling the king (web 3.1.29, src/game/king-moment.js; Jamie, 2026-12-15: "a short hit
/// when the king falls, with a camera shake, the word KING! and a haptic on the phone, so
/// the winning throw feels like the win"). When a throw's playback reaches the king's
/// burst (a burst of kind "king" not taken back; `PitchSession.kingMoments`), for everyone
/// who watches that throw, the thrower, the other side, watchers and replays alike:
///
/// - the pitch shakes: the picture only, a few small steps over `shakeMs`, grown a little
///   so no edge shows; the controls drawn over it stay still
/// - KING! stands over the pitch for `wordMs`, as the verdict's flag does but larger: it
///   pops in and fades at the end; a second king replaces the first
/// - the phone's `.king` haptic, already played at the same burst (PitchFeedback), under
///   its own Haptics setting
///
/// Under Reduce Motion nothing moves: no shake, and KING! simply shows for `wordMs`. Not in
/// the throw to go (there the king falling loses it), nor on a board not on the screen.
public enum KingMoment {
  public static var word: String { gameText("KING!") }
  public static let wordMs = 1000.0
  public static let shakeMs = 320.0
  /// The picture's offsets in points, one step each (about two frames), easing off.
  public static let shake: [(x: Double, y: Double)] = [
    (0, 0), (6, -4), (-5, 3), (4, 3), (-3, -2), (2, 1), (0, 0),
  ]
  /// Grown by this while it shakes, so nothing under it shows at an edge.
  public static let shakeScale = 1.03
  /// The word's centre, as a share of the board's height from its top.
  public static let wordTop = 0.38
  /// The word's tilt, degrees (counter-clockwise as drawn).
  public static let wordDegrees = -3.0

  /// The picture's offset and scale `ms` into the shake (linear between the steps, the
  /// first and last at rest); nil once it is over.
  public static func shake(atMs ms: Double) -> (x: Double, y: Double, scale: Double)? {
    guard ms >= 0, ms < shakeMs else { return nil }
    let n = shake.count - 1
    let u = ms / shakeMs * Double(n)
    let i = min(n - 1, Int(u.rounded(.down)))
    let f = u - Double(i)
    func scale(_ k: Int) -> Double { k == 0 || k == n ? 1 : shakeScale }
    let a = shake[i], b = shake[i + 1]
    return (a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f, scale(i) + (scale(i + 1) - scale(i)) * f)
  }

  /// The word's scale, opacity and tilt `ms` after it came (the web's `@keyframes
  /// king-word`): from half size and unseen it springs past its size by 14%, settles at
  /// 24%, holds, and fades and grows a little from 80%. Reduce Motion: still, at its size.
  /// Nil once it is gone.
  public static func wordPose(atMs ms: Double, reduced: Bool = false) -> (scale: Double, opacity: Double, degrees: Double)? {
    guard ms >= 0, ms < wordMs else { return nil }
    if reduced { return (1, 1, wordDegrees) }
    let p = ms / wordMs
    if p < 0.14 {
      let e = CubicBezier(0.3, 1.6, 0.5, 1)(p / 0.14)
      return (0.5 + (1.12 - 0.5) * e, min(1, max(0, e)), -6 + 3 * e)
    }
    if p < 0.24 { return (1.12 - 0.12 * (p - 0.14) / 0.10, 1, wordDegrees) }
    if p < 0.80 { return (1, 1, wordDegrees) }
    let f = (p - 0.80) / 0.20
    return (1 + 0.04 * f, 1 - f, wordDegrees)
  }

  /// The word's size on a board `width` points wide (the web's clamp(56px, 13vw, 112px)).
  public static func fontSize(width: Double) -> Double { min(112, max(56, 0.13 * width)) }

  /// One board's moment: which of the session's kings it has shown, and when the newest
  /// started. A king reached while the board is off the screen is passed over, never
  /// played late.
  public struct Clock: Equatable, Sendable {
    private var seen: Int?
    public private(set) var start: Double?
    public init() {}

    /// `count`: the session's `kingMoments`; `now` in seconds. True when one starts now.
    @discardableResult public mutating func sync(count: Int, now: Double, visible: Bool) -> Bool {
      defer { seen = count }
      guard let seen, count > seen, visible else { return false }
      start = now
      return true
    }
    public func shake(now: Double, reduced: Bool) -> (x: Double, y: Double, scale: Double)? {
      guard !reduced, let start else { return nil }
      return KingMoment.shake(atMs: (now - start) * 1000)
    }
    public func word(now: Double, reduced: Bool) -> (scale: Double, opacity: Double, degrees: Double)? {
      guard let start else { return nil }
      return KingMoment.wordPose(atMs: (now - start) * 1000, reduced: reduced)
    }
    /// Frames are wanted while the word is up (and the shake runs).
    public func live(now: Double) -> Bool {
      guard let start else { return false }
      return (now - start) * 1000 < KingMoment.wordMs
    }
  }
}

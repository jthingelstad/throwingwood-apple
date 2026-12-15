import Foundation

/// A CSS `cubic-bezier(x1, y1, x2, y2)` timing function: the share of the change done at
/// `x`, a share of the time. `y` may run past 0 and 1 (an overshoot), as CSS allows.
public struct CubicBezier: Equatable, Sendable {
  public let x1, y1, x2, y2: Double
  public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
    self.x1 = x1
    self.y1 = y1
    self.x2 = x2
    self.y2 = y2
  }
  public static let linear = CubicBezier(0, 0, 1, 1)
  public static let easeIn = CubicBezier(0.42, 0, 1, 1)
  public static let easeOut = CubicBezier(0, 0, 0.58, 1)

  private static func curve(_ t: Double, _ a: Double, _ b: Double) -> Double {
    let u = 1 - t
    return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
  }

  public func callAsFunction(_ x: Double) -> Double {
    if x <= 0 { return 0 }
    if x >= 1 { return 1 }
    if self == .linear { return x }
    // the curve's x is monotonic in t (x1, x2 in 0...1): halve to the t whose x is x
    var lo = 0.0, hi = 1.0, t = x
    for _ in 0..<40 {
      let at = Self.curve(t, x1, x2)
      if abs(at - x) < 1e-7 { break }
      if at < x { lo = t } else { hi = t }
      t = (lo + hi) / 2
    }
    return Self.curve(t, y1, y2)
  }
}

/// Today's five kubbs falling in the Locker (web 3.1.29, src/ui/chips.js `kubbsToFall`,
/// `kubbsSeen`, `seeKubbs`, `KUBBS_FALL`; Jamie, 2026-12-15: "after a match that pays, one
/// of the five kubbs in the Locker falls over, so the daily limit is easy to see"). The
/// device keeps the day's count it last showed, `{ until, paid }` (the api's `today.until`,
/// when the player's day ends); each match paid since then knocks its kubb down as the
/// five are shown, once. Standing kubbs are on the left, so the n-th match paid knocks
/// kubb `of - n`; they fall in the order they were paid. A new day (or nothing kept)
/// counts from none paid. Under Reduce Motion they are simply down.
public enum KubbsFall {
  /// The device's key (the web's prefs `chipsKubbsSeen`).
  public static let key = "chipsKubbsSeen"
  /// ms before the first falls, so it is seen standing.
  public static let waitMs = 400.0
  /// ms between two falling.
  public static let eachMs = 250.0
  /// ms one takes to fall.
  public static let fallMs = 650.0

  /// The day's count this device last showed.
  public struct Seen: Equatable, Sendable {
    public let until: Double
    public let paid: Int
    public init(until: Double, paid: Int) {
      self.until = until
      self.paid = paid
    }
  }

  /// The kubbs (by index, left to right) to knock down as the five are shown, in the
  /// order they fall: nothing without the day's end.
  public static func toFall(_ chips: MyChips?, seen: Seen?) -> [Int] {
    guard let chips, let until = chips.until, until.isFinite else { return [] }
    let of = chips.of
    let paid = min(of, max(0, chips.paid))
    guard paid > 0 else { return [] }
    let before = seen?.until == until ? min(of, max(0, seen?.paid ?? 0)) : 0
    guard paid > before else { return [] }
    return (before + 1...paid).map { of - $0 }
  }

  public static func seen(_ store: UserDefaults = .standard) -> Seen? {
    guard let d = store.dictionary(forKey: key), let until = (d["until"] as? NSNumber)?.doubleValue,
      until.isFinite
    else { return nil }
    return Seen(until: until, paid: (d["paid"] as? NSNumber)?.intValue ?? 0)
  }

  /// Keeps the count shown (once the five are on the screen); nothing without the day's end.
  public static func see(_ chips: MyChips?, _ store: UserDefaults = .standard) {
    guard let chips, let until = chips.until, until.isFinite else { return }
    store.set(["until": until, "paid": max(0, chips.paid)], forKey: key)
  }

  /// ms from the falls starting to the `k`-th of them (0 first) starting.
  public static func delayMs(_ k: Int) -> Double { waitMs + Double(k) * eachMs }
  /// ms from the falls starting to the last of `count` lying down.
  public static func totalMs(_ count: Int) -> Double { count == 0 ? 0 : delayMs(count - 1) + fallMs }

  /// A falling kubb drawn as a down kubb (22 by 10) turned about its bottom left corner:
  /// `degrees` (clockwise), slid `x` points right, `down` how far its colours are the down
  /// kubb's (0 standing, 1 down).
  public struct Pose: Equatable, Sendable {
    public let degrees, x, down: Double
  }

  /// The web's `@keyframes kubb-fall`: stands (turned up on its corner), rocks back 7°,
  /// tips over to the right (ease-in) to lie at 70%, bounces up 9° at 82% and lies down,
  /// its colours going to the down kubb's from 70% (ease-out). `ms` from this kubb's own
  /// start; before it, it stands; after, it lies down.
  public static func pose(atMs ms: Double) -> Pose {
    let p = min(1, max(0, ms / fallMs))
    // (at, x, degrees, the easing from here to the next)
    let frames: [(Double, Double, Double, CubicBezier)] = [
      (0, 10, -90, .linear),
      (0.12, 10, -97, CubicBezier(0.55, 0, 1, 0.45)),
      (0.70, 2, 0, .easeOut),
      (0.82, 0, -9, .easeIn),
      (1, 0, 0, .linear),
    ]
    var i = 0
    while i < frames.count - 2 && p >= frames[i + 1].0 { i += 1 }
    let a = frames[i], b = frames[i + 1]
    let e = a.3((p - a.0) / (b.0 - a.0))
    let down = p <= 0.7 ? 0 : CubicBezier.easeOut((p - 0.7) / 0.3)
    return Pose(degrees: a.2 + (b.2 - a.2) * e, x: a.1 + (b.1 - a.1) * e, down: down)
  }
}

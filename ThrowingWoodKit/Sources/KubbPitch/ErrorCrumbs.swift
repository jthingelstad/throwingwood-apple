import Foundation

/// The last things that happened, for an error report's `crumbs` (the web's backend/api/API.md
/// "An error report", version 2; its src/net/crumbs.js and src/net/error-detail.js are the
/// reference): screens and counted actions (`AppCounter`), the actions the game applied (their
/// type), the pitch connection's state (`PitchClient`) and the app going to the background and
/// back. Each a kind and a name from code: never a name, a pitch code or anything typed. A name
/// that is not a short token, or is shaped like a code (8 or more letters and digits, both), is
/// dropped. Safe from any thread.
public final class ErrorCrumbs: @unchecked Sendable {
  public static let shared = ErrorCrumbs()
  /// At most this many, the newest.
  public static let max = 30
  /// A crumb older than this (ms) is not sent.
  public static let maxAgeMs = 24 * 3600 * 1000
  public static let kinds: Set<String> = ["screen", "tap", "play", "count", "net", "page", "error"]
  public static let connStates: Set<String> = [
    "none", "connecting", "open", "reconnecting", "closed", "replaced", "lobby", "match", "unreachable",
  ]

  private let lock = NSLock()
  private let now: @Sendable () -> Date
  private let limit: Int
  private var list: [(at: Date, k: String, n: String)] = []
  private var connState = "none"
  private var screenName: String?
  private var pressureState: String?

  public init(max: Int = ErrorCrumbs.max, now: @escaping @Sendable () -> Date = Date.init) {
    limit = max
    self.now = now
  }

  /// Whether `n` is a crumb's name: 1 to 48 of letters, digits and `_./:#+-`, and not shaped
  /// like a code.
  public static func isToken(_ n: String) -> Bool {
    n.wholeMatch(of: /[A-Za-z0-9_.\/:#+\-]{1,48}/) != nil
      && n.firstMatch(of: /(?=[A-Za-z0-9]*[0-9])(?=[A-Za-z0-9]*[A-Za-z])[A-Za-z0-9]{8,}/) == nil
  }

  /// One more crumb; one that is not a kind and a token is dropped.
  public func add(_ k: String, _ n: String) {
    guard Self.kinds.contains(k), Self.isToken(n) else { return }
    lock.lock()
    defer { lock.unlock() }
    if k == "net", Self.connStates.contains(n) { connState = n }
    if k == "screen" { screenName = n }
    if k == "page", n == "memory" { pressureState = "warning" }
    list.append((now(), k, n))
    if list.count > limit { list.removeFirst(list.count - limit) }
  }

  /// The type of an action the game applied (`{"type":"throw",...}`), as a `play` crumb.
  public func played(_ action: String) {
    guard let m = action.firstMatch(of: /"type"\s*:\s*"([A-Za-z_]{1,32})"/) else { return }
    add("play", String(m.output.1))
  }

  /// The crumbs as a report carries them: oldest first, `t` the ms before `at` (0 or less).
  public func read(at: Date? = nil) -> [JS] {
    lock.lock()
    defer { lock.unlock() }
    let at = at ?? now()
    return list.compactMap { c in
      let t = min(0, Int((c.at.timeIntervalSince(at) * 1000).rounded()))
      guard t >= -Self.maxAgeMs else { return nil }
      return .object([("t", .int(t)), ("k", .string(c.k)), ("n", .string(c.n))])
    }
  }

  /// The pitch connection's last state ("none" off a pitch), the last screen, and the OS's
  /// last memory warning.
  public var conn: String { lock.withLock { connState } }
  public var screen: String? { lock.withLock { screenName } }
  public var pressure: String? { lock.withLock { pressureState } }

  /// Off a pitch again.
  public func leftPitch() {
    lock.withLock { connState = "none" }
  }
}

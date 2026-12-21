import Foundation

/// The time a kit type reads and waits on. The apps use `SystemClock`; a test hands in its
/// own clock and moves time forward instead of waiting for it (docs/AGENT-REFERENCE.md
/// "Testing").
///
/// Two things in one, because the kit needs both: wall-clock milliseconds since 1970 (the
/// pitch's and the api's stamps, an emote's end, a PIN's wait) and sleeping for a
/// `Duration`. A test clock keeps them in step: moving it on both changes `ms` and wakes the
/// sleepers whose time has come.
public protocol KitClock: Sendable {
  /// Milliseconds since 1970, as `OnlinePitch.now()` reads them.
  var ms: Int { get }
  /// Waits this long; throws `CancellationError` when its task is cancelled.
  func sleep(for duration: Duration) async throws
}

extension KitClock {
  /// `ms` as a `Date`.
  public var date: Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
}

/// The real time: `Date` and `Task.sleep`.
public struct SystemClock: KitClock {
  public init() {}
  public var ms: Int { Int(Date().timeIntervalSince1970 * 1000) }
  public func sleep(for duration: Duration) async throws { try await Task.sleep(for: duration) }
}

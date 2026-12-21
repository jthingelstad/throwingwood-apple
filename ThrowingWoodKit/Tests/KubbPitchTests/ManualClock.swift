import Foundation
import KubbPitch
import Synchronization
import Testing

/// A clock a test moves by hand (`KitClock`): nothing sleeps in real time. `sleep` waits
/// until `advance` passes its deadline; `ms` moves only with `advance`. Shared with the
/// renderer's tests by a link in KubbRendererTests/Pitch.
///
/// Before moving time past a timer, wait for it to sleep (`sleepers()`): a task starts
/// later than the line that made it, and time moved before it sleeps is time it never sees.
final class ManualClock: KitClock {
  private struct Sleeper {
    let until: Int
    let go: CheckedContinuation<Void, Error>
  }
  private struct State {
    var ms: Int
    var next = 0
    var sleepers: [Int: Sleeper] = [:]
    var cancelled: Set<Int> = []
  }
  private let state: Mutex<State>

  /// Starts at a fixed moment (2025-12-06), the same on every run.
  init(ms: Int = 1_765_000_000_000) { state = Mutex(State(ms: ms)) }

  var ms: Int { state.withLock { $0.ms } }
  /// How many tasks wait on this clock now.
  var sleeping: Int { state.withLock { $0.sleepers.count } }

  func sleep(for duration: Duration) async throws {
    let wait = Self.millis(duration)
    let id = state.withLock { s -> Int in
      s.next += 1
      return s.next
    }
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (go: CheckedContinuation<Void, Error>) in
        enum Now { case wait, run, stop }
        let now = state.withLock { s -> Now in
          if s.cancelled.remove(id) != nil { return .stop }
          if wait <= 0 { return .run }
          s.sleepers[id] = Sleeper(until: s.ms + wait, go: go)
          return .wait
        }
        switch now {
        case .wait: break
        case .run: go.resume()
        case .stop: go.resume(throwing: CancellationError())
        }
      }
    } onCancel: {
      let go = state.withLock { s -> CheckedContinuation<Void, Error>? in
        if let sleeper = s.sleepers.removeValue(forKey: id) { return sleeper.go }
        s.cancelled.insert(id)
        return nil
      }
      go?.resume(throwing: CancellationError())
    }
  }

  /// Moves the time on, waking each sleeper at its own deadline, soonest first, and letting
  /// the tasks it wakes run. A woken task that sleeps again before the end is woken too only
  /// if it sleeps while this settles: step a repeating timer one period at a time, with
  /// `sleepers()` between.
  @MainActor func advance(by duration: Duration) async {
    let end = state.withLock { $0.ms } + Self.millis(duration)
    while true {
      let due = state.withLock { s -> Sleeper? in
        guard let (id, first) = s.sleepers.min(by: { ($0.value.until, $0.key) < ($1.value.until, $1.key) }),
          first.until <= end
        else { return nil }
        s.sleepers[id] = nil
        s.ms = max(s.ms, first.until)
        return first
      }
      guard let due else { break }
      due.go.resume()
      await settle()
    }
    state.withLock { $0.ms = max($0.ms, end) }
    await settle()
  }

  /// Lets the tasks that are ready run, on the main actor too, before the test goes on.
  @MainActor func settle() async {
    for _ in 0..<40 { await Task.yield() }
  }

  /// Waits until `n` tasks sleep on this clock: a timer is set before the test moves time
  /// past it. It never moves the clock. Each look lets the ready tasks run and waits a
  /// millisecond for work on other threads (a fake server's answer); it gives up after
  /// `looks`, a count, not a time: in a busy parallel run other suites hold the main actor
  /// for seconds at a time, and the timer's task waits in its queue. Every look takes a
  /// turn on the main actor too (these helpers are main-actor), so a look never passes
  /// without that task having had its turn.
  /// Fewer sleepers than that is the test's mistake, recorded as an issue.
  @MainActor func sleepers(_ n: Int = 1, looks: Int = 5000, sourceLocation: SourceLocation = #_sourceLocation) async {
    for _ in 0..<looks where sleeping < n { await look() }
    #expect(sleeping >= n, "\(sleeping) of \(n) sleepers", sourceLocation: sourceLocation)
  }

  /// Waits, the same way, until `test` holds; false if it never did.
  @MainActor @discardableResult func until(looks: Int = 5000, _ test: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<looks {
      if test() { return true }
      await look()
    }
    return test()
  }

  /// Moves time on by `total` in steps of `step`, letting what each step wakes run (and
  /// work on other threads answer), and stops as soon as `test` holds: true if it did.
  /// For a whole conversation on a fake pitch, where timers come and go as frames arrive.
  @MainActor @discardableResult func run(
    _ total: Duration, step: Duration = .milliseconds(250), until test: @MainActor () -> Bool = { false }
  ) async -> Bool {
    var left = total
    while left > .zero {
      for _ in 0..<5 {
        if test() { return true }
        await look()
      }
      let by = min(step, left)
      await advance(by: by)
      left -= by
    }
    for _ in 0..<5 {
      if test() { return true }
      await look()
    }
    return test()
  }

  @MainActor private func look() async {
    await settle()
    try? await Task.sleep(for: .milliseconds(1))
  }

  static func millis(_ d: Duration) -> Int {
    let (seconds, atto) = d.components
    return Int(seconds) * 1000 + Int((atto + 999_999_999_999_999) / 1_000_000_000_000_000)
  }
}

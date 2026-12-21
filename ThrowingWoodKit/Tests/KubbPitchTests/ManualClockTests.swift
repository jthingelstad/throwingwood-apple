import Foundation
import KubbPitch
import Testing

/// The test clock itself: sleepers wake at their own deadlines and never in real time.
@Suite @MainActor struct ManualClockTests {
  @Test func aSleeperWakesOnlyWhenTheTimeHasCome() async {
    let clock = ManualClock()
    let start = clock.ms
    var woke = false
    let task = Task { @MainActor in
      try? await clock.sleep(for: .seconds(2))
      woke = true
    }
    await clock.sleepers()
    #expect(clock.sleeping == 1)
    await clock.advance(by: .milliseconds(1999))
    #expect(!woke)
    await clock.advance(by: .milliseconds(1))
    #expect(woke && clock.ms == start + 2000)
    task.cancel()
    _ = await task.value
  }

  @Test func aLoopThatSleepsAgainIsWokenAtEachDeadline() async {
    let clock = ManualClock()
    var ticks: [Int] = []
    let start = clock.ms
    let task = Task { @MainActor in
      for _ in 0..<3 {
        try? await clock.sleep(for: .milliseconds(100))
        ticks.append(clock.ms - start)
      }
    }
    for _ in 0..<3 {
      await clock.sleepers()
      await clock.advance(by: .milliseconds(100))
    }
    await clock.until { ticks.count == 3 }
    #expect(ticks == [100, 200, 300])
    #expect(clock.ms == start + 300)
    task.cancel()
    _ = await task.value
  }

  @Test func aCancelledSleeperThrowsAndLeaves() async {
    let clock = ManualClock()
    let task = Task { @MainActor () -> Bool in
      do {
        try await clock.sleep(for: .seconds(60))
        return false
      } catch { return error is CancellationError }
    }
    await clock.sleepers()
    #expect(clock.sleeping == 1)
    task.cancel()
    #expect(await task.value)
    #expect(clock.sleeping == 0)
  }

  @Test func noWaitRunsAtOnceAndTheSystemClockIsTheWallClock() async throws {
    let clock = ManualClock()
    try await clock.sleep(for: .zero)
    #expect(clock.sleeping == 0)
    #expect(ManualClock.millis(.microseconds(1500)) == 2)
    #expect(abs(SystemClock().ms - Int(Date().timeIntervalSince1970 * 1000)) < 1000)
    #expect(clock.date == Date(timeIntervalSince1970: Double(clock.ms) / 1000))
  }
}

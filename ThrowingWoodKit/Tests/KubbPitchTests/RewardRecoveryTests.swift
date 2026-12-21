import Foundation
import Testing

@testable import KubbPitch

@Suite(.tags(.everyChange)) @MainActor struct RewardRecoveryTests {
  @Test func failedRecordingSurvivesRelaunchForOnlyItsOwner() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let first = SoloRecordings(defaults: defaults)
    let game = first.begin(owner: "anna", message: #"{"mode":"solo"}"#)
    let good: WatchCalls.Send = { path, method, body in
      #expect(path == "game" && method == "POST")
      let request = try JSONNode.parse(try #require(body?.ascii))
      #expect(request["forAccount"]?.string == "anna")
      #expect(request["g"]?["mode"]?.string == "solo")
      return try JSONNode.parse(#"{"ok":true,"reward":{"amount":25,"balance":65}}"#)
    }
    let deferred = await first.retry(current: { "anna" }, using: good)
    #expect(deferred == 0)
    let failed = await first.send(game, current: "anna") { _, _, _ in throw PitchError("unavailable") }
    #expect(failed == nil)
    let next = SoloRecordings(defaults: defaults)
    let wrong = await next.retry(current: { "bob" }, using: good)
    #expect(wrong == 0)
    let saved = await next.retry(current: { "anna" }, using: good)
    let duplicate = await next.retry(current: { "anna" }, using: good)
    #expect(saved == 1 && duplicate == 0)
  }

  @Test func aChangedAccountDoesNotSpendTheRetryAndFailuresAreBounded() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let q = SoloRecordings(defaults: defaults)
    let game = q.begin(owner: "anna", message: "{}")
    let never: WatchCalls.Send = { _, _, _ in
      Issue.record("Unexpected recording")
      throw PitchError("unexpected")
    }
    _ = await q.send(game, current: "bob", using: never)
    actor Attempts {
      var count = 0
      func mark() { count += 1 }
    }
    let calls = Attempts()
    for _ in 0..<2 {
      await q.retry(current: { "anna" }) { _, _, _ in
        await calls.mark()
        throw PitchError("offline")
      }
    }
    let count = await calls.count
    #expect(count == 2)
    await q.retry(current: { "anna" }, using: never)
  }

  @Test func favoriteFailuresPreservePurchasesAndLaterTaps() {
    var edits = LockerEdits()
    var mine = MyEmotes(owned: ["ready"], fav: ["ready"], balance: 500)
    edits.choose(["one"], from: mine.fav)
    edits.choose(["two"], from: ["one"])
    let rollback = edits.failed(["one"])
    #expect(rollback == nil && edits.pending == ["two"])
    let paid = MyEmotes(owned: ["ready", "new"], fav: ["ready"], balance: 250, bought: true)
    mine = edits.purchase(paid, current: mine)
    #expect(mine.fav == ["two"] && mine.balance == 250)
    edits.choose(["three"], from: mine.fav)
    mine.fav = edits.saved(["two"], answer: ["two"])
    #expect(mine.fav == ["three"])
    mine.fav = edits.failed(["three"]) ?? []
    #expect(mine.fav == ["two"] && edits.pending == nil)
    #expect(mine.balance == 250 && mine.owned.contains("new"))
    var already = paid
    already.bought = false
    let refreshed = edits.purchase(already, current: mine)
    #expect(refreshed.bought == false && refreshed.fav == ["two"])
  }

  @Test func aLateSoundCannotHoldThePreview() async {
    let early = await previewSound { Data([1]) }
    #expect(early == Data([1]))
    // a sound that never comes: the preview goes on without it once the wait is over
    let clock = ManualClock()
    let hold = Task { @MainActor in
      await previewSound(clock: clock) {
        try? await clock.sleep(for: .seconds(3600))
        return Data([2])
      }
    }
    await clock.sleepers(2)
    await clock.advance(by: .milliseconds(1500))
    #expect(await hold.value == nil)
  }
}

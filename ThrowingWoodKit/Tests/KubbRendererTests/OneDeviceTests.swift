import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

@MainActor private final class TestID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

@MainActor private func soon(_ test: () -> Bool) async throws {
  for _ in 0..<3000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout")
}

private func quick() -> PitchClient.Timing {
  var t = PitchClient.Timing()
  t.firstRetry = .milliseconds(2)
  t.retry = .milliseconds(2)
  t.retryMax = .milliseconds(5)
  t.answer = .seconds(600)
  t.ping = .seconds(600)
  return t
}

/// One device in use (web 3.2.25, API.md "The device in use", PROTOCOL.md section 5
/// "release"): a player whose account is in use on another device is told so, never
/// joined as a guest, and a player stopped by the pitch stays stopped; a watcher watches.
@Suite @MainActor struct OneDeviceTests {
  /// The keeper's answer as the app's `pitchCards` gives it: a card, or none with
  /// `elsewhere` (409 active-elsewhere). A test can hold the answer until the guest joins.
  @MainActor final class Keeper {
    var token: String?
    var elsewhere = false
    var holdAnswer = false
    private var waiting: CheckedContinuation<Void, Never>?
    func refuse() {
      elsewhere = true
      holdAnswer = false
      waiting?.resume()
      waiting = nil
    }
    var asked = 0
    var cards: PitchCards {
      PitchCards(
        current: { [self] in token }, renew: { [self] in token },
        ready: { [self] in await ask() }, elsewhere: { [self] in elsewhere })
    }
    /// One ask in flight at a time, as `CardKeeper.ensure` shares its `asking`.
    private var asking: Task<String?, Never>?
    func ask() async -> String? {
      if let asking { return await asking.value }
      asked += 1
      let task = Task { @MainActor [self] in
        if holdAnswer { await withCheckedContinuation { waiting = $0 } }
        return token
      }
      asking = task
      defer { asking = nil }
      return await task.value
    }
  }

  private func online(
    _ fake: FakePitch, _ cards: PitchCards, watch: Bool = false, create: Bool = false,
    clock: any KitClock = SystemClock()
  ) throws
    -> OnlinePitch
  {
    let link = try #require(PitchLink(fake.code)).observing(watch)
    return try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: link, create: create,
      name: "Brave Birch", appVersion: "0.0-test",
      store: TestID("Player_Member"), observerStore: TestID("Watch_Member"), timing: quick(),
      defaults: UserDefaults(suiteName: "one-device-\(UUID().uuidString)")!, factory: fake.factory,
      cards: cards, clock: clock)
  }

  @Test func aPlayerInUseElsewhereIsToldAndNeverJoinsAsAGuest() async throws {
    let fake = FakePitch()
    let keeper = Keeper()
    keeper.elsewhere = true
    let pitch = try online(fake, keeper.cards)
    defer { pitch.close() }
    pitch.connect()
    try await soon { pitch.stage == .elsewhere }
    #expect(fake.links.isEmpty, "no join at all")
    #expect(keeper.asked == 1)
  }

  @Test func aWatcherInUseElsewhereWatchesAsAGuest() async throws {
    let fake = FakePitch()
    fake.fresh = false
    let keeper = Keeper()
    keeper.elsewhere = true
    let pitch = try online(fake, keeper.cards, watch: true)
    defer { pitch.close() }
    pitch.connect()
    try await soon { !fake.links.isEmpty }
    #expect(fake.links.first?.sent("join").first?["card"] == nil)
    #expect(pitch.stage != .elsewhere)
  }

  /// A refusal slower than the wait (Codex on web #556): the guest joined meanwhile
  /// leaves and the player is told.
  @Test func aLateRefusalTakesTheGuestOff() async throws {
    let fake = FakePitch()
    let keeper = Keeper()
    keeper.holdAnswer = true
    let pitch = try online(fake, keeper.cards, create: true)
    defer { pitch.close(); keeper.refuse() }
    pitch.connect()
    // Keep the answer pending through the real card timeout. Under load both
    // timers could previously fire before the guest sent its join.
    try await soon { fake.links.first?.sent("join").isEmpty == false }
    #expect(fake.links.first?.sent("join").first?["card"] == nil, "joined as a guest meanwhile")
    keeper.refuse()
    try await soon { pitch.stage == .elsewhere }
    #expect(fake.links.first?.closed == true)
  }

  @Test func aJoinRefusedElsewhereIsFinal() async throws {
    let fake = FakePitch()
    fake.refusesElsewhere = true
    let keeper = Keeper()
    keeper.token = "tw1.Brave Birch.snow.US"
    let clock = ManualClock()
    let pitch = try online(fake, keeper.cards, clock: clock)
    defer { pitch.close() }
    pitch.connect()
    #expect(await clock.run(.seconds(5), until: { pitch.stage == .elsewhere }))
    // a minute on, well past every retry wait (retryMax): still the one socket
    await clock.run(.seconds(60))
    #expect(fake.links.count == 1, "never tried again")
  }

  @Test func aPlayerToldElsewhereStopsAndAWatcherWatchesOn() async throws {
    let fake = FakePitch()
    // Both clients already have their card. A slow initial card request can trigger a
    // rejoin, replacing the very connection this test sends the server error to.
    let token = "tw1.Brave Birch.snow.US"
    let cards = PitchCards(current: { token }, renew: { token })
    let clock = ManualClock()
    let player = try online(fake, cards, create: true, clock: clock)
    defer { player.close() }
    player.connect()
    #expect(await clock.run(.seconds(5), until: { player.stage == .lobby }))
    let watcher = try online(fake, cards, watch: true)
    defer { watcher.close() }
    watcher.connect()
    try await soon { watcher.stage == .lobby || watcher.stage == .match }
    let said = JS.object([("t", .string("error")), ("code", .string("elsewhere")), ("message", .string("in use"))])
    let watchLink = try #require(fake.links(of: watcher.pitch.you).last)
    let playerLink = try #require(fake.links(of: player.pitch.you).last)
    watchLink.push(said)
    playerLink.push(said)
    #expect(await clock.run(.seconds(5), until: { player.stage == .elsewhere }))
    #expect(player.pitch.elsewhere)
    // a minute on, well past every retry wait (retryMax)
    await clock.run(.seconds(60))
    #expect(fake.links(of: "Player_Member").count == 1, "never reconnected")
    #expect(watcher.pitch.isJoined && watcher.stage != .elsewhere && !watcher.pitch.elsewhere)
  }
}

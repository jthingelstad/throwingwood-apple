import Foundation
import Testing

@testable import KubbPitch

/// Badges and chips belong to one account across Kubb and its modes, and no game is lost to
/// a bad connection.
// ci-reads: AccountStore, SoloRecordings, PitchDoor, ChipsCalls
@Suite(.tags(.everyChange)) @MainActor struct AccountRewardsTests {
  let base = URL(string: "http://127.0.0.1:8798/api/")!
  let id = "AAAAAAAAAAAAAAAA"
  let code = "k7mpq2rstwxy"

  private func scratch() throws -> (UserDefaults, () -> Void) {
    let name = "rewards-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    return (defaults, { defaults.removePersistentDomain(forName: name) })
  }

  private func signedIn() -> MemoryAccountSession {
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "\(id).tokentokentoken")
    return session
  }

  @Test func noConnectionIsNoTry() async throws {
    let (defaults, done) = try scratch()
    defer { done() }
    let queue = SoloRecordings(defaults: defaults)
    let game = queue.begin(owner: "anna", message: "{}")
    for code in ["closed", "timeout", "unavailable", "failed", "slow-down"] {
      _ = await queue.send(game, current: "anna") { _, _, _ in throw PitchError(code) }
      await queue.retry(current: { "anna" }) { _, _, _ in throw PitchError(code) }
    }
    _ = await queue.send(game, current: "anna") { _, _, _ in throw CancellationError() }
    let sent = await queue.retry(current: { "anna" }) { _, _, _ in try JSONNode.parse(#"{"ok":true}"#) }
    #expect(sent == 1, "still there once the network is back")
  }

  /// Opened with no connection: the player is who the session was last for, until the api
  /// says otherwise.
  @Test func aSignedInPlayerIsKnownOffline() async throws {
    let (defaults, done) = try scratch()
    defer { done() }
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account"] = .init(body: cardedJSON)
    let session = signedIn()
    let api = AccountAPI(base: base, appVersion: "4.0.0", session: session, fetch: fake.fetch)
    let first = AccountStore(api: api, defaults: defaults)
    first.isOn = true
    await first.refresh()
    #expect(first.player?.id == id)
    let kept = try #require(defaults.data(forKey: KeptPlayer.key))
    #expect(!String(decoding: kept, as: UTF8.self).contains("@"), "no email is kept")

    let offline = AccountAPI(base: base, appVersion: "4.0.0", session: session, fetch: { _ in
      throw URLError(.notConnectedToInternet)
    })
    let second = AccountStore(api: offline, defaults: defaults)
    #expect(second.player == nil, "accounts are off")
    second.isOn = true
    await second.settle()
    #expect(second.account == nil && second.unreachable)
    #expect(second.player?.id == id && second.player?.card?.name == "Mighty Maple")

    // the session ended elsewhere: a guest, and nobody is kept
    let ended = FakeAccountAPI()
    ended.answers["GET /api/account"] = .init(status: 401, body: #"{"error":"signed-out","message":"no"}"#)
    let third = AccountStore(
      api: AccountAPI(base: base, appVersion: "4.0.0", session: session, fetch: ended.fetch), defaults: defaults)
    third.isOn = true
    var out = 0
    third.didSignOut.append { out += 1 }
    #expect(third.player?.id == id)
    await third.refresh()
    #expect(third.player == nil && third.checked && out > 0)
    #expect(defaults.data(forKey: KeptPlayer.key) == nil)
  }

  /// SIGN OUT EVERYWHERE took the token off the account; signing in here gives it again.
  @Test func theTokenIsGivenAgainAfterASessionEndedElsewhere() async throws {
    let (defaults, done) = try scratch()
    defer { done() }
    actor Count { var n = 0; func add() { n += 1 } }
    let count = Count()
    let calls = WatchCalls { _, _, _ in await count.add(); return try JSONNode.parse("{}") }
    let device = DeviceRegistration(store: defaults)
    await device.give(player: "p1", token: "ab01", sandbox: false, calls: calls) { true }
    await device.give(player: "p1", token: "ab01", sandbox: false, calls: calls) { true }
    #expect(await count.n == 1)
    device.ended()
    await device.give(player: "p1", token: "ab01", sandbox: false, calls: calls) { true }
    #expect(await count.n == 2)
  }

  /// A slow api opened a mode's pitch as Kubb: asked again until it says which mode.
  @Test func aPitchOpenedAsKubbFindsItsMode() async throws {
    let clock = ManualClock()
    let fake = FakeAccountAPI()
    let key = "GET /api/pitch/" + code
    fake.answers[key] = .init(status: 503, body: #"{"error":"unavailable","message":"no"}"#)
    let api = AccountAPI(base: base, appVersion: "4.0.0", session: MemoryAccountSession(), fetch: fake.fetch)
    let ask = Task { @MainActor in await PitchDoor.mode(of: code, api: api, clock: clock) }
    await clock.sleepers(1)
    fake.answers[key] = .init(body: #"{"pitch":{"code":"\#(code)","mode":"invite","variant":"baseball"}}"#)
    await clock.advance(by: .seconds(3))
    #expect(await ask.value == "baseball")
    #expect(fake.requests.count == 2)
    for (status, body) in [(200, #"{"pitch":{"code":"\#(code)","mode":"invite"}}"#), (404, "<html>"),
      (200, #"{"pitch":{"code":"\#(code)","mode":"invite","variant":"croquet"}}"#)]
    {
      fake.answers[key] = .init(status: status, body: body)
      #expect(await PitchDoor.mode(of: code, api: api) == nil, "the app is too old for it, or Kubb is")
    }
  }

  @Test func theLockerCountsEveryMode() async throws {
    let (_, exchanges) = try ApiExchangesTests.contract()
    let plain = try #require(exchanges.first { $0.id == "account-chips-any" })
    let env = ApiExchangesTests.Env(plain)
    let chips = try #require(try await ChipsCalls(send: env.send).mine(every: true))
    #expect(env.seen.requests.first?.url?.query == "variant=any")
    #expect(env.seen.requests.first?.url?.path == "/api/account/chips")
    #expect(chips.modes == [.init(id: "baseball", paid: 0, of: 2), .init(id: "power", paid: 0, of: 5), .init(id: "speed", paid: 0, of: 20)])
    #expect(chips.paid == 2 && chips.left == 3 && chips.allLeft == 30)
    #expect(LockerWords.cardLine(chips.balance, chips) == "chips · 30 more chip games today")
    #expect(chips.newest == chips.payments)
    #expect(chips.with(balance: 7).modes == chips.modes && chips.with(balance: 7).balance == 7)
  }

  @Test func aModesPaymentSaysWhich() throws {
    let node = try JSONNode.parse(#"""
      {"balance":45,"today":{"paid":0,"of":5},"recent":[],"modes":[{"variant":"croquet","today":{"paid":0,"of":3}},{"variant":"speed","today":{"paid":9,"of":null}},{"variant":"power","today":{"paid":7,"of":5}}],
       "payments":[{"at":2,"kind":"match","variant":"baseball","amount":40,"parts":{"played":20,"won":20},"opponent":"club","won":true,"standing":null}]}
      """#)
    let chips = try #require(MyChips.read(node))
    #expect(chips.modes == [.init(id: "power", paid: 5, of: 5)], "one this app lacks, or with no limit, is left out")
    let row = ChipsWords.row(try #require(chips.newest.first)) { _ in nil }
    #expect(row == ("Won against Club Bot", "Baseball Kubb · 20 played + 20 win"))
    #expect(MyChips(balance: 1, paid: 0, recent: chips.newest).newest == chips.newest, "an older api's are Kubb's")
  }

  @Test func anOlderApiIsAskedForKubbsChips() async throws {
    actor Paths { var list: [String] = []; func add(_ p: String) { list.append(p) } }
    let paths = Paths()
    let mine = try await ChipsCalls { path, _, _ in
      await paths.add(path)
      if path.contains("variant") { throw PitchError("bad-variant") }
      return try JSONNode.parse(ChipsTests.answer)
    }.mine(every: true)
    #expect(mine?.balance == 1240)
    #expect(await paths.list == ["account/chips?variant=any", "account/chips"])
  }

  /// A guest's mode games go to the account with the rest, are not in Your games, and take
  /// no place from Kubb's.
  @Test func aGuestsModeGamesAreKeptApart() throws {
    let (defaults, done) = try scratch()
    defer { done() }
    let store = GuestBackyardGames(defaults: defaults)
    let now = Calendar.current.startOfDay(for: Date()).addingTimeInterval(43_200)
    func game(_ i: Int, _ variant: String?) -> GuestBackyardGame {
      .init(at: Int(now.timeIntervalSince1970 * 1000) + i, won: true, vs: [], with: [], scene: nil,
            key: "\(variant ?? "kubb")\(i)", message: "{}", variant: variant)
    }
    for i in 0..<9 { store.keep(game(i, nil), now: now) }
    for i in 0..<5 { store.keep(game(i, "power"), now: now) }
    #expect(store.today(now: now).count == 8)
    let sent = store.reserve(for: "anna", now: now)
    #expect(sent.filter { $0.variant == nil }.count == 8)
    #expect(sent.filter { $0.variant == "power" }.count == 4)
    // a list from before the modes still reads
    let old = Data(#"[{"at":\#(Int(now.timeIntervalSince1970 * 1000)),"won":true,"vs":[],"with":[],"message":"{}"}]"#.utf8)
    defaults.set(old, forKey: GuestBackyardGames.key)
    #expect(store.today(now: now).count == 1)
  }

  @Test func aBestSaysFewerIsBetter() throws {
    let best = BoardBadge(id: "clean", family: "power", name: "Nothing wasted", words: "", kind: "mode-best",
                          levels: [14, 12, 10], count: 0, level: 0, earned: [:])
    #expect(best.target(12) == "12 batons or fewer")
  }
}

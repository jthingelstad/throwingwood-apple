import Foundation
import Testing

@testable import KubbPitch

@MainActor @Suite struct SteamPairTests {
  let fake = FakeAccountAPI()
  let session = MemoryAccountSession()
  let player = Account(id: "AAAAAAAAAAAAAAAA", email: "", newsletter: false, card: nil, tag: "#K7QM3RXT")
  let path = "POST /api/account/steam/pair/"
  let code = SteamPairCode("steam k7qm-3rxt")!

  func makeStore() -> AccountStore {
    session.save(name: "tw_session", value: "local", appleUser: "original")
    let api = AccountAPI(base: URL(string: "http://127.0.0.1:8798/api")!, appVersion: "test", session: session, fetch: fake.fetch)
    let store = AccountStore(api: api)
    // Restore the already authenticated player without scheduling a card renewal.
    store.update(player)
    return store
  }

  @Test func requireSteamPrefixAndAnExplicitSwitch() {
    #expect(code.value == "STEAM-K7QM-3RXT")
    for invalid in ["", "TV-K7QM-3RXT", "K7QM-3RXT", "STEAM-K7QM-3RXT2", "STEAM-IO01-3RXT", "STEAM-ß7Q-3RXT"] {
      #expect(SteamPairCode(invalid) == nil)
    }
    let off = RemoteSettings.parse(Data(#"{"schema":1,"social":{"steamPair":1}}"#.utf8))
    let on = RemoteSettings.parse(Data(#"{"schema":1,"social":{"steamPair":true}}"#.utf8))
    #expect(off?.socialOn(.steamPair) == false)
    #expect(on?.socialOn(.steamPair) == true)
  }

  @Test func approveAndWithdrawNeverReplaceThePhoneSession() async throws {
    let store = makeStore()
    fake.answers[path + "approve"] = .init(body: #"{"approved":true,"expires":4102444800000}"#)
    fake.answers[path + "cancel"] = .init(body: #"{"cancelled":true}"#)
    let end = try await store.approveSteam(player: player.id, code: code)
    #expect(end.timeIntervalSince1970 == 4102444800)
    #expect(store.pendingSteam?.code == code && store.pendingSteam?.expires == end)
    try await store.cancelSteam(player: player.id, code: code)
    #expect(store.pendingSteam == nil)
    #expect(fake.requests.count == 2)
    for (i, request) in fake.requests.enumerated() {
      #expect(request.value(forHTTPHeaderField: AccountAPI.inUseHeader) == nil)
      #expect(request.value(forHTTPHeaderField: "Cookie") == "tw_session=local")
      #expect(request.url?.query == nil)
      #expect(try fake.body(i)["code"]?.string == code.value)
      #expect(try fake.body(i)["account"]?.string == player.id)
      #expect(try fake.body(i)["poll"] == nil)
    }
    #expect(store.account == player && session.appleUser == "original")
  }

  @Test func rejectWrongPlayerExpiredProofAndAmbiguousReplies() async throws {
    let store = makeStore()
    await #expect(throws: PitchError.self) { try await store.approveSteam(player: "other", code: code) }
    await #expect(throws: PitchError.self) { try await store.cancelSteam(player: "other", code: code) }
    #expect(fake.requests.isEmpty)
    for response in [
      FakeAccountAPI.Answer(status: 403, body: #"{"error":"email-required"}"#),
      .init(status: 409, body: #"{"error":"pair-expired"}"#),
      .init(body: #"{"approved":true}"#),
    ] {
      fake.answers[path + "approve"] = response
      await #expect(throws: PitchError.self) { try await store.approveSteam(player: player.id, code: code) }
    }
    #expect(store.account == player)
    #expect(store.pendingSteam?.code == code && store.pendingSteam?.expires == nil)
    store.sessionEnded()
    #expect(store.pendingSteam == nil)
  }
}

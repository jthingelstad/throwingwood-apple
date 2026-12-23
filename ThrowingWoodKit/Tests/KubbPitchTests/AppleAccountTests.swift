import Foundation
import Testing

@testable import KubbPitch

// ci-reads: AccountStore
@Suite @MainActor struct AppleAccountTests {
  let fake = FakeAccountAPI()
  let session = MemoryAccountSession()
  let id = "AAAAAAAAAAAAAAAA"
  let cookie = "tw_session=AAAAAAAAAAAAAAAA.tokentokentoken; Path=/; HttpOnly; SameSite=Lax"
  let player = #"{"account":{"id":"AAAAAAAAAAAAAAAA","email":"first@example.test","recoveryEmail":"backup@example.test","linked":["apple","steam"],"card":{"name":"Brave Birch","king":"snow"}},"made":false}"#

  func makeAPI() -> AccountAPI {
    fake.answers["POST /api/account/apple/challenge"] = .init(
      body: #"{"state":"once","nonce":"new","verifier":"local","audience":"app","expires":4102444800000}"#)
    return AccountAPI(base: URL(string: "http://127.0.0.1:8798/api")!, appVersion: "test", session: session, fetch: fake.fetch)
  }

  @Test func returningPlayerAndColdLaunch() async throws {
    let api = makeAPI()
    fake.answers["POST /api/account/apple/verify"] = .init(body: player, cookie: cookie)
    let flow = try await AppleAttempt(api: api, audience: "app")
    #expect(flow.state == "once" && flow.nonce == "new")
    let result = try await flow.verify(state: "once", identityToken: "identity", code: "code", user: "device")
    guard case .signedIn(let account) = result else { Issue.record("Expected a returning player"); return }
    #expect(account.id == id && account.card?.name == "Brave Birch")
    #expect(account.recoveryEmail == "backup@example.test")
    #expect(account.linked == ["apple", "steam"])
    #expect(session.appleUser == "device")
    #expect(try fake.body(1)["verifier"]?.string == "local")
    #expect(try fake.body(1)["user"] == nil)
    #expect(fake.requests[1].value(forHTTPHeaderField: "Origin") == nil)
    let store = AccountStore(api: api)
    var hooked: [String] = []
    store.didSignIn.append { hooked.append($0.id) }
    store.signedIn(account)
    #expect(hooked == [id])
    fake.answers["GET /api/account"] = .init(body: player)
    let cold = AccountStore(api: makeAPI())
    cold.appleAuthorized = { $0 == "device" }
    await cold.refresh()
    #expect(cold.account == account)
    cold.appleAuthorized = { _ in throw PitchError("closed") }
    await cold.refresh()
    #expect(cold.signedIn)
    fake.answers["POST /api/account/signout"] = .init(status: 204)
    cold.appleAuthorized = { _ in false }
    await cold.refresh()
    #expect(!cold.signedIn && !api.holdsSession && session.appleUser == nil)
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.email")
    await cold.refresh()
    #expect(cold.signedIn && session.appleUser == nil)
  }

  @Test func aChangedCredentialCannotSignOutAnEmailSession() async throws {
    let api = makeAPI()
    let store = AccountStore(api: api)
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.apple", appleUser: "old")
    store.appleAuthorized = { _ in
      session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.email")
      return false
    }
    await store.refresh()
    #expect(session.appleUser == nil && api.sessionCookie == "tw_session=AAAAAAAAAAAAAAAA.email")
    #expect(fake.requests.isEmpty)
  }

  @Test func wrongClientWrongStateAndCancellation() async throws {
    let api = makeAPI()
    await #expect(throws: PitchError.self) { try await AppleAttempt(api: api, audience: "web") }
    let flow = try await AppleAttempt(api: api, audience: "app")
    await #expect(throws: PitchError.self) {
      try await flow.verify(state: "different", identityToken: "x", code: "code", user: "local")
    }
    fake.answers["POST /api/account/apple/cancel"] = .init(body: #"{"cancelled":true}"#)
    await flow.cancel()
    await #expect(throws: PitchError.self) {
      try await flow.verify(state: "once", identityToken: "x", code: "code", user: "local")
    }
    #expect(!api.holdsSession)
    #expect(fake.requests.map { $0.url!.lastPathComponent } == ["challenge", "challenge", "cancel"])
  }

  @Test func unlinkedRequiresExplicitCreationAndOneUse() async throws {
    let api = makeAPI()
    fake.answers["POST /api/account/apple/verify"] = .init(body: #"{"unlinked":true,"canCreate":true}"#)
    fake.answers["POST /api/account/apple/create"] = .init(
      body: #"{"made":true,"account":{"id":"AAAAAAAAAAAAAAAA","email":"new@example.test","linked":["apple"]}}"#, cookie: cookie)
    let flow = try await AppleAttempt(api: api, audience: "app")
    let choice = try await flow.verify(state: "once", identityToken: "x", code: "code", user: "device")
    guard case .unlinked(true) = choice else { Issue.record("Expected a choice"); return }
    #expect(!api.holdsSession)
    let account = try await flow.create()
    #expect(account.id == id && account.card == nil && session.appleUser == "device")
    await #expect(throws: PitchError.self) { try await flow.create() }
    #expect(fake.requests.count == 3)
  }

  @Test func linkKeepsTheEmailCookieAndChecksThePlayer() async throws {
    let api = makeAPI()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.email")
    let store = AccountStore(api: api)
    fake.answers["GET /api/account"] = .init(body: accountJSON)
    await store.refresh()
    let flow = try await AppleAttempt(api: api, audience: "app", accountID: id)
    fake.answers["POST /api/account/apple/verify"] = .init(body: #"{"confirm":true,"account":"AAAAAAAAAAAAAAAA"}"#)
    let result = try await flow.verify(state: "once", identityToken: "x", code: "code", user: "device")
    guard case .confirmLink = result else { Issue.record("Expected confirmation"); return }
    #expect(store.account?.linked.isEmpty == true)
    await #expect(throws: PitchError.self) { try await store.linkApple(flow, player: "other") }
    fake.answers["GET /api/account"] = .init(body: player)
    fake.answers["POST /api/account/apple/link"] = .init(body: #"{"linked":true}"#)
    try await store.linkApple(flow, player: id)
    #expect(store.account?.id == id && store.account?.linked.contains("apple") == true)
    #expect(session.appleUser == nil && api.sessionCookie == "tw_session=AAAAAAAAAAAAAAAA.email")
  }

  @Test func unknownEmailAlsoRequiresAChoice() async throws {
    let api = makeAPI()
    fake.answers["POST /api/account/verify"] = .init(status: 409, body: #"{"error":"no-player","proof":"choice"}"#)
    fake.answers["POST /api/account/create"] = .init(body: accountJSON, cookie: cookie)
    do {
      _ = try await api.verified(email: "player@example.test", code: "123456", existing: true)
      Issue.record("Expected a choice")
    } catch let choice as EmailChoice {
      #expect(!api.holdsSession)
      #expect(try fake.body(0)["intent"]?.string == "existing")
      let account = try await api.create(email: "player@example.test", choice: choice)
      #expect(try fake.body(1)["proof"]?.string == "choice")
      #expect(account.id == id && session.appleUser == nil)
    }
  }

  @Test func recoveryAndDisconnectUseTheOriginalPlayer() async throws {
    let api = makeAPI()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.email")
    let store = AccountStore(api: api)
    fake.answers["GET /api/account"] = .init(body: accountJSON)
    await store.refresh()
    fake.answers["POST /api/account/recovery/start"] = .init(status: 202, body: #"{"sent":true}"#)
    fake.answers["POST /api/account/recovery/verify"] = .init(body: player)
    try await store.recovery(player: id, email: "backup@example.test")
    try await store.recovery(player: id, email: "backup@example.test", code: "123 456")
    #expect(store.account?.recoveryEmail == "backup@example.test")
    fake.answers["POST /api/account/disconnect/check"] = .init(body: #"{"ready":false,"reason":"independent-email"}"#)
    await #expect(throws: PitchError.self) { try await store.checkDisconnect(player: id, method: "apple") }
    #expect(store.account?.linked.contains("apple") == true)
    fake.answers["POST /api/account/disconnect/check"] = .init(body: #"{"ready":true}"#)
    try await store.checkDisconnect(player: id, method: "apple")
    fake.answers["POST /api/account/disconnect"] = .init(body: accountJSON)
    try await store.disconnect(player: id, method: "apple")
    #expect(store.account?.id == id && store.account?.linked.isEmpty == true)
  }

  /// The api's rule (web #816): Apple may be disconnected while any of the three is on,
  /// Steam with recovery alone; the other switches open neither.
  @Test func anOpenAppleSwitchIsEnoughToManageApple() throws {
    let parts: [SocialPart] = [.appleLink, .appleSignIn, .accountRecovery, .appleCreate, .steamPair]
    func player(_ linked: [String]) -> Account {
      var account = Account(id: id, email: "player@example.test", newsletter: false, card: nil)
      account.linked = linked
      return account
    }
    for bits in 0..<(1 << parts.count) {
      let on = Set(parts.indices.filter { bits & (1 << $0) != 0 }.map { parts[$0] })
      let apple = !on.isDisjoint(with: [.appleLink, .appleSignIn, .accountRecovery])
      let recovery = on.contains(.accountRecovery)
      #expect(player(["apple"]).manageable(on.contains) == (apple ? ["apple"] : []), "\(on)")
      #expect(player(["steam"]).manageable(on.contains) == (recovery ? ["steam"] : []), "\(on)")
      #expect(player(["steam", "apple"]).manageable(on.contains) == (apple ? ["apple"] : []) + (recovery ? ["steam"] : []), "\(on)")
      #expect(player([]).manageable(on.contains).isEmpty)
    }
  }
}

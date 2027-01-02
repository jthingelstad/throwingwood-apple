import Foundation
import Testing

@testable import KubbPitch

/// A stand-in for the api's account routes (backend/api/API.md "Accounts"): it records
/// each request, answers from a table by method and path, and sets the session cookie as
/// the api does.
final class FakeAccountAPI: @unchecked Sendable {
  struct Answer {
    var status = 200
    var body = "{}"
    var cookie: String?
  }
  private let lock = NSLock()
  private var _requests: [URLRequest] = []
  var answers: [String: Answer] = [:]
  var requests: [URLRequest] { lock.withLock { _requests } }

  var fetch: AccountAPI.Fetch {
    { [self] request in
      let key = "\(request.httpMethod ?? "GET") \(request.url!.path)"
      let answer: Answer = lock.withLock {
        _requests.append(request)
        return answers[key] ?? Answer(status: 404, body: #"{"error":"not-found","message":"no"}"#)
      }
      var headers = ["Content-Type": "application/json"]
      if let cookie = answer.cookie { headers["Set-Cookie"] = cookie }
      let response = HTTPURLResponse(
        url: request.url!, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: headers)!
      return (Data(answer.body.utf8), response)
    }
  }
  func body(_ i: Int) throws -> JSONNode {
    try JSONNode.parse(String(decoding: requests[i].httpBody ?? Data(), as: UTF8.self))
  }
}

let accountJSON =
  #"{"account":{"id":"AAAAAAAAAAAAAAAA","email":"player@example.com","newsletter":false,"card":null,"created":1}}"#
let cardedJSON =
  #"{"account":{"id":"AAAAAAAAAAAAAAAA","email":"player@example.com","newsletter":true,"card":{"name":"Mighty Maple","king":"snow","city":{"name":"Saint Paul","region":"Minnesota","country":"United States","lat":44.9,"lon":-93.1}},"created":1}}"#

// ci-reads: AccountStore
@Suite @MainActor struct AccountTests {
  let base = URL(string: "http://127.0.0.1:8798/api/")!

  /// Signed in on a new device: games on the account say they are no new player.
  @Test func gamesOnTheAccountShowTheModes() async throws {
    let name = "mode-history-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let fake = FakeAccountAPI()
    let api = AccountAPI(base: base, appVersion: "4.0.0", session: MemoryAccountSession(), fetch: fake.fetch)
    let store = AccountStore(api: api)
    let modes = ModeAccess(api: api, defaults: defaults)
    await modes.history(api: api) { store.account?.id }
    #expect(fake.requests.isEmpty && !modes.returning, "nobody signed in: nothing asked")
    store.signedIn(Account(id: "cedar", email: "", newsletter: false, card: nil))
    // no answer is asked again; none played is not
    await modes.history(api: api) { store.account?.id }
    fake.answers["GET /api/account/games"] = .init(body: #"{"games":[],"next":null}"#)
    await modes.history(api: api) { store.account?.id }
    await modes.history(api: api) { store.account?.id }
    #expect(fake.requests.filter { $0.url?.path == "/api/account/games" }.count == 2 && !modes.returning)
    store.signedIn(Account(id: "maple", email: "", newsletter: false, card: nil))
    fake.answers["GET /api/account/games"] = .init(body: #"{"games":[{"at":1,"kind":"device"}],"next":null}"#)
    await modes.history(api: api) { store.account?.id }
    #expect(modes.returning)
    #expect(ModeAccess(api: api, defaults: defaults).returning, "kept")
  }

  @Test func turnNoticeAccountAndUpgrade() async throws {
    let fake = FakeAccountAPI()
    let endpoint = "PUT /api/account/turn-notices"
    let path = "PUT /api/account/device"
    fake.answers[endpoint] = .init(body: #"{"account":{"id":"cedar","email":"cedar@example.test","turnNotices":false}}"#)
    fake.answers[path] = .init()
    let api = AccountAPI(base: base, appVersion: "4.0.0", session: MemoryAccountSession(), fetch: fake.fetch)
    let saved = try await api.setTurnNotices(false)
    #expect(saved.turnNotices == false)
    #expect(try fake.body(0)["on"]?.bool == false)
    #expect(fake.requests[0].value(forHTTPHeaderField: "x-throwing-wood-modes") == "4.1")
    let calls = WatchCalls(send: api.keptSend())
    try await calls.register(token: "ab01", sandbox: true)
    #expect(try fake.body(1)["modeTurns"]?.bool == true)
    #expect(try fake.body(1)["sandbox"]?.bool == true)
    let old = AccountAPI(base: base, appVersion: "3.3.0", session: MemoryAccountSession(), fetch: fake.fetch)
    try await WatchCalls(send: old.keptSend()).register(token: "ab01", sandbox: true)
    #expect(try fake.body(2)["modeTurns"] == nil)
    let key = PushToken.registration(player: "cedar", token: "ab01", sandbox: true)
    #expect(key != "cedar ab01")
    #expect(key != PushToken.registration(player: "cedar", token: "ab01", sandbox: false))
    #expect(PushToken.pitch(["pitch": "k7m2qx4pz9ab", "aps": ["alert": ["body": "Din tur"]]]) == "k7m2qx4pz9ab")
    #expect(PushToken.pitch(["pitch": "k7m2qx4pz9ab?observe=1"]) == nil)
  }

  @Test func remindersRejectAnotherAccountAndPreserveProfile() async throws {
    let fake = FakeAccountAPI()
    let endpoint = "PUT /api/account/turn-notices"
    let api = AccountAPI(base: base, appVersion: "4.0.0", session: MemoryAccountSession(), fetch: fake.fetch)
    let store = AccountStore(api: api)
    var player = Account(id: "cedar", email: "cedar@example.test", newsletter: true, card: nil)
    #expect(player.turnNotices == nil)
    player.turnNotices = true
    store.signedIn(player)
    await #expect(throws: CancellationError.self) { try await store.setTurnNotices(false, player: "oak") }
    #expect(fake.requests.allSatisfy { $0.url?.path != "/api/account/turn-notices" })
    fake.answers[endpoint] = .init(body: #"{"account":{"id":"oak","email":"oak@example.test","turnNotices":false}}"#)
    await #expect(throws: CancellationError.self) { try await store.setTurnNotices(false, player: "cedar") }
    #expect(store.account?.turnNotices == true)
    fake.answers[endpoint] = .init(body: #"{"account":{"id":"cedar","email":"cedar@example.test","turnNotices":false}}"#)
    try await store.setTurnNotices(false, player: "cedar")
    #expect(store.account?.turnNotices == false)
    #expect(store.account?.newsletter == true)
  }

  @Test func emailsAndCodesAreCheckedBeforeSend() {
    #expect(AccountInput.validEmail("someone@example.com"))
    #expect(AccountInput.validEmail("  someone@example.co.uk "))
    #expect(!AccountInput.validEmail("someone@example"))
    #expect(!AccountInput.validEmail("some one@example.com"))
    #expect(!AccountInput.validEmail("@example.com"))
    #expect(AccountInput.canSend(email: "someone@example.com") && !AccountInput.canSend(email: "someone@example"))
    #expect(AccountInput.validCode("123 456"))
    #expect(AccountInput.validCode("123-456"))
    #expect(!AccountInput.validCode("12345"))
    #expect(!AccountInput.validCode("12345a"))
    #expect(AccountInput.cleanCode("12 34-56") == "123456")
  }

  @Test func theSessionCookieIsReadFromSetCookie() {
    #expect(
      AccountCookie.change("__Host-tw_session=AAAAAAAAAAAAAAAA.abcdefghijklmnop; Path=/; HttpOnly; SameSite=Lax; Max-Age=7776000; Secure")
        == .set(name: "__Host-tw_session", value: "AAAAAAAAAAAAAAAA.abcdefghijklmnop"))
    #expect(
      AccountCookie.change("tw_session=AAAAAAAAAAAAAAAA.abcdefghijklmnop; Path=/; HttpOnly; SameSite=Lax; Max-Age=7776000")
        == .set(name: "tw_session", value: "AAAAAAAAAAAAAAAA.abcdefghijklmnop"))
    #expect(AccountCookie.change("__Host-tw_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0; Secure") == .cleared)
    #expect(AccountCookie.change("other=1; Path=/") == nil)
    #expect(AccountCookie.change(nil) == nil)
    // not ours: a longer name ending in it
    #expect(AccountCookie.change("x__Host-tw_session=AAAAAAAAAAAAAAAA.abc; Path=/") == nil)
  }

  /// The mail comes in the language of the screen that asked (API.md "Language").
  @Test func aSignInMailIsAskedForInTheScreensLanguage() async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/start"] = .init(status: 202, body: #"{"sent":true}"#)
    let api = AccountAPI(base: base, appVersion: "4.0.0", session: MemoryAccountSession(), fetch: fake.fetch)
    for language in GameLanguage.allCases {
      try await api.start(email: "player@example.com", newsletter: false, language: language)
      #expect(try fake.body(fake.requests.count - 1)["language"]?.string == language.rawValue)
    }
  }

  @Test func signingInKeepsTheSessionAndSendsItBack() async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/start"] = .init(status: 202, body: #"{"sent":true}"#)
    fake.answers["POST /api/account/verify"] = .init(
      body: accountJSON,
      cookie: "tw_session=AAAAAAAAAAAAAAAA.tokentokentoken; Path=/; HttpOnly; SameSite=Lax; Max-Age=7776000")
    fake.answers["GET /api/account"] = .init(body: accountJSON)
    let session = MemoryAccountSession()
    let api = AccountAPI(base: base, appVersion: "2.1.0", session: session, fetch: fake.fetch)
    #expect(try await api.me() == nil, "no session: nothing asked")
    #expect(fake.requests.isEmpty)
    try await api.start(email: " player@example.com ", newsletter: false)
    let start = try fake.body(0)
    #expect(start["email"]?.string == "player@example.com")
    #expect(start["over13"] == nil && start["newsletter"]?.bool == false, "no age box (Jamie, 2026-12-11)")
    #expect(start["language"] == nil, "only when the screen's is given")
    #expect(start["turnstile"] == nil, "no token yet (Jamie, 2026-12-09)")
    #expect(fake.requests[0].value(forHTTPHeaderField: "Origin") == nil)
    #expect(fake.requests[0].value(forHTTPHeaderField: "Cookie") == nil)
    let account = try await api.verify(email: "player@example.com", code: "123 456")
    #expect(account.email == "player@example.com" && account.card == nil)
    #expect(try fake.body(1)["code"]?.string == "123456")
    #expect(session.kept?.value == "AAAAAAAAAAAAAAAA.tokentokentoken")
    #expect(try await api.me()?.id == "AAAAAAAAAAAAAAAA")
    #expect(fake.requests[2].value(forHTTPHeaderField: "Cookie") == "tw_session=AAAAAAAAAAAAAAAA.tokentokentoken")
    #expect(fake.requests[2].httpShouldHandleCookies == false)
  }

  @Test func aVerifySaysWhetherItMadeTheAccount() async throws {
    // account_created counts on the api's made alone (the web's #359)
    let session = MemoryAccountSession()
    for (reply, made) in [(#"{"made":true,"account":"#, true), (#"{"made":false,"account":"#, false), (#"{"account":"#, false)] {
      let fake = FakeAccountAPI()
      let inner = accountJSON.dropFirst(#"{"account":"#.count)
      fake.answers["POST /api/account/verify"] = .init(body: reply + inner)
      let api = AccountAPI(base: base, appVersion: "2.1.0", session: session, fetch: fake.fetch)
      let answer = try await api.verified(email: "player@example.com", code: "123456")
      #expect(answer.made == made)
      #expect(answer.account.email == "player@example.com")
    }
  }

  @Test func aSignedOutAnswerForgetsTheSession() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account"] = .init(
      status: 401, body: #"{"error":"signed-out","message":"Signed out."}"#,
      cookie: "tw_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0")
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.gonegonegone")
    let api = AccountAPI(base: base, appVersion: "2.1.0", session: session, fetch: fake.fetch)
    #expect(try await api.me() == nil)
    #expect(session.kept == nil)
  }

  @Test func refusalsCarryTheApisCodeInTheGamesWords() async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/verify"] = .init(status: 400, body: #"{"error":"bad-code","message":"x"}"#)
    let api = AccountAPI(base: base, appVersion: "2.1.0", session: MemoryAccountSession(), fetch: fake.fetch)
    do {
      _ = try await api.verify(email: "player@example.com", code: "000000")
      Issue.record("a wrong code signs nobody in")
    } catch {
      #expect((error as? PitchError)?.code == "bad-code")
      #expect(AccountWords.of(error) == "That code isn't right. Check your email and try again.")
    }
    #expect(AccountWords.of(PitchError("closed")) == AccountWords.unreachable)
  }

  @Test func anExpiredCodeOrLinkSaysSoBehindCloudFront() async throws {
    // through CloudFront a 404's body is the site's HTML /404.html: the status decides
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/verify"] = .init(status: 404, body: "<!doctype html><title>Not found</title>")
    let api = AccountAPI(base: base, appVersion: "3.0.0", session: MemoryAccountSession(), fetch: fake.fetch)
    do {
      _ = try await api.verify(email: "player@example.com", code: "000000")
      Issue.record("an expired code signs nobody in")
    } catch {
      #expect((error as? PitchError)?.code == "expired")
    }
    do {
      _ = try await api.verify(token: String(repeating: "t", count: 43))
      Issue.record("an expired link signs nobody in")
    } catch {
      #expect((error as? PitchError)?.code == "expired")
    }
  }

  @Test func aCardSendsTheCityBackAsTheSearchGaveIt() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/places"] = .init(
      body:
        #"{"places":[{"name":"Saint Paul","region":"Minnesota","country":"United States","lat":44.9,"lon":-93.1}]}"#)
    fake.answers["PUT /api/account/card"] = .init(body: cardedJSON)
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    let api = AccountAPI(base: base, appVersion: "2.1.0", session: session, fetch: fake.fetch)
    #expect(try await api.places("S").isEmpty, "a search under two characters asks nothing")
    #expect(fake.requests.isEmpty)
    let places = try await api.places("Saint P")
    #expect(places.count == 1 && places[0].text == "Saint Paul, Minnesota, United States")
    #expect(fake.requests[0].url?.query == "q=Saint%20P")
    let account = try await api.saveCard(name: "Mighty Maple", king: "snow", city: places[0])
    let sent = try fake.body(1)
    #expect(sent["city"]?.raw == places[0].raw)
    #expect(sent["city"]?["lat"]?.double == 44.9)
    #expect(account.card == AccountCard(name: "Mighty Maple", king: "snow", city: places[0]))
    #expect(account.newsletter)
  }

  @Test func aCardWithNoCitySendsNull() async throws {
    // the city is optional (the web's #353, API.md "city optional"): REMOVE saves city null
    let fake = FakeAccountAPI()
    fake.answers["PUT /api/account/card"] = .init(
      body: #"{"account":{"id":"AAAAAAAAAAAAAAAA","email":"player@example.com","newsletter":true,"card":{"name":"Mighty Maple","king":"snow","city":null},"created":1}}"#)
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    let api = AccountAPI(base: base, appVersion: "2.1.0", session: session, fetch: fake.fetch)
    let account = try await api.saveCard(name: "Mighty Maple", king: "snow", city: nil)
    let sent = try fake.body(0)
    #expect(sent["city"]?.raw == JSONText.null)
    #expect(account.card == AccountCard(name: "Mighty Maple", king: "snow", city: nil))
  }

  @Test func signOutAndDeleteAnswerNoContent() async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/signout"] = .init(status: 204, body: "")
    fake.answers["DELETE /api/account"] = .init(status: 204, body: "")
    let session = MemoryAccountSession()
    let api = AccountAPI(base: base, appVersion: "2.1.0", session: session, fetch: fake.fetch)
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    try await api.signOut(everywhere: true)
    #expect(try fake.body(0)["everywhere"]?.bool == true)
    #expect(session.kept == nil)
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    try await api.remove()
    #expect(fake.requests[1].httpMethod == "DELETE")
    #expect(session.kept == nil)
  }

  @Test(arguments: [200, 401]) func anOldReplyCannotReplaceOrClearANewAccount(_ status: Int) async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account"] = status == 200
      ? .init(body: cardedJSON)
      : .init(status: 401, body: #"{"error":"signed-out"}"#, cookie: "tw_session=; Max-Age=0")
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.first")
    let gate = ReplyGate()
    let api = AccountAPI(base: base, appVersion: "3.0.0", session: session) { request in
      if request.url?.path == "/api/account" { await gate.pause() }
      return try await fake.fetch(request)
    }
    let store = AccountStore(api: api)
    let pending = Task { await store.refresh() }
    try await eventually { gate.release != nil }
    let next = try JSONNode.parse(accountJSON.replacingOccurrences(of: "AAAAAAAAAAAAAAAA", with: "BBBBBBBBBBBBBBBB"))
    session.save(name: "tw_session", value: "BBBBBBBBBBBBBBBB.second")
    store.signedIn(try #require(Account.read(next["account"])))
    gate.release?.resume()
    await pending.value
    #expect(session.kept?.value == "BBBBBBBBBBBBBBBB.second")
    #expect(store.account?.id == "BBBBBBBBBBBBBBBB")
    #expect(!store.wasSignedOut && !store.unreachable)
  }

  @Test func aLateSignOutCannotClearANewSignIn() async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/signout"] = .init(status: 204, cookie: "tw_session=; Max-Age=0")
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.first")
    let gate = ReplyGate()
    let api = AccountAPI(base: base, appVersion: "3.0.0", session: session) { request in
      if request.url?.path == "/api/account/signout" { await gate.pause() }
      return try await fake.fetch(request)
    }
    let store = AccountStore(api: api)
    let pending = Task { try? await store.signOut() }
    try await eventually { gate.release != nil }
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.second")
    store.signedIn(try #require(Account.read(JSONNode.parse(accountJSON)["account"])))
    gate.release?.resume()
    _ = await pending.value
    #expect(session.kept?.value == "AAAAAAAAAAAAAAAA.second")
    #expect(store.signedIn)
  }

  @MainActor private final class ReplyGate {
    var release: CheckedContinuation<Void, Never>?
    func pause() async { await withCheckedContinuation { release = $0 } }
  }

  @Test func theStoreRunsItsHooksAroundSignOut() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account"] = .init(body: cardedJSON)
    fake.answers["POST /api/account/card-token"] = .init(body: #"{"card":"tw1.Mighty Maple.snow.US","expires":4102444800000}"#)
    fake.answers["POST /api/account/signout"] = .init(status: 204, body: "")
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    let store = AccountStore(api: AccountAPI(base: base, appVersion: "2.1.0", session: session, fetch: fake.fetch))
    var cards: [String?] = []
    store.cardChanged.append { cards.append($0?.name) }
    await store.refresh()
    #expect(store.signedIn && store.checked)
    #expect(cards == ["Mighty Maple"])
    #expect(store.cards.current() == "tw1.Mighty Maple.snow.US")
    var order: [String] = []
    store.willSignOut.append {
      order.append("hook, signed in: \(session.kept != nil)")
    }
    try await store.signOut()
    order.append("out")
    #expect(order == ["hook, signed in: true", "out"])
    #expect(!store.signedIn && cards == ["Mighty Maple", nil])
    #expect(store.cards.current() == nil)
  }

  @Test func theCardKeeperRenewsAnOldCard() async throws {
    let clock = ManualClock()
    var asks = 0
    let keeper = CardKeeper(
      ask: { _, _ in
        asks += 1
        return ("tw1.card\(asks)", clock.date.addingTimeInterval(3600))
      }, clock: clock)
    #expect(keeper.current() == nil, "nothing held: this join goes without, one is asked for")
    #expect(await keeper.ensure() == "tw1.card1")
    #expect(keeper.current() == "tw1.card1")
    // a card held an hour is renewed on its own a minute before it gets old
    await clock.sleepers()
    await clock.advance(by: .seconds(3600 - CardKeeper.renewBefore - 61))
    #expect(asks == 1)
    await clock.advance(by: .seconds(2))
    #expect(await clock.until { asks == 2 && keeper.current() == "tw1.card2" })
    keeper.forget()
    #expect(keeper.current() == nil)
    #expect(await keeper.ensure() == nil)
    // a card with four minutes left is too old to show: the next join asks again
    var short = 0
    let old = CardKeeper(
      ask: { _, _ in
        short += 1
        return ("tw1.short\(short)", clock.date.addingTimeInterval(4 * 60))
      }, clock: clock)
    _ = await old.ensure()
    #expect(old.current() == nil)
    #expect(await clock.until { short == 2 })
  }

  /// A sign-out while a card is on its way: the answer that comes after is dropped, never
  /// shown on a join (Codex on #204).
  @Test func aCardAskedForBeforeASignOutIsDropped() async throws {
    var release: CheckedContinuation<Void, Never>?
    let keeper = CardKeeper(ask: { _, _ in
      await withCheckedContinuation { release = $0 }
      return ("tw1.old", Date().addingTimeInterval(3600))
    })
    let asked = Task { await keeper.ensure() }
    try await eventually { release != nil }
    keeper.forget()
    release?.resume()
    #expect(await asked.value == nil)
    #expect(keeper.current() == nil)
  }

  /// Opened on a pitch's link: the join asks for the card before the account's answer comes,
  /// and that answer does not ask for the same card again.
  @Test func theCardOfAFirstJoinIsAskedForOnce() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account"] = .init(body: cardedJSON)
    fake.answers["POST /api/account/card-token"] = .init(body: #"{"card":"tw1.Mighty Maple.snow.US","expires":4102444800000}"#)
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    let store = AccountStore(api: AccountAPI(base: base, appVersion: "4.3.4", session: session, fetch: fake.fetch))
    #expect(await store.cards.ensure() != nil)
    await store.refresh()
    await store.refresh()
    #expect(fake.requests.filter { $0.url?.path == "/api/account/card-token" }.count == 1)
  }

  /// The paused modes are good for five minutes when the app comes back; before a new game
  /// they are asked for.
  @Test func thePausedModesAreAskedForOnceInFiveMinutes() async throws {
    let name = "mode-fresh-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let fake = FakeAccountAPI()
    let api = AccountAPI(base: base, appVersion: "4.3.4", session: MemoryAccountSession(), fetch: fake.fetch)
    let clock = ManualClock()
    let modes = ModeAccess(api: api, defaults: defaults, clock: clock)
    func asked() -> Int { fake.requests.filter { $0.url?.path == "/api/modes" }.count }
    await modes.opened()
    #expect(asked() == 1, "no answer is asked again")
    fake.answers["GET /api/modes"] = .init(body: #"{"engine":"4.1","public":["baseball","power","speed"],"disabled":["power"],"beta":[]}"#)
    await modes.opened()
    await modes.opened()
    #expect(asked() == 2 && modes.paused("power"))
    await modes.refresh()
    #expect(asked() == 3)
    await clock.advance(by: .seconds(5 * 60))
    await modes.opened()
    #expect(asked() == 4)
  }

  /// A card made or changed on the web is signed again when the app asks who it is.
  @Test func aCardChangedElsewhereIsSignedAgainOnRefresh() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account"] = .init(body: accountJSON)
    fake.answers["POST /api/account/card-token"] = .init(status: 409, body: #"{"error":"no-card","message":"x"}"#)
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    let store = AccountStore(api: AccountAPI(base: base, appVersion: "2.1.0", session: session, fetch: fake.fetch))
    await store.refresh()
    #expect(await store.cards.ensure() == nil, "no card yet")
    fake.answers["GET /api/account"] = .init(body: cardedJSON)
    fake.answers["POST /api/account/card-token"] = .init(body: #"{"card":"tw1.Mighty Maple.snow.US","expires":4102444800000}"#)
    await store.refresh()
    #expect(store.cards.current() == "tw1.Mighty Maple.snow.US")
  }

  /// One device in use (web 3.2.25, API.md "The device in use"): every signed-in call
  /// says it plays (`x-throwing-wood-active: 1`, never without a session nor from the
  /// TV's), a card is asked for its pitch (`watch` for a watcher), and USE HERE.
  @Test func theDeviceInUseIsSaidOnTheCalls() async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/card-token"] = .init(body: #"{"card":"tw1.Mighty Maple.snow.US","expires":4102444800000}"#)
    fake.answers["POST /api/account/use-here"] = .init(body: #"{"here":true}"#)
    let session = MemoryAccountSession()
    let api = AccountAPI(base: base, appVersion: "3.2.0", session: session, fetch: fake.fetch)
    #expect(api.request("account").value(forHTTPHeaderField: "x-throwing-wood-active") == nil, "signed out: not said")
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    #expect(api.request("account").value(forHTTPHeaderField: "x-throwing-wood-active") == "1")
    _ = try await api.cardToken(pitch: "k7m2q4rstwx3")
    _ = try await api.cardToken(pitch: "k7m2q4rstwx3", watch: true)
    _ = try await api.cardToken()
    #expect(try fake.body(0)["pitch"]?.string == "k7m2q4rstwx3" && fake.body(0)["watch"] == nil)
    #expect(try fake.body(1)["watch"]?.bool == true)
    #expect(fake.requests[2].httpBody == nil, "off a pitch: no body")
    try await api.useHere()
    #expect(fake.requests[3].url?.path == "/api/account/use-here" && fake.requests[3].httpMethod == "POST")
    api.inUse = false
    #expect(api.request("account").value(forHTTPHeaderField: "x-throwing-wood-active") == nil, "the TV's is apart")
  }

  /// `409 active-elsewhere`: no card and `elsewhere`, not `none` (the next join asks
  /// again); another pitch asks afresh for it; a card that comes clears it.
  @Test func theCardKeeperHearsAnotherDeviceInUse() async throws {
    var answer: Result<(card: String, expires: Date), PitchError> = .failure(PitchError("active-elsewhere"))
    var asked: [String] = []
    let keeper = CardKeeper(ask: { pitch, watch in
      asked.append("\(pitch ?? "-") \(watch)")
      return try answer.get()
    })
    keeper.use(pitch: "k7m2q4rstwx3", watch: false)
    #expect(await keeper.ensure() == nil && keeper.elsewhere)
    #expect(keeper.current() == nil)
    answer = .success(("tw1.Mighty Maple.snow.US", Date().addingTimeInterval(3600)))
    #expect(await keeper.ensure() == "tw1.Mighty Maple.snow.US" && !keeper.elsewhere, "asked again, not none")
    keeper.use(pitch: "k7m2q4rstwx3", watch: false)
    #expect(keeper.current() == "tw1.Mighty Maple.snow.US", "the same pitch keeps its card")
    keeper.use(pitch: "m3n4p5q6r7s8", watch: true)
    #expect(await keeper.ensure() == "tw1.Mighty Maple.snow.US")
    #expect(asked == ["k7m2q4rstwx3 false", "k7m2q4rstwx3 false", "m3n4p5q6r7s8 true"])
  }

  @Test func theSocialSwitchesAreOnOnlyWhenExactlyTrue() throws {
    let file = #"""
      {"schema":1,"ios":{"appStore":"2.0.0","onlinePlay":null,"supported":null},
       "social":{"accounts":true,"kidMode":true,"pitches":1,"badges":false,"names":true}}
      """#
    let settings = try #require(RemoteSettings.parse(Data(file.utf8)))
    #expect(settings.social == [.accounts, .names])
    // a switch this build has no part for (kidMode: Kid mode is gone) is ignored
    #expect(settings.socialOn(.accounts) && !settings.socialOn(.pitches))
    let none = try #require(RemoteSettings.parse(Data(#"{"schema":1}"#.utf8)))
    #expect(none.social.isEmpty)
  }
}

/// Revision 3 (PROTOCOL.md section 3b and section 12 item 16): `rev: 3` and the card on a
/// player's join; nothing new on a 2.0-style client; an expired card answered on `joined`.
@Suite @MainActor struct Revision3Tests {
  @Test func aClientNotToldSpeaksRevisionTwoByteForByte() async throws {
    let fake = FakePitch()
    let a = try makeClient(fake.factory, store: MemoryID("Member_A1"))
    defer { a.close() }
    a.card = { "tw1.Mighty Maple.snow.US" }  // ignored without speaksCards
    a.connect()
    try await a.ready()
    let join = try #require(fake.links(of: "Member_A1").first?.sent("join").first)
    #expect(join["rev"]?.int == 2 && join["card"] == nil)
    #expect(a.cardStatus == nil && a.joinedRevision == 2)
  }

  @Test func aSignedInPlayerShowsItsCard() async throws {
    let fake = FakePitch()
    let a = try makeClient(fake.factory, store: MemoryID("Member_A1"))
    let b = try makeClient(fake.factory, store: MemoryID("Member_B1"))
    defer {
      a.close()
      b.close()
    }
    a.speaksCards = true
    a.card = { "tw1.Mighty Maple.snow.US" }
    b.speaksCards = true  // signed out: rev 3, no card
    a.connect()
    try await a.ready()
    b.connect()
    try await b.ready()
    let joinA = try #require(fake.links(of: "Member_A1").first?.sent("join").first)
    #expect(joinA["rev"]?.int == 3 && joinA["card"]?.string == "tw1.Mighty Maple.snow.US")
    let joinB = try #require(fake.links(of: "Member_B1").first?.sent("join").first)
    #expect(joinB["rev"]?.int == 3 && joinB["card"] == nil)
    #expect(a.cardStatus?.taken == true && b.cardStatus == nil)
    let seen = b.members.first { $0["id"]?.string == "Member_A1" }
    #expect(MemberCard.of(seen) == MemberCard(name: "Mighty Maple", king: "snow", country: "US"))
    #expect(MemberCard.of(b.members.first { $0["id"]?.string == "Member_B1" }) == nil)
  }

  /// A watcher joins with its card (web #404): the pitch server names it by the card
  /// and seats nobody for it.
  @Test func aWatcherJoinsWithItsCard() async throws {
    let fake = FakePitch()
    let host = try makeClient(fake.factory, store: MemoryID("Member_A1"))
    defer { host.close() }
    host.connect()
    try await host.ready()
    let w = try makeClient(fake.factory, store: MemoryID("Watcher_1"), observing: true)
    defer { w.close() }
    w.speaksCards = true
    w.card = { "tw1.Mighty Maple.snow.US" }
    w.connect()
    try await w.ready()
    let join = try #require(fake.links.last?.sent("join").first)
    #expect(join["rev"]?.int == 3 && join["card"]?.string == "tw1.Mighty Maple.snow.US")
    #expect(join["role"]?.string == "observer")
  }

  @Test func anExpiredCardIsRenewedAndJoinedAgain() async throws {
    let fake = FakePitch()
    let a = try makeClient(fake.factory, store: MemoryID("Member_A1"))
    defer { a.close() }
    var token = "tw1.expired.snow.US"
    var told: [(Bool, String?)] = []
    a.speaksCards = true
    a.card = { token }
    a.onCard = { taken, why in
      told.append((taken, why))
      if why == "expired" {
        token = "tw1.Mighty Maple.snow.US"
        a.rejoin()
      }
    }
    a.connect()
    try await a.ready()
    try await eventually { a.cardStatus?.taken == true }
    #expect(told.count == 2 && told[0].1 == "expired" && told[1].0)
    #expect(fake.links(of: "Member_A1").count == 2, "joined again on a new socket")
    #expect(fake.links(of: "Member_A1").last?.sent("join").first?["card"]?.string == "tw1.Mighty Maple.snow.US")
  }
}

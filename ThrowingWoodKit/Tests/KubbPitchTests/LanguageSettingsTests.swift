import Foundation
import Testing

@testable import KubbPitch

// ci-reads: LanguageSettings AccountStore
@MainActor @Suite(.tags(.everyChange)) struct LanguageSettingsTests {
  private let base = URL(string: "http://127.0.0.1:8798/api/")!
  private let session = MemoryAccountSession()
  private let player = "AAAAAAAAAAAAAAAA"
  private let path = "PUT /api/account/language"
  private let fake = FakeAccountAPI()
  private let suite = "LanguageTests." + UUID().uuidString

  private func store(gate: Gate? = nil) -> AccountStore {
    let api = AccountAPI(base: base, appVersion: "test", session: session) { [fake] request in
      if request.url?.path == gate?.path { await gate?.pause() }
      return try await fake.fetch(request)
    }
    return AccountStore(api: api, defaults: UserDefaults(suiteName: suite)!, languages: ["it", "de-AT", "sv-SE"])
  }

  private func signIn() { session.save(name: "tw_session", value: player + ".first") }

  private func reply(_ fields: String = "") -> FakeAccountAPI.Answer {
    .init(body: #"{"account":{"id":"AAAAAAAAAAAAAAAA","email":"guest@example.test"\#(fields)}} "#)
  }

  private func current(_ fields: String = "") throws -> Account {
    try #require(Account.read(JSONNode.parse(reply(fields).body)["account"]))
  }

  /// The five web account-language exchanges with transport headers omitted.
  /// Keep the older global exchange pin until that contract moves to 4.x.
  @Test func webAccountLanguageExchanges() async throws {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/language-exchanges", withExtension: "json"))
    let rows = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]])
    #expect(rows.count == 5)
    signIn()
    let api = AccountAPI(base: base, appVersion: "test", session: session, fetch: fake.fetch)
    for (i, row) in rows.enumerated() {
      let fields = try #require(row["body"] as? [String: Any])
      let id = try #require(fields["account"] as? String)
      let status = try #require(row["status"] as? Int)
      let reply = try #require(row["reply"] as? [String: Any])
      let data = try JSONSerialization.data(withJSONObject: reply)
      fake.answers[path] = .init(status: status, body: String(decoding: data, as: UTF8.self))
      if status == 200 {
        let code = try #require(fields["deviceLanguage"] as? String)
        let device = try #require(GameLanguage(rawValue: code))
        let choice = (fields["language"] as? String).flatMap(GameLanguage.init(rawValue:))
        let change: AccountAPI.LanguageUpdate = fields["language"] == nil ? .deviceOnly : .selection(choice)
        let saved = try await api.saveLanguage(for: id, change, device: device)
        #expect(saved.deviceLanguage == device)
        #expect(saved.language == (fields["language"] == nil ? .sv : choice))
      } else {
        // Malformed inputs cannot be represented by the typed picker.
        let language = try #require(fields["language"] as? String)
        do {
          try await api.send("account/language", method: "PUT",
            body: .object([("account", .string(id)), ("language", .string(language))]))
          Issue.record("The reference server rejected this request")
        } catch let error as PitchError {
          #expect(error.code == reply["error"] as? String)
        }
      }
      let request = fake.requests[i]
      #expect(request.httpMethod == "PUT" && request.url?.path == "/api/account/language")
      let sent = try JSONSerialization.jsonObject(with: #require(request.httpBody))
      #expect(NSDictionary(dictionary: fields).isEqual(sent))
    }
  }

  @Test func automaticUsesDeviceOrderAndIsNeverTheGuestOverride() async throws {
    defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
    #expect(GameLanguage.preferred(["it-IT", "sv_FI", "en-GB"]) == .sv)
    #expect(GameLanguage.preferred(["en-US", "de"]) == .en)
    #expect(GameLanguage.preferred(["fr-CA", "nl"]) == .fr)
    #expect(GameLanguage.preferred(["it-IT", "fi"]) == .en)
    #expect(GameLanguage.preferred([]) == .en)
    let app = store()
    #expect(app.language.selection == nil && app.language.effective == .de)
    app.language.select(.sv)
    #expect(store().language.selection == .sv && fake.requests.isEmpty)
    signIn()
    fake.answers["GET /api/account/home"] = reply(#","language":"en","deviceLanguage":"de""#)
    await app.refresh()
    #expect(app.language.selection == .en && app.language.effective == .en)
    app.language.systemChanged(["sv-FI"])
    #expect(app.language.effective == .en)
    #expect(fake.requests.count == 1)
    fake.answers["POST /api/account/signout"] = .init(status: 204, cookie: "tw_session=; Max-Age=0")
    try await app.signOut()
    #expect(app.language.selection == .sv)
    app.language.select(nil)
    #expect(store().language.selection == nil)
  }

  @Test func spanishRegionsUseOneAccountAndDeviceCode() async throws {
    defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
    #expect(GameLanguage.preferred(["it-IT", "es-MX", "sv-SE"]) == .es)
    #expect(GameLanguage.preferred(["es-ES"]) == .es)
    #expect(GameLanguage.preferred(["de", "es-419"]) == .de)
    #expect(GameLanguage.preferred(["ES_ar"]) == .es)
    let app = store()
    app.language.select(.es)
    #expect(store().language.selection == .es)

    signIn()
    fake.answers["GET /api/account/home"] = reply(#","language":"en""#)
    await app.refresh()
    #expect(app.language.effective == .en)
    fake.answers[path] = reply(#","language":"es","deviceLanguage":"de""#)
    app.language.select(.es)
    await app.language.settled()
    let selected = try fake.body(1)
    #expect(selected["account"]?.string == player && selected["language"]?.string == "es")
    #expect(selected["deviceLanguage"]?.string == "de")
    #expect(app.account?.language == .es && !app.language.failed)

    fake.answers[path] = reply(#","deviceLanguage":"de""#)
    app.language.select(nil)
    await app.language.settled()
    fake.answers[path] = reply(#","deviceLanguage":"es""#)
    app.language.systemChanged(["es-MX"])
    await app.language.settled()
    let report = try fake.body(3)
    #expect(report["language"] == nil && report["deviceLanguage"]?.string == "es")
    #expect(app.account?.deviceLanguage == .es && app.language.effective == .es)
    app.language.systemChanged(["es-ES"])
    #expect(fake.requests.count == 4)
  }

  @Test func deviceReportsOmitTheChoiceAndExplicitAutomaticSendsNull() async throws {
    let app = store()
    signIn()
    fake.answers["GET /api/account/home"] = reply()
    fake.answers[path] = reply(#","deviceLanguage":"de""#)
    await app.refresh()
    await app.language.settled()
    #expect(app.signedIn && app.account?.deviceLanguage == .de)
    let device = try fake.body(1)
    #expect(device["language"] == nil)
    #expect(device["account"]?.string == player && device["deviceLanguage"]?.string == "de")
    fake.answers["GET /api/account/home"] = reply(#","deviceLanguage":"de""#)
    await app.refresh()
    app.language.systemChanged(["de-DE"])
    await app.language.settled()
    #expect(fake.requests.count == 3)

    fake.answers[path] = reply(#","language":"sv","deviceLanguage":"de""#)
    app.language.select(.sv)
    #expect(app.language.saving && app.language.effective == .sv)
    app.language.select(.en)
    await app.language.settled()
    let selected = try fake.body(3)
    #expect(selected["language"]?.string == "sv" && selected["account"]?.string == player)
    #expect(selected["deviceLanguage"]?.string == "de")
    #expect(app.account?.language == .sv && !app.language.failed)
    fake.answers[path] = reply(#","deviceLanguage":"de""#)
    app.language.select(nil)
    await app.language.settled()
    #expect(try fake.body(4)["language"]?.kind == .null)
    #expect(app.account?.language == nil && app.language.effective == .de)
    fake.answers[path] = reply(#","deviceLanguage":"sv""#)
    app.language.systemChanged(["sv-SE"])
    await app.language.settled()
    #expect(try fake.body(5)["language"] == nil)
    #expect(app.account?.deviceLanguage == .sv && app.language.effective == .sv)
    #expect(fake.requests.dropFirst().filter { $0.httpMethod == "PUT" }.count == 4)
  }

  @Test func anOlderServerAndAFailedSaveDoNotBlockSignInOrChangeTheChoice() async throws {
    let app = store()
    signIn()
    fake.answers["GET /api/account/home"] = reply()
    await app.refresh()
    await app.language.settled() // a 3.x server has no language endpoint
    #expect(app.signedIn && !app.language.failed && !app.unreachable)
    fake.answers[path] = .init(status: 503, body: #"{"error":"unavailable"}"#)
    app.language.select(.en)
    #expect(app.language.effective == .en)
    await app.language.settled()
    #expect(app.signedIn && app.language.failed && app.language.effective == .de)
    #expect(!app.language.saving && app.account?.language == nil)
    fake.answers[path] = .init(status: 409, body: #"{"error":"account-changed"}"#)
    app.language.select(.sv)
    await app.language.settled()
    #expect(app.language.failed && app.account?.id == player)
    fake.answers[path] = reply(#","language":"sv","deviceLanguage":"de""#)
    app.language.select(.sv)
    await app.language.settled()
    #expect(app.account?.language == .sv && !app.language.failed)
  }

  private final class Gate: Sendable {
    let path: String
    @MainActor var release: CheckedContinuation<Void, Never>?
    init(_ path: String) { self.path = path }
    @MainActor func pause() async { await withCheckedContinuation { release = $0 } }
  }

  @Test func aLateDeviceReportCannotUndoAnExplicitChoiceFromAnotherScreen() async throws {
    let gate = Gate("/api/account/language")
    let app = store(gate: gate)
    signIn()
    fake.answers["GET /api/account/home"] = reply()
    fake.answers[path] = reply(#","deviceLanguage":"de""#)
    await app.refresh()
    let waiting = Task { await app.language.settled() }
    try await eventually { gate.release != nil }
    #expect(app.signedIn && !app.language.saving)
    fake.answers["GET /api/account/home"] = reply(#","language":"sv""#)
    await app.refresh()
    gate.release?.resume()
    await waiting.value
    #expect(app.language.selection == .sv && app.account?.language == .sv)
  }

  @Test func aNewCookieBeforeDispatchCannotReceiveTheOldPlayersChoice() async throws {
    let app = store()
    signIn()
    fake.answers["GET /api/account/home"] = reply(#","language":"en""#)
    await app.refresh()
    app.language.select(.sv)
    session.save(name: "tw_session", value: "BBBBBBBBBBBBBBBB.second")
    await app.language.settled()
    #expect(!app.language.saving && app.language.effective == .en)
    #expect(!fake.requests.contains { $0.httpMethod == "PUT" })
  }

  @Test func lateSaveCannotAffectANewSession() async throws {
    let gate = Gate("/api/account/language")
    let app = store(gate: gate)
    signIn()
    fake.answers[path] = reply(#","language":"sv","deviceLanguage":"de""#)
    app.signedIn(try current(#","language":"en""#))
    app.language.select(.sv)
    let waiting = Task { await app.language.settled() }
    try await eventually { gate.release != nil }
    session.save(name: "tw_session", value: "BBBBBBBBBBBBBBBB.second")
    var other = Account(id: "BBBBBBBBBBBBBBBB", email: "other@example.test", newsletter: false, card: nil)
    other.language = .de
    app.signedIn(other)
    gate.release?.resume()
    await waiting.value
    #expect(app.account?.id == "BBBBBBBBBBBBBBBB" && app.language.effective == .de)
    #expect(!app.language.saving && !app.language.failed)
  }

  @Test func staleProfileUpdatesCannotSwitchPlayersOrReviveASignedOutSession() async throws {
    signIn()
    let app = store()
    let first = try current(#","language":"sv""#)
    app.update(first)
    #expect(app.language.effective == .sv)
    session.save(name: "tw_session", value: "BBBBBBBBBBBBBBBB.second")
    var next = Account(id: "BBBBBBBBBBBBBBBB", email: "other@example.test", newsletter: false, card: nil)
    next.language = .en
    app.signedIn(next)
    app.update(first)
    #expect(app.account?.id == next.id && app.language.effective == .en)
    fake.answers["POST /api/account/signout"] = .init(status: 204, cookie: "tw_session=; Max-Age=0")
    try await app.signOut()
    app.update(first)
    #expect(!app.signedIn && app.language.effective == .de)
  }

  @Test func refreshStartedBeforeTheSaveCannotRevertIt() async throws {
    let gate = Gate("/api/account/home")
    let app = store(gate: gate)
    signIn()
    fake.answers["GET /api/account/home"] = reply(#","language":"en","newsletter":true"#)
    fake.answers[path] = reply(#","language":"sv","deviceLanguage":"de""#)
    app.signedIn(try current(#","language":"en""#))
    let pending = Task { await app.refresh() }
    try await eventually { gate.release != nil }
    app.language.select(.sv)
    await app.language.settled()
    gate.release?.resume()
    await pending.value
    #expect(app.account?.language == .sv && app.language.selection == .sv)
    #expect(app.account?.newsletter == true)
  }
}

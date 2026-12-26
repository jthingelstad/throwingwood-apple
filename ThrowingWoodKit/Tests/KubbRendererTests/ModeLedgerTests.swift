import Foundation
import Testing

@testable import KubbPitch
@testable import KubbRenderer

/// What a mode's end card learns from the api, and how its game gets there.
@Suite(.tags(.everyChange)) @MainActor struct ModeLedgerTests {
  /// The api by call: each answer in turn, the last one again.
  private final class Api: @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [String: [String]]
    private var asked: [String] = []
    var hold: Duration = .zero
    init(_ answers: [String: [String]]) { self.answers = answers }
    var calls: [String] { lock.withLock { asked } }
    var fetch: AccountAPI.Fetch {
      { [self] request in
        try await Task.sleep(for: hold)
        let url = request.url!
        let call = url.lastPathComponent
        let body: String = lock.withLock {
          asked.append(call + (url.query.map { "?" + $0 } ?? ""))
          guard var list = answers[call], let first = list.first else { return "{}" }
          if list.count > 1 { list.removeFirst(); answers[call] = list }
          return first
        }
        return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: [:])!)
      }
    }
  }

  private func ledger(_ api: Api, signedIn: Bool = true) throws -> (ModeLedger, UserDefaults, String) {
    let name = "mode-ledger-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    let session = MemoryAccountSession()
    if signedIn { session.save(name: "tw_session", value: "anna.token") }
    let account = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0", session: session, fetch: api.fetch)
    // known from the last launch: the api has not answered who this is
    if signedIn { KeptPlayer.save(Account(id: "anna", email: "", newsletter: false, card: nil), defaults) }
    let store = AccountStore(api: account, defaults: defaults)
    store.isOn = true
    let launch = ModeLaunch(
      variant: "power", name: "Mighty Maple", access: ModeAccess(api: account, defaults: defaults), account: store,
      socket: URL(string: "ws://127.0.0.1:1")!) { _, _ in }
    return (ModeLedger(launch, sent: SoloRecordings(defaults: defaults)), defaults, name)
  }

  private func row(_ n: Int, chips: String = "20", badges: String = "null") -> String {
    #"{"variant":"power","over":true,"at":\#(1000 + n),"n":\#(n),"pitch":{"code":"k7mpq2rstwxy"},"won":true,"checked":true,"chips":\#(chips),"badges":\#(badges)}"#
  }

  @Test func theBadgesCountedAfterTheChipsAreNamed() async throws {
    let brought = #"[{"id":"firstSwing","level":"club"}]"#
    let api = Api([
      "games": [#"{"games":[\#(row(1, chips: "null"))]}"#, #"{"games":[\#(row(1))]}"#, #"{"games":[\#(row(1, badges: brought))]}"#],
      "badges": [#"{"groups":[{"id":"power","name":"Power"}],"badges":[{"id":"firstSwing","group":"power","name":"First swing","words":"w","levels":{"beginner":1,"club":2,"pro":3},"count":2,"level":"club"}]}"#],
    ])
    let (ledger, defaults, name) = try ledger(api)
    defer { defaults.removePersistentDomain(forName: name) }
    #expect(ledger.signed, "signed in before the api has answered")
    let line = await ledger.receipt(
      solo: nil, code: "k7mpq2rstwxy", n: 1, showing: { true }, waits: [0, 0.01], badgesAfter: 0)
    #expect(line?.said == "+20 chips\nFirst swing badge, Club")
    #expect(line?.chips == 20 && line?.words == nil)
    #expect(line?.badges == [.init(id: "firstSwing", name: "First swing", level: "club")])
  }

  /// The list is by when each game began: one begun long ago is on a later page.
  @Test func aGameBegunLongAgoIsFound() async throws {
    let api = Api(["games": [#"{"games":[\#(row(9))],"next":"older"}"#, #"{"games":[\#(row(1, badges: "[]"))]}"#]])
    let (ledger, defaults, name) = try ledger(api)
    defer { defaults.removePersistentDomain(forName: name) }
    let line = await ledger.receipt(solo: nil, code: "k7mpq2rstwxy", n: 1, showing: { true }, waits: [0])
    #expect(line?.said == "+20 chips")
    #expect(api.calls == ["games?variant=power", "games?variant=power&cursor=older"])
  }

  /// HOME right after a game: the wait for its chips ends, the game still goes.
  @Test func homeDoesNotStopTheGameOnItsWay() async throws {
    let api = Api(["game": [#"{"ok":true,"id":"g1"}"#]])
    api.hold = .milliseconds(150)
    let (ledger, defaults, name) = try ledger(api)
    defer { defaults.removePersistentDomain(forName: name) }
    let game = ledger.sent.begin(owner: "anna", message: #"{"mode":"solo"}"#)
    let wait = Task { @MainActor in
      await ledger.receipt(solo: game, code: nil, n: nil, showing: { true }, waits: [30])
    }
    try await Task.sleep(for: .milliseconds(40))
    wait.cancel()
    #expect(await wait.value == nil)
    #expect(api.calls == ["game"])
    let again = await ledger.sent.retry(current: { "anna" }) { _, _, _ in try JSONNode.parse("{}") }
    #expect(again == 0, "taken by the api, not left waiting")
  }

  @Test func aGuestIsAskedAndASignedInPlayerIsNot() throws {
    let api = Api([:])
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    for signedIn in [true, false] {
      let (ledger, defaults, name) = try ledger(api, signedIn: signedIn)
      defer { defaults.removePersistentDomain(forName: name) }
      defaults.set(true, forKey: HandGame.learned)
      let kept = GuestBackyardGames(defaults: defaults)
      let game = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir.appending(path: "\(signedIn)"))
      // nothing whole to keep: it speaks only of the next
      #expect(ledger.guest(game, kept: kept) == (signedIn ? nil : "Sign in and games like this earn badges."))
      try game.begin(.init(mode: .power))
      try game.board.resign()
      #expect(game.board.need?.kind == "over")
      #expect(ledger.guest(game, kept: kept) == (signedIn ? nil : "Sign in to keep this game and earn badges."))
      #expect(kept.today().isEmpty, "never in Your games")
      let sent = kept.reserve(for: "anna")
      #expect(sent.count == (signedIn ? 0 : 1) && sent.first?.variant != "")
      if let message = sent.first?.message {
        #expect(sent.first?.variant == "power")
        #expect(try JSONNode.parse(message).kind == .object)
      }
    }
  }
}

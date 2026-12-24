import Foundation
import Testing

@testable import KubbPitch

/// What a code opens, and what an api that does not answer leaves open.
// ci-reads: PitchDoor
@Suite @MainActor struct PitchDoorTests {
  let code = "k7mpq2rstwxy"

  func api(_ status: Int, _ body: String) -> (FakeAccountAPI, AccountAPI) {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/pitch/" + code] = .init(status: status, body: body)
    return (fake, AccountAPI(
      base: URL(string: "http://127.0.0.1:8798/api/")!, appVersion: "4.0.0", session: MemoryAccountSession(),
      fetch: fake.fetch))
  }
  func record(_ variant: String?, code: String? = nil) -> String {
    #"{"pitch":{"code":"\#(code ?? self.code)","mode":"invite""# + (variant.map { #","variant":"\#($0)""# } ?? "") + "}}"
  }

  @Test func aRecordSaysItsGame() async throws {
    let (fake, kubb) = api(200, record(nil))
    #expect(try await PitchDoor.find(code, api: kubb) == .kubb)
    #expect(fake.requests.first?.url?.query == "variant=any")
    for mode in PitchDoor.modes {
      let (_, a) = api(200, record(mode))
      #expect(try await PitchDoor.find(code, api: a) == .mode(mode))
      #expect(try await PitchDoor.find(code, named: mode, api: a) == .mode(mode))
      #expect(try await PitchDoor.find(code, named: "other", api: a) == .none)
    }
    #expect(try await PitchDoor.find(code, named: "power", api: kubb) == .none)
    #expect(try await PitchDoor.find(code, api: api(200, record("croquet")).1) == .none)
    #expect(try await PitchDoor.find(code, api: api(200, record(nil, code: "zzzzzzzzzzzz")).1) == .none)
  }

  /// An ordinary link opens Kubb whatever became of the question; a mode's own says why not.
  @Test(arguments: [404, 429, 500, 503]) func anOutageNeverBlocksKubb(_ status: Int) async throws {
    let (_, a) = api(status, #"{"error":"unavailable","message":"no"}"#)
    #expect(try await PitchDoor.find(code, api: a) == .kubb)
    if status == 404 {
      #expect(try await PitchDoor.find(code, named: "power", api: a) == .none)
    } else {
      await #expect(throws: PitchError.self) { try await PitchDoor.find(code, named: "power", api: a) }
    }
  }

  @Test func aLostConnectionOpensKubbWithinItsPatience() async throws {
    let base = URL(string: "http://127.0.0.1:8798/api/")!
    let a = AccountAPI(base: base, appVersion: "4.0.0", session: MemoryAccountSession(), fetch: { request in
      #expect(request.timeoutInterval == PitchDoor.patience)
      throw URLError(.timedOut)
    })
    #expect(try await PitchDoor.find(code, api: a) == .kubb)
    let b = AccountAPI(base: base, appVersion: "4.0.0", session: MemoryAccountSession(), fetch: { _ in
      throw URLError(.notConnectedToInternet)
    })
    await #expect(throws: PitchError("closed")) { try await PitchDoor.find(code, named: "speed", api: b) }
  }

  /// A newer link cancels this one: it opens nothing.
  @Test func aCancelledLinkOpensNothing() async throws {
    let (_, a) = api(503, "{}")
    let code = code
    let ask = Task { @MainActor in try await PitchDoor.find(code, api: a) }
    ask.cancel()
    await #expect(throws: CancellationError.self) { try await ask.value }
  }
}

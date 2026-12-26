import Foundation
import Testing

@testable import KubbPitch

/// A fake API: answers each request with `body` and `status`, keeping the requests.
final class FakeAPI: @unchecked Sendable {
  private let lock = NSLock()
  private var _requests: [URLRequest] = []
  var body: String
  var status: Int
  var failure: URLError?
  init(_ body: String, status: Int = 200) {
    self.body = body
    self.status = status
  }
  var requests: [URLRequest] { lock.withLock { _requests } }
  /// The JSON body of request `i`.
  func sent(_ i: Int = 0) throws -> JSONNode {
    try JSONNode.parse(String(decoding: requests[i].httpBody ?? Data(), as: UTF8.self))
  }
  var api: PitchAPI {
    PitchAPI(base: URL(string: "http://127.0.0.1:8798/api/")!, appVersion: "0.0-test") { [self] request in
      lock.withLock { _requests.append(request) }
      if let failure { throw failure }
      return (
        Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      )
    }
  }
}

/// The `replay` call and the call machinery under every api call (the web's
/// backend/api/API.md). The `reel` call is retired (web 3.0.24) and never asked.
@Suite struct ReplayCallTests {
  static let pitch = "abcdefgh23"

  @Test func aBadCodeSendsNothing() async throws {
    let fake = FakeAPI("{}")
    await #expect(throws: PitchError("bad-pitch")) { _ = try await fake.api.replay(pitch: "Not a code") }
    #expect(fake.requests.isEmpty)
  }

  /// The read-only `replay` call (API.md "replay"), which starts nothing.
  @Test func theKeptReplayIsReadWithoutStartingAnything() async throws {
    let fake = FakeAPI(
      #"{"pitch":"abcdefgh23","v":1764000000000,"at":1764000000000,"sealed":false,"replay":{"v":1,"n":2,"setup":{},"log":[],"hash":"9f3a","h0":"11aa","snap":"{}"}}"#
    )
    let k = try #require(try await fake.api.replay(pitch: Self.pitch))
    #expect(k.v == 1_764_000_000_000 && k.n == 2 && k.hash == "9f3a" && k.snap == "{}" && !k.sealed)
    let request = try #require(fake.requests.first)
    #expect(request.httpMethod ?? "GET" == "GET" && request.httpBody == nil)
    #expect(request.url?.absoluteString == "http://127.0.0.1:8798/api/replay?pitch=abcdefgh23")
    // the engine the match was played on, and a sealed pitch
    fake.body =
      #"{"pitch":"abcdefgh23","v":7,"at":7,"sealed":true,"replay":{"v":1,"n":2,"setup":{},"log":[],"hash":"9f3a","engine":"0.7.4"}}"#
    let named = try await fake.api.replay(pitch: Self.pitch)
    #expect(named?.engine == "0.7.4" && named?.sealed == true)
    fake.body = #"{"pitch":"abcdefgh23","v":0,"at":null,"sealed":false,"replay":null}"#
    #expect(try await fake.api.replay(pitch: Self.pitch) == nil)
    fake.body = #"{"error":"bad-pitch","message":"That is not a pitch code."}"#
    fake.status = 400
    await #expect(throws: PitchError.self) { _ = try await fake.api.replay(pitch: Self.pitch) }
  }

  /// One game of a pitch, by its number, and in its mode where it has one.
  @Test func oneGameIsAskedForByItsNumberAndItsMode() async throws {
    let fake = FakeAPI(
      ##"{"pitch":"abcdefgh23","v":7,"sealed":false,"tag":"#G4MEZ7WX","emotes":[{"s":3,"d":900,"by":"A","id":"cheer"},{"s":-1,"id":"cheer"},{"s":4,"d":90000,"by":"w","id":"wow"},{"s":5,"id":"No!"}],"replay":{"v":1,"n":2,"setup":{},"log":[],"hash":"9f3a","engine":"4.1.0"}}"##
    )
    guard case .kept(let kept) = try await fake.api.replay(pitch: Self.pitch, n: 2) else { return #expect(Bool(false)) }
    #expect(kept.n == 2 && kept.tag == "#G4MEZ7WX" && kept.engine == "4.1.0")
    #expect(kept.emotes.map(\.id) == ["cheer", "wow"] && kept.emotes.map(\.by) == ["A", nil])
    #expect(kept.emotes.map { $0.wait(at: 2) } == [0.45, 3])
    #expect(fake.requests[0].url?.query == "pitch=abcdefgh23&n=2")
    // another game's replay is not this one's, nor is a mode's pitch answered without its name
    #expect(try await fake.api.replay(pitch: Self.pitch, n: 3) == .none)
    #expect(try await fake.api.replay(pitch: Self.pitch, n: 2, variant: "power") == .none)
    #expect(fake.requests[2].url?.query == "pitch=abcdefgh23&n=2&variant=power")
    fake.body = fake.body.replacingOccurrences(of: #""v":7,"#, with: #""v":7,"variant":"power","#)
    guard case .kept = try await fake.api.replay(pitch: Self.pitch, n: 2, variant: "power") else { return #expect(Bool(false)) }
  }

  @Test func aGamePastItsDaysSaysWhoWon() async throws {
    let fake = FakeAPI(
      #"{"pitch":"abcdefgh23","v":7,"sealed":false,"expired":true,"n":4,"result":{"teams":{"A":"Mighty Maple","B":"Lucky Larch"},"winner":"B"},"replay":null}"#
    )
    #expect(try await fake.api.replay(pitch: Self.pitch, n: 4) == .expired(winner: "Lucky Larch"))
    #expect(try await fake.api.replay(pitch: Self.pitch, n: 5) == .none)
    fake.body = #"{"pitch":"abcdefgh23","v":7,"expired":true,"n":4,"result":null,"replay":null}"#
    #expect(try await fake.api.replay(pitch: Self.pitch, n: 4) == .expired(winner: nil))
    fake.body = #"{"pitch":"abcdefgh23","v":0,"sealed":false,"replay":null}"#
    #expect(try await fake.api.replay(pitch: Self.pitch, n: 4) == .none)
  }

  @Test func aRefusalThrowsItsCodeOrTheStatusSays() async throws {
    let fake = FakeAPI(#"{"error":"unavailable","message":"No api."}"#, status: 503)
    await #expect(throws: PitchError("unavailable", "No api.")) { _ = try await fake.api.replay(pitch: Self.pitch) }
    // no body at all: the status says it
    fake.body = ""
    await #expect(throws: PitchError("unavailable")) { _ = try await fake.api.replay(pitch: Self.pitch) }
    // another pitch's answer is not this one's
    fake.body = #"{"pitch":"otherpitch2","v":4,"at":4,"sealed":false,"replay":null}"#
    fake.status = 200
    await #expect(throws: PitchError("unexpected-reply")) { _ = try await fake.api.replay(pitch: Self.pitch) }
  }

  @Test func aCallThatCouldNotBeMadeIsClosedOrTimeout() async throws {
    let fake = FakeAPI("")
    fake.failure = URLError(.notConnectedToInternet)
    await #expect(throws: PitchError("closed")) { _ = try await fake.api.replay(pitch: Self.pitch) }
    fake.failure = URLError(.timedOut)
    await #expect(throws: PitchError("timeout")) { _ = try await fake.api.replay(pitch: Self.pitch) }
  }

  /// A report (`POST report { r }`) tagged as this app's, with the match's engine.
  @Test func aReportIsTaggedAndAnsweredOk() async throws {
    let fake = FakeAPI(#"{"ok":true}"#)
    try await fake.api.report(JSONText(#"{"kind":"feedback","text":"Hi","client":"web"}"#), engine: "0.9.0")
    let r = try #require(try fake.sent()["r"])
    #expect(r.members.map(\.key) == ["kind", "text", "client", "engine"])
    #expect(r["client"]?.string == "ios" && r["engine"]?.string == "0.9.0")
    #expect(fake.requests[0].url?.absoluteString == "http://127.0.0.1:8798/api/report")
    // a report naming its own engine keeps it; one with none and no default has none
    try await fake.api.report(JSONText(#"{"kind":"throw","engine":"0.8.2"}"#), engine: "0.9.0")
    #expect(try fake.sent(1)["r"]?["engine"]?.string == "0.8.2")
    try await fake.api.report(JSONText(#"{"kind":"throw"}"#))
    #expect(try fake.sent(2)["r"]?["engine"] == nil)
    fake.body = #"{"error":"too-big","message":"Too big."}"#
    fake.status = 413
    await #expect(throws: PitchError("too-big", "Too big.")) { try await fake.api.report(JSONText("{}")) }
  }
}

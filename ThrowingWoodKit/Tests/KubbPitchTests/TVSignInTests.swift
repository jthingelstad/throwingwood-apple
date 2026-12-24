import Foundation
import Testing

@testable import KubbPitch

/// Signing in an Apple TV (the web's backend/api/API.md "Signing in a TV") over a fake
/// api: the code, the polls, the session kept once a phone confirms.
@Suite @MainActor struct TVSignInTests {
  let base = URL(string: "http://127.0.0.1:8798/api/")!
  let codeJSON = #"{"code":"K7QM3RXT","poll":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","expires":1000000,"every":5}"#

  @Test func aCodeIsReadAsTheApiGivesIt() throws {
    let code = try #require(TVCode.read(try JSONNode.parse(codeJSON)))
    #expect(code.code == "K7QM3RXT" && code.shown == "K7QM 3RXT" && code.every == 5)
    #expect(TVCode.read(try JSONNode.parse(#"{"code":"K7QM3RX0","poll":"AAAAAAAAAAAAAAAAAAAAAAAA","expires":1}"#)) == nil)
    #expect(PitchEndpoints.tvSignIn("K7QM3RXT").absoluteString == "https://play.throwingwood.com/tv/#K7QM3RXT")
  }

  @Test func theTvPollsUntilAPhoneConfirmsThenKeepsItsSession() async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/tv"] = .init(status: 201, body: codeJSON)
    fake.answers["POST /api/account/tv/poll"] = .init(body: #"{"waiting":true}"#)
    let session = MemoryAccountSession()
    let api = AccountAPI(base: base, appVersion: "3.0.0", session: session, fetch: fake.fetch)
    let polls = PollCount()
    let model = TVSignInModel(api: api, now: { 0 }) { _ in
      // the third poll finds it confirmed
      if polls.next() == 2 {
        fake.answers["POST /api/account/tv/poll"] = .init(
          body: cardedJSON, cookie: "tw_session=AAAAAAAAAAAAAAAA.tvsessiontvsession; Path=/; HttpOnly")
      }
    }
    model.begin()
    for _ in 0..<200 where !isSignedIn(model.stage) { try await Task.sleep(for: .milliseconds(5)) }
    guard case .signedIn(let account) = model.stage else { Issue.record("stage \(model.stage)"); return }
    #expect(account.card?.name == "Mighty Maple")
    #expect(session.kept?.value == "AAAAAAAAAAAAAAAA.tvsessiontvsession")
    let pollBody = try fake.body(fake.requests.count - 1)
    #expect(pollBody["code"]?.string == "K7QM3RXT")
    #expect(pollBody["poll"]?.string?.count == 43)
  }

  @Test func aCodeThatRunsOutAsksForANewOne() async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/tv"] = .init(status: 201, body: codeJSON)
    // through CloudFront a 404's body is the site's HTML, so the status decides
    fake.answers["POST /api/account/tv/poll"] = .init(status: 404, body: "<!doctype html><title>Not found</title>")
    let api = AccountAPI(base: base, appVersion: "3.0.0", session: MemoryAccountSession(), fetch: fake.fetch)
    let model = TVSignInModel(api: api, now: { 0 }) { _ in }
    model.begin()
    for _ in 0..<200 where model.stage != .expired { try await Task.sleep(for: .milliseconds(5)) }
    #expect(model.stage == .expired)
    // and past its time the TV stops asking by itself
    let late = TVSignInModel(api: api, now: { 2_000_000 }) { _ in }
    late.begin()
    for _ in 0..<200 where late.stage != .expired { try await Task.sleep(for: .milliseconds(5)) }
    #expect(late.stage == .expired)
  }

  /// One 500 or 503 between polls: the code is still good and the phone may be confirming it.
  @Test(arguments: [500, 503]) func aServerErrorIsAMissedPoll(_ status: Int) async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/account/tv"] = .init(status: 201, body: codeJSON)
    fake.answers["POST /api/account/tv/poll"] = .init(status: status, body: "")
    let api = AccountAPI(base: base, appVersion: "4.0.0", session: MemoryAccountSession(), fetch: fake.fetch)
    let polls = PollCount()
    let model = TVSignInModel(api: api, now: { 0 }) { _ in
      if polls.next() == 2 {
        fake.answers["POST /api/account/tv/poll"] = .init(
          body: cardedJSON, cookie: "tw_session=AAAAAAAAAAAAAAAA.tvsessiontvsession; Path=/; HttpOnly")
      }
    }
    #expect(!model.waiting)
    model.begin()
    #expect(model.waiting, "the card is up for a phone")
    for _ in 0..<200 where model.waiting { try await Task.sleep(for: .milliseconds(5)) }
    #expect(isSignedIn(model.stage), "\(model.stage)")
  }

  private func isSignedIn(_ stage: TVSignInModel.Stage) -> Bool {
    if case .signedIn = stage { return true }
    return false
  }
}

private final class PollCount: @unchecked Sendable {
  private let lock = NSLock()
  private var n = 0
  func next() -> Int { lock.withLock { defer { n += 1 }; return n } }
}

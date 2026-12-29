import Foundation
import Testing

@testable import KubbPitch

// The kept answers (KeptAnswers; the web's tests/net/read-cache.test.mjs, case for case).

/// A clock that stands still, for a test about anything but age: a busy CI Mac can take longer
/// over one test than an answer stays fresh (20 seconds).
let stopped = Date(timeIntervalSince1970: 1_000_000)

@MainActor private final class Clock {
  var t = Date(timeIntervalSince1970: 1_000_000)
  func now() -> Date { t }
  func pass(_ s: TimeInterval) { t = t.addingTimeInterval(s) }
}

@MainActor private final class Loads {
  var n = 0
  var answers: [String] = []
  /// Each load answers the next of `answers` (the last one again once they run out).
  func load() async throws -> JSONNode {
    n += 1
    let text = answers.isEmpty ? "{}" : answers[min(n - 1, answers.count - 1)]
    return try JSONNode.parse(text)
  }
}

/// A load that waits until it is let go.
@MainActor private final class Gate {
  private var waiting: [CheckedContinuation<Void, Never>] = []
  var open = false
  func pass() async {
    if open { return }
    await withCheckedContinuation { waiting.append($0) }
  }
  func release() {
    open = true
    let w = waiting
    waiting = []
    for c in w { c.resume() }
  }
}

/// Lets the main actor run what it has queued (asks behind a kept answer).
@MainActor private func settle() async {
  for _ in 0..<20 { await Task.yield() }
}

@Suite @MainActor struct KeptAnswersTests {
  @Test func theFirstReadWaitsTheNextShowsTheKeptAnswerAtOnce() async throws {
    let clock = Clock()
    let kept = KeptAnswers(now: clock.now)
    let loads = Loads()
    loads.answers = [#"{"balance":5}"#]
    #expect(try await kept.read("account/chips", load: loads.load)["balance"]?.int == 5)
    #expect(loads.n == 1)
    clock.pass(5)
    #expect(try await kept.read("account/chips", load: loads.load)["balance"]?.int == 5)
    await settle()
    #expect(loads.n == 1, "fresh: not asked again")
  }

  @Test func aStaleAnswerIsShownAskedAgainOnceAndReplaced() async throws {
    let clock = Clock()
    let kept = KeptAnswers(now: clock.now)
    let loads = Loads()
    loads.answers = [#"{"balance":5}"#, #"{"balance":9}"#]
    _ = try await kept.read("account/chips", load: loads.load)
    clock.pass(21)
    var told = 0
    let shown = try await kept.read("account/chips", onFresh: { told += 1 }, load: loads.load)
    #expect(shown["balance"]?.int == 5, "the kept answer at once")
    // a second read while the ask is out joins it
    _ = try await kept.read("account/chips", load: loads.load)
    await settle()
    #expect(loads.n == 2, "asked again once")
    #expect(told == 1)
    #expect(kept.peek("account/chips")?["balance"]?.int == 9)
  }

  @Test func anUnchangedAnswerTellsNobodyAndAFailedRefreshKeepsWhatWasShown() async throws {
    let clock = Clock()
    let kept = KeptAnswers(now: clock.now)
    let loads = Loads()
    loads.answers = [#"{"balance":5}"#]
    _ = try await kept.read("account/chips", load: loads.load)
    clock.pass(30)
    var told = 0
    _ = try await kept.read("account/chips", onFresh: { told += 1 }, load: loads.load)
    await settle()
    #expect(loads.n == 2 && told == 0)
    clock.pass(30)
    _ = try await kept.read("account/chips", onFresh: { told += 1 }) { throw PitchError("closed") }
    await settle()
    #expect(told == 0)
    #expect(kept.peek("account/chips")?["balance"]?.int == 5)
  }

  @Test func waitAlwaysAsksTheApiAndKeepsItsAnswer() async throws {
    let kept = KeptAnswers(now: { stopped })
    let loads = Loads()
    loads.answers = [#"{"n":1}"#, #"{"n":2}"#]
    _ = try await kept.read("account/badges", load: loads.load)
    #expect(try await kept.read("account/badges", wait: true, load: loads.load)["n"]?.int == 2)
    #expect(loads.n == 2)
    #expect(kept.peek("account/badges")?["n"]?.int == 2)
  }

  @Test func answersAreKeptOnTheDeviceForTheSameAccountAndNotForAnother() async throws {
    let clock = Clock()
    let storage = MemoryKeptStorage()
    let first = KeptAnswers(storage: storage, now: clock.now)
    first.setScope("A")
    first.put("account/chips", try JSONNode.parse(#"{"balance":5}"#))
    // the next launch, the same account: shown at once, and asked again once however young
    let second = KeptAnswers(storage: storage, now: clock.now)
    #expect(second.scope == "A")
    let loads = Loads()
    loads.answers = [#"{"balance":6}"#]
    #expect(try await second.read("account/chips", load: loads.load)["balance"]?.int == 5)
    await settle()
    #expect(loads.n == 1, "kept from an earlier launch: asked again once")
    // another account: nothing kept for it shows
    second.setScope("B")
    #expect(second.peek("account/chips") == nil)
    #expect(storage.snapshot?.entries.isEmpty == true && storage.snapshot?.scope == "B")
  }

  @Test func anAnswerOlderThanADayIsNotShown() throws {
    let clock = Clock()
    let storage = MemoryKeptStorage()
    let first = KeptAnswers(storage: storage, now: clock.now)
    first.put("account/badges", try JSONNode.parse(#"{"n":1}"#))
    clock.pass(KeptAnswers.keepFor + 1)
    let second = KeptAnswers(storage: storage, now: clock.now)
    #expect(second.peek("account/badges") == nil)
    #expect(storage.snapshot?.entries["account/badges"] == nil, "and dropped from the device")
  }

  @Test func theAccountsAnswerSetsWhoseAnswersAreKept() async throws {
    let kept = KeptAnswers(now: { stopped })
    kept.put("account/chips", try JSONNode.parse(#"{"balance":5}"#))
    let account = try await kept.read(KeptAnswers.account, wait: true, scopeOf: { $0["account"]?["id"]?.string }) {
      try JSONNode.parse(accountJSON)
    }
    #expect(account["account"]?["id"]?.string == "AAAAAAAAAAAAAAAA")
    #expect(kept.scope == "AAAAAAAAAAAAAAAA")
    #expect(kept.peek("account/chips") == nil, "kept for nobody: forgotten for the account")
    #expect(kept.peek(KeptAnswers.account) != nil)
  }

  @Test func aSignedOutAskForgetsEverything() async throws {
    let clock = Clock()
    let kept = KeptAnswers(now: clock.now)
    kept.put("account/chips", try JSONNode.parse(#"{"balance":5}"#))
    kept.put("account/badges", try JSONNode.parse(#"{"n":1}"#))
    clock.pass(30)
    await #expect(throws: PitchError.self) {
      _ = try await kept.read("account/badges", wait: true) { throw PitchError("signed-out") }
    }
    #expect(kept.peek("account/chips") == nil && kept.peek("account/badges") == nil)
  }

  @Test func aWriteForgetsTheKeptAnswersSignOutAndDeleteForgetTheAccountToo() throws {
    let kept = KeptAnswers(now: { stopped })
    kept.setScope("AAAAAAAAAAAAAAAA")
    kept.put(KeptAnswers.account, try JSONNode.parse(accountJSON))
    kept.put("account/chips", try JSONNode.parse(#"{"balance":5}"#))
    kept.afterWrite(call: "account/emotes/buy", method: "POST", answer: try JSONNode.parse(#"{"balance":1}"#))
    #expect(kept.peek("account/chips") == nil)
    #expect(kept.peek(KeptAnswers.account) != nil, "the account's own stays")
    // a write that answers with the account replaces it
    kept.afterWrite(call: "account/card", method: "PUT", answer: try JSONNode.parse(cardedJSON))
    #expect(kept.peek(KeptAnswers.account)?["account"]?["card"]?["name"]?.string == "Mighty Maple")
    kept.afterWrite(call: "account/signout", method: "POST", answer: nil)
    #expect(kept.peek(KeptAnswers.account) == nil && kept.scope == nil)
    kept.setScope("AAAAAAAAAAAAAAAA")
    kept.put(KeptAnswers.account, try JSONNode.parse(accountJSON))
    kept.afterWrite(call: "account", method: "DELETE", answer: nil)
    #expect(kept.peek(KeptAnswers.account) == nil && kept.scope == nil)
  }

  @Test func anAskAWriteOrASignOutOvertakesIsNeitherKeptNorHeard() async throws {
    let clock = Clock()
    let kept = KeptAnswers(now: clock.now)
    kept.put("account/chips", try JSONNode.parse(#"{"balance":5}"#))
    clock.pass(30)
    let gate = Gate()
    var told = 0
    _ = try await kept.read("account/chips", onFresh: { told += 1 }) {
      await gate.pass()
      return try JSONNode.parse(#"{"balance":5000}"#)
    }
    // a purchase lands while the refresh is out
    kept.afterWrite(call: "account/emotes/buy", method: "POST", answer: nil)
    gate.release()
    await settle()
    #expect(told == 0)
    #expect(kept.peek("account/chips") == nil, "the overtaken answer is not kept")

    // the same with a sign out
    kept.put("account/badges", try JSONNode.parse(#"{"n":1}"#))
    clock.pass(30)
    let gate2 = Gate()
    _ = try await kept.read("account/badges", onFresh: { told += 1 }) {
      await gate2.pass()
      return try JSONNode.parse(#"{"n":2}"#)
    }
    kept.afterWrite(call: "account/signout", method: "POST", answer: nil)
    gate2.release()
    await settle()
    #expect(told == 0 && kept.peek("account/badges") == nil)
  }

  @Test func everyCallerThatJoinsARefreshInFlightHearsItsAnswer() async throws {
    let clock = Clock()
    let kept = KeptAnswers(now: clock.now)
    kept.put("account/pitches", try JSONNode.parse(#"{"pitches":[]}"#))
    clock.pass(30)
    let gate = Gate()
    var heard: [String] = []
    let load: @MainActor () async throws -> JSONNode = {
      await gate.pass()
      return try JSONNode.parse(#"{"pitches":[{"code":"ABCDEF"}]}"#)
    }
    _ = try await kept.read("account/pitches", onFresh: { heard.append("home") }, load: load)
    _ = try await kept.read("account/pitches", onFresh: { heard.append("you") }, load: load)
    gate.release()
    await settle()
    #expect(heard == ["home", "you"])
  }

  @Test func onlyAFiltersFirstPageIsKept() {
    #expect(KeptAnswers.listKey(PitchListQuery()) == "pitches/list?variant=any")
    #expect(KeptAnswers.listKey(PitchListQuery(filter: .yours)) == "pitches/list?variant=any&filter=yours")
    #expect(KeptAnswers.listKey(PitchListQuery(q: "maple")) == nil)
    #expect(KeptAnswers.listKey(PitchListQuery(cursor: "x")) == nil)
    #expect(KeptAnswers.listKey(PitchListQuery(filter: .near, point: PitchPoint(lat: 44.9, lon: -93.1)!)) == nil)
  }

  // MARK: through the account's door

  let base = URL(string: "http://127.0.0.1:8798/api/")!

  private func signedIn(_ fake: FakeAccountAPI, kept: KeptAnswers) -> AccountAPI {
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    return AccountAPI(base: base, appVersion: "3.1.0", session: session, kept: kept, fetch: fake.fetch)
  }

  @Test func theDoorKeepsTheTabsReadsAndAWriteForgetsThem() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account/chips"] = .init(body: #"{"balance":5,"paid":0,"of":5,"streak":0,"recent":[]}"#)
    fake.answers["GET /api/account/emotes"] = .init(body: #"{"owned":[],"fav":[],"balance":5}"#)
    fake.answers["POST /api/account/emotes/buy"] = .init(status: 400, body: #"{"error":"chips","message":"no"}"#)
    let kept = KeptAnswers(now: { stopped })
    let api = signedIn(fake, kept: kept)
    let calls = ChipsCalls(send: api.keptSend())
    _ = try await calls.mine()
    _ = try await calls.mine()
    #expect(fake.requests.count == 1, "the second read is the kept answer")
    // a refused write is heard too
    _ = try? await EmotesCalls(send: api.keptSend()).buy("on-fire")
    #expect(kept.peek("account/chips") == nil)
    _ = try await calls.mine()
    #expect(fake.requests.filter { $0.url!.path == "/api/account/chips" }.count == 2)
  }

  @Test func meKeepsTheAccountAndASignedOutAnswerForgetsAll() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account"] = .init(body: accountJSON)
    fake.answers["GET /api/account/badges"] = .init(status: 401, body: #"{"error":"signed-out","message":"no"}"#)
    let kept = KeptAnswers(now: { stopped })
    let api = signedIn(fake, kept: kept)
    #expect(try await api.me()?.id == "AAAAAAAAAAAAAAAA")
    #expect(kept.scope == "AAAAAAAAAAAAAAAA")
    #expect(try await api.me(cached: true)?.id == "AAAAAAAAAAAAAAAA")
    #expect(fake.requests.count == 1)
    _ = try await BadgeCalls(send: api.keptSend()).mine()
    #expect(kept.peek(KeptAnswers.account) == nil, "signed out: everything forgotten")
  }

  @Test func pickAPitchsFirstPageIsKept() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/pitches/list"] = .init(body: #"{"pitches":[],"next":null,"total":0}"#)
    let kept = KeptAnswers(now: { stopped })
    let api = signedIn(fake, kept: kept)
    #expect(api.keptPitchList(PitchListQuery()) == nil)
    _ = try await api.pitchList(PitchListQuery())
    #expect(api.keptPitchList(PitchListQuery()) != nil)
    _ = try await api.pitchList(PitchListQuery(q: "maple"))
    #expect(api.keptPitchList(PitchListQuery(q: "maple")) == nil)
  }

  @Test func anAnswerHeldLongerThanADayInOneLaunchGoesToo() throws {
    let clock = Clock()
    let kept = KeptAnswers(now: clock.now)
    kept.put("account/chips", try JSONNode.parse(#"{"balance":1}"#))
    clock.pass(KeptAnswers.keepFor - 1)
    #expect(kept.peek("account/chips") != nil)
    clock.pass(2)
    #expect(kept.peek("account/chips") == nil, "a day old: not shown, in the same launch")
  }

  @Test func aListPageAWriteOvertookIsNotKept() throws {
    let kept = KeptAnswers(now: { stopped })
    let page = try JSONNode.parse(#"{"pitches":[],"next":null}"#)
    let stamp = kept.stamp
    kept.afterWrite(call: "pitch/abcdefgh/follow", method: "PUT", answer: nil)
    kept.put("pitches/list?variant=any", page, since: stamp)
    #expect(kept.peek("pitches/list?variant=any") == nil, "asked before the write: not kept")
    kept.put("pitches/list?variant=any", page, since: kept.stamp)
    #expect(kept.peek("pitches/list?variant=any") != nil)
  }

  @Test func signingOutForgetsTheKeptAnswersEvenWhenTheApiNeverAnswers() async throws {
    let kept = KeptAnswers(now: { stopped })
    kept.setScope("AAAAAAAAAAAAAAAA")
    kept.put("account/chips", try JSONNode.parse(#"{"balance":1}"#))
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    let api = AccountAPI(
      base: base, appVersion: "3.1.0", session: session, kept: kept,
      fetch: { _ in throw URLError(.timedOut) })
    _ = try? await api.signOut()
    #expect(kept.peek("account/chips") == nil)
    #expect(kept.scope == nil)
  }
}

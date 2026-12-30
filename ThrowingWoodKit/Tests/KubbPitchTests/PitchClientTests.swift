import Foundation
import Testing

@testable import KubbPitch

@MainActor final class MemoryID: MemberIDStore {
  var id: String?
  init(_ id: String? = "Native_Member") { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

/// A socket a test feeds by hand (frames in, frames out), for exact wire checks.
@MainActor final class MockTransport: PitchTransport {
  var sent: [JSONNode] = []
  var frames: [String] = []
  var onSend: ((JSONNode) -> Void)?
  var pending: CheckedContinuation<String, Error>?
  var buffer: [Result<String, Error>] = []
  var closed = false
  func send(_ text: String) async throws {
    frames.append(text)
    guard text != "ping" else { return }
    let node = try JSONNode.parse(text)
    sent.append(node)
    onSend?(node)
  }
  func receive() async throws -> String {
    if !buffer.isEmpty { return try buffer.removeFirst().get() }
    if closed { throw PitchError("closed") }
    return try await withCheckedThrowingContinuation { pending = $0 }
  }
  func push(_ text: String) { deliver(.success(text)) }
  func deliver(_ value: Result<String, Error>) {
    if let p = pending {
      pending = nil
      p.resume(with: value)
    } else {
      buffer.append(value)
    }
  }
  func close() {
    closed = true
    if pending != nil { deliver(.failure(PitchError("closed"))) }
  }
}

@MainActor func eventually(_ test: () -> Bool) async throws {
  for _ in 0..<3000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout")
}

/// Fast retries; answers never time out (beside the other suites the main actor can be
/// held for seconds, and a timer firing then would drop a socket the test relies on).
func fastTiming() -> PitchClient.Timing {
  var t = PitchClient.Timing()
  t.firstRetry = .milliseconds(2)
  t.retry = .milliseconds(2)
  t.retryMax = .milliseconds(5)
  t.answer = .seconds(600)
  t.ping = .seconds(600)
  t.logRetry = .milliseconds(20)
  return t
}

@MainActor func makeClient(
  _ factory: @escaping PitchClient.Factory, store: any MemberIDStore = MemoryID(),
  observing: Bool = false, timing: PitchClient.Timing = fastTiming(), code: String = "abcdefghjk",
  identities: (any PitchIdentityStore)? = nil, device: AppleDevice = .ios, clock: any KitClock = SystemClock()
) throws -> PitchClient {
  try PitchClient(
    url: URL(string: "ws://127.0.0.1:1")!, pitch: code, appVersion: "0.0-test", store: store,
    observing: observing, timing: timing, identities: identities, device: device, clock: clock,
    factory: factory)
}

// ci-reads: PitchController
@Suite @MainActor struct PitchClientTests {
  @Test func theSocketIsThePitchsAddressWithNoOrigin() async throws {
    let fake = FakePitch()
    let store = MemoryID(nil)
    let pitch = try makeClient(fake.factory, store: store)
    defer { pitch.close() }
    pitch.setMe([("name", .string("Å 🎯")), ("level", .string("pro"))])
    pitch.connect()
    try await pitch.ready()
    #expect(store.id == pitch.you)
    let request = fake.links[0].request
    #expect(request.url?.absoluteString == "ws://127.0.0.1:1/ws?pitch=abcdefghjk")
    #expect(request.value(forHTTPHeaderField: "Origin") == nil)
    #expect(request.value(forHTTPHeaderField: "User-Agent") == "ThrowingWood/0.0-test (ios)")
    let join = fake.links[0].sent[0]
    #expect(join["t"]?.string == "join" && join["member"]?.string == pitch.you)
    #expect(join["role"]?.string == "player" && join["me"]?["name"]?.string == "Å 🎯")
    #expect(join["v"] == nil && join["n"] == nil && join["create"] == nil)
    #expect(pitch.isHost && pitch.status == .open)
    // the base may carry a path; the socket is always <base>/ws
    #expect(
      PitchClient.socketURL(URL(string: "wss://example.test/pitch")!, pitch: "abcdefghjk").absoluteString
        == "wss://example.test/pitch/ws?pitch=abcdefghjk")
  }

  @Test func aMoveAckIsUnstampedAndNeverAdvancesThePitch() async throws {
    let t = MockTransport()
    let pitch = try makeClient({ _ in t }, store: MemoryID("Native_Member"))
    defer { pitch.close() }
    pitch.speaksCards = true
    pitch.moves = true
    pitch.connect()
    try await eventually { !t.sent.isEmpty }
    #expect(t.sent[0]["moves"]?.int == 1)
    t.push(#"{"t":"joined","pitch":"abcdefghjk","you":"Native_Member","role":"player","host":"Native_Member","s":5,"ts":1,"members":[],"v":0,"by":null,"doc":null,"match":null,"rev":3,"key":"KeyOfNativeMemberKeyOfNativeMembe"}"#)
    try await pitch.ready()
    t.onSend = { [weak t] msg in
      guard msg["t"]?.string == "move", let id = msg["id"]?.string else { return }
      t?.push(#"{"t":"ok","re":"move","id":"\#(id)","moved":2,"stayed":1}"#)
    }
    try await pitch.moveEveryone(code: "k7mpq2rstwxy", plays: PitchGame("baseball")!)
    #expect(t.sent.last?["variant"]?.string == "baseball")
    t.push(#"{"t":"host","host":"Another_Player","s":6}"#)
    try await eventually { pitch.host == "Another_Player" }
    await #expect(throws: PitchError("not-host")) {
      try await pitch.moveEveryone(code: "k7mpq2rstwxy", plays: PitchGame("speed")!)
    }
  }

  /// PROTOCOL.md "Ask first": who could not come along, with nobody moved.
  @Test func whoWouldStayIsAskedBeforeAMove() async throws {
    let t = MockTransport()
    let pitch = try makeClient({ _ in t }, store: MemoryID("Native_Member"))
    defer { pitch.close() }
    pitch.speaksCards = true
    pitch.moves = true
    pitch.connect()
    try await eventually { !t.sent.isEmpty }
    t.push(#"{"t":"joined","pitch":"abcdefghjk","you":"Native_Member","role":"player","host":"Native_Member","s":5,"ts":1,"members":[],"v":0,"by":null,"doc":null,"match":null,"rev":3,"key":"KeyOfNativeMemberKeyOfNativeMembe"}"#)
    try await pitch.ready()
    t.onSend = { [weak t] msg in
      guard msg["t"]?.string == "move", let id = msg["id"]?.string else { return }
      t?.push(#"{"t":"ok","re":"move","id":"\#(id)","who":["Another_Player"]}"#)
    }
    #expect(try await pitch.whoStays(plays: PitchGame("power")!) == ["Another_Player"])
    #expect(t.sent.last?["ask"]?.bool == true && t.sent.last?["to"] == nil && t.sent.last?["variant"]?.string == "power")
    // an older pitch server refuses the question, and the pitch goes on
    t.onSend = { [weak t] msg in
      guard msg["t"]?.string == "move", let id = msg["id"]?.string else { return }
      t?.push(#"{"t":"error","re":"move","id":"\#(id)","code":"bad-pitch","message":"no"}"#)
    }
    await #expect(throws: PitchError.self) { _ = try await pitch.whoStays(plays: .kubb) }
    #expect(t.sent.last?["variant"]?.isNull == true && pitch.status == .open)
  }

  @Test func aCodeThatIsNotAPitchCodeIsRefusedBeforeAnySocket() {
    #expect(throws: PitchError("bad-pitch")) { _ = try makeClient({ _ in MockTransport() }, code: "ABC") }
  }

  @Test func aReconnectSaysTheVersionItHoldsAndTheMeItHas() async throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory)
    defer { pitch.close() }
    pitch.connect()
    try await pitch.ready()
    _ = try await pitch.update { _ in JSONText(#"{"teams":{}}"#) }
    pitch.setMe([("level", .string("club"))])
    pitch.setMe([("level", .null), ("name", .string("Tester"))])
    try await eventually { fake.members[pitch.you]?.me.count == 1 }
    fake.links[0].drop()
    try await eventually { fake.links.count == 2 && pitch.status == .open }
    let join = fake.links[1].sent[0]
    #expect(join["v"]?.int == 1)
    #expect(join["me"]?["name"]?.string == "Tester" && join["me"]?["level"] == nil)
    // the pitch did not send the document it already has, and the client kept it
    #expect(fake.links[1].got("joined")[0]["doc"] == nil)
    #expect(pitch.document == JSONText(#"{"teams":{}}"#) && pitch.version == 1)
  }

  @Test func lobbyWritesAreCompareAndSetAndRunAgainOnNo() async throws {
    let fake = FakePitch()
    let a = try makeClient(fake.factory, store: MemoryID("Member_A1"))
    let b = try makeClient(fake.factory, store: MemoryID("Member_B1"))
    defer {
      a.close()
      b.close()
    }
    a.connect()
    b.connect()
    try await a.ready()
    try await b.ready()
    func add(_ key: String) -> PitchClient.Reducer {
      { doc in
        let node = try JSONNode.parse(doc)
        let old = node.kind == .object ? node.members.map { ($0.key, JS.raw($0.value.raw)) } : []
        return JS.object(old + [(key, .bool(true))]).json
      }
    }
    // b's socket holds its write back until a's has landed: b's base is then stale
    fake.links[1].swallow = true
    let bw = Task { try await b.update(add("b")) }
    try await eventually { fake.links[1].sent("set").count == 1 }
    fake.links[1].swallow = false
    _ = try await a.update(add("a"))
    try await eventually { b.version == 1 }
    // b's first set never reached the pitch: it is still waiting; send it again by dropping
    fake.links[1].drop()
    _ = try await bw.value
    #expect(fake.v == 2)
    let doc = try JSONNode.parse(fake.doc)
    #expect(doc["a"]?.bool == true && doc["b"]?.bool == true)
    #expect(a.document == fake.doc && b.document == fake.doc)
    // a write the pitch refuses (`no`) runs the reducer again on the newer document
    let c = try makeClient(fake.factory, store: MemoryID("Member_C1"))
    defer { c.close() }
    c.connect()
    try await c.ready()
    fake.links.last!.swallow = true
    let cw = Task { try await c.update(add("c")) }
    try await eventually { fake.links.last!.sent("set").count == 1 }
    _ = try await a.update(add("a2"))
    try await eventually { c.version == 3 }
    fake.links.last!.swallow = false
    // resend by hand the stale write as the pitch would have seen it: answered `no`
    let stale = fake.links.last!.sent("set")[0]
    fake.handle(fake.links.last!, stale.raw.text)
    _ = try await cw.value
    #expect(try fake.v == 4 && (JSONNode.parse(fake.doc))["c"]?.bool == true)
  }

  /// The pitch takes an action whose id its match has for a repeat, and leaves it out: two
  /// phones in a race, or one opened again, must never number their throws alike.
  @Test func twoPhonesNeverSendOneActionId() throws {
    let fake = FakePitch()
    let ids = try (0..<2).flatMap { i -> [String] in
      let pitch = try makeClient(fake.factory, store: MemoryID("Member_\(i)"))
      defer { pitch.close() }
      return (1...20).map { pitch.laneAct(n: 1, lane: "A", k: $0, action: JSONText("{}")) }
    }
    #expect(Set(ids).count == 40)
    #expect(ids.allSatisfy { $0.wholeMatch(of: /[A-Za-z0-9_-]{1,64}/) != nil })
  }

  @Test(arguments: [true, false]) func aWriteWhoseAnswerWasLostIsSettledByTheNextJoin(landed: Bool) async throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory)
    defer { pitch.close() }
    pitch.connect()
    try await pitch.ready()
    var runs = 0
    if landed { fake.links[0].deaf = true } else { fake.links[0].swallow = true }
    let write = Task {
      try await pitch.update { _ in
        runs += 1
        return JSONText(#"{"n":1}"#)
      }
    }
    try await eventually { fake.links[0].sent("set").count == 1 }
    fake.links[0].drop()
    #expect(try await write.value == JSONText(#"{"n":1}"#))
    // landed: the join shows version base+1 by this member, so it is not written again
    #expect(runs == (landed ? 1 : 2))
    #expect(fake.v == 1 && pitch.version == 1)
  }

  @Test func aGapInTheStampIsAResyncAndNothingPastItCounts() async throws {
    let t = MockTransport()
    let pitch = try makeClient { _ in t }
    defer { pitch.close() }
    var docs: [Int] = []
    pitch.observe { if case .document(let v, _, _) = $0 { docs.append(v) } }
    pitch.connect()
    try await eventually { t.sent.count == 1 }
    t.push(#"{"t":"joined","pitch":"abcdefghjk","you":"Native_Member","role":"player","host":"Native_Member","s":5,"ts":1,"members":[],"v":0,"by":null,"doc":null,"match":null,"rev":2,"key":"KeyOfNativeMemberKeyOfNativeMembe"}"#)
    try await pitch.ready()
    t.push(#"{"t":"doc","v":1,"by":"Other_Member","doc":{"a":1},"s":6,"ts":2}"#)
    t.push(#"{"t":"doc","v":3,"by":"Other_Member","doc":{"a":3},"s":8,"ts":3}"#)  // 7 missed
    t.push(#"{"t":"doc","v":4,"by":"Other_Member","doc":{"a":4},"s":9,"ts":4}"#)
    try await eventually { t.sent.contains { $0["t"]?.string == "resync" } }
    #expect(docs == [1] && pitch.s == 6 && pitch.gaps == 1)
    #expect(t.sent.filter { $0["t"]?.string == "resync" }.count == 1)
    t.push(#"{"t":"state","s":9,"ts":5,"host":"Native_Member","members":[],"v":4,"by":"Other_Member","doc":{"a":4},"match":null}"#)
    try await eventually { pitch.s == 9 }
    #expect(pitch.version == 4 && pitch.document == JSONText(#"{"a":4}"#))
    // an old frame (s not past the one held) is ignored
    t.push(#"{"t":"doc","v":2,"by":"Other_Member","doc":{"a":2},"s":7,"ts":6}"#)
    t.push(#"{"t":"host","host":"Other_Member","s":10,"ts":7}"#)
    try await eventually { pitch.host == "Other_Member" }
    #expect(pitch.version == 4 && pitch.s == 10)
  }

  /// A frame the client cannot read (here nested far past any frame's depth) is counted
  /// and dropped; a few of them end the client for good, "Can't reach the server", never
  /// a loop (security review, 2026-12-02).
  @Test func unreadableFramesAreDroppedThenEndTheClient() async throws {
    let t = MockTransport()
    let clock = ManualClock()
    let pitch = try makeClient({ _ in t }, clock: clock)
    defer { pitch.close() }
    pitch.connect()
    try await eventually { t.sent.count == 1 }
    t.push(#"{"t":"joined","pitch":"abcdefghjk","you":"Native_Member","role":"player","host":"Native_Member","s":0,"ts":1,"members":[],"v":0,"by":null,"doc":null,"match":null,"rev":2,"key":"KeyOfNativeMemberKeyOfNativeMembe"}"#)
    try await pitch.ready()
    let deep = #"{"t":"act","s":1,"ts":2,"a":"# + String(repeating: "[", count: 512) + String(repeating: "]", count: 512) + "}"
    t.push(deep)
    t.push(#"{"t":"host","host":"Other_Member","s":1,"ts":3}"#)
    try await eventually { pitch.host == "Other_Member" }
    #expect(pitch.unreadable == 1 && pitch.status == .open && pitch.finalError == nil, "one is dropped")
    // 100 levels: under the parser's own limit, past a frame's
    t.push(#"{"t":"act","s":2,"ts":4,"a":"# + String(repeating: "[", count: 100) + String(repeating: "]", count: 100) + "}")
    t.push("not json")
    try await eventually { pitch.status == .closed }
    #expect(pitch.unreadable == 3 && pitch.finalError?.code == "unreadable")
    pitch.connect()
    // a minute on, well past every retry wait (retryMax)
    await clock.run(.seconds(60))
    #expect(pitch.status == .closed && t.sent.filter { $0["t"]?.string == "join" }.count == 1, "never joined again")
  }

  @Test func framesBeforeJoinedAreIgnored() async throws {
    let t = MockTransport()
    let pitch = try makeClient { _ in t }
    defer { pitch.close() }
    pitch.connect()
    try await eventually { t.sent.count == 1 }
    t.push(#"{"t":"doc","v":9,"by":"Other_Member","doc":{"x":1},"s":1,"ts":1}"#)
    t.push(#"{"t":"joined","pitch":"abcdefghjk","you":"Native_Member","role":"player","host":"Native_Member","s":0,"ts":1,"members":[],"v":0,"by":null,"doc":null,"match":null,"rev":2,"key":"KeyOfNativeMemberKeyOfNativeMembe"}"#)
    try await pitch.ready()
    #expect(pitch.version == 0 && pitch.s == 0)
  }

  /// Actions are sent at once and never waited on; one whose answer was lost is sent
  /// again, as it was, after the reconnect, and the pitch answers it `dup` without
  /// storing it twice.
  @Test func actionsAreRetriedByIdAfterAReconnectAndStoredOnce() async throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory)
    defer { pitch.close() }
    pitch.connect()
    try await pitch.ready()
    fake.match = .init(n: 1, meta: JSONText("{}"), h0: "h0", at: 0, h: "h0", snap: "s0")
    fake.links[0].deaf = true
    pitch.act(id: "act-one-1", n: 1, seq: 1, a: JSONText(#"{"type":"x"}"#), h: "h1", snap: "s1", over: false)
    pitch.act(id: "act-two-2", n: 1, seq: 2, a: JSONText(#"{"type":"y"}"#), h: "h2", snap: "s2", over: true)
    try await eventually { fake.match?.acts.count == 2 }
    #expect(pitch.outbox.map(\.id) == ["act-one-1", "act-two-2"])
    let first = fake.links[0].sent("act")[0]
    #expect(first["c"]?.string == "ios" && first["over"] == nil)
    #expect(fake.links[0].sent("act")[1]["over"]?.bool == true)
    fake.links[0].drop()
    try await eventually { pitch.outbox.isEmpty }
    let oks = fake.links[1].got("ok")
    #expect(oks.count == 2 && oks.allSatisfy { $0["dup"]?.bool == true })
    #expect(fake.match?.acts.map(\.id) == ["act-one-1", "act-two-2"] && fake.match?.over == true)
    // the same frames, byte for byte
    #expect(fake.links[1].sent("act").map(\.raw) == fake.links[0].sent("act").map(\.raw))
    // a dup ok does not move s
    #expect(pitch.s == fake.s)
  }

  @Test func anActionTheClientMakesWhileAwayIsSentAfterTheJoin() async throws {
    let fake = FakePitch()
    fake.fresh = false
    fake.match = .init(n: 1, meta: JSONText("{}"), h0: "h0", at: 0, h: "h0", snap: "s0")
    let pitch = try makeClient(fake.factory)
    defer { pitch.close() }
    pitch.act(id: "early-1", n: 1, seq: 1, a: JSONText("{}"), h: "h1", snap: "s1", over: false)
    pitch.connect()
    try await eventually { pitch.outbox.isEmpty }
    #expect(fake.links[0].sent.map { $0["t"]?.string } == ["join", "act"])
    #expect(fake.match?.acts.count == 1)
  }

  @Test func aStartGoesAsOneMessageAndIsAnsweredWithItsMatchNumber() async throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory)
    defer { pitch.close() }
    pitch.connect()
    try await pitch.ready()
    let landed = try await pitch.start(
      base: 0, doc: JSONText(#"{"started":true}"#), n: 1, h: "h0", snap: "s0", meta: JSONText(#"{"v":1}"#))
    #expect(landed && pitch.version == 1 && pitch.by == pitch.you)
    let start = fake.links[0].sent("start")[0]
    #expect(start.members.map(\.key) == ["t", "id", "base", "doc", "n", "h", "snap", "meta"])
    #expect(fake.match?.n == 1 && fake.match?.meta == JSONText(#"{"v":1}"#))
    // a START on a stale base is answered `no`: false, and the lobby is the pitch's
    #expect(try await pitch.start(base: 0, doc: JSONText("{}"), n: 2, h: "h", snap: "s", meta: JSONText("{}")) == false)
    // the wrong match number is the pitch's error
    await #expect(throws: PitchError.self) {
      _ = try await pitch.start(base: 1, doc: JSONText("{}"), n: 5, h: "h", snap: "s", meta: JSONText("{}"))
    }
  }

  /// The web's own keep-alive (ping after 20 s of quiet, pong within 10 s), on a test
  /// clock: nothing here waits in real time, so a busy host cannot drop the live socket.
  @Test func theKeepAliveIsTheLiteralPingAndASilentSocketIsDropped() async throws {
    let fake = FakePitch()
    let clock = ManualClock()
    let timing = PitchClient.Timing()
    let pitch = try makeClient(fake.factory, timing: timing, clock: clock)
    defer { pitch.close() }
    pitch.connect()
    try await pitch.ready()
    // answered: a ping each 20 s of quiet, never sooner, and the socket stays
    #expect(!(await clock.run(timing.ping - .seconds(1), until: { !fake.links.last!.sent("ping").isEmpty })))
    #expect(await clock.run(.seconds(60), until: { fake.links.last!.sent("ping").count >= 2 }))
    #expect(fake.links.count == 1 && pitch.status == .open)
    // not answered within the pong wait: gone, and the client joins again on a new socket
    let count = fake.links.count
    fake.links.last!.noPong = true
    #expect(await clock.run(timing.ping + timing.pong + .seconds(5), until: { fake.links.count > count && pitch.status == .open }))
  }

  /// Joined and dropped at once, again and again: each wait is longer than the last. One that
  /// held for as long as the longest wait starts them anew.
  @Test func aConnectionThatNeverHoldsIsTriedMoreSlowly() async throws {
    let fake = FakePitch()
    let clock = ManualClock()
    let timing = PitchClient.Timing()
    let pitch = try makeClient(fake.factory, timing: timing, clock: clock)
    defer { pitch.close() }
    pitch.connect()
    try await pitch.ready()
    func back() async throws -> Int {
      let count = fake.links.count, from = clock.ms
      fake.links.last!.drop()
      try await eventually { pitch.status == .reconnecting }
      #expect(await clock.run(.seconds(20), until: { fake.links.count > count && pitch.status == .open }))
      return clock.ms - from
    }
    var waits: [Int] = []
    for _ in 0..<5 { waits.append(try await back()) }
    #expect(waits.last! > 5000, "\(waits)")
    #expect(!(await clock.run(timing.retryMax, until: { pitch.status != .open })))
    #expect(try await back() < 1000)
  }

  /// The same member (its id and, revision 2, its key, kept on the device) on a second
  /// connection replaces the first.
  @Test func theSameMemberSomewhereElseReplacesThisOne() async throws {
    let fake = FakePitch()
    let kept = ObserverPitchIdentities()
    let a = try makeClient(fake.factory, identities: kept)
    defer { a.close() }
    a.connect()
    try await a.ready()
    let b = try makeClient(fake.factory, identities: kept)
    defer { b.close() }
    b.connect()
    try await b.ready()
    try await eventually { a.status == .replaced }
    await #expect(throws: PitchError.self) { try await a.ready() }
    #expect(fake.links.count == 2)
  }

  @Test func aJoinErrorClosesTheClient() async throws {
    let fake = FakePitch()
    let watcher = try makeClient(fake.factory, observing: true)
    defer { watcher.close() }
    var errors: [String] = []
    watcher.observe {
      if case .message(let m) = $0, m["t"]?.string == "error" { errors.append(m["code"]?.string ?? "") }
    }
    watcher.connect()
    await #expect(throws: PitchError.self) { try await watcher.ready() }
    #expect(errors == ["no-pitch"] && watcher.status == .closed)
    #expect(fake.links[0].sent[0]["role"]?.string == "observer")
  }

  @Test func castsGoOnlyWhenJoinedAndAllMarksTheOnesObserversMustSee() async throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory)
    defer { pitch.close() }
    #expect(!pitch.cast(JSONText(#"{"t":"aim"}"#)))
    pitch.connect()
    try await pitch.ready()
    #expect(pitch.cast(JSONText(#"{"t":"aim"}"#)))
    #expect(pitch.cast(JSONText(#"{"t":"aim","final":1}"#), all: true))
    #expect(pitch.list(JSONText(#"{"seats":2,"state":"waiting"}"#)))
    try await eventually { fake.links[0].sent("cast").count == 2 && fake.open != nil }
    let casts = fake.links[0].sent("cast")
    #expect(casts[0]["all"] == nil && casts[1]["all"]?.bool == true)
    #expect(fake.open == JSONText(#"{"seats":2,"state":"waiting"}"#))
  }

  @Test func leaveSaysSoThenCloses() async throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory)
    pitch.connect()
    try await pitch.ready()
    await pitch.leave()
    #expect(fake.links[0].sent.last?["t"]?.string == "leave")
    #expect(pitch.status == .closed && fake.members.isEmpty)
  }

  /// The web's pitch-client.js tune: the numbers both clients keep.
  @Test func theTimingIsTheWebs() {
    let t = PitchClient.Timing()
    #expect(t.firstRetry == .milliseconds(300) && t.retry == .seconds(1) && t.retryMax == .seconds(10))
    #expect(t.ping == .seconds(20) && t.pong == .seconds(10) && t.answer == .seconds(10))
    // The client handles "replaced" separately so it can also report a kick.
    #expect(PitchClient.final == [
      "full", "no-pitch", "bad-member", "bad-role", "already-joined", "bad-message", "bad-key", "update",
      "faded", "elsewhere",
    ])
  }

  /// An action whose answer was lost goes again once the whole match has come, as after a join.
  @Test func anUnansweredActionGoesAgainAfterTheWholeMatch() async throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory)
    defer { pitch.close() }
    pitch.connect()
    try await pitch.ready()
    fake.match = .init(n: 1, meta: JSONText("{}"), h0: "h0", at: 0, h: "h0", snap: "s0")
    fake.links[0].deaf = true
    pitch.act(id: "act-one-1", n: 1, seq: 1, a: JSONText(#"{"type":"x"}"#), h: "h1", snap: "s1", over: false)
    try await eventually { fake.match?.acts.count == 1 }
    fake.links[0].deaf = false
    #expect(pitch.outbox.count == 1)
    pitch.resync()
    try await eventually { pitch.outbox.isEmpty }
    #expect(fake.match?.acts.count == 1)
  }

  /// A refused action takes every later pending one with it: each follows the refused one.
  @Test func aRefusalDropsThatActionAndEveryLaterOne() async throws {
    var sockets: [MockTransport] = []
    let pitch = try makeClient({ _ in
      let t = MockTransport()
      sockets.append(t)
      return t
    })
    defer { pitch.close() }
    pitch.connect()
    try await eventually { sockets.count == 1 && !sockets[0].sent.isEmpty }
    sockets[0].push(#"{"t":"joined","pitch":"abcdefghjk","you":"Native_Member","role":"player","host":"Native_Member","s":1,"ts":1,"members":[],"limits":{},"v":0,"by":null,"doc":null,"match":null,"rev":2,"key":"KeyOfNativeMemberKeyOfNativeMembe"}"#)
    try await pitch.ready()
    for i in 1...3 {
      pitch.act(id: "act-\(i)", n: 1, seq: i, a: JSONText("{}"), h: "h\(i)", snap: "s", over: false)
    }
    try await eventually { pitch.outbox.count == 3 }
    sockets[0].push(#"{"t":"refused","id":"act-2","n":1,"seq":2,"why":"seq","head":{"n":1,"seq":0,"h":"h0"}}"#)
    try await eventually { pitch.outbox.map(\.id) == ["act-1"] }
  }

  /// A paused mode: final, and said as the web says it, for a start and a join.
  @Test func aJoinRefusedForTheAccountKeepsItsReason() async throws {
    let error = PitchError("variant", "English.", re: "join", why: "account")
    #expect(RefusalWords.join(error) == "This mode is currently unavailable.")
    #expect(RefusalWords.join(PitchError("variant", re: "join", why: "expired")) == nil)
    #expect(RefusalWords.join(PitchError("variant")) == nil && RefusalWords.join(PitchError("full", why: "account")) == nil)
    #expect(RefusalWords.start(PitchError("variant", re: "start", why: "account")) == "This mode is currently unavailable.")
    #expect(RefusalWords.start(PitchError("options"))?.contains("an option yours doesn't know") == true)
    #expect(RefusalWords.start(PitchError("not-host")) == nil)

    let socket = MockTransport()
    let pitch = try PitchClient(
      url: URL(string: "ws://127.0.0.1:1")!, pitch: "k7mpq2rstwxy", appVersion: "4.0.0", store: MemoryID(),
      variant: "power", timing: fastTiming(), factory: { _ in socket })
    defer { pitch.close() }
    pitch.connect()
    try await eventually { !socket.sent.isEmpty }
    socket.push(#"{"t":"error","re":"join","code":"variant","why":"account","variant":"power","message":"English."}"#)
    try await eventually { pitch.status == .closed }
    #expect(pitch.finalError == error)
  }

  /// A join refused for now (not in the web's FINAL list) is tried again; one refused for
  /// good closes the client.
  @Test func aJoinRefusedForNowIsTriedAgain() async throws {
    var sockets: [MockTransport] = []
    let pitch = try makeClient({ _ in
      let t = MockTransport()
      sockets.append(t)
      return t
    })
    defer { pitch.close() }
    pitch.connect()
    try await eventually { sockets.count == 1 && !sockets[0].sent.isEmpty }
    sockets[0].push(#"{"t":"error","re":"join","code":"busy","message":"Busy."}"#)
    try await eventually { sockets.count == 2 && !sockets[1].sent.isEmpty }
    #expect(pitch.status == .connecting)
    sockets[1].push(#"{"t":"error","re":"join","code":"full","message":"Full."}"#)
    try await eventually { pitch.status == .closed }
    try await Task.sleep(for: .milliseconds(30))
    #expect(sockets.count == 2)
  }

  /// The device came online or the app became active: a reconnect waiting out its
  /// backoff goes at once, and an open socket is checked with a ping.
  @Test func retryNowSkipsTheBackoffOrPingsAnOpenSocket() async throws {
    var sockets: [MockTransport] = []
    var slow = fastTiming()
    slow.firstRetry = .seconds(600)
    slow.retry = .seconds(600)
    let pitch = try makeClient(
      { _ in
        let t = MockTransport()
        sockets.append(t)
        return t
      }, timing: slow)
    defer { pitch.close() }
    pitch.connect()
    try await eventually { sockets.count == 1 && !sockets[0].sent.isEmpty }
    let joined = #"{"t":"joined","pitch":"abcdefghjk","you":"Native_Member","role":"player","host":"Native_Member","s":1,"ts":1,"members":[],"limits":{},"v":0,"by":null,"doc":null,"match":null,"rev":2,"key":"KeyOfNativeMemberKeyOfNativeMembe"}"#
    sockets[0].push(joined)
    try await pitch.ready()
    pitch.retryNow()
    try await eventually { sockets[0].frames.last == "ping" }
    sockets[0].close()
    try await eventually { pitch.status == .reconnecting }
    try await Task.sleep(for: .milliseconds(20))
    #expect(sockets.count == 1)  // waiting out a long backoff
    pitch.retryNow()
    try await eventually { sockets.count == 2 }
  }
}

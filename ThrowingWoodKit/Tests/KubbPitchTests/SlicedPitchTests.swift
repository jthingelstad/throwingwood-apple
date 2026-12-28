import Foundation
import Testing

@testable import KubbEngine

@testable import KubbPitch

// ci-reads: PitchController
/// The pitch's engine computing throws a slice a frame (engine 1.7.0, `PitchController.slicing`;
/// kubb-engine docs/CLIENTS.md "1.7.0: sliced throws"): another member's checked throw
/// (`applyFrom`), this member's own as the pitch takes it, and the rebuild of a match from
/// the pitch's log, each pumped a slice at a time, play exactly the match the whole calls
/// play, and nothing of the pitch is handled while one is in flight.
@Suite(.tags(.fullMatch)) @MainActor struct SlicedPitchTests {
  /// Two people, A the host and B, raised by the engine, started on seed 7; `sliced` on both.
  func pair(_ fake: FakePitch, sliced: Bool, keptB: ObserverPitchIdentities) async throws -> (PitchController, PitchController) {
    let a = try await player(fake, "Member_A1", identities: ObserverPitchIdentities())
    let b = try await player(fake, "Member_B1", identities: keptB)
    a.slicing = sliced
    b.slicing = sliced
    // a small budget, so each throw is surely in flight for a while, whatever the machine
    a.sliceBudgetMs = 0.3
    b.sliceBudgetMs = 0.3
    try await a.joinTeam("A")
    try await b.joinTeam("B")
    _ = try await a.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])
    try await eventually { b.pitch.version == a.pitch.version && a.pitch.version >= 3 }
    #expect(try await a.start(seed: 7, at: startAt))
    try await pumping([a, b]) { b.state == .match && !a.inFlight && !b.inFlight }
    return (a, b)
  }

  /// Until `test` holds, each controller pumped a slice (as the app's frames pump it) every
  /// millisecond. `sawInFlight` notes any controller with a job in flight meanwhile.
  func pumping(_ ps: [PitchController], sawInFlight: ((PitchController) -> Void)? = nil, _ test: () -> Bool) async throws {
    for _ in 0..<20_000 {
      if test() { return }
      for p in ps {
        if p.inFlight { sawInFlight?(p) }
        p.pump()
      }
      try await Task.sleep(for: .milliseconds(1))
    }
    throw PitchError("test-timeout")
  }

  /// What the test saw, kept on the main actor (a closure and a task write it).
  @MainActor final class Seen {
    var remote = false, own = false, rebuilt = false
    var landed: Bool?
  }

  struct Played: Equatable {
    var hashes: [String] = []
    var rejoined = ""
  }

  func play(sliced: Bool, plays: Bool) async throws -> (Played, remoteInFlight: Bool, ownInFlight: Bool, rebuildInFlight: Bool) {
    let fake = FakePitch()
    fake.plays = plays
    let keptB = ObserverPitchIdentities()
    let (a, first) = try await pair(fake, sliced: sliced, keptB: keptB)
    var b = first
    defer { a.close() }
    var out = Played()
    let seen = Seen()
    var made = 0
    func throwOnce() async throws {
      let actor = a.mayAct ? a : b.mayAct ? b : nil
      let peer = actor === a ? b : a
      guard let actor, let action = try honestThrow(actor) else { throw PitchError("no throw") }
      let taken = Seen()
      let take = Task { @MainActor in taken.landed = try await actor.take(action) }
      try await pumping([a, b], sawInFlight: { p in if p === actor { seen.own = true } else if p === peer { seen.remote = true } }) {
        taken.landed != nil
      }
      _ = try await take.value
      #expect(taken.landed == true)
      made += 1
      try await pumping([a, b], sawInFlight: { p in if p === peer { seen.remote = true } }) {
        a.sequence == made && b.sequence == made && a.outstanding.isEmpty && b.outstanding.isEmpty && !a.inFlight
          && !b.inFlight
      }
      #expect(try hash(a) == hash(b))
      out.hashes.append(try hash(a))
    }
    for _ in 0..<4 { try await throwOnce() }
    // B opens the app again: the match is rebuilt from the pitch's log, sliced too
    b.close()
    // (made as `player` makes it, slicing before it connects: the join brings the log)
    let pitch = try makeClient(fake.factory, store: MemoryID("Someone_New"), identities: keptB)
    b = try PitchController(pitch: pitch, engines: EngineShelf(appVersion: "0.0-test"))
    b.slicing = sliced
    b.sliceBudgetMs = 0.3
    b.connect()
    try await pitch.ready()
    defer { b.close() }
    let rejoin = b
    try await pumping([a, b], sawInFlight: { p in if p === rejoin { seen.rebuilt = true } }) {
      b.state == .match && b.sequence == made && !b.inFlight
    }
    #expect(!b.partWay && b.outOfStep == nil && b.adoptions == 1)
    out.rejoined = try hash(b)
    #expect(out.rejoined == (try hash(a)))
    // and plays on
    for _ in 0..<2 { try await throwOnce() }
    #expect(a.state == .match && b.state == .match)
    return (out, seen.remote, seen.own, seen.rebuilt)
  }

  /// `plays`: the pitch plays the match, and one who comes back takes it as it stands;
  /// else they make it again from its log.
  @Test(arguments: [true, false]) func aSlicedPitchMatchIsTheWholeOne(plays: Bool) async throws {
    let whole = try await play(sliced: false, plays: plays)
    #expect(!whole.remoteInFlight && !whole.ownInFlight && !whole.rebuildInFlight)
    let sliced = try await play(sliced: true, plays: plays)
    #expect(sliced.0 == whole.0)
    // each kind of call was in flight at least once: another member's throw checked, this
    // member's own taken, and the rebuild from the log
    #expect(sliced.remoteInFlight)
    #expect(sliced.ownInFlight)
    #expect(sliced.rebuildInFlight == !plays)
  }

  /// While a job is in flight nothing of the pitch is handled: events wait, in order, and
  /// `finishFlight` (the app going to the background) completes it and handles them.
  @Test func eventsWaitForTheJobAndFinishCompletesIt() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake, sliced: true, keptB: ObserverPitchIdentities())
    defer {
      a.close()
      b.close()
    }
    let actor = a.mayAct ? a : b
    let peer = actor === a ? b : a
    let action = try #require(try honestThrow(actor))
    let taken = Seen()
    let take = Task { @MainActor in taken.landed = try await actor.take(action) }
    // only the actor is pumped: the peer's checked apply stays in flight once the act comes
    try await pumping([actor]) { taken.landed != nil }
    _ = try await take.value
    #expect(taken.landed == true)
    try await eventually { peer.inFlight }
    let before = peer.sequence
    #expect(throws: EngineError.self) { try peer.engine.hash() }
    peer.finishFlight()
    #expect(!peer.inFlight && peer.sequence == before + 1)
    #expect(try hash(peer) == hash(actor))
  }

  /// The connection drops while this member's own throw is being computed: the throw is
  /// kept and sent on the reconnect, as one already in the outbox is, and the match goes on.
  /// (It was refused after the engine had played it, so the engine stayed a throw ahead of
  /// the match and every throw after it was refused.)
  @Test func aThrowReleasedAsTheConnectionDropsIsSentOnTheReconnect() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake, sliced: true, keptB: ObserverPitchIdentities())
    defer {
      a.close()
      b.close()
    }
    for made in 1...3 {
      let actor = a.mayAct ? a : b
      let action = try #require(try honestThrow(actor))
      let taken = Seen()
      actor.submit(action) { taken.landed = try? $0.get() }
      #expect(actor.inFlight)
      if made == 1 {
        for link in fake.links(of: actor.pitch.you) { link.drop() }
        try await eventually { actor.pitch.status != .open }
        #expect(actor.inFlight && taken.landed == nil)
        // the last slice, with the line still down
        actor.finishFlight()
        #expect(taken.landed == true && actor.outstanding.count == 1)
      }
      try await pumping([a, b]) {
        taken.landed != nil && a.sequence == made && b.sequence == made && a.outstanding.isEmpty
          && b.outstanding.isEmpty && !a.inFlight && !b.inFlight && actor.pitch.status == .open
      }
      #expect(taken.landed == true)
      #expect(try hash(a) == hash(b))
    }
    #expect(a.state == .match && b.state == .match)
  }

  /// An engine refusal from a rebuild's later slice (a log the engine cannot take, met only
  /// part way through) is what the same refusal from the whole call is: the match out of
  /// step as a start that is not one (`.start`, with the engine's words), never a failed
  /// pitch. The refusal is made here by the test, in the rejoining member's engine.
  @Test func aRebuildRefusedInALaterSliceIsOutOfStepAsTheWholeOne() async throws {
    var seen: [OutOfStep?] = []
    for sliced in [false, true] {
      let fake = FakePitch()
      fake.plays = false  // the match made again from its log
      let keptB = ObserverPitchIdentities()
      var (a, b) = try await pair(fake, sliced: false, keptB: keptB)
      defer { a.close() }
      var made = 0
      for _ in 0..<20 where made < 4 {
        let actor = a.mayAct ? a : b.mayAct ? b : nil
        guard let actor, let action = try honestThrow(actor) else { break }
        #expect(try await actor.take(action))
        made += 1
        try await eventually { a.sequence == made && b.sequence == made && a.outstanding.isEmpty && b.outstanding.isEmpty }
      }
      #expect(made == 4)
      b.close()
      let shelf = try EngineShelf(appVersion: "0.0-test")
      let refuse = #"tw.web.trust.apply = function() error("rebuild: the start is not one this test allows", 0) end"#
      if !sliced { try shelf.newest.run(refuse, name: "=forged") }
      let pitch = try makeClient(fake.factory, store: MemoryID("Someone_New"), identities: keptB)
      b = try PitchController(pitch: pitch, engines: shelf)
      b.slicing = sliced
      b.sliceBudgetMs = 0  // one physics step a slice: the rebuild is surely still in flight
      b.connect()
      try await pitch.ready()
      defer { b.close() }
      if sliced {
        try await eventually { b.inFlight }
        // the rebuild has begun (its start was taken): the next log entry is refused
        try b.engine.run(refuse, name: "=forged")
        try await pumpingOne(b) { !b.inFlight }
      }
      try await eventually { b.state == .outOfStep || b.state == .failed }
      #expect(b.state == .outOfStep, "\(sliced ? "sliced" : "whole"): \(b.lastError ?? "")")
      #expect(b.outOfStep?.kind == .start)
      #expect(!b.mayAct)
      seen.append(b.outOfStep)
    }
    #expect(seen[0]?.why == seen[1]?.why && seen[0]?.why?.contains("not one this test allows") == true)
  }

  func pumpingOne(_ p: PitchController, _ test: () -> Bool) async throws {
    for _ in 0..<200_000 {
      if test() { return }
      p.pump()
      await Task.yield()
    }
    throw PitchError("test-timeout")
  }

  /// The actions missed while away (a resume, `joined` with `full: false`) are applied one
  /// after another, each throw a slice a frame, and the member ends in step.
  @Test func aResumeIsAppliedSliceBySlice() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake, sliced: true, keptB: ObserverPitchIdentities())
    defer {
      a.close()
      b.close()
    }
    var made = 0
    func throwOnce(_ ps: [PitchController]) async throws {
      let actor = a.mayAct ? a : b
      let action = try #require(try honestThrow(actor))
      let taken = Seen()
      let take = Task { @MainActor in taken.landed = try await actor.take(action) }
      try await pumping(ps) { taken.landed != nil }
      _ = try await take.value
      made += 1
    }
    // the first throws, then B away while A's go on
    for _ in 0..<2 {
      try await throwOnce([a, b])
      try await pumping([a, b]) { a.sequence == made && b.sequence == made && !a.inFlight && !b.inFlight }
    }
    // B goes when A is to throw (A's batons, the host's own)
    for _ in 0..<12 where !a.mayAct {
      try await throwOnce([a, b])
      try await pumping([a, b]) { a.sequence == made && b.sequence == made && !a.inFlight && !b.inFlight }
    }
    b.pitch.close()
    var away = 0
    for _ in 0..<12 where away < 2 {
      try await pumping([a]) { a.mayAct || !a.outstanding.isEmpty }
      guard a.mayAct else { break }
      try await throwOnce([a])
      try await pumping([a]) { a.outstanding.isEmpty && !a.inFlight }
      away += 1
    }
    try #require(away >= 1, "A threw while B was away")
    let seen = Seen()
    b.pitch.connect()
    try await pumping([a, b], sawInFlight: { p in if p === b { seen.remote = true } }) {
      b.sequence == made && !b.inFlight && b.state == .match
    }
    #expect(seen.remote, "the missed throws were computed a slice at a time")
    #expect(b.adoptions == 0 && b.outOfStep == nil)
    #expect(try hash(b) == hash(a))
  }
  /// The host away past its grace (a TV that sleeps): the host passes to the other member,
  /// who plays on; back, the missed throws are computed a slice at a time and the seat's
  /// control (the host's no more) changes only once the job is complete, never under it
  /// (`setControl: a applyFrom is in flight`, Apple TV QA 2026-12-02). Handed the host
  /// back mid-catch-up (the hardened server's way), the same holds.
  @Test(arguments: [false, true]) func aHostBackAfterItsGraceCatchesUpInStep(handedBack: Bool) async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake, sliced: true, keptB: ObserverPitchIdentities())
    defer {
      a.close()
      b.close()
    }
    var made = 0
    func throwOnce(_ ps: [PitchController]) async throws {
      let actor = try #require(ps.first { $0.mayAct })
      let action = try #require(try honestThrow(actor))
      let taken = Seen()
      let take = Task { @MainActor in taken.landed = try await actor.take(action) }
      try await pumping(ps) { taken.landed != nil }
      _ = try await take.value
      #expect(taken.landed == true)
      made += 1
    }
    for _ in 0..<2 {
      try await pumping([a, b]) { a.mayAct || b.mayAct }
      try await throwOnce([a, b])
      try await pumping([a, b]) { a.sequence == made && b.sequence == made && !a.inFlight && !b.inFlight }
    }
    // A, the host, away; the pitch passes the host to B, who plays on for both
    a.pitch.close()
    try await eventually { fake.links(of: "Member_A1").allSatisfy(\.closed) }
    if fake.host != "Member_B1" { fake.passHost(to: "Member_B1") }
    try await pumping([b]) { b.pitch.host == "Member_B1" && b.mayAct }
    for _ in 0..<3 where b.mayAct {
      try await throwOnce([b])
      try await pumping([b]) { b.outstanding.isEmpty && !b.inFlight }
      try await pumping([b]) { b.mayAct || b.sequence == made }
    }
    try #require(made >= 3, "B threw while A was away")
    var sawInFlight = false
    var handed = false
    a.pitch.connect()
    try await pumping([a, b], sawInFlight: { p in
      guard p === a else { return }
      sawInFlight = true
      if handedBack, !handed {
        handed = true
        fake.passHost(to: "Member_A1")
      }
    }) {
      a.state == .failed || (a.sequence == made && !a.inFlight && a.state == .match && (!handedBack || a.pitch.host == "Member_A1"))
    }
    #expect(sawInFlight, "the missed throws were computed a slice at a time")
    #expect(a.state == .match && a.outOfStep == nil, "\(a.lastError ?? "")")
    #expect(try hash(a) == hash(b))
    // the seat as the pitch has it now: both sides only when A is host again (the bots are
    // the pitch's)
    let control = try JSONNode.parse(a.control.text)
    let host = handedBack
    #expect(control["cpu"]?.bool == false)
    #expect(control["sides"]?.items.compactMap(\.string) == (host ? ["A", "B"] : ["A"]))
    if handedBack, !handed { Issue.record("never in flight to hand back during") }
  }
}

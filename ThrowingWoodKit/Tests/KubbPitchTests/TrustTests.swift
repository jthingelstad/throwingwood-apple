import Foundation
import KubbEngine
import Testing

@testable import KubbPitch

/// A shared match you do not have to trust (engine 1.5.0; docs/ONLINE.md "A match you do
/// not have to trust"; kubb-engine docs/CLIENTS.md "1.5 on top"): every action another
/// member sends is applied through `applyFrom` with its sender, the host and the live check,
/// and a refusal is the match out of step, on the last good state, with nothing more sent;
/// a head the pitch offers is never taken as it comes. That is a match the apps play between
/// them (`fake.plays = false`); one the pitch plays is in ServedPitch's own tests. The hostile cases are the engine's own (its
/// tests/lua/session/test_trust.lua), played here through the real controller against
/// FakePitch. On a pitch running an older engine (1.4) the sender is still checked first.
@Suite @MainActor struct TrustTests {
  let resignA = JSONText(#"{"type":"resign","side":"A"}"#)
  let resignB = JSONText(#"{"type":"resign","side":"B"}"#)

  /// Two people, A the host and B, on `minor` (nil: every engine this build carries, so
  /// the newest), raised by the engine so every action is a throw; started.
  func pair(_ fake: FakePitch, minor: String? = nil, togo: Bool = false, timing: PitchClient.Timing = fastTiming()) async throws -> (PitchController, PitchController) {
    fake.plays = false
    let shelf = { try minor.map { try EngineShelf(engine: Engine(minor: $0, appVersion: "0.0-test")) } ?? EngineShelf(appVersion: "0.0-test") }
    let a = try await player(fake, "Member_A1", engines: shelf(), timing: timing)
    let b = try await player(fake, "Member_B1", engines: shelf(), timing: timing)
    if togo { #expect(try await a.prepareLobby(options: [:])) }
    try await a.joinTeam("A")
    try await b.joinTeam("B")
    _ = try await a.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])
    try await eventually { b.pitch.version == a.pitch.version && a.pitch.version >= 3 }
    #expect(try await a.start(seed: 7, at: startAt))
    try await eventually { b.state == .match }
    return (a, b)
  }

  /// `member`'s state is out of step for the reason given, on the hash it had, and it sends
  /// nothing more for the match.
  func isOutOfStep(
    _ p: PitchController, _ fake: FakePitch, kind: OutOfStep.Kind, why: String? = nil, refused: String? = nil,
    hash before: String, _ loc: SourceLocation = #_sourceLocation
  ) async throws {
    try await eventually { p.state == .outOfStep }
    #expect(p.outOfStep?.kind == kind, sourceLocation: loc)
    if let why { #expect(p.outOfStep?.why == why, sourceLocation: loc) }
    if let refused { #expect(p.outOfStep?.refused == refused, sourceLocation: loc) }
    #expect(try hash(p) == before, "the last good state", sourceLocation: loc)
    #expect(!p.mayAct, sourceLocation: loc)
    let sent = fake.links(of: p.pitch.you).flatMap { $0.sent("act") }.count
    // nothing more: no action, no frame
    if let action = try honestThrow(p) { #expect(try await p.take(action) == false, sourceLocation: loc) }
    #expect(try await p.frame(JSONText(#"{"dt":0.016}"#)) == nil, sourceLocation: loc)
    #expect(fake.links(of: p.pitch.you).flatMap { $0.sent("act") }.count == sent, sourceLocation: loc)
  }

  // MARK: honest play

  /// Honest play is unaffected: two people throw in turn, each throw checked by the other's
  /// engine (the dial's throw, the sender a person of the throwing side), in step hash for
  /// hash; a throw's `launch.tip` (engine 1.5's square arrival) goes on the wire exactly as
  /// the engine made it.
  @Test func honestPlayIsCheckedAndStaysInStep() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake)
    defer {
      a.close()
      b.close()
    }
    #expect(a.engine.minor == Engine.newest)
    var made: [JSONText] = []
    for _ in 0..<40 where made.count < 8 {
      let actor = a.mayAct ? a : b.mayAct ? b : nil
      guard let actor, let action = try honestThrow(actor) else { break }
      #expect(try await actor.take(action))
      made.append(action)
      try await eventually {
        a.sequence == made.count && b.sequence == made.count && a.outstanding.isEmpty && b.outstanding.isEmpty
      }
      #expect(try hash(a) == hash(b))
    }
    #expect(made.count >= 6)
    #expect(a.applied + b.applied == made.count && a.state == .match && b.state == .match)
    #expect(a.outOfStep == nil && b.outOfStep == nil)
    // relayed byte for byte, the lean at the release among it
    #expect(fake.match?.acts.map(\.a) == made)
    #expect(try made.contains { try JSONNode.parse($0)["launch"]?["tip"]?.double != nil })
  }

  // MARK: the engine's hostile cases

  /// While a player is away the host throws for them. The one away comes back and hosts
  /// again, and a throw made just before that reaches the pitch just after: the pitch keeps
  /// it, so it counts here too. Later, the same throw is refused as any other.
  @Test(arguments: [true, false]) func aStandInsThrowCountsJustAfterTheHostChanges(soon: Bool) async throws {
    let fake = FakePitch()
    var timing = fastTiming()
    if !soon { timing.hostLate = .zero }
    let (a, b) = try await pair(fake, timing: timing)
    defer {
      a.close()
      b.close()
    }
    fake.passHost(to: "Member_B1")
    try await eventually { a.pitch.host == "Member_B1" }
    let made = try #require(try honestThrow(a))  // A's throw, made by the one standing in
    let peer = try peerAction(fake, made)
    let before = try hash(a)
    fake.passHost(to: "Member_A1")
    try await eventually { a.pitch.isHost }
    fake.store(from: "Member_B1", id: "late-1", seq: 1, a: made, h: peer.h, snap: peer.snap, over: false)
    guard soon else {
      return try await isOutOfStep(
        a, fake, kind: .refused, why: "a throw for the other side", refused: "sender", hash: before)
    }
    try await eventually { a.sequence == 1 || a.state == .outOfStep }
    #expect(a.state == .match && a.outOfStep == nil)
    #expect(try hash(a) == peer.h)
  }

  /// A throw for the other side (B's player throws A's baton): refused before anything
  /// changes, the match out of step on the last good state.
  @Test func aThrowForTheOtherSideIsRefused() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake)
    defer {
      a.close()
      b.close()
    }
    let before = try hash(a)
    let forged = try #require(try honestThrow(a))  // A's throw, as the dial makes it
    let peer = try peerAction(fake, forged)
    fake.store(from: "Member_B1", id: "forged-1", seq: 1, a: forged, h: peer.h, snap: peer.snap, over: false)
    try await isOutOfStep(a, fake, kind: .refused, why: "a throw for the other side", refused: "sender", hash: before)
    #expect(a.outOfStep?.from == "Member_B1" && a.outOfStep?.seq == 1)
  }

  /// A resignation for the other team: refused.
  @Test func aResignationForTheOtherTeamIsRefused() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake)
    defer {
      a.close()
      b.close()
    }
    let before = try hash(a)
    let peer = try peerAction(fake, resignA)
    fake.store(from: "Member_B1", id: "forged-1", seq: 1, a: resignA, h: peer.h, snap: peer.snap, over: true)
    try await isOutOfStep(
      a, fake, kind: .refused, why: "a resignation for a side the sender is not on", refused: "sender", hash: before)
  }

  /// An observer's action (a member who plays neither side and is no host): refused.
  @Test func anObserversActionIsRefused() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake)
    let o = try await player(fake, "Watcher_01", observing: true)
    defer {
      a.close()
      b.close()
      o.close()
    }
    try await eventually { o.state == .match }
    let before = try hash(a)
    let forged = try #require(try honestThrow(a))
    let peer = try peerAction(fake, forged)
    fake.store(from: "Watcher_01", id: "forged-1", seq: 1, a: forged, h: peer.h, snap: peer.snap, over: false)
    try await isOutOfStep(a, fake, kind: .refused, why: "not a player of this match", refused: "sender", hash: before)
    try await isOutOfStep(b, fake, kind: .refused, why: "not a player of this match", refused: "sender", hash: before)
  }

  /// An off-dial throw from the right player: a scripted launch, and the dial's own throw
  /// bent a little (8% faster): refused by the live check (`refused: "dial"`).
  @Test func anOffDialThrowIsRefused() async throws {
    for bend in [false, true] {
      let fake = FakePitch()
      let (a, b) = try await pair(fake)
      defer {
        a.close()
        b.close()
      }
      let before = try hash(b)
      var forged = try #require(try scriptedThrow(a))
      if bend {
        let honest = try JSONNode.parse(try #require(try honestThrow(a)))
        let speed = try #require(honest["launch"]?["speed"]?.double)
        let launch = PitchController.with(try #require(honest["launch"]), [("speed", .number(speed * 1.08))])
        forged = PitchController.with(honest, [("launch", launch)]).json
      }
      let peer = try peerAction(fake, forged)
      fake.store(from: "Member_A1", id: "forged-1", seq: 1, a: forged, h: peer.h, snap: peer.snap, over: false,
        except: fake.links(of: "Member_A1").last)
      try await isOutOfStep(b, fake, kind: .refused, refused: "dial", hash: before)
    }
  }

  /// A forged computer throw from the host: refused (`refused: "computer"`); the
  /// computer's own throw, from the host, is taken.
  @Test func aForgedComputerThrowIsRefused() async throws {
    let fake = FakePitch()
    fake.plays = false
    let host = try await player(fake, "Member_A1")
    let w = try await player(fake, "Member_W1")  // on the pitch, on no team
    defer {
      host.close()
      w.close()
    }
    try await host.joinTeam("A")
    _ = try await host.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])
    #expect(try await host.start(seed: 1001, at: startAt))
    try await eventually { w.state == .match }
    // the person's batons until the computer's turn
    for _ in 0..<12 {
      if try JSONNode.parse(host.need)["cpu"]?.bool == true { break }
      let action = try #require(try honestThrow(host))
      #expect(try await host.take(action))
      try await eventually { w.sequence == host.sequence && host.outstanding.isEmpty }
    }
    #expect(try JSONNode.parse(w.need)["cpu"]?.bool == true)
    let before = try hash(w)
    let own = try JSONNode.parse(try #require(try honestThrow(host)))
    let speed = try #require(own["launch"]?["speed"]?.double)
    let forged = PitchController.with(
      own, [("launch", PitchController.with(try #require(own["launch"]), [("speed", .number(speed * 1.2))]))]
    ).json
    let peer = try peerAction(fake, forged)
    let seq = host.sequence + 1
    fake.store(from: "Member_A1", id: "forged-1", seq: seq, a: forged, h: peer.h, snap: peer.snap, over: false,
      except: fake.links(of: "Member_A1").last)
    try await isOutOfStep(w, fake, kind: .refused, refused: "computer", hash: before)
  }

  /// The computer's own throw, from the host, is taken by a member that checks it: made
  /// again from the snapshot and compared exactly.
  @Test func theComputersOwnThrowIsTaken() async throws {
    let fake = FakePitch()
    fake.plays = false
    let host = try await player(fake, "Member_A1")
    let w = try await player(fake, "Member_W1")
    defer {
      host.close()
      w.close()
    }
    try await host.joinTeam("A")
    _ = try await host.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])
    #expect(try await host.start(seed: 1001, at: startAt))
    try await eventually { w.state == .match }
    var cpu = 0
    for _ in 0..<16 where cpu < 3 {
      let n = try JSONNode.parse(host.need)
      if n["kind"]?.string == "over" { break }
      let isCpu = n["cpu"]?.bool == true
      let action = try #require(try honestThrow(host))
      #expect(try await host.take(action, computer: isCpu))
      if isCpu { cpu += 1 }
      try await eventually { w.sequence == host.sequence && host.outstanding.isEmpty }
      #expect(try hash(w) == hash(host) && w.state == .match)
    }
    #expect(cpu >= 1)
  }

  /// A forged finished snapshot offered as the head (a resign after one baton, with a hash
  /// to match): a member that holds the match from its start makes it again from the log,
  /// the head is not the rebuilt one, and it is never taken: out of step on its own state.
  @Test func aForgedFinishedSnapshotOfferedAsTheHeadIsNotTaken() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake)
    defer {
      a.close()
      b.close()
    }
    let action = try #require(try honestThrow(a))
    #expect(try await a.take(action))
    try await eventually { b.sequence == 1 && a.outstanding.isEmpty }
    let before = try hash(b)
    // the pitch's head replaced by a finished match: Team A won, the same sequence
    let forged = try peerAction(fake, resignB)
    fake.match!.snap = forged.snap
    fake.match!.h = forged.h
    fake.match!.over = true
    fake.resumeMax = -1  // the whole match (`full: true`) on the next join, at the same sequence
    fake.links(of: "Member_B1").last!.drop()
    try await isOutOfStep(b, fake, kind: .unverified, hash: before)
    #expect(b.adoptions == 0 && b.sequence == 1)
    #expect(try JSONNode.parse(b.need)["kind"]?.string != "over")
  }

  /// A finished match handed as a match's start: `rebuild`'s start is what the match's own
  /// options make, never a match part way or finished.
  @Test func aForgedStartIsNotPlayed() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake)
    defer {
      a.close()
      b.close()
    }
    let over = try peerAction(fake, resignA)
    fake.startAs("Member_A1", meta: fake.match!.meta, h: over.h, snap: over.snap)
    try await eventually { b.state == .outOfStep }
    #expect(b.outOfStep?.kind == .start && !b.mayAct)
  }

  /// A member joining a running match part way holds no log from its start: a player of
  /// the match cannot check the head, so it does not play it (out of step until the next
  /// match); a watcher watches it.
  @Test func aPlayerJoiningPartWayDoesNotPlayAndAWatcherWatches() async throws {
    let fake = FakePitch()
    fake.withholdsLog = true  // no log with the whole match: the fallback
    let (a, b) = try await pair(fake)
    defer {
      a.close()
      b.close()
    }
    let action = try #require(try honestThrow(a))
    #expect(try await a.take(action))
    try await eventually { fake.match?.seq == 1 }
    // the same player on a fresh controller (the app opened again, its key kept): the
    // whole match
    b.close()
    let kept = ObserverPitchIdentities()
    kept.save(pitch: fake.code, observing: false, PitchIdentity(member: "Member_B1", key: fake.members["Member_B1"]?.key))
    let again = try await player(fake, "Member_B1", identities: kept)
    let o = try await player(fake, "Watcher_01", observing: true)
    defer {
      again.close()
      o.close()
    }
    try await eventually { again.state == .outOfStep && o.state == .match }
    #expect(again.outOfStep?.kind == .partWay && !again.mayAct)
    #expect(o.partWay && !o.mayAct)
    #expect(try hash(o) == fake.match?.h)
  }
}

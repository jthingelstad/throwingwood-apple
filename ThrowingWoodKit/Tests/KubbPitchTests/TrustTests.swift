import Foundation
import KubbEngine
import Testing

@testable import KubbPitch

/// A shared match you do not have to trust (engine 1.5.0; docs/ONLINE.md "A match you do
/// not have to trust"; kubb-engine docs/CLIENTS.md "1.5 on top"): every action another
/// member sends is applied through `applyFrom` with its sender, the host and the live check,
/// and a refusal is the match out of step, on the last good state, with nothing more sent;
/// a head the pitch offers is never taken as it comes; the blind throw to go goes by
/// commitment and reveal. The hostile cases are the engine's own (its
/// tests/lua/session/test_trust.lua), played here through the real controller against
/// FakePitch. On a pitch running an older engine (1.4) the sender is still checked first.
@Suite @MainActor struct TrustTests {
  let resignA = JSONText(#"{"type":"resign","side":"A"}"#)
  let resignB = JSONText(#"{"type":"resign","side":"B"}"#)

  /// Two people, A the host and B, on `minor` (nil: every engine this build carries, so
  /// the newest), raised by the engine so every action is a throw; started.
  func pair(_ fake: FakePitch, minor: String? = nil, togo: Bool = false, timing: PitchClient.Timing = fastTiming()) async throws -> (PitchController, PitchController) {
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

  // MARK: the blind throw to go

  /// The blind throw to go (engine 1.5.0, a pitch's match with the throw to go on): each
  /// side's baton is sealed (`togoSeal` with a fresh salt from the system's secure random
  /// source) and its commitment sent; no reveal goes until both have committed; then both
  /// reveal, every member applies both, and the match plays on in step.
  @Test func theBlindThrowToGoGoesByCommitmentAndReveal() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake, togo: true)
    defer {
      a.close()
      b.close()
    }
    #expect(try JSONNode.parse(a.need)["kind"]?.string == "togo")
    #expect(try JSONNode.parse(a.need)["blind"]?.kind == .object, "the host started it blind")
    var salts: [String] = []
    func seal(_ p: PitchController) async throws -> (commit: JSONText, reveal: JSONText) {
      let e = try reference(p.engine.call("snapshot"), minor: p.engine.minor, control: p.control.text)
      let out = try JSONNode.parse(try #require(try swing(e, whole: true)))
      #expect(out["held"]?.kind == .object && out["action"] == nil, "the release holds the baton")
      let salt = try TogoSalt.fresh()
      salts.append(salt)
      let sealed = try JSONNode.parse(e.call("togoSeal", json: JS.object([("salt", .string(salt))]).ascii))
      #expect(sealed["ok"]?.bool == true)
      return (try #require(sealed["action"]).raw, try #require(sealed["reveal"]).raw)
    }
    let first = try await seal(a)
    #expect(try await a.take(first.commit, reveal: first.reveal))
    try await eventually { b.sequence == 1 && a.outstanding.isEmpty }
    // the commitment hides the baton; nothing is revealed while B has not committed
    #expect(try JSONNode.parse(first.commit)["type"]?.string == "togoCommit")
    #expect(!first.commit.text.contains("launch"))
    #expect(fake.match?.acts.map { try? JSONNode.parse($0.a)["type"]?.string } == ["togoCommit"])
    let second = try await seal(b)
    #expect(try await b.take(second.commit, reveal: second.reveal))
    try await eventually {
      a.sequence == 4 && b.sequence == 4 && a.outstanding.isEmpty && b.outstanding.isEmpty
    }
    let types = fake.match!.acts.compactMap { try? JSONNode.parse($0.a)["type"]?.string }
    #expect(types.prefix(2) == ["togoCommit", "togoCommit"])
    #expect(Set(types.suffix(2)) == ["togoReveal"])
    #expect(try hash(a) == hash(b))
    #expect(try JSONNode.parse(a.need)["kind"]?.string != "togo" || JSONNode.parse(a.need)["round"]?.int == 2)
    #expect(a.outOfStep == nil && b.outOfStep == nil)
    #expect(salts.count == 2 && salts[0] != salts[1])
    #expect(salts.allSatisfy { $0.count == 32 && $0.allSatisfy { "0123456789abcdef".contains($0) } })
  }

  /// A reveal this member holds survives the match made again from the pitch's log (the
  /// log holds only the commitment): away while the other side committed, it comes back
  /// to the whole match and still reveals (Codex on PR #73).
  @Test func aHeldRevealSurvivesARebuildOfTheSameMatch() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake, togo: true)
    defer {
      a.close()
      b.close()
    }
    func seal(_ p: PitchController) throws -> (commit: JSONText, reveal: JSONText) {
      let e = try reference(p.engine.call("snapshot"), minor: p.engine.minor, control: p.control.text)
      _ = try swing(e, whole: true)
      let sealed = try JSONNode.parse(e.call("togoSeal", json: JS.object([("salt", .string(try TogoSalt.fresh()))]).ascii))
      return (try #require(sealed["action"]).raw, try #require(sealed["reveal"]).raw)
    }
    let mine = try seal(a)
    #expect(try await a.take(mine.commit, reveal: mine.reveal))
    try await eventually { b.sequence == 1 && a.outstanding.isEmpty }
    // A away (its socket deaf) while B commits, then back to the whole match and its log
    fake.links(of: "Member_A1").last!.deaf = true
    let theirs = try seal(b)
    #expect(try await b.take(theirs.commit, reveal: theirs.reveal))
    // B's commitment, and (every side committed) B's reveal
    try await eventually { fake.match?.seq == 3 && b.outstanding.isEmpty }
    fake.resumeMax = -1
    fake.links(of: "Member_A1").last!.drop()
    try await eventually {
      a.pitch.status == .open && a.sequence == 4 && b.sequence == 4 && a.outstanding.isEmpty && b.outstanding.isEmpty
    }
    #expect(a.state == .match && a.outOfStep == nil && a.adoptions == 1)
    #expect(try hash(a) == hash(b))
    let reveals = fake.match!.acts.filter { (try? JSONNode.parse($0.a))?["type"]?.string == "togoReveal" }
    #expect(Set(reveals.map(\.m)) == ["Member_A1", "Member_B1"])
  }

  /// The app closed between its commitment and its reveal: the reveal was kept on the
  /// device before the commitment went, and the member, opened again, still reveals.
  @Test func aRevealSurvivesTheAppClosingBetweenCommitmentAndReveal() async throws {
    let fake = FakePitch()
    let kept = ObserverPitchIdentities()
    let store = MemoryPitchReveals()
    let shelf = { try EngineShelf(appVersion: "0.0-test") }
    var a = try await player(fake, "Member_A1", engines: shelf(), identities: kept, reveals: store)
    let b = try await player(fake, "Member_B1", engines: shelf(), identities: ObserverPitchIdentities())
    defer { b.close() }
    #expect(try await a.prepareLobby(options: [:]))
    try await a.joinTeam("A")
    try await b.joinTeam("B")
    _ = try await a.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])
    try await eventually { b.pitch.version == a.pitch.version && a.pitch.version >= 4 }
    #expect(try await a.start(seed: 7, at: startAt))
    try await eventually { b.state == .match }
    func seal(_ p: PitchController) throws -> (commit: JSONText, reveal: JSONText) {
      let e = try reference(p.engine.call("snapshot"), minor: p.engine.minor, control: p.control.text)
      _ = try swing(e, whole: true)
      let sealed = try JSONNode.parse(e.call("togoSeal", json: JS.object([("salt", .string(try TogoSalt.fresh()))]).ascii))
      return (try #require(sealed["action"]).raw, try #require(sealed["reveal"]).raw)
    }
    let mine = try seal(a)
    #expect(try await a.take(mine.commit, reveal: mine.reveal))
    #expect(store.load(pitch: fake.code)?.reveals["A"] == mine.reveal, "kept before the commitment went")
    try await eventually { b.sequence == 1 && a.outstanding.isEmpty }
    a.close()  // the app closed
    let theirs = try seal(b)
    #expect(try await b.take(theirs.commit, reveal: theirs.reveal))
    try await eventually { fake.match?.seq == 3 && b.outstanding.isEmpty }
    a = try await player(fake, "Someone_New", engines: shelf(), identities: kept, reveals: store)
    defer { a.close() }
    try await eventually { a.sequence == 4 && b.sequence == 4 && a.outstanding.isEmpty }
    #expect(try hash(a) == hash(b) && a.state == .match)
    // its baton in (or, after a tie, its round gone): let go
    try await eventually { store.load(pitch: fake.code) == nil }
  }

  /// Committing second, this member's reveal goes at once, behind its commitment: the
  /// kept reveal stays on the device until the pitch has both, never let go on the state
  /// the unanswered actions make (Codex on PR #73).
  @Test func aKeptRevealStaysUntilThePitchHasIt() async throws {
    let fake = FakePitch()
    let store = MemoryPitchReveals()
    let shelf = { try EngineShelf(appVersion: "0.0-test") }
    let a = try await player(fake, "Member_A1", engines: shelf(), identities: ObserverPitchIdentities())
    let b = try await player(fake, "Member_B1", engines: shelf(), identities: ObserverPitchIdentities(), reveals: store)
    defer {
      a.close()
      b.close()
    }
    #expect(try await a.prepareLobby(options: [:]))
    try await a.joinTeam("A")
    try await b.joinTeam("B")
    _ = try await a.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])
    try await eventually { b.pitch.version == a.pitch.version && a.pitch.version >= 4 }
    #expect(try await a.start(seed: 7, at: startAt))
    try await eventually { b.state == .match }
    func seal(_ p: PitchController) throws -> (commit: JSONText, reveal: JSONText) {
      let e = try reference(p.engine.call("snapshot"), minor: p.engine.minor, control: p.control.text)
      _ = try swing(e, whole: true)
      let sealed = try JSONNode.parse(e.call("togoSeal", json: JS.object([("salt", .string(try TogoSalt.fresh()))]).ascii))
      return (try #require(sealed["action"]).raw, try #require(sealed["reveal"]).raw)
    }
    let first = try seal(a)
    #expect(try await a.take(first.commit, reveal: first.reveal))
    try await eventually { b.sequence == 1 && a.outstanding.isEmpty }
    // B's answers lost on the way: its commitment and its reveal stay unanswered
    fake.links(of: "Member_B1").last!.swallow = true
    let second = try seal(b)
    #expect(try await b.take(second.commit, reveal: second.reveal))
    #expect(b.outstanding.count == 2, "the commitment, and the reveal at once behind it")
    #expect(store.load(pitch: fake.code)?.reveals["B"] == second.reveal, "kept while unanswered")
  }

  /// A baton to go the pitch refused for its sender (`why: "sender"`) is not sent again
  /// on the resync, which would refuse it again about once a second: it waits until the
  /// members change, and then goes only if this member may throw it.
  @Test func aBatonRefusedForItsSenderWaitsForTheMembersToChange() async throws {
    let fake = FakePitch()
    let (a, b) = try await pair(fake, togo: true)
    defer {
      a.close()
      b.close()
    }
    let e = try reference(a.engine.call("snapshot"), minor: a.engine.minor, control: a.control.text)
    _ = try swing(e, whole: true)
    let sealed = try JSONNode.parse(e.call("togoSeal", json: JS.object([("salt", .string(try TogoSalt.fresh()))]).ascii))
    let commit = try #require(sealed["action"]).raw
    fake.refuseNext = "sender"
    #expect(try await a.take(commit, reveal: try #require(sealed["reveal"]).raw))
    func sentActs() -> Int { fake.links(of: "Member_A1").flatMap { $0.sent("act") }.count }
    try await eventually { a.outstanding.isEmpty && !a.awaitingState && a.state == .match }
    try await Task.sleep(for: .milliseconds(300))
    #expect(sentActs() == 1, "not sent again after a sender refusal")
    #expect(fake.match?.acts.isEmpty == true)
    // the members change (a watcher comes): A, a player of side A, throws its baton again
    let c = try await player(fake, "Member_C1")
    defer { c.close() }
    try await eventually { fake.match?.acts.count == 1 && a.outstanding.isEmpty }
    #expect(fake.match?.acts.first?.m == "Member_A1")
    #expect(sentActs() == 2)
  }

  @Test func aSaltIsSixteenFreshBytesAsLowercaseHex() throws {
    let made = try (0..<50).map { _ in try TogoSalt.fresh() }
    #expect(Set(made).count == 50)
    #expect(made.allSatisfy { $0.count == 32 && $0.allSatisfy { "0123456789abcdef".contains($0) } })
  }
}

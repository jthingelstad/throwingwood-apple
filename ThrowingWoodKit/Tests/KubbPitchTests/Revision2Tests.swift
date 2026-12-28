import Foundation
import KubbEngine
import Testing

@testable import KubbPitch

/// The pitch protocol's revision 2 (the web repository's backend/pitch-server/PROTOCOL.md,
/// section 12 "What the iPhone app must mirror in this revision"), against FakePitch: the
/// member key kept per pitch and shown on every join, a member id of its own on a pitch of
/// a 12 character code, `bad-key` once then final, the kick, the host's lobby during a
/// match, the refused stranger's action, and the match's log after a full join feeding
/// engine 1.5's `rebuild`.
@Suite @MainActor struct Revision2Tests {
  let longCode = "abcdefghjkmn"  // 12 characters: made since revision 2

  @Test func everyJoinSpeaksRevisionTwoAndShowsTheKeptKey() async throws {
    let fake = FakePitch()
    let kept = ObserverPitchIdentities()
    let a = try makeClient(fake.factory, store: MemoryID("Member_A1"), identities: kept)
    defer { a.close() }
    a.connect()
    try await a.ready()
    let first = try #require(fake.links(of: "Member_A1").first?.sent("join").first)
    #expect(first["rev"]?.int == 2 && first["key"] == nil, "the first join holds no key")
    let key = try #require(fake.members["Member_A1"]?.key)
    #expect(key.count == 32)
    #expect(kept.load(pitch: fake.code, observing: false) == PitchIdentity(member: "Member_A1", key: key))
    // a reconnect shows it
    fake.links(of: "Member_A1").last!.drop()
    try await eventually { fake.links(of: "Member_A1").count == 2 && a.status == .open }
    #expect(fake.links(of: "Member_A1").last?.sent("join").first?["key"]?.string == key)
    // and so does the app opened again: a new client, the same kept member
    a.close()
    let again = try makeClient(fake.factory, store: MemoryID("Someone_Else"), identities: kept)
    defer { again.close() }
    again.connect()
    try await again.ready()
    #expect(again.you == "Member_A1")
    #expect(fake.links(of: "Member_A1").last?.sent("join").first?["key"]?.string == key)
  }

  /// The key never leaves this pitch's join: not in a frame to anyone else, not in what
  /// the members list carries.
  @Test func theKeyGoesNowhereButTheJoin() async throws {
    let fake = FakePitch()
    let a = try makeClient(fake.factory, store: MemoryID("Member_A1"), identities: ObserverPitchIdentities())
    let b = try makeClient(fake.factory, store: MemoryID("Member_B1"), identities: ObserverPitchIdentities())
    defer {
      a.close()
      b.close()
    }
    a.connect()
    try await a.ready()
    b.connect()
    try await b.ready()
    let key = try #require(fake.members["Member_A1"]?.key)
    for link in fake.links(of: "Member_B1") { #expect(!link.got.contains { $0.raw.text.contains(key) }) }
    for sent in fake.links(of: "Member_A1").flatMap(\.sent) where sent["t"]?.string != "join" {
      #expect(!sent.raw.text.contains(key))
    }
  }

  /// A pitch of a 12 character code gets a member id of its own, never the device's; a
  /// shorter code (one this device may have joined before) keeps the device's.
  @Test func aLongCodeHasAMemberOfItsOwn() async throws {
    let device = MemoryID("Device_Member")
    let long = try makeClient({ _ in MockTransport() }, store: device, code: longCode, identities: ObserverPitchIdentities())
    let short = try makeClient({ _ in MockTransport() }, store: device, code: "abcdefghjk", identities: ObserverPitchIdentities())
    #expect(long.you != "Device_Member" && PitchClient.validMember(long.you))
    #expect(short.you == "Device_Member")
    let other = try makeClient({ _ in MockTransport() }, store: device, code: "mnpqrstuvwxy", identities: ObserverPitchIdentities())
    #expect(other.you != long.you)
  }

  /// `bad-key` once: the kept member given up for a new id, joined again on the same
  /// socket; a second is final.
  @Test func aRefusedKeyTakesANewIdOnceThenIsFinal() async throws {
    let fake = FakePitch()
    // the pitch knows Member_A1 by a key this device does not hold
    let owner = try makeClient(fake.factory, store: MemoryID("Member_A1"))
    owner.connect()
    try await owner.ready()
    owner.close()
    let kept = ObserverPitchIdentities()
    kept.save(pitch: fake.code, observing: false, PitchIdentity(member: "Member_A1", key: "WrongKeyWrongKeyWrongKeyWrongKey"))
    let p = try makeClient(fake.factory, store: MemoryID("Member_A1"), identities: kept)
    defer { p.close() }
    p.connect()
    try await p.ready()
    #expect(p.you != "Member_A1" && p.status == .open)
    let joins = fake.links.last!.sent("join")
    #expect(joins.count == 2 && joins[1]["member"]?.string == p.you && joins[1]["key"] == nil)
    #expect(kept.load(pitch: fake.code, observing: false)?.member == p.you)
    // every key refused: the second refusal ends the client
    let f2 = FakePitch()
    f2.refuseKeys = true
    let q = try makeClient(f2.factory, store: MemoryID("Member_Q1"), identities: ObserverPitchIdentities())
    defer { q.close() }
    q.connect()
    await #expect(throws: PitchError.self) { try await q.ready() }
    #expect(q.status == .closed && f2.links.count == 1 && f2.links[0].sent("join").count == 2)
    // final: no reconnect, even on a return to the foreground (review finding 10)
    #expect(q.finalError?.code == "bad-key")
    q.connect()
    try await Task.sleep(for: .milliseconds(100))
    #expect(q.status == .closed && f2.links.count == 1)
  }

  /// `update` on a join (PROTOCOL.md section 12 item 12): the pitch takes a newer revision
  /// than this build speaks. Final: the client ends, never reconnects, and says so
  /// (`needsUpdate`, "Update to play online"). A socket closed 4003 `update` is the same.
  @Test func updateIsFinal() async throws {
    #expect(PitchClient.final.contains("update"))
    let fake = FakePitch()
    fake.refusesUpdate = true
    let p = try makeClient(fake.factory, store: MemoryID("Member_U1"), identities: ObserverPitchIdentities())
    defer { p.close() }
    p.connect()
    await #expect(throws: PitchError.self) { try await p.ready() }
    #expect(p.status == .closed && p.needsUpdate)
    try await Task.sleep(for: .milliseconds(300))
    #expect(fake.links.count == 1 && fake.links[0].sent("join").count == 1, "never joined again")

    // a joined member whose socket the pitch closes 4003 `update`
    let f2 = FakePitch()
    let q = try makeClient(f2.factory, store: MemoryID("Member_U2"), identities: ObserverPitchIdentities())
    defer { q.close() }
    q.connect()
    try await q.ready()
    #expect(!q.needsUpdate)
    f2.links.last!.closeForUpdate()
    try await eventually { q.status == .closed }
    #expect(q.needsUpdate)
    try await Task.sleep(for: .milliseconds(300))
    #expect(f2.links.count == 1, "never reconnected")
  }

  /// Every `joined` carries `rev: 2` and a string `key`; one without a key is not from
  /// the pitch server (PROTOCOL.md section 12 item 2) and the join is not kept.
  @Test func aJoinedWithoutAKeyIsRefused() async throws {
    let socket = MockTransport()
    let p = try makeClient({ _ in socket }, store: MemoryID("Member_K1"), identities: ObserverPitchIdentities())
    defer { p.close() }
    p.connect()
    try await eventually { !socket.sent.isEmpty }
    socket.push(
      #"{"t":"joined","pitch":"abcdefghjk","you":"Member_K1","role":"player","host":"Member_K1","s":0,"ts":1,"members":[],"v":0,"by":null,"doc":null,"match":null,"rev":2,"key":null}"#)
    try await eventually { p.status == .closed }
    #expect(!p.isJoined)
  }

  /// The host takes a member off: it is told `replaced` with `why: "kicked"`, ends, and
  /// never reconnects; a rejoin under that member is refused the same way. The others
  /// get `left`.
  @Test func theHostTakesAMemberOffAndItStaysOff() async throws {
    let fake = FakePitch()
    let host = try await player(fake, "Member_A1", identities: ObserverPitchIdentities())
    let kept = ObserverPitchIdentities()
    let b = try await player(fake, "Member_B1", identities: kept)
    defer {
      host.close()
      b.close()
    }
    #expect(!b.kick("Member_A1"), "not the host's")
    #expect(!host.kick("Member_A1"), "never itself")
    #expect(host.kick("Member_B1"))
    try await eventually { b.pitch.status == .replaced && b.pitch.kicked }
    try await eventually { host.pitch.members.allSatisfy { $0["id"]?.string != "Member_B1" } }
    let sockets = fake.links.count
    try await Task.sleep(for: .milliseconds(50))
    #expect(fake.links.count == sockets, "no reconnect")
    let again = try makeClient(fake.factory, store: MemoryID("Member_B1"), identities: kept)
    defer { again.close() }
    again.connect()
    await #expect(throws: PitchError.self) { try await again.ready() }
    #expect(again.kicked && again.status == .replaced)
  }

  /// While a match runs only the host writes the lobby: another player's write is refused
  /// `not-host` and is a write that did not land, not tried again.
  @Test func aLobbyWriteMidMatchIsTheHosts() async throws {
    let fake = FakePitch()
    let a = try await player(fake, "Member_A1")
    let b = try await player(fake, "Member_B1")
    defer {
      a.close()
      b.close()
    }
    try await a.joinTeam("A")
    try await b.joinTeam("B")
    try await eventually { b.pitch.version == 2 }
    #expect(try await a.start(seed: 7, at: startAt))
    try await eventually { b.state == .match }
    let before = fake.v
    let sets = fake.links(of: "Member_B1").flatMap { $0.sent("set") }.count
    await #expect {
      // a lobby write of B's own, mid-match (the team names, as a host would write them)
      _ = try await b.pitch.update { doc in
        PitchController.replacing(try JSONNode.parse(doc.text), [("teamNames", .object([("B", .string("Bold Birch"))]))]).json
      }
    } throws: { error in
      (error as? PitchError)?.code == "not-host" && (error as? PitchError)?.re == "set"
    }
    #expect(fake.v == before && fake.links(of: "Member_B1").flatMap { $0.sent("set") }.count == sets + 1)
  }

  /// An action from a member who does not play the match and is not host: refused
  /// `why: "sender"`, taken as any refusal (the outbox drops it).
  @Test func aStrangersActionIsRefusedAsAnyRefusal() async throws {
    let fake = FakePitch()
    let a = try await player(fake, "Member_A1")
    defer { a.close() }
    try await a.joinTeam("A")
    #expect(try await a.start(seed: 7, at: startAt))
    let stranger = try makeClient(fake.factory, store: MemoryID("Member_X1"))
    defer { stranger.close() }
    stranger.connect()
    try await stranger.ready()
    stranger.act(id: "x-1", n: 1, seq: 1, a: JSONText(#"{"type":"resign","side":"A"}"#), h: "0", snap: "{}", over: true)
    try await eventually { fake.links(of: "Member_X1").last!.got("refused").first != nil }
    #expect(fake.links(of: "Member_X1").last!.got("refused").first?["why"]?.string == "sender")
    try await eventually { stranger.outbox.isEmpty }
    #expect(fake.match?.acts.isEmpty == true)
  }

  // MARK: the log

  /// A player opening the app again mid-match (its kept member and key): the whole match
  /// comes with its log, the engine makes it again from the start and every action, and
  /// the player plays on in step.
  @Test func aPlayerOpeningTheAppAgainMidMatchPlaysOnFromThePitchsLog() async throws {
    let fake = FakePitch()
    let keptB = ObserverPitchIdentities()
    let a = try await player(fake, "Member_A1", identities: ObserverPitchIdentities())
    var b = try await player(fake, "Member_B1", identities: keptB)
    defer { a.close() }
    try await a.joinTeam("A")
    try await b.joinTeam("B")
    _ = try await a.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])
    try await eventually { b.pitch.version == a.pitch.version && a.pitch.version >= 3 }
    #expect(try await a.start(seed: 7, at: startAt))
    try await eventually { b.state == .match }
    var made = 0
    for _ in 0..<20 where made < 3 {
      let actor = a.mayAct ? a : b.mayAct ? b : nil
      guard let actor, let action = try honestThrow(actor) else { break }
      #expect(try await actor.take(action))
      made += 1
      try await eventually { a.sequence == made && b.sequence == made && a.outstanding.isEmpty && b.outstanding.isEmpty }
    }
    #expect(made == 3)
    b.close()
    b = try await player(fake, "Someone_New", identities: keptB)
    defer { b.close() }
    try await eventually { b.state == .match && b.sequence == made }
    #expect(b.pitch.you == "Member_B1" && b.pitch.lastLog == nil, "the pitch's match is the match: no log of it")
    #expect(!b.partWay && b.outOfStep == nil && b.adoptions == 1)
    #expect(try hash(b) == hash(a))
    // and plays on
    for _ in 0..<20 where made < 6 {
      let actor = a.mayAct ? a : b.mayAct ? b : nil
      guard let actor, let action = try honestThrow(actor) else { break }
      #expect(try await actor.take(action))
      made += 1
      try await eventually { a.sequence == made && b.sequence == made && a.outstanding.isEmpty && b.outstanding.isEmpty }
      #expect(try hash(a) == hash(b))
    }
    #expect(made == 6 && b.state == .match)
  }

  /// A watcher arriving mid-match has the pitch's match as it is, bots' throws and all.
  @Test func aWatcherArrivingMidMatchHasThePitchsMatch() async throws {
    let fake = FakePitch()
    let a = try await player(fake, "Member_A1")
    defer { a.close() }
    try await a.joinTeam("A")
    _ = try await a.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])
    #expect(try await a.start(seed: 1001, at: startAt))
    for _ in 0..<2 {
      try await eventually { a.mayAct }
      let action = try #require(try honestThrow(a))
      #expect(try await a.take(action))
      try await eventually { a.outstanding.isEmpty }
    }
    #expect(fake.match!.acts.contains { $0.srv } && fake.links.allSatisfy { $0.sent("act").count == 2 }, "the pitch threw for the bot")
    let o = try await player(fake, "Watcher_01", observing: true)
    defer { o.close() }
    try await eventually { o.state == .match && o.sequence == a.sequence && a.mayAct }
    #expect(try !o.partWay && o.outOfStep == nil && hash(o) == hash(a))
  }

  /// A log the pitch cannot send now (`match.log: null`): nothing is taken, the client asks
  /// again shortly, and the log that comes then is used.
  @Test func aLogNotSentNowIsAskedForAgain() async throws {
    let fake = FakePitch()
    fake.plays = false  // the apps play it between them, and hold it against its log
    let a = try await player(fake, "Member_A1")
    defer { a.close() }
    try await a.joinTeam("A")
    #expect(try await a.start(seed: 1001, at: startAt))
    let action = try #require(try honestThrow(a))
    #expect(try await a.take(action))
    try await eventually { a.outstanding.isEmpty }
    fake.logBusy = 1
    let o = try await player(fake, "Watcher_01", observing: true)
    defer { o.close() }
    try await eventually { o.state == .match && o.sequence == 1 }
    #expect(fake.links(of: "Watcher_01").last!.sent("resync").count == 1)
    #expect(try !o.partWay && hash(o) == hash(a))
  }

  /// A log that does not make the head: the head is not taken.
  @Test func aHeadTheLogDoesNotMakeIsNotTaken() async throws {
    let fake = FakePitch()
    fake.plays = false  // the apps play it between them, and hold it against its log
    let a = try await player(fake, "Member_A1")
    defer { a.close() }
    try await a.joinTeam("A")
    #expect(try await a.start(seed: 1001, at: startAt))
    let action = try #require(try honestThrow(a))
    #expect(try await a.take(action))
    try await eventually { a.outstanding.isEmpty }
    // the head replaced by a finished match (Team A resigned), its log as it was
    let forged = try peerAction(fake, JSONText(#"{"type":"resign","side":"A"}"#))
    fake.match!.snap = forged.snap
    fake.match!.h = forged.h
    let o = try await player(fake, "Watcher_01", observing: true)
    defer { o.close() }
    try await eventually { o.state == .outOfStep }
    #expect(o.outOfStep?.kind == .unverified, "\(String(describing: o.outOfStep))")
    #expect(o.adoptions == 0)
  }
}

import Foundation
import KubbEngine
import Testing

@testable import KubbPitch

/// Account names on a pitch (3.0, the web's #396 and #401; Jamie, 2026-12-10: "All account
/// holders use their username"): a signed-in member is shown and plays by their card's
/// name, even when their `me.name` is the classic stand-in sent before the pitch was known
/// to take typed names; a guest keeps a generated name; a seat never takes a member's.
@Suite(.serialized) @MainActor struct CardNamesTests {
  static let typed = "Marta Lindqvist"

  private func guest(_ p: PitchController, _ fake: FakePitch, _ id: String, name: String, card: String?, side: String)
    async throws -> PitchClient
  {
    let g = try makeClient(fake.factory, store: MemoryID(id))
    g.speaksCards = true
    if let card { g.card = { card } }
    g.setMe([("name", .string(name)), ("engine", .string(Engine.newest))])
    g.connect()
    try await g.ready()
    try await eventually { p.pitch.members.contains { $0["id"]?.string == id } }
    _ = try await p.pitch.update { doc in
      try p.pitchCall("joinTeam", [("doc", .raw(doc)), ("id", .string(id)), ("side", .string(side))]).raw
    }
    return g
  }

  @Test func aSignedInMemberIsShownAndPlaysByTheirCardsName() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member")
    defer { p.close() }
    p.pitch.speaksCards = true
    try p.setMe(name: "Mighty Maple")
    try await p.joinTeam("A")
    let stand = p.names.classic(.player, Self.typed)
    #expect(stand != Self.typed && p.names.passes(.player, stand))
    let g = try await guest(p, fake, "Member_B1", name: stand, card: "tw1.\(Self.typed).snow.SE", side: "B")
    defer { g.close() }
    try await eventually { p.cardNameOf(p.pitch.members.first { $0["id"]?.string == "Member_B1" }) != nil }
    #expect(p.nameOf("Member_B1") == Self.typed)
    #expect(try await p.start(seed: 7, at: startAt))
    let meta = try JSONNode.parse(try #require(fake.match).meta)
    #expect(meta["players"]?["B"]?.items.first?["name"]?.string == Self.typed)
    #expect(meta["players"]?["A"]?.items.first?["name"]?.string == "Mighty Maple")
  }

  @Test func aNameTheCheckRefusesPlaysAsPlayerN() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member")
    defer { p.close() }
    p.pitch.speaksCards = true
    try p.setMe(name: "Mighty Maple")
    try await p.joinTeam("A")
    // a name out of every shape and no card: the fake keeps it, the engine's check and
    // START do not
    let g = try await guest(p, fake, "Member_B1", name: "<b>x</b>", card: nil, side: "B")
    defer { g.close() }
    #expect(try await p.start(seed: 7, at: startAt))
    let meta = try JSONNode.parse(try #require(fake.match).meta)
    let b = try #require(meta["players"]?["B"]?.items.first?["name"]?.string)
    #expect(b == Names.playerDefault(1))
  }

  @Test func aTypedNameOnAnEngineBeforeThreeIsItsStandIn() throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory, store: MemoryID("Native_Member"))
    let p = try PitchController(pitch: pitch, engines: EngineShelf(appVersion: "0.0-test"))
    let lu = try JSONNode.parse(
      JS.object([
        ("players", .object([
          ("A", .array([.object([("id", .string("Member_A1")), ("name", .string(Self.typed))])])),
          ("B", .array([.object([("id", .string("cpu1")), ("name", .string("Computer")), ("cpu", .bool(true))])])),
        ]))
      ]).ascii)
    let old = try JSONNode.parse(p.lineupFor(lu, "2.1").ascii)
    #expect(old["players"]?["A"]?.items.first?["name"]?.string == p.names.classic(.player, Self.typed))
    let now = try JSONNode.parse(p.lineupFor(lu, "3.0").ascii)
    #expect(now["players"]?["A"]?.items.first?["name"]?.string == Self.typed)
  }

  /// The share card (#402): a signed-in player's typed name may go on a shared match as their
  /// own; anyone else's typed name may not.
  @Test func theShareTakesOnlyTheSharersOwnTypedName() throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory, store: MemoryID("Native_Member"))
    let p = try PitchController(pitch: pitch, engines: EngineShelf(appVersion: "0.0-test"))
    #expect(ShareName.problem(Self.typed, names: p.names, profile: Self.typed) == nil)
    #expect(ShareName.problem(Self.typed, names: p.names) == .pick)
    #expect(ShareName.problem(Self.typed, names: p.names, profile: "Someone Else") == .pick)
    #expect(ShareName.profile(Self.typed, names: p.names)?.name == Self.typed)
    #expect(ShareName.profile("Mighty Maple", names: p.names)?.typed == false)
    #expect(ShareName.profile(nil, names: p.names) == nil)
    #expect(ShareWords.sides.contains("the bot") && !ShareWords.sides.contains("Computer"))
  }
}

/// The badge moment's person (the web's momentSelf, #407): guest or not comes from the
/// account state, never from a badges call that failed.
@Suite @MainActor struct MomentSelfTests {
  final class Asked: @unchecked Sendable { var n = 0 }
  @Test func signedOutIsAGuestWithoutAsking() async {
    let asked = Asked()
    let calls = BadgeCalls(send: { _, _, _ in
      asked.n += 1
      throw PitchError("closed")
    })
    let who = await calls.momentSelf(signedIn: false)
    #expect(who?.guest == true && asked.n == 0)
  }

  @Test func aFailingCallIsNoMomentNotAGuest() async {
    let asked = Asked()
    let calls = BadgeCalls(send: { _, _, _ in
      asked.n += 1
      throw PitchError("timeout")
    })
    #expect(await calls.momentSelf(signedIn: true) == nil)
    #expect(asked.n == 2)
    let off = BadgeCalls(send: { _, _, _ in throw PitchError("badges-off") })
    #expect(await off.momentSelf(signedIn: true) == nil)
    let ended = BadgeCalls(send: { _, _, _ in throw PitchError("signed-out") })
    #expect(await ended.momentSelf(signedIn: true)?.guest == true)
  }
}

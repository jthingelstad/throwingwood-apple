import Foundation
import Testing

@_spi(Testing) import KubbEngine
@testable import KubbPitch

// ci-reads: PitchController
/// The two-engine rule (Jamie, 2026-12-08: "the Apple apps carry their own release's
/// engine and the previous release's"; docs/ENGINES.md), on a pitch: this build announces
/// both, a pitch whose players carry only the older plays on it (`pitch.engineFor`), and
/// one of current clients on the newest. The older engine is made at test time, the
/// newest's Lua under the version one minor below, as the web's tests do.
@Suite(.serialized) @MainActor struct TwoEnginesTests {
  static let folder = FileManager.default.temporaryDirectory.appending(path: "two-engines-\(UUID().uuidString)")
  // 2.0.9: an older engine before the themed words (2.1), as the 1.13 a 2.0 app plays
  static let catalog = try! EngineCatalog.withOlderCopy(in: folder, version: "2.0.9")
  static var old: String { catalog.carried[1] }

  func shelf() throws -> EngineShelf { try EngineShelf(appVersion: "0.0-test", catalog: Self.catalog) }

  func seat(_ p: PitchController, _ fake: FakePitch, _ id: String, me: [(String, JS)], side: String) async throws
    -> PitchClient
  {
    let guest = try makeClient(fake.factory, store: MemoryID(id))
    guest.setMe(me)
    guest.connect()
    try await guest.ready()
    try await eventually { p.pitch.members.contains { $0["id"]?.string == id } }
    _ = try await p.pitch.update { doc in
      try p.pitchCall("joinTeam", [("doc", .raw(doc)), ("id", .string(id)), ("side", .string(side))]).raw
    }
    return guest
  }

  @Test func theJoinAnnouncesBothEngines() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member", engines: shelf())
    defer { p.close() }
    let me = try #require(fake.links[0].sent.first { $0["t"]?.string == "join" }?["me"])
    #expect(me["engines"]?.items.compactMap(\.string) == [Engine.newest, Self.old])
    // engine 3.0.3: the whole version and the botNames mark (kubb-engine docs/CLIENTS.md)
    #expect(Engine.majorMinor(me["engine"]?.string) == Engine.newest && me["engine"]?.string?.hasSuffix("+engines") == true)
    #expect(me["features"]?.items.compactMap(\.string) == ["botNames"])
    // only the newest is started until a match asks for the older
    #expect(p.engines.loaded == [Engine.newest])
  }

  /// A player whose build carries only the older engine (the App Store's, a release
  /// behind): the room's engine is the older, START plays on it, and the newest stays
  /// for the lobby's own calls.
  @Test func aPitchWithAPlayerOnThePreviousReleasePlaysItsEngine() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member", engines: shelf())
    defer { p.close() }
    try await p.joinTeam("A")
    let guest = try await seat(
      p, fake, "Guest_Old",
      me: [("name", .string("Lucky Larch")), ("engine", .string(Self.old + "+engines")), ("engines", .array([.string(Self.old)]))],
      side: "B")
    defer { guest.close() }
    #expect(try p.roomEngine()["engine"]?.string == Self.old)
    #expect(try await p.start(seed: 7, at: startAt))
    #expect(p.state == .match && p.engine.minor == Self.old)
    #expect(try JSONNode.parse(try #require(fake.match?.meta))["engine"]?.string == Self.old)
    #expect(p.engines.loaded == [Engine.newest, Self.old])
  }

  /// Players who carry the newest play on it, though this build also carries the older.
  @Test func aPitchOfCurrentPlayersPlaysTheNewest() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member", engines: shelf())
    defer { p.close() }
    try await p.joinTeam("A")
    let guest = try await seat(
      p, fake, "Guest_New",
      me: [("name", .string("Bold Birch")), ("engine", .string(Engine.newest + "+engines")),
           ("engines", .array([.string(Engine.newest), .string(Self.old)]))],
      side: "B")
    defer { guest.close() }
    #expect(try p.roomEngine()["engine"]?.string == Engine.newest)
    #expect(try await p.start(seed: 7, at: startAt))
    #expect(p.engine.minor == Engine.newest && p.engines.loaded == [Engine.newest])
  }

  /// A match a peer started on the older engine is played on it, not refused.
  @Test func aMatchStartedOnTheOlderEngineIsPlayedOnIt() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member", engines: shelf())
    defer { p.close() }
    try await p.joinTeam("A")
    #expect(try await p.start(seed: 5, at: startAt))
    // the same match as the older engine would start it
    let older = try Engine(minor: Self.old, appVersion: "0.0-test", catalog: Self.catalog)
    let meta = try JSONNode.parse(fake.match!.meta)
    let setup = try #require(meta["setup"])
    _ = try older.call(
      "new", json: JS.object(setup.members.map { ($0.key, JS.raw($0.value.raw)) } + [("mode", .string("match"))]).ascii)
    fake.startAs(
      "Member_X1",
      meta: PitchController.with(meta, [("engine", .string(Self.old)), ("version", .string(older.engineVersion))]).json,
      h: try older.hash(), snap: try older.call("snapshot"))
    try await eventually { p.matchNumber == 2 }
    #expect(p.state != .versionMismatch && p.engine.minor == Self.old)
  }

  /// An engine older than both is still refused: the build carries two, no more.
  @Test func aPlayerOnAnEngineBeforeBothIsAskedToUpdate() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member", engines: shelf())
    defer { p.close() }
    try await p.joinTeam("A")
    let guest = try await seat(p, fake, "Guest_09", me: [("name", .string("Old")), ("engine", .string("0.9.0"))], side: "B")
    defer { guest.close() }
    #expect(try p.roomEngine()["engine"]?.isNull == true)
    #expect(try await p.start(seed: 3, at: startAt) == false)
    #expect(p.state == .versionMismatch)
  }

  // MARK: - Themed names and the older engine (the web's src/net/pitch-names.js)

  /// A name with a themed word (engine 2.1's Gusty, Ironwood) and its classic words.
  static let themed = "Gusty Ironwood"

  func sentNames(_ fake: FakePitch, _ id: String) -> [String] {
    fake.links(of: id).flatMap { $0.sent }.compactMap { $0["me"]?["name"]?.string }
  }

  /// The device's themed name goes on a pitch in classic words while a member carries
  /// only an engine without the themes (the App Store's 2.0 refuses a match with one).
  @Test func aThemedNameGoesInClassicWordsWhileAMemberLacksTheThemes() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member", engines: shelf())
    defer { p.close() }
    #expect(p.names.valid(.player, Self.themed).ok)
    let classic = p.names.classic(.player, Self.themed)
    #expect(classic != Self.themed && p.names.valid(.player, classic).ok)
    try await p.joinTeam("A")
    let old = try await seat(
      p, fake, "Guest_Old",
      me: [("name", .string("Lucky Larch")), ("engine", .string(Self.old + "+engines")), ("engines", .array([.string(Self.old)]))],
      side: "B")
    defer { old.close() }
    try p.setMe(name: Self.themed)
    #expect(!p.themesSafe())
    try await eventually { sentNames(fake, "Native_Member").last == classic }
    #expect(!sentNames(fake, "Native_Member").contains(Self.themed))
  }

  /// (3.0) A typed card name goes on the pitch as it is while every member takes typed
  /// names, and as the engine's generated stand-in once a member carries only an older
  /// engine (PROTOCOL.md 6b; the web's typedSafe and pitchSafeName).
  @Test func aTypedCardNameGoesOnlyWhereEveryMemberTakesIt() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member", engines: shelf())
    defer { p.close() }
    let typed = "Sunny Sam"
    #expect(!p.names.passes(.player, typed))
    try p.setMe(name: "Mighty Maple")
    try await p.joinTeam("A")
    p.cardName = typed
    #expect(p.typedSafe())
    try await eventually { sentNames(fake, "Native_Member").last == typed }
    let stand = p.names.classic(.player, typed)
    #expect(stand != typed && p.names.passes(.player, stand))
    let old = try await seat(
      p, fake, "Guest_Old",
      me: [("name", .string("Lucky Larch")), ("engine", .string(Self.old + "+engines")), ("engines", .array([.string(Self.old)]))],
      side: "B")
    defer { old.close() }
    try p.announce()
    #expect(!p.typedSafe())
    try await eventually { sentNames(fake, "Native_Member").last == stand }
  }

  /// A match on the older engine takes every player's and team's name in classic words,
  /// whatever a member last sent (the web's classicLineup).
  @Test func aMatchOnTheOlderEngineTakesClassicNames() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member", engines: shelf())
    defer { p.close() }
    try p.setMe(name: "Mighty Maple")
    try await p.joinTeam("A")
    // a 2.1 member that sent its themed name, and one on the older engine
    let newer = try await seat(
      p, fake, "Guest_New",
      me: [("name", .string(Self.themed)), ("engine", .string(Engine.newest + "+engines")),
           ("engines", .array([.string(Engine.newest), .string(Self.old)]))],
      side: "A")
    let old = try await seat(
      p, fake, "Guest_Old",
      me: [("name", .string("Lucky Larch")), ("engine", .string(Self.old + "+engines")), ("engines", .array([.string(Self.old)]))],
      side: "B")
    defer { [newer, old].forEach { $0.close() } }
    #expect(try await p.start(seed: 7, at: startAt))
    #expect(p.engine.minor == Self.old)
    let meta = try JSONNode.parse(try #require(fake.match).meta)
    let a = meta["players"]?["A"]?.items.compactMap { $0["name"]?.string }
    #expect(a == ["Mighty Maple", p.names.classic(.player, Self.themed)])
    let teamA = try #require(meta["setup"]?["teams"]?["A"]?["name"]?.string)
    #expect(teamA == p.names.classic(.team, teamA))
  }

  /// On a pitch of current players the device's themed name is sent as it is, and the
  /// match keeps a member's themed name.
  @Test func aPitchOfCurrentPlayersKeepsThemedNames() async throws {
    let fake = FakePitch()
    let p = try await player(fake, "Native_Member", engines: shelf())
    defer { p.close() }
    try await p.joinTeam("A")
    try p.setMe(name: Self.themed)
    let guest = try await seat(
      p, fake, "Guest_New",
      me: [("name", .string(Self.themed)), ("engine", .string(Engine.newest + "+engines")),
           ("engines", .array([.string(Engine.newest), .string(Self.old)]))],
      side: "B")
    defer { guest.close() }
    #expect(try await p.start(seed: 7, at: startAt))
    #expect(p.engine.minor == Engine.newest)
    let meta = try JSONNode.parse(try #require(fake.match).meta)
    #expect(meta["players"]?["B"]?.items.first?["name"]?.string == Self.themed)
    #expect(meta["players"]?["A"]?.items.first?["name"]?.string == Self.themed)
    #expect(sentNames(fake, "Native_Member").last == Self.themed)
  }
}

extension TwoEnginesTests {
  @Test func replayTheWebTransitionOnBothBundledEngines() throws {
    let url = try #require(Bundle.module.url(forResource: "pitch-transition", withExtension: "json", subdirectory: "Fixtures"))
    let fixture = try JSONNode.parse(String(contentsOf: url, encoding: .utf8))
    let engines = try EngineShelf(appVersion: "0.0-test")
    let setup = try #require(fixture["start"]?.raw.text)
    let games = try #require(fixture["games"]?.items)
    #expect(games.compactMap { $0["minor"]?.string } == ["3.2", "3.3"])
    for game in games {
      let minor = try #require(game["minor"]?.string)
      let engine = try engines.engine(minor)
      _ = try engine.call("new", json: setup)
      #expect(try engine.hash() == game["initial"]?.string)
      let actions = try #require(game["actions"]?.items)
      #expect(actions.count == 2)
      for step in actions {
        let action = try #require(step["action"]?.raw.text)
        let out = try JSONNode.parse(engine.call("apply", json: action))
        #expect(try engine.hash() == step["hash"]?.string)
        #expect(out["need"]?["turn"]?.int == step["turn"]?.int)
        #expect(out["need"]?["side"]?.string == step["side"]?.string)
      }
    }
  }

  @Test func mixedRoomResumesOneLostAcknowledgementWithALateWatcher() async throws {
    let fake = FakePitch()
    let host = try await player(fake, "Native_Member")
    defer { host.close() }
    try await host.joinTeam("A")
    let older = try await seat(
      host, fake, "Guest_Old",
      me: [("name", .string("Lucky Larch")), ("engine", .string("3.2+engines")), ("engines", .array([.string("3.2")]))],
      side: "B")
    defer { older.close() }
    #expect(try await host.start(seed: 1001, at: startAt))
    #expect(host.engine.minor == "3.2")
    let link = try #require(fake.links(of: "Native_Member").last)
    link.deaf = true
    let first = try #require(try honestThrow(host))
    #expect(try await host.take(first))
    try await eventually { fake.match?.seq == 1 }
    link.drop()
    let watcher = try await player(fake, "Member_W1", observing: true)
    defer { watcher.close() }
    try await eventually { host.pitch.status == .open && host.outstanding.isEmpty && watcher.sequence == 1 }
    #expect(fake.match?.acts.count == 1)
    #expect(watcher.engine.minor == "3.2")
    #expect(try host.engine.hash() == watcher.engine.hash())
  }
}

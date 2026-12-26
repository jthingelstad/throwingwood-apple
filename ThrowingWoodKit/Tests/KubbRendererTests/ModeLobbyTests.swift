import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

@MainActor private final class RoomID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

/// The device's member on the pitch, as the Keychain keeps it.
@MainActor private final class Kept: PitchIdentityStore {
  private var identity: PitchIdentity?
  func load(pitch: String, observing: Bool) -> PitchIdentity? { identity }
  func save(pitch: String, observing: Bool, _ identity: PitchIdentity) { self.identity = identity }
  func forget(pitch: String, observing: Bool) { identity = nil }
}

@MainActor private func soon(_ test: () -> Bool, line: Int = #line) async throws {
  for _ in 0..<5000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout at line \(line)")
}

/// A mode's shared pitch between games says and offers what the web's does
/// (src/modes/lobby.js, src/modes/pitch.js).
@Suite(.tags(.everyChange)) @MainActor struct ModeLobbyTests {
  private let host = "Host_Member_0001", guest = "Guest_Member_002"

  private func pitch(_ variant: String) -> FakePitch {
    let fake = FakePitch()
    fake.doc = JSONText(#"{"variant":"\#(variant)","settings":{"scene":"\#(PitchClient.modeScenes[variant]!)"}}"#)
    fake.v = 1
    return fake
  }

  private func room(_ fake: FakePitch, _ id: String, _ name: String, _ variant: String, innings: Int = 6,
                    watch: Bool = false, asGuest: Bool = false, kept: Kept? = nil) async throws -> BaseballPitch {
    let source = try EngineCatalog.development()
    let keeper = CardKeeper(ask: { _, _ in ("tw1.\(name).snow.SE", Date().addingTimeInterval(3600)) })
    _ = await keeper.ensure()
    var timing = PitchClient.Timing()
    timing.firstRetry = .milliseconds(5)
    timing.retry = .milliseconds(5)
    timing.retryMax = .milliseconds(20)
    timing.answer = .seconds(300)
    let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    let online = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)).observing(watch), create: !watch,
      name: name, appVersion: "0.0-test", store: RoomID(id), observerStore: RoomID(id), timing: timing, defaults: defaults,
      identities: kept, factory: fake.factory, catalog: EngineCatalog(newest: source.newestDirectory), variant: variant,
      cards: asGuest ? .guest : PitchCards(current: { keeper.current() }, renew: { await keeper.renew() },
                                           elsewhere: { keeper.elsewhere }, none: { keeper.none }))
    let room = try BaseballPitch(online: online, accountID: asGuest ? nil : id, lag: 0, defaults: defaults)
    room.joinWait = .seconds(300)
    try await room.enter(innings: innings)
    return room
  }

  private func options(_ fake: FakePitch) -> JSONNode? { (try? JSONNode.parse(fake.doc))?["variantOptions"] }

  @Test func theHostWaitsAndPicksTheInnings() async throws {
    let fake = pitch("baseball")
    let a = try await room(fake, host, "Brave", "baseball", innings: 8)
    defer { a.close() }
    try await soon { ModeLobbyState(a)?.mine == true }
    var state = try #require(ModeLobbyState(a))
    #expect(state.title == "Send the link to a friend")
    #expect(state.line == "The game starts when they open it. Leave any time: it waits in Games.")
    #expect(state.places == [.init(name: "Brave", you: true, face: .card(king: "snow")), nil])
    #expect(state.shares && state.picks && state.offersOther && !state.starts)
    #expect(state.innings == 8, "the ones picked last")
    try await a.chooseInnings(9)
    state = try #require(ModeLobbyState(a))
    #expect(state.innings == 9 && options(fake)?["innings"]?.int == 9)
    // six is said by saying nothing, so a friend's page needs to know no option
    try await a.chooseInnings(6)
    #expect(ModeLobbyState(a)?.innings == 6 && options(fake)?["innings"] == nil)
  }

  @Test func leftAndComeBackToItStillWaits() async throws {
    let fake = pitch("baseball"), kept = Kept()
    let a = try await room(fake, host, "Brave", "baseball", innings: 7, kept: kept)
    try await soon { ModeLobbyState(a)?.mine == true }
    a.close()
    let again = try await room(fake, host, "Brave", "baseball", kept: kept)
    defer { again.close() }
    try await soon { ModeLobbyState(again)?.mine == true }
    let state = try #require(ModeLobbyState(again))
    #expect(state.title == "Send the link to a friend" && state.shares && state.innings == 7)
  }

  /// With no account the same: a place by their own name, the game, and their seat again.
  @Test(arguments: ["baseball", "power", "speed"]) func aGuestPlaysAndIsWatchedLikeAnybody(_ mode: String) async throws {
    let fake = pitch(mode), kept = Kept()
    let a = try await room(fake, host, "Brave Birch", mode, asGuest: true, kept: kept)
    try await soon { ModeLobbyState(a)?.mine == true }
    let state = try #require(ModeLobbyState(a))
    #expect(state.places == [.init(name: "Brave Birch", you: true, face: .guest), nil])
    #expect(state.shares && state.offersOther && a.guest && a.accountID == nil)
    let b = try await room(fake, guest, "Lucky Larch", mode, asGuest: true)
    let c = try await room(fake, "Watch_Member_003", "Quiet", mode, watch: true, asGuest: true)
    defer { b.close(); c.close() }
    try await soon { [a, b, c].allSatisfy { $0.online.stage == .match } }
    #expect(a.side == "A" && b.side == "B" && c.side == nil)
    #expect(c.online.sideName("A") == "Brave Birch" && c.online.sideName("B") == "Lucky Larch")
    #expect(fake.links.allSatisfy { $0.sent("join").allSatisfy { $0["card"] == nil && $0["variant"]?.string == mode } })
    #expect(!a.online.emotes.may, "emotes are an account's")
    a.close()
    let again = try await room(fake, host, "Brave Birch", mode, asGuest: true, kept: kept)
    defer { again.close() }
    try await soon { again.online.stage == .match && again.side == "A" }
  }

  /// The friend's page says the same, and START is only the host's, once a game could not
  /// begin by itself.
  @Test func hereWeGo() async throws {
    let fake = pitch("baseball")
    fake.refuseStart = "busy"
    let a = try await room(fake, host, "Brave", "baseball", innings: 7)
    let b = try await room(fake, guest, "Lucky", "baseball")
    defer { a.close(); b.close() }
    try await soon { a.refused && ModeLobbyState(b)?.full == true }
    let mine = try #require(ModeLobbyState(a)), theirs = try #require(ModeLobbyState(b))
    for state in [mine, theirs] {
      #expect(state.title == "Here we go" && state.line == "The game is about to start.")
      #expect(!state.shares && !state.picks && !state.offersOther && state.innings == 7)
      #expect(state.places.compactMap { $0?.name } == ["Brave", "Lucky"])
    }
    #expect(theirs.places[1]?.you == true && theirs.places[0]?.you == false)
    #expect(mine.starts && mine.note != nil && !theirs.starts && theirs.note == nil)
    fake.refuseStart = nil
    try await a.start()
    try await soon { a.online.stage == .match && b.online.stage == .match }
    #expect(ModeLobbyState(a) == nil && ModeLobbyState(b) == nil)
  }

  @Test func aPausedModeSaysThatAlone() async throws {
    let fake = pitch("power")
    fake.refuseStart = "variant"
    let a = try await room(fake, host, "Brave", "power")
    let b = try await room(fake, guest, "Lucky", "power")
    defer { a.close(); b.close() }
    try await soon { a.refused }
    let state = try #require(ModeLobbyState(a))
    #expect(state.title == RefusalWords.paused && state.line == nil && state.note == nil && !state.starts)
    #expect(state.innings == nil, "nothing to pick in this mode")
  }

  @Test func aRaceNamesTheOneItWaitsFor() async throws {
    let fake = pitch("speed")
    fake.refuseStart = "away"
    let a = try await room(fake, host, "Brave", "speed")
    let b = try await room(fake, guest, "Lucky", "speed")
    defer { a.close(); b.close() }
    try await soon { a.refused }
    b.background()
    try await soon { a.waitingFor != nil }
    let state = try #require(ModeLobbyState(a))
    #expect(state.title == "Waiting for Lucky" && state.line == "The race starts when you are both here.")
    #expect(state.shares && !state.starts && !state.offersOther, "the link to send them again")
  }

  @Test func aWatcherIsToldSo() async throws {
    let fake = pitch("baseball")
    let a = try await room(fake, host, "Brave", "baseball", innings: 9)
    let c = try await room(fake, "Watch_Member_003", "Quiet", "baseball", watch: true)
    defer { a.close(); c.close() }
    try await soon { ModeLobbyState(c)?.places.first??.name == "Brave" }
    let state = try #require(ModeLobbyState(c))
    #expect(state.title == "You are watching" && state.line == "The game shows here when it starts.")
    #expect(!state.shares && !state.picks && !state.starts && state.innings == 9)
  }

  @Test func theLineGoneIsSaidInPlace() async throws {
    var state = ModeLobbyState(places: [.init(name: "Ada Birch", you: true), nil], host: true)
    state.reconnecting = true
    #expect(state.title == "Send the link to a friend" && state.line == "Connecting again…")
    #expect(state.told(left: true).note == "The others went to play something else" && state.told(left: false) == state)
  }

  /// Why there is no pitch, and what may be pressed then.
  @Test func whyAPitchWouldNotOpen() {
    func failed(_ code: String, why: String? = nil, making: Bool = false) -> ModeNotice {
      .failed(PitchError(code, why: why), making: making)
    }
    #expect(failed("offline", making: true).title == "That did not work")
    #expect(failed("offline", making: true).text == "The game could not be made. Try again in a moment.")
    #expect(failed("slow-down", making: true).text == "You have made a lot of games just now. Try again in a while.")
    #expect(failed("no-pitch", making: true).ways == [.again, .games, .home])
    #expect(failed("no-pitch") == .gone && failed("faded") == .gone && ModeNotice.gone.ways == [.games, .home])
    #expect(failed("variant", why: "account") == .paused && ModeNotice.failed(PitchError.paused, making: true) == .paused)
    #expect(failed("variant", why: "expired") == .noCard && failed("no-card") == .noCard)
    #expect(failed("timeout").ways.first == .again)
    #expect(ModeNotice.ended(.elsewhere, error: nil).ways == [.useHere, .home])
    #expect(ModeNotice.ended(.noGame, error: nil) == .gone && ModeNotice.ended(.reconnecting, error: nil) == .again)
    #expect(ModeNotice.ended(.unreachable, error: PitchError("variant", why: "expired")) == .noCard)
    #expect(ModeNotice.ended(.unreachable, error: nil).ways == [.again, .games, .home])
    #expect(ModeNotice.ended(.full, error: nil).ways == [.games, .home])
  }
}

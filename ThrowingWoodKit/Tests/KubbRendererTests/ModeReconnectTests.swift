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

@MainActor private func soon(_ test: () -> Bool, line: Int = #line) async throws {
  for _ in 0..<5000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout at line \(line)")
}

/// A shared game of a mode after its connection went: it comes back by the same path as a
/// Kubb pitch, whatever became of the card meanwhile.
@Suite(.tags(.everyChange)) @MainActor struct ModeReconnectTests {
  /// What the api answers a card asked for.
  @MainActor final class Cards {
    var asks = 0
    var refusal: PitchError?
    var life: TimeInterval = 3600
    let name: String
    init(_ name: String) { self.name = name }
    lazy var keeper = CardKeeper(ask: { [unowned self] _, _ in
      self.asks += 1
      if let refusal = self.refusal { throw refusal }
      return ("tw1.\(self.name).day.SE.\(self.asks)", Date().addingTimeInterval(self.life))
    })
  }

  private func pitch(_ variant: String, before71: Bool = false) -> FakePitch {
    let fake = FakePitch()
    fake.wantsCards = before71
    fake.doc = JSONText(#"{"variant":"\#(variant)","settings":{"scene":"\#(PitchClient.modeScenes[variant]!)"}}"#)
    fake.v = 1
    return fake
  }

  private func room(_ fake: FakePitch, _ id: String, _ cards: Cards, _ variant: String) async throws -> BaseballPitch {
    let source = try EngineCatalog.development()
    let keeper = cards.keeper
    _ = await keeper.ensure()
    var timing = PitchClient.Timing()
    timing.firstRetry = .milliseconds(5)
    timing.retry = .milliseconds(5)
    timing.retryMax = .milliseconds(20)
    // CI runs many suites on this one actor: an answer can wait for minutes there
    timing.answer = .seconds(300)
    let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    let online = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: true, name: cards.name,
      appVersion: "0.0-test", store: RoomID(id), timing: timing, defaults: defaults, factory: fake.factory,
      catalog: EngineCatalog(newest: source.newestDirectory), variant: variant,
      cards: PitchCards(current: { keeper.current() }, renew: { await keeper.renew() },
                        elsewhere: { keeper.elsewhere }, none: { keeper.none }))
    let room = try BaseballPitch(online: online, accountID: id, lag: 0, defaults: defaults)
    room.joinWait = .seconds(300)
    try await room.enter()
    return room
  }

  private func open(_ room: BaseballPitch) -> Bool {
    (room.online.stage == .lobby || room.online.stage == .match) && room.online.pitch.status == .open
  }

  private func match(_ fake: FakePitch, _ a: Cards, _ b: Cards) async throws -> (BaseballPitch, BaseballPitch) {
    let one = try await room(fake, "Host_Member_0001", a, "power")
    let two = try await room(fake, "Guest_Member_002", b, "power")
    try await soon { one.online.stage == .match && two.online.stage == .match }
    return (one, two)
  }

  @Test func leavingTheAppTwiceQuicklyBringsTheGameBack() async throws {
    let fake = pitch("power")
    let (a, b) = try await match(fake, Cards("Brave"), Cards("Lucky"))
    defer { a.close(); b.close() }
    a.background()
    a.foreground()
    a.background()
    a.foreground()
    try await soon { open(a) && a.online.stage == .match }
    #expect(fake.live.count == 2)
  }

  /// Back after an hour: in their seat at once, and then with a new card.
  @Test func anOldCardKeepsNobodyOut() async throws {
    let fake = pitch("power"), cards = Cards("Brave")
    let (a, b) = try await match(fake, cards, Cards("Lucky"))
    defer { a.close(); b.close() }
    a.background()
    let old = try #require(cards.keeper.current())
    fake.cardRefusal = { $0 == old ? "expired" : nil }
    a.foreground()
    try await soon { open(a) && a.online.pitch.cardStatus?.taken == true && cards.keeper.current() != old }
    #expect(a.online.stage == .match && a.side == "A")
  }

  // MARK: A pitch server before 71, which plays a mode only with a card

  /// Back after an hour with the api out of reach: it goes on trying, and is on the pitch
  /// as soon as there is a card.
  @Test func anOldCardIsRenewedUntilTheApiAnswers() async throws {
    let fake = pitch("power", before71: true), cards = Cards("Brave")
    let (a, b) = try await match(fake, cards, Cards("Lucky"))
    defer { a.close(); b.close() }
    a.background()
    let old = try #require(cards.keeper.current())
    fake.cardRefusal = { $0 == old ? "expired" : nil }
    cards.refusal = PitchError("offline")
    let before = cards.asks
    a.foreground()
    try await soon { cards.asks > before + 6 }
    #expect(a.online.stage == .reconnecting)
    #expect(a.online.pitch.finalError == nil)
    cards.refusal = nil
    try await soon { open(a) }
    #expect(a.online.stage == .match)
  }

  /// The same when the connection went by itself, the app in front all along.
  @Test func aDropWithAnOldCardIsNoEnd() async throws {
    let fake = pitch("power", before71: true), cards = Cards("Brave")
    let (a, b) = try await match(fake, cards, Cards("Lucky"))
    defer { a.close(); b.close() }
    let old = try #require(cards.keeper.current())
    fake.cardRefusal = { $0 == old ? "expired" : nil }
    fake.links(of: "Host_Member_0001").last?.drop()
    try await soon { a.online.pitch.status != .open }
    try await soon { open(a) }
    #expect(a.online.stage == .match && cards.keeper.current() != old)
  }

  @Test func aNewCardRefusedThreeTimesIsTheEnd() async throws {
    let fake = pitch("power", before71: true), cards = Cards("Brave")
    let (a, b) = try await match(fake, cards, Cards("Lucky"))
    defer { a.close(); b.close() }
    fake.cardRefusal = { $0.contains("Brave") ? "expired" : nil }
    let before = cards.asks
    a.background()
    a.foreground()
    try await soon { a.online.stage == .unreachable }
    #expect(cards.asks == before + 3)
    #expect(a.online.pitch.finalError?.code == "variant")
  }

  @Test func anotherDeviceInUseIsSaidAndNotRetried() async throws {
    let fake = pitch("power", before71: true), cards = Cards("Brave")
    let (a, b) = try await match(fake, cards, Cards("Lucky"))
    defer { a.close(); b.close() }
    fake.cardRefusal = { $0.contains("Brave") ? "expired" : nil }
    cards.refusal = PitchError("active-elsewhere")
    a.background()
    a.foreground()
    try await soon { a.online.stage == .elsewhere }
    let asks = cards.asks
    try await Task.sleep(for: .milliseconds(100))
    #expect(cards.asks == asks)
  }

  // MARK: Who is away

  /// A race starts once both are here, and by itself when the one away is back.
  @Test func aRaceWaitsForTheRacerWhoLeft() async throws {
    let fake = pitch("speed")
    fake.refuseStart = "away"
    let a = try await room(fake, "Host_Member_0001", Cards("Brave"), "speed")
    let b = try await room(fake, "Guest_Member_002", Cards("Lucky"), "speed")
    defer { a.close(); b.close() }
    func starts() -> Int { fake.links(of: "Host_Member_0001").flatMap { $0.sent("start") + $0.got("start") }.count }
    // refused as the other was going
    try await soon { a.refused }
    let first = starts()
    b.background()
    try await soon { a.waitingFor != nil }
    #expect(a.waitingFor == b.online.members.first { $0.you }?.name)
    #expect(!a.refused, "it says who it waits for, not that the start failed")
    try await Task.sleep(for: .milliseconds(60))
    #expect(starts() == first)
    b.foreground()
    try await soon { starts() > first }
  }

  /// Said to the one who waits, and only while it is the other's turn.
  @Test func theOtherPlayerAwayIsSaid() async throws {
    let fake = pitch("power")
    let (a, b) = try await match(fake, Cards("Brave"), Cards("Lucky"))
    defer { a.close(); b.close() }
    try await soon { a.online.controller.mayAct || b.online.controller.mayAct }
    let (here, away) = a.online.controller.mayAct ? (b, a) : (a, b)
    #expect(here.awayLine == nil)
    let name = here.online.sideName(try #require(away.side))
    away.background()
    try await soon { here.awayLine != nil }
    #expect(here.awayLine == gameText("\(name) is away. It is their turn: it keeps for a week."))
    away.foreground()
    try await soon { open(away) && here.awayLine == nil }
    here.background()
    try await soon { away.online.pitch.members.contains { $0["connected"]?.bool != true } }
    #expect(away.awayLine == nil, "their own turn")
  }

  @Test func aGameOfTurnsWaitsForNobody() async throws {
    let fake = pitch("power")
    fake.refuseStart = "busy"
    let a = try await room(fake, "Host_Member_0001", Cards("Brave"), "power")
    let b = try await room(fake, "Guest_Member_002", Cards("Lucky"), "power")
    defer { a.close(); b.close() }
    b.background()
    try await soon { a.online.members.contains { !$0.connected } }
    #expect(a.waitingFor == nil)
  }
}

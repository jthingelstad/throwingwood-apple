import CoreGraphics
import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

@MainActor private final class FlightID: MemberIDStore {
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

private func quick() -> PitchClient.Timing {
  var t = PitchClient.Timing()
  t.firstRetry = .milliseconds(2)
  t.retry = .milliseconds(2)
  t.retryMax = .milliseconds(5)
  t.answer = .seconds(600)
  t.ping = .seconds(600)
  t.rateRetry = .milliseconds(5)
  return t
}

// ci-reads: OnlinePitch
/// Sliced throws online (engine 1.7.0, docs/ONLINE.md "Sliced throws on a pitch"): this
/// device's own throw still being computed when the app leaves the screen is completed and
/// handed to the pitch before it closes, never left to a restore from the pitch, which
/// never got it.
@Suite(.tags(.fullMatch)) @MainActor struct OnlineFlightTests {
  /// The timed throw's tap on the bands' middles (TimedThrow.swift).
  private func releaseMeter(on online: OnlinePitch) throws -> Bool {
    let dial = online.board.dial
    let back = (try #require(dial.powerLo) + #require(dial.powerHi)) / 2
    let stop = (try #require(dial.releaseLo) + #require(dial.releaseHi)) / 2
    let contact = try #require(online.board.beginMeterInput())
    let released = try online.applyTimedThrow(back: back, stop: stop, contact: contact)
    #expect(try !online.applyTimedThrow(back: back, stop: stop, contact: contact))
    return released
  }

  private func releaseStroke(on online: OnlinePitch) throws -> Bool {
    let id = try #require(online.board.beginMeterInput())
    try online.applyStroke(.down, offset: .zero, time: 0, contact: id)
    try online.applyStroke(.move, offset: CGPoint(x: 0, y: 0.22), time: 0.30, contact: id)
    let early = try online.applyStroke(.move, offset: CGPoint(x: 0, y: -0.08), time: 0.37, contact: id)
    let lifted = try online.applyStroke(.up, offset: CGPoint(x: 0, y: -0.09), time: 0.38, contact: id)
    #expect(try !online.applyStroke(.up, offset: .zero, time: 0.39, contact: id))
    return early || lifted
  }

  /// A match on `fake` at the phone's turn to throw.
  private func phonesTurn(
    on fake: FakePitch, timing: PitchClient.Timing = quick(), clock: any KitClock = SystemClock()
  ) async throws -> (host: PitchController, online: OnlinePitch) {
    let host = try PitchController(
      pitch: PitchClient(
        url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
        store: FlightID("Host_Member"), timing: quick(), factory: fake.factory),
      engines: EngineShelf(appVersion: "0.0-test"))
    host.connect()
    try await host.pitch.ready()
    try await host.joinTeam("B")
    _ = try await host.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])

    let online = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: false,
      name: "Brave Birch", appVersion: "0.0-test", store: FlightID("Phone_Member"), timing: timing,
      defaults: UserDefaults(suiteName: "flight-\(UUID().uuidString)")!, factory: fake.factory, clock: clock)
    // a small budget: the phone's throw is surely still being computed a frame after it
    online.board.sliceBudgetMs = 0.2
    online.controller.sliceBudgetMs = 0.2
    online.connect()
    try await soon { online.stage == .lobby }
    try await online.team("A")
    try await soon { host.pitch.members.count == 2 && online.players("A").count == 1 }
    let start = JSONText(#"{"year":2026,"month":11,"day":22,"hour":12,"min":0,"utcOffset":-360}"#)
    #expect(try await host.start(seed: 4242, at: start))
    try await soon { online.stage == .match && online.controller.state == .match }

    // the host's throws until it is the phone's turn
    for _ in 0..<6 where !online.controller.mayAct {
      if host.mayAct, let a = try honestThrow(host) {
        #expect(try await host.take(a))
        try await soon { host.outstanding.isEmpty && online.controller.sequence == host.sequence }
      }
      for _ in 0..<600 where online.board.playing || online.board.raiseShowing {
        try online.tick(1.0 / 20)
      }
      try online.tick(1.0 / 60)
    }
    for _ in 0..<600 where !online.board.canAim {
      online.board.dismissHandoff()
      try online.tick(1.0 / 60)
      await Task.yield()
    }
    try #require(online.board.canAim && online.controller.mayAct, "the phone's turn")
    return (host, online)
  }

  /// The phone's throw, made and sent before this returns: a slice a frame it would take
  /// half a minute at that budget, with nobody drawing.
  private func throwNow(_ online: OnlinePitch) throws {
    let act = try #require(try honestThrow(online.controller))
    var taken = false
    online.controller.submit(act) { taken = (try? $0.get()) == true }
    online.controller.finishFlight()
    #expect(taken)
  }

  /// The line drops and comes back while the phone may throw: the board is as it was, and
  /// only the right to act went and came. The screen draws again for each (`revision`), or
  /// ARC, TILT, the steps and VoiceOver's THROW button stay away until a touch.
  @Test func theRightToActComingBackIsDrawn() async throws {
    let fake = FakePitch()
    let (host, online) = try await phonesTurn(on: fake)
    defer {
      host.close()
      online.close()
    }
    let before = online.board.revision
    fake.links(of: online.pitch.you).last?.drop()
    try await soon { !online.board.acceptsInput }
    let away = online.board.revision
    #expect(away > before)
    try await soon { online.board.acceptsInput }
    #expect(online.board.revision > away)
    #expect(online.board.canAim)
  }

  /// RESIGN on a shared pitch (Jamie, 2026-12-24: as the web has it): a player's, on their own
  /// turn it ends the match for both, off it everyone is told and it waits.
  @Test(arguments: [true, false]) func aSharedMatchCanBeResigned(_ own: Bool) async throws {
    let fake = FakePitch()
    let (host, online) = try await phonesTurn(on: fake)
    defer {
      host.close()
      online.close()
    }
    if !own {
      // the phone's throw, so that the turn may pass; then it resigns whoever's turn it is
      while online.controller.mayAct {
        _ = try releaseMeter(on: online)
        for _ in 0..<6000 where online.board.playing || online.controller.inFlight || !online.controller.outstanding.isEmpty {
          try online.tick(1.0 / 20)
          await Task.yield()
        }
        for _ in 0..<600 where online.controller.mayAct && !online.board.canAim {
          online.board.dismissHandoff()
          try online.tick(1.0 / 20)
          await Task.yield()
        }
      }
    }
    try #require(online.offersResign && !online.resigning)
    try online.resign()
    try await soon {
      _ = try? online.tick(1.0 / 60)
      return online.controller.outstanding.isEmpty && host.sequence == online.controller.sequence
        && (online.board.need?.resignPending != nil || online.board.need?.kind == "over")
    }
    let theirs = try JSONNode.parse(host.need)
    if own {
      #expect(theirs["kind"]?.string == "over" && theirs["winner"]?["winner"]?.string == "B")
      #expect(!online.offersResign && online.awayLine.isEmpty)
    } else {
      #expect(theirs["resignPending"]?.string == "A")
      #expect(online.offersResign && online.resigning)
      #expect(online.awayLine == "YOU RESIGNED. THE GAME ENDS ON YOUR TURN.")
      #expect(host.resignLine().hasSuffix(" RESIGNED. THE GAME ENDS ON THEIR TURN."))
      // asked for once
      let sent = online.controller.sequence
      try online.resign()
      #expect(online.controller.sequence == sent)
    }
  }

  /// A resignation the pitch refuses is said over the pitch, and may be asked for again.
  @Test func aRefusedResignationIsSaid() async throws {
    let fake = FakePitch()
    let (host, online) = try await phonesTurn(on: fake)
    defer {
      host.close()
      online.close()
    }
    fake.refuseNext = "engine"
    try online.resign()
    try await soon {
      _ = try? online.tick(1.0 / 60)
      return online.awayLine == "THAT DIDN'T WORK. TRY AGAIN."
    }
    #expect(online.offersResign && !online.resigning)
  }

  /// The other player shows their dial and goes away: the host throws for them, on its own
  /// dial. Engine 4.1.0 kept the last dial they showed, without the hand's marks, and THROW
  /// did nothing (4.1.1; the web's stand-in-client test).
  @Test func theHostsHandThrowsForAPlayerWhoWentAway() async throws {
    let fake = FakePitch(), catalog = EngineCatalog.bundled
    let host = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: true,
      name: "Brave Birch", appVersion: "0.0-test", store: FlightID("Host_Member"), timing: quick(),
      defaults: UserDefaults(suiteName: "flight-\(UUID().uuidString)")!, factory: fake.factory, catalog: catalog)
    let guest = try PitchController(
      pitch: PitchClient(
        url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
        store: FlightID("Guest_Member"), timing: quick(), factory: fake.factory),
      engines: EngineShelf(appVersion: "0.0-test", catalog: catalog))
    defer {
      guest.close()
      host.close()
    }
    host.connect()
    try await soon { host.stage == .lobby }
    try await host.team("B")
    guest.connect()
    try await guest.pitch.ready()
    try guest.setMe(name: "Lucky Juniper", throw: "easy")
    try await guest.joinTeam("A")
    try await soon { host.players("A").count == 1 && host.players("B").count == 1 }
    _ = try await host.controller.reduce("setOptions", fields: [("options", .object([("togo", .string("off"))]))])
    let start = JSONText(#"{"year":2026,"month":12,"day":23,"hour":12,"min":0,"utcOffset":-360}"#)
    #expect(try await host.start(seed: 4242, at: start))
    try await soon { host.stage == .match && guest.state == .match && guest.mayAct }
    #expect(host.controller.engine.minor == "4.3" && !host.controller.mayAct)

    // the guest winds up, and the host sees it
    try guest.castAim(final: true)
    for _ in 0..<600 where host.shownAims == 0 {
      host.board.dismissHandoff()
      try host.tick(1.0 / 60)
      try await Task.sleep(for: .milliseconds(2))
    }
    try #require(host.shownAims > 0)
    #expect(host.board.dial.timing == nil, "the guest's dial, not the host's")

    guest.close()
    for _ in 0..<2000 where !(host.board.acceptsInput && host.board.canAim) {
      try host.tick(1.0 / 60)
      try await Task.sleep(for: .milliseconds(2))
    }
    try #require(host.board.acceptsInput && host.board.canAim, "the host throws for them")
    let marks = try #require(host.board.dial.timing, "the host's own dial, with the hand's marks")
    let contact = try #require(host.board.beginMeterInput())
    let before = host.controller.sequence
    #expect(try host.applyHand(.init(back: marks.back, stop: marks.stop), contact: contact))
    for _ in 0..<2000 where host.controller.sequence == before {
      try host.tick(1.0 / 60)
      try await Task.sleep(for: .milliseconds(2))
    }
    #expect(host.controller.sequence > before, "the throw is taken")
    try await soon { host.controller.outstanding.isEmpty }
  }

  /// Another player's throw still being computed as the line drops: the drop waits for it
  /// (`heldEvents`), and its end leaves the screen on "Reconnecting", not on the match.
  @Test func aThrowComputedWhileReconnectingKeepsTheCard() async throws {
    let fake = FakePitch()
    let (host, online) = try await phonesTurn(on: fake)
    defer {
      host.close()
      online.close()
    }
    // the phone's throws until it is the host's turn, each computed at once
    online.controller.sliceBudgetMs = 10_000
    for _ in 0..<12 where !host.mayAct {
      let at = host.sequence
      if let a = try honestThrow(online.controller) { _ = try await online.controller.take(a) }
      try await soon { host.sequence > at || host.mayAct }
      for _ in 0..<600 where online.board.playing || online.board.raiseShowing {
        try online.tick(1.0 / 20)
      }
      try online.tick(1.0 / 60)
    }
    online.controller.sliceBudgetMs = 0.2
    let act = try #require(try honestThrow(host))
    let at = online.controller.sequence
    #expect(try await host.take(act))
    try await soon { fake.match?.seq == host.sequence }
    try await soon { online.controller.inFlight }
    try #require(online.controller.sequence == at, "the host's throw is still being computed")
    var shown: OnlinePitch.Stage?
    online.changed = { [weak online] in
      guard let online, shown == nil, online.pitch.status == .reconnecting else { return }
      shown = online.stage
    }
    fake.links(of: online.pitch.you).last?.drop()
    try await soon { online.pitch.status == .reconnecting }
    online.controller.finishFlight()
    try #require(online.pitch.status == .reconnecting, "back before the throw was complete")
    #expect(online.stage == .reconnecting && shown == .reconnecting)
    try await soon { online.stage == .match }
    #expect(online.controller.sequence == host.sequence)
  }

  /// The line drops with this device's throw released and still being computed: it is kept and
  /// sent on the next join, however soon that comes, and whether or not the app is left first
  /// (a review of 4.3.4: left before the join, it never got to the pitch and the board stayed a
  /// throw ahead of it).
  @Test(arguments: [false, true], [2, 400])
  func aDropMidThrowStillSendsIt(leaving: Bool, joinAfterMs: Int) async throws {
    let fake = FakePitch()
    var timing = quick()
    timing.firstRetry = .milliseconds(joinAfterMs)
    let (host, online) = try await phonesTurn(on: fake, timing: timing)
    defer {
      host.close()
      online.close()
    }
    let before = host.sequence
    try #require(try releaseMeter(on: online))
    try #require(online.board.inFlight)
    fake.links(of: online.pitch.you).last?.drop()
    try await soon { online.pitch.status == .reconnecting }
    if leaving {
      online.background()
      #expect(!online.board.inFlight && !online.controller.inFlight)
      #expect(online.pitch.outbox.count == 1)
      online.foreground()
    }
    for _ in 0..<3000 where host.sequence == before || !online.controller.outstanding.isEmpty {
      try online.tick(1.0 / 60)
      try await Task.sleep(for: .milliseconds(1))
    }
    #expect(host.sequence == before + 1 && online.controller.outstanding.isEmpty)
    try await soon { online.stage == .match }
    #expect(try host.engine.hash() == online.controller.engine.hash())
    #expect(try host.engine.hash() == online.board.engine.hash())
  }

  /// The pitch drops messages that come too fast and does not say which: the throw goes again.
  @Test func aThrowDroppedForItsRateGoesAgain() async throws {
    let fake = FakePitch()
    let (host, online) = try await phonesTurn(on: fake)
    defer {
      host.close()
      online.close()
    }
    let before = host.sequence
    fake.ratesActs = 1
    try throwNow(online)
    try await soon { host.sequence == before + 1 && online.controller.outstanding.isEmpty }
    #expect(fake.ratesActs == 0 && online.pitch.status == .open)
  }

  /// The pitch says so once for all it drops in a row: the aims before the throw took the word.
  @Test func aThrowDroppedAfterTheWordAboutTheRateGoesAgain() async throws {
    let fake = FakePitch()
    // its wait ends when the test says, however long the throw takes to make
    let clock = ManualClock()
    let (host, online) = try await phonesTurn(on: fake, clock: clock)
    defer {
      host.close()
      online.close()
    }
    let before = host.sequence
    let sleeping = clock.sleeping
    fake.links(of: online.pitch.you).last?.push(.object([("t", .string("error")), ("code", .string("rate"))]))
    await clock.sleepers(sleeping + 1)
    fake.dropsActs = 1
    try throwNow(online)
    try await soon { fake.dropsActs == 0 }
    #expect(host.sequence == before)
    await clock.advance(by: quick().rateRetry)
    try await soon { host.sequence == before + 1 && online.controller.outstanding.isEmpty }
  }

  /// HOME before the word that the pitch dropped the throw: it goes again first.
  @Test func leavingAThrowNobodyAnsweredStillSendsIt() async throws {
    let fake = FakePitch()
    let (host, online) = try await phonesTurn(on: fake)
    defer { host.close() }
    let before = host.sequence
    fake.dropsActs = 1
    try throwNow(online)
    try await soon { fake.dropsActs == 0 }
    await online.leave()
    try await soon { host.sequence == before + 1 }
  }

  /// HOME with two throws made and the first not yet answered: both are on the pitch.
  @Test func leavingSendsEveryThrowMade() async throws {
    let fake = FakePitch()
    let (host, online) = try await phonesTurn(on: fake)
    defer { host.close() }
    let before = host.sequence
    fake.links(of: online.pitch.you).last?.deaf = true
    for _ in 0..<2 {
      try throwNow(online)
    }
    #expect(online.pitch.outbox.count == 2)
    await online.leave()
    try await soon { host.sequence == before + 2 }
  }

  /// HOME with two throws made, the first lost on the way and the second not gone yet: sent alone,
  /// the second is refused, and both go again in order.
  @Test func leavingAfterALostThrowSendsBoth() async throws {
    let fake = FakePitch()
    let (host, online) = try await phonesTurn(on: fake)
    defer { host.close() }
    let before = host.sequence
    fake.dropsActs = 1
    for _ in 0..<2 {
      try throwNow(online)
    }
    try await soon { fake.dropsActs == 0 }
    #expect(online.pitch.outbox.count == 2)
    await online.leave()
    try await soon { host.sequence == before + 2 }
  }

  /// HOME within a second of the pitch dropping the throw for its rate: it goes again first.
  @Test func leavingAfterARateRefusalStillSendsIt() async throws {
    let fake = FakePitch()
    // long enough for the throw to be made and dropped before it is over
    var timing = quick()
    timing.rateRetry = .milliseconds(1500)
    let (host, online) = try await phonesTurn(on: fake, timing: timing)
    defer { host.close() }
    let before = host.sequence
    fake.ratesActs = 1
    try throwNow(online)
    try await soon { fake.ratesActs == 0 }
    try await Task.sleep(for: .milliseconds(50))
    #expect(online.pitch.outbox.count == 1)
    await online.leave()
    try await soon { host.sequence == before + 1 }
  }

  @Test(arguments: [false, true], [false, true])
  func backgroundingMidThrowStillSendsIt(leaving: Bool, spatial: Bool) async throws {
    let fake = FakePitch()
    let (host, online) = try await phonesTurn(on: fake)
    defer {
      host.close()
      online.close()
    }
    let before = host.sequence

    // the phone's swing, released; its throw then in flight on the board
    let released = try spatial ? releaseStroke(on: online) : releaseMeter(on: online)
    try #require(released)
    try #require(online.board.inFlight, "the release did not slice")
    #expect(online.controller.outstanding.isEmpty, "nothing sent before the throw is complete")

    if leaving {
      // HOME from the menu, which stops the board's frames: the throw is completed and the
      // pitch takes it before the leave (Codex on PR #76)
      await online.leave()
      try await soon { host.sequence == before + 1 }
      #expect(fake.match?.acts.count == before + 1)
      #expect(try host.engine.hash() == online.controller.engine.hash())
      return
    }
    // the app goes to the background: the throw is completed and handed to the pitch
    online.background()
    #expect(!online.board.inFlight && !online.controller.inFlight)
    #expect(online.controller.outstanding.count == 1, "taken by the controller")
    #expect(online.pitch.outbox.count == 1, "in the outbox, sent again on the reconnect")
    #expect(online.pitch.status == .closed)

    // back: the reconnect sends it, and the pitch and the other member have it
    online.foreground()
    try await soon { host.sequence == before + 1 && online.controller.outstanding.isEmpty }
    #expect(fake.match?.acts.count == before + 1)
    #expect(try host.engine.hash() == online.controller.engine.hash())
  }

  /// The same for a baton to go released the moment before the app leaves the screen: it is
  /// handed to the controller and is in the outbox before the pitch closes, never left to a task that runs after it.
  @Test func backgroundingJustAfterABatonToGoStillSendsIt() async throws {
    let fake = FakePitch()
    let host = try PitchController(
      pitch: PitchClient(
        url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
        store: FlightID("Host_Member"), timing: quick(), factory: fake.factory),
      engines: EngineShelf(appVersion: "0.0-test"))
    host.connect()
    try await host.pitch.ready()
    defer { host.close() }
    #expect(try await host.prepareLobby(options: [:]))  // the throw to go on, as the game has it
    try await host.joinTeam("B")
    let online = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: false,
      name: "Brave Birch", appVersion: "0.0-test", store: FlightID("Phone_Member"), timing: quick(),
      defaults: UserDefaults(suiteName: "flight-\(UUID().uuidString)")!, factory: fake.factory)
    defer { online.close() }
    online.connect()
    try await soon { online.stage == .lobby }
    try await online.team("A")
    try await soon { host.pitch.members.count == 2 && online.players("A").count == 1 }
    let start = JSONText(#"{"year":2026,"month":11,"day":22,"hour":12,"min":0,"utcOffset":-360}"#)
    #expect(try await host.start(seed: 4242, at: start))
    try await soon { online.stage == .match && online.controller.state == .match }
    // counted in once both are here, by the pitch's clock; the swing is this phone's own
    func frame() async throws {
      online.board.dismissHandoff()
      try online.tick(1.0 / 60)
      try await Task.sleep(for: .milliseconds(1))
    }
    for _ in 0..<2000 where !online.board.togoToThrow || !online.board.canAim || online.controller.togoCount?.at == nil { try await frame() }
    try #require(online.board.togoToThrow && online.board.canAim && online.controller.togoCount?.at != nil, "the phone's baton to go")
    fake.still = true
    fake.now += 3000
    // the swing, released: the baton waits for the next turn of the main queue; the app goes
    // to the background before that turn comes
    let released = try releaseMeter(on: online)
    try #require(released && online.board.togoWaiting, "the baton was not released")
    #expect(!online.board.playing, "the other side still owes its baton")
    #expect(online.controller.outstanding.isEmpty, "not handed over yet")
    online.background()
    #expect(online.pitch.outbox.filter { $0.frame.ascii.contains(#""togo""#) }.count == 1, "the baton is in the outbox")
    #expect(online.pitch.status == .closed)
    online.connect()
    // the pitch has it and keeps it until the other side's is in
    try await soon { fake.match?.togo?.held.map(\.side) == ["A"] }
    #expect(fake.match?.acts.isEmpty == true)
    // which never comes: that side missed, and everybody has both
    fake.now += 12_000
    try await soon { online.controller.sequence == 2 && host.sequence == 2 && online.controller.outstanding.isEmpty }
    #expect(fake.match?.acts.map(\.srv) == [false, true])
    #expect(try host.engine.hash() == online.controller.engine.hash())
  }
}

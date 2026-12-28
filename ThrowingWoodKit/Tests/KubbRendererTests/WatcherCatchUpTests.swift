import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

@MainActor private final class CatchUpID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

@MainActor private func soon(_ what: String = "", _ test: () -> Bool) async throws {
  for _ in 0..<5000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout \(what)")
}

private func quick() -> PitchClient.Timing {
  var t = PitchClient.Timing()
  t.firstRetry = .milliseconds(2)
  t.retry = .milliseconds(2)
  t.retryMax = .milliseconds(5)
  t.answer = .seconds(600)
  t.ping = .seconds(600)
  return t
}

// ci-reads: OnlinePitch
/// A watcher keeps up with the players (Jamie, 2026-12-19, watching Magic Pines from his
/// iPhone: "I ended up multiple turns behind their play... I was on turn 12 and the players
/// were on turn 14"). The players skip their playbacks and throw again at once; a watcher
/// who played every throw through, at full length with its rest and raises, fell further
/// behind with each one. Now a watcher with actions waiting skips the throw playing until
/// it is within one throw of live (the web's game.js `catchingUp`), and the engine's own
/// raises run faster for each action waiting (the web's lift.js `catchUp`).
@Suite(.tags(.fullMatch)) @MainActor struct WatcherCatchUpTests {
  @MainActor private final class Pitch {
    let fake = FakePitch()
    let host: PitchController
    let watcher: OnlinePitch

    init() async throws {
      host = try PitchController(
        pitch: PitchClient(
          url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
          store: CatchUpID("Host_Member"), timing: quick(), factory: fake.factory),
        engines: EngineShelf(appVersion: "0.0-test"))
      host.connect()
      fake.botsThrow = false
      watcher = try OnlinePitch(
        url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)).observing(true),
        create: false,
        name: "Brave Birch", appVersion: "0.0-test", store: CatchUpID("Phone_Member"),
        observerStore: CatchUpID("Watch_Member"), timing: quick(),
        defaults: UserDefaults(suiteName: "catch-up-\(UUID().uuidString)")!, factory: fake.factory)
      // each throw computed within its first frame, however busy the machine: the test counts
      // frames, and a slice budget is wall-clock milliseconds
      watcher.controller.sliceBudgetMs = 60_000
      watcher.board.sliceBudgetMs = 60_000
      try await host.pitch.ready()
      #expect(try await host.prepareLobby(options: [:]))
      try await host.joinTeam("A")
      _ = try await host.reduce(
        "setOptions", fields: [("options", .object([("raising", .string("auto")), ("togo", .string("off"))]))])
      let start = JSONText(#"{"year":2026,"month":12,"day":19,"hour":3,"min":0,"utcOffset":-360}"#)
      #expect(try await host.start(seed: 1219, at: start))
      try await soon { self.host.state == .match }
    }

    func close() {
      watcher.close()
      host.close()
    }

    /// The host's next throw, taken as a player who skips and throws again at once.
    func throwOne() async throws -> Bool {
      if try JSONNode.parse(host.need)["cpu"]?.bool == true {
        fake.botThrows()
      } else {
        guard let action = try honestThrow(host) else { return false }
        #expect(try await host.take(action))
      }
      try await soon("host") { self.host.outstanding.isEmpty && self.host.sequence == self.fake.match?.seq }
      // the watcher's pitch engine takes it in its own frames (`OnlinePitch.tick` pumps it)
      return true
    }

    /// `seconds` of the watcher's frames at 60 a second.
    func frames(_ seconds: Double) async throws {
      for _ in 0..<Int(seconds * 60) {
        _ = try watcher.tick(1.0 / 60)
        await Task.yield()
      }
    }

    var behind: Int { host.sequence - watcher.displayedSeqForProbe }
    var settled: Bool { !watcher.board.playing && watcher.board.raiseWatch == .none && behind == 0 }
  }

  @Test func aWatcherKeepsUpWithPlayersWhoSkip() async throws {
    let p = try await Pitch()
    defer { p.close() }
    p.watcher.connect()
    try await soon { p.watcher.controller.state == .match }
    for _ in 0..<600 where !p.settled { try await p.frames(1.0 / 60 * 10) }
    try #require(p.settled, "the watcher has the match")
    #expect(p.watcher.board.watching)

    // a throw every 1.2 s, quicker than one plays through with its rest (0.8 s) alone
    var thrown = 0, worst = 0
    for _ in 0..<12 {
      guard try await p.throwOne() else { break }
      thrown += 1
      worst = max(worst, p.behind)
      try await p.frames(1.2)
    }
    try #require(thrown >= 8, "only \(thrown) throws")
    // the action that just came and at most the one playing: never a backlog that grows
    #expect(worst <= 2, "the watcher fell \(worst) actions behind")

    // and once the players stop, it is live within one throw's length
    var waited = 0.0
    while !p.settled, waited < 20 {
      try await p.frames(0.1)
      waited += 0.1
    }
    #expect(p.settled, "still \(p.behind) behind after \(waited) s")
    #expect(waited < 8, "took \(waited) s to catch up")
    #expect(try p.watcher.controller.engine.hash() == p.host.engine.hash())
    #expect(p.watcher.board.need?.turn == (try JSONNode.parse(p.host.need)["turn"]?.int))
  }

  /// Held back eight actions (a watcher's frames stalled, as on a busy phone), the watcher
  /// is live again within the last throw's own length: every throw before it skipped with
  /// no rest after it, every raise it would watch ended, no aim waited out (web 3.2.23's
  /// tests/game/watch-catch-up.test.mjs: 5.96 s before, under 2 s after).
  @Test func aWatcherHeldBackIsLiveWithinTheLastThrow() async throws {
    let p = try await Pitch()
    defer { p.close() }
    p.watcher.connect()
    try await soon { p.watcher.controller.state == .match }
    for _ in 0..<600 where !p.settled { try await p.frames(1.0 / 60 * 10) }
    try #require(p.settled)
    var thrown = 0
    for _ in 0..<12 where thrown < 8 {
      guard try await p.throwOne() else { break }
      thrown += 1
    }
    try #require(thrown == 8)
    // the actions reach the watcher; its frames from here are counted
    var t = 0.0, lastPlay = 0.0
    while !p.settled, t < 30 {
      _ = try p.watcher.tick(1.0 / 60)
      await Task.yield()
      t += 1.0 / 60
      if p.watcher.board.playback != nil { lastPlay = t }
    }
    #expect(p.settled, "still \(p.behind) behind after \(t) s")
    // the last throw's flight, its rest and any raise after it; the seven before took none
    #expect(t < 6, "took \(t) s back to live")
    #expect(lastPlay > Pacing.restAfterThrow, "the last throw played through")
    #expect(try p.watcher.controller.engine.hash() == p.host.engine.hash())
  }

  /// Nothing waiting: the watcher plays the throw through, at full length.
  @Test func aWatcherWithNothingWaitingPlaysTheThrowThrough() async throws {
    let p = try await Pitch()
    defer { p.close() }
    p.watcher.connect()
    try await soon { p.watcher.controller.state == .match }
    for _ in 0..<600 where !p.settled { try await p.frames(1.0 / 60 * 10) }
    try #require(p.settled)
    try #require(try await p.throwOne())
    var playing = 0.0
    for _ in 0..<1200 {
      _ = try p.watcher.tick(1.0 / 60)
      await Task.yield()
      if p.watcher.board.playback != nil { playing += 1.0 / 60 }
      if p.settled { break }
    }
    #expect(p.settled)
    // a throw's flight and its rest: more than the rest alone
    #expect(playing > Pacing.restAfterThrow + 0.3, "played \(playing) s")
  }
}

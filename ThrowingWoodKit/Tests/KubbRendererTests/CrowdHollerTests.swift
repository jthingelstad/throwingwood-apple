import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

// The crowd hollers (2.1.2, the Hollers board's frame 5; the web's observer.test.mjs "the
// crowd hollers"): a watcher on a revision 3 pitch hollers too, at most one each 2 s, and
// every screen shows a watcher's holler in the Crowd line, never as a pop over the players'
// names. A pitch whose CROWD_HOLLERS is off refuses the cast `observer`, and that
// watcher's HOLLER goes for the visit.

@MainActor private final class CrowdID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

@MainActor private func soon(_ test: () -> Bool) async throws {
  for _ in 0..<5000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout")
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

/// A signed-out 2.1 app: revision 3, no card.
@MainActor private let guest = PitchCards(current: { nil }, renew: { nil })

@Suite @MainActor struct CrowdHollerTests {
  /// A host's match under way (Team A against the bot), a player on the pitch with no
  /// side, and a watcher: both screens at revision 3 unless `rev2Watcher`.
  @MainActor private final class Crowd {
    let fake = FakePitch()
    let host: PitchController
    let player: OnlinePitch
    let watcher: OnlinePitch

    init(crowdShout: Bool, rev2Watcher: Bool = false) async throws {
      fake.crowdShout = crowdShout
      let client = try PitchClient(
        url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
        store: CrowdID("Host_Member"), timing: quick(), factory: fake.factory)
      client.speaksCards = true
      host = try PitchController(pitch: client, engines: EngineShelf(appVersion: "0.0-test"))
      host.connect()
      try await host.pitch.ready()
      #expect(try await host.prepareLobby(options: [:]))
      try await host.joinTeam("A")
      _ = try await host.reduce(
        "setOptions", fields: [("options", .object([("raising", .string("auto")), ("togo", .string("off"))]))])
      player = try OnlinePitch(
        url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: false,
        name: "Happy Hazel", appVersion: "0.0-test", store: CrowdID("Player_Member"), timing: quick(),
        defaults: UserDefaults(suiteName: "crowd-p-\(UUID().uuidString)")!, factory: fake.factory, cards: guest)
      player.connect()
      try await soon { [player] in player.stage == .lobby }
      let start = JSONText(#"{"year":2026,"month":12,"day":10,"hour":12,"min":0,"utcOffset":-360}"#)
      #expect(try await host.start(seed: 2112, at: start))
      try await soon { [host, player] in host.state == .match && player.stage == .match }
      watcher = try OnlinePitch(
        url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)).observing(true),
        create: false, name: "Lively Linden", appVersion: "0.0-test", store: CrowdID("Phone_Member"),
        observerStore: CrowdID("Watch_Member"), timing: quick(),
        defaults: UserDefaults(suiteName: "crowd-w-\(UUID().uuidString)")!, factory: fake.factory,
        cards: rev2Watcher ? nil : guest)
      watcher.connect()
      for _ in 0..<20_000 where watcher.stage != .match || watcher.controller.state != .match {
        _ = try watcher.tick(1.0 / 60)
        await Task.yield()
      }
      try #require(watcher.stage == .match && watcher.controller.state == .match)
      try await soon { [player] in player.pitch.members.count == 3 }
    }

    func close() {
      watcher.close()
      player.close()
      host.close()
    }

    /// The watcher's casts the pitch saw.
    var watcherCasts: [JSONNode] { fake.links(of: "Watch_Member").flatMap(\.sent).filter { $0["t"]?.string == "cast" } }
  }

  /// A watcher's HOLY COW! reaches the player's Crowd line by name, with "1 watching", and
  /// makes no pop; the watcher's own line shows it; a second within 2 s is not sent; the
  /// watcher gets the moment row.
  @Test func aWatchersHollerGoesInTheCrowdLine() async throws {
    let c = try await Crowd(crowdShout: true)
    defer { c.close() }
    let (player, watcher) = (c.player, c.watcher)
    #expect(watcher.observing && watcher.mayHoller && watcher.hollerShown, "a revision 3 watcher has HOLLER")

    let sentBy = OnlinePitch.now()  // the first holler is stamped at or after this
    watcher.shout(.phrase("HOLY COW!"))
    try await soon { !player.crowd.isEmpty }
    player.hollerFrame()
    #expect(player.crowd.text == "Lively Linden: HOLY COW! · 1 watching", "\(player.crowd.text)")
    #expect(player.crowd.spoken == "Crowd. Lively Linden: HOLY COW!. 1 watching")
    #expect(player.pops.isEmpty, "never a pop over the players' names")
    // the watcher's own screen too
    watcher.hollerFrame()
    #expect(watcher.crowd.text == "Lively Linden: HOLY COW! · 1 watching")
    #expect(watcher.pops.isEmpty)

    // a second within two seconds is not sent: the clock is pinned 1 s after the first,
    // since waiting for it under a loaded full suite can take longer than the gap
    #expect(!watcher.controller.shout(.emoji("🎉"), now: sentBy + 1_000))
    try await Task.sleep(for: .milliseconds(60))
    #expect(c.watcherCasts.count == 1)
    #expect(!player.crowd.text.contains("🎉"))
    #expect(watcher.crowd.said.count == 1)

    // the newest two, each for 6 s
    let now = OnlinePitch.now()
    player.showShout(.emoji("🎉"), from: watcher.pitch.you, now: now)
    player.showShout(.phrase("NICE!"), from: watcher.pitch.you, now: now + 1)
    #expect(player.crowd.said.map(\.piece) == [.emoji("🎉"), .phrase("NICE!")])
    #expect(player.crowd.text == "Lively Linden 🎉 · Lively Linden: NICE! · 1 watching")
    #expect(player.crowdFaces.isEmpty, "no faces while faces are off")
    // with faces on, the watcher's stands before their name (a guest's grey mark here)
    player.facesOn = true
    player.showShout(.phrase("NICE!"), from: watcher.pitch.you, now: now + 2)
    #expect(player.crowdFaces[try #require(watcher.pitch.you)] == .guest)
    player.facesOn = false
    player.hollerFrame(now: now + CrowdLine.shownMs + 3)
    #expect(player.crowd.isEmpty)
    // MUTE HOLLERS applies as to any holler
    player.mute(try #require(watcher.pitch.you), true)
    player.showShout(.phrase("NICE!"), from: watcher.pitch.you, now: now)
    #expect(player.crowd.isEmpty)
    player.mute(try #require(watcher.pitch.you), false)
    // and Hollers Off
    player.hollersOn = false
    player.showShout(.phrase("NICE!"), from: watcher.pitch.you, now: now)
    #expect(player.crowd.isEmpty)

    // the moment row is the watcher's too: the host's throws land on its screen
    var offered = false
    for _ in 0..<12 where !offered {
      if c.host.mayAct, let a = try honestThrow(c.host) {
        let cpu = try JSONNode.parse(c.host.need)["cpu"]?.bool == true
        #expect(try await c.host.take(a, computer: cpu))
        try await soon { c.host.outstanding.isEmpty }
      }
      for _ in 0..<1200 where !offered {
        _ = try watcher.tick(1.0 / 20)
        offered = watcher.moment != nil
        await Task.yield()
      }
    }
    #expect(offered, "a watcher is offered the moment row")
    #expect(!watcher.aiming)
  }

  /// A pitch with CROWD_HOLLERS off refuses the cast `observer`: that watcher's HOLLER
  /// goes for the visit, and nothing reaches the players.
  @Test func aPitchThatTakesNoneHidesHoller() async throws {
    let c = try await Crowd(crowdShout: false)
    defer { c.close() }
    let (player, watcher) = (c.player, c.watcher)
    #expect(watcher.hollerShown, "HOLLER until the first refusal: the pitch gives no signal before")
    watcher.shout(.phrase("TOK!"))
    try await soon { watcher.crowdRefused }
    #expect(!watcher.hollerShown && !watcher.mayHoller)
    #expect(watcher.moment == nil)
    #expect(watcher.popsShown, "it still sees the hollers")
    try await Task.sleep(for: .milliseconds(60))
    #expect(player.crowd.isEmpty)
    // nothing more is sent this visit
    watcher.shout(.phrase("NICE!"))
    #expect(c.watcherCasts.count == 1)
  }

  /// A revision 2 watcher (as the App Store 2.0 app joins) has no HOLLER and sends nothing.
  @Test func aRevision2WatcherHasNoHoller() async throws {
    let c = try await Crowd(crowdShout: true, rev2Watcher: true)
    defer { c.close() }
    let watcher = c.watcher
    #expect(watcher.pitch.joinedRevision == 2)
    #expect(!watcher.mayHoller && !watcher.hollerShown)
    watcher.shout(.phrase("HOLY COW!"))
    #expect(!watcher.controller.shout(.phrase("HOLY COW!"), now: OnlinePitch.now() + 60_000))
    #expect(!watcher.pitch.cast(Holler.Piece.phrase("HOLY COW!").payload.json, all: true))
    try await Task.sleep(for: .milliseconds(60))
    #expect(c.watcherCasts.isEmpty)
    #expect(c.player.crowd.isEmpty && watcher.crowd.isEmpty)
  }
}

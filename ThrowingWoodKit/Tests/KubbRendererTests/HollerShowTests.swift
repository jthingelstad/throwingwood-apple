import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

// HOLLER on the online screen against the in-process pitch server: what arrives is drawn
// only when it is on the list, a phrase as words and an emoji as an emoji.

@MainActor private final class TestID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

@MainActor private func soon(_ test: () -> Bool) async throws {
  for _ in 0..<3000 {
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

@Suite @MainActor struct HollerShowTests {
  private func pair(_ tag: String) async throws -> (FakePitch, PitchController, OnlinePitch) {
    let fake = FakePitch()
    let host = try PitchController(
      pitch: PitchClient(
        url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
        store: TestID("Host_Member"), timing: quick(), factory: fake.factory),
      engines: EngineShelf(appVersion: "0.0-test"))
    host.connect()
    try await host.pitch.ready()
    let online = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: false,
      name: "Brave Birch", appVersion: "0.0-test", store: TestID("Guest_Member"), timing: quick(),
      defaults: UserDefaults(suiteName: "holler-\(tag)-\(UUID().uuidString)")!, factory: fake.factory)
    online.connect()
    try await soon { host.pitch.members.count == 2 && online.stage == .lobby }
    return (fake, host, online)
  }

  /// In the lobby a holler shows on its sender's row (the web's Hollers board, frame 6):
  /// only the list's, a retired word too, and never off the list.
  @Test func onlyTheListIsDrawnOnItsSendersRow() async throws {
    let (fake, host, online) = try await pair("lobby")
    defer { host.close(); online.close(); _ = fake }
    let hostID = try #require(host.pitch.you)

    // nothing off the list reaches the screen, however it is written
    for d in [
      #"{"t":"shout","w":"Typed by a player"}"#, #"{"t":"shout","e":"🐐"}"#,
      #"{"t":"shout","w":"🔥"}"#, #"{"t":"shout","e":"NICE!"}"#, #"{"t":"shout"}"#,
    ] {
      #expect(host.pitch.cast(JSONText(d), all: true))
    }
    try await Task.sleep(for: .milliseconds(60))
    #expect(online.lobbyHoller(hostID) == nil)
    // a retired word an older app still sends is shown
    #expect(host.pitch.cast(Holler.Piece.phrase("KNOCKERHEAD!").payload.json, all: true))
    try await soon { online.lobbyHoller(hostID) == "KNOCKERHEAD!" }
    #expect(host.pitch.cast(Holler.Piece.phrase("READY!").payload.json, all: true))
    try await soon { online.lobbyHoller(hostID) == "READY!" }
    // for 4 s
    let now = Int(Date().timeIntervalSince1970 * 1000)
    #expect(online.lobbyHoller(hostID, now: now + OnlinePitch.lobbyHollerMs + 10) == nil)
    #expect(online.pops.isEmpty, "the lobby pops nothing")

    // its own shows on its own row at once
    online.shout(.phrase("HANG ON"))
    #expect(online.lobbyHoller(try #require(online.pitch.you)) == "HANG ON")
    // a retired word is never sent
    #expect(!online.controller.shout(.phrase("SHORT PORCH!"), now: now + 10_000))
  }

  /// MUTE HOLLERS: that member's hollers stop on this screen, for this visit; never this
  /// device's own. Hollers off: nothing shows.
  @Test func mutedAndOffShowNothing() async throws {
    let (fake, host, online) = try await pair("mute")
    defer { host.close(); online.close(); _ = fake }
    let hostID = try #require(host.pitch.you)
    #expect(host.pitch.cast(Holler.Piece.phrase("READY!").payload.json, all: true))
    try await soon { online.lobbyHoller(hostID) == "READY!" }
    online.mute(hostID, true)
    #expect(online.isMuted(hostID))
    #expect(online.lobbyHoller(hostID) == nil, "what it said goes")
    #expect(host.pitch.cast(Holler.Piece.phrase("ONE MORE?").payload.json, all: true))
    try await Task.sleep(for: .milliseconds(60))
    #expect(online.lobbyHoller(hostID) == nil)
    online.mute(try #require(online.pitch.you), true)
    #expect(online.muted == [hostID], "never its own")
    online.mute(hostID, false)
    #expect(host.pitch.cast(Holler.Piece.phrase("GOOD GAME!").payload.json, all: true))
    try await soon { online.lobbyHoller(hostID) == "GOOD GAME!" }

    online.hollersOn = false
    #expect(online.lobbyHoller(hostID) == nil)
    #expect(host.pitch.cast(Holler.Piece.phrase("HANG ON").payload.json, all: true))
    try await Task.sleep(for: .milliseconds(60))
    #expect(online.lobbyHoller(hostID) == nil)
    online.shout(.phrase("READY!"))
    #expect(online.lobbyHoller(try #require(online.pitch.you)) == nil, "nothing is sent with hollers off")
  }

  /// In a match a holler pops at the top with its sender's name, four at most, for 2.6 s.
  @Test func aMatchPopsAtTheTop() async throws {
    let (fake, host, online) = try await pair("pops")
    defer { host.close(); online.close(); _ = fake }
    online.stage = .match
    let now = 1_000_000
    online.showShout(.emoji("🪵"), from: host.pitch.you, now: now)
    #expect(online.pops.map(\.piece) == [.emoji("🪵")])
    #expect(online.pops[0].spoken.hasSuffix(": Wood"))
    for (i, w) in ["NICE!", "TOK!", "OOH!", "WATCH THIS"].enumerated() {
      online.showShout(.phrase(w), from: host.pitch.you, now: now + 100 * (i + 1))
    }
    #expect(online.pops.map(\.piece.text) == ["NICE!", "TOK!", "OOH!", "WATCH THIS"], "four at most")
    #expect(Set(online.pops.map(\.id)).count == 4)
    online.hollerFrame(now: now + 100 + OnlinePitch.popMs)
    #expect(online.pops.map(\.piece.text) == ["TOK!", "OOH!", "WATCH THIS"], "each goes after 2.6 s")
    online.hollerFrame(now: now + 1000 + OnlinePitch.popMs)
    #expect(online.pops.isEmpty)
  }

  /// A watcher sees the hollers popped, though it has no HOLLER, sheet or moment row
  /// (Codex on #230).
  @Test func aWatcherSeesThePops() async throws {
    let (fake, host, online) = try await pair("watch")
    defer { host.close(); online.close() }
    let watcher = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)).observing(true), create: false,
      name: "Salty Moss", appVersion: "0.0-test", store: TestID("Watch_Member"), timing: quick(),
      defaults: UserDefaults(suiteName: "holler-watch-\(UUID().uuidString)")!, factory: fake.factory)
    defer { watcher.close() }
    watcher.connect()
    try await soon { watcher.observing && watcher.stage != .connecting }
    watcher.stage = .match
    #expect(!watcher.hollerShown && watcher.popsShown)
    watcher.showShout(.phrase("NICE!"), from: host.pitch.you, now: 1_000_000)
    #expect(watcher.pops.map(\.piece.text) == ["NICE!"])
    _ = online
  }

  /// Quiet while this device aims: another's holler waits and shows once the throw is let
  /// go; its own shows at once; a throw that lands offers the moment row.
  @Test func quietWhileAimingAndTheMomentRow() async throws {
    let (fake, host, online) = try await pair("aim")
    defer { host.close(); online.close(); _ = fake }
    try await host.joinTeam("A")
    _ = try await host.reduce("setOptions", fields: [("options", .object([("raising", .string("auto"))]))])
    try await online.team("B")
    try await soon { online.players("B").count == 1 }
    let start = JSONText(#"{"year":2026,"month":11,"day":22,"hour":12,"min":0,"utcOffset":-360}"#)
    #expect(try await host.start(seed: 4242, at: start))
    try await soon { online.stage == .match && online.controller.state == .match }
    online.facesOn = true

    var offers: [MomentOffer] = []
    for _ in 0..<6 where !online.controller.mayAct {
      if host.mayAct, let a = try honestThrow(host) {
        #expect(try await host.take(a))
        try await soon { host.outstanding.isEmpty && online.controller.sequence == host.sequence }
      }
      for _ in 0..<600 where online.board.playing || online.board.raiseShowing {
        try online.tick(1.0 / 20)
        if let m = online.moment, offers.last != m { offers.append(m) }
      }
      try online.tick(1.0 / 60)
      if let m = online.moment, offers.last != m { offers.append(m) }
    }
    for _ in 0..<600 where !online.board.canAim {
      online.board.dismissHandoff()
      try online.tick(1.0 / 60)
      await Task.yield()
    }
    try #require(online.board.canAim && online.controller.mayAct, "the phone's turn")
    try online.tick(1.0 / 60)
    #expect(online.aiming)
    #expect(online.moment == nil, "no moment row while this device aims")
    #expect(!offers.isEmpty, "the host threw first: its throws offered the row")
    // the host's throws landed on the phone's screen offered the row, as the web words it
    let hostName = try #require(online.controller.nameOf(host.pitch.you)).uppercased()
    for m in offers {
      #expect(m.kicker.hasPrefix(hostName), "\(m.kicker) names who threw it (Codex on #230)")
      #expect(m.items == Holler.moment(m.kind))
      #expect(m.face == .guest, "the thrower's face before the kicker (a guest's grey mark)")
      #expect(m.kicker.hasSuffix(try #require(Holler.momentWords[m.kind])))
    }

    // another's holler waits; its own shows at once
    #expect(host.pitch.cast(Holler.Piece.phrase("NO PRESSURE").payload.json, all: true))
    try await soon { online.controller.lastCast?.text.contains("NO PRESSURE") == true }
    try online.tick(1.0 / 60)
    #expect(online.aiming)
    #expect(online.pops.isEmpty, "held while aiming")
    online.shout(.emoji("🔥"))
    #expect(online.pops.map(\.piece) == [.emoji("🔥")])

    // the throw let go: what waited is shown
    let dial = online.board.dial
    let back = (try #require(dial.powerLo) + #require(dial.powerHi)) / 2
    let stop = (try #require(dial.releaseLo) + #require(dial.releaseHi)) / 2
    let contact = try #require(online.board.beginMeterInput())
    try #require(try online.applyTimedThrow(back: back, stop: stop, contact: contact))
    try online.tick(1.0 / 60)
    #expect(!online.aiming)
    #expect(online.pops.map(\.piece).contains(.phrase("NO PRESSURE")))
  }
}

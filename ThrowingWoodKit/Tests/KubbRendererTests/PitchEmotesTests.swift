import CoreGraphics
import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

// Emotes on a pitch (3.0; the web's src/net/pitch.js "emotes" and its emotes tests) on the
// in-process pitch server (Pitch/FakePitch.swift, PROTOCOL.md section 5 "emote"): a
// signed-in player and watcher send them, each plays at its place with the sender's name,
// this device's own at once with no echo; a refusal for one the card does not own renews
// the card and joins again; emotes off asks for none.

@MainActor private final class EmoteID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

/// Waits for `test`; with a match's clock, moves it 1 ms a look (5 s at most, inside every
/// emote window the tests rely on), so its retries run without the host's time.
@MainActor private func soon(_ clock: ManualClock? = nil, _ test: () -> Bool) async throws {
  for _ in 0..<5000 {
    if test() { return }
    if let clock { await clock.advance(by: .milliseconds(1)) }
    try await Task.sleep(for: .milliseconds(clock == nil ? 2 : 1))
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

/// A store on the fixture's catalog, never the site's.
@MainActor private func fixtureStore() -> EmoteStore {
  let dir = FileManager.default.temporaryDirectory.appending(path: "pitch-emotes-\(UUID().uuidString)")
  let json = Data(EmoteFixture.json().utf8)
  let url = EmoteFixture.url
  return EmoteStore(
    url: url, folder: dir.appending(path: "art"), kept: dir.appending(path: "kept.json"),
    fetch: { asked, _ in
      guard asked == url else { throw PitchError("network") }
      return json
    })
}

@Suite @MainActor struct PitchEmotesTests {
  /// A match under way: the host (Team A, a bare client with a card), a signed-in player
  /// on Team B and a signed-in watcher, both screens with emotes shown.
  @MainActor private final class Match {
    let fake = FakePitch()
    let host: PitchController
    let player: OnlinePitch
    let watcher: OnlinePitch
    /// The player's and watcher's time (the 10 s card guard, the emote windows): it moves
    /// only as the match's waits move it, so the main actor's load cannot stretch it.
    let clock = ManualClock()
    let store = fixtureStore()
    /// Cards renewed, and the account's emotes read.
    @MainActor final class Counts {
      var renewed = 0
      var asked = 0
    }
    let counts = Counts()
    var renewed: Int { counts.renewed }
    var asked: Int { counts.asked }

    init() async throws {
      let client = try PitchClient(
        url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
        store: EmoteID("Host_Member"), timing: quick(), factory: fake.factory)
      client.speaksCards = true
      client.card = { "tw1.Mighty Maple.day.SE" }
      client.emotes = { true }
      host = try PitchController(pitch: client, engines: EngineShelf(appVersion: "0.0-test"))
      host.connect()
      try await host.pitch.ready()
      #expect(try await host.prepareLobby(options: [:]))
      try await host.joinTeam("A")
      _ = try await host.reduce(
        "setOptions", fields: [("options", .object([("raising", .string("auto")), ("togo", .string("off"))]))])
      _ = await store.load()
      let counts = counts
      player = try OnlinePitch(
        url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: false,
        name: "Happy Hazel", appVersion: "0.0-test", store: EmoteID("Player_Member"), timing: quick(),
        defaults: UserDefaults(suiteName: "emotes-p-\(UUID().uuidString)")!, factory: fake.factory,
        cards: PitchCards(
          current: { "tw1.Happy Hazel.night.US" },
          renew: {
            counts.renewed += 1
            return "tw1.Happy Hazel.night.US"
          }), clock: clock)
      watcher = try OnlinePitch(
        url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)).observing(true),
        create: false, name: "Lively Linden", appVersion: "0.0-test", store: EmoteID("Phone_Member"),
        observerStore: EmoteID("Watch_Member"), timing: quick(),
        defaults: UserDefaults(suiteName: "emotes-w-\(UUID().uuidString)")!, factory: fake.factory,
        cards: PitchCards(current: { "tw1.Lively Linden.day.NO" }, renew: { nil }), clock: clock)
      for p in [player, watcher] {
        p.emotes.store = store
        p.emotes.loadMine = {
          counts.asked += 1
          return MyEmotes(owned: [], fav: ["ready", "my-bad"])
        }
        p.emotes.turn(true)
      }
      player.connect()
      try await soon(clock) { [player] in player.stage == .lobby }
      try await player.team("B")
      try await soon(clock) { [host] in host.pitch.members.count == 2 }
      let start = JSONText(#"{"year":2026,"month":12,"day":14,"hour":12,"min":0,"utcOffset":-360}"#)
      #expect(try await host.start(seed: 1414, at: start))
      try await soon(clock) { [host, player] in host.state == .match && player.stage == .match }
      watcher.connect()
      for _ in 0..<20_000 where watcher.stage != .match || watcher.controller.state != .match {
        _ = try watcher.tick(1.0 / 60)
        await Task.yield()
      }
      try #require(watcher.stage == .match)
      try await soon(clock) { [player, watcher] in
        player.pitch.members.count == 3 && player.pitch.cardStatus?.taken == true
          && watcher.pitch.cardStatus?.taken == true
      }
    }

    func close() {
      watcher.close()
      player.close()
      host.close()
    }

    func joins(_ member: String) -> [JSONNode] { fake.links(of: member).flatMap { $0.sent("join") } }
  }

  @Test func anEmotePlaysAtItsPlaceWithTheSendersName() async throws {
    let m = try await Match()
    defer { m.close() }
    let (player, watcher) = (m.player, m.watcher)
    #expect(m.joins("Player_Member").last?["emotes"]?.int == 1)
    #expect(m.joins("Watch_Member").last?["emotes"]?.int == 1)
    #expect(player.emotes.may && watcher.emotes.may, "a signed-in player and watcher, in a match")
    try await soon(m.clock) { player.emotes.mine != nil }
    #expect(player.emotes.picker == ["ready", "my-bad"])

    // this device's own plays at once, near, with no name; the next waits 2 s
    let now = m.clock.ms
    #expect(player.emotes.send("ready", now: now))
    #expect(player.emotes.places[.near]?.id == "ready" && player.emotes.places[.near]?.tag == nil)
    #expect(player.emotes.resting(now + 1999) && !player.emotes.resting(now + 2000))
    #expect(!player.emotes.send("my-bad", now: now + 500))
    // the watcher sees it on Team B's place, by name
    try await soon(m.clock) { watcher.emotes.places.values.contains { $0.id == "ready" } }
    let place = EmotePlace.of("B", near: watcher.emotes.nearSide)
    #expect(watcher.emotes.places[place]?.id == "ready")
    let name = watcher.controller.nameOf("Player_Member")
    #expect(watcher.emotes.places[place]?.tag == name.uppercased() && !name.isEmpty)

    // the host's (Team A) plays far on the player's screen
    #expect(m.host.pitch.sendEmote("heartwood"))
    try await soon(m.clock) { player.emotes.places[.far]?.id == "heartwood" }
    #expect(player.emotes.places[.far]?.tag == m.host.nameOf("Host_Member").uppercased())
    // the watcher's in the crowd
    #expect(watcher.emotes.send("my-bad"))
    try await soon(m.clock) { player.emotes.places[.crowd]?.id == "my-bad" }
    #expect(player.emotes.places[.crowd]?.tag?.hasPrefix("CROWD · ") == true)
    #expect(watcher.emotes.places[.crowd]?.tag == nil, "its own, with no name")
    // it enters from the screen's side the watcher's id gives (the web's crowdSide)
    #expect(player.emotes.places[.crowd]?.side == CrowdSide.of("Watch_Member"))
    #expect(watcher.emotes.places[.crowd]?.side == CrowdSide.of("Watch_Member"))
    // and the Watching row has the watcher: on the player's screen, and as you on its own
    _ = try player.tick(1.0 / 60)
    _ = try watcher.tick(1.0 / 60)
    #expect(player.matchWatchers.map(\.id) == ["Watch_Member"] && player.matchWatchers.first?.you == false)
    #expect(watcher.matchWatchers.map(\.id) == ["Watch_Member"] && watcher.matchWatchers.first?.you == true)

    // one the catalog does not know is dropped
    let before = player.emotes.places
    player.emotes.heard(from: "Host_Member", id: "not-in-it")
    #expect(player.emotes.places == before)
    // a newer one at a place replaces the one before
    let old = try #require(player.emotes.places[.far]?.serial)
    player.emotes.heard(from: "Host_Member", id: "crown-tip")
    #expect(player.emotes.places[.far]?.id == "crown-tip" && player.emotes.places[.far]!.serial > old)
    // each goes when its time is up, from when its animation started
    let shown = try #require(player.emotes.places[.far])
    player.emotes.animated(.far, serial: shown.serial, now: m.clock.ms + 1000)
    player.emotes.frame(now: shown.until + 1)
    #expect(player.emotes.places[.far] != nil, "it began late, so it plays its whole time")
    player.emotes.frame(now: m.clock.ms + 60_000)
    #expect(player.emotes.places.isEmpty)
  }

  @Test func turnedOffItAsksForNoneAndShowsNone() async throws {
    let m = try await Match()
    defer { m.close() }
    let player = m.player
    let joins = m.joins("Player_Member").count
    player.emotes.send("ready")
    #expect(!player.emotes.places.isEmpty)
    player.emotes.turn(false)
    #expect(player.emotes.places.isEmpty && !player.emotes.may && !player.emotes.buttonShown)
    try await soon(m.clock) { m.joins("Player_Member").count > joins && player.pitch.isJoined }
    #expect(m.joins("Player_Member").last?["emotes"] == nil)
    #expect(!player.emotes.send("ready", now: m.clock.ms + 10_000))
    // the pitch sends it none
    #expect(m.host.pitch.sendEmote("heartwood"))
    #expect(m.watcher.emotes.send("my-bad"))
    try await soon(m.clock) { m.watcher.emotes.places[.crowd] != nil }
    try await Task.sleep(for: .milliseconds(60))
    #expect(player.emotes.places.isEmpty)
  }

  @Test func oneTheCardDoesNotOwnRenewsTheCardAndJoinsAgain() async throws {
    let m = try await Match()
    defer { m.close() }
    let player = m.player
    let joins = m.joins("Player_Member").count
    try await soon(m.clock) { m.asked >= 2 }
    let asked = m.asked
    // the pitch refuses it: a new card, joined again, the account's emotes read again
    #expect(player.emotes.send("on-fire"))
    try await soon(m.clock) { m.renewed == 1 && m.joins("Player_Member").count > joins && player.pitch.isJoined }
    try await soon(m.clock) { m.asked > asked }
    #expect(m.joins("Player_Member").last?["emotes"]?.int == 1)
    // bought since: the new card owns it, and it goes
    m.fake.emoteOwns = { _, id in id == "on-fire" }
    #expect(player.emotes.send("on-fire", now: m.clock.ms + 3000))
    try await soon(m.clock) { m.watcher.emotes.places.values.contains { $0.id == "on-fire" } }
    // a second refusal within 10 s asks for no card
    m.fake.emoteOwns = { _, _ in false }
    #expect(player.emotes.send("on-fire", now: m.clock.ms + 6000))
    try await Task.sleep(for: .milliseconds(80))
    #expect(m.renewed == 1)
    // a purchase always does
    player.emotes.bought()
    try await soon(m.clock) { m.renewed == 2 }
  }

  @Test func onlyTheNewestAnswerCountsAndSavedFavoritesReachThePicker() async throws {
    let emotes = PitchEmotes()
    emotes.store = fixtureStore()
    var calls = 0
    emotes.loadMine = {
      calls += 1
      if calls == 2 {
        try await Task.sleep(for: .milliseconds(120))
        return MyEmotes(fav: ["heartwood"])
      }
      return MyEmotes(fav: calls == 1 ? ["ready"] : ["my-bad"])
    }
    emotes.turn(true)
    try await soon { emotes.mine?.fav == ["ready"] }
    // signed in as another: dropped at once, and the slower answer to the older ask loses
    emotes.accountChanged()
    #expect(emotes.mine == nil)
    emotes.accountChanged()
    try await soon { emotes.mine?.fav == ["my-bad"] }
    try await Task.sleep(for: .milliseconds(200))
    #expect(emotes.mine?.fav == ["my-bad"])
    // favorites saved in the shop: the picker takes them
    emotes.favSaved(MyEmotes(fav: ["crown-tip", "ready"]))
    _ = await emotes.store.load()
    #expect(emotes.picker == ["crown-tip", "ready"])
    // a read still out when the shop's save lands never undoes it
    emotes.loadMine = {
      try await Task.sleep(for: .milliseconds(80))
      return MyEmotes(fav: ["heartwood"])
    }
    emotes.accountChanged()
    emotes.favSaved(MyEmotes(fav: ["pitch-wave"]))
    try await Task.sleep(for: .milliseconds(200))
    #expect(emotes.mine?.fav == ["pitch-wave"])
    // a failed read keeps the free eight
    emotes.loadMine = { throw PitchError("network") }
    emotes.accountChanged()
    try await Task.sleep(for: .milliseconds(40))
    #expect(emotes.mine == nil && emotes.picker == EmoteFixture.free)
    // no pitch: nothing may be sent, nothing heard plays
    #expect(!emotes.may && !emotes.send("ready"))
    emotes.heard(from: "Someone", id: "ready")
    #expect(emotes.places.isEmpty)
  }

  /// Nearly anytime (Jamie, 2026-12-14): the button stays while this device aims, and an
  /// emote sent mid-aim touches nothing of the throw. The pull already started keeps its
  /// contact, the need and the match's actions are as they were, and the throw then goes
  /// as if no emote had been sent.
  @Test func theButtonStaysThroughTheAimAndNeverTouchesTheThrow() async throws {
    let m = try await Match()
    defer { m.close() }
    let (host, player) = (m.host, m.player)
    for _ in 0..<6 where !player.controller.mayAct {
      if host.mayAct, let a = try honestThrow(host) {
        #expect(try await host.take(a))
        try await soon(m.clock) { host.outstanding.isEmpty && player.controller.sequence == host.sequence }
      }
      for _ in 0..<600 where player.board.playing || player.board.raiseShowing { try player.tick(1.0 / 20) }
      try player.tick(1.0 / 60)
    }
    for _ in 0..<600 where !player.board.canAim {
      player.board.dismissHandoff()
      try player.tick(1.0 / 60)
      await Task.yield()
    }
    try #require(player.board.canAim && player.controller.mayAct, "the player's turn")
    try player.tick(1.0 / 60)
    #expect(player.aiming)
    #expect(player.emotes.may && player.emotes.buttonShown, "the button stays while this device aims")

    // a pull under way, then an emote from the picker
    let need = player.board.need?.kind
    let sequence = player.controller.sequence
    let contact = try #require(player.board.beginMeterInput())
    #expect(player.emotes.send("ready"))
    #expect(player.emotes.places[.near]?.id == "ready")
    try player.tick(1.0 / 60)
    #expect(player.board.isMeterContact(contact), "the pull is still the player's")
    #expect(player.board.need?.kind == need && player.board.canAim && player.controller.sequence == sequence && player.aiming)
    #expect(host.sequence == sequence, "nothing of the match went to the pitch")
    try await soon(m.clock) { m.watcher.emotes.places.values.contains { $0.id == "ready" } }

    // the throw goes as it would have
    let dial = player.board.dial
    let back = (try #require(dial.powerLo) + #require(dial.powerHi)) / 2
    let stop = (try #require(dial.releaseLo) + #require(dial.releaseHi)) / 2
    try #require(try player.applyTimedThrow(back: back, stop: stop, contact: contact))
    try player.tick(1.0 / 60)
    #expect(!player.aiming)
  }

  /// A pitch shows and takes emotes through its match, the end card with it, and none in
  /// the lobby (the web's: the lobby's card covers the pitch).
  @Test func aPitchTakesThemThroughTheMatchAndItsEndNotTheLobby() async throws {
    #expect(PitchEmotes.sends(.match))
    for stage: OnlinePitch.Stage in [.lobby, .connecting, .reconnecting, .unreachable, .kicked] {
      #expect(!PitchEmotes.sends(stage))
    }
    let m = try await Match()
    defer { m.close() }
    let player = m.player
    player.emotes.heard(from: "Host_Member", id: "ready")
    #expect(player.emotes.places[.far]?.id == "ready")
    // back to the lobby: what plays goes, nothing heard plays, nothing may be sent
    player.stage = .lobby
    player.emotes.frame(now: m.clock.ms)
    #expect(player.emotes.places.isEmpty)
    player.emotes.heard(from: "Host_Member", id: "my-bad")
    #expect(player.emotes.places.isEmpty && !player.emotes.may)
  }

  /// A match on this device alone (solo against bots, a Backyard game, practice): a
  /// signed-in player has the button, an emote plays here at once (at their place, or
  /// the crowd's while they only watch) with no name, rests 2 s, is never sent, and goes
  /// when its time is up; away from the match, what plays goes.
  @Test func aMatchOnThisDeviceAloneShowsThemHereOnly() async throws {
    let emotes = PitchEmotes()
    emotes.store = fixtureStore()
    _ = await emotes.store.load()
    @MainActor final class Account { var signedIn = true, asked = 0, chosen = ["my-bad"] }
    let account = Account()
    emotes.signedIn = { account.signedIn }
    emotes.loadMine = {
      account.asked += 1
      return MyEmotes(owned: [], fav: account.chosen)
    }
    emotes.turn(true)
    try await soon { emotes.mine != nil }
    #expect(account.asked == 1 && emotes.picker == ["my-bad"])
    #expect(!emotes.may, "no match on the screen")
    // chosen on another device since: the match starting here takes them
    account.chosen = ["ready", "my-bad"]
    emotes.local = .near
    #expect(emotes.picker == ["my-bad"], "the old ones until the account answers")
    try await soon { emotes.picker == ["ready", "my-bad"] }
    #expect(account.asked == 2)
    #expect(emotes.may && emotes.buttonShown)
    account.signedIn = false
    #expect(!emotes.may, "a guest has no button")
    #expect(!emotes.send("ready"))
    account.signedIn = true

    let now = OnlinePitch.now()
    #expect(emotes.send("ready", now: now))
    #expect(emotes.places[.near]?.id == "ready" && emotes.places[.near]?.tag == nil)
    #expect(emotes.resting(now + 1999) && !emotes.resting(now + 2000))
    #expect(!emotes.send("my-bad", now: now + 500), "the 2 s rest")
    #expect(!emotes.send("not-in-it", now: now + 3000), "one the catalog does not know")
    // nobody else is here: a bot never answers, nothing is heard
    emotes.heard(from: "Bot", id: "my-bad")
    #expect(emotes.places.count == 1)
    // it goes when its time is up, with no pitch's frames to end it
    try await soon { emotes.places.isEmpty }

    // watching only: the crowd's place
    emotes.local = .crowd
    #expect(emotes.send("my-bad", now: OnlinePitch.now() + 5000))
    #expect(emotes.places[.crowd]?.id == "my-bad" && emotes.places[.near] == nil)
    // the match left: what plays goes, and nothing may be sent
    emotes.local = nil
    #expect(emotes.places.isEmpty && !emotes.may)
    // favorites saved in the shop (while on a pitch or not) reach this picker too, and a
    // purchase with no pitch's card to renew asks for the account's emotes again (Codex
    // on #287)
    emotes.favSaved(MyEmotes(owned: [], fav: ["my-bad"]))
    #expect(emotes.picker == ["my-bad"])
    emotes.bought()
    try await soon { account.asked == 3 }
    try await soon { emotes.picker == ["ready", "my-bad"] }
    // emotes off: none
    emotes.local = .near
    emotes.turn(false)
    #expect(!emotes.may && !emotes.send("ready", now: OnlinePitch.now() + 10_000))
  }

  @Test func anAnimationPlaysOnceAndStops() async throws {
    let data = EmoteFixture.apng(frames: 4)
    #expect(EmoteAnimation.frameCount(data) == 4)
    #expect(EmoteAnimation.frameCount(Data("no".utf8)) == 0)
    let a = EmoteAnimation()
    var got: [CGImage] = []
    #expect(a.play(data) { got.append($0) })
    try await soon { got.count == 4 }
    try await Task.sleep(for: .milliseconds(200))
    #expect(got.count == 4, "once")
    // a newer one stops the one before at its next frame
    var first = 0
    var second = 0
    #expect(a.play(EmoteFixture.apng(frames: 24)) { _ in first += 1 })
    try await soon { first >= 1 }
    #expect(a.play(data) { _ in second += 1 })
    try await soon { second == 4 }
    try await Task.sleep(for: .milliseconds(200))
    #expect(first < 24)
    #expect(!EmoteAnimation().play(Data("no".utf8)) { _ in })
  }
}

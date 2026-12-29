import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

private struct TestID: MemberIDStore {
  let id: String
  func load() -> String? { id }
  func save(_ id: String) {}
}

/// A pitch is where people play, not what: one connection and one lobby, and the host picks
/// the game between matches with nobody leaving (Jamie, 2026-12-27; PROTOCOL.md 4f).
@Suite(.tags(.everyChange)) @MainActor struct AnyGamePitchTests {
  private let at = JSONText(#"{"year":2026,"month":12,"day":28,"hour":12,"min":0,"utcOffset":-360}"#)

  private func phone(_ fake: FakePitch, _ id: String, _ name: String, create: Bool = false, any: Bool = true, watching: Bool = false) throws -> OnlinePitch {
    var timing = PitchClient.Timing()
    timing.answer = .seconds(900)
    let phone = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)).observing(watching), create: create,
      name: name, appVersion: "0.0-test", store: TestID(id: id), observerStore: TestID(id: id), timing: timing,
      defaults: UserDefaults(suiteName: "any-\(UUID().uuidString)")!, factory: fake.factory, playsAny: any,
      cards: PitchCards(current: { nil }, renew: { nil }, ready: { nil }, elsewhere: { false }))
    phone.onMove = { _ in }
    phone.connect()
    return phone
  }
  private func soon(_ test: () -> Bool, line: Int = #line) async throws {
    for _ in 0..<3000 {
      if test() { return }
      try await Task.sleep(for: .milliseconds(2))
    }
    throw PitchError("test-timeout at line \(line)")
  }

  @Test func theHostPicksTheGameAndNobodyLeaves() async throws {
    let fake = FakePitch()
    let host = try phone(fake, "Host_Member", "Plucky Pine", create: true)
    defer { host.close() }
    try await soon { host.stage == .lobby && host.isHost && !host.optionRows.isEmpty }
    let guest = try phone(fake, "Guest_Member", "Brave Birch")
    defer { guest.close() }
    try await soon { guest.stage == .lobby && host.members.count == 2 }
    try await host.team("A")
    try await guest.team("B")
    try await soon { host.players("B").count == 1 && guest.players("A").count == 1 }
    #expect(await host.stayers(to: "power") == [])

    try await host.playNext(try #require(PitchGame("power")))
    try await soon { guest.pitch.plays.id == "power" }
    #expect(guest.stage == .lobby)
    #expect(guest.players("A").count == 1 && guest.players("B").count == 1)
    #expect(await host.stayers(to: "kubb") == [])

    try #require(try await host.start(seed: 7, at: at))
    try await soon { host.stage == .match && guest.stage == .match }
    // the mode's own screen plays the match on the pitch the app is on, and gives it back
    let room = try BaseballPitch(online: guest, accountID: nil, lag: 0, defaults: .standard, adopted: true)
    room.hand.followPitch()
    #expect(room.hand.current?.mode == .power)
    room.close()
    #expect(guest.pitch.status == .open)
    #expect(guest.stage == .match)
    // never while a match is on
    #expect(!host.mayMove)
    await #expect(throws: PitchError.self) { try await host.playNext(.kubb) }

    try await soon { host.controller.mayAct || guest.controller.mayAct }
    let quits = host.controller.mayAct ? host : guest
    try quits.act(JSONText(quits.board.stamped(#"{"type":"resign","side":"\#(quits === host ? "A" : "B")"}"#)))
    try await soon { host.board.need?.kind == "over" && guest.board.need?.kind == "over" && host.mayMove }

    // from the end card: out of the match and on to another game in one write
    let writes = fake.v
    try await host.playNext(try #require(PitchGame("many")))
    try await soon { guest.stage == .lobby && guest.pitch.plays.isMany }
    #expect(fake.v == writes + 1)
    // within a mode the first game is named, or the engine would keep this one
    try await host.playNext(try #require(PitchGame("speed")))
    try await soon { guest.pitch.plays.id == "speed" }
    try await host.playNext(.kubb)
    try await soon { guest.pitch.variant == nil && host.pitch.variant == nil }
    #expect(guest.members.count == 2 && guest.players("B").first?.member?.you == true)
    // Kubb comes back in the host's own scene, never the place of the mode before it
    #expect(host.lobbyScene == "day" && guest.lobbyScene == "day")
    try await host.playScene("night")
    try await host.playNext(try #require(PitchGame("power")))
    try await host.playNext(.kubb)
    try await soon { guest.pitch.variant == nil && guest.lobbyScene == "night" }
  }

  /// Every game has the one lobby: its options, its seats and, in a race, one list of lanes.
  /// Someone watching the lobby is on its list while they are there, and off it once gone.
  @Test func aWatcherWhoLeftIsNotListed() async throws {
    let fake = FakePitch()
    let host = try phone(fake, "Host_Member", "Plucky Pine", create: true)
    defer { host.close() }
    try await soon { host.stage == .lobby && host.isHost }
    let guest = try phone(fake, "Guest_Member", "Brave Birch")
    defer { guest.close() }
    try await soon { host.lobbyWatchers.contains { $0.name == "Brave Birch" } }
    fake.members["Guest_Member"]?.link?.drop()
    try await soon { !host.lobbyWatchers.contains { $0.name == "Brave Birch" } }
  }

  /// A match started from here has both sides throw to go on one count, in Kubb and in a mode.
  @Test func theThrowToGoIsCountedForBoth() async throws {
    for game in ["kubb", "baseball"] {
      let fake = FakePitch()
      let host = try phone(fake, "Host_Member", "Plucky Pine", create: true)
      defer { host.close() }
      try await soon { host.stage == .lobby && host.isHost && !host.optionRows.isEmpty }
      let guest = try phone(fake, "Guest_Member", "Brave Birch")
      defer { guest.close() }
      try await soon { guest.stage == .lobby && host.members.count == 2 }
      try await host.team("A")
      try await guest.team("B")
      try await soon { host.players("B").count == 1 && guest.players("A").count == 1 }
      if game != "kubb" {
        try await host.playNext(try #require(PitchGame(game)))
        try await soon { guest.pitch.plays.id == game }
      }
      try #require(try await host.start(seed: 7, at: at))
      try await soon { host.stage == .match && guest.stage == .match }
      #expect(host.board.need?.kind == "togo" && host.board.togoCounts, Comment(rawValue: game))
      #expect(guest.board.togoCounts, Comment(rawValue: game))
    }
  }

  /// Both miss the throw to go and it is thrown again. The round before says nothing about the
  /// new one: whoever missed first may throw, and the old GO is not theirs to miss (reviews of
  /// 4.3.4: a next swing let go by was not sent, and one was missed before its count began).
  @Test(arguments: [false, true]) func theThrowToGoIsThrownAgain(otherAway: Bool) async throws {
    let fake = FakePitch()
    let host = try phone(fake, "Host_Member", "Plucky Pine", create: true)
    defer { host.close() }
    try await soon { host.stage == .lobby && host.isHost && !host.optionRows.isEmpty }
    let guest = try phone(fake, "Guest_Member", "Brave Birch")
    defer { guest.close() }
    try await soon { guest.stage == .lobby && host.members.count == 2 }
    try await host.team("A")
    try await guest.team("B")
    try await soon { host.players("B").count == 1 && guest.players("A").count == 1 }
    try #require(try await host.start(seed: 7, at: at))
    try await soon { host.stage == .match && guest.stage == .match }
    try await soon { host.controller.togoCount?.at != nil && guest.controller.togoCount?.at != nil }
    let miss = { (side: String) in JSONText(#"{"type":"togoMiss","side":"\#(side)","round":1}"#) }
    let first = otherAway ? guest : host, then = otherAway ? host : guest
    first.controller.submit(miss(otherAway ? "B" : "A")) { _ in }
    try await soon { then.controller.togoCount?.held.count == 1 }
    if otherAway { guest.close() }
    then.controller.submit(miss(otherAway ? "A" : "B")) { _ in }
    try await soon { host.controller.sequence == 2 && host.board.need?.round == 2 }
    if otherAway {
      #expect(host.controller.togoCount?.at == nil)
      try host.board.togoStep(now: 1e9, swinging: false, letDown: nil) { _ in false }
      #expect(host.board.need?.round == 2 && host.controller.outstanding.isEmpty)
    } else {
      try await soon { host.controller.togoCount?.at != nil }
    }
    #expect(host.controller.mayAct && !host.controller.togoIn)
  }

  /// A TV's board opens a mode's match while somebody else throws: it has no throw of its own,
  /// so no dial, and was once refused for that.
  @Test func aWatchersBoardOpensWhileAnotherThrows() async throws {
    for id in ["baseball", "power", "speed", "many"] {
      let fake = FakePitch(), said = Comment(rawValue: id)
      let host = try phone(fake, "Host_Member", "Plucky Pine", create: true)
      defer { host.close() }
      try await soon { host.stage == .lobby && host.isHost && !host.optionRows.isEmpty }
      let guest = try phone(fake, "Guest_Member", "Brave Birch")
      defer { guest.close() }
      try await soon { guest.stage == .lobby && host.members.count == 2 }
      try await host.team("A")
      try await guest.team("B")
      try await soon { host.players("B").count == 1 && guest.players("A").count == 1 }
      try await host.playNext(try #require(PitchGame(id)))
      try await soon { guest.pitch.plays.id == id }
      let tv = try phone(fake, "Watch_Member", "Gentle Ginkgo", watching: true)
      defer { tv.close() }
      try await soon { tv.stage == .lobby }
      try #require(try await host.start(seed: 7, at: at))
      try await soon { host.stage == .match && tv.stage == .match && tv.board.need != nil }
      let room = try BaseballPitch(online: tv, accountID: nil, lag: 0, defaults: .standard, adopted: true)
      room.hand.followPitch()
      #expect(room.hand.current != nil, said)
      #expect(!room.hand.canThrow && !room.hand.mayAim, said)
      room.close()
      #expect(tv.pitch.status == .open, said)
    }
  }

  @Test func theLobbyShowsTheGame() async throws {
    let fake = FakePitch()
    let host = try phone(fake, "Host_Member", "Plucky Pine", create: true)
    defer { host.close() }
    try await soon { host.stage == .lobby && host.isHost && !host.optionRows.isEmpty }
    let guest = try phone(fake, "Guest_Member", "Brave Birch")
    defer { guest.close() }
    try await soon { guest.stage == .lobby && host.members.count == 2 }
    try await host.team("A")
    try await guest.team("B")
    try await soon { host.players("B").count == 1 && guest.players("A").count == 1 }
    #expect(host.lobbyGame == nil && !host.isRace)
    let kubb = host.optionRows.map(\.id)

    // the scene goes with the game: the host's to change, everybody sees it
    #expect(host.picksScene && !guest.picksScene)
    try await host.playScene("night")
    try await soon { guest.lobbyScene == "night" && host.lobbyScene == "night" }
    await #expect(throws: (any Error).self) { try await guest.playScene("beach") }
    #expect(host.players("A").count == 1 && host.players("B").count == 1)

    try await host.playNext(try #require(PitchGame("baseball")))
    try await soon { guest.pitch.plays.id == "baseball" && host.optionRows.map(\.id) == ["innings"] }
    #expect(host.seatMax == 6)
    #expect(host.options["innings"] == "6" && host.modeLine == "6 innings")
    try await host.option("innings", "9")
    try await soon { guest.options["innings"] == "9" && host.modeLine == "9 innings" }
    // only the host's to set, and only what the engine offers
    try await guest.option("innings", "7")
    try await host.option("innings", "40")
    #expect(host.options["innings"] == "6")
    #expect(host.canStart && host.lineupRefusal == nil)

    try await host.playNext(try #require(PitchGame("many")))
    try await soon { guest.pitch.plays.isMany && host.fillers.count == 6 }
    #expect(host.isRace && host.racers.map(\.id) == ["Host_Member", "Guest_Member"])
    #expect(host.options["level"] == "beginner" && host.modeLine == "Beginner bots")
    #expect(host.fillers.allSatisfy { $0.level == "beginner" && !$0.name.isEmpty })
    try await host.option("level", "pro")
    try await soon { host.fillers.count == 6 && host.fillers.allSatisfy { $0.level == "pro" } }

    // whoever is away when a race starts gives up the place
    guest.close()
    try await soon { host.members.contains { $0.id == "Guest_Member" && !$0.connected } }
    #expect(host.racers.count == 2)
    try #require(try await host.start(seed: 7, at: at), "\(host.note)")
    try await soon { host.stage == .match }
    #expect(host.racers.map(\.id) == ["Host_Member"])

    #expect(!kubb.contains("innings"))
  }

  /// Whoever comes to a mode's game has a place in it once, on the side with fewer; Kubb's
  /// seats, and sitting out, are the player's own.
  @Test func whoeverComesToAModeTakesAPlace() async throws {
    let fake = FakePitch()
    let host = try phone(fake, "Host_Member", "Plucky Pine", create: true)
    defer { host.close() }
    try await soon { host.stage == .lobby && host.isHost && !host.optionRows.isEmpty }
    host.fillPlace()
    try await Task.sleep(for: .milliseconds(50))
    #expect(host.seatedOn == nil, "Kubb's seats are taken by a tap")
    host.fillPlace(picking: true)
    try await host.playNext(try #require(PitchGame("baseball")))
    host.fillPlace()
    try await soon { host.seatedOn != nil }
    let guest = try phone(fake, "Guest_Member", "Brave Birch")
    defer { guest.close() }
    try await soon { guest.stage == .lobby && guest.pitch.plays.id == "baseball" }
    guest.fillPlace()
    try await soon { guest.seatedOn != nil && host.members.count == 2 }
    #expect(host.players("A").count == 1 && host.players("B").count == 1)
    // up from the seat: theirs to say, here and in the next game
    try await guest.team(nil)
    try await soon { guest.seatedOn == nil && host.players("B").isEmpty }
    guest.fillPlace()
    try await host.playNext(try #require(PitchGame("power")))
    try await soon { guest.pitch.plays.id == "power" }
    guest.fillPlace()
    try await Task.sleep(for: .milliseconds(50))
    #expect(guest.seatedOn == nil)
  }

  @Test func anAppThatPlaysOneGameIsNamed() async throws {
    let fake = FakePitch()
    let host = try phone(fake, "Host_Member", "Plucky Pine", create: true)
    defer { host.close() }
    try await soon { host.stage == .lobby && host.isHost }
    let older = try phone(fake, "Older_Member", "Brave Birch", any: false)
    defer { older.close() }
    try await soon { host.members.contains { $0.name == "Brave Birch" } }
    #expect(await host.stayers(to: "power") == ["Brave Birch"])
    await #expect(throws: PitchError.self) { try await older.playNext(.kubb) }
  }
}

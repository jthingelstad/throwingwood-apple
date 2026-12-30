import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

@MainActor private final class Seats: PitchIdentityStore {
  var kept: [String: PitchIdentity] = [:]
  func load(pitch: String, observing: Bool) -> PitchIdentity? { kept[pitch] }
  func save(pitch: String, observing: Bool, _ identity: PitchIdentity) { kept[pitch] = identity }
  func forget(pitch: String, observing: Bool) { kept[pitch] = nil }
}

/// Kubb 99 on a shared pitch (Jamie, 2026-12-25): one to eight people, a lane each, the
/// computers in the rest thrown for by the host, and a display that watches it all.
@Suite(.tags(.everyChange)) @MainActor struct ManyPitchTests {
  private let defaults = UserDefaults(suiteName: UUID().uuidString)!

  private func open(_ fake: FakePitch, _ name: String, _ role: BaseballPitch.Role = .join, variant: String = "speed", game: String = "many") async throws -> BaseballPitch {
    let api = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0", session: MemoryAccountSession()) { [code = fake.code] request in
      (Data(#"{"pitch":{"code":"\#(code)","mode":"invite","quick":true,"scene":"\#(PitchClient.modeScenes[variant]!)","variant":"\#(variant)"\#(variant == "speed" ? #","game":"\#(game)""# : "")}}"#.utf8),
       HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
    }
    var timing = PitchClient.Timing()
    timing.answer = .seconds(900)
    return try await BaseballPitch.open(
      socket: URL(string: "ws://127.0.0.1:1")!, api: api, version: "0.0-test", player: .guest(name: name), role: role,
      link: role == .host ? nil : PitchLink(fake.code), innings: 6, variant: role == .host && variant == "speed" && game == "many" ? "many" : variant, level: "easy", lag: 0,
      defaults: defaults, identities: Seats(), factory: fake.factory, timing: timing, joinWait: .seconds(900))
  }

  /// Runs every device's frame until `test` holds.
  private func play(_ rooms: [BaseballPitch], until test: () throws -> Bool, line: Int = #line) async throws {
    for _ in 0..<4000 {
      if try test() { return }
      for room in rooms where room.online.stage == .match { try room.hand.tick(dt: 1.0 / 60, at: ProcessInfo.processInfo.systemUptime) }
      try await Task.sleep(for: .milliseconds(3))
    }
    throw PitchError("test-timeout at line \(line)")
  }

  private func threw(_ act: FakePitch.Act) -> Bool { (try? JSONNode.parse(act.a))?["type"]?.string == "throw" }
  private func lane(_ act: FakePitch.Act) -> String { (try? JSONNode.parse(act.a))?["lane"]?.string ?? "" }

  @Test func onePersonStartsItAlone() async throws {
    let fake = FakePitch(code: "abcdefghjk")
    fake.doc = JSONText(#"{"variant":"speed","game":"many","settings":{"scene":"\#(PitchClient.modeScenes["speed"]!)"}}"#)
    fake.v = 1
    let a = try await open(fake, "Brave Birch", .host)
    defer { a.close() }
    try await play([]) { a.racers.count == 1 }
    #expect(try #require(ModeLobbyState(a)).starts)
    // refused for a reason the app has no words for: the lobby says it did not start
    fake.refuseStart = "bad-name"
    await #expect(throws: PitchError.self) { try await a.start(seed: 7) }
    #expect(try #require(ModeLobbyState(a)).note == "Couldn't start the match.")
    fake.refuseStart = nil
    try await a.start(seed: 7)
    try await play([]) { a.online.stage == .match && a.hand.race?.lanes.count == 8 }
    #expect(a.hand.race?.lanes.filter { !$0.value.cpu }.keys.sorted() == ["A"])
  }

  /// Somebody who came by the link once the game was on watches it, is told so, and may ask
  /// for the next one. Somebody who came to WATCH may not.
  @Test func whoCameLateMayAskForTheNext() async throws {
    let fake = FakePitch(code: "abcdefghjk")
    fake.doc = JSONText(#"{"variant":"power","settings":{"scene":"\#(PitchClient.modeScenes["power"]!)"}}"#)
    fake.v = 1
    let a = try await open(fake, "Lucky Larch", .host, variant: "power"), b = try await open(fake, "Noble Oak", variant: "power")
    var rooms = [a, b]
    defer { rooms.forEach { $0.close() } }
    if a.online.stage == .lobby {
      try await play([]) { rooms.allSatisfy { $0.online.members.count == 2 } }
      try await a.start(seed: 7)
    }
    try await play([]) { rooms.allSatisfy { $0.online.stage == .match } }
    let late = try await open(fake, "Merry Maple", variant: "power"), watching = try await open(fake, "Quiet Quince", .watch, variant: "power")
    rooms += [late, watching]
    try await play([]) { rooms.allSatisfy { $0.online.stage == .match && $0.ready } }
    #expect(late.side == nil && late.online.watchLine() == "THE MATCH IS UNDER WAY: YOU ARE WATCHING. PICK A SIDE FOR THE NEXT ONE.")
    #expect(watching.side == nil && watching.online.watchLine() == "YOU ARE WATCHING THIS MATCH." && b.online.watchLine() == "")
    // their faces stand over the pitch; a room's display is nobody
    let tv = try await open(fake, "TV", .watch, variant: "power")
    rooms.append(tv)
    tv.online.isScreen()
    let ids = Set([watching].compactMap(\.online.pitch.you))
    try await play(rooms) { rooms.allSatisfy { Set($0.online.matchWatchers.map(\.id)) == ids } && a.online.pitch.members.contains { $0["me"]?["screen"]?.bool == true } }
    try a.resign()
    try await play(rooms) { rooms.allSatisfy { $0.online.board.need?.kind == "over" } }
    #expect(late.online.watchLine() == "")
    await #expect(throws: PitchError.self) { try await watching.rematch() }
    try await late.rematch()
    try await play([]) { rooms.allSatisfy { $0.online.stage == .lobby || $0.online.controller.matchNumber == 2 } }
  }

  /// The only racer gives up with a watcher in the room: the pitch plays the bots' race on by
  /// itself, whoever is host, and both devices are given its end.
  @Test(arguments: ["many", "kingrace"]) func thePitchEndsTheRace(game: String) async throws {
    let fake = FakePitch(code: "abcdefghjk")
    fake.doc = JSONText(#"{"variant":"speed","game":"\#(game)","settings":{"scene":"\#(PitchClient.modeScenes["speed"]!)"}}"#)
    fake.v = 1
    let a = try await open(fake, "Brave Birch", .host, game: game)
    var rooms = [a]
    defer { rooms.forEach { $0.close() } }
    if game == "kingrace" { rooms.append(try await open(fake, "Noble Oak", game: game)) }
    try await play([]) { a.online.stage != .lobby || a.racers.count == rooms.count }
    if a.online.stage == .lobby { try await a.start(seed: 7) }
    try await play([]) { rooms.allSatisfy { $0.online.stage == .match && $0.hand.race != nil } }
    #expect(fake.match?.game != nil, "the pitch plays it")
    let late = try await open(fake, "Merry Maple", game: game)
    rooms.append(late)
    try await play(rooms) { late.online.stage == .match && late.ready }
    #expect(late.side == nil)
    fake.now += 5000
    for room in rooms.dropLast() { try room.resign() }
    try await play(rooms) { late.hand.race?.lanes["A"]?.done == true }
    // the racers' phones go: nobody here has anything to do for the race to end
    for _ in 0..<60 where fake.match?.over != true {
      fake.now += 20_000
      try await play([late]) { fake.match?.over == true || (fake.match?.game?.due ?? 0) > fake.now }
    }
    try await play(rooms) { rooms.allSatisfy { $0.hand.race?.phase == "over" && $0.online.controller.lanes?.ended == true } }
    #expect(try Set(rooms.map { try $0.online.board.engine.hash() }) == [fake.match!.h])
    #expect(fake.links.allSatisfy { $0.sent("end").isEmpty })
  }

  /// Two people with one name are the same "II" in the lobby and in the race, by lane.
  @Test func twoWithOneNameAreToldApart() async throws {
    let fake = FakePitch(code: "abcdefghjk")
    fake.doc = JSONText(#"{"variant":"speed","game":"many","settings":{"scene":"\#(PitchClient.modeScenes["speed"]!)"}}"#)
    fake.v = 1
    let a = try await open(fake, "Lucky Larch", .host), b = try await open(fake, "Lucky Larch")
    let rooms = [a, b]
    defer { rooms.forEach { $0.close() } }
    try await play([]) { rooms.allSatisfy { $0.racers.count == 2 } }
    #expect(rooms.allSatisfy { $0.racers.map(\.name) == ["Lucky Larch", "Lucky Larch II"] })
    try await a.start(seed: 7)
    try await play([]) { rooms.allSatisfy { $0.online.stage == .match && $0.hand.race?.lanes.count == 8 } }
    for room in rooms {
      let race = try #require(room.hand.race)
      #expect(race.lanes["A"]?.name == "Lucky Larch" && race.lanes["B"]?.name == "Lucky Larch II")
      #expect(race.tag("A") == "LL" && race.tag("B") == "L2")
    }
  }

  /// A race, a game of turns and a race again on one pitch: the last is another race to the
  /// screen, which takes it whole.
  @Test func aRaceAfterAGameOfTurnsIsANewOne() async throws {
    let fake = FakePitch(code: "abcdefghjk")
    let race = JSONText(#"{"variant":"speed","game":"many","settings":{"scene":"\#(PitchClient.modeScenes["speed"]!)"}}"#)
    fake.doc = race
    fake.v = 1
    var timing = PitchClient.Timing()
    timing.answer = .seconds(900)
    let engines = try EngineShelf(appVersion: "0.0-test")
    let a = try PitchController(
      pitch: try PitchClient(
        url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test", playsAny: true, timing: timing,
        identities: Seats(), factory: fake.factory),
      engines: engines)
    a.raceEngine = engines.newest
    a.pitch.speaksCards = true
    a.connect()
    defer { a.close() }
    try await a.pitch.ready()
    func tell(_ doc: JSONText) {
      fake.v += 1
      fake.s += 1
      fake.links.last?.push(.object([
        ("t", .string("doc")), ("v", .int(fake.v)), ("by", .string("Another_Member")), ("doc", .raw(doc)), ("s", .int(fake.s)), ("ts", .int(fake.now)),
      ]))
    }
    try await play([]) { a.lanes != nil }
    var last = -1
    for seed in [7, 8] {
      try await a.joinTeam("A")
      #expect(try await a.start(seed: seed, at: JSONText(#"{"year":2026,"month":12,"day":29,"hour":12,"min":0,"utcOffset":-360}"#)))
      try await play([]) { a.lanes?.n != nil }
      let now = try #require(a.lanes?.generation)
      #expect(now > last)
      last = now
      tell(JSONText(#"{"variant":"power","settings":{"scene":"\#(PitchClient.modeScenes["power"]!)"}}"#))
      try await play([]) { a.lanes == nil }
      tell(race)
      try await play([]) { a.lanes != nil }
    }
  }

  @Test func threePeopleAndADisplay() async throws {
    let fake = FakePitch(code: "abcdefghjk")
    fake.doc = JSONText(#"{"variant":"speed","game":"many","settings":{"scene":"\#(PitchClient.modeScenes["speed"]!)"}}"#)
    fake.v = 1
    let a = try await open(fake, "Brave Birch", .host), b = try await open(fake, "Lucky Larch")
    let c = try await open(fake, "Quick Quince"), tv = try await open(fake, "TV", .watch)
    let rooms = [a, b, c, tv]
    defer { rooms.forEach { $0.close() } }
    try await play([]) { a.racers.count == 3 && tv.racers.count == 3 }
    #expect(a.online.stage == .lobby, "nothing starts by itself")
    #expect([a, b, c].map(\.side) == ["A", "B", "A"])
    let lobby = try #require(ModeLobbyState(a)), other = try #require(ModeLobbyState(b)), watched = try #require(ModeLobbyState(tv))
    #expect(lobby.starts && lobby.picks && lobby.shares && lobby.title == "Start when everyone is here")
    #expect(lobby.bots?.count == 5 && lobby.places.compactMap { $0?.name }.prefix(2) == ["Brave Birch", "Lucky Larch"] && lobby.places.count == 3)
    #expect(lobby.places.map { $0?.name } == a.racers.map(\.name))
    #expect(!other.starts && other.title == "Waiting for Brave Birch to start")
    #expect(!watched.starts && !watched.shares && watched.title == "You are watching")

    try await a.start(seed: 7)
    try await play([]) { rooms.allSatisfy { $0.online.stage == .match && $0.hand.race?.lanes.count == 8 } }
    #expect(rooms.map(\.side) == ["A", "B", "C", nil])
    #expect(rooms.map { $0.hand.race?.lane } == ["A", "B", "C", nil])
    #expect(tv.hand.race?.lanes.filter { !$0.value.cpu }.keys.sorted() == ["A", "B", "C"])

    // past the count and into the race: the pitch throws for the bots, and no device does
    fake.now += 20_000
    // the display shows somebody's pitch and calls nothing its own (asked as the race begins:
    // whoever is out of it watches the others too)
    try await play(rooms) {
      tv.hand.clock.many.watch != nil && ["A", "B", "C"].contains(tv.hand.clock.many.side)
        && a.hand.clock.many.watch == nil && a.hand.clock.many.side == "A" && b.hand.clock.many.side == "B"
    }
    try await play(rooms) { fake.match!.acts.count >= 12 }
    #expect(fake.match!.acts.allSatisfy { $0.srv && (!threw($0) || "DEFGH".contains(lane($0))) }, "the pitch throws for the bots")
    #expect(fake.links.allSatisfy { $0.sent("act").isEmpty && $0.sent("end").isEmpty })
    let picture = tv.hand.picture(selected: .many, aiming: false)
    #expect(!picture.items.isEmpty && picture.speedBoard?.of == 8)

    // the host goes: nobody's race minds
    fake.passHost(to: b.online.pitch.you)
    fake.now += 6_000
    let before = fake.match!.acts.count
    try await play(rooms) { fake.match!.acts.count >= before + 5 }

    // somebody leaves: after half a minute the pitch puts them out, for everybody
    c.close()
    let here = [a, b, tv]
    try await play(here) { b.awayLanes == ["C"] }
    #expect(b.hand.race?.lanes["C"]?.out == nil, "not at once")
    fake.now += fake.awayMs
    try await play(here) { here.allSatisfy { $0.hand.race?.lanes["C"]?.out == "left" } }
    #expect(fake.match!.acts.allSatisfy { $0.srv })

    // a dropped line comes back to the same race
    fake.links(of: b.online.pitch.you).last!.drop()
    try await play(here) { fake.links(of: b.online.pitch.you).last?.closed == false && b.ready }

    // and every device has the race the pitch has
    try await play(here) {
      let seq = fake.match!.seq
      guard here.allSatisfy({ $0.online.controller.lanes?.sequence == seq && $0.ready }) else { return false }
      return try Set(here.map { try $0.hand.board.engine.hash() }).count == 1
    }
  }

  /// Whoever is late, or only watches, sees the lane where something happens.
  @Test func theWatchGoesWhereSomethingHappens() throws {
    var watch = ManyWatch()
    let people = #""cpu":false"#
    let quiet = try ManyPlayTests.race(["A": people, "B": people, "C": people])
    #expect(ManyWatch.from(quiet) == ["A", "B", "C"], "never a computer's while a person is in")
    #expect(ManyWatch.from(quiet, away: ["B"]) == ["A", "C"], "nor somebody's who is away")
    let mixed = try ManyPlayTests.race(["A": people, "B": #""cpu":true"#, "C": #""cpu":true"#])
    #expect(ManyWatch.from(mixed, away: ["A"]) == ["B", "C", "D"], "the computers, when the last person in is away")
    #expect(ManyWatch.from(quiet, away: ["A", "B", "C"]) == ["D"])
    #expect(ManyWatch.from(quiet, away: ["A", "B", "C", "D"]) == ["A", "B", "C", "D"], "somebody, when all are away")
    #expect(watch.at(quiet, ms: 1000, now: 0) == "A")
    let cracked = try ManyPlayTests.race(["A": people, "B": people, "C": people + #","cracks":1"#])
    #expect(watch.at(cracked, ms: 2000, now: 2) == "A", "four seconds at the least")
    #expect(watch.at(cracked, ms: 4100, now: 4.1) == "C")
    #expect(watch.at(cracked, ms: 9000, now: 10) == "C")
    #expect(watch.at(cracked, ms: 16_200, now: 16.2) == "A", "the next one round")
    let out = try ManyPlayTests.race(["A": people + #","out":"cracked""#, "B": people, "C": people + #","cracks":1"#])
    #expect(watch.at(out, ms: 17_000, now: 17) == "A" && watch.at(out, ms: 19_900, now: 19.9) == "A")
    #expect(watch.at(out, ms: 20_100, now: 20.1) != "A")
  }
}

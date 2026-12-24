import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

// The lobby's computer seats and a match with computer players (engine 0.17) on the
// in-process pitch server (Pitch/FakePitch.swift), the web's words (its lobby.js and
// docs/SYSTEM.md "Computer seats").

@MainActor private final class SeatID: MemberIDStore {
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

/// A frame's share of the phone's engine job (the app pumps one each frame, BoardView):
/// since engine 3.2 a Debug build's check of a throw is longer than the presence clock's
/// slices reach within a test's wait. Always true, to sit in a `soon` test.
@MainActor private func framed(_ phone: OnlinePitch) -> Bool {
  phone.controller.pump(budgetMs: 16)
  return true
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

@MainActor private func controller(_ fake: FakePitch, _ id: String) async throws -> PitchController {
  let p = try PitchController(
    pitch: PitchClient(
      url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
      store: SeatID(id), timing: quick(), factory: fake.factory),
    engines: EngineShelf(appVersion: "0.0-test"))
  p.connect()
  try await p.pitch.ready()
  return p
}

@MainActor private func phone(
  _ fake: FakePitch, _ id: String, create: Bool, observe: Bool = false, card: String? = nil
) throws -> OnlinePitch {
  let link = try #require(PitchLink(fake.code))
  return try OnlinePitch(
    url: URL(string: "ws://127.0.0.1:1")!, link: observe ? link.observing(true) : link, create: create,
    name: "Brave Birch", appVersion: "0.0-test", store: SeatID(id), timing: quick(),
    defaults: UserDefaults(suiteName: "seats-\(UUID().uuidString)")!, factory: fake.factory,
    cards: card.map { token in PitchCards(current: { token }, renew: { nil }) })
}

@Suite @MainActor struct ComputerSeatLobbyTests {
  /// "<Level> Bot" (2.1.2's Words board, the web's `botName` and `shownSide`).
  @Test func theBotIsNamedByItsLevel() {
    #expect(SeatWords.botName("club") == "Club Bot")
    #expect(SeatWords.botName("beginner") == "Beginner Bot")
    #expect(SeatWords.botName("pro") == "Pro Bot")
    #expect(SeatWords.botName(nil) == "Bot")
    #expect(SeatWords.botName("kid") == "Bot")
    #expect(SeatWords.shown("Computer", level: "pro") == "Pro Bot")
    #expect(SeatWords.shown("Brave Birch", level: "pro") == "Brave Birch")
  }

  @Test func theWordsAreTheWebs() {
    #expect(SeatWords.line("Bold Birch", "pro") == "Bold Birch · bot · Pro")
    #expect(SeatWords.spoken("Bold Birch", "pro", place: 2, of: 3, side: "A") == "Bold Birch, bot, Pro, 2 of 3 in Team A")
    #expect(SeatWords.says("Bold Birch", .add(side: "A", level: "club")) == "Bold Birch joins Team A at Club.")
    #expect(SeatWords.says("Bold Birch", .level("pro")) == "Bold Birch now plays at Pro.")
    #expect(SeatWords.says("Bold Birch", .up) == "Bold Birch moves up.")
    #expect(SeatWords.says("Bold Birch", .down) == "Bold Birch moves down.")
    #expect(SeatWords.says("Bold Birch", .across("B")) == "Bold Birch moves to Team B.")
    #expect(SeatWords.says("Bold Birch", .remove) == "Bold Birch is off the team.")
    #expect(SeatWords.addLabel("A") == "Add a bot to Team A")
    #expect(SeatWords.levelLabel("Bold Birch") == "Bold Birch's level")
    #expect(SeatWords.upLabel("Bold Birch") == "Move Bold Birch up")
    #expect(SeatWords.downLabel("Bold Birch") == "Move Bold Birch down")
    #expect(SeatWords.acrossLabel("Bold Birch", to: "B") == "Move Bold Birch to Team B")
    #expect(SeatWords.removeLabel("Bold Birch") == "Remove Bold Birch")
    #expect(SeatWords.kidNote == "Kid match: every bot plays as Kid.")
    #expect(SeatWords.computerRow(emptySide: true, anySeat: true) == .empty)
    #expect(SeatWords.computerRow(emptySide: false, anySeat: true) == nil)  // no Kid switch since 2.1
    #expect(SeatWords.computerRow(emptySide: false, anySeat: false) == nil)
    #expect(SeatWords.label(.empty) == "An empty side plays as")
    #expect(SeatWords.withoutKid([["kid", "Kid"], ["beginner", "Beginner"], ["club", "Club"]]).map { $0[0] } == ["beginner", "club"])
    #expect(SeatWords.count(3, of: 6) == "3 of 6")
    // the match
    #expect(SeatWords.headerTail(cpu: true, level: "pro") == " · bot · pro")
    #expect(SeatWords.headerTail(cpu: nil, level: "pro") == nil)
    // a bot name (engine 3.0.3) carries its level: no mark beside it
    #expect(SeatWords.headerTail(cpu: true, level: "pro", name: "Pro Bot") == nil)
    #expect(SeatWords.handoffFirst(thrower: "Club Bot 2", cpu: true, level: "club") == "Club Bot 2 throws first")
    #expect(SeatWords.line("Club Bot", "club") == "Club Bot" && SeatWords.computerTag("Club Bot").isEmpty)
    #expect(SeatWords.computerTag("Bold Birch") == " · bot" && !SeatWords.saysBot("Bot Birch"))
    #expect(
      SeatWords.handoffFirst(thrower: "Bold Birch", cpu: true, level: "pro") == "Bold Birch throws first · bot · Pro")
    #expect(SeatWords.handoffFirst(thrower: "Bold Birch", cpu: nil, level: nil) == nil)
  }

  /// A start the pitch server refuses is said in the app's own words, by its code; one
  /// with no words of its own is thrown on.
  @Test func aRefusedStartSaysWhy() async throws {
    let fake = FakePitch()
    let host = try phone(fake, "Host_Member", create: true)
    defer { host.close() }
    host.connect()
    try await soon { host.stage == .lobby && host.isHost }
    try await host.team("A")
    try await soon { host.players("A").count == 1 && host.canStart }
    let start = JSONText(#"{"year":2026,"month":12,"day":2,"hour":12,"min":0,"utcOffset":-360}"#)
    for code in ["options", "variant"] {
      fake.refuseStart = code
      #expect(try await host.start(seed: 7, at: start) == false)
      #expect(host.note == RefusalWords.start(PitchError(code)) && !host.note.isEmpty && host.stage == .lobby)
    }
    fake.refuseStart = "busy"
    await #expect(throws: PitchError.self) { try await host.start(seed: 7, at: start) }
  }

  /// The host's lobby on this phone: ADD COMPUTER, a seat's level, up and down, across
  /// and REMOVE, each said once to VoiceOver; the Computer row's forms follow the seats.
  @Test func theHostsLobbyAddsLevelsMovesAndRemovesSeats() async throws {
    let fake = FakePitch()
    let online = try phone(fake, "Host_Member", create: true)
    defer { online.close() }
    online.connect()
    try await soon { online.stage == .lobby && online.isHost }
    try await online.team("A")
    try await soon { online.players("A").count == 1 }
    #expect(online.computerRow == .empty)  // B has nobody and no seat

    try await online.addComputer("A")
    let seat = try #require(online.players("A").last?.seat)
    #expect(seat.level == "club" && seat.place == 2 && seat.of == 2 && !seat.first && seat.last)
    #expect(online.seatNews?.text == "\(seat.name) joins Team A at Club.")
    #expect(seat.name == "Club Bot")
    try await online.seatLevel(seat.id, "pro")
    #expect(online.players("A").last?.seat?.level == "pro")
    // named by its level, renamed with it (engine 3.0.3)
    #expect(online.seatNews?.text == "Club Bot is now Pro Bot.")
    let pro = "Pro Bot"
    try await online.moveSeat(try #require(online.players("A").last?.seat), .up)
    #expect(online.players("A").first?.seat?.id == seat.id)
    #expect(online.seatNews?.text == "\(pro) moves up.")
    try await online.moveSeat(try #require(online.players("A").first?.seat), .down)
    #expect(online.players("A").last?.seat?.id == seat.id)
    try await online.moveSeat(try #require(online.players("A").last?.seat), .across("B"))
    #expect(online.players("B").map(\.id) == [seat.id] && online.players("A").count == 1)
    #expect(online.seatNews?.text == "\(pro) moves to Team B.")
    // no empty side, a seat on the pitch: no Computer row (no Kid match switch since
    // engine 2.1: a pitch never plays a Kid match), and the seat shows its own level
    #expect(online.computerRow == nil)
    #expect(!online.kidPitch && online.players("B").first?.seat?.shownLevel == "pro")
    try await online.removeSeat(try #require(online.players("B").first?.seat))
    #expect(online.players("B").isEmpty && !online.anySeat)
    #expect(online.seatNews?.text == "\(pro) is off the team.")
    #expect(online.computerRow == .empty)
  }

  /// The host's Shuffle teams (3.1, the pitch menu; the web's pitch.js `shuffleTeams`):
  /// the people and bots dealt again through the engine's reducers, each side its size;
  /// a deal the engine cannot seat changes nothing.
  @Test func theHostShufflesTheTeams() async throws {
    let fake = FakePitch()
    let online = try phone(fake, "Host_Member", create: true)
    defer { online.close() }
    online.connect()
    try await soon { online.stage == .lobby && online.isHost }
    let guest = try await controller(fake, "Guest_Member")
    defer { guest.close() }
    try await guest.joinTeam("B")
    try await online.team("A")
    try await online.addComputer("A", level: "club")
    try await online.addComputer("B", level: "pro")
    try await soon { online.players("A").count == 2 && online.players("B").count == 2 }
    let bots = online.players("A").compactMap(\.seat).map(\.id) + online.players("B").compactMap(\.seat).map(\.id)
    let you = online.pitch.you
    let other = try #require(online.players("B").compactMap(\.member).first?.id)
    // a set deal: both people on A, both bots on B (the pro bot first)
    let dealt = ["A": [other, you], "B": [bots[1], bots[0]]]
    #expect(try await online.controller.shuffleTeams { _ in dealt } == true)
    try await soon { Set(online.players("A").map(\.id)) == Set([you, other]) }
    #expect(online.players("B").map(\.id) == [bots[1], bots[0]])
    // a deal the engine cannot seat (a bot that is not on this pitch): refused whole
    let before = online.players("B").map(\.id)
    #expect(try await online.controller.shuffleTeams { _ in ["A": [you, other], "B": [bots[0], "cpu:99"]] } == false)
    #expect(online.players("B").map(\.id) == before)
    // the same people and bots on each side, in any order: nothing is written, so no
    // new series starts
    let now = ["A": online.players("A").map(\.id).reversed().map { $0 }, "B": online.players("B").map(\.id)]
    #expect(try await online.controller.shuffleTeams { _ in now } == nil)
    #expect(online.players("B").map(\.id) == before)
    // the random deal: everyone still seated, each side its size
    try await online.shuffleTeams()
    #expect(online.players("A").count == 2 && online.players("B").count == 2)
  }

  /// The Apple TV's lobby (docs/TVOS.md "Computer players"): a host with no side of its
  /// own adds computer players to either side, again and again, up to the engine's six a
  /// team; a seventh is refused; computers alone cannot start (the engine's sentence, shown
  /// before START); a seat comes off; a phone takes a side beside them.
  @Test func aSidelessHostAddsComputersToTheEnginesLimit() async throws {
    let fake = FakePitch()
    let tv = try phone(fake, "Tv_Host_Member", create: true)
    defer { tv.close() }
    tv.connect()
    try await soon { tv.stage == .lobby && tv.isHost }
    #expect(tv.teamMax == 6 && tv.lineupRefusal == nil && !tv.canStart)
    for n in 1...tv.teamMax {
      try await tv.addComputer("A")
      #expect(tv.players("A").count == n)
    }
    let names = tv.players("A").compactMap(\.seat).map(\.name)
    #expect(names == ["Club Bot"] + (2...6).map { "Club Bot \($0)" })
    #expect(tv.players("A").compactMap(\.seat).map(\.id) == (1...6).map { "cpu:\($0)" })
    // the seventh: the engine refuses it, and the lobby says the side is full
    try await tv.addComputer("A")
    #expect(tv.players("A").count == 6 && tv.note == "Team A is full.")
    // computers alone: the engine's own sentence before START, and START refuses it too
    #expect(tv.lineupRefusal == "A match needs at least one person.")
    #expect(
      TVLobbyWords.startLine(
        a: .init(seats: 6), b: .init(), refusal: tv.lineupRefusal, emptyLevel: "Club", kid: false)
        == "A match needs at least one person. Join a team on your phone.")
    let start = JSONText(#"{"year":2026,"month":12,"day":2,"hour":12,"min":0,"utcOffset":-360}"#)
    #expect(try await tv.start(seed: 7, at: start) == false)
    #expect(tv.note == "A match needs at least one person." && tv.stage == .lobby)
    try await tv.addComputer("B")
    #expect(tv.players("B").count == 1 && tv.lineupRefusal != nil)
    // a seat off, and a phone joins Team A beside the five left
    try await tv.removeSeat(try #require(tv.players("A").last?.seat))
    #expect(tv.players("A").count == 5)
    let phone = try phone(fake, "Phone_Member", create: false)
    defer { phone.close() }
    phone.connect()
    try await soon { phone.stage == .lobby }
    try await phone.team("A")
    try await soon { tv.players("A").count == 6 && tv.lineupRefusal == nil }
    #expect(tv.canStart)
    #expect(tv.players("A").last?.member?.id == "Phone_Member")
    // the side is full again, people and computers together
    try await tv.addComputer("A")
    #expect(tv.players("A").count == 6)
  }

  /// The words under the TV's START MATCH.
  @Test func theTVsStartLineSaysWhatWillHappen() {
    typealias S = TVLobbyWords.Side
    func line(_ a: S, _ b: S, level: String? = "Club", kid: Bool = false, refusal: String? = nil) -> String {
      TVLobbyWords.startLine(a: a, b: b, refusal: refusal, emptyLevel: level, kid: kid)
    }
    #expect(line(S(), S()) == TVLobbyWords.waiting)
    #expect(line(S(people: 1), S()) == "A bot plays Team B at Club.")
    #expect(line(S(), S(people: 1), level: "Pro") == "A bot plays Team A at Pro.")
    #expect(line(S(people: 1), S(), level: "Kid", kid: true) == "A Kid bot plays Team B.")
    #expect(line(S(people: 1, seats: 1), S()) == "A bot plays Team B at Club. The TV throws for every bot.")
    #expect(line(S(people: 1), S(seats: 2)) == "The TV throws for the bots. Everyone else throws from their phone.")
    #expect(
      line(S(people: 1), S(seats: 1), kid: true)
        == "The TV throws for the bots. Everyone else throws from their phone. Kid match: every bot plays as Kid.")
    #expect(line(S(people: 1), S(people: 2)) == "Everyone throws from their phone.")
    // an iPad as the pitch display says so
    #expect(
      TVLobbyWords.startLine(a: S(people: 1), b: S(seats: 2), refusal: nil, emptyLevel: "Club", kid: false, screen: "iPad")
        == "The iPad throws for the bots. Everyone else throws from their phone.")
    #expect(line(S(seats: 2), S(seats: 1), refusal: "A match needs at least one person.")
      == "A match needs at least one person. Join a team on your phone.")
    #expect(TVLobbyWords.levelChoice("club", current: true) == "Play at Club (now)")
    #expect(TVLobbyWords.levelChoice("pro", current: false) == "Play at Pro")
    #expect(TVLobbyWords.moveTo("B") == "Move to Team B")
  }

  /// A host with no side (the Apple TV) runs computer players on both sides beside one
  /// person: every computer throw is the host's, the phone throws its own, and the two
  /// boards agree hash for hash; back in the lobby the seats are still there.
  @Test func aSidelessHostRunsComputersOnBothSides() async throws {
    let fake = FakePitch()
    let host = try await controller(fake, "Tv_Host_Member")
    defer { host.close() }
    let mate = try #require(try await host.addComputer(side: "A", level: "beginner"))
    let b = [
      try #require(try await host.addComputer(side: "B", level: "pro")),
      try #require(try await host.addComputer(side: "B")),
    ]
    let online = try phone(fake, "Phone_Member", create: false)
    defer { online.close() }
    online.connect()
    try await soon { online.stage == .lobby && online.players("B").count == 2 }
    try await online.team("A")
    try await soon { online.players("A").count == 2 }
    let start = JSONText(#"{"year":2026,"month":12,"day":2,"hour":12,"min":0,"utcOffset":-360}"#)
    try await soon { host.pitch.members.count == 2 }
    #expect(try await host.start(seed: 9191, at: start))
    try await soon { online.stage == .match && online.controller.state == .match }
    var computerSides = Set<String>()
    var phoneThrows = 0
    for _ in 0..<40 {
      let n = try JSONNode.parse(host.need)
      if n["cpu"]?.bool == true {
        if n["kind"]?.string == "throw", let side = n["side"]?.string { computerSides.insert(side) }
        var released = false
        for _ in 0..<4000 {
          if let out = try await host.frame(JSONText(#"{"dt":0.05}"#)), try JSONNode.parse(out)["action"] != nil {
            released = true
            break
          }
        }
        try #require(released)
      } else if online.controller.mayAct, n["kind"]?.string == "throw" {
        #expect(try await online.controller.take(try #require(try honestThrow(online.controller))))
        phoneThrows += 1
      } else {
        break
      }
      try await soon {
        host.outstanding.isEmpty && online.controller.outstanding.isEmpty
          && online.controller.sequence == host.sequence
      }
      #expect(try online.controller.engine.hash() == host.engine.hash())
      if computerSides == ["A", "B"] && phoneThrows >= 2 { break }
    }
    #expect(computerSides == ["A", "B"] && phoneThrows >= 1)
    // PLAY AGAIN HERE: the lobby again, the same seats on the same sides
    let n = try #require(host.matchNumber)
    _ = try await host.reduce("backToLobby", fields: [("n", .int(n))])
    try await soon { online.stage == .lobby }
    #expect(online.players("A").map(\.id) == [mate, "Phone_Member"])
    #expect(online.players("B").map(\.id) == b)
  }

  /// An iPhone joining a pitch whose document already holds computer seats (a web host's
  /// lobby, made through the same engine reducers): it shows each seat in its place with
  /// its name and level, starts on the host's START, and shows the computer player whose
  /// throw it is.
  @Test func anIPhoneJoiningAPitchWithComputerSeatsShowsAndPlaysIt() async throws {
    let fake = FakePitch()
    let host = try await controller(fake, "Host_Member")
    defer { host.close() }
    try await host.joinTeam("A")
    let pro = try #require(try await host.addComputer(side: "A", level: "pro"))
    let clubs = [
      try #require(try await host.addComputer(side: "B")), try #require(try await host.addComputer(side: "B")),
    ]
    #expect(try JSONNode.parse(fake.doc)["computers"]?.kind == .object)

    let online = try phone(fake, "Phone_Member", create: false)
    defer { online.close() }
    online.connect()
    try await soon { online.stage == .lobby && online.players("B").count == 2 }
    #expect(!online.isHost)
    #expect(online.players("A").map(\.id) == ["Host_Member", pro])
    #expect(online.players("B").map(\.id) == clubs)
    let shown = try #require(online.players("A").last?.seat)
    #expect(shown.name == host.seatName(pro) && shown.name != Names.computer)
    // a bot name says what it is: no "· bot ·" beside it (engine 3.0.3)
    #expect(shown.name == "Pro Bot" && SeatWords.line(shown.name, shown.shownLevel) == "Pro Bot")
    #expect(online.players("B").compactMap(\.seat).map(\.level) == ["club", "club"])
    #expect(online.computerRow == nil)
    // the phone takes the third place on B, after the two computers
    try await online.team("B")
    try await soon { online.players("B").count == 3 }
    #expect(online.players("B").last?.member?.you == true)

    let start = JSONText(#"{"year":2026,"month":11,"day":22,"hour":12,"min":0,"utcOffset":-360}"#)
    try await soon { host.pitch.members.count == 2 }
    #expect(try await host.start(seed: 4242, at: start))
    try await soon { online.stage == .match && online.controller.state == .match }
    // the host's actions until a computer player's throw; the phone follows each
    var sawComputer = false
    for _ in 0..<12 {
      let n = try JSONNode.parse(host.need)
      if n["cpu"]?.bool == true {
        let th = n["setup"]?["thrower"]
        #expect(th?["cpu"]?.bool == true)
        try await soon { framed(online) && online.controller.sequence == host.sequence }
        let name = try #require(th?["name"]?.string)
        #expect(online.controller.actorDescription == "\(name) throws")
        #expect(online.controller.mayAct == false)
        let need = try JSONDecoder().decode(MatchNeed.self, from: Data(online.controller.need.text.utf8))
        let level: String? = th?["level"]?.string
        // the thrower's bot name says it all: no " · bot · club" tail
        #expect(SeatWords.saysBot(name) && name.hasPrefix(SeatWords.level(level)))
        let line = HeaderWords.line(turn: 1, n: 1, of: 6, projectile: "baton", watching: false, thrower: need.setup?.thrower)
        #expect(line == "Turn 1 · baton 1 of 6")
        sawComputer = true
        var released = false
        for _ in 0..<2000 {
          if let out = try await host.frame(JSONText(#"{"dt":0.05}"#)), try JSONNode.parse(out)["action"] != nil {
            released = true
            break
          }
        }
        try #require(released)
      } else if host.mayAct, n["kind"]?.string == "throw" {
        // a person's throw as the dial makes it: the other member checks it (engine 1.5.0)
        #expect(try await host.take(try #require(try honestThrow(host))))
      } else {
        break
      }
      try await soon { framed(online) && host.outstanding.isEmpty && online.controller.sequence == host.sequence }
      #expect(try online.controller.engine.hash() == host.engine.hash())
    }
    #expect(sawComputer)
  }

  /// Faces beside names (3.0, web #403, the web's `faceOf`, `takeFaces`, `actorFace` and
  /// `winnerFaces`): a guest's grey mark, a seat's level, kept from START; none while off.
  @Test func facesFollowTheMembersAndSeatsLevels() async throws {
    let fake = FakePitch()
    let host = try await controller(fake, "Tv_Host_Member")
    defer { host.close() }
    let mate = try #require(try await host.addComputer(side: "A", level: "beginner"))
    let b = [
      try #require(try await host.addComputer(side: "B", level: "pro")),
      try #require(try await host.addComputer(side: "B")),
    ]
    let online = try phone(fake, "Phone_Member", create: false, card: "tw1.Mighty Maple.snow-king.US")
    defer { online.close() }
    online.connect()
    try await soon { online.stage == .lobby && online.players("B").count == 2 }
    // faces off: nothing beside a name
    #expect(online.faceOf("Phone_Member") == nil && online.faceOf(mate) == nil)
    online.facesOn = true
    try await online.team("A")
    try await soon { online.players("A").count == 2 }
    #expect(online.faceOf("Phone_Member") == .card(king: "snow-king"))
    #expect(online.faceOf("Tv_Host_Member") == .guest)
    #expect(online.faceOf(mate) == .bot(level: "beginner"))
    #expect(online.faceOf(b[0]) == .bot(level: "pro") && online.faceOf(b[1]) == .bot(level: "club"))
    #expect(online.faceOf(nil) == nil && online.faceOf("") == nil)
    #expect(online.actorFace() == nil, "no face for the turn outside a match")
    let start = JSONText(#"{"year":2026,"month":12,"day":2,"hour":12,"min":0,"utcOffset":-360}"#)
    try await soon { host.pitch.members.count == 2 }
    #expect(try await host.start(seed: 9191, at: start))
    try await soon { online.stage == .match && online.controller.state == .match }
    // the winning side's faces, in the match's order
    #expect(online.winnerFaces("B") == [.bot(level: "pro"), .bot(level: "club")])
    #expect(Set(online.winnerFaces("A")) == [.card(king: "snow-king"), .bot(level: "beginner")])
    // a signed-in watcher who comes after START sees the cards too (Codex on #255: the
    // lobby's list is never filled for a started match), and joins with its own card
    let watcher = try phone(fake, "Watcher_Member", create: false, observe: true, card: "tw1.Salty Moss.beach-king.US")
    defer { watcher.close() }
    watcher.facesOn = true
    watcher.connect()
    try await soon { watcher.stage == .match }
    #expect(watcher.faceOf("Phone_Member") == .card(king: "snow-king"))
    #expect(watcher.winnerFaces("A").contains(.card(king: "snow-king")))
    #expect(watcher.faceOf(mate) == .bot(level: "beginner"))
    // the header's face is the board's thrower's, by its key and level (Codex on #255)
    #expect(online.throwerFace(key: b[0], cpu: true, level: "pro") == .bot(level: "pro"))
    #expect(online.throwerFace(key: "Phone_Member", cpu: nil, level: nil) == .card(king: "snow-king"))
    #expect(watcher.throwerFace(key: nil, cpu: true, level: nil) == .bot(level: "club"))
    // (a watcher has a member id of its own, never its player's)
    try await soon { online.faceOf(watcher.pitch.you) == .card(king: "beach-king") }
    #expect(online.winnerFaces(nil).isEmpty)
    // whoever acts has a face: a bot by its level, or this guest
    let face = try #require(online.actorFace(owner: true))
    #expect([PitchFace.guest, .bot(level: "beginner"), .bot(level: "pro"), .bot(level: "club")].contains(face))
  }
}

import Foundation
import KubbEngine
import Testing

@testable import KubbPitch

/// Computer players on a pitch (engine 0.17, kubb-engine docs/PITCH.md "Computer seats";
/// the owner, 2026-11-22: "Or we want to play 2 v 2 where Tyler and I each have a pro
/// computer player as a partner."). Every rule is the engine's `pitch.*`: the app only
/// calls its reducers and plays what the session says.
@Suite @MainActor struct ComputerSeatTests {
  /// A start on the host's clock with its offset, so every action carries a stamp.
  static let stampedStart = JSONText(
    #"{"year":2026,"month":11,"day":22,"hour":12,"min":0,"utcOffset":-360}"#)

  private func lobby(_ p: PitchController) throws -> JSONNode {
    try p.pitchCall("lobbyOf", [("doc", .raw(p.pitch.document))])
  }
  private func team(_ p: PitchController, _ side: String) throws -> [String] {
    try lobby(p)["teams"]?[side]?.items.compactMap(\.string) ?? []
  }

  @Test func theHostAddsLevelsMovesAndRemovesAComputer() async throws {
    let fake = FakePitch()
    let host = try await player(fake, "Member_H1")
    let guest = try await player(fake, "Member_G1")
    defer {
      host.close()
      guest.close()
    }
    try await host.joinTeam("A")
    try await guest.joinTeam("B")
    try await eventually { host.pitch.version == 2 }

    // added last in the team's order at Club, with no name kept (engine 3.0.3): the lineup
    // names it by its level, every member taking bot names
    let first = try #require(try await host.addComputer(side: "A"))
    #expect(host.isSeat(first) && !host.isSeat("Member_H1"))
    #expect(try team(host, "A") == ["Member_H1", first])
    let comps = PitchController.computers(of: try lobby(host))
    #expect(comps[first]?.level == "club")
    #expect(comps[first]?.name == nil)
    #expect(host.seatName(first) == "Club Bot")
    let second = try #require(try await host.addComputer(side: "A", level: "pro"))
    #expect(PitchController.computers(of: try lobby(host))[second]?.name == nil)
    #expect(second != first && host.seatName(second) == "Pro Bot")
    #expect(try team(host, "A") == ["Member_H1", first, second])
    // everyone sees the seats
    try await eventually { (try? self.team(guest, "A")) == ["Member_H1", first, second] }
    #expect(guest.seatName(second) == host.seatName(second))

    // its level
    #expect(try await host.setComputerLevel(first, "pro"))
    #expect(PitchController.computers(of: try lobby(host))[first]?.level == "pro")
    #expect(try await host.setComputerLevel(first, "pro") == false)  // unchanged: nothing
    #expect(try await host.setComputerLevel(first, "kid") == false)  // Kid is the match's
    // up and down the order, and across
    #expect(try await host.moveComputer(second, side: "A", index: 0))
    #expect(try team(host, "A") == [second, "Member_H1", first])
    #expect(try await host.moveComputer(second, side: "B", index: nil))
    #expect(try team(host, "A") == ["Member_H1", first])
    #expect(try team(host, "B") == ["Member_G1", second])
    // removed: off its team and out of `computers`
    #expect(try await host.removeComputer(second))
    #expect(try team(host, "B") == ["Member_G1"])
    #expect(PitchController.computers(of: try lobby(host))[second] == nil)

    // the host's alone
    #expect(try await guest.addComputer(side: "B") == nil)
    await #expect(throws: PitchError.self) { try await guest.removeComputer(first) }
    #expect(try team(host, "A") == ["Member_H1", first])
  }

  /// Six a team, people and seats together: the engine refuses a seventh.
  /// A member that does not take bot names (3.0.0 to 3.0.2, such as TestFlight 696):
  /// every seat with no kept name gets a generated name from its seat number, the same on
  /// every client; START carries it. When that member leaves, the seat is "Club Bot" again.
  /// Your online games keeps a bot's side as "Club Bot", not "Team B" (Codex on #251).
  @Test func aBotNamePassesAsAOnePlayerSide() throws {
    let names = Names(engine: try Engine(appVersion: "0.0-test"))
    #expect(names.teamPasses("Club Bot", players: 1) && names.teamPasses("Pro Bot 2", players: 1))
    #expect(!names.teamPasses("Club Bot", players: 2))
  }

  @Test func aMemberWithoutBotNamesKeepsSeatsGenerated() async throws {
    let fake = FakePitch()
    let host = try await player(fake, "Member_H1")
    defer { host.close() }
    try await host.joinTeam("A")
    let seat = try #require(try await host.addComputer(side: "B"))
    #expect(host.seatName(seat) == "Club Bot")
    let old = try makeClient(fake.factory, store: MemoryID("Member_O1"), observing: true)
    old.setMe([("name", .string("Lucky Larch")), ("engine", .string("3.0.2"))])
    old.connect()
    try await old.ready()
    try await eventually { host.pitch.members.contains { $0["id"]?.string == "Member_O1" } }
    let rolled = host.seatName(seat)
    #expect(rolled != "Club Bot" && host.names.valid(.player, rolled).ok)
    #expect(try await host.start(seed: 7, at: startAt))
    let meta = try JSONNode.parse(try #require(fake.match).meta)
    #expect(meta["players"]?["B"]?.items.first?["name"]?.string == rolled)
    old.close()
  }

  @Test func aTeamHoldsSixPeopleAndComputersTogether() async throws {
    let fake = FakePitch()
    let host = try await player(fake, "Member_H1")
    defer { host.close() }
    try await host.joinTeam("A")
    for _ in 0..<5 { #expect(try await host.addComputer(side: "A") != nil) }
    #expect(try team(host, "A").count == 6)
    #expect(try await host.addComputer(side: "A") == nil)
    // no names kept; the lineup's, none alike: Club Bot to Club Bot 5
    let seats = PitchController.computers(of: try lobby(host))
    #expect(seats.values.allSatisfy { $0.name == nil })
    let names = seats.keys.map(host.seatName)
    #expect(Set(names).count == 5 && names.contains("Club Bot") && names.contains("Club Bot 5"))
  }

  /// START refused for the lineup itself: computers only (no person plays) gets the
  /// engine's own sentence, and the pitch stays a lobby, never an engine mismatch.
  @Test func aPitchOfComputersOnlyIsRefusedInTheEnginesWords() async throws {
    let fake = FakePitch()
    let host = try await player(fake, "Member_H1")
    defer { host.close() }
    #expect(try await host.addComputer(side: "A") != nil)
    #expect(try await host.addComputer(side: "B") != nil)
    #expect(try await host.start(seed: 3, at: Self.stampedStart) == false)
    let text = try #require(host.startRefusal)
    #expect(!text.isEmpty)
    #expect(host.state == .lobby && fake.match == nil)
  }

  /// The owner's 2 v 2: a person and a pro computer partner on each side, the host
  /// running both computers (`controlFor`'s cpu), played several turns with both
  /// controllers in step, hash for hash, every action stamped on the start's clock.
  @Test func twoVersusTwoWithAComputerPartnerEachSidePlaysInStep() async throws {
    let fake = FakePitch()
    fake.botsThrow = false
    let host = try await player(fake, "Member_H1")
    let guest = try await player(fake, "Member_G1")
    defer {
      host.close()
      guest.close()
    }
    try await host.joinTeam("A")
    try await guest.joinTeam("B")
    try await eventually { host.pitch.version == 2 }
    let partnerA = try #require(try await host.addComputer(side: "A", level: "pro"))
    let partnerB = try #require(try await host.addComputer(side: "B", level: "pro"))
    try await eventually { (try? self.team(guest, "B")) == ["Member_G1", partnerB] }
    // the engine's choice of engine sees no seat as a player without one (engine 1.0.0,
    // kubb-engine docs/PITCH.md "Computer seats": a seat carries the pitch's engine, so
    // `engineFor` leaves seats out; 0.17 and 0.18 counted each as a player carrying
    // none, and the app took the seats out first): the plain call, given the document
    // as it is, seats and all, finds the newest engine and misses no one
    #expect(try host.roomEngine()["engine"]?.string == Engine.newest)
    let raw = try host.newestCall(
      "engineFor",
      [("doc", .raw(host.pitch.document)), ("members", host.pitch.membersJSON), ("host", .string("Member_H1"))])
    #expect(raw["engine"]?.string == Engine.newest)
    #expect(raw["missing"]?.items.isEmpty ?? true)
    #expect(try JSONNode.parse(host.pitch.document)["teams"]?["A"]?.items.contains { host.isSeat($0.string) } == true)

    #expect(try await host.start(seed: 1717, at: Self.stampedStart))
    try await eventually { guest.state == .match }
    #expect(try hash(host) == hash(guest))
    let players = try #require(host.match?["players"])
    #expect(players["A"]?.items.map { $0["id"]?.string } == ["Member_H1", partnerA])
    #expect(players["B"]?.items.last?["cpu"]?.bool == true && players["B"]?.items.last?["level"]?.string == "pro")
    // the pitch runs the bots, no phone does
    #expect(try JSONNode.parse(host.control)["cpu"]?.bool == false)
    #expect(try JSONNode.parse(guest.control)["cpu"]?.bool == false)

    let clock = MatchClock.Start(try JSONNode.parse(Self.stampedStart.text))
    let now = Date(timeIntervalSince1970: 1_795_370_400 + 9 * 60)  // 12:09 on the start's clock
    let at = MatchClock.stamp(on: clock, now: now)
    #expect(at != nil)
    var made = 0, cpuThrows = 0, personThrows = 0
    var throwers: Set<String> = []
    for _ in 0..<400 where made < 60 {
      let n = try JSONNode.parse(host.need)
      if n["kind"]?.string == "over" { break }
      if (try JSONNode.parse(host.need)["turn"]?.int ?? 0) > 4 { break }
      if n["cpu"]?.bool == true {
        // a bot's throw: the pitch makes it
        #expect(!host.mayAct && !guest.mayAct)
        throwers.insert(n["setup"]?["thrower"]?["key"]?.string ?? "")
        #expect(n["setup"]?["thrower"]?["cpu"]?.bool == true)
        fake.botThrows()
        cpuThrows += 1
      } else {
        let actor = host.mayAct ? host : guest.mayAct ? guest : nil
        let me = try #require(actor)
        let action: JSONText
        switch n["kind"]?.string {
        case "throw":
          action = try #require(try honestThrow(me))
          personThrows += 1
          throwers.insert(n["setup"]?["thrower"]?["key"]?.string ?? "")
        case "raise": action = JSONText(#"{"type":"raise"}"#)
        case "punish":
          let c = n["cursor"]
          action = JSONText(#"{"type":"punish","x":\#(c?["x"]?.double ?? 0),"y":\#(c?["y"]?.double ?? 4)}"#)
        default:
          Issue.record("unexpected need \(n.raw.text.prefix(80))")
          return
        }
        #expect(try await me.take(JSONText(MatchClock.adding(at, to: action.text))))
      }
      made += 1
      try await eventually {
        host.sequence == made && guest.sequence == made && host.outstanding.isEmpty && guest.outstanding.isEmpty
      }
      #expect(try hash(host) == hash(guest), "action \(made)")
    }
    #expect(made >= 20 && cpuThrows >= 4 && personThrows >= 4)
    // all four throw: both people and both partners
    #expect(throwers.isSuperset(of: ["Member_H1", "Member_G1", partnerA, partnerB]))
    // the pitch made every bot's throw; every person's carries the stamp
    let acts = try #require(fake.match?.acts)
    #expect(acts.count == made && acts.filter(\.srv).count == cpuThrows)
    for a in acts where !a.srv {
      let node = try JSONNode.parse(a.a)
      #expect(node["at"]?["min"]?.int == 9, "\(node["type"]?.string ?? "")")
    }
  }

  /// The pitch gives up a side nobody has been on for a week. No member may send that for
  /// them, so it is taken as the pitch's own, once, and never asked for again.
  @Test func aSideThePitchGivesUpEndsTheGameHere() async throws {
    let fake = FakePitch()
    fake.botsThrow = false
    let host = try await player(fake, "Member_H1")
    let guest = try await player(fake, "Member_G1")
    defer {
      host.close()
      guest.close()
    }
    #expect(try await host.prepareLobby(options: ["togo": "off"]))
    try await host.joinTeam("A")
    try await guest.joinTeam("B")
    try await eventually { host.pitch.version == 3 }
    #expect(try await host.start(seed: 1717, at: Self.stampedStart))
    try await eventually { guest.state == .match }
    #expect(host.served && guest.served)
    fake.givesUp("A")
    try await eventually { host.sequence == 1 && guest.sequence == 1 }
    for one in [host, guest] {
      #expect(try JSONNode.parse(one.need)["kind"]?.string == "over")
      #expect(try hash(one) == fake.match?.h)
      #expect(one.outOfStep == nil)
    }
    #expect(fake.links.allSatisfy { $0.sent("resync").isEmpty })
  }
}

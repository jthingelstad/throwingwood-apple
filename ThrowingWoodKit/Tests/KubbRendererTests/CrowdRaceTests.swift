import Foundation
import Testing
@testable import KubbPitch
@testable import KubbRenderer

/// King Race with more than two in it (the web's speed/words.ts, race.ts and pages.ts).
@MainActor @Suite struct CrowdRaceTests {
  static func race(_ lanes: [String: String], phase: String = "race", how: String? = nil, winner: String? = nil, me: String? = "A") throws -> RaceScore {
    let names = ["Plucky Pine", "Brave Birch", "Calm Cedar", "Happy Hazel", "Lively Linden"]
    let all = lanes.sorted { $0.key < $1.key }.enumerated().map { i, lane in
      #""\#(lane.key)":{"name":"\#(names[i % 5])","batons":4,"clock":0,"known":0,"cpu":false,"kingOpen":false,\#(lane.value)}"#
    }.joined(separator: ",")
    func text(_ s: String?) -> String { s.map { "\"\($0)\"" } ?? "null" }
    return try JSONDecoder().decode(RaceScore.self, from: Data(
      #"{"game":"kingrace","phase":"\#(phase)","how":\#(text(how)),"winner":\#(text(winner)),"lane":\#(text(me)),"countdown":3000,"limit":300000,"kubbs":5,"lanes":{\#(all)}}"#.utf8))
  }
  private static let five = [
    "A": #""left":3,"splits":[4000,9000]"#, "B": #""left":3,"splits":[3000,8200]"#,
    "C": #""left":5,"out":"left","outAt":7000"#, "D": #""left":0,"splits":[1,2,3,4,5],"time":30000"#,
    "E": #""left":5,"out":"early","outAt":9000"#,
  ]

  @Test func theOrderIsWhoIsInFront() throws {
    let race = try Self.race(Self.five)
    #expect(race.crowd && race.led)
    #expect(race.inFront == ["D", "B", "A", "E", "C"])
    #expect(race.other("A") == "D" && race.other("D") == "B")
    let two = try Self.race(["A": #""left":5"#, "B": #""left":1"#])
    #expect(!two.crowd && !two.led && two.other("A") == "B" && two.other("B") == "A")
  }

  @Test func everybodyKeepsTheirNeighbours() throws {
    let race = try Self.race(Self.five)
    #expect([-2, -1, 1, 2].map { race.neighbour($0, of: "A") } == ["D", "E", "B", "C"])
    let three = try Self.race(Self.five.filter { $0.key < "D" })
    #expect([-2, -1, 1, 2].map { three.neighbour($0, of: "A") } == [nil, "C", "B", nil])
    let two = try Self.race(Self.five.filter { $0.key < "C" })
    #expect([-2, -1, 1, 2].map { two.neighbour($0, of: "A") } == [nil, nil, "B", nil])
  }

  @Test func theEndSaysHowFarDownYouCame() throws {
    let lost = try Self.race(Self.five, phase: "over", how: "king", winner: "D")
    #expect(lost.headline(winner: "D", me: "A") == ("Happy Hazel wins", "You came 3rd of 5"))
    #expect(lost.headline(winner: "D", me: "E") == ("Early king", "The king fell before your 5 kubbs"))
    #expect(lost.headline(winner: "D", me: "D") == ("You win", nil))
    #expect(lost.bigTime(me: "A").time == "30.00")
    let last = try Self.race(Self.five, phase: "over", how: "last", winner: "A")
    #expect(last.headline(winner: "A", me: "A") == ("You win", "The last one left"))
    #expect(last.headline(winner: "A", me: nil) == ("Plucky Pine wins", "The last one left"))
  }

  @Test func onlyTwoWithATimeCanBeTooClose() throws {
    #expect(!RaceVerdict.mayBeClose(try Self.race(Self.five, phase: "over", how: "king", winner: "D")))
    var close = Self.five
    close["A"] = #""left":0,"splits":[1,2,3,4,5],"time":30010"#
    #expect(RaceVerdict.mayBeClose(try Self.race(close, phase: "over", how: "king", winner: "D")))
  }

  @Test func ofOthersOnlyTheFirstOpenKingIsSaid() throws {
    var calls = RaceCalls()
    func open(_ ids: String) throws -> RaceScore {
      var race = try Self.race(["A": #""left":5"#, "B": #""left":5"#, "C": #""left":5"#])
      for id in ids.map(String.init) {
        let lane = #"{"name":"Calm Cedar","left":0,"batons":4,"clock":0,"known":0,"cpu":false,"kingOpen":true}"#
        race.lanes[id] = try JSONDecoder().decode(RaceScore.Lane.self, from: Data(lane.utf8))
      }
      return race
    }
    #expect(calls.hear(try open(""), me: "A", at: 9000).isEmpty)
    #expect(calls.hear(try open("B"), me: "A", at: 9000).map(\.kind) == [.open])
    #expect(calls.hear(try open("BC"), me: "A", at: 9000).isEmpty)
    #expect(calls.hear(try open("ABC"), me: "A", at: 9000).map(\.mine) == [true])
  }

  @Test func everyRivalOfElevenHasAColour() throws {
    let ids = "ABCDEFGHIJKL".map(String.init)
    let race = try Self.race(Dictionary(uniqueKeysWithValues: ids.map { ($0, #""left":5"#) }))
    #expect(Set(ids.map { race.tone($0, me: "A") }).count == 12)
    #expect(Set(ids.map { race.tone($0, me: nil) }).count == 12)
  }

  @Test func aWatcherIsShownAKubbGoingDown() throws {
    var watch = ManyWatch()
    let start = try Self.race(["A": #""left":5"#, "B": #""left":5"#, "C": #""left":5"#], me: nil)
    #expect(watch.at(start, ms: 0, now: 0) == "A")
    let hit = try Self.race(["A": #""left":5"#, "B": #""left":5"#, "C": #""left":4,"splits":[5000]"#], me: nil)
    #expect(watch.at(hit, ms: 5000, now: 5) == "C")
  }
}

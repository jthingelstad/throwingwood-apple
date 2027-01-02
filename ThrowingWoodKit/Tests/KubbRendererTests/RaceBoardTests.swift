import Foundation
import Testing
@testable import KubbPitch
@testable import KubbRenderer

@MainActor @Suite(.serialized) struct RaceBoardTests {
  /// Later keys win over the lane's own, so a test says only what differs.
  static func race(_ how: String = "king", a: String = "", b: String = "", phase: String = "over") throws -> RaceScore {
    let lanes = [("A", "Brave Birch", a), ("B", "Club Bot", b)].map { id, name, more -> String in
      var fields: [String: Any] = ["name": name, "left": 5, "batons": 4, "clock": 0, "known": 0, "cpu": id == "B", "kingOpen": false]
      let extra = (try? JSONSerialization.jsonObject(with: Data("{\(more)}".utf8)) as? [String: Any]) ?? [:]
      fields.merge(extra) { $1 }
      return "\"\(id)\":" + String(decoding: (try? JSONSerialization.data(withJSONObject: fields)) ?? Data(), as: UTF8.self)
    }.joined(separator: ",")
    return try JSONDecoder().decode(RaceScore.self, from: Data(
      #"{"game":"kingrace","phase":"\#(phase)","how":"\#(how)","lane":"A","countdown":3000,"limit":300000,"kubbs":5,"lanes":{\#(lanes)}}"#.utf8))
  }

  @Test func timesAreCutNeverRoundedUp() {
    #expect(RaceWords.clock(42_390) == "42.3")
    #expect(RaceWords.clock(67_990) == "1:07.9")
    #expect(RaceWords.finish(21_609) == "21.60")
    #expect(RaceWords.clock(300_000, digits: 0) == "5:00")
    #expect(RaceWords.finishes(21_601, 21_609) == ("21.601", "21.609"))
    #expect(RaceWords.finishes(21_601, 22_000) == ("21.60", "22.00"))
  }

  @Test func whoIsAhead() throws {
    func say(_ a: String, _ b: String) throws -> RaceWords.Standing {
      let race = try Self.race(a: a, b: b, phase: "race")
      return RaceWords.standing(race.lanes["A"]!, race.lanes["B"]!)
    }
    #expect(try say(#""splits":[1000,2000]"#, #""splits":[900]"#) == .init(lead: 1, words: "1 kubb ahead"))
    #expect(try say(#""splits":[1000]"#, #""splits":[900,1000,1100]"#) == .init(lead: -1, words: "2 kubbs behind"))
    #expect(try say(#""splits":[1000]"#, #""splits":[2400]"#) == .init(lead: 1, words: "1.4 s ahead"))
    #expect(try say(#""splits":[1000]"#, #""splits":[1050]"#) == .init(lead: 0, words: "level"))
    #expect(try say(#""splits":{}"#, "") == .init(lead: 0, words: "level"))
  }

  @Test func theEndSaysHowItWasWon() throws {
    let won = try Self.race(a: #""time":21600"#, b: #""time":22000"#)
    #expect(won.headline(winner: "A", me: "A").title == "You win")
    #expect(won.headline(winner: "A", me: nil).title == "Brave Birch wins")
    #expect(won.bigTime(me: "A").time == "21.60")
    let lost = try Self.race(a: #""left":2"#, b: #""time":22000"#)
    #expect(lost.headline(winner: "B", me: "A").title == "Club Bot wins")
    #expect(lost.bigTime(me: "A") == ("22.00", "Club Bot's time. You had 3 of 5 kubbs down."))
    let early = try Self.race("last", a: #""out":"early""#)
    #expect(early.headline(winner: "B", me: "A") == ("Early king", "The king fell before your 5 kubbs"))
    #expect(early.headline(winner: "B", me: "B").detail == "Brave Birch toppled the king early")
    #expect(early.bigTime(me: "A").time == "Out")
    // nobody has a time: the other left, or five minutes went by with the kubbs level
    #expect(try Self.race("last", b: #""out":"left""#).bigTime(me: "A") == (nil, nil))
    for me in ["A", nil] { #expect(try Self.race("dead heat").bigTime(me: me) == (nil, nil)) }
    #expect(try Self.race("time").bigTime(me: "A").time == "5:00")
    #expect(try Self.race("time").headline(winner: "A", me: "A").detail == "Most kubbs down at 5:00")
    #expect(try Self.race("dead heat").headline(winner: nil, me: "A").title == "Dead heat")
  }

  static func many(_ mine: String) throws -> RaceScore {
    let rivals = (1...7).map { n in
      let id = String(UnicodeScalar(UInt8(65 + n)))
      let out = n == 7 ? #","out":"cracked","outAt":40000,"place":8"# : ""
      return #""\#(id)":{"name":"Club Bot\#(n == 1 ? "" : " \(n)")","left":3,"batons":4,"clock":0,"known":0,"cpu":true,"kingOpen":false,"cracks":\#(n % 3),"sent":\#(n),"ko":0,"incoming":0,"field":{}\#(out)}"#
    }.joined(separator: ",")
    return try JSONDecoder().decode(RaceScore.self, from: Data(#"""
      {"game":"many","phase":"race","lane":"A","countdown":3000,"limit":300000,"kubbs":5,"order":["A","B","C","D","E","F","G","H"],
       "many":{"cracksOut":3,"pressure":2,"pressureNext":60000,"fieldMax":5,"landGap":3000,"graceUntil":0,
               "attacks":[{"from":"A","to":"D","n":1,"at":1000},{"from":"C","to":"A","n":2,"at":52000}]},
       "lanes":{"A":{"name":"Brave Birch","left":3,"batons":9,"clock":0,"known":0,"cpu":false,"kingOpen":false,\#(mine)},\#(rivals)}}
      """#.utf8))
  }

  @Test func whatLandsNextIsCountedDown() throws {
    let two = try Self.many(#""cracks":1,"place":2,"incoming":3,"field":[{"from":"C"},{"from":"D"}],"next":[{"from":"C","at":6200},{"from":"C","at":9200},{"from":"E","at":12200}]"#)
    #expect(two.next("A") == .init(lands: 3, crack: false))
    #expect(two.coming("A", at: 5000) == ("Kubb in 2", "2 more"))
    #expect(two.coming("A", at: 7000).line == "Kubb in 0" && two.danger("A") == 0)
    let nearly = try Self.many(#""cracks":2,"incoming":2,"field":[{"from":"C"},{"from":"C"},{"from":"C"},{"from":"D"}],"next":[{"from":"C","at":6000},{"from":"C","at":9000,"cracks":true,"out":true}]"#)
    #expect(nearly.next("A") == .init(lands: 1, crack: false) && nearly.danger("A") == 1)
    let full = try Self.many(#""cracks":2,"incoming":1,"field":[{"from":"C"},{"from":"C"},{"from":"C"},{"from":"C"},{"from":"D"}],"next":[{"from":"C","at":6000,"cracks":true,"out":true}]"#)
    #expect(full.coming("A", at: 5000) == ("Crack in 1", "") && full.danger("A") == 2)
    #expect(try Self.many(#""field":{},"next":{}"#).coming("A", at: 0) == ("", ""))
  }

  @Test func theRivalsInTroubleComeFirst() throws {
    let race = try Self.many(#""place":3"#)
    #expect(race.byTrouble("A") == ["C", "F", "B", "E", "D", "G", "H"])
    #expect(race.tag("B") == "1" && race.tag("C") == "2" && race.tag("A") == "BB")
    #expect(race.headline(winner: "C", me: "A") == ("Bot 2 wins", "You came 3rd of 8"))
    #expect(race.headline(winner: "A", me: "A") == ("You win", "The last one left"))
  }

  @Test func theCountToGo() {
    #expect([-3000, -2001, -2000, -1000, -1, 0, 899].map { RaceCount.word($0, countdown: 3000) } == ["3", "3", "2", "1", "1", "GO", "GO"])
    #expect(RaceCount.word(900, countdown: 3000) == nil)
  }

  @Test func onlyAFasterTimeIsTheBest() throws {
    let name = "RaceBoardTests-" + UUID().uuidString, defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    #expect(RaceBest.keep(nil, in: defaults) == nil)
    #expect(RaceBest.keep(30_000, in: defaults) == "Your first King Race time")
    #expect(RaceBest.keep(31_000, in: defaults) == "Your best 30.00")
    #expect(RaceBest.keep(28_500, in: defaults) == "New best, 1.50 faster")
    #expect(RaceBest.keep(nil, in: defaults) == "Your best 28.50")
  }
}

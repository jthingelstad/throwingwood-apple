import Foundation
import Testing

@testable import KubbPitch

/// The You and Badges tabs' words and numbers (3.1), the web's tests/ui/look-tabs.test.mjs
/// cases for `youNumbers`, `badgesOrder` and `tileLine`.
@Suite struct YouTabWordsTests {
  static var board: BadgeBoard { BadgeBoardTests.board }

  static func pitch(_ name: String, games: Int) -> PitchRecord {
    PitchRecord.read(
      try! JSONNode.parse(#"{"code":"ABCD","name":"\#(name)","games":\#(games),"mine":false}"#), needsCode: false)!
  }

  @Test func theNumbersComeFromTheBadgesCounts() {
    // 9 played, 4 won: 44%
    let n = YouTabWords.numbers(Self.board, pitches: [Self.pitch("A", games: 1), Self.pitch("B", games: 2)])
    #expect(n == YouTabWords.Numbers(games: "9", won: "44%", pitches: "2"))
    #expect(YouTabWords.numbers(nil, pitches: []) == nil)
    let none = BadgeBoard(list: BadgeBoardTests.list, known: [:])
    #expect(YouTabWords.numbers(none, pitches: nil)?.won == "0%")
    #expect(YouTabWords.numbers(none, pitches: nil)?.pitches == nil)
    // more wins than games (counters out of step) is never over 100%
    let odd = BadgeBoard(
      list: BadgeBoardTests.list, known: ["played": BadgeCount(2, 0), "winner": BadgeCount(5, 1)])
    #expect(YouTabWords.numbers(odd, pitches: nil)?.won == "100%")
    #expect(YouTabWords.count(1340) == "1,340")
  }

  @Test func theStripAndRowsWords() {
    #expect(YouTabWords.badges(1) == "1 BADGE")
    #expect(YouTabWords.badges(4) == "4 BADGES")
    #expect(YouTabWords.pitchesLine([]) == "None yet")
    let line = YouTabWords.pitchesLine([
      Self.pitch("Low", games: 1), Self.pitch("Top", games: 9), Self.pitch("Mid", games: 4),
    ])
    #expect(line == YouWords.playedMost([
      Self.pitch("Low", games: 1), Self.pitch("Top", games: 9), Self.pitch("Mid", games: 4),
    ], 2).compactMap(\.name).joined(separator: ", "))
    #expect(line.split(separator: ",").count == 2)
    // one with no name goes by its tag, never by nothing
    let bare = PitchRecord.read(
      try! JSONNode.parse(##"{"code":"ABCD","name":null,"tag":"#K7QM3RXT","games":2,"mine":true}"##), needsCode: false)!
    #expect(YouTabWords.pitchesLine([bare]) == "#K7QM3RXT")
  }

  @Test func theGridPutsTheHadFirstThenTheNearest() {
    let m = Self.board
    let order = m.tabOrder()
    #expect(order.count == m.badges.count)
    #expect(Set(order.map(\.id)).count == order.count)
    let had = m.had
    #expect(had == 4)
    #expect(order.prefix(had).allSatisfy { $0.level > 0 })
    #expect(order.dropFirst(had).allSatisfy { $0.level == 0 })
    #expect(Array(order.prefix(had)).map(\.id) == m.newest(had).map(\.id))
    // the first not had is the nearest its next level
    let next = m.nextUp().first { $0.level == 0 }
    #expect(order[had].id == next?.id)
  }

  @Test func nextUpPutsThreeLevelBadgesFirstThenTheWay() {
    let up = Self.board.nextUp()
    #expect(!up.isEmpty)
    let firstOne = up.firstIndex { $0.steps.count == 1 } ?? up.count
    #expect(up.prefix(firstOne).allSatisfy { $0.steps.count > 1 })
    let pcts = up.prefix(firstOne).map { BadgeBoard.progress($0).pct }
    #expect(pcts == pcts.sorted(by: >))
  }

  @Test func aTileSaysItsLevelAndTheWay() throws {
    let double = try #require(Self.board.badge("double"))
    let pro = try #require(double.levels[2])
    #expect(BadgeBoard.tileLine(double) == "Club · 25 of \(pro)")
    let streak = try #require(Self.board.badge("winStreak"))
    #expect(BadgeBoard.tileLine(streak) == "2 of 3")
    let none = BadgeBoard(list: BadgeBoardTests.list, known: [:])
    #expect(BadgeBoard.tileLine(try #require(none.badge("double"))) == BadgeWords.notYet)
    #expect(BadgeBoard.nextLevel(streak) == "Beginner")
    #expect(BadgesTabWords.next("Win streak", "Beginner") == "Next: Win streak · Beginner")
    #expect(BadgesTabWords.count(4, of: 27) == "4 of 27")
  }
}

import Foundation
import KubbEngine
import Testing

@testable import KubbPitch

/// The Badges board and the moment's words (Throwing Wood 2.1.2), the web's
/// tests/ui/badges-board.test.mjs case for case.
@Suite(.tags(.everyChange)) struct BadgeBoardTests {
  static let list: BadgeList = {
    let engine = try! Engine(appVersion: "0.0-test")
    return BadgeList.of(engine)!
  }()

  /// The board's example player: 25 doubles (Club), 3 triples, 9 played, 4 wins, a best run of 2.
  static let known: [String: BadgeCount] = [
    "double": BadgeCount(25, 2), "triple": BadgeCount(3, 1), "played": BadgeCount(9, 1),
    "winner": BadgeCount(4, 1), "winStreak": BadgeCount(2, 0),
  ]
  static let earned: [String: [String: Double]] = [
    "double": ["beginner": 1_763_683_200, "club": 1_765_000_000], "triple": ["beginner": 1_764_000_000],
    "played": ["beginner": 1_763_000_000], "winner": ["beginner": 1_764_500_000],
  ]
  static var board: BadgeBoard { BadgeBoard(list: list, known: known, earned: earned) }

  @Test func everyBadgeHasWordsForWhatItCounts() {
    #expect(!Self.list.badges.isEmpty)
    for b in Self.list.badges { #expect(BadgeWords.units[b.id] != nil, "no words for \(b.id)") }
    #expect(BadgeWords.count("double", 25) == "25 doubles")
    #expect(BadgeWords.count("double", 1) == "1 double")
    #expect(BadgeWords.count("someNewBadge", 3) == "3")
    #expect(BadgeWords.count("threeCountries", 5) == "5 matches")
  }

  @Test func theModel() {
    let m = Self.board
    #expect(m.of == m.badges.count * 3)
    #expect(m.of == 63)
    #expect(m.levels == 5)
    #expect(m.started == 5)
    #expect(m.families.map(\.id) == Self.list.families)
    #expect(m.families.first?.name == "THROWS")
    #expect(m.badge("double")?.level == 2)
    #expect(m.badge("double")?.count == 25)
    let none = BadgeBoard(list: Self.list, known: [:])
    #expect(none.levels == 0)
    #expect(none.started == 0)
    #expect(BadgeWords.levels(m.levels, of: m.of) == "5 of 63 levels")
  }

  @Test func theWayToTheNextLevel() throws {
    let double = try #require(Self.board.badge("double"))
    let pro = try #require(double.levels[2]), club = try #require(double.levels[1])
    let p = BadgeBoard.progress(double)
    #expect(p.next == "pro")
    #expect(p.toNext == "25 of \(pro) to Pro")
    #expect(p.more == "\(pro - 25) more to Pro")
    #expect(p.pct == Int((100 * Double(25 - club) / Double(pro - club)).rounded()))
    let streak = try #require(Self.board.badge("winStreak"))
    #expect(BadgeBoard.progress(streak).toNext == "2 of 3 to Beginner")
    let done = BoardBadge(
      id: "double", family: "throws", name: "Double", words: nil, levels: double.levels, count: 999, level: 3,
      earned: [:])
    #expect(BadgeBoard.progress(done) == BadgeProgress(pct: 100, next: nil, toNext: nil, more: nil))
  }

  @Test func theFourNewest() {
    #expect(Self.board.newest(4).map(\.id) == ["double", "winner", "triple", "played"])
    #expect(Self.board.newest(2).count == 2)
  }

  @Test func whenALevelCame() {
    #expect(BadgeWords.reachedOn(1_763_683_200).range(of: #"^Reached 2[01] Nov$"#, options: .regularExpression) != nil)
    #expect(BadgeWords.reachedOn(nil) == "Reached")
  }

  @Test func theMomentsLeadOrdinalsAndAlsoCloser() {
    let played = BadgeChange(id: "played", family: "matches", name: "Played", from: nil, to: "beginner")
    let double = BadgeChange(id: "double", family: "throws", name: "Double", from: "beginner", to: "club")
    #expect(BadgeBoard.topChange([played, double]) == double)
    #expect(BadgeBoard.topChange([]) == nil)
    for (n, s) in [
      (1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"), (11, "11th"), (12, "12th"), (13, "13th"), (20, "20th"),
      (21, "21st"), (102, "102nd"),
    ] { #expect(BadgeWords.ordinal(n) == s) }
    #expect(
      "\(BadgeWords.nth(20, "double")) \(BadgeWords.again("pro"))"
        == "Your 20th double. The bar starts again toward Pro.")
    let closer = Self.board.alsoCloser([double])
    #expect(closer.count == 2)
    #expect(closer.allSatisfy { $0.badge.id != "double" && $0.badge.count > 0 })
    #expect(closer[0].way.pct >= closer[1].way.pct)
  }

  @Test func myBadgesKeepWhenEachLevelCame() throws {
    let node = try JSONNode.parse(
      #"{"badges":[{"id":"double","count":25,"level":"club","earned":{"beginner":1763683200,"club":1765000000}}],"levels":2,"adornment":0}"#
    )
    let mine = MyBadges.read(node)
    #expect(mine.earned["double"]?["club"] == 1_765_000_000)
    #expect(mine.known["double"] == BadgeCount(25, 2))
  }
}

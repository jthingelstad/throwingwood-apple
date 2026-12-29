import Foundation
import KubbPitch
import Testing
@testable import KubbRenderer

/// Baseball's score, status line and end words, from views as the engine writes them.
@MainActor struct BaseballBoardTests {
  private func score(_ changes: [String: Any] = [:]) throws -> BaseballScore {
    var view: [String: Any] = [
      "id": "baseball", "rev": 1, "phase": "play", "half": "bottom", "away": "B", "inning": 3, "innings": 6,
      "batonsLeft": 4, "strikes": 1, "unlimited": false,
      "line": [
        "A": ["innings": [0, 2, 1, NSNull(), NSNull(), NSNull()], "R": 3, "K": 1, "LS": 2],
        "B": ["innings": [1, 0, 0, NSNull(), NSNull(), NSNull()], "R": 1, "K": 0, "LS": 3],
      ],
    ]
    view.merge(changes) { $1 }
    return try JSONDecoder().decode(BaseballScore.self, from: JSONSerialization.data(withJSONObject: view))
  }
  private func words(_ score: BaseballScore) -> BaseballWords {
    BaseballWords(score: score) { $0 == "A" ? "Brave Birch" : "Club Bot" }
  }
  private func lines(_ a: [Any], _ r: Int, _ k: Int, _ b: [Any], _ r2: Int, _ k2: Int) -> [String: Any] {
    ["A": ["innings": a, "R": r, "K": k, "LS": 0], "B": ["innings": b, "R": r2, "K": k2, "LS": 0]]
  }

  @Test func theLineScoreShowsTheInningBeingPlayed() throws {
    let s = try score()
    #expect(s.sides == ["B", "A"])
    #expect(s.batting == "A")
    #expect(s.cells("A").map(\.text) == ["0", "2", "1", "", "", ""])
    #expect(s.cells("A").map(\.now) == [false, false, true, false, false, false])
    #expect(!s.cells("B").contains { $0.now })
    let lag = try score(["phase": "lag"])
    #expect(lag.cells("A").allSatisfy { $0.text.isEmpty && !$0.now })
  }

  @Test func theLineUnderItSaysWhoDoesWhat() throws {
    #expect(words(try score()).status(nil) == "Bottom 3rd · Brave Birch at bat")
    #expect(words(try score(["half": "top"])).status(nil) == "Top 3rd · Club Bot at bat")
    #expect(words(try score(["strikes": 2])).status(nil) == "Bottom 3rd · Brave Birch, one strike to go")
    #expect(words(try score(["phase": "choose", "chooser": "B"])).status(nil) == "Club Bot won the lag")
    #expect(words(try score()).lag(wonBy: "A") == "Brave Birch won the lag and bats last")
    #expect(words(try score()).lag(wonBy: "B") == "Club Bot won the lag and bats first")
    let off = try score(["phase": "throwoff", "throwoff": ["round": 2, "A": NSNull(), "B": "hit"]])
    #expect(words(off).status(nil) == "Throw-off, round 2 · Brave Birch")
  }

  /// Several on a side: the line says whose throw it is, and a sentence "Your side" (the web's words.ts).
  @Test func aSideOfSeveralIsYourSide() throws {
    let s = try score(["events": [["kind": "half", "side": "B", "runs": 0, "why": "strikes"]]])
    let mine = BaseballWords(score: s, batter: "Birk") { $0 == "A" ? SeatWords.yourSide : SeatWords.otherSide }
    #expect(mine.status(nil) == "Bottom 3rd · Birk at bat")
    #expect(mine.lag(wonBy: "A") == "Your side won the lag and bats last")
    let event = try #require(s.event("half"))
    let half = try #require(mine.halfCard(event, need: nil))
    #expect(half.rows.first?.text == "No runs for the other side this half.")
    let over = BaseballWords(score: try score(["phase": "over", "how": "resigned", "inning": 4])) { $0 == "A" ? SeatWords.yourSide : SeatWords.otherSide }
    #expect(over.finish(winner: "B", me: "A").line == "Your side resigned in the 4th.")
  }

  @Test func theFinalSaysHow() throws {
    func finish(_ changes: [String: Any], _ winner: String, me: String? = "A") throws -> [String] {
      let said = words(try score(["phase": "over", "inning": 6].merging(changes) { $1 })).finish(winner: winner, me: me)
      return [said.title, said.line]
    }
    let full: [Any] = [0, 0, 0, 0, 1, 1]
    let short: [Any] = [2, 0, 0, 0, 1, NSNull()]
    #expect(try finish(["line": lines(full, 2, 0, full, 1, 0)], "A") == ["You win 2 to 1", "Six full innings."])
    let home: [String: Any] = ["line": lines(short, 3, 0, full, 2, 0)]
    #expect(try finish(home, "A")[1] == "Home led after the top of the 6th, so the bottom wasn't needed.")
    #expect(try score(home.merging(["phase": "over", "inning": 6]) { $1 }).cells("A").last?.text == "X")
    #expect(try finish(["how": "walkoff"], "A")[1] == "A walk-off in the bottom of the 6th.")
    #expect(try finish(["how": "resigned", "inning": 4], "B") == ["Club Bot wins", "You resigned in the 4th."])
    #expect(try finish(["how": "kings", "line": lines(full, 2, 1, full, 2, 0)], "A")
      == ["You win on kings", "Tied 2 to 2 after six. One king to no settles it."])
    #expect(try finish(["how": "throwoff", "throwoff": ["round": 3], "line": lines(full, 2, 0, full, 2, 0)], "B", me: nil)
      == ["Club Bot wins the throw-off", "Tied 2 to 2 after six, and level on kings. Settled in round 3."])
  }

  @Test func theEnginesOwnViewReadsWhole() throws {
    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    let g = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try g.begin(.init(mode: .baseball, computer: "pro", innings: 9, seed: 13))
    #expect(g.score?.phase == "lag")
    try g.board.resign()
    let s = try #require(g.score)
    #expect(s.how == "resigned")
    #expect(s.cells("A").count == 9)
    #expect(s.box?["A"] != nil && s.box?["B"] != nil)
    print("teams", g.board.need?.teams ?? [:])
  }
}

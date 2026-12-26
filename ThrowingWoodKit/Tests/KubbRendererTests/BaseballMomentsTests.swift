import Foundation
import KubbPitch
import Testing
@testable import KubbRenderer

/// What Baseball says over the pitch after a throw, and how the game waits for it.
@MainActor struct BaseballMomentsTests {
  private func score(_ events: [[String: Any]], _ changes: [String: Any] = [:]) throws -> BaseballScore {
    var view: [String: Any] = [
      "id": "baseball", "rev": 1, "phase": "play", "half": "bottom", "away": "B", "inning": 3, "innings": 6,
      "batonsLeft": 4, "strikes": 1, "unlimited": false, "events": events,
      "line": [
        "A": ["innings": [0, 2, 4, NSNull(), NSNull(), NSNull()], "R": 6, "K": 1, "LS": 2],
        "B": ["innings": [1, 0, 0, NSNull(), NSNull(), NSNull()], "R": 1, "K": 0, "LS": 3],
      ],
    ]
    view.merge(changes) { $1 }
    return try JSONDecoder().decode(BaseballScore.self, from: JSONSerialization.data(withJSONObject: view))
  }
  private func words(_ score: BaseballScore) -> BaseballWords {
    BaseballWords(score: score) { $0 == "A" ? "Brave Birch" : "Club Bot" }
  }
  private func half(_ s: BaseballScore) -> BaseballHalf? { s.event("half").flatMap { words(s).halfCard($0, need: nil) } }
  private func said(_ events: [[String: Any]], _ changes: [String: Any] = [:]) throws -> [[String?]] {
    let s = try score(events, changes)
    return (s.events?.list ?? []).compactMap { words(s).flash($0) }.map { [$0.word, $0.sub] }
  }

  @Test func aWordStandsOverTheKingAndNeverLeavesTheScreen() {
    let tv = CGSize(width: 1920, height: 1080), phone = CGSize(width: 402, height: 874)
    #expect(BaseballWords.aside(king: 1100, in: tv) == 140)
    // a close view on a TV: the king far to a side, or out of the picture
    #expect(BaseballWords.aside(king: 1850, in: tv) == 0)
    #expect(BaseballWords.aside(king: -700, in: tv) == 0)
    #expect(BaseballWords.aside(king: 260, in: phone) == 0)
  }

  @Test func eachThrowHasItsWord() throws {
    #expect(try said([["kind": "run", "side": "A", "count": 1]]) == [["Run!", "+1 · 4 this inning"]])
    #expect(try said([["kind": "run", "side": "A", "count": 4]]) == [["4 runs!", "Brave Birch +4"]])
    #expect(try said([["kind": "king", "side": "A", "rebound": true]]) == [["King!", "On the rebound · +1 run · +1 king"]])
    #expect(try said([["kind": "early", "side": "A", "to": "B"]]) == [["Early king", "Club Bot gets a run and a king"]])
    #expect(try said([["kind": "strike", "n": 1, "why": "miss"]]) == [["Strike 1", "Two left"]])
    #expect(try said([["kind": "strike", "n": 2, "why": "king"]]) == [["Strike 2", "Missed the king"]])
    #expect(try said([["kind": "strike", "n": 2, "why": "miss"], ["kind": "half", "side": "A", "runs": 0, "why": "batons"]])
      == [["Strike 2", nil]])
    // the strike says it for the base too
    #expect(try said([["kind": "returned", "why": "base"], ["kind": "strike", "n": 1, "why": "base"]]).count == 1)
    #expect(try said([["kind": "refill"]]) == [["Six more", "The last inning never runs dry"]])
    #expect(try said([["kind": "half", "side": "A", "runs": 1, "why": "walkoff"], ["kind": "final", "winner": "A"]])
      == [["Walk-off!", "Brave Birch wins it in the last inning"]])
    #expect(try said([["kind": "throwoff", "side": "A", "round": 1, "result": "miss"], ["kind": "throwoff", "round": 2]])
      == [["Miss", "Still tied"], ["Round 2", "All square. One baton each again"]])
    #expect(try said([["kind": "field", "side": "A", "count": 2]]).isEmpty)
  }

  @Test func theCardSaysWhatEndedAHalfAndWhatComesNext() throws {
    let s = try score([["kind": "half", "side": "B", "runs": 0, "why": "strikes"]],
      ["phase": "place", "place": ["side": "A", "kubb": "k1", "left": 2, "at": ["x": 0, "y": 0],
                                    "free": [["x0": -2.5, "y0": 0, "x1": 2.5, "y1": 0]]]])
    let card = try #require(half(s))
    #expect(card.eyebrow == "Three strikes" && card.title == "Middle of the 3rd" && card.go == "Bottom of the 3rd")
    #expect(card.rows.map(\.text) == ["No runs for Club Bot this half.",
      "Two field kubbs were left standing. Brave Birch places them on the baseline, then bats."])
    #expect(card.long)
    let end = try score([["kind": "half", "side": "A", "runs": 2, "why": "batons"]], ["half": "top", "inning": 4])
    let next = try #require(half(end))
    #expect(next.title == "End of the 3rd" && next.go == "Top of the 4th")
    #expect(next.rows.first?.text == "Two runs for Brave Birch this half.")
    let last = try score([["kind": "half", "side": "B", "runs": 0, "why": "strikes"]], ["inning": 6, "unlimited": true,
      "line": ["A": ["innings": [0, 0, 0, 0, 0, 0], "R": 0, "K": 0, "LS": 0], "B": ["innings": [2, 0, 0, 0, 0, 0], "R": 2, "K": 0, "LS": 0]]])
    #expect(half(last)?.rows.last?.text
      == "Brave Birch needs two to tie and three to win. No limit on batons.")
    let over = try score([["kind": "half", "side": "A", "runs": 1, "why": "walkoff"], ["kind": "final", "winner": "A"]])
    #expect(half(over) == nil)
  }

  @Test func theyWaitForEachOtherAndTheGameWaitsForThem() throws {
    let m = BaseballMoments()
    m.see(try score([["kind": "run", "side": "A", "count": 1]]), need: nil)
    #expect(!m.holding)  // the one a game is opened on is not said
    let next = try score([["kind": "strike", "n": 3, "why": "miss"], ["kind": "half", "side": "A", "runs": 0, "why": "strikes"]],
                         ["half": "top", "inning": 4])
    m.see(next, need: nil)
    #expect(m.holding && !m.card)
    let first = m.shown?.id
    m.see(next, need: nil)
    #expect(m.shown?.id == first)
    for _ in 0..<12 { m.tick(0.1) }
    #expect(m.card)
    m.read(true)
    for _ in 0..<200 { m.tick(0.1) }
    #expect(m.card && m.reading)  // the box score is being read
    m.read(false)
    for _ in 0..<200 { m.tick(0.1) }
    #expect(m.card && !m.reading)  // and then the card waits for its button
    #expect(m.skip() && !m.holding && !m.skip())
    m.see(try score([["kind": "king", "side": "B"]], ["half": "top", "inning": 4]), need: nil)
    #expect(m.cheers == 1)
    m.reset()
    #expect(!m.holding)
  }

  /// A whole stretch against the computer: "Play ball!" waits for nobody, and every half
  /// that ends has its one card, with nothing moving under it.
  @Test func aGameSaysEachOfThemOnce() throws {
    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    let opening = try #require(HandGame.testThrow("lost"))
    let g = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try g.begin(.init(mode: .baseball, seed: opening.seed))
    var now = 0.0, cards: [String] = [], words = 0, last = 0, played = false
    for _ in 0..<60_000 where cards.count < 3 {
      now += 1.0 / 20
      try g.tick(dt: 1.0 / 20, at: now)
      if g.board.playing { try g.board.skipPlayback(); continue }
      _ = g.canThrow
      if g.moments.opening != nil { played = true; #expect(!g.moments.holding) }
      if let shown = g.moments.shown {
        #expect(!g.canThrow && !g.raising && !g.choosing)
        if shown.id != last {
          last = shown.id
          if g.moments.card { cards.append("\(shown.score.half ?? "") \(shown.score.inning)") } else { words += 1 }
          let hash = try g.board.engine.hash()
          try g.tick(dt: 1.0 / 20, at: now)
          #expect(try g.board.engine.hash() == hash)
        }
        try g.proceed()
      } else if g.canThrow {
        let contact = try #require(g.board.beginMeterInput())
        let timing = try #require(g.board.dial.timing)
        _ = try g.board.applyHand(opening.hand(timing), contact: contact, lesson: false)
      } else if g.raising || g.placing || g.board.raiseShowing { try g.proceed() }
      else if g.choosing { try g.bat(first: true) }
    }
    #expect(played && words > 0)
    #expect(cards == ["bottom 1", "top 2", "bottom 2"])
    try g.close()
  }
}

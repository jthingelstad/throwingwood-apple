import Foundation
import Testing

@testable import KubbRenderer

/// The end card's words (the MatchEnd board), the web's src/ui/end-card.js `endSentence`
/// and `endTitle` and src/game/end-sides.js `soloSides`.
@Suite struct EndWordsTests {
  let names = ["A": "Marta Lindqvist", "B": "Club Bot"]

  @Test func theKingToppledSaysWhatWasLeft() {
    let s = EndWords.sentence(
      winner: "A", turns: 9, how: "Marta Lindqvist toppled the king", standing: ["A": 2, "B": 0],
      names: names, me: "A")
    #expect(s == "You toppled the king on turn 9. Club Bot had 2 kubbs left.")
    let one = EndWords.sentence(
      winner: "A", turns: 9, how: "x toppled the king", standing: ["A": 1], names: names, me: nil)
    #expect(one == "Marta Lindqvist toppled the king on turn 9. Club Bot had 1 kubb left.")
  }

  @Test func theLosersEndsNameTheLoser() {
    let early = EndWords.sentence(
      winner: "B", turns: 4, how: "Marta Lindqvist hit the king too soon", standing: ["B": 3], names: names,
      me: "A")
    #expect(early == "You hit the king too soon on turn 4.")
    let resigned = EndWords.sentence(
      winner: "A", turns: 6, how: "Club Bot resigned", standing: nil, names: names, me: "A")
    #expect(resigned == "Club Bot resigned on turn 6.")
    let kubb = EndWords.sentence(
      winner: "A", turns: 7, how: "Club Bot toppled the king with a kubb", standing: ["A": 4], names: names, me: "A")
    #expect(kubb == "Club Bot toppled the king with a kubb on turn 7.")
  }

  @Test func anEndItDoesNotKnowIsSaidAsIs() {
    #expect(EndWords.sentence(winner: "A", turns: 3, how: "Time ran out", standing: nil, names: names, me: "A")
      == "Time ran out on turn 3.")
    #expect(EndWords.sentence(winner: nil, turns: nil, how: "Drawn", standing: nil, names: names, me: nil) == "Drawn")
  }

  @Test func theTitleIsYoursOrTheWinnersShortName() {
    var sides = EndSides()
    sides.people["A"] = [EndPerson(name: "Kai Halvorsen", short: "Kai", face: .guest, kind: .member(id: "k", card: nil))]
    sides.people["B"] = [EndPerson(name: "Brave Birch", face: .guest, kind: .me)]
    sides.me = "B"
    #expect(EndWords.title(winner: "A", me: "B", sides: sides.people, names: [:]) == "Kai wins")
    #expect(EndWords.title(winner: "B", me: "B", sides: sides.people, names: [:]) == "You win!")
    #expect(sides.order == ["B", "A"])
  }

  @Test func soloSidesFromTheStart() {
    let start = #"""
      {"opts":{"teams":{"A":{"name":"Team A","players":[{"name":"Brave Birch"},{"name":"Club Bot","cpu":true,"level":"club"}]},
      "B":{"name":"Computer","players":[{"name":"Computer","level":"pro"}]}},"cpu":["B"]}}
      """#
    let s = EndSides.solo(start: start, name: "Marta", face: .card(king: "day"))
    #expect(s.me == "A")
    #expect(s.people["A"]?.map(\.name) == ["Marta", "Club Bot"])
    #expect(s.people["B"]?.map(\.name) == ["Pro Bot"])
    #expect(s.people["B"]?.first?.face == .bot(level: "pro"))
    #expect(s.names["A"] == "Marta & Club Bot")
    #expect(s.names["B"] == "Pro Bot")
  }

  /// A side of three or more is named as the web names it (sideNamesOf).
  @Test func aSideOfThreeHasCommas() {
    let start = #"""
      {"opts":{"teams":{"A":{"name":"Team A","players":[{"name":"Brave Birch"}]},
      "B":{"name":"Team B","players":[{"name":"Pro Bot","cpu":true,"level":"pro"},{"name":"Club Bot","cpu":true,"level":"club"},
      {"name":"Club Bot 2","cpu":true,"level":"club"}]}}}}
      """#
    let s = EndSides.solo(start: start, name: "Marta", face: .guest)
    #expect(s.names["B"] == "Pro Bot, Club Bot & Club Bot 2")
  }

  @Test func aReplaysBotHasItsLevel() {
    let teams = ["A": "Mossy Fern", "B": "Computer"]
    #expect(EndSides.watched(teams: teams, level: "pro").people["B"]?.first?.kind == .bot(level: "pro"))
    #expect(EndSides.watched(teams: teams).people["B"]?.first?.kind == .bot(level: "club"))
  }

  @Test func aSharedMatchHasNoYou() {
    let sides = EndSides.watched(teams: ["A": "Mossy Fern", "B": "Pro Bot"])
    #expect(sides.me == nil)
    #expect(sides.order == ["A", "B"])
    #expect(sides.people["A"]?.first?.name == "Mossy Fern")
    #expect(sides.people["B"]?.first?.kind == .bot(level: "pro"))
    #expect(EndWords.title(winner: "A", me: sides.me, sides: sides.people, names: sides.names) != EndWords.youWin)
  }
}

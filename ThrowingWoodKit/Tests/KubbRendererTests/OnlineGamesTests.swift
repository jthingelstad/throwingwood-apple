import Foundation
import Testing

@testable import KubbRenderer

// Your online games (OnlineGames.swift; the web's src/net/history.js): kept on the
// device, one line a game, newest first, each with its own link.
// ci-reads: PitchSession
@MainActor @Suite(.tags(.fullMatch)) struct OnlineGamesTests {
  private func store() -> UserDefaults {
    let name = "OnlineGamesTests.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    return d
  }

  @Test func aGameIsKeptAtItsStartAndGivenItsResultOnce() {
    let d = store()
    let names = ["A": "Brave Birch", "B": "Lucky Larch"]
    OnlineGames.started(code: "mapkubb2abcd", n: 1, side: "A", names: names, now: 1000, in: d)
    // a reconnect keeps the start
    OnlineGames.started(code: "mapkubb2abcd", n: 1, side: "A", names: names, now: 5000, in: d)
    OnlineGames.started(
      code: "mapkubb2abcd", n: 2, side: "A", names: names, of: 3, game: 2, now: 9000, in: d)
    var all = OnlineGames.list(d)
    #expect(all.map(\.n) == [2, 1], "newest first")
    #expect(all[1].at == 1000)
    #expect(all[1].end == nil)
    OnlineGames.ended(code: "mapkubb2abcd", n: 1, winner: "B", now: 4000, in: d)
    OnlineGames.ended(code: "mapkubb2abcd", n: 1, winner: "A", now: 6000, in: d)
    all = OnlineGames.list(d)
    #expect(all[1].winner == "B", "the first result stays")
    #expect(all[1].end == 4000)
    #expect(all[0].url.absoluteString == "https://play.throwingwood.com/p/mapkubb2abcd#2")
    #expect(OnlineGameWords.result(all[1]) == "You lost")
    #expect(OnlineGameWords.result(all[0]) == "Game 2 of best of 3 · Not finished")
    #expect(OnlineGameWords.teams(all[0], passes: { $0 == "Brave Birch" }) == "Brave Birch vs Team B")
  }

  @Test func atMostTwoHundredAndNothingOutOfShape() {
    let d = store()
    for n in 1...205 {
      OnlineGames.started(code: "mapkubb2abcd", n: n, side: "B", names: [:], now: n, in: d)
    }
    let all = OnlineGames.list(d)
    #expect(all.count == OnlineGames.mostKept)
    #expect(all.first?.n == 205)
    OnlineGames.started(code: "not a code", n: 1, side: "A", names: [:], in: d)
    OnlineGames.started(code: "mapkubb2abcd", n: 0, side: "A", names: [:], in: d)
    #expect(OnlineGames.list(d).count == OnlineGames.mostKept)
    OnlineGames.forget(in: d)
    #expect(OnlineGames.list(d).isEmpty)
  }

  @Test func theNamesTheMatchShowedAreKept() {
    let d = store()
    OnlineGames.started(
      code: "mapkubb2abcd", n: 1, side: "A", names: ["B": "Computer"], shown: ["B": "Club Bot", "Z": "Nobody"], in: d)
    #expect(OnlineGames.list(d).first?.shown == ["B": "Club Bot"])
  }

  /// A race has twelve lanes, A to L (engine 4.3).
  @Test func theLastLaneOfARaceIsKept() {
    let d = store()
    OnlineGames.started(code: "mapkubb2abcd", n: 1, side: "L", names: ["L": "Brave Birch", "M": "Nobody"], in: d)
    OnlineGames.ended(code: "mapkubb2abcd", n: 1, winner: "L", now: 4000, in: d)
    let kept = OnlineGames.list(d).first
    #expect(kept?.side == "L" && kept?.winner == "L")
    #expect(kept?.names == ["L": "Brave Birch"])
  }

  @Test func aGameLinkNamesItsGame() {
    #expect(PitchLink.game(in: "https://play.throwingwood.com/p/mapkubb2abcd#2") == 2)
    #expect(PitchLink.game(in: "https://play.throwingwood.com/p/mapkubb2abcd") == nil)
    #expect(PitchLink.game(in: "https://play.throwingwood.com/p/mapkubb2abcd#0") == nil)
    #expect(PitchLink.game(in: "https://play.throwingwood.com/p/mapkubb2abcd#x") == nil)
    #expect(PitchLink("https://play.throwingwood.com/p/mapkubb2abcd#2")?.code == "mapkubb2abcd")
  }
}

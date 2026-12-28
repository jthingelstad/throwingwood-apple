import Foundation
import Testing

@testable import KubbPitch

/// Your profile's pitches and the full Your pitches list (the 3.0 polish's Profile and
/// YourPitches boards; the web's src/ui/you.js `groupPitches`, `yourLine`, `playedMost`,
/// `profileLine`), and a kept game's seats (`tag/<TAG>`).
@Suite struct YourPitchesListTests {
  static func record(_ fields: String) throws -> PitchRecord { try PitchCardTests.record(fields) }
  let now = PitchCardTests.now
  let cal = PitchCardTests.chicago
  func ms(_ d: Int) -> Int { PitchCardTests.ms(d) }

  @Test func theWordsAreTheWebs() {
    #expect(YouWords.yourLead(1) == "1 pitch. The ones you made come first.")
    #expect(YouWords.yourLead(33) == "33 pitches. The ones you made come first.")
    #expect(YouWords.showMore(14) == "SHOW 14 MORE")
    #expect(YouWords.fadesIn(1) == "Closes in 1 day" && YouWords.fadesIn(9) == "Closes in 9 days")
    #expect(YouWords.madeByYou == "Made by you" && YouWords.playedOn == "Played on" && YouWords.followingGroup == "Following")
    #expect(YouWords.groupShows == 10)
  }

  @Test func aPitchIsInOneGroupMadeBeatsPlayedBeatsFollowing() throws {
    let made = try Self.record(#""mine":true,"played":true,"followed":true"#)
    let played = try Self.record(#""plays":3,"followed":true"#)
    let followed = try Self.record(#""followed":true"#)
    let none = try Self.record(#""games":1"#)
    let g = YouWords.group([followed, made, none, played])
    #expect(g.made == [made] && g.played == [played] && g.following == [followed])
  }

  @Test func eachGroupSaysItsOwnLine() throws {
    let made = try Self.record(#""mine":true,"mode":"nearby","pin":true,"last":\#(ms(10))"#)
    #expect(YouWords.yourLine(made, group: .made, sceneName: "Beach", now: now, calendar: cal).text
      == "Beach · Last game today · Open, nearby · PIN")
    let fresh = try Self.record(#""mine":true,"mode":"invite""#)
    #expect(YouWords.yourLine(fresh, group: .made, sceneName: "Court", now: now, calendar: cal).text
      == "Court · No games yet · Invite")
    let nowMs = Int(now.timeIntervalSince1970 * 1000)
    let soon = try Self.record(#""mine":true,"mode":"open","fadesAt":\#(nowMs + 8 * 86_400_000 + 1000)"#)
    let line = YouWords.yourLine(soon, group: .made, sceneName: "Mars", now: now, calendar: cal)
    #expect(line.text == "Mars · Closes in 9 days without a game" && line.fades == "Closes in 9 days")
    let far = try Self.record(#""mine":true,"mode":"open","fadesAt":\#(nowMs + 60 * 86_400_000)"#)
    #expect(YouWords.yourLine(far, group: .made, sceneName: "Mars", now: now, calendar: cal).fades == nil)
    let faded = try Self.record(#""mine":true,"faded":\#(ms(1))"#)
    #expect(YouWords.yourLine(faded, group: .made, sceneName: "Park", now: now, calendar: cal).text == "Park · Closed")
    let played = try Self.record(#""plays":4,"last":\#(ms(9))"#)
    #expect(YouWords.yourLine(played, group: .played, sceneName: "Snow", now: now, calendar: cal).text
      == "Snow · You played 4 · yesterday")
    let followed = try Self.record(#""followed":true,"last":\#(ms(8))"#)
    #expect(YouWords.yourLine(followed, group: .following, sceneName: "Park", now: now, calendar: cal).text
      == "Park · Last game Tuesday")
  }

  @Test func theProfileShowsTheMostPlayedWithTheirLines() throws {
    let a = try Self.record(#""mine":true,"plays":2,"last":\#(ms(10))"#)
    let b = try Self.record(#""plays":4,"last":\#(ms(9))"#)
    let c = try Self.record(#""followed":true,"last":\#(ms(8))"#)
    let d = try Self.record(#""plays":2,"last":\#(ms(1))"#)
    #expect(YouWords.playedMost([a, c, d, b]) == [b, a, d])
    #expect(YouWords.profileLine(a, sceneName: "Beach", now: now, calendar: cal) == "Beach · made it · last game today")
    #expect(YouWords.profileLine(b, sceneName: "Snow", now: now, calendar: cal) == "Snow · yesterday")
    #expect(YouWords.profileLine(c, sceneName: "Park", now: now, calendar: cal) == "Park · following · Tuesday")
    #expect(YouWords.profileNote(b) == "4 games" && YouWords.profileNote(c) == nil)
    let none = try Self.record(#""mine":true"#)
    #expect(YouWords.profileLine(none, sceneName: nil, now: now, calendar: cal) == "made it · no games yet")
  }

  @Test func aKeptGamesSeatsCarryTheirLevelWithYouAndGone() throws {
    let answer = try JSONNode.parse(
      ##"{"kind":"game","game":{"tag":"#QJ7MYP23","n":3,"at":1765400000000,"result":{"winner":"A","turn":11},"players":[{"side":"A","name":"Jolly Pine","tag":"#K7QM3RXT","withYou":14},{"side":"B","name":"Club Bot","bot":true,"level":"club"},{"side":"B","name":null,"tag":"#PM5PQ9BJ","gone":true},{"side":"B","name":"Odd","bot":true,"level":"kid","withYou":-2}]}}"##)
    let game = try #require(TagGame.read(answer))
    #expect(game.players[0].withYou == 14 && game.players[0].gone == false)
    #expect(game.players[1].bot && game.players[1].level == "club")
    #expect(game.players[2].gone && game.players[2].name == nil && game.players[2].tag == "#PM5PQ9BJ")
    #expect(game.players[3].level == nil && game.players[3].withYou == nil)
  }
}

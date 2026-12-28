import Foundation
import Testing

@testable import KubbPitch

/// Your pitches and a pitch's card (3.0; the web's src/ui/playing-now.js,
/// src/ui/pitch-card.js, account.js `topPlayed` and finding.js `dayWords`, `cardOf`).
@Suite struct PitchCardTests {
  static func record(_ fields: String) throws -> PitchRecord {
    try #require(PitchRecord.read(try JSONNode.parse(#"{"code":"abcdefghjkmn","#.dropLast() + "," + fields + "}")))
  }

  @Test func theWordsAreTheWebs() throws {
    #expect(YourPitchesWords.title == "Your pitches" && YourPitchesWords.made == "YOURS")
    #expect(PitchCardWords.stakesTitle("Kelp Cove") == "Pull up stakes at Kelp Cove?")
    #expect(PitchCardWords.cancel == "CANCEL" && PitchCardWords.stakes == "PULL UP STAKES")
    #expect(PitchCardWords.games(1) == "1 game" && PitchCardWords.games(7) == "7 games")
    #expect(PitchCardWords.stakesStays(0) == "Nothing is lost from anyone's game log.")
    #expect(PitchCardWords.stakesStays(1) == "The 1 game played here stays in each player's game log.")
    #expect(PitchCardWords.stakesStays(27) == "The 27 games played here stay in each player's game log.")
    #expect(PitchCardWords.playedFacts(players: 1, games: 27) == "1 player · 27 games")
    let nearby = try Self.record(#""mode":"nearby""#)
    #expect(PitchCardWords.line(nearby) == "Nearby")
    let modes = { (m: String) in PitchCardWords.modes(try Self.record("\"modes\":\(m)")) }
    #expect(try modes(#"{"kubb":12,"speed":5,"power":0,"golf":2}"#) == "Kubb 12 · Speed Kubb 5")
    #expect(try modes(#"{"kubb":12}"#) == nil && modes("{}") == nil)
    #expect(try modes(#"{"baseball":3}"#) == "Baseball Kubb 3")
    #expect(PitchCardWords.line(try Self.record(#""quick":true"#)) == "Quick Pitch")
    #expect(PitchCardWords.line(try Self.record(#""mode":"x""#)) == "")
  }

  static var chicago: Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "America/Chicago")!
    return cal
  }
  /// Thursday 10 December 2026, noon in Chicago, and a day and hour that month.
  static let now = chicago.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
  static func ms(_ d: Int, _ h: Int = 12, month: Int = 12, year: Int = 2026) -> Int {
    Int(chicago.date(from: DateComponents(year: year, month: month, day: d, hour: h))!.timeIntervalSince1970 * 1000)
  }

  @Test func agoIsTheWebsAgoWords() {
    let ago = { (ms: Int) in YouWords.ago(ms: ms, now: Self.now, calendar: Self.chicago) }
    #expect(ago(Self.ms(10, 1)) == "today" && ago(Self.ms(9, 23)) == "yesterday")
    #expect(ago(Self.ms(6)) == "Sunday" && ago(Self.ms(1)) == "last week")
    #expect(ago(Self.ms(3, month: 10)) == "in October" && ago(Self.ms(3, month: 10, year: 2025)) == "in October 2025")
    #expect(ago(0) == "")
  }

  @Test func theFactsSayTheGamesThenTheLastOneOrYourGamesThenWhoIsOn() throws {
    let facts = { (r: PitchRecord) in PitchCardWords.facts(r, now: Self.now, calendar: Self.chicago) }
    let theirs = try Self.record(#""games":27,"last":\#(Self.ms(10)),"on":2"#)
    #expect(facts(theirs).games == "27 games" && facts(theirs).rest == ["last one today", "2 on now"])
    let played = try Self.record(#""games":27,"last":\#(Self.ms(10)),"you":{"games":4},"on":0"#)
    #expect(facts(played).rest == ["you played 4", "nobody on now"])
    let mine = try Self.record(#""mine":true,"games":1,"last":\#(Self.ms(9)),"you":{"games":4}"#)
    #expect(facts(mine).games == "1 game" && facts(mine).rest == ["last one yesterday"])
    let faded = try Self.record(#""games":3,"faded":5,"on":2"#)
    #expect(facts(faded).rest.isEmpty, "a faded pitch says nobody on")
  }

  @Test func aPlayedHereRowSaysMadeItGamesAndWhen() {
    let row = { (games: Int, maker: Bool) in
      PitchPlayersPage.Row(name: "Jolly Pine", king: nil, tag: nil, games: games, last: Self.ms(10), maker: maker, you: false)
    }
    let line = { (r: PitchPlayersPage.Row) in PitchCardWords.playerLine(r, now: Self.now, calendar: Self.chicago) }
    #expect(line(row(19, true)) == "Made it · 19 games · today")
    #expect(line(row(1, false)) == "1 game · today")
    #expect(line(row(0, true)) == "Made it · 0 games", "a maker with no games has no last game")
  }

  @Test func aPlayersPageIsReadAsStrictlyAsTheWeb() throws {
    let long = String(repeating: "x", count: 81)
    let answer = try JSONNode.parse(
      ##"{"kind":"player","tag":"#QJ7MYP23","player":{"name":"Jolly Pine","king":"snow","city":{"name":"Bemidji","region":"MN"},"earned":{"double":1765000000000,"bad":"x"},"withYou":14,"pitchesTotal":2,"pitchList":[{"code":"abcdefghjkmn","name":"Kelp Cove","scene":"beach","games":14,"made":true},{"name":""},{"name":"\##(long)"},{"tag":"#P2345678"},{"name":"A"},{"name":"B"}]}}"##)
    guard case .player(let card)? = TagAnswer.read(answer) else {
      Issue.record("not a player")
      return
    }
    #expect(card.cityLine == "Bemidji, MN" && card.withYou == 14)
    #expect(card.earned == ["double": 1_765_000_000_000])
    #expect(card.pitchList.map(\.id) == ["abcdefghjkmn", "#P2345678", "A"], "three at most, each with a name, tag or code")
    #expect(card.pitchList[0].made && card.pitchList[0].games == 14 && card.pitchesTotal == 3)
    #expect(YouWords.playerPitchLine(card.pitchList[0], sceneName: "Beach", youPlay: true)
      == "Beach · made it · 14 games · you play here too")
    #expect(YouWords.kingLine(avatar: "Snow king", city: card.cityLine) == "Snow king · Bemidji, MN")
    #expect(YouWords.kingLine(avatar: "Snow king", city: nil) == "Snow king")
  }

  @Test func theDayIsSaidAsTheWebSaysIt() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "America/Chicago")!
    // Wednesday 10 December 2026, noon in Chicago
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
    let ms = { (d: Int, h: Int) in
      Int(cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h))!.timeIntervalSince1970 * 1000)
    }
    #expect(YourPitchesWords.dayWords(ms: ms(10, 1), now: now, calendar: cal) == "today")
    #expect(YourPitchesWords.dayWords(ms: ms(9, 23), now: now, calendar: cal) == "yesterday")
    #expect(YourPitchesWords.dayWords(ms: ms(6, 12), now: now, calendar: cal) == "Sunday")
    #expect(YourPitchesWords.dayWords(ms: ms(3, 12), now: now, calendar: cal) == "3 Dec")
  }

  @Test func eachRowSaysItsLastGameAndYourPlays() throws {
    let now = Date()
    let ms = Int(now.timeIntervalSince1970 * 1000)
    #expect(YourPitchesWords.line(try Self.record(#""plays":0"#)) == "No games yet")
    #expect(YourPitchesWords.line(try Self.record(#""last":\#(ms),"plays":1"#), now: now) == "Last game today · you played 1")
    #expect(YourPitchesWords.line(try Self.record(#""last":\#(ms),"plays":4"#), now: now) == "Last game today · you played 4")
  }

  @Test func theTopThreeByYourGamesThenTheLatest() throws {
    let list = try [
      Self.record(#""name":"A","plays":2,"last":5"#), Self.record(#""name":"B","plays":9,"last":1"#),
      Self.record(#""name":"C","plays":0,"last":9"#), Self.record(#""name":"D","plays":2,"last":8"#),
      Self.record(#""name":"E","plays":1,"last":9"#),
    ]
    #expect(YourPitchesWords.topPlayed(list).map(\.name) == ["B", "D", "A"])
    #expect(YourPitchesWords.topPlayed([list[2]]).isEmpty, "never played on: no row")
  }

  @Test func aCardsPitchesAreReadAsStrictlyAsTheWeb() throws {
    let long = String(repeating: "x", count: 81)
    let node = try JSONNode.parse(
      #"{"card":{"signedIn":true,"name":"Salty Moss","king":"snow","country":"SE","pitches":["Kelp Cove","",7,"\#(long)","Frosty Lantern","Brave Birch","Salty Dock"]}}"#)
    #expect(MemberCard.of(node)?.pitches == ["Kelp Cove", "Frosty Lantern", "Brave Birch"])
    let none = try JSONNode.parse(#"{"card":{"signedIn":true,"name":"Salty Moss","pitches":"Kelp Cove"}}"#)
    #expect(MemberCard.of(none)?.pitches == [])
  }

  @Test func aPulledUpRecordIsFadedAndOtherwiseTheSame() throws {
    let p = try Self.record(#""name":"Kelp Cove","mine":true,"games":3"#)
    let gone = p.fadedNow(Date(timeIntervalSince1970: 2))
    #expect(gone.faded == 2000 && gone.name == "Kelp Cove" && gone.mine && gone.games == 3)
    let again = gone.openedAgain()
    #expect(again.faded == nil && again.name == "Kelp Cove" && again.mine)
  }

  /// A pitch with a PIN that has not let this player in (web #881): both answers say so, and
  /// a refused follow says why.
  @Test func aHiddenPitchSaysWhy() throws {
    #expect(try Self.record(#""playersHidden":true"#).playersHidden)
    #expect(try Self.record(#""playersHidden":true"#).openedAgain().playersHidden)
    #expect(try !Self.record(#""pin":true"#).playersHidden)
    #expect(PitchPlayersPage.read(try JSONNode.parse(#"{"players":[],"total":0,"next":null,"hidden":true}"#)).hidden)
    #expect(LobbyFollow.refused("pin") == "This pitch has a PIN. Play here first, then follow it.")
    #expect(LobbyFollow.refused("taken-off") == "The host took you off this pitch, so you can't follow it.")
    #expect(WatchWords.refusal("pin") == LobbyFollow.refused("pin"))
    #expect(LobbyFollow.refused(nil) == "Couldn't do that. Try again.")
  }
}

import Foundation
import Testing

@testable import KubbPitch

/// Pick a pitch, the Backyard lineup and Your games (the 3.0 polish; the web's
/// tests/net/pitch-list.test.mjs, tests/game/backyard.test.mjs and the Your games words
/// tests, case for case).
@Suite struct PitchListTests {
  static let names = ["day": "Park", "beach": "Beach", "mars": "Mars", "tournament": "Tournament", "court": "Court"]
  static func sceneName(_ id: String) -> String { names[id] ?? id }
  var cal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Chicago")!
    return c
  }
  // noon on Thursday 11 Dec 2026, Central
  let now = Date(timeIntervalSince1970: 1_765_476_000)
  func day(_ n: Double) -> Int { Int((now.timeIntervalSince1970 - n * 86_400) * 1000) }

  func row(_ json: String) throws -> PitchRow {
    let body = json.isEmpty ? "" : ",\(json)"
    return try #require(PitchRow.read(try JSONNode.parse(#"{"code":"abcdefgh2345""# + body + "}")))
  }
  func line(_ json: String, filter: PickFilter? = nil) throws -> String {
    try row(json).lineText(sceneName: Self.sceneName, now: now, filter: filter)
  }
  func q(_ query: PitchListQuery) -> [String: String] {
    var out = Dictionary(uniqueKeysWithValues: query.items.map { ($0.name, $0.value ?? "") })
    #expect(out.removeValue(forKey: "variant") == "any", "a pitch is listed whatever is played on it")
    return out
  }

  @Test func theQueryIsOnlyWhatIsSet() throws {
    #expect(q(PitchListQuery()).isEmpty)
    #expect(q(PitchListQuery(filter: .need, level: "club")) == ["filter": "need", "level": "club"])
    #expect(q(PitchListQuery(filter: .scene, scene: "mars")) == ["scene": "mars"])
    #expect(q(PitchListQuery(filter: .scene, scene: "nowhere")).isEmpty)
    #expect(q(PitchListQuery(filter: .all, scene: "mars")).isEmpty, "a scene narrows only By scene")
    #expect(q(PitchListQuery(filter: .need, scene: "mars")) == ["filter": "need"])
    let point = try #require(PitchPoint(lat: 44.98765, lon: -93.2650))
    #expect(q(PitchListQuery(filter: .near, point: point)) == ["filter": "near", "lat": "44.99", "lon": "-93.27"])
    #expect(q(PitchListQuery(filter: .all, point: point)).isEmpty, "a point goes only with Near me")
    #expect(q(PitchListQuery(q: "  kelp ", cursor: "c2")) == ["q": "kelp", "cursor": "c2"])
    #expect(PickFilter.tv.contains(.near) == false && PickFilter.tv.count == 9)
  }

  /// The web's `FILTERS` and `FILTERS_SHOWN` (src/net/pitch-list.js): three in the joined
  /// bar, the rest in MORE's card, and MORE says the one of its own that is picked.
  @Test func threeFiltersInTheBarAndTheRestUnderMore() {
    #expect(PickFilter.allCases.map(\.rawValue) == ["all", "playing", "yours", "need", "following", "played", "house", "near", "new", "scene"])
    #expect(PickFilter.bar == [.all, .playing, .yours])
    #expect(PickFilter.more == [.need, .following, .played, .house, .near, .new, .scene])
    #expect(PickFilter.bar.map(\.words) == ["All", "Playing", "Yours"])
    #expect(PickFilter.more.map(\.words) == ["Need players", "Following", "Played on", "House", "Near me", "New", "By scene"])
    #expect(PickFilter.bar.allSatisfy { !$0.isMore } && PickFilter.more.allSatisfy(\.isMore))
    #expect(PickFilter.moreWords(.all) == "More" && PickFilter.moreWords(.yours) == "More")
    #expect(PickFilter.moreWords(.near) == "Near me" && PickFilter.moreWords(.scene) == "By scene")
    #expect(PickWords.moreTitle == "More filters")
    // the TV's column keeps the same order without Near me
    #expect(PickFilter.tv.prefix(4) == [.all, .playing, .yours, .need])
  }

  @Test func aWideScreensCardSaysWhatTheLineLeavesOut() throws {
    func card(_ json: String) throws -> PitchRow.Card {
      try row(json).card(sceneName: Self.sceneName, now: now, calendar: cal)
    }
    // a game under way with a score: LIVE 3–1, friends by name, the seats and the games;
    // the line already says "2 watching" (why busy), so the facts do not
    let live = try card(
      #""why":"busy","scene":"beach","players":4,"watchers":2,"free":2,"state":"playing","score":{"A":3,"B":1},"friends":[{"name":"Birch Bandit"},{"name":"Maple Moth"}],"games":41"#
    )
    #expect(live.badge == .init(live: true, words: "Live", score: "3\u{2013}1"))
    #expect(live.facts == ["Birch Bandit, Maple Moth playing", "2 spots open", "41 games"])
    // someone waiting: no score, WAITING
    #expect(
      try card(#""players":1,"free":3,"state":"waiting","score":{"A":1,"B":0}"#).badge
        == .init(live: false, words: "Waiting", score: nil))
    // a score the pitch server would never send is left off
    #expect(try card(#""players":2,"state":"playing","score":{"A":-1,"B":"x"}"#).badge?.score == nil)
    // nobody on: no badge; the games and the last game the line has not said
    let quiet = try card(#""why":"played","games":3,"last":\#(day(40)),"playedAt":\#(day(40))"#)
    #expect(quiet.badge == nil)
    #expect(quiet.facts == ["3 games", "last game November"])
    // the open row's line has the games and the last game already
    #expect(try card(#""games":12,"last":\#(day(2))"#).facts.isEmpty)
    #expect(try card("").facts.isEmpty)
  }

  @Test func anAnswerIsReadRowByRow() throws {
    let a = PitchListPage.read(
      try JSONNode.parse(
        #"{"pitches":[{"code":"abcdefgh23"},{"code":"BAD!"},null],"next":"c2","total":41,"fallback":{"code":"hhhhcccc2222","house":true,"level":"pro","why":"house"}}"#
      ))
    #expect(a.pitches.count == 1 && a.next == "c2" && a.total == 41)
    #expect(a.fallback.count == 1 && a.fallback[0].house == "pro")
    let older = PitchListPage.read(try JSONNode.parse(#"{"fallback":[{"code":"hhhhcccc2222","house":"club"}]}"#))
    #expect(older.fallback[0].house == "club")
    #expect(PitchListPage.read(try JSONNode.parse(#"{"fallback":null}"#)).fallback.isEmpty)
    #expect(PitchListPage.read(try JSONNode.parse("{}")) == PitchListPage())
    #expect(try row(#""why":"something-new""#).why == .open)
  }

  @Test func aPitchIsItsNameElseItsHousesNameElseItsTag() throws {
    let house = ["club": "Clubhouse Green"]
    #expect(try row(#""name":"Kelp Cove""#).title(houseNames: house) == ("Kelp Cove", false))
    #expect(try row(#""house":"club""#).title(houseNames: house) == ("Clubhouse Green", false))
    #expect(try row(##""tag":"#Q8RT2MXA""##).title(houseNames: house) == ("#Q8RT2MXA", true))
    #expect(try row("").title(houseNames: house).text == "A pitch")
  }

  @Test func aPitchSaysWhichGameIsPlayedThere() throws {
    #expect(try line(#""variant":"baseball","scene":"ballpark""#) == "Baseball Kubb \u{00B7} no games yet")
    #expect(try line(#""variant":"speed","game":"many","players":3"#).hasPrefix("Kubb 99 \u{00B7} "))
    #expect(try line(#""variant":"speed","game":"kingrace""#).hasPrefix("King Race \u{00B7} "))
    // a mode this app does not carry is not a row
    #expect(PitchRow.read(try JSONNode.parse(#"{"code":"abcdefgh2345","variant":"croquet"}"#)) == nil)
  }

  @Test func aBackyardSaysWhoseItIsAndWhetherTheyAreHere() throws {
    let here = try row(#""name":"Birch Bandit","backyard":true,"here":true,"why":"here""#)
    #expect(here.lineText(sceneName: Self.sceneName, now: now) == "Backyard \u{00B7} here now")
    #expect(here.action == .join)
    #expect(try row(#""backyard":true,"here":true,"free":0,"state":"playing","players":4"#).action == .watch)
    #expect(try row(#""backyard":true"#).action == .open)
    #expect(try row(#""here":true"#).here == false, "only a Backyard has somebody at home")
    let playing = try line(#""backyard":true,"here":true,"why":"here","players":2,"variant":"power""#)
    #expect(playing == "Backyard \u{00B7} Power Kubb \u{00B7} \(PickWords.playingCount(2))")
  }

  @Test func theLineUnderANameIsTheBoards() throws {
    #expect(try line(#""scene":"beach","pin":true,"why":"friends","players":2,"friends":[{"name":"Sam"}]"#) == "Beach · PIN · Sam playing")
    #expect(try line(#""scene":"day","house":"club","why":"house","players":1"#) == "Park · House · Club · 1 playing")
    #expect(try line(#""scene":"mars","why":"need","free":1,"mode":"open","players":1"#) == "Mars · needs 1 more · Open")
    #expect(try line(#""scene":"mars","why":"need","free":10,"mode":"open","players":2,"state":"playing""#) == "Mars · 2 playing · Open")
    #expect(try line(#""scene":"day","why":"played","playedAt":\#(day(2))"#) == "Park · you played here · 2 days ago")
    #expect(try line(#""scene":"tournament","why":"busy","watchers":40,"players":4"#) == "Tournament · 4 playing · 40 watching")
    let fades = Int((now.timeIntervalSince1970 + 8.5 * 86_400) * 1000)
    #expect(try line(#""scene":"mars","why":"yours","mine":true,"fadesAt":\#(fades)"#) == "Mars · closes in 9 days")
    let iso = ISO8601DateFormatter().string(from: now.addingTimeInterval(8.5 * 86_400))
    #expect(try line(#""scene":"mars","why":"yours","mine":true,"fadesAt":"\#(iso)""#) == "Mars · closes in 9 days")
    #expect(try line(#""scene":"court","why":"yours","mine":true"#) == "Court · no games yet")
    let when = PickDates.when(ms: day(5), now: now)
    #expect(try line(#""scene":"beach","why":"open","games":9,"last":\#(day(5))"#) == "Beach · 9 games · last game \(when)")
    #expect(try line(#""scene":"day","why":"open","games":3,"km":3.6"#, filter: .near) == "Park · 3 games · 4 km")
  }

  @Test func whenWordsAreTheBoards() {
    #expect(PickDates.when(ms: day(0), now: now, calendar: cal) == "today")
    #expect(PickDates.when(ms: day(1), now: now, calendar: cal) == "yesterday")
    #expect(PickDates.when(ms: day(4), now: now, calendar: cal) == "Sunday")
    #expect(PickDates.when(ms: day(40), now: now, calendar: cal) == "November")
    #expect(PickDates.when(ms: day(400), now: now, calendar: cal) == "2024")
    #expect(PickDates.ago(ms: day(3), now: now, calendar: cal) == "3 days ago")
  }

  @Test func joinWhenASeatIsOpenWatchWhenFullElseTheCard() throws {
    #expect(try row(#""players":1,"free":1"#).action == .join)
    #expect(try row(#""house":"club","players":0"#).action == .join)
    #expect(try row(#""house":"pro","players":12,"free":0"#).action == .open)
    #expect(try row(#""players":4,"free":0,"state":"playing""#).action == .watch)
    #expect(try row(#""players":0,"free":2"#).action == .open)
    #expect(try row(#""players":2,"free":0,"state":"lobby""#).action == .open)
  }

  @Test func theOneField() throws {
    #expect(FieldIntent.of("#k7qm3rxt") == .tag("#K7QM3RXT"))
    #expect(FieldIntent.of("#nope") == .badTag)
    #expect(FieldIntent.of("https://play.throwingwood.com/t/K7QM3RXT") == .tag("#K7QM3RXT"))
    #expect(FieldIntent.of("https://play.throwingwood.com/p/abcdefgh2345?x=1") == .code("abcdefgh2345"))
    #expect(FieldIntent.of("ABCD-EFGH-2345") == .code("abcdefgh2345"))
    #expect(FieldIntent.of("sandpeak", rows: [try row("")]) == .name("sandpeak"))
    #expect(FieldIntent.of("sandpeak", rows: []) == .code("sandpeak"))
    #expect(FieldIntent.of("Kelp Cove") == .name("Kelp Cove"))
    #expect(FieldIntent.searchText("#K7QM") == "" && FieldIntent.searchText(" kelp ") == "kelp")
  }

  @Test func emptyListsAndCounts() {
    #expect(PickEmpty.of(.need) == PickEmpty(title: "No open spots right now.", text: "Try a house pitch. There's always a spot."))
    #expect(PickEmpty.of(.playing).text == "Try a house pitch. There are always bots to play.")
    #expect(PickEmpty.of(.yours).make)
    #expect(PickEmpty.of(.all, q: "zzq").title == "No pitch called \"zzq\".")
    // a friend's code typed in whole offers its pitch; a name that could be one does not
    #expect(PickEmpty.of(.all, q: "K7Q2 XBM4 9HFT") == PickEmpty(title: "Pitch K7Q2XBM49HFT", text: nil, code: "k7q2xbm49hft"))
    #expect(PickEmpty.of(.all, q: "backyard 2").code == nil)
    for f in [PickFilter.yours, .following, .played] {
      let e = PickEmpty.of(f, signedIn: false)
      #expect(e.signIn && e.title.hasPrefix("Sign in"))
    }
    #expect(PickEmpty.of(.scene, scene: "mars", sceneName: Self.sceneName).title == "No Mars pitches right now.")
    #expect(PickEmpty.count(.following, 3) == "3 pitches you follow.")
    #expect(PickEmpty.count(.all, 4, q: "kelp") == "4 pitches.")
    #expect(PickEmpty.count(.all, 40) == nil)
  }

  // MARK: the Backyard

  @Test func theBackyardsLine() {
    #expect(Backyard.of(computer: "club", a: nil, b: nil).line(sceneName: "Park") == "Park · you vs Club Bot")
    #expect(Backyard(sides: 2, a: ["club"], b: ["club", "club"]).line(sceneName: "Beach") == "Beach · 2 v 2 with bots")
    #expect(Backyard(sides: 2, a: [], b: ["pro", "pro"]).line(sceneName: "Park") == "Park · 1 v 2 with bots")
  }

  @Test func sidesAndBotsAreTheWebs() {
    var l = Backyard.of(computer: "pro", a: nil, b: nil)
    #expect(l == Backyard(sides: 1, a: [], b: ["pro"]) && l.isOneOnOne)
    l = l.withSides(3)
    #expect(l == Backyard(sides: 3, a: ["pro", "pro"], b: ["pro", "pro", "pro"]))
    #expect(l.evenSides == 3)
    l = l.withSides(1)
    #expect(l == Backyard(sides: 1, a: [], b: ["pro"]))
    // ADD A BOT: the team with fewer players, you counted on Team A; Team A when even
    #expect(l.addSide == "A")
    l = l.addBot("beginner")
    #expect(l.a == ["beginner"] && l.b == ["pro"] && l.sides == 2 && l.evenSides == nil)
    #expect(l.addSide == "B")
    l = l.addBot("club")
    #expect(l.b == ["pro", "club"] && l.evenSides == 2)
    l = l.setBot(side: "B", at: 1, level: "pro")
    #expect(l.names.b == ["Pro Bot", "Pro Bot 2"] && l.names.a == ["Beginner Bot"])
    let full = Backyard(sides: 6).withSides(6)
    #expect(!full.canAdd && full.addBot("club") == full)
    #expect(Backyard(sides: 1).withSides(6).withSides(2) == Backyard(sides: 2, a: ["beginner"], b: ["beginner", "beginner"]))
    let kept = Backyard.of(computer: "beginner", a: ["x", "pro"], b: ["club", "nope"])
    #expect(kept == Backyard(sides: 3, a: ["beginner", "pro"], b: ["club", "beginner"]))
  }

  @Test func theLineupIsKept() throws {
    let d = try #require(UserDefaults(suiteName: "backyard-\(UUID())"))
    #expect(Backyard.load(computer: "pro", from: d) == Backyard(sides: 1, a: [], b: ["pro"]))
    Backyard(sides: 2, a: ["beginner"], b: ["pro", "club"]).keep(in: d)
    #expect(Backyard.load(computer: "pro", from: d) == Backyard(sides: 2, a: ["beginner"], b: ["pro", "club"]))
  }

  @Test func oneOnOneIsTheMatchItAlwaysWas() throws {
    let you = JS.object([("name", .string("Marta"))])
    let one = Backyard(sides: 1, a: [], b: ["club"]).teams(you: you)
    #expect(one.cpu == "B")
    #expect(
      one.teams.json.text
        == #"{"A":{"players":[{"name":"Marta"}]},"B":{"name":"Computer","players":[{"name":"Computer","level":"club"}]}}"#)
    let two = Backyard(sides: 2, a: ["pro"], b: ["club", "club"]).teams(you: you)
    #expect(two.cpu == nil)
    #expect(
      two.teams.json.text
        == #"{"A":{"players":[{"name":"Marta"},{"cpu":true,"level":"pro","name":"Pro Bot"}]},"B":{"players":[{"cpu":true,"level":"club","name":"Club Bot"},{"cpu":true,"level":"club","name":"Club Bot 2"}]}}"#
    )
  }

  @Test func aLinkMaySkipThePin() {
    #expect(SharePitch.pin(in: "https://play.throwingwood.com/p/abcdefgh2345#pin=4821") == "4821")
    #expect(SharePitch.pin(in: "https://play.throwingwood.com/p/abcdefgh2345#pin=48") == nil)
    #expect(SharePitch.pin(in: "https://play.throwingwood.com/p/abcdefgh2345#pin=48211") == nil)
    #expect(SharePitch.pin(in: "https://play.throwingwood.com/p/abcdefgh2345") == nil)
    #expect(SharePitch.link("https://x/p/a", pin: "4821") == "https://x/p/a#pin=4821")
    #expect(SharePitch.link("https://x/p/a", pin: "48a1") == "https://x/p/a")
  }

  // MARK: Your games

  func game(_ json: String) throws -> PlayedGame {
    try #require(PlayedGame.read(try JSONNode.parse(json)))
  }

  @Test func aGamesRowSaysWhoAndHow() throws {
    let won = try game(
      ##"{"tag":"#K7QM3RXT","at":1765400000000,"kind":"pitch","won":true,"pitch":{"name":"Kelp Cove","scene":"beach","code":"abcdefgh2345"},"with":[{"name":"Kai","tag":"#Q8RT2MXA"}],"vs":[{"name":"Jo"},{"name":"Noor"}]}"##
    )
    #expect(won.rowWords == "Won with Kai · vs Jo, Noor" && won.pitchTitle == "Kelp Cove")
    #expect(try game(#"{"at":1,"kind":"pitch","won":false,"vs":[{"name":"Sam"}]}"#).rowWords == "Lost vs Sam")
    #expect(try game(#"{"at":1,"kind":"pitch","vs":[{"name":"Sam"}]}"#).rowWords == "Played vs Sam")
    #expect(try game(#"{"at":1,"kind":"device","won":true,"vs":[{"name":"Club Bot","bot":"club"}]}"#).pitchTitle == "Backyard")
    let watched = try game(
      #"{"at":1,"kind":"watched","won":true,"vs":[{"name":"Ana"},{"name":"Bo"},{"name":"Lukas"}],"split":1}"#)
    #expect(watched.rowWords == "Watched · Ana vs Bo, Lukas" && watched.won == nil)
    #expect(try game(#"{"at":1,"kind":"watched","vs":[{"name":"Ana"},{"name":"Lukas"}]}"#).rowWords == "Watched · Ana vs Lukas")
    let gone = try game(##"{"at":1,"kind":"pitch","won":true,"vs":[{"name":null,"tag":"#K7QM3RXT","gone":true}]}"##)
    #expect(gone.rowWords == "Won vs #K7QM3RXT")
    #expect(PlayedGame.read(try JSONNode.parse(#"{"at":1,"kind":"other"}"#)) == nil)
    let page = PlayedGamesPage.read(try JSONNode.parse(#"{"games":[{"at":1,"kind":"device"},{"at":0}],"next":"n2"}"#))
    #expect(page.games.count == 1 && page.next == "n2")
  }

  @Test func aGamesDayAndLine() throws {
    #expect(GamesWords.day(ms: day(0), now: now, calendar: cal) == "Today")
    #expect(GamesWords.day(ms: day(1), now: now, calendar: cal) == "Yesterday")
    #expect(GamesWords.day(ms: day(2), now: now, calendar: cal) == "Tue")
    #expect(GamesWords.day(ms: day(9), now: now, calendar: cal) == "2 Dec")
    let answer = try JSONNode.parse(
      ##"{"kind":"game","game":{"tag":"#K7QM3RXT","n":2,"at":\##(day(0)),"result":{"winner":"A","turn":11,"how":"king toppled early"},"players":[{"side":"A","name":"Kai"},{"side":"A","name":"Jo"},{"side":"B","name":"Sam"},{"side":"B","name":"Noor"}]},"replay":{}}"##
    )
    guard case .game(let g)? = TagAnswer.read(answer) else { Issue.record("not a game"); return }
    #expect(GamesWords.line(g, now: now, calendar: cal) == "Today at 12:00 PM · 2 v 2 · king down too soon on turn 11.")
    #expect(GamesWords.result(g, mySide: "A") == "You won" && GamesWords.result(g, mySide: "B") == "You lost")
    #expect(GamesWords.result(g, mySide: nil) == "Team A won")
    #expect(GamesWords.guestCome(1) == "Today's game comes with you." && GamesWords.guestCome(3) == "Today's three come with you.")
  }

  @Test func aPitchCardCarriesItsMakerAndWhoPlayed() throws {
    let r = try #require(
      PitchRecord.read(
        try JSONNode.parse(
          ##"{"code":"abcdefgh2345","maker":{"name":"Marta","king":"day","tag":"#K7QM3RXT"},"you":{"games":4},"on":3}"##)))
    #expect(r.maker == PitchRecord.Maker(name: "Marta", king: "day", tag: "#K7QM3RXT") && r.yourGames == 4 && r.on == 3)
    let none = try #require(PitchRecord.read(try JSONNode.parse(#"{"code":"abcdefgh2345","maker":null}"#)))
    #expect(none.maker == nil && none.yourGames == nil && none.on == nil)
    let page = PitchPlayersPage.read(
      try JSONNode.parse(
        ##"{"players":[{"name":"Marta","tag":"#K7QM3RXT","games":0,"maker":true},{"name":"","games":2},{"name":"Kai","games":7,"you":true,"last":1765400000000}],"total":28,"next":"c2"}"##
      ))
    #expect(page.players.map(\.name) == ["Marta", "Kai"] && page.total == 28 && page.next == "c2")
    #expect(page.players[0].maker && page.players[1].you && page.players[1].games == 7)
  }
}

private actor PageCounter {
  var count = 0
  func next() -> Int { count += 1; return count }
}

@MainActor @Test func scheduledPitchRefreshSurvivesItsOwnTimer() async throws {
  let counter = PageCounter()
  let api = AccountAPI(base: URL(string: "http://127.0.0.1/api")!, appVersion: "test", session: MemoryAccountSession()) { req in
    let n = await counter.next()
    return (Data("{\"pitches\":[],\"total\":\(n)}".utf8), HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
  }
  let clock = ManualClock()
  let list = PickList(api: { api }, online: { true }, locate: { throw CancellationError() }, clock: clock)
  list.start()
  defer { list.stop() }
  #expect(await clock.until { list.total == 1 })
  // every 30 s, on the clock: the timer's own ask schedules the next
  for n in 2...3 {
    await clock.sleepers()
    await clock.advance(by: PickTiming.every)
    #expect(await clock.until { list.total == n })
  }
  list.stop()
  let n = await counter.count
  list.resumed()
  await clock.advance(by: .seconds(120))
  #expect(await counter.count == n)
}

/// Typing searches 300 ms after the last letter: letters closer than that ask once.
@MainActor @Test func typingAsksOnceAfterTheLastLetter() async throws {
  let counter = PageCounter()
  let api = AccountAPI(base: URL(string: "http://127.0.0.1/api")!, appVersion: "test", session: MemoryAccountSession()) { req in
    let n = await counter.next()
    return (Data("{\"pitches\":[],\"total\":\(n)}".utf8), HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
  }
  let clock = ManualClock()
  let list = PickList(api: { api }, online: { true }, locate: { throw CancellationError() }, clock: clock)
  list.start()
  defer { list.stop() }
  #expect(await clock.until { list.total == 1 })
  await clock.sleepers()  // the 30 s refresh
  for text in ["m", "ma", "map"] {
    list.typed(text)
    await clock.sleepers(2)  // and this letter's wait
    await clock.advance(by: .milliseconds(200))
  }
  let first = await counter.count
  #expect(first == 1 && list.q.isEmpty)
  await clock.advance(by: .milliseconds(100))
  #expect(await clock.until { list.total == 2 })
  let asked = await counter.count
  #expect(list.q == "map" && asked == 2)
}

@Test func aTypedCodeIsAHousesWhicheverCopyTheListNames() {
  #expect(PitchList.sameHouse("kubbhaus2beg24", "kubbhaus2beg"))
  #expect(PitchList.sameHouse("kubbhaus2beg", "kubbhaus2beg25"))
  #expect(!PitchList.sameHouse("kubbhaus2cub", "kubbhaus2beg"))
  #expect(!PitchList.sameHouse("kubbhaus2beg", "kubbhaus2beg2"))
}

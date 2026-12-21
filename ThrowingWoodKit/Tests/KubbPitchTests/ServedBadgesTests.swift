import Foundation
import KubbEngine
import Testing

@testable import KubbPitch

/// Badges from the server (3.0): the site's /badges.json read as the web's `readBadgeList`
/// reads it (docs/VERSIONS.md "/badges.json", "What the Apple apps mirror"), one-level
/// badges on the board, and the fetch kept as the hollers' is.
@Suite(.tags(.everyChange)) struct ServedBadgesTests {
  /// Two of the engine's badges and three of the over file's, as the site serves them.
  static let served = """
    {"v":1,"families":["throws","matches","together","rhythm","special"],
     "familyNames":{"throws":"Throws","matches":"Matches","together":"Together","rhythm":"Rhythm and range","special":"Special"},
     "levels":["beginner","club","pro","one"],"levelNames":{"beginner":"Beginner","club":"Club","pro":"Pro","one":"Got it"},
     "adornments":[10,30,60],"icons":{"sizes":[64,128,256,512]},
     "badges":[
      {"id":"double","kind":"play","family":"throws","name":"Double","words":"Two kubbs with one baton.","levels":{"beginner":1,"club":20,"pro":100},"icon":"/art/badges/double-{level}-{size}.png"},
      {"id":"played","kind":"play","family":"matches","name":"Played","words":"Play matches.","levels":{"beginner":1,"club":25,"pro":100},"icon":"/art/badges/played-{level}-{size}.png"},
      {"id":"pitchMaker","kind":"count","family":"together","name":"Pitch maker","words":"Make a pitch for your crew.","levels":{"beginner":1,"club":5,"pro":20},"icon":"/art/badges/pitchMaker-{level}-{size}.png"},
      {"id":"tester","kind":"build","family":"special","name":"Tester","words":"Play a match on a test build of the app.","levels":{"one":1},"icon":"/art/badges/tester-{level}-{size}.png"},
      {"id":"moonKubb","kind":"moonlight","family":"night","name":"Moon kubb","words":"A kind no build knows yet.","levels":{"one":1},"icon":"/art/badges/moonKubb-{level}-{size}.png"}
     ]}
    """

  static var list: BadgeList { BadgeList(json: served)! }

  @Test func theServedListIsRead() throws {
    let l = Self.list
    #expect(l.badges.map(\.id) == ["double", "played", "pitchMaker", "tester", "moonKubb"])
    #expect(l.badge("double")?.steps == ["beginner", "club", "pro"])
    #expect(l.badge("double")?.levels == [1, 20, 100])
    #expect(l.badge("tester")?.steps == ["one"])
    #expect(l.badge("tester")?.levels == [1])
    #expect(l.badge("pitchMaker")?.kind == "count")
    // a kind no build knows is drawn all the same, its family added after the list's
    #expect(l.badge("moonKubb")?.kind == "moonlight")
    #expect(l.families == ["throws", "matches", "together", "rhythm", "special", "night"])
    #expect(l.levelNames["one"] == "Got it")
    #expect(l.iconSizes == [64, 128, 256, 512])
  }

  @Test func aListThatIsNotVersionOneOrTooLongIsRefused() {
    #expect(BadgeList(json: "not json") == nil)
    #expect(BadgeList(json: #"{"v":2,"badges":[{"id":"a","name":"A","levels":{"one":1}}]}"#) == nil)
    #expect(BadgeList(json: #"{"v":1,"badges":{}}"#) == nil)
    #expect(BadgeList(json: #"{"v":1,"badges":[]}"#) == nil)
    let many = (0..<41).map { #"{"id":"b\#(String(repeating: "x", count: $0 % 20))\#(Character(UnicodeScalar(97 + $0 % 26)!))","name":"B","levels":{"one":1}}"# }
    #expect(BadgeList(json: #"{"v":1,"badges":[\#(many.joined(separator: ","))]}"#) == nil)
    #expect(BadgeList(json: String(repeating: " ", count: BadgeList.maxBytes + 1)) == nil)
  }

  @Test func aBadBadgeIsDroppedAndTheRestKept() throws {
    let text = """
      {"v":1,"badges":[
       {"id":"good","name":"Good","levels":{"beginner":1,"club":2,"pro":3}},
       {"id":"good","name":"Again","levels":{"one":1}},
       {"id":"has space","name":"Bad id","levels":{"one":1}},
       {"id":"abcdefghijklmnopqrstuvwxy","name":"Id too long","levels":{"one":1}},
       {"id":"noName","name":"","levels":{"one":1}},
       {"id":"longName","name":"\(String(repeating: "n", count: 33))","levels":{"one":1}},
       {"id":"noLevels","name":"No levels","levels":{"gold":1}},
       {"id":"halfLevel","name":"Half","levels":{"one":1.5}},
       {"id":"longWords","name":"Long words","words":"\(String(repeating: "w", count: 141))","levels":{"one":1},"icon":"https://elsewhere.example/x.png"},
       {"id":"someClub","name":"Club only","levels":{"club":5,"one":"1"}}
      ]}
      """
    let l = try #require(BadgeList(json: text))
    #expect(l.badges.map(\.id) == ["good", "longWords", "someClub"])
    #expect(l.badge("good")?.name == "Good")
    #expect(l.badge("good")?.kind == "play")
    #expect(l.badge("good")?.family == "special")
    #expect(l.badge("longWords")?.words == nil)
    #expect(l.badge("longWords")?.icon == nil)
    #expect(l.badge("someClub")?.steps == ["club"])
    #expect(l.families == ["special"])
  }

  @Test func anIconIsFilledInAtTheSizeThatCovers() {
    let l = Self.list
    #expect(l.iconPath("tester", level: "one", px: 52 * 3) == "/art/badges/tester-one-256.png")
    #expect(l.iconPath("double", level: "club", px: 64) == "/art/badges/double-club-64.png")
    #expect(l.iconPath("double", level: "pro", px: 2000) == "/art/badges/double-pro-512.png")
    #expect(l.iconPath("nobody", level: "one", px: 64) == nil)
    #expect(Badges.isIcon("/art/badges/tester-{level}-{size}.png"))
    #expect(!Badges.isIcon("/art/badges/../x-{level}-{size}.png"))
    #expect(!Badges.isIcon("/art/badges/-{level}-{size}.png"))
  }

  @Test func oneIsTheFirstRank() {
    #expect(Badges.rank("one") == 1)
    #expect(Badges.rank("beginner") == 1)
    #expect(Badges.rank("pro") == 3)
    #expect(Badges.rank("gold") == 0)
    let mine = Badges.known(
      try! JSONNode.parse(#"{"badges":[{"id":"tester","count":1,"level":"one"},{"id":"double","count":25,"level":"club"}]}"#))
    #expect(mine["tester"] == BadgeCount(1, 1))
    #expect(mine["double"] == BadgeCount(25, 2))
  }

  @Test func aOneLevelBadgeIsHadOrNot() {
    let board = BadgeBoard(
      list: Self.list,
      known: ["double": BadgeCount(25, 2), "tester": BadgeCount(1, 1), "moonKubb": BadgeCount(0, 0)],
      earned: ["tester": ["one": 1_765_380_000]])
    // three levels for each three-level badge, one for each one-level badge
    #expect(board.of == 3 * 3 + 2)
    #expect(board.levels == 3)
    let tester = board.badge("tester")!
    #expect(tester.oneLevel)
    #expect(tester.level == 1)
    #expect(tester.levelName == "one")
    #expect(BadgeWords.level(tester) == "Got it")
    #expect(BadgeWords.done(tester) == "Got it")
    #expect(BadgeBoard.progress(tester).toNext == nil)
    let moon = board.badge("moonKubb")!
    #expect(BadgeWords.level(moon) == "Not yet")
    #expect(BadgeWords.done(moon) == "A kind no build knows yet.")
    let way = BadgeBoard.progress(moon)
    #expect(way.toNext == nil && way.more == nil && way.next == "one")
    #expect(BadgeWords.done(board.badge("double")!) == "25 doubles · all three levels")
    #expect(BadgeWords.level(board.badge("double")!) == "Club")
    #expect(board.families.map(\.id) == ["throws", "matches", "together", "special", "night"])
    // a one-level badge is never ALSO CLOSER: it has no way to show
    #expect(!board.alsoCloser([]).contains { $0.badge.oneLevel })
    // a level from a card above what a one-level badge has is held to its one
    let over = BadgeBoard(list: Self.list, known: ["tester": BadgeCount(1, 3)])
    #expect(over.badge("tester")?.level == 1)
  }

  @Test func theEnginesListStillDrawsThreeLevelsEach() throws {
    let engine = try Engine(appVersion: "0.0-test")
    let list = try #require(BadgeList.of(engine))
    #expect(list.badges.allSatisfy { $0.steps == Badges.levels && $0.kind == "play" && $0.icon == nil })
    #expect(BadgeBoard(list: list, known: [:]).of == list.badges.count * 3)
  }

  @Test func aMillisecondDayIsReadAsTheWebReadsIt() {
    #expect(BadgeWords.reachedOn(1_765_380_000) == BadgeWords.reachedOn(1_765_380_000_000))
    #expect(BadgeWords.reachedOn(nil) == "Reached")
  }

  @MainActor @Test func theListIsFetchedAndKeptAsTheHollersAre() async throws {
    let store = UserDefaults(suiteName: "served-badges-\(UUID())")!
    var now = Date(timeIntervalSince1970: 1_765_380_000)
    var took: [BadgeList] = []
    let answer = ServedText(Data(Self.served.utf8))
    let check = BadgeCheck(
      url: URL(string: "http://127.0.0.1:9/badges.json")!, store: store,
      fetch: { _ in answer.value }, now: { now }, take: { took.append($0) })
    #expect(await check.ask())
    #expect(took.count == 1)
    #expect(took.first?.badge("tester") != nil)
    // fresh for five minutes
    now += 60
    #expect(await !check.ask())
    now += 241
    answer.value = Data(Self.served.replacingOccurrences(of: "tester", with: "newArrival").utf8)
    #expect(await check.ask())
    #expect(took.last?.iconPath("newArrival", level: "one", px: 192) == "/art/badges/newArrival-one-256.png")
    // a bad answer later keeps what is held
    now += UpdateCheck.every + 1
    answer.value = Data(#"{"v":9}"#.utf8)
    #expect(await check.ask())
    #expect(took.count == 2)
    // the next launch holds the kept text before any ask
    var later: [BadgeList] = []
    let next = BadgeCheck(url: check.url, store: store, fetch: { _ in Data() }, take: { later.append($0) })
    next.giveKept()
    #expect(later.first?.badge("newArrival") != nil)
  }

  @Test func onlyATestFlightBuildSaysItsChannel() async throws {
    // a Debug build and the simulator are never TestFlight
    #expect(BuildChannel.current == nil)
  }
}

final class ServedText<T>: @unchecked Sendable {
  var value: T
  init(_ value: T) { self.value = value }
}

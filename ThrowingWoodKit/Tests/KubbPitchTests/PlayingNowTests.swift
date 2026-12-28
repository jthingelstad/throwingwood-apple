import Foundation
import Testing

@testable import KubbPitch

/// Playing now (2.1): `GET /open`'s house, join and watch sections, read as the web's
/// src/net/finding.js `readOpen` reads them (PROTOCOL.md section 5 "open").
@Suite struct PlayingNowTests {
  /// PROTOCOL.md's own example, with rows out of shape mixed in.
  static let example = #"""
    {"now":1795280938959,"games":[],
     "house":[
       {"pitch":"kubbhaus2cub","level":"club","name":null,"players":2,"watchers":1,"state":"playing"},
       {"pitch":"kubbhaus2beg","level":"beginner","name":null,"players":0,"watchers":0,"state":"waiting"},
       {"pitch":"kubbhaus2beg24","level":"beginner","players":5},
       {"pitch":"NOT A CODE","level":"pro"},
       {"pitch":"kubbhaus2ace","level":"pro","name":null,"players":0,"watchers":0,"state":"waiting"},
       {"pitch":"kubbhaus2kid","level":"kid","players":0}
     ],
     "join":[
       {"pitch":"k7mpq2rstwxy","made":1795280000000,"age":938959,"players":3,"watchers":1,"seats":11,"free":8,"level":"club","country":null},
       {"pitch":"k7mpq2rstwxz","players":2,"seats":2,"free":0,"level":"pro"},
       {"pitch":"k7mpq2rstwx2","players":1,"seats":4,"level":"wizard","country":"Sweden"},
       {"pitch":"bad"}
     ],
     "watch":[
       {"pitch":"m3nbv8cxzqrt","players":2,"watchers":0,"seats":2,"free":0,"level":"pro","country":null,"score":{"A":3,"B":1}},
       {"pitch":"m3nbv8cxzqrs","players":2,"seats":2,"free":0,"level":"mixed","score":{"A":-1,"B":1},"country":"<b>"}
     ]}
    """#

  @Test func theHousesComeInTheirOrderEachOnce() throws {
    let out = try #require(PlayingNow.read(JSONNode.parse(Self.example), fallback: 0))
    #expect(out.isPlayingNow)
    #expect(out.house?.map(\.level) == ["beginner", "club", "pro"])
    #expect(out.house?.map(\.pitch) == ["kubbhaus2beg", "kubbhaus2cub", "kubbhaus2ace"], "the first copy named wins")
    #expect(out.house?[1].playing == true && out.house?[1].players == 2)
    #expect(PlayingNow.line(out.house![1], name: "Clubhouse Green") == "Clubhouse Green · Club · 2 on now")
    #expect(PlayingNow.line(out.house![0], name: nil) == "Beginner · Nobody on now")
  }

  @Test func joinKeepsOnlyGamesWithASeatFree() throws {
    let out = try #require(PlayingNow.read(JSONNode.parse(Self.example), fallback: 0))
    #expect(out.join?.map(\.pitch) == ["k7mpq2rstwxy", "k7mpq2rstwx2"])
    #expect(PlayingNow.joinLine(out.join![0]) == "Club bots · 8 spots open")
    // free worked out from seats less players; an unknown level is no level
    #expect(PlayingNow.joinLine(out.join![1]) == "No bots · 3 spots open · Sweden")
  }

  @Test func watchShowsTheScoreWhenItIsInShape() throws {
    let out = try #require(PlayingNow.read(JSONNode.parse(Self.example), fallback: 0))
    #expect(out.watch?.count == 2)
    #expect(PlayingNow.watchLine(out.watch![0]) == "3 to 1 · Pro bots · 2 players")
    #expect(PlayingNow.watchLine(out.watch![1]) == "Score not shown · Mixed bots · 2 players", "a bad score and country are left out")
  }

  /// A row's scene (2.1.2, scene first): an id in the engine's shape, else none.
  @Test func aRowKeepsItsSceneOnlyInShape() throws {
    let reply = #"""
      {"now":0,"games":[],"house":[],"watch":[],
       "join":[
         {"pitch":"k7mpq2rstwxy","players":1,"seats":4,"scene":"snow"},
         {"pitch":"k7mpq2rstwxz","players":1,"seats":4,"scene":"<b>"},
         {"pitch":"k7mpq2rstwx2","players":1,"seats":4,"scene":7},
         {"pitch":"k7mpq2rstwx3","players":1,"seats":4}
       ]}
      """#
    let out = try #require(PlayingNow.read(JSONNode.parse(reply), fallback: 0))
    #expect(out.join?.map(\.scene) == ["snow", nil, nil, nil])
  }

  @Test func anOlderServerIsTheOlderList() throws {
    let older = #"{"now":5,"games":[{"pitch":"k7mpq2rstw","made":1,"players":1,"seats":12,"state":"waiting"}]}"#
    let out = try #require(PlayingNow.read(JSONNode.parse(older), fallback: 0))
    #expect(!out.isPlayingNow)
    #expect(out.house == nil && out.join == nil && out.watch == nil)
    #expect(out.games.count == 1)
    #expect(try PlayingNow.read(JSONNode.parse(#"{"error":"x"}"#), fallback: 0) == nil)
  }

  @Test func theWords() {
    #expect(PlayingNow.onNow(1) == "1 on now")
    #expect(PlayingNow.seatsFree(1) == "1 spot open")
    #expect(PlayingNow.players(1) == "1 player")
    #expect(PlayingNow.bots(nil) == "No bots")
  }

  /// The States board's states (2.1.2), the web's `listState`.
  @Test func listStatesAreTheWebs() {
    let none = OpenList(now: 0, games: [], house: [], join: [], watch: [])
    let some = OpenList(
      now: 0, games: [], house: [], join: [], watch: PlayingNow.read(try! JSONNode.parse(Self.example), fallback: 0)?.watch)
    #expect(PlayingNow.listState(nil, failed: false) == .loading)
    #expect(PlayingNow.listState(none, failed: false) == .empty)
    #expect(PlayingNow.listState(some, failed: false) == (some.watch?.isEmpty == false ? .list : .empty))
    #expect(PlayingNow.listState(OpenList(now: 0, games: []), failed: false) == .list)
    #expect(PlayingNow.listState(nil, failed: true) == .failed)
    #expect(PlayingNow.listState(nil, failed: true, online: false) == .offline)
    #expect(PlayingNow.listState(none, failed: true) == .stale)
    #expect(PlayingNow.offline == "Couldn't load pitches.")
    #expect(PlayingNow.offlineNow == "You're offline. Practice and bots still work.")
    #expect(PlayingNow.nobodyOn == "Nobody is on a pitch right now. The house pitches always have bots.")
    #expect(PlayingNow.joinTitle == "Join a pitch")
    #expect(PlayingNow.watchTitle == "Watch a pitch")
  }

  /// No connection at all is `offline`, so the screen can say so; anything else as before.
  @Test func noConnectionIsOffline() async {
    for (code, said) in [(URLError.Code.notConnectedToInternet, "offline"), (.timedOut, "timeout"), (.cannotFindHost, "closed")] {
      do {
        _ = try await PitchAPI.openGames(
          server: URL(string: "http://127.0.0.1:1")!, appVersion: "2.1.2", fetch: { _ in throw URLError(code) })
        Issue.record("no error")
      } catch {
        #expect((error as? PitchError)?.code == said)
      }
    }
  }
}

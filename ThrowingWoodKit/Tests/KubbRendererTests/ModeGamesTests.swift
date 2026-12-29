import Foundation
import Testing

@testable import KubbPitch
@testable import KubbRenderer

/// A mode's games for its Games tab: the web's tests/modes/online-games.test.mjs case for
/// case, and what this device keeps of its own (src/modes/saves.js).
@Suite(.tags(.everyChange), .ownSaves) @MainActor struct ModeGamesTests {
  private func game(_ code: String, _ n: Int, _ more: String = "") throws -> JSONNode {
    var text = #""variant":"power","n":\#(n),"started":\#(10 * n),"at":\#(10 * n + 1),"side":"A","won":null,"vs":[{"name":"Brave Birch"}]"#
    if !more.contains(#""over""#) { text += #","over":false"# }
    if !more.contains(#""turn""#) { text += #","turn":"A""# }
    if !more.contains(#""pitch""#) { text += #","pitch":{"code":"\#(code)","faded":false}"# }
    return try JSONNode.parse("{" + text + (more.isEmpty ? "" : "," + more) + "}")
  }
  private static let codes = ["a", "b", "c", "d", "e", "f"].map { String(repeating: $0, count: 8) + "2222" }

  @Test func whoseTurnHowItEndedAndTheNewestFirst() throws {
    let c = Self.codes
    let rows = OnlineModeGames(games: [
      try game(c[0], 1), try game(c[1], 2, #""turn":"B""#),
      try JSONNode.parse(try game(c[2], 3, #""over":true"#).raw.text.replacingOccurrences(of: #""won":null"#, with: #""won":true"#)),
      try JSONNode.parse(try game(c[3], 4, #""over":true"#).raw.text.replacingOccurrences(of: #""won":null"#, with: #""won":false"#)),
      try game(c[4], 5, #""over":true"#), try game(c[5], 6, #""turn":null"#),
    ]).rows()
    #expect(rows.map(\.line) == ["Under way", "Finished", "You lost", "You won", "Brave Birch's turn", "Your turn"])
    #expect(rows.map(\.open) == [true, false, false, false, true, true])
    #expect(rows.map(\.yours) == [false, false, false, false, false, true])
    #expect(rows.map(\.go) == ["OPEN", "REPLAY", "REPLAY", "REPLAY", "OPEN", "PLAY"])
    #expect(rows.first { $0.id == c[2] + ":3" }?.place == .game(c[2], 3))
    #expect(rows[0].name == "You vs Brave Birch")
  }

  @Test func onlyAPitchsNewestMatchOpensAndNeverOnAFadedOne() throws {
    let c = Self.codes
    let rows = OnlineModeGames(games: [
      try game(c[0], 2), try game(c[0], 1, #""over":true"#),
      try game(c[1], 1, #""pitch":{"code":"\#(c[1])","faded":true}"#),
    ]).rows()
    #expect(rows.first { $0.id == c[0] + ":2" }?.place == .pitch(c[0]))
    // a finished one behind it is played again instead
    let old = try #require(rows.first { $0.id == c[0] + ":1" })
    #expect(old.place == .game(c[0], 1) && old.go == "REPLAY" && !old.open)
    #expect(rows.first { $0.id == c[1] + ":1" }?.place == nil)
    #expect(rows.first { $0.id == c[1] + ":1" }?.open == false)
  }

  @Test func aPitchNobodyHasComeToWaitsAndOneWithGamesIsNotSaidTwice() throws {
    let c = Self.codes
    let rows = OnlineModeGames(
      games: [try game(c[0], 1)],
      pitches: try [
        #"{"code":"\#(c[0])","made":1,"games":1}"#, #"{"code":"\#(c[1])","made":200,"games":0,"faded":null}"#,
        #"{"code":"\#(c[2])","made":3,"games":4}"#, #"{"code":"\#(c[3])","made":4,"games":0,"faded":5}"#,
      ].map { try JSONNode.parse($0) }
    ).rows()
    #expect(rows.map(\.id) == [c[1], c[0] + ":1"])
    #expect(rows[0].name == "Waiting for a friend" && rows[0].open && !rows[0].yours)
  }

  @Test func aGameAgainstTheComputerIsListedOnce() throws {
    let games = try ["aa", "bb"].map {
      try JSONNode.parse(#"{"id":"\#($0)","pitch":null,"over":true,"at":5,"won":true,"vs":[{"bot":"club"}],"options":{"innings":9}}"#)
    }
    let rows = OnlineModeGames(games: games).rows(listed: ["aa"])
    #expect(rows.map(\.id) == ["bb"])
    #expect(rows[0].name == "You vs Club Bot" && rows[0].line == "You won · 9 innings" && rows[0].place == nil)
  }

  @Test func aGameUnderOldRulesSaysSo() throws {
    let rows = OnlineModeGames(games: [try game(Self.codes[0], 1, #""over":true,"old":true"#)]).rows()
    #expect(rows[0].line == "Finished · Old rules, no chips")
  }

  @Test func theTabsWords() {
    #expect(ModeGamesWords.label(0) == "Pitches")
    #expect(ModeGamesWords.label(3) == "Pitches: 3 to finish")
    #expect(ModeGamesWords.count(9) == "9" && ModeGamesWords.count(10) == "9+")
    #expect(ModeGamesWords.bots(level: "beginner", rivals: 7) == "You vs 7 Beginner Bots")
    #expect(ModeGamesWords.bots(level: "pro", rivals: nil) == "You vs Pro Bot")
  }

  @Test func theNoticesOnThisDevice() {
    #expect(TurnNotices.now(account: nil, allowed: true, refused: false) == nil)
    #expect(TurnNotices.now(account: true, allowed: true, refused: false) == .on)
    #expect(TurnNotices.now(account: true, allowed: false, refused: false) == .off)
    #expect(TurnNotices.now(account: false, allowed: true, refused: false) == .off)
    #expect(TurnNotices.now(account: true, allowed: false, refused: true) == .denied)
  }

  // MARK: This device's own

  private func folder() -> URL { FileManager.default.temporaryDirectory.appending(path: "mode-games-\(UUID().uuidString)") }
  private func hand(_ dir: URL) throws -> (HandGame, () -> Void) {
    let name = "mode-games-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.set(true, forKey: HandGame.learned)
    return (try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir), { defaults.removePersistentDomain(forName: name) })
  }

  /// Under way it is one to finish; over, it is on the finished list once, and the api's
  /// row of the same game is left out when the api has taken it.
  @Test func aGamePlayedHereIsKeptThenFinished() throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let (game, clean) = try hand(dir)
    defer { clean() }
    try game.begin(.init(mode: .power, computer: "club"))
    game.keepBrief()
    let kept = ModeGamesStore.kept("power", in: dir)
    #expect(kept.map(\.place) == [.kept("power")])
    #expect(kept.first?.name == "You vs Club Bot" && kept.first?.go == "RESUME")
    #expect(kept.first?.line == "Power 0 to 0")
    #expect(ModeGamesStore.kept("speed", in: dir).isEmpty)

    try game.board.resign()
    #expect(game.board.need?.kind == "over")
    game.keepBrief()
    game.keepBrief()
    #expect(ModeGamesStore.kept("power", in: dir).isEmpty)
    let done = ModeGamesStore.finished("power", in: dir)
    #expect(done.count == 1 && done.first?.brief == "You lost" && done.first?.level == "club")

    let match = try #require(game.save(.power).finishedMatch())
    let g = try JSONNode.parse(match.game(client: "ios").ascii)
    #expect(done.first?.id == g["hashes"]?.items.last?.string)
    ModeGamesStore.sent(done[0].id, as: "api-1", "power", in: dir)
    #expect(ModeGamesStore.finished("power", in: dir).first?.sent == "api-1")
  }

  /// One game waits in a mode, the newest: a Kubb 99 begun after a King Race is Speed's one row.
  @Test func theNewestOfSpeedsGamesIsListed() throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    for mode in [HandGame.Mode.kingrace, .many] {
      let (game, clean) = try hand(dir)
      defer { clean() }
      try game.begin(.init(mode: mode))
      try game.close()
    }
    let rows = ModeGamesStore.kept("speed", in: dir)
    #expect(rows.map(\.name) == ["You vs 7 Beginner Bots"])
  }

  /// A guest's finished King Race and Kubb 99 each have their replay, also when they were
  /// finished before the list was kept (Codex on pull request 494).
  @Test func aGuestsFinishedRacesHaveTheirReplays() throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    for mode in [HandGame.Mode.kingrace, .many] {
      let (game, clean) = try hand(dir)
      defer { clean() }
      try game.begin(.init(mode: mode, computer: "club"))
      let start = try #require(try game.save(mode).read()), hash = try game.board.engine.hash()
      let trail = SoloTrail(engine: game.board.engine.engineVersion, complete: true, start: start, startHash: hash,
                            entries: [TrailEntry(action: JSONText(#"{"type":"resign","side":"A"}"#), hash: "0000" + mode.rawValue)])
      try FinishedSoloMatch(trail: trail, winner: "B").json.text.write(to: game.save(mode).finishedFile, atomically: true, encoding: .utf8)
      try game.close()
    }
    let (games, replays) = ModeGamesStore.done("speed", in: dir)
    #expect(replays == ["0000kingrace": "kingrace", "0000many": "many"])
    #expect(games.map(\.brief) == ["You lost", "You lost"] && games.map(\.level) == ["club", "club"])
    #expect(games.map(\.rivals) == [nil, 7])
    // one already listed is not listed twice
    ModeGamesStore.add(games[1], to: "speed", in: dir)
    #expect(ModeGamesStore.done("speed", in: dir).games.map(\.id) == ["0000many", "0000kingrace"])
  }

  @Test func twelveFinishedGamesAreKept() {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for n in 1...14 {
      ModeGamesStore.add(.init(id: String(n), at: Date(timeIntervalSince1970: Double(n)), brief: ""), to: "baseball", in: dir)
    }
    #expect(ModeGamesStore.finished("baseball", in: dir).map(\.id) == (3...14).reversed().map(String.init))
  }

  /// The api's answers, a later page that fails and pitches that do not come.
  @Test func theAccountsListsAreRead() async throws {
    final class Api: @unchecked Sendable {
      let lock = NSLock()
      var asked: [String] = []
    }
    let api = Api(), code = Self.codes[0]
    let one = try game(code, 1).raw.text
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "anna.token")
    let account = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0", session: session) { request in
      let url = request.url!, call = url.lastPathComponent + "?" + (url.query ?? "")
      api.lock.withLock { api.asked.append(call) }
      let good = call == "games?variant=power"
      let body = good ? #"{"games":[\#(one)],"next":"c1"}"# : "{}"
      return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: good ? 200 : 503, httpVersion: nil, headerFields: [:])!)
    }
    let games = ModeGames()
    let anna = Account(id: "anna-\(UUID().uuidString)", email: "", newsletter: false, card: nil)
    games.refresh(["power"], player: anna)
    await games.load("power", api: account, player: anna)
    #expect(games.rows("power").map(\.id) == [code + ":1"])
    #expect(games.toFinish("power") == 1)
    #expect(api.asked.contains("games?variant=power&cursor=c1") && api.asked.contains("pitches?variant=any"))
    // one mode's tab read again leaves the other modes' games
    let kept = ModeLaunch.directory(player: anna)
    defer { try? FileManager.default.removeItem(at: kept) }
    try FileManager.default.createDirectory(at: kept, withIntermediateDirectories: true)
    ModeGamesStore.add(.init(id: "b1", at: Date(timeIntervalSince1970: 1), brief: ""), to: "baseball", in: kept)
    games.refresh(["baseball", "power"], player: anna)
    games.refresh(["power"], player: anna)
    #expect(games.rows("baseball").map(\.id) == ["b1"])
    // another player, or none: nothing of hers
    games.refresh(["power"], player: nil)
    #expect(games.rows("baseball").isEmpty)
    #expect(!games.rows("power").contains { $0.id == code + ":1" })
  }
}

import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

// ci-reads: SoloReplay
/// A pitch's finished game played again in the app from what the api keeps of it, and every
/// way it does not play, in the web's words.
@MainActor struct OnlineReplayTests {
  static let pitch = "abcdefgh23"

  /// A match played here, as the api would answer for it.
  private func answer(_ match: FinishedSoloMatch, engine: String? = nil, swap: (String, String)? = nil, snap: String? = nil) throws -> String {
    let log = zip(match.actions, match.hashes).map { JS.object([("a", .raw($0)), ("h", .string($1))]) }
    var start = match.start
    if let swap { start = start.replacingOccurrences(of: swap.0, with: swap.1) }
    let replay = JS.object([
      ("v", .int(1)), ("n", .int(2)), ("start", .string(start)), ("log", .array(log)),
      ("engine", .string(engine ?? match.engine)), ("snap", .string(snap ?? match.final ?? "")),
    ])
    return JS.object([
      ("pitch", .string(Self.pitch)), ("v", .int(7)), ("sealed", .bool(false)),
      ("emotes", .array([.object([("s", .int(0)), ("d", .int(100)), ("by", .string("A")), ("id", .string("cheer"))])])),
      ("replay", replay),
    ]).ascii
  }

  private func open(_ body: String) async throws -> SoloReplay {
    try await OnlineReplay.open(pitch: Self.pitch, n: 2, appVersion: "test") {
      try ReplayAnswer.read(JSONNode.parse(body), pitch: Self.pitch, n: 2)
    }
  }

  private func refusal(_ body: String) async -> ReplayRefusal? {
    do { _ = try await open(body); return nil } catch { return error as? ReplayRefusal }
  }

  private func end(_ replay: SoloReplay) throws {
    for _ in 0..<200_000 where !replay.ended { try replay.tick(1.0 / 30) }
    try #require(replay.ended)
  }

  // SoloReplay.reviewMatch is a Debug build's alone (SoloReplayReview.swift)
  #if DEBUG
  @Test func aKeptGamePlaysToItsOwnEnd() async throws {
    let match = try SoloReplay.reviewMatch(appVersion: "test")
    let replay = try await open(answer(match))
    #expect(replay.kept?.n == 2 && replay.info.total == match.actions.count && !replay.board.acceptsInput)
    replay.setSpeed(4)
    #expect(replay.speed == 4)
    try end(replay)
    #expect(!replay.info.differs && replay.board.need?.winner?.winner == match.winner)
    #expect(try replay.board.engine.hash() == match.hashes.last)
    #expect(try !replay.board.sheet().shown.isEmpty)
    try replay.back()
    #expect(!replay.ended && !replay.playing && replay.info.i < replay.info.total)
    replay.close()
  }

  /// Another way than the match went: the end is the match's own, and BACK starts again.
  @Test func aReplayThatDiffersEndsAsTheMatchDid() async throws {
    let match = try SoloReplay.reviewMatch(appVersion: "test")
    let body = try answer(match).replacingOccurrences(of: match.hashes[0], with: "00000000")
    let replay = try await open(body)
    replay.setSpeed(4)
    try end(replay)
    #expect(replay.info.differs && replay.board.need?.winner?.winner == match.winner)
    #expect(try replay.board.engine.hash() == match.hashes.last)
    #expect(!replay.board.acceptsInput)
    try replay.back()
    #expect(replay.info.i == 0 && replay.playing && !replay.ended)
  }
  #endif

  /// The UI test's local answer (ThrowingWoodUITests/Fixtures/online-replay.json) plays on
  /// an engine this build carries. When its engine is dropped, make it again:
  /// REPLAY_FIXTURES=<folder> swift test --filter "OnlineReplayTests|ModeReplayTests".
  @Test func theScreenTestsAnswerPlays() async throws {
    #if DEBUG
    if let folder = ProcessInfo.processInfo.environment["REPLAY_FIXTURES"] {
      try answer(SoloReplay.reviewMatch(appVersion: "test"))
        .write(toFile: folder + "/online-replay.json", atomically: true, encoding: .utf8)
    }
    #endif
    let file = URL(filePath: #filePath).deletingLastPathComponent()
      .appending(path: "../../../ThrowingWoodUITests/Fixtures/online-replay.json")
    let replay = try await open(String(contentsOf: file, encoding: .utf8))
    #expect(replay.info.total > 2)
    replay.close()
  }

  #if DEBUG
  @Test func whatDoesNotPlaySaysWhy() async throws {
    let match = try SoloReplay.reviewMatch(appVersion: "test")
    #expect(await refusal(try answer(match, engine: "0.1.0")) == .old)
    #expect(ReplayRefusal.old.title == "Cannot replay this match" && ReplayRefusal.old.text == VersionWords.oldMatch)
    #expect(await refusal(try answer(match, swap: ("Brave Birch", "Rude Words Here"))) == .names)
    #expect(ReplayRefusal.names.text == NameWords.badMatch)
    #expect(await refusal(#"{"pitch":"abcdefgh23","v":0,"replay":null}"#) == .missing(2))
    #expect(ReplayRefusal.missing(2) == .init(title: "No replay of game 2", text: "This pitch keeps no replay of that game."))
    let gone = #"{"pitch":"abcdefgh23","v":7,"expired":true,"n":2,"result":{"winner":"A","teams":{"A":"Lucky Larch"}},"replay":null}"#
    #expect(await refusal(gone) == .init(title: "Game 2: Lucky Larch won", text: "This match is no longer available for replay."))
    #expect(await refusal(#"{"pitch":"abcdefgh23","v":7,"expired":true,"n":2,"result":null}"#)?.title == "Game 2: Match over")
    #expect(await refusal(#"{"error":"unavailable"}"#) == .unanswered(2))
    #expect(await refusal(#"{"pitch":"abcdefgh23","v":7,"replay":{"v":1,"n":2,"engine":"4.1.0"}}"#) == .failed)
  }

  /// An emote sent before the first throw plays before it, and again from the start.
  @Test func itsEmotesPlayAgain() async throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "replay-emotes-\(UUID().uuidString)")
    let emotes = PitchEmotes(), json = Data(EmoteFixture.json().utf8)
    emotes.store = EmoteStore(
      url: EmoteFixture.url, folder: dir.appending(path: "art"), kept: dir.appending(path: "kept.json"),
      fetch: { url, _ in
        guard url == EmoteFixture.url else { throw PitchError("network") }
        return json
      })
    let known = EmoteFixture.free[0]
    try #require(await emotes.store.load()?.knows(known) == true)
    let replay = try await open(
      answer(SoloReplay.reviewMatch(appVersion: "test")).replacingOccurrences(of: "cheer", with: known))
    replay.emotes = emotes
    for _ in 0..<10 { try replay.tick(1.0 / 30) }
    #expect(emotes.places.isEmpty, "none while emotes are off")
    emotes.turn(true)
    try replay.load()
    #expect(emotes.places.isEmpty)
    for _ in 0..<10 { try replay.tick(1.0 / 30) }
    #expect(emotes.places[.near]?.id == known)
    try replay.back()
    #expect(emotes.places.isEmpty)
    // paused, none come
    replay.setPlaying(false)
    for _ in 0..<10 { try replay.tick(1.0 / 30) }
    #expect(emotes.places.isEmpty)
    replay.close()
  }
  #endif
}

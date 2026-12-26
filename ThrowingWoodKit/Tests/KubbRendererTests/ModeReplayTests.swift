import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// A saved game of each mode played again from its first throw to its end, none skipped
/// (REPLAY on a mode's setup).
@MainActor struct ModeReplayTests {
  private func temporary(_ body: (UserDefaults, URL) throws -> Void) throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "mode-replay-" + UUID().uuidString)
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
    defaults.set(true, forKey: HandGame.learned)
    try body(defaults, dir)
  }

  /// The three presses of a throw. The clock's time after it.
  private func stroke(_ game: HandGame, _ now: Double) throws -> Double {
    let dial = try #require(game.board.dial.timing)
    let p = now + dial.back / dial.descent, end = p + (dial.back + dial.stop) / dial.sweep
    for t in [now, p, end] {
      try game.down(.space, at: t)
      game.up(.space)
    }
    return end
  }

  /// A game with throws of both sides, given up by the player if it is not over by then.
  private func played(_ game: HandGame, _ mode: HandGame.Mode, throwing: Bool, throwsMade: Int) throws -> FinishedSoloMatch {
    try game.begin(.init(mode: mode, seed: 7))
    var now = 0.0, own = 0
    for _ in 0..<40_000 where game.board.need?.kind != "over" {
      let made = game.board.landings
      // a bot's throw in a race is not seen from the player's lane, so a race stops by its time
      if made >= throwsMade || mode.racing && now > (throwing ? 20 : 30) { break }
      if !mode.racing, game.board.playing { try game.board.skipPlayback() }
      if game.choosing { try game.bat(first: true) }
      if throwing, game.canThrow, !game.swinging, !game.board.playing { now = try stroke(game, now); own += 1 }
      now += 0.05
      try game.tick(dt: 0.05, at: now)
    }
    #expect(!throwing || own > 1)
    if mode == .many || !throwing {
      // the bots race on, in Kubb 99 for hundreds of throws: the log so far has all it needs
      try game.board.skipPlayback()
      try game.close()
      let trail = try #require(try game.save(mode).readTrail()?.trail)
      return FinishedSoloMatch(trail: trail, winner: "B")
    }
    if mode.racing {
      if game.race?.lanes["A"]?.done == false { try game.clock.resign(game: game, side: "A") }
      for _ in 0..<4000 where game.race?.phase != "over" { now += 1; try game.tick(dt: 0.05, at: now) }
    } else {
      try game.board.skipPlayback()
      if game.board.need?.kind != "over" { try game.board.resign() }
      for _ in 0..<4000 where game.board.need?.kind != "over" { now += 0.05; try game.tick(dt: 0.05, at: now) }
    }
    try #require(game.board.need?.kind == "over")
    return try #require(game.save(mode).finishedMatch())
  }

  @Test(arguments: [
    (HandGame.Mode.kingrace, false), (.kingrace, true), (.many, false), (.many, true),
    (.baseball, true), (.power, true), (.kubb, true),
  ])
  func everyThrowOfASavedGamePlays(_ mode: HandGame.Mode, throwing: Bool) throws {
    try temporary { defaults, dir in
      let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      let match = try played(game, mode, throwing: throwing, throwsMade: mode == .many ? 30 : 12)
      let lanes = Set(match.actions.compactMap { (try? JSONNode.parse($0.text))?["lane"]?.string })
      #expect(match.throwCount > 3 && (!mode.racing || lanes.count >= (mode == .many ? 8 : 2) - (throwing ? 0 : 1)))
      let replay = try SoloReplay(match: match, appVersion: "test", catalog: .development())
      let shown = try HandGame(appVersion: "test", defaults: defaults, directory: dir, replay: replay)
      var frames = 0
      while !replay.ended, frames < 40_000 {
        try shown.tick(dt: 0.05, at: 0)
        frames += 1
      }
      #expect(replay.ended && replay.info.done && !replay.info.differs, "\(replay.info) after \(frames)")
      // the header's clock tells the race's time, though a replay runs none
      #expect(!mode.racing || shown.raceMs > 0)
      // the throw to go is played too, and is no "throw" of the log
      let togo = match.actions.contains { (try? JSONNode.parse($0.text))?["type"]?.string == "togo" } ? 1 : 0
      #expect(replay.board.landings == match.throwCount + togo, "\(replay.board.landings) of \(match.throwCount)")
      #expect(try replay.board.engine.hash() == match.hashes.last)
      replay.close()
    }
  }

  /// A game with other people comes from the api instead, by its mode's name (REPLAY in a
  /// mode's games).
  @Test(arguments: [HandGame.Mode.kingrace, .baseball, .power])
  func aGameWithOthersPlaysFromWhatTheApiKeeps(_ mode: HandGame.Mode) async throws {
    var body = ""
    try temporary { defaults, dir in
      let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      let match = try played(game, mode, throwing: true, throwsMade: 6)
      let log = zip(match.actions, match.hashes).map { JS.object([("a", .raw($0)), ("h", .string($1))]) }
      body = JS.object([
        ("pitch", .string("abcdefgh23")), ("v", .int(3)), ("variant", .string(mode.variant ?? "")),
        ("replay", .object([
          ("v", .int(1)), ("n", .int(1)), ("start", .string(match.start)), ("log", .array(log)),
          ("engine", .string(match.engine)), ("snap", .string(match.final ?? "")),
        ])),
      ]).ascii
    }
    // the screen test's answer (OnlineReplayTests says how it is made)
    if mode == .power, let folder = ProcessInfo.processInfo.environment["REPLAY_FIXTURES"] {
      try body.write(toFile: folder + "/mode-replay.json", atomically: true, encoding: .utf8)
    }
    let answer = try JSONNode.parse(body)
    let replay = try await OnlineReplay.open(pitch: "abcdefgh23", n: 1, appVersion: "test", catalog: .development()) {
      try ReplayAnswer.read(answer, pitch: "abcdefgh23", n: 1, variant: mode.variant)
    }
    replay.setSpeed(4)
    for _ in 0..<40_000 where !replay.ended { try replay.tick(0.05) }
    #expect(replay.ended && replay.info.done && !replay.info.differs && replay.board.need?.kind == "over")
    replay.close()
    // another mode's name gets nothing
    await #expect(throws: ReplayRefusal.missing(1)) {
      try await OnlineReplay.open(pitch: "abcdefgh23", n: 1, appVersion: "test", catalog: .development()) {
        try ReplayAnswer.read(answer, pitch: "abcdefgh23", n: 1, variant: "other")
      }
    }
  }
}

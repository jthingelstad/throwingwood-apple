import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

// ci-reads: PitchSession
/// REPLAY at the end of a match against the bots (3.1, the web's src/replay/player.js): the
/// kept match set out again on a board of its own and played through to the same end, with
/// NEXT THROW and BACK.
@MainActor struct SoloReplayTests {
  private func armPoints(_ d: DialState) throws -> [CGPoint] {
    let dt = 1.0 / 60
    let back = try #require(d.powerLo.flatMap { lo in d.powerHi.map { (lo + $0) / 2 } })
    let stop = try #require(d.releaseLo.flatMap { lo in d.releaseHi.map { (lo + $0) / 2 } })
    var a = -5.0
    var angles = [0.0, a]
    while a > -back {
      a = max(-back, a - 400 * dt)
      angles.append(a)
    }
    while a < stop {
      a = min(stop, a + 2400 * dt)
      angles.append(a)
    }
    return angles.map { a in CGPoint(x: sin(a * .pi / 180), y: cos(a * .pi / 180)) }
  }

  /// The person's throw on the dial, released: its recording starts playing.
  private func personThrows(_ app: PitchSession) throws {
    for p in try armPoints(app.dial) {
      app.sample(p)
      try app.tick(1.0 / 60)
    }
    app.sample(nil)
    try app.tick(1.0 / 60)
  }

  /// A solo match (the throw to go off), played by the person to the computer's first throw.
  private func atComputersTurn(_ save: MatchSave? = nil) throws -> PitchSession {
    let app = try PitchSession(appVersion: "test")
    // one match every time: in about 1 random match of 100 the computer misses its timing here
    // and swings again, which takes twice as long
    try app.startSolo(name: "Mighty Maple", selections: app.options.withoutTogo, save: save, seed: 7)
    for _ in 0..<20000 {
      app.dismissHandoff()
      if app.need?.kind == "throw", app.need?.cpu == true, !app.playing, !app.raiseShowing { break }
      if app.playing {
        try app.skipPlayback()
      } else if app.canAim, app.need?.cpu != true {
        try personThrows(app)
      } else {
        try app.tick(0.05)
      }
    }
    try #require(app.need?.kind == "throw" && app.need?.cpu == true)
    return app
  }

  /// A short finished match: the person's throws, then RESIGN on the computer's turn.
  private func finished() throws -> FinishedSoloMatch {
    let dir = URL.temporaryDirectory.appending(path: "replay-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let app = try atComputersTurn(save)
    try app.resign()
    for _ in 0..<100_000 where app.inFlight || app.need?.kind != "over" { try app.tick(1.0 / 60) }
    try #require(app.need?.kind == "over")
    return try #require(save.finishedMatch())
  }

  @Test func aKeptMatchPlaysThroughToTheSameEnd() throws {
    let match = try finished()
    let replay = try SoloReplay(match: match, appVersion: "test")
    #expect(replay.playing && !replay.ended && replay.info.i == 0 && replay.info.total == match.actions.count)
    #expect(!replay.board.acceptsInput && replay.board.watching)
    var frames = 0, played = false
    while !replay.ended, frames < 200_000 {
      try replay.tick(1.0 / 30)
      played = played || replay.board.playing
      frames += 1
    }
    #expect(replay.ended && played)
    #expect(replay.info.done && !replay.info.differs)
    #expect(replay.board.need?.kind == "over")
    #expect(replay.board.need?.winner?.winner == match.winner)
    #expect(try replay.board.engine.hash() == match.hashes.last)
  }

  @Test func pauseNextThrowBackAndSpeed() throws {
    let match = try finished()
    let replay = try SoloReplay(match: match, appVersion: "test")
    replay.setPlaying(false)
    for _ in 0..<120 { try replay.tick(1.0 / 30) }
    #expect(replay.info.i == 0, "nothing moves while paused")
    // NEXT THROW while paused: the first throw plays, then the replay holds
    try replay.nextThrow()
    #expect(replay.board.playing)
    for _ in 0..<20_000 where replay.board.playing { try replay.tick(1.0 / 30) }
    let held = replay.info.i
    #expect(held >= 1)
    for _ in 0..<120 { try replay.tick(1.0 / 30) }
    #expect(replay.info.i == held && !replay.playing)
    // BACK: the start of the turn
    try replay.back()
    #expect(replay.info.i < held && !replay.board.playing)
    replay.nextSpeed()
    #expect(replay.speed == 2)
    replay.nextSpeed()
    replay.nextSpeed()
    #expect(replay.speed == 1)
    // from the end, REPLAY AGAIN starts over
    replay.setPlaying(true)
    for _ in 0..<200_000 where !replay.ended { try replay.tick(1.0 / 30) }
    #expect(replay.ended)
    try replay.load()
    #expect(replay.info.i == 0 && replay.playing && !replay.ended)
  }

  @Test func aPlayingReplayAsksForFramesThroughItsWaits() throws {
    let replay = try SoloReplay(match: try finished(), appVersion: "test")
    // the wait before the first throw: nothing moves on the board, yet the replay needs frames
    #expect(!replay.board.playing)
    #expect(try replay.tick(1.0 / 60))
    replay.setPlaying(false)
    #expect(try replay.tick(1.0 / 60) == false)
  }

  @Test func fourTimesIsFourTimesAtThirtyHertz() throws {
    let match = try finished()
    func frames(_ speed: Double) throws -> Int {
      let replay = try SoloReplay(match: match, appVersion: "test")
      while replay.speed != speed { replay.nextSpeed() }
      var n = 0
      while replay.info.i < 2, n < 100_000 { try replay.tick(1.0 / 30); n += 1 }
      return n
    }
    let one = try frames(1), four = try frames(4)
    // at 30 Hz the board's 50 ms clamp once held 4x to 1.5x
    #expect(Double(four) < Double(one) / 3, "1x \(one) frames, 4x \(four)")
  }

  @Test func theComputersWaitEndsAtItsRelease() throws {
    let replay = try SoloReplay(match: try finished(), appVersion: "test")
    // to the first wait before a computer's throw
    var n = 0
    while !(replay.waitCpu && !replay.board.playing), !replay.ended, n < 100_000 {
      try replay.tick(1.0 / 30)
      n += 1
    }
    #expect(replay.waitCpu, "the review match reaches a computer's throw")
    // its swing runs in the engine and holds at the release, well before the six seconds
    let i = replay.info.i
    var waited = 0.0
    while replay.info.i == i, !replay.board.playing, waited < SoloReplay.Tune.cpuMost + 1 {
      try replay.tick(1.0 / 30)
      waited += 1.0 / 30
    }
    #expect(waited < SoloReplay.Tune.cpuMost - 0.5, "waited \(waited) s")
  }

  @Test func pausedMidThrowTheBoardStandsStill() throws {
    let replay = try SoloReplay(match: try finished(), appVersion: "test")
    var n = 0
    while (replay.board.playbackProgress ?? 0) < 0.3, n < 100_000 {
      try replay.tick(1.0 / 30)
      n += 1
    }
    replay.setPlaying(false)
    let at = replay.board.playbackProgress
    #expect(at != nil)
    for _ in 0..<60 { #expect(try replay.tick(1.0 / 30) == false) }
    #expect(replay.board.playbackProgress == at, "a paused throw does not move")
  }

  /// Paused while the engine still computes a throw, NEXT THROW goes on all the same.
  @Test func nextThrowWhileAThrowIsComputed() throws {
    let replay = try SoloReplay(match: try finished(), appVersion: "test")
    replay.board.sliceBudgetMs = 0.5  // keep it in the engine even on a fast host
    var n = 0
    while !replay.stepping, n < 100_000 {
      try replay.tick(1.0 / 30)
      n += 1
    }
    try #require(replay.stepping)
    replay.setPlaying(false)
    let at = replay.info.thrown
    try replay.nextThrow()
    for _ in 0..<20_000 where replay.stepping || replay.board.playing || replay.info.thrown < at + 2 { try replay.tick(1.0 / 30) }
    let held = replay.info
    #expect(held.thrown == at + 2 && !replay.playing, "that throw and the next")
    for _ in 0..<120 { try replay.tick(1.0 / 30) }
    #expect(replay.info == held, "and it holds there")
  }

  @Test func nextThrowDuringARaiseEndsItAndKeepsTheMatch() throws {
    let match = try finished()
    let replay = try SoloReplay(match: match, appVersion: "test")
    var n = 0
    while !replay.board.raiseShowing, !replay.ended, n < 200_000 {
      try replay.tick(1.0 / 30)
      n += 1
    }
    #expect(replay.board.raiseShowing, "the review match has a raise to watch")
    try replay.nextThrow()
    #expect(!replay.board.raiseShowing)
    for _ in 0..<200_000 where !replay.ended { try replay.tick(1.0 / 30) }
    #expect(replay.ended)
    #expect(try replay.board.engine.hash() == match.hashes.last)
  }

  @Test func aMatchOnAnEngineNotCarriedIsOld() throws {
    let match = try finished()
    let text = match.json.text.replacingOccurrences(of: "\"engine\":\"\(match.engine)\"", with: "\"engine\":\"0.1.0\"")
    let old = try #require(FinishedSoloMatch(json: text))
    #expect(throws: OldMatch.self) { try SoloReplay(match: old, appVersion: "test") }
  }

  /// A side of several: the end card says each player's batons (Codex on #502: they were never read).
  @Test func theWinnersCardHasEachPlayersBatons() throws {
    func winner(_ players: String) throws -> MatchNeed.Winner {
      try JSONDecoder().decode(MatchNeed.Winner.self, from: Data("""
        {"winner":"A","winnerName":"Team A","turns":5,"hits":7,"thrown":20,"minutes":6\(players)}
        """.utf8))
    }
    let two = try winner(#","players":[{"name":"Birch","hits":4,"thrown":10},{"name":"Moss","hits":3,"thrown":10}]"#)
    #expect(two.players?.map(\.name) == ["Birch", "Moss"] && two.players?.map(\.hits) == [4, 3])
    #expect(try winner(#","players":{}"#).players == nil, "an empty Lua table")
    #expect(try winner("").players == nil, "an older engine")
  }
}

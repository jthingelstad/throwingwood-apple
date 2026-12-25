import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// Watch bots (the web's `startWatch`): whole matches, North against South, the pace, the
/// next match by itself and STOP. Nothing is sent.
@MainActor struct BotsMatchTests {
  private static let options = ["scene": "beach", "computer": "pro", "stacking": "on", "togo": "on"]
  private func folder() -> URL { .temporaryDirectory.appending(path: "bots-tests-\(UUID().uuidString)") }
  /// The shortest stands, so a match is soon over.
  private func match(_ folder: URL, seed: Int = 7) throws -> BotsMatch {
    try BotsMatch(selections: Self.options, appVersion: "4.0.0", folder: folder, seed: { seed }, pick: { $0.lowerBound })
  }
  private func toTheEnd(_ bots: BotsMatch) throws {
    var frames = 0
    while !bots.waits, frames < 400_000 {
      try bots.tick(0.05)
      if bots.board.playing { try bots.board.skipPlayback() }
      frames += 1
    }
    #expect(bots.waits)
  }

  @Test func theyPlayOnTheSavedOptionsAndNobodyActs() throws {
    let dir = folder(), bots = try match(dir)
    defer { bots.close() }
    try bots.play()
    let board = bots.board
    #expect(board.watching && !board.canAim && !board.computerTurn)
    #expect(board.scene.look == "beach")
    #expect(board.need?.teams == ["A": "North", "B": "South"])
    #expect(board.need?.setup?.thrower?.name == "North")
    let start = try #require(board.matchStart)
    let opts = try #require(try JSONNode.parse(start)["opts"])
    #expect(opts["raising"]?.string == "auto" && opts["computer"]?.string == "pro")
    // the web hands on neither
    #expect(opts["stacking"]?.bool != true)
    #expect(board.need?.kind == "throw", "no throw to go")
  }

  @Test func theThrowerStandsFirst() throws {
    let bots = try match(folder())
    defer { bots.close() }
    try bots.play()
    // the first throw of a match: before it, and the other team stepping up
    var stood = 0.0
    while !bots.board.playing, stood < 60 {
      try bots.tick(0.05)
      stood += 0.05
      if bots.pause > 0 { #expect(!bots.board.playing) }
    }
    #expect(stood >= BotsTune.before.lowerBound + BotsTune.turn.lowerBound)
    #expect(stood < 40)
  }

  /// A screen that draws only while a frame is asked for (Reduce Motion, a still scene) never
  /// stops short of a throw.
  @Test func aFrameIsAskedForUntilTheThrow() throws {
    let bots = try match(folder())
    defer { bots.close() }
    try bots.play()
    var frames = 0
    while !bots.board.playing, frames < 2_000 {
      #expect(try bots.tick(0.05), "stopped after \(frames) frames")
      frames += 1
    }
    #expect(bots.board.playing)
  }

  /// The wide view marks where the thrower stands, and gives no aim away (the web's).
  @Test func theWideViewMarksTheThrower() throws {
    let bots = try match(folder())
    defer { bots.close() }
    try bots.play()
    #expect(try bots.board.watchWide(size: CGSize(width: 1180, height: 820), safe: ScreenInsets()))
    for _ in 0..<3 {
      #expect(bots.board.scene.thrower != nil)
      #expect(bots.board.scene.marker == nil && bots.board.scene.arc == nil)
      while !bots.board.playing { try bots.tick(0.05) }
      while bots.board.playing {
        try bots.board.skipPlayback()
        try bots.tick(0.05)
      }
      for _ in 0..<40 where bots.board.need?.kind != "throw" { try bots.tick(0.05) }
    }
  }

  @Test func aMatchEndsAndTheNextStartsByItself() throws {
    let dir = folder(), bots = try match(dir)
    try bots.play()
    try toTheEnd(bots)
    #expect(try !bots.board.sheet().text.isEmpty)
    let first = try #require(bots.board.need?.winner)
    #expect(["North", "South"].contains(first.winnerName))
    // 19 s: still the card; then the next, and the other team throws first
    for _ in 0..<380 { try bots.tick(0.05) }
    #expect(bots.begun == 1 && bots.waits)
    for _ in 0..<30 { try bots.tick(0.05) }
    #expect(bots.begun == 2 && !bots.waits)
    #expect(bots.board.need?.setup?.thrower?.name == "South")
    // STOP THE BOTS: the card stays, and NEXT MATCH still goes on
    try toTheEnd(bots)
    bots.stop()
    for _ in 0..<600 { try bots.tick(0.05) }
    #expect(bots.begun == 2 && bots.board.need?.kind == "over")
    try bots.play()
    #expect(bots.begun == 3 && bots.board.need?.setup?.thrower?.name == "North")
    bots.close()
    #expect(!FileManager.default.fileExists(atPath: dir.path))
  }

  @Test func theEndCardsWords() throws {
    let w = MatchNeed.Winner(winner: "A", winnerName: "North", turns: 12, hits: 19, thrown: 50, minutes: 7)
    #expect(EndWords.stats(w) == "12 turns  ·  7 min  ·  baton hits 38%")
    let short = MatchNeed.Winner(winner: "A", winnerName: "North", turns: 1, hits: nil, thrown: 0, minutes: 0)
    #expect(EndWords.stats(short) == "1 turn")
    #expect(EndWords.how("North toppled the king") == "North toppled the king")
  }
}

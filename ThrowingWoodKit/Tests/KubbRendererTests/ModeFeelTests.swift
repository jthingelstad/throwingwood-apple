import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

/// What a mode's pitch sounds like and shows, as on the web: the count to GO
/// (src/modes/speed/countdown.js) and the aim's arc by throw level (src/game/game.js).
@MainActor struct ModeFeelTests {
  private func game() throws -> HandGame {
    let folder = URL.temporaryDirectory.appending(path: "feel-" + UUID().uuidString)
    let name = "feel-" + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.removePersistentDomain(forName: name)
    defaults.set(true, forKey: HandGame.learned)
    return try HandGame(appVersion: "test", defaults: defaults, directory: folder)
  }

  @Test func aRaceCountsAloudToGo() throws {
    let game = try game()
    var heard: [PitchFeedback] = []
    game.board.onFeedback = { heard.append($0) }
    try game.begin(.init(mode: .kingrace, level: "standard", seed: 7))
    for i in 0...220 { try game.tick(dt: 1.0 / 60, at: 100 + Double(i) / 60) }
    let count = heard.filter {
      switch $0.sound { case .count, .go: true; default: false }
    }
    #expect(count == [
      PitchFeedback(sound: .count(gain: 0.5)), PitchFeedback(sound: .count(gain: 0.5)), PitchFeedback(sound: .count(gain: 0.5)),
      PitchFeedback(sound: .go, haptic: .go),
    ])
  }

  /// One game waits in a mode, the newest, as on the web: Speed's two share the place.
  @Test func aNewRaceTakesThePlaceOfTheOtherOne() throws {
    let race = try game()
    try race.begin(.init(mode: .kingrace, level: "standard", seed: 7))
    #expect(race.kept(.kingrace) == .resumable)
    // the same folder, opened again
    let next = try HandGame(appVersion: "test", defaults: race.defaults, directory: race.save(.kingrace).file.deletingLastPathComponent())
    #expect(next.kept(.kingrace) == .resumable)
    try next.begin(.init(mode: .many, level: "standard", seed: 7), replacing: true)
    #expect(next.kept(.many) == .resumable && next.kept(.kingrace) == .none)
  }

  @Test func someoneWhoComesInLaterHearsNoCount() throws {
    let game = try game()
    try game.begin(.init(mode: .kingrace, level: "standard", seed: 7))
    for i in 0...240 { try game.tick(dt: 1.0 / 60, at: 100 + Double(i) / 60) }
    let race = try #require(game.race)
    #expect(game.clock.ms > 0 && game.clock.beat(race) == nil)
    let late = RaceClock(defaults: try #require(UserDefaults(suiteName: "feel-" + UUID().uuidString)))
    #expect(late.ms == 0 && late.beat(race) == nil)
  }

  @Test func theArcFollowsTheThrowLevel() {
    #expect(ThrowChoice.showsArc(level: "easy", swinging: false) && ThrowChoice.showsArc(level: "easy", swinging: true))
    #expect(ThrowChoice.showsArc(level: "standard", swinging: false) && !ThrowChoice.showsArc(level: "standard", swinging: true))
    #expect(!ThrowChoice.showsArc(level: "hard", swinging: false) && !ThrowChoice.showsArc(level: "hard", swinging: true))
  }

  @Test(arguments: ["easy", "standard", "hard"]) func aModesPitchHidesIt(level: String) throws {
    let game = try game()
    try game.begin(.init(mode: .kubb, level: level, seed: 7))
    for _ in 0..<4000 where !(game.canThrow && game.board.scene.arc != nil) {
      game.board.dismissHandoff()
      try game.tick(dt: 1.0 / 30, at: 0)
    }
    try #require(game.canThrow && game.board.scene.arc != nil)
    #expect((game.picture(selected: .kubb, aiming: true).arc == nil) == (level == "hard"))
    #expect((game.board.aimed(game.board.scene, device: "easy", swinging: true).arc == nil) == (level != "easy"))
  }

  @Test func theLessonAlwaysShowsIt() throws {
    let game = try game()
    game.defaults.set("hard", forKey: ThrowChoice.key)
    try game.begin(.init(mode: .practice, level: "hard"), guide: true)
    try #require(game.canThrow && game.board.scene.arc != nil)
    #expect(game.picture(selected: .practice, aiming: true).arc != nil)
  }
}

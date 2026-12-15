import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// A level (Beginner, Club, Pro) is the computer's alone; a person's throw is Easy,
/// Standard or Hard (engine 1.3, `ThrowChoice`), the width of the meter's bars and never a
/// hidden miss (the owner, 2026-11-26: what you do shows). Standard is the engine's absent.
@MainActor struct ThrowLevelTests {
  private let levels = ["beginner", "club", "pro"]

  /// The solo set-up's level row is the computer's, the match's `computer` option; the
  /// person's entry carries their throw, and Standard goes as nothing.
  @Test func soloGivesTheComputerItsLevelAndThePersonTheirThrow() throws {
    for (chosen, sent) in [("hard", "hard"), ("standard", nil), ("easy", "easy")] as [(String, String?)] {
      let app = try PitchSession(appVersion: "test")
      var choices = app.options.defaults
      choices["computer"] = "beginner"
      try app.startSolo(name: "Mighty Maple", selections: choices, throw: chosen, save: nil)
      let snapshot = try JSONNode.parse(app.engine.call("snapshot"))
      #expect(snapshot["opts"]?["computer"]?.string == "beginner")
      let ada = try #require(snapshot["opts"]?["teams"]?["A"]?["players"]?.items.first)
      #expect(ada["name"]?.string == "Mighty Maple" && ada["level"] == nil)
      #expect(ada["throw"]?.string == sent, "\(chosen)")
    }
  }

  /// The engine's throw levels are the app's choices, in its order, Standard in the middle.
  @Test func theChoicesAreTheEngines() throws {
    let app = try PitchSession(appVersion: "test")
    #expect(app.options.throwLevels == ThrowChoice.choices.map(\.id))
    #expect(ThrowChoice.label == "Throw")
    #expect(ThrowChoice.sent("standard") == nil && ThrowChoice.sent("hard") == "hard")
    #expect(ThrowChoice.sent("pro") == nil && ThrowChoice.name("odd") == "Standard")
    let d = try #require(UserDefaults(suiteName: "throw-\(UUID().uuidString)"))
    #expect(ThrowChoice.load(d) == "standard")
    ThrowChoice.keep("easy", in: d)
    #expect(ThrowChoice.load(d) == "easy")
    ThrowChoice.keep("beginner", in: d)
    #expect(ThrowChoice.load(d) == "easy")
  }

  /// What you do shows: since engine 3.1.1 Easy aims on Standard's bars (it swings slower
  /// instead, `TimedThrow.sweep(for:)`), Hard's are narrower, on a practice throw; the
  /// computer's levels never touch a person's meter.
  @Test func theThrowIsTheBarsWidth() throws {
    func bars(_ json: String, level: String? = nil) throws -> (Double, Double) {
      let engine = try Engine(appVersion: "test")
      _ = try engine.call("new", json: json)
      if let level { _ = try engine.call("setLevel", json: #"{"level":"\#(level)"}"#) }
      let dial = try #require(JSONNode.parse(engine.call("view"))["dial"])
      let power = try #require(dial["powerHi"]?.double) - (try #require(dial["powerLo"]?.double))
      let release = try #require(dial["releaseHi"]?.double) - (try #require(dial["releaseLo"]?.double))
      return (power, release)
    }
    let base = #"{"mode":"practice","surface":"grass""#
    let standard = try bars(base + "}")
    let easy = try bars(base + #","throw":"easy"}"#)
    let hard = try bars(base + #","throw":"hard"}"#)
    #expect(easy == standard)
    // hard keeps standard's power bar (its floor) and narrows the release
    #expect(hard.0 <= standard.0 && hard.1 < standard.1)
    for level in levels { #expect(try bars(base + "}", level: level) == standard, "\(level)") }
  }

  /// The person's practice carries the throw; a new choice starts a new practice.
  @Test func practiceCarriesTheThrow() throws {
    let app = try PitchSession(appVersion: "test")
    try app.practice(throw: "hard")
    #expect(app.practiceThrow == "hard")
    try app.practice(throw: "standard")
    #expect(app.practiceThrow == nil)
  }

  /// A throw level changed while a practice throw plays (the menu over it) waits for the
  /// throw to play out (the web's afterPlay), then runs; with none playing, at once.
  @Test func aChangeWaitsForTheThrowPlaying() async throws {
    let app = try PitchSession(appVersion: "test")
    try app.practice()
    var ran = 0
    app.whenPlayedOut { ran += 1 }
    #expect(ran == 1)
    let d = app.dial
    let back = try #require(d.powerLo.flatMap { lo in d.powerHi.map { (lo + $0) / 2 } })
    let stop = try #require(d.releaseLo.flatMap { lo in d.releaseHi.map { (lo + $0) / 2 } })
    var a = -5.0
    var angles = [0.0, a]
    while a > -back { a = max(-back, a - 400 / 60); angles.append(a) }
    while a < stop { a = min(stop, a + 2400 / 60); angles.append(a) }
    for a in angles {
      app.sample(CGPoint(x: sin(a * .pi / 180), y: cos(a * .pi / 180)))
      try app.tick(1.0 / 60)
    }
    app.sample(nil)
    for _ in 0..<120 where !app.playing { try app.tick(1.0 / 60) }
    try #require(app.playing)
    app.whenPlayedOut { ran += 1 }
    try app.tick(1.0 / 60)
    try await Task.sleep(for: .milliseconds(20))
    #expect(ran == 1, "not while the throw plays")
    for _ in 0..<4000 where app.playing { try app.tick(1.0 / 30) }
    #expect(!app.playing)
    try await Task.sleep(for: .milliseconds(50))
    #expect(ran == 2)
  }

  /// The screens: the solo card and the lobby show the player's line and the Throw row;
  /// no screen words a level as the player's difficulty, and the computer's level is
  /// never the person's.
  @Test func theScreensOfferTheThrowNotALevel() throws {
    let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appending(path: "../../../ThrowingWood").standardized
    func body(_ file: String, _ view: String) throws -> String {
      let text = try String(contentsOf: app.appending(path: file), encoding: .utf8)
      let start = try #require(text.range(of: "struct \(view): View"))
      let rest = text[start.upperBound...]
      let end = rest.range(of: "\nstruct ")?.lowerBound ?? rest.endIndex
      return String(rest[..<end])
    }
    // the lobby: your name and your throw on the You row (the Lobby board, Easy / Std / Hard)
    let lobby = try body("PitchLobby.swift", "LobbyCard")
    #expect(lobby.contains("model.playedName") && lobby.contains("ThrowChoice.choices") && lobby.contains("model.throwLevel"))
    // the Backyard: your throw on your seat, this game's alone (the web's backyard.js)
    let backyard = try body("BackyardLobby.swift", "BackyardLobby")
    #expect(backyard.contains("ThrowChoice.name(throwShown)") && backyard.contains("model.start(throw: throwNow)"))
    let all = try FileManager.default.contentsOfDirectory(atPath: app.path)
      .filter { $0.hasSuffix(".swift") }
    for name in all {
      let text = try String(contentsOf: app.appending(path: name), encoding: .utf8)
      #expect(!text.contains("Your level") && !text.contains("Throwing at"), "\(name) shows the player's level")
      #expect(!text.contains("LevelSetting(") && !text.contains("LevelLine("), "\(name) presents a level")
      #expect(!text.contains("pitch.throwLevel"), "\(name) reads the old kept level")
    }
  }
}

import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// Kid matches (engine 0.15, kubb-engine docs/notes/kid-mode.md): the Kid computer makes
/// the match a Kid match. Kid mode is gone from the apps (Jamie, 2026-12-09: "remove kid
/// mode from throwing wood entirely"); the app still draws one for a 2.0 host's Kid pitch,
/// which played on engine 1.13, the last engine with Kid. Since 3.2 the app carries 3.2 alone,
/// so no Kid match can be played; the tests that played one on the carried 1.13 engine went
/// with it. What stays: the newest offers no Kid, and the Kid words never tell a child they
/// were punished or lost.
@MainActor struct KidTests {
  /// The newest engine has no Kid: the Computer row is Beginner, Club and Pro.
  @Test func kidIsOffTheComputerRow() throws {
    let app = try PitchSession(appVersion: "test")
    let row = try #require(app.options.cardRows(app.options.defaults).first { $0.id == "computer" })
    #expect(row.choices.map { $0[0] } == ["beginner", "club", "pro"])
    #expect(!app.options.levels.contains("kid"))
  }

  @Test func theKicker() throws {
    func need(_ json: String) throws -> MatchNeed { try JSONDecoder().decode(MatchNeed.self, from: Data(json.utf8)) }
    #expect(HandoffWords.kid(try need(#"{"kind":"throw","kid":true,"setup":{"n":1,"of":6,"projectile":"baton","label":"","kingShot":true}}"#)) == "Kid match · the king from your line")
    #expect(HandoffWords.kid(try need(#"{"kind":"raise","kid":true}"#)) == "Kid match")
    #expect(HandoffWords.kid(try need(#"{"kind":"throw"}"#)) == nil)
    for line in [HandoffWords.kidLines.cones, HandoffWords.kidLines.king, HandoffWords.kidLines.plain] {
      for word in ["punish", "lose", "lost", "out"] { #expect(!line.lowercased().contains(word)) }
    }
  }

  /// The flag a Kid ruling shows (the web's flagFor): the king stood back up and a kubb
  /// placed say so; a helicopter that counts shows what it did, never HELICOPTER.
  @Test(arguments: [
    (#"{"flag":"1 DOWN","ruling":{"short":"KING BACK UP","code":"field","parts":[{"code":"field"},{"code":"kingUp"}]}}"#, "KING BACK UP"),
    (#"{"flag":"MISS","ruling":{"short":"KING BACK UP","code":"kingUp","parts":[{"code":"kingUp"}]}}"#, "KING BACK UP"),
    (#"{"flag":"IN","ruling":{"short":"OUT TWICE: PLACED","code":"placed","parts":[{"code":"placed"}]}}"#, "OUT TWICE: PLACED"),
    (#"{"flag":"HELICOPTER","ruling":{"short":"1 DOWN","code":"field","parts":[{"code":"field"},{"code":"helicopterCounts"}]}}"#, "1 DOWN"),
    (#"{"flag":"2 DOWN","ruling":{"short":"2 DOWN","code":"field","parts":[{"code":"field"},{"code":"helicopterCounts"}]}}"#, "2 DOWN"),
    (#"{"flag":"HELICOPTER","ruling":{"short":"HELICOPTER: DOESN'T COUNT","code":"helicopter"}}"#, "HELICOPTER"),
    (#"{"flag":"2 DOWN"}"#, "2 DOWN"),
  ])
  func kidRulingsFlag(json: String, flag: String) throws {
    let r = try JSONDecoder().decode(ThrowResult.self, from: Data(json.utf8))
    #expect(r.shownFlag == flag)
  }
}

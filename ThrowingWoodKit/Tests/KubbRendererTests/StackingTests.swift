import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// Kubb Stacking (engine 3.3.0, Jamie 2026-12-20; the web's tests/ui/stacking-row.test.mjs):
/// a match option, off by default, on the solo card, the Backyard sheet and a pitch's lobby,
/// with Jamie's words as its note. Held here: the newest engine offers the row, the card
/// starts Off, the words, the rows' order, the game line, that a match started with it on
/// is a stacking match (its snapshot says so), and that a stacked kubb is drawn at its height.
@MainActor struct StackingTests {
  static let jamie =
    "When thrown kubbs touch in the opposing half, stand them together as a stack where they landed, making them easier to knock down."

  @Test func theNewestEnginesCardHasItAfterThrowToGoOffByDefault() throws {
    let app = try PitchSession(appVersion: "test")
    #expect(app.options.rows.contains { $0.id == "stacking" })
    #expect(app.options.defaults["stacking"] == "off")
    let rows = app.options.cardRows(app.options.defaults).map(\.id)
    let togo = try #require(rows.firstIndex(of: "togo"))
    #expect(rows.firstIndex(of: "stacking") == togo + 1)
    #expect(SoloOptions.cardOrder.firstIndex(of: "stacking") == SoloOptions.cardOrder.firstIndex(of: "togo")! + 1)
    let row = try #require(app.options.rows.first { $0.id == "stacking" })
    #expect(row.choices.map { $0[0] } == ["off", "on"])
  }

  @Test func theWordsAreJamiesAndTheWebs() {
    #expect(BackyardWords.optionLabel["stacking"] == "Kubb Stacking")
    #expect(BackyardWords.optionNote["stacking"] == Self.jamie)
    #expect(BackyardWords.optionKeys == ["opening", "raising", "wind", "togo", "stacking"])
    #expect(LobbyWords.rows["stacking"] == "Kubb Stacking")
    #expect(LobbyWords.notes["stacking"]?["on"] == Self.jamie)
    #expect(LobbyWords.notes["stacking"]?["off"] == Self.jamie)
    #expect(LobbyWords.order == ["opening", "raising", "wind", "togo", "stacking", "computer"])
  }

  @Test func theGameLineNamesItOnlyWhenOn() {
    #expect(
      LobbyWords.gameLine(["opening": "2-4-6", "togo": "on", "stacking": "on"], wind: nil)
        == "2-4-6 · throw for first · kubb stacking")
    #expect(!LobbyWords.gameLine(["opening": "2-4-6", "stacking": "off"], wind: nil).contains("stacking"))
    #expect(!LobbyWords.gameLine(["opening": "2-4-6"], wind: nil).contains("stacking"))
    // more on a side than the host's Sides: as they sit
    #expect(LobbyWords.gameLine(["opening": "2-4-6"], wind: nil, sides: 1, seated: [2, 1]) == "2 v 1 · 2-4-6")
    #expect(LobbyWords.gameLine(["opening": "2-4-6"], wind: nil, sides: 2, seated: [2, 0]) == "2 v 2 · 2-4-6")
  }

  /// On: the match is a stacking match (`stacking: true` to newMatch, kept in the
  /// snapshot); off: nothing is passed, and the match is the one it always was.
  @Test func aMatchStartedWithItOnIsAStackingMatch() throws {
    let app = try PitchSession(appVersion: "test")
    try app.startSolo(
      name: "Mighty Maple", selections: app.options.defaults.merging(["stacking": "on"]) { $1 }, save: nil, seed: 5)
    #expect(app.engine.minor == Engine.newest)
    #expect(try app.engine.call("snapshot").contains(#""stacking":true"#))
    let off = try PitchSession(appVersion: "test")
    try off.startSolo(name: "Mighty Maple", selections: off.options.defaults, save: nil, seed: 5)
    #expect(try !off.engine.call("snapshot").contains("stacking"))
  }

  /// A stacked kubb comes in the items with its own z, above the one under it (kubb-engine
  /// docs/CLIENTS.md "3.3.0"): the wood is drawn at that height, never put back on the ground.
  @Test func aStackedKubbIsDrawnAtItsHeight() throws {
    let app = try PitchSession(appVersion: "test")
    let projection = app.scene.projection(CGSize(width: 390, height: 844), app.camera)
    let low = Piece(id: "b1", kind: "kubb", team: "B", x: 0.2, y: 7, z: 0.075, qw: 1, qx: 0, qy: 0, qz: 0)
    var high = low
    high.z = 0.225
    let a = Solid(low, in: app.scene, projection: projection)
    let b = Solid(high, in: app.scene, projection: projection)
    #expect(abs(b.piece.z - a.piece.z - 0.15) < 1e-9)
  }
}

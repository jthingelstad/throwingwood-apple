import Foundation
import Testing

@testable import KubbEngine
@testable import KubbPitch
@testable import KubbRenderer

/// The flat pieces' tones are the engine's (`wood.palette`'s `wood`, `stake`, `ink`,
/// `kingMark`, `batonShade`; Jamie, 2026-12-08), so a served look recolours them too (Codex
/// on #193). The app's own constants are only the fallback.
@Suite struct PiecePaintTests {
  /// The engine's values for each scene (core/palette.lua), not the app's old constants.
  @Test func theTonesAreTheEngines() {
    let day = PiecePaint.of("day")
    #expect(day.stake.top == 0xb38550 && day.stake.light == 0xc9a06a)
    #expect(day.stake.shade == 0x8a6234 && day.stake.end == 0xb38550 && day.stake.endShade == 0x8a6234)
    #expect(day.wood.top == 0xf6e4bf && day.wood.ring == 0xc0935a && day.kingWood == day.wood)
    #expect(day.outline == 0x16130f && day.shadowFill == 0x16130f && day.kingMark == 0x2a2118)
    #expect(day.batonShade == nil)
    // the Court's stakes are its own, light on the foam
    let court = PiecePaint.of("court").stake
    #expect(court.top == 0xfcf4db && court.light == 0xf3c163 && court.shade == 0xb78144)
    // the app's Minnesota is the palette's snow, and a look this build does not draw is Park's
    #expect(PiecePaint.of("minnesota").stake == PiecePaint.of("snow").stake)
    #expect(PiecePaint.of("forest").stake == day.stake && PiecePaint.of("forest").outline == day.outline)
    // Black & White: one bit, a baton's shaded side its own
    let bw = PiecePaint.of("bw")
    #expect(bw.wood.top == 0xffffff && bw.wood.shade == 0 && bw.wood.grain == 0)
    #expect(bw.stake.endShade == 0 && bw.outline == 0 && bw.kingMark == 0 && bw.batonShade == 0)
    // Camping: the engine's tones; its gold king is the app's (the engine has no king wood)
    let night = PiecePaint.of("night")
    #expect(night.wood.top == 0xf4fffc && night.stake.light == 0xc4ecff && night.outline == 0x060a13)
    #expect(night.kingWood == PiecePaint.night.kingWood && night.kingWood != night.wood)
    #expect(night.shadowFill == PiecePaint.night.shadowFill, "a translucent shadow, not ink")
    // Techno: the engine's ink and king's marks are its lights
    let neon = PiecePaint.of("neon")
    #expect(neon.outline == 0xe9fbff && neon.kingMark == 0xff5c9d && neon.wood.bevel == 0x5d6b80)
  }

  /// Every scene the engine has is read; nothing is left to the fallback.
  @Test func everySceneIsInThePalette() {
    for look in SceneID.drawn.union(["day"]) {
      let e = ScenePalette.pieces[ScenePalette.id(look)]
      #expect(e != nil && e?.wood.count == 9 + (look == "night" ? 1 : 0), "\(look)")
      #expect((e?.stake.count ?? 0) >= 5 && e?.ink != nil && e?.kingMark != nil, "\(look)")
    }
  }

  /// When the engine cannot answer, the app's own tones hold.
  @Test func withoutTheEngineTheAppsOwnHold() {
    let day = PiecePaint.day.served(nil)
    #expect(day.stake == PiecePaint.day.stake && day.outline == PiecePaint.day.outline)
    #expect(PiecePaint.day.stake.top == 0xc9a06a)
    let partial = PiecePaint.day.served(ScenePalette.PieceEntry(stake: ["top": 0x010203]))
    #expect(partial.stake.top == 0x010203 && partial.stake.light == 0xc9a06a && partial.wood == PiecePaint.day.wood)
  }

  /// A served look recolours the flat pieces: what a wood engine given the look answers is
  /// what the pieces are painted with.
  @MainActor @Test func aServedLookRecoloursThePieces() throws {
    let over = #"""
      {"scenes":{"day":{"stake":{"top":1193046},"wood":{"grain":65280},"ink":66051,"kingMark":16711680},
      "neon":{"ink":255,"kingMark":65535}}}
      """#
    let look = try ServedLookTests.made(over)
    let s = UserDefaults(suiteName: "piece-paint-\(UUID().uuidString)")!
    s.set(look, forKey: LookCheck.keptKey)
    let served = ScenePalette.pieces(from: WoodEngine(store: s))
    let day = PiecePaint.day.served(served["day"])
    #expect(day.stake.top == 0x123456 && day.stake.light == 0xc9a06a)
    #expect(day.wood.grain == 0x00ff00 && day.kingWood.grain == 0x00ff00)
    #expect(day.outline == 0x010203 && day.shadowFill == 0x010203 && day.kingMark == 0xff0000)
    // Techno's lights follow: the stake's edge is the served ink, the standing king's the marks
    let neon = PiecePaint.neon.served(served["neon"])
    let stake = Piece(id: "s", kind: "stake", team: nil, x: 0, y: 0, z: 0.1, qw: 1, qx: 0, qy: 0, qz: 0)
    let king = Piece(id: "k", kind: "king", team: nil, x: 0, y: 4, z: 0.15, qw: 1, qx: 0, qy: 0, qz: 0)
    #expect(neon.outline == 0x0000ff && neon.litOf?(stake).ink == 0x0000ff)
    #expect(neon.litOf?(king).ink == 0x00ffff)
    // and an engine with no look keeps the bundled palette
    let bundled = ScenePalette.pieces(from: WoodEngine(store: UserDefaults(suiteName: "piece-paint-\(UUID().uuidString)")!))
    #expect(bundled["day"]?.stake["top"] == 0xb38550)
  }
}

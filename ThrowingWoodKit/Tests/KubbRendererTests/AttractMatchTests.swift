import Foundation
import Testing

@testable import KubbRenderer

/// The Apple TV's attract match (AttractMatch.swift, docs/TVOS.md "Attract mode"): the
/// computer against the computer on the TV's own engine, a whole match, and the next on
/// the next scene.
@MainActor struct AttractMatchTests {
  @Test func theScenesGoRoundAllNine() {
    var seen: [String] = []
    var s = "day"
    for _ in 0..<9 {
      seen.append(s)
      s = AttractTune.scene(after: s)
    }
    #expect(s == "day")
    #expect(seen == SceneID.catalogue.map(\.id))
    #expect(Set(seen).count == 9)
    #expect(AttractTune.scene(after: "nowhere") == "beach")
  }

  /// A match on the Park plays itself to its end at the screen's pace (60 frames a
  /// second), the computer throwing for both sides with nobody pressing anything, nothing
  /// kept; then the pitch rests and the Beach's match begins.
  @Test func aMatchPlaysToItsEndAndTheNextSceneBegins() throws {
    let board = try PitchSession(appVersion: "test")
    var seeds = [11, 12, 13]
    let a = AttractMatch(board: board, seed: { seeds.removeFirst() })
    let dt = 1.0 / 60
    a.tick(dt)
    #expect(a.begun == 1)
    #expect(a.scene == "day")
    #expect(board.watching)
    #expect(board.need?.kind == "throw")
    #expect(board.need?.cpu == true)
    #expect(!board.hasSoloSave)
    var sides = Set<String>(), throwsSeen = 0, wasPlaying = false
    var frames = 0
    let limit = 60 * 60 * 20  // twenty minutes of screen time at most
    while a.finished == 0 && frames < limit {
      a.tick(dt)
      frames += 1
      if let n = board.need, n.kind == "throw" {
        #expect(n.cpu == true)
        if let s = n.side { sides.insert(s) }
      }
      if board.playing && !wasPlaying { throwsSeen += 1 }
      wasPlaying = board.playing
    }
    let minutes = Double(frames) * dt / 60
    print("attract: a Pro match on the Park, \(throwsSeen) throws in \(String(format: "%.1f", minutes)) minutes of screen time")
    #expect(a.finished == 1)
    #expect(a.givenUp == 0)
    #expect(sides == ["A", "B"])
    #expect(throwsSeen >= 10)
    // the next scene's match, set out and thrown at
    #expect(a.begun == 2)
    #expect(a.scene == "beach")
    #expect(board.scene.look == "beach")
    // a scene picked on the start screen shows at once
    a.show("mars")
    #expect(a.scene == "mars" && board.scene.look == "mars" && a.finished == 1)
    #expect(board.need?.kind == "throw")
  }
}

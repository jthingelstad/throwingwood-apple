import Foundation
import Testing

@testable import KubbRenderer

/// Toppling the king (web 3.1.29, src/game/king-moment.js and tests/ui/king-moment.test.mjs):
/// the pitch shakes, KING! shows for a second, the phone's king haptic plays once at the
/// burst; under Reduce Motion nothing moves and KING! simply shows.
struct KingMomentTests {
  @Test func theNumbersAreTheWebs() {
    #expect(KingMoment.word == "KING!")
    #expect(KingMoment.wordMs == 1000 && KingMoment.shakeMs == 320 && KingMoment.shakeScale == 1.03)
    #expect(KingMoment.shake.map { [$0.x, $0.y] } == [[0, 0], [6, -4], [-5, 3], [4, 3], [-3, -2], [2, 1], [0, 0]])
    #expect(KingMoment.wordTop == 0.38 && KingMoment.wordDegrees == -3)
    #expect(KingMoment.fontSize(width: 200) == 56 && KingMoment.fontSize(width: 600) == 78)
    #expect(KingMoment.fontSize(width: 1920) == 112)
  }

  @Test func theShakeStepsThroughItsOffsetsAndEnds() throws {
    // at rest at its start, each step at its own sixth of the time, grown between
    let start = try #require(KingMoment.shake(atMs: 0))
    #expect(start.x == 0 && start.y == 0 && start.scale == 1)
    for (i, step) in KingMoment.shake.enumerated().dropFirst().dropLast() {
      let at = try #require(KingMoment.shake(atMs: 320 * Double(i) / 6))
      #expect(abs(at.x - step.x) < 1e-9 && abs(at.y - step.y) < 1e-9 && abs(at.scale - 1.03) < 1e-9)
    }
    let late = try #require(KingMoment.shake(atMs: 319.9))
    #expect(abs(late.x) < 0.01 && abs(late.y) < 0.01 && abs(late.scale - 1) < 0.001)
    #expect(KingMoment.shake(atMs: 320) == nil)
    #expect(KingMoment.shake(atMs: -1) == nil)
  }

  @Test func theWordPopsInHoldsAndFades() throws {
    let first = try #require(KingMoment.wordPose(atMs: 0))
    #expect(first.scale == 0.5 && first.opacity == 0 && first.degrees == -6)
    let pop = try #require(KingMoment.wordPose(atMs: 140))
    #expect(abs(pop.scale - 1.12) < 1e-6 && pop.opacity == 1 && pop.degrees == -3)
    // the spring runs past 1.12 on its way (cubic-bezier(0.3, 1.6, 0.5, 1))
    #expect(try #require(KingMoment.wordPose(atMs: 90)).scale > 1.12)
    for ms in [240.0, 500, 799] {
      let held = try #require(KingMoment.wordPose(atMs: ms))
      #expect(held.scale == 1 && held.opacity == 1 && held.degrees == -3)
    }
    let fading = try #require(KingMoment.wordPose(atMs: 900))
    #expect(abs(fading.opacity - 0.5) < 1e-9 && abs(fading.scale - 1.02) < 1e-9)
    #expect(KingMoment.wordPose(atMs: 1000) == nil, "gone after a second")
  }

  @Test func reduceMotionShowsTheWordStillAndNoShake() throws {
    var clock = KingMoment.Clock()
    clock.sync(count: 0, now: 0, visible: true)
    let s1 = clock.sync(count: 1, now: 10, visible: true)
    #expect(s1)
    #expect(clock.shake(now: 10.1, reduced: true) == nil)
    let still = try #require(clock.word(now: 10, reduced: true))
    #expect(still.scale == 1 && still.opacity == 1 && still.degrees == -3)
    #expect(clock.word(now: 10.999, reduced: true) != nil && clock.word(now: 11, reduced: true) == nil)
    #expect(clock.shake(now: 10.1, reduced: false) != nil)
  }

  @Test func aBoardPlaysOnlyKingsReachedWhileItIsOnTheScreen() {
    var clock = KingMoment.Clock()
    // the session's count when the board first looks: nothing plays
    let s2 = clock.sync(count: 3, now: 0, visible: true)
    #expect(!s2)
    #expect(!clock.live(now: 0))
    // a king reached off the screen is passed over, never played late
    let s3 = clock.sync(count: 4, now: 1, visible: false)
    #expect(!s3)
    let s4 = clock.sync(count: 4, now: 2, visible: true)
    #expect(!s4)
    // one on the screen starts now; a second replaces the first
    let s5 = clock.sync(count: 5, now: 3, visible: true)
    #expect(s5)
    #expect(clock.live(now: 3.5))
    let s6 = clock.sync(count: 6, now: 3.6, visible: true)
    #expect(s6)
    #expect(clock.start == 3.6 && clock.live(now: 4.5) && !clock.live(now: 4.7))
  }

  private struct Applied: Decodable { let recording: Recording }

  @MainActor @Test func theKingsBurstIsCountedOnceWithItsHaptic() throws {
    let board = try PitchSession(appVersion: "test")
    try board.practice()
    let url = try #require(Bundle.module.url(forResource: "king", withExtension: "json", subdirectory: "Fixtures/feel"))
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let action = try JSONSerialization.data(withJSONObject: #require(object["action"]))
    let applied: Applied = try board.read("apply", String(decoding: action, as: UTF8.self))
    #expect(applied.recording.timeline.bursts.contains { $0.kind == "king" && $0.takenBack != true })
    var kingHaptics = 0
    var countAtHaptic: Int?
    board.onFeedback = { cue in
      if cue.haptic == .king {
        kingHaptics += 1
        countAtHaptic = board.kingMoments
      }
    }
    let before = board.kingMoments
    try board.beginPlayback(applied.recording)
    for _ in 0..<4000 where board.playing { try board.tick(1.0 / 120) }
    #expect(board.kingMoments == before + 1)
    // the haptic is the PitchFeedback's own, played once, in the same frame as the moment
    #expect(kingHaptics == 1)
    #expect(countAtHaptic == before)
  }
}

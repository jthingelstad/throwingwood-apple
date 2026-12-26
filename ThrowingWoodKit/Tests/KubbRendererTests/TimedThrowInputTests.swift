import Foundation
import Testing

@testable import KubbRenderer

/// The one-button timed throw as BoardView plays it (THROW, POWER, RELEASE; the web's
/// throwButton and timedDial), judged on the engine's own dial, with the times given.
@Suite @MainActor struct TimedThrowInputTests {
  /// The engine's dial for a practice throw.
  private func dial() throws -> DialState { try PracticePitch(appVersion: "test").dial }

  /// THROW at `t0`, then POWER at the engine's arming point plus `extra` seconds.
  private func powered(_ dial: DialState, t0: Double = 100, extra: Double = 0.2) -> (TimedThrowInput, TimedThrow) {
    var input = TimedThrowInput()
    input.start(at: t0, level: "standard", contact: 7)
    let s = TimedThrow(descentAt: t0, level: "standard")
    let at = t0 + TimedThrow.descentAt(back: dial.deadDeg, descent: s.descent) + extra
    #expect(input.tap(at: at, dial: dial, now: at) == .swing)
    return (input, input.stroke!)
  }

  @Test func throwPowerReleaseThrowsAtTheArmTheSweepReached() throws {
    let dial = try dial()
    var input = TimedThrowInput()
    #expect(input.mayStart(now: 0) && !input.running && input.step == nil)
    input.start(at: 100, level: "standard", contact: 7)
    #expect(input.running && input.step == "power" && input.buttonWords(now: 100) == "POWER")
    #expect(!input.mayStart(now: 100), "one ring at a time")

    let (swinging, s) = powered(dial)
    input = swinging
    #expect(input.step == "release" && input.buttonWords(now: 101) == "RELEASE")
    // release in the middle of the engine's release bar
    let mid = ((dial.releaseLo ?? 52) + (dial.releaseHi ?? 66)) / 2
    let at = try #require(s.swingAt) + (s.back + mid) / s.sweep
    guard case .thrown(let back, let stop, let contact) = input.tap(at: at, dial: dial, now: at) else {
      Issue.record("a release on the sweep throws")
      return
    }
    #expect(contact == 7 && back == s.back)
    #expect(stop == dial.timedSampleStop(mid) || abs(stop - dial.timedSampleStop(mid)) < 1e-6)
    #expect(!input.running && input.contact == nil && input.step == nil)
    // the tap's arm stays a moment, its words for three seconds
    let last = try #require(input.last)
    #expect(last.stop != nil && last.back == s.back)
    #expect(input.hudAlpha(now: at) == 1)
    #expect(input.dial(dial, now: at + 0.5).dial.phase == "swinging")
    #expect(input.dial(dial, now: at + TimedThrowInput.armHold).dial == dial)
    // drawn as the hand, whose button goes straight back to THROW and which says no timing
    #expect(last.words == nil && last.miss == nil && input.buttonWords(now: at + 1) == nil)
    #expect(input.frame(at: at + 0.1, dial: dial) == nil && HandPose(nil, stop: last.stop, at: last.at, now: at + 0.1) != nil)
    #expect(input.mayStart(now: at), "a thrown tap never waits to rearm")
  }

  /// The hand on a 3.x stroke (Jamie, 2026-12-26: "used always"): that engine's own marks
  /// and speeds, back to POWER and forward to RELEASE.
  @Test func anOlderEnginesStrokeIsDrawnAsTheHand() throws {
    let dial = try dial()
    var input = TimedThrowInput()
    #expect(input.frame(at: 100, dial: dial) == nil)
    input.start(at: 100, level: "standard", contact: 7)
    let down = try #require(input.frame(at: 100.5, dial: dial))
    #expect(down.step == .power && abs(down.arm + 45) < 1e-6 && down.back == 0 && !down.guided)
    #expect(down.timing.powerLo == dial.powerLo && down.timing.releaseHi == dial.releaseHi)
    let (swinging, s) = powered(dial)
    let at = try #require(s.swingAt)
    let up = try #require(swinging.frame(at: at + 0.1, dial: dial))
    #expect(up.step == .release && abs(up.arm - (40 - s.back)) < 1e-6 && up.back == s.back)
    #expect(ThrowTeacher().cue(swinging, at: at, level: "standard", practice: false) == .gold)
  }

  @Test func powerTooSoonLetsTheThrowDownAndTheNextHalfSecondStartsNothing() throws {
    let dial = try dial()
    var input = TimedThrowInput()
    input.start(at: 100, level: "standard", contact: 3)
    #expect(input.tap(at: 100.001, dial: dial, now: 100.001) == .letDown(contact: 3))
    #expect(!input.running && input.last?.stop == nil)
    #expect(input.buttonWords(now: 100.1) == nil && input.last?.miss == .start)
    #expect(input.hudAlpha(now: 100.1) == nil, "no arm to hold after a let-down")
    #expect(!input.mayStart(now: 100.4))
    #expect(input.mayStart(now: 100.001 + TimedThrow.tune.rearm))
  }

  @Test func aSweepPastTwelveWithNoTapIsTooLate() throws {
    let dial = try dial()
    var (input, s) = powered(dial)
    let swingAt = try #require(s.swingAt)
    #expect(input.late(at: swingAt + 0.01, now: swingAt + 0.01) == nil, "still on the sweep")
    let past = swingAt + (s.back + TimedThrow.tune.cap + 1) / s.sweep
    #expect(input.late(at: past, now: past) == 7)
    #expect(!input.running && input.buttonWords(now: past) == nil && input.last?.miss == .missedRelease)
    #expect(input.late(at: past + 1, now: past + 1) == nil, "said once")
    #expect(!input.mayStart(now: past + 0.1))
  }

  @Test func theRingAtTheBottomWithNoPowerIsTooLate() {
    var input = TimedThrowInput()
    input.start(at: 100, level: "standard", contact: 9)
    let bottom = 100 + TimedThrow(descentAt: 100, level: "standard").descentTime
    #expect(input.late(at: bottom - 0.01, now: bottom) == nil)
    #expect(input.late(at: bottom + 1e-6, now: bottom) == 9)
    #expect(input.last?.miss == .missedPower)
  }

  @Test func aDropSaysNothingAndForgetClearsTheWords() throws {
    let dial = try dial()
    var input = TimedThrowInput()
    #expect(input.drop() == nil, "nothing runs: nothing to let go")
    input.start(at: 100, level: "standard", contact: 4)
    #expect(input.drop() == 4)
    #expect(!input.running && input.last == nil && input.mayStart(now: 100))
    #expect(input.tap(at: 101, dial: dial, now: 101) == nil, "a tap with no ring is THROW's, not this")
    _ = input.tap(at: 100.001, dial: dial, now: 100.001)
    input.start(at: 200, level: "standard", contact: 5)
    _ = input.tap(at: 200.001, dial: dial, now: 200.001)
    #expect(input.last != nil)
    input.forget()
    #expect(input.last == nil && input.mayStart(now: 200.002))
  }

  /// The meter while the ring runs is the ring's own, prompt and all; after it, the pitch's
  /// with no words of its own (the board words it).
  @Test func theDialIsTheRingsWhileItRuns() throws {
    let dial = try dial()
    var input = TimedThrowInput()
    #expect(input.dial(dial, now: 0).dial == dial && input.dial(dial, now: 0).prompt == nil)
    input.start(at: 100, level: "standard", contact: 1)
    let s = try #require(input.stroke)
    let running = input.dial(dial, now: 100.3)
    #expect(running.dial == dial.timed(s, arm: s.arm(at: 100.3)) && running.prompt == running.dial.prompt)
  }

  /// The whole button on a practice pitch: THROW takes the pitch's meter, POWER and
  /// RELEASE on the engine's marks, and the pitch takes the throw on that contact.
  @Test func aPracticeThrowLandsThroughThePitch() throws {
    let pitch = try PitchSession(appVersion: "test")
    try pitch.practice(scene: "day")
    #expect(pitch.canAim && pitch.acceptsInput)
    var input = TimedThrowInput()
    let contact = try #require(pitch.beginMeterInput())
    input.start(at: 100, level: "standard", contact: contact)
    let dial = pitch.dial
    let s = try #require(input.stroke)
    let power = 100 + TimedThrow.descentAt(back: max(dial.deadDeg, 90), descent: s.descent)
    #expect(input.tap(at: power, dial: dial, now: power) == .swing)
    let swung = try #require(input.stroke)
    let mid = ((dial.releaseLo ?? 52) + (dial.releaseHi ?? 66)) / 2
    let at = try #require(swung.swingAt) + (swung.back + mid) / swung.sweep
    guard case .thrown(let back, let stop, let c) = input.tap(at: at, dial: dial, now: at) else {
      Issue.record("the release throws")
      return
    }
    #expect(pitch.isMeterContact(c))
    #expect(try pitch.applyTimedThrow(back: back, stop: stop, contact: c))
    #expect(pitch.playing)
  }
}

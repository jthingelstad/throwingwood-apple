import CoreGraphics
import Testing

@testable import KubbRenderer

@Suite struct ThrowGhostTests {
  // stripes 80...120 (middle 100), solid mark 10...30 (middle 20)
  let d = DialState(
    phase: "idle", arm: 0, crank: 0, back: 0, deadDeg: 0, overDeg: 0, powerLo: 80, powerHi: 120, releaseLo: 10,
    releaseHi: 30, lastBack: nil, lastStop: nil, crossings: nil, prompt: nil)
  let t = ThrowHud.ghostTune
  // Standard: the ring drops at 90 degrees a second and swings at 400
  var T: ThrowHud.GhostTimes { ThrowHud.ghostTimes(d, sweep: 400, descent: 90) }

  @Test func theLoopIsTheWebsTimeline() {
    #expect([t.fadeIn, t.press, t.after, t.rest] == [0.45, 0.2, 1.0, 0.9])
    #expect(t.alpha == 0.6)
    #expect(abs(T.thrown - 0.65) < 1e-9)
    #expect(abs(T.power - (0.65 + 100.0 / 90)) < 1e-9)
    // the swing from -100 to 20 at 400 degrees a second is 0.3 s
    #expect(abs(T.release - (T.power + 0.3)) < 1e-9)
    #expect(abs(ThrowHud.ghostLength(d, sweep: 400, descent: 90) - (T.release + 1.9)) < 1e-9)
    // Easy drops and swings slower, so its loop is longer
    #expect(
      ThrowHud.ghostLength(d, sweep: TimedThrow.sweep(for: "easy"), descent: TimedThrow.descent(for: "easy"))
        > ThrowHud.ghostLength(d, sweep: 400, descent: 90))
  }

  @Test func itPressesThrowDropsTapsPowerAndReleases() {
    let at = { (time: Double) in ThrowHud.ghostAt(time, d, sweep: 400, descent: 90) }
    let a = at(0.2)
    #expect(a.step == .throw && !a.down && a.arm == 0 && abs(a.finger - 0.2 / 0.45) < 1e-9)
    let pressed = at(0.5)
    #expect(pressed.step == .throw && pressed.down && pressed.arm == 0)
    let dropping = at(T.thrown + 0.5)
    #expect(dropping.step == .power && abs(dropping.arm + 45) < 1e-9 && abs(dropping.back - 45) < 1e-9)
    let swinging = at(T.power + 0.1)
    #expect(swinging.step == .tap && abs(swinging.arm - (-100 + 40)) < 1e-6 && swinging.back == 100)
    let tapped = at(T.release + 0.05)
    #expect(tapped.step == .done && tapped.arm == 20 && tapped.down && tapped.tap > 0)
    let resting = at(T.release + 1.6)
    #expect(resting.finger == 0 && resting.alpha == 0)
    // and it loops
    let again = at(0.2 + T.length)
    #expect(again.step == a.step && abs(again.finger - a.finger) < 1e-9)
  }

  @Test func thePowerTapIsInTheStripesAndTheReleaseOnTheMark() {
    let at = { (time: Double) in ThrowHud.ghostAt(time, d, sweep: 400, descent: 90) }
    #expect(at(T.power - 1e-6).step == .power && abs(at(T.power - 1e-6).arm + 100) < 0.01)
    #expect(at(T.power + 1e-6).step == .tap)
    #expect(at(T.release - 1e-6).step == .tap && abs(at(T.release - 1e-6).arm - 20) < 0.01)
    #expect(at(T.release + 1e-6).step == .done)
  }

  @Test func reduceMotionIsOneStillPicture() {
    for time in [0.0, 1.7, 3.1] {
      let f = ThrowHud.ghostAt(time, d, reduced: true)
      #expect(f.step == .power && f.arm == -100 && f.back == 100 && f.down && f.finger == 1 && f.tap == 0)
      #expect(f.step.words == "POWER")
    }
  }

  @Test func theWordsAreTheGamesLabels() {
    #expect(ThrowHud.GhostStep.throw.words == "THROW")
    #expect(ThrowHud.GhostStep.power.words == "POWER")
    #expect(ThrowHud.GhostStep.tap.words == "RELEASE")
    #expect(ThrowHud.GhostStep.done.words == nil)
    #expect(ThrowHud.ghostDial(d, ThrowHud.ghostAt(T.power + 0.1, d)).phase == "swinging")
    #expect(ThrowHud.ghostDial(d, ThrowHud.ghostAt(1.0, d)).phase == "winding")
  }

  @Test func theFingertipFollowsTheRingDown() {
    let size = CGSize(width: 390, height: 844)
    let p = CGPoint(x: size.width * 0.72, y: size.height * 0.55)
    let g = ThrowHud.summon(at: p, size: size, safe: ScreenInsets(top: 47, bottom: 34))
    let f = ThrowHud.ghostAt(0.1, d)
    let tip = ThrowHud.ghostFinger(g, f)
    #expect(abs(tip.x - p.x) < 0.5 && abs(tip.y - p.y) < 0.5)
    let low = ThrowHud.ghostFinger(g, ThrowHud.ghostAt(T.power - 0.01, d))
    #expect(low.y > tip.y)
    let ctx = CGContext(
      data: nil, width: 390, height: 844, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for time in stride(from: 0.0, to: T.length, by: 0.25) {
      ThrowHud.drawGhost(ctx, g, d, ThrowHud.ghostAt(time, d), mono: time > 2, finger: time < 1.5)
    }
  }
}

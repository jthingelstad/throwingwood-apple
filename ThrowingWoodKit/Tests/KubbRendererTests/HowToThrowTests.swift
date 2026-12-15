import CoreGraphics
import Foundation
import Testing

@testable import KubbRenderer

/// HOW TO THROW (the web's src/ui/howto.js and tests/ui/howto.test.mjs): the four touch
/// steps word for word, each step's part of the ghost's timeline, and the bar fitted to
/// the 240 by 260 picture.
struct HowToThrowTests {
  private let box = CGSize(width: 240, height: 260)

  @Test func theWebsFourStepsAndButtons() {
    #expect(HowToThrow.steps.map(\.title) == ["Throw", "Power", "Release", "Aim if you like"])
    #expect(HowToThrow.steps.map(\.part) == [.throw, .power, .tap, .all])
    #expect(HowToThrow.steps[0].text == "Tap THROW. The ring drops on its own.")
    #expect(HowToThrow.steps[1].text == "Tap again in the stripes. Lower throws farther.")
    #expect(HowToThrow.steps[2].text == "Tap again on the solid mark.")
    // the bar's words over each step are its title
    #expect(HowToThrow.steps[1].title.uppercased() == ThrowHud.GhostStep.power.words)
    #expect(HowToThrow.steps[2].title.uppercased() == ThrowHud.GhostStep.tap.words)
    #expect(HowToThrow.count(0) == "1 OF 4")
    #expect(HowToThrow.count(3) == "4 OF 4")
    #expect(HowToThrow.title == "How to throw")
  }

  @Test func theStandardBandsWithoutAMatch() {
    let d = HowToThrow.dial()
    #expect([d.powerLo, d.powerHi, d.releaseLo, d.releaseHi] == [100, 116, 52, 66])
  }

  @Test func reducedMotionShowsTheCurrentGesture() {
    let dial = HowToThrow.dial()
    func frame(_ part: HowToThrow.Part) -> ThrowHud.GhostFrame {
      ThrowHud.ghostAt(HowToThrow.stillTime(part, dial), dial)
    }
    #expect(frame(.throw).step == .throw && frame(.throw).down)
    #expect(frame(.power).step == .power)
    #expect(abs(frame(.power).arm + ThrowHud.ghostBack(dial)) < 2)
    #expect(frame(.tap).step == .tap)
    #expect(abs(frame(.tap).arm - ThrowHud.ghostRelease(dial)) < 5)
  }

  @Test func eachStepPlaysItsWindow() {
    // the web's ghostWindow at the Standard bands, 400 degrees a second sweep, 90 descent:
    // thrown = 0.65, power = 0.65 + 108 / 90, release = power + (108 + 59) / 400
    let d = HowToThrow.dial()
    let power = 0.65 + 108.0 / 90
    let release = power + 167.0 / 400
    let w = { (p: HowToThrow.Part) in HowToThrow.window(p, d, sweep: 400, descent: 90) }
    #expect(abs(w(.throw).lowerBound) < 1e-9 && abs(w(.throw).upperBound - 1.0) < 1e-9)
    #expect(abs(w(.power).lowerBound - 0.35) < 1e-9 && abs(w(.power).upperBound - (power + 0.15)) < 1e-9)
    #expect(abs(w(.tap).lowerBound - (power - 0.2)) < 1e-9 && abs(w(.tap).upperBound - (release + 0.45)) < 1e-9)
    #expect(abs(w(.all).upperBound - (release + 1.3)) < 1e-9)
    #expect(w(.all).upperBound < ThrowHud.ghostLength(d, sweep: 400, descent: 90))
  }

  @Test func aStepHoldsItsLastFrameThenStartsAgain() {
    let d = HowToThrow.dial()
    let w = HowToThrow.window(.throw, d, sweep: 400, descent: 90)
    let span = w.upperBound - w.lowerBound
    #expect(HowToThrow.time(.throw, 0, d, sweep: 400, descent: 90) == w.lowerBound)
    #expect(HowToThrow.time(.throw, span + 0.3, d, sweep: 400, descent: 90) == w.upperBound)  // held
    #expect(abs(HowToThrow.time(.throw, span + HowToThrow.hold + 0.2, d, sweep: 400, descent: 90) - 0.2) < 1e-9)
    // the last step loops the whole gesture without a hold
    let all = HowToThrow.window(.all, d, sweep: 400, descent: 90)
    #expect(abs(HowToThrow.time(.all, all.upperBound + 0.5, d, sweep: 400, descent: 90) - 0.5) < 1e-9)
  }

  @Test func theBarFillsThePictureNearTheRightEdge() {
    for d in [HowToThrow.dial(), HowToThrow.dial(DialState(
      phase: "idle", arm: 0, crank: 0, back: 0, deadDeg: 0, overDeg: 0, powerLo: 90, powerHi: 130,
      releaseLo: 40, releaseHi: 80, lastBack: nil, lastStop: nil, crossings: nil, prompt: nil))]
    {
      let bar = HowToThrow.geometry(box, d)
      let ends = ThrowHud.railEnds(bar, d)
      #expect(abs(ends.top - 14) < 0.5)
      #expect(abs(ends.bottom - (box.height - 14)) < 0.5)
      #expect(abs(bar.knobX - (box.width - 62)) < 0.5)
      // the fingertip (radius 24) stays inside the picture
      let finger = bar.knobX + HowToThrow.fingerBeside
      #expect(finger + 24 <= box.width)
    }
  }

  @Test func theWordsGoTowardTheMiddle() {
    let d = HowToThrow.dial()
    let bar = HowToThrow.geometry(box, d)
    for words in ["THROW", "POWER", "RELEASE"] {
      let w = ThrowHud.wordsLayout(
        bar, d, lines: [words], width: box.width, measure: { text, size in CGFloat(text.count) * size * 0.5 })
      #expect(w?.right == true, "\(words) ends left of the bar")
      #expect((w?.points.first?.x ?? 0) < bar.knobX)
    }
  }
}

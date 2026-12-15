import CoreGraphics
import Testing

@testable import KubbRenderer

@Suite struct ThrowHudTests {
  let phone = CGSize(width: 390, height: 844)
  let safe = ScreenInsets(top: 47, bottom: 34)
  let wide = CGSize(width: 844, height: 390)
  let wideSafe = ScreenInsets(top: 0, left: 47, bottom: 21, right: 47)

  @Test func theBarIsSummonedBesideThePressTowardTheMiddle() {
    let o = ThrowHud.tune.offset
    #expect(o == 64)
    let p = CGPoint(x: 300, y: 500)
    let g = ThrowHud.summon(at: p, size: phone, safe: safe)
    // a press on the right half: the bar to the finger's left, its home level with it
    #expect(abs(g.knobX - (p.x - o)) < 0.5)
    #expect(abs(g.yHome - p.y) < 0.5)
    #expect(g.side == .right)
    // a press at the left half: the bar to its right
    let l = ThrowHud.summon(at: CGPoint(x: 80, y: 500), size: phone, safe: safe)
    #expect(l.side == .left)
    #expect(abs(l.knobX - (80 + o)) < 0.5)
  }

  @Test func theHudIsTheWebsSize() {
    let t = ThrowHud.tune
    #expect([t.rail, t.band, t.knob, t.text, t.textMin] == [6, 28, 14, 19, 13])
  }

  /// Ten points a character: easy sums.
  let measure: (String, CGFloat) -> CGFloat = { s, size in CGFloat(s.count) * size / 2 }

  @Test func theWordsGoAwayFromTheFinger() {
    let g = ThrowHud.summon(at: CGPoint(x: 300, y: 500), size: phone, safe: safe)
    let w = ThrowHud.wordsLayout(g, dial(), lines: ["LET GO", "6 m"], width: phone.width, measure: measure)!
    #expect(w.rows == ["LET GO · 6 m"])
    #expect(w.right)  // they end left of the bar
    #expect(abs(w.points[0].x - (g.knobX - 38)) < 0.5)
    #expect(w.size == 19)
    let l = ThrowHud.summon(at: CGPoint(x: 80, y: 500), size: phone, safe: safe)
    let lw = ThrowHud.wordsLayout(l, dial(), lines: ["LET GO", "6 m"], width: phone.width, measure: measure)!
    #expect(!lw.right)
    #expect(abs(lw.points[0].x - (l.knobX + 38)) < 0.5)
    #expect(ThrowHud.wordsLayout(g, dial(), lines: ["", ""], width: phone.width, measure: measure) == nil)
  }

  @Test func theWordsMoveOverOrBreakWhenThereIsNoRoom() {
    // the bar near the left edge, though the press was on the right: the words move right
    let g = LinearMeter(box: CGRect(x: 10, y: 200, width: 60, height: 400), side: .right)
    let w = ThrowHud.wordsLayout(g, dial(), lines: ["LET GO", "6 m"], width: phone.width, measure: measure)!
    #expect(!w.right)
    #expect(w.rows.count == 1)
    // neither side fits one line: two lines on the roomier side, smaller but never under 13
    let long = ["TAP ON THE SOLID MARK!", "12 m"]
    let mid = LinearMeter(box: CGRect(x: 165, y: 200, width: 60, height: 400), side: .right)
    let two = ThrowHud.wordsLayout(mid, dial(), lines: long, width: phone.width, measure: measure)!
    #expect(two.rows == long)
    #expect(two.size >= 13 && two.size < 19)
    #expect(abs((two.points[1].y - two.points[0].y) - two.size * 1.15) < 0.01)
    // a tight screen: no smaller than 13, even when they still run long
    let tight = LinearMeter(box: CGRect(x: 60, y: 200, width: 60, height: 400), side: .right)
    let narrow = ThrowHud.wordsLayout(tight, dial(), lines: long, width: 200, measure: measure)!
    #expect(narrow.rows == long)
    #expect(narrow.size == 13)
  }

  @Test func theBarStaysOnTheScreen() {
    for (size, s) in [(phone, safe), (wide, wideSafe)] {
      for p in [CGPoint(x: 2, y: 2), CGPoint(x: size.width - 2, y: size.height - 2), CGPoint(x: size.width / 2, y: 10)] {
        let g = ThrowHud.summon(at: p, size: size, safe: s)
        #expect(g.box.minX >= s.left + ThrowHud.tune.pad - 0.5)
        #expect(g.box.maxX <= size.width - s.right - ThrowHud.tune.pad + 0.5)
        #expect(g.box.minY >= s.top + ThrowHud.tune.pad - 0.5)
        #expect(g.box.maxY <= size.height - s.bottom - ThrowHud.tune.pad + 0.5)
        #expect(g.travel > 100)
      }
    }
  }

  @Test func thePullDrawsTheKnobDownUnderTheFinger() {
    // the pull's distance and the bar's scale are separate: what matters is that a pull
    // down moves the knob down and the release band is above home
    let g = ThrowHud.summon(at: CGPoint(x: 300, y: 500), size: phone, safe: safe)
    #expect(g.y(arm: -60) > g.yHome)
    #expect(g.y(arm: 30) < g.yHome)
    let ends = ThrowHud.railEnds(g, dial())
    #expect(ends.top < g.y(arm: 40))
    #expect(ends.bottom > g.y(arm: -120))
  }

  @Test func itHoldsTheTapThenFades() {
    #expect(ThrowHud.fade(since: 0) == 1)
    #expect(ThrowHud.fade(since: 1.19) == 1)
    #expect(abs(ThrowHud.fade(since: 1.4) - 0.5) < 0.01)
    #expect(ThrowHud.fade(since: 1.6) == 0)
    #expect(ThrowHud.fade(since: 9) == 0)
  }

  @Test func itDrawsInEveryScene() {
    let ctx = CGContext(
      data: nil, width: 390, height: 844, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let g = ThrowHud.summon(at: CGPoint(x: 300, y: 500), size: phone, safe: safe)
    ThrowHud.draw(ctx, g, dial(), alpha: 1, mono: false)
    ThrowHud.draw(ctx, g, dial(phase: "swinging", arm: 20, back: 100), alpha: 0.5, mono: true)
  }

  /// A narrow band (4 degrees at 8 m) shows round the knob pulled into it (web PR 242):
  /// its end marks reach `wing` past the knob, and the knob is a ring while pulling,
  /// solid while swinging.
  @Test func theNarrowBandShowsRoundTheKnob() {
    #expect(ThrowHud.tune.wing == 7)
    let g = ThrowHud.summon(at: CGPoint(x: 300, y: 400), size: phone, safe: safe)
    let narrow = { (phase: String) in
      DialState(
        phase: phase, arm: -129, crank: -129, back: 129, deadDeg: 0, overDeg: 0, powerLo: 127, powerHi: 131,
        releaseLo: 55, releaseHi: 65, lastBack: nil, lastStop: nil, crossings: nil, prompt: nil)
    }
    func alphaAt(_ d: DialState, _ p: CGPoint) -> UInt8 {
      let ctx = CGContext(
        data: nil, width: 390, height: 844, bitsPerComponent: 8, bytesPerRow: 390 * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      // UIKit's top-left origin, as the app draws
      ctx.translateBy(x: 0, y: 844)
      ctx.scaleBy(x: 1, y: -1)
      ThrowHud.draw(ctx, g, d, alpha: 1, mono: false)
      let px = ctx.data!.assumingMemoryBound(to: UInt8.self)
      return px[(Int(p.y) * 390 + Int(p.x)) * 4 + 3]
    }
    let x = g.knobX, ky = g.y(arm: -129)
    let end = g.y(arm: -127)
    // an end mark beside the knob, past its edge (14 + 3 pt out)
    #expect(alphaAt(narrow("winding"), CGPoint(x: x + 17, y: end)) > 100)
    // the knob's middle: open while pulling, solid while swinging
    #expect(alphaAt(narrow("swinging"), CGPoint(x: x + 6, y: ky + 6)) > 200)
    #expect(alphaAt(narrow("winding"), CGPoint(x: x + 6, y: ky + 6)) < alphaAt(narrow("swinging"), CGPoint(x: x + 6, y: ky + 6)))
  }

  @Test func standHasNoPlate() {
    #expect(TrayPlate.column == [.arc, .tilt])
    let frames = TrayFrames(
      column: CGRect(origin: CGPoint(x: 10, y: 600), size: Tray.column(wide: false)), edge: .left, ceiling: 200,
      wide: false, sideWidth: 200)
    #expect(frames.stack().keys.sorted { $0.rawValue < $1.rawValue } == [.arc, .tilt])
    #expect(Tray.column(wide: false).height == Tray.phonePlate.height * 2 + Tray.gap)
  }

  func dial(phase: String = "winding", arm: Double = -40, back: Double = 40) -> DialState {
    DialState(
      phase: phase, arm: arm, crank: arm, back: back, deadDeg: 0, overDeg: 0, powerLo: 80, powerHi: 120,
      releaseLo: 10, releaseHi: 25, lastBack: nil, lastStop: nil, crossings: nil, prompt: "PULL DOWN ↓")
  }

  /// The THROW button at the meter side's bottom corner, the bar's home above it, on
  /// screen, upright and on its side, both sides: the finger on the button never covers
  /// the bar.
  @Test func theBarStandsAboveTheThrowButton() {
    let screens: [(CGSize, ScreenInsets)] = [
      (CGSize(width: 390, height: 844), ScreenInsets(top: 47, bottom: 34)),
      (CGSize(width: 440, height: 956), ScreenInsets(top: 62, bottom: 34)),
      (CGSize(width: 844, height: 390), ScreenInsets(left: 47, bottom: 21, right: 47)),
      (CGSize(width: 834, height: 1194), ScreenInsets(top: 24, bottom: 20)),
    ]
    for (size, safe) in screens {
      for side in [MeterSide.left, .right] {
        let b = ThrowHud.throwButton(size: size, safe: safe, side: side)
        #expect(b.width == 140 && b.height == 48)
        #expect(b.minX >= safe.left && b.maxX <= size.width - safe.right)
        #expect(abs(b.maxY - (size.height - safe.bottom - 8)) < 0.5)
        #expect(side == .right ? b.midX > size.width / 2 : b.midX < size.width / 2)
        let g = ThrowHud.home(size: size, safe: safe, side: side)
        #expect(g.box.maxY <= b.minY - ThrowHud.button.gap + 0.5, "\(size) \(side)")
        #expect(g.box.minY >= safe.top, "\(size) \(side)")
        #expect(g.box.height > 100, "\(size) \(side)")
      }
    }
  }
}

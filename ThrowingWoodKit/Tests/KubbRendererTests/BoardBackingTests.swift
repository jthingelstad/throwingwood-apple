import CoreGraphics
import Testing

@testable import KubbRenderer

/// The board's backing scale (BoardBacking.swift).
struct BoardBackingTests {
  @Test func aPhoneKeepsTwoTimesItsScreenWhateverTheRate() {
    // an iPhone at 3x and 120 Hz is not budgeted: 2x, as before
    #expect(BoardBacking.scale(screen: 3, size: CGSize(width: 440, height: 956), fps: 120, budgeted: false) == 2)
    #expect(BoardBacking.scale(screen: 1, size: CGSize(width: 440, height: 956), fps: 60, budgeted: false) == 1)
  }

  @Test func aLargeWindowAt120HzStaysUnderTheBudgetInEighths() {
    // the Mac's default window (1330 by 998 points): 1.875x, 4.67 MP
    let s = BoardBacking.scale(screen: 2, size: CGSize(width: 1330, height: 998), fps: 120, budgeted: true)
    #expect(s == 1.875)
    #expect(1330 * 998 * s * s <= BoardBacking.pixelsPerSecond / 120)
    // a full-screen MacBook Pro window: 1.75x
    #expect(BoardBacking.scale(screen: 2, size: CGSize(width: 1512, height: 945), fps: 120, budgeted: true) == 1.75)
    // the same window at 60 Hz has twice the time a frame: 2x
    #expect(BoardBacking.scale(screen: 2, size: CGSize(width: 1512, height: 945), fps: 60, budgeted: true) == 2)
    // a small window keeps 2x
    #expect(BoardBacking.scale(screen: 2, size: CGSize(width: 800, height: 600), fps: 120, budgeted: true) == 2)
  }

  @Test func neverUnderOneAndWholePixelsForOneBit() {
    #expect(BoardBacking.scale(screen: 2, size: CGSize(width: 6000, height: 4000), fps: 120, budgeted: true) == 1)
    #expect(BoardBacking.scale(screen: 2, size: CGSize(width: 1512, height: 945), fps: 120, budgeted: true, integral: true) == 1)
    #expect(BoardBacking.scale(screen: 2, size: CGSize(width: 800, height: 600), fps: 120, budgeted: true, integral: true) == 2)
    // nothing laid out yet: the screen's scale, at most 2
    #expect(BoardBacking.scale(screen: 2, size: .zero, fps: 120, budgeted: true) == 2)
  }
}

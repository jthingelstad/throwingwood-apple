import CoreGraphics
import Testing

@testable import KubbPitch

/// The moments (web 3.1.25, src/ui/motion.js): a count's length is the web's `countMs`,
/// and the words are the web's.
@Suite struct MomentsTests {
  @Test func aCountIsTheWebsLength() {
    #expect(Moments.countSeconds(from: 5, to: 5) == 0)
    // the web's countMs(1200, 1240): round(min(1400, 450 + 180 * log10(41))) = 740
    #expect(Moments.countSeconds(from: 1200, to: 1240) == 0.74)
    #expect(Moments.countSeconds(from: 1240, to: 1200) == 0.74, "down counts as long")
    #expect(Moments.countSeconds(from: 0, to: 40) < Moments.countSeconds(from: 0, to: 4000))
    #expect(Moments.countSeconds(from: 0, to: 1_000_000_000) == 1.4)
  }

  @Test func theWordsAreTheWebs() {
    #expect(EmoteWords.got == "Yours!")
    #expect(EmoteWords.fresh == "NEW")
    #expect(Moments.boughtSeconds == 1.1)
  }

  /// The web's three keyframes: where it stood, up and half shrunk at 0.4, small in its place.
  @Test func aBoughtEmoteFliesToTheBackButton() {
    let from = CGRect(x: 100, y: 300, width: 200, height: 160), to = CGRect(x: 20, y: 60, width: 40, height: 40)
    let start = Moments.flight(0, from: from, to: to)
    #expect(start.x == 0 && start.y == 0 && start.scale == 1 && start.opacity == 1)
    let mid = Moments.flight(0.4, from: from, to: to)
    #expect(abs(mid.scale - 0.6) < 1e-9 && mid.opacity == 1)
    // the web scales about the corner: translate(-56, -145), then half of what it shrank by
    #expect(abs(mid.x - (-56 - 40)) < 1e-9 && abs(mid.y - (-105 - 40 - 32)) < 1e-9)
    let end = Moments.flight(1, from: from, to: to)
    #expect(abs(end.x + 160) < 1e-9 && abs(end.y + 300) < 1e-9 && abs(end.scale - 0.2) < 1e-9 && abs(end.opacity - 0.6) < 1e-9)
  }
}

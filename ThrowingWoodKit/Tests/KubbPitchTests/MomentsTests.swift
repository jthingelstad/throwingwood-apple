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
}

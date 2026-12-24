import Foundation
import KubbPitch
import Testing
@testable import KubbRenderer

@Suite(.tags(.everyChange)) @MainActor struct HandSpeechTests {
  private func result(_ flag: String) throws -> ThrowResult {
    try JSONDecoder().decode(ThrowResult.self, from: Data(#"{"flag":"\#(flag)"}"#.utf8))
  }

  @Test func aCountIsSaidOnceASecondThenGo() {
    var speech = HandSpeech()
    func at(_ count: Int?) -> String? {
      speech.hear(.init(title: "King Race · 0:00", detail: "Mighty Maple 0/5 · Beginner Bot 0/5", count: count, racing: true))?.text
    }
    #expect([4, 3, 3, 2, 1, 1, nil, nil].map(at) == [nil, "3", nil, "2", "1", nil, "GO.", nil])
  }

  @Test func aTurnIsSaidAfterTheThrowThatEndedIt() throws {
    var speech = HandSpeech()
    #expect(speech.hear(.init(title: "Top 1/6 · You 0 – 0 Bot", detail: "Your throw · 6 batons")) == nil)
    #expect(speech.hear(.init(title: "Top 1/6 · You 0 – 0 Bot", detail: "Your throw · 5 batons")) == nil)
    let hit = try result("TOK!")
    let line = speech.hear(.init(title: "Top 1/6 · You 1 – 0 Bot", detail: "Your throw · 5 batons", result: hit))
    #expect(line?.text == "Tok. Top 1/6, You 1, 0 Bot. Your throw, 5 batons.")
    #expect(speech.hear(.init(title: "Top 1/6 · You 1 – 0 Bot", detail: "Your throw · 5 batons", result: hit)) == nil)
  }

  @Test func aSwingIsNotTalkedOver() {
    var speech = HandSpeech()
    _ = speech.hear(.init(title: "Your throw"))
    #expect(speech.hear(.init(title: "Bot throws", swinging: true)) == nil)
    #expect(speech.hear(.init(title: "Bot throws"))?.text == "Bot throws.")
  }

  @Test func aRaceSaysYourThrowsAndYourCracksButNotTheClock() throws {
    var speech = HandSpeech()
    _ = speech.hear(.init(title: "Kubb 99 · 0:01", detail: "Cracks 0/3 · 8/8", racing: true, cracks: 0))
    #expect(speech.hear(.init(title: "Kubb 99 · 0:02", detail: "Cracks 0/3 · 7/8", racing: true, cracks: 0)) == nil)
    #expect(speech.hear(.init(title: "Kubb 99 · 0:03", detail: "Cracks 1/3 · 7/8", racing: true, cracks: 1))?.text
      == "Cracks 1/3, 7/8.")
    #expect(speech.hear(.init(title: "Kubb 99 · 0:04", detail: "Cracks 1/3 · 6/8", result: try result("MISS"), racing: true, cracks: 1))?.text
      == "Miss. Cracks 1/3, 6/8.")
  }

  @Test func theResultIsSaidOverAnythingElseAndAgainWhenItChanges() {
    var speech = HandSpeech()
    _ = speech.hear(.init(title: "King Race · 0:40", racing: true))
    #expect(speech.hear(.init(title: "Checking the finish", detail: "It was close.", racing: true, over: true))
      == .init(text: "Checking the finish. It was close.", now: true))
    #expect(speech.hear(.init(title: "You won", racing: true, over: true))?.text == "You won.")
    #expect(speech.hear(.init(title: "You won", racing: true, over: true)) == nil)
  }

  @Test func signsAreWords() {
    #expect(HandSpeech.plain("⚡ 3 – 2 · Your throw") == "Power 3, 2, Your throw.")
    #expect(HandSpeech.plain("Mighty Maple ♔ · Bot 3/5") == "Mighty Maple King, Bot 3/5.")
    #expect(HandSpeech.aim(metres: 8.1, x: -1.2) == "8 metres on the left.")
    #expect(HandSpeech.aim(metres: 8.1, x: 0) == "8 metres.")
    #expect(HandSpeech.aim(metres: nil, x: 0) == nil)
  }

  @Test func aNameKeepsItsCapitals() {
    #expect(VerdictWords.spoken(flag: "Mighty Maple wins the lag", words: [], rest: "Mighty Maple 1.06 m · Beginner Bot 1.33 m")
      == "Mighty Maple wins the lag. Mighty Maple 1.06 m · Beginner Bot 1.33 m.")
    #expect(VerdictWords.spoken(flag: "SHORT!", words: [], rest: "50 CM AWAY") == "Short. 50 cm away.")
  }
}

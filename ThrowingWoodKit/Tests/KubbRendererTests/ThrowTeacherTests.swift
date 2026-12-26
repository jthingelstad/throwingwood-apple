import CoreGraphics
import Foundation
import Testing

@testable import KubbRenderer

/// What a throw teaches the next, by the web's rules (src/game/hand.js, game.js).
@Suite(.tags(.everyChange)) @MainActor struct ThrowTeacherTests {
  private func mark(_ x: Double = 1, on: String? = "bB3", blocker: String? = nil) throws -> GroundMark {
    let held = on.map { #","on":"\#($0)""# } ?? ""
    let way = blocker.map { #","blocker":{"id":"\#($0)","x":0,"y":6,"z":0}"# } ?? ""
    return try JSONDecoder().decode(GroundMark.self, from: Data(#"{"x":\#(x),"y":8\#(held)\#(way)}"#.utf8))
  }
  private func result(_ fields: String) throws -> ThrowResult {
    try JSONDecoder().decode(ThrowResult.self, from: Data("{\(fields)}".utf8))
  }
  private let short = #""down":0,"verdicts":{"power":"x","powerV":-1,"releaseV":0,"sideV":0}"#

  @Test func aMissSaysWhatToChange() throws {
    let line = try #require(ThrowTeacher.Line("baton", mark(), from: mark(0, on: nil)))
    func says(_ line: ThrowTeacher.Line, _ fields: String) throws -> ThrowTeacher.Cue? {
      ThrowTeacher.correction(line, try result(fields))
    }
    #expect(try says(line, short) == .short)
    // a hit, an illegal throw and a baton to go teach nothing
    #expect(try says(line, short + #","hit":"bB3""#) == nil)
    #expect(try says(line, short + #","legal":false"#) == nil)
    #expect(try says(line, short + #","togo":true"#) == nil)
    #expect(try says(line, #""down":1"#) == nil)
    // a throw at open ground has no piece to be short of
    let open = try #require(ThrowTeacher.Line("baton", mark(on: nil), from: mark(0, on: nil)))
    #expect(try says(open, short) == nil)
    // the piece in the way
    let behind = try #require(ThrowTeacher.Line("baton", mark(blocker: "king"), from: mark(0, on: nil)))
    #expect(try says(behind, short + #","hit":"king""#) == .blocked)
    #expect(try says(behind, short + #","hit":"bB1""#) == nil)
    #expect(try says(behind, short) == .short)
  }

  @Test func aLineIsThePieceTheTargetAndThePlace() throws {
    let here = try mark(0, on: nil)
    let line = try #require(ThrowTeacher.Line("baton", mark(), from: here))
    #expect(try ThrowTeacher.Line("baton", mark(blocker: "king"), from: here)?.shot == line.shot)
    #expect(try ThrowTeacher.Line("kubb", mark(), from: here)?.shot != line.shot)
    #expect(try ThrowTeacher.Line("baton", mark(1.1), from: here)?.shot != line.shot)
    #expect(try ThrowTeacher.Line("baton", mark(), from: mark(0.2, on: nil))?.shot != line.shot)
    #expect(try ThrowTeacher.Line("baton", mark(), from: nil) == nil)
  }

  /// THROW too early on a real pitch: the reason shows for the words' time, at every
  /// level, and the button keeps saying THROW.
  @Test func aLetDownSaysWhyAtEveryLevel() throws {
    var dial = try PracticePitch(appVersion: "test").dial
    dial.timing = HandTiming(back: 105, stop: 40, descent: 80, sweep: 300,
      powerLo: 98, powerHi: 112, releaseLo: 26, releaseHi: 54)
    var input = TimedThrowInput()
    let teacher = ThrowTeacher()
    #expect(teacher.cue(input, at: 0, level: "easy", practice: true) == .aim)
    #expect(teacher.cue(input, at: 0, level: "easy", practice: false) == nil)
    #expect(teacher.cue(input, at: 0, level: "hard", practice: true) == nil)
    input.start(at: 1, level: "easy", contact: 1, dial: dial)
    #expect(teacher.cue(input, at: 1.1, level: "easy", practice: false) == .white)
    #expect(teacher.cue(input, at: 1.1, level: "hard", practice: false) == nil)
    _ = input.tap(at: 1.01, dial: dial, now: 1.01)
    #expect(input.last?.miss == .start)
    #expect(input.buttonWords(now: 1.2) == nil)
    #expect(teacher.cue(input, at: 1.2, level: "hard", practice: false) == .start)
    #expect(teacher.cue(input, at: 1.01 + ThrowHud.tune.words, level: "easy", practice: true) == nil)
    input.start(at: 10, level: "easy", contact: 2, dial: dial)
    _ = input.tap(at: 10 + (dial.timing?.back ?? 0) / (dial.timing?.descent ?? 1), dial: dial, now: 11)
    #expect(teacher.cue(input, at: 11, level: "easy", practice: false) == .gold)
  }

  @Test func everyCueHasItsWordsInEveryLanguage() {
    for code in ["en", "sv", "de", "es", "da", "fr", "nl"] {
      let words = HandWords(languages: [code])
      for cue in ThrowTeacher.Cue.allCases { #expect(!words.teach(cue).hasPrefix("timedHand."), "\(code) \(cue)") }
    }
  }

  @Test func theDotsColoursAreTheWebs() throws {
    let paint = try #require(HandPaint.read, "Places.json is in the bundle")
    #expect(paint.contact.fill.rgb != paint.contact.edge.rgb)
  }

  /// The web's places (`.hand-cue`): 58% wide at 43% across upright, and six under
  /// whatever already stands there.
  @Test func thePlateStandsUnderWhatIsThere() {
    let plate = CGSize(width: 200, height: 40), safe = ScreenInsets(top: 44, bottom: 34)
    let up = CGSize(width: 390, height: 844), wide = CGSize(width: 1366, height: 1024), low = CGSize(width: 844, height: 390)
    #expect(CuePlace.most(up) == 390 * 0.58 && CuePlace.most(wide) == 390 && CuePlace.most(low) == 844 * 0.48)
    #expect(CuePlace.font(up) == 16 && CuePlace.font(low) == 14)
    let at = CuePlace.frame(plate, size: up, safe: safe, under: [])
    #expect(at.minY == 174 && abs(at.midX - 390 * 0.43) < 0.01)
    #expect(CuePlace.frame(plate, size: wide, safe: safe, under: []).minY == 160)
    #expect(CuePlace.frame(plate, size: low, safe: safe, under: []).minY == 126)
    // two plates, one under the other, whichever is named first; one beside it is no matter
    let under = [CGRect(x: 60, y: 200, width: 200, height: 50), CGRect(x: 0, y: 100, width: 390, height: 90),
      CGRect(x: 330, y: 256, width: 50, height: 50)]
    #expect(CuePlace.frame(plate, size: up, safe: safe, under: under).minY == 256)
    // Practice upright, before the hand moves: over THROW
    #expect(CuePlace.foot(up, practice: true, swinging: false) && !CuePlace.foot(up, practice: true, swinging: true))
    #expect(!CuePlace.foot(up, practice: false, swinging: false) && !CuePlace.foot(wide, practice: true, swinging: false))
    let foot = CuePlace.frame(plate, size: up, safe: safe, under: under, foot: true)
    #expect(foot.maxY == 844 - 34 - 92 && foot.midX == 195 && CuePlace.most(up, foot: true) == 390 - 32)
  }
}

import Foundation
import Testing

@testable import KubbRenderer

@Suite(.tags(.everyChange)) @MainActor struct HandThrowTests {
  @Test func keyboardFocusAndControllerEventsBelongToTheCurrentRun() async {
    let cycle = HandInputCycle()
    var focus: [Bool] = []
    func run(_ active: Bool) { cycle.setRunning(active) { focus.append($0) } }
    func drain() async {
      await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    }
    run(true)
    let firstPad = cycle.generation
    #expect(cycle.accepts(firstPad))
    #expect(focus.isEmpty)
    await drain()
    #expect(focus == [true])

    run(false)
    #expect(!cycle.accepts(firstPad))
    run(true)
    #expect(!cycle.accepts(firstPad))
    #expect(cycle.accepts(cycle.generation))
    await drain()
    #expect(focus == [true, true]) // the stale stop cannot resign the resumed board

    run(false)
    run(true)
    run(false)
    await drain()
    #expect(focus == [true, true, false]) // no queued start can reclaim focus
    #expect(!cycle.accepts(cycle.generation))
  }

  private struct Fixture: Decodable {
    struct Stroke: Decodable {
      let id, event: String
      let guided: Bool
      let timing: HandTiming
      let deadDeg, lagMs: Double
      let pressesMs: [Double]
      let cues: [String]
      let hand: HandThrow.Hand?
    }
    let engine: String
    let strokes: [Stroke]
  }

  private func strokes() throws -> [Fixture.Stroke] {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/baseball-hand", withExtension: "json"))
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    #expect(fixture.engine == "4.0.18")
    #expect(fixture.strokes.map(\.id) == ["guided", "early", "repeat", "opening"])
    return fixture.strokes
  }

  /// The 3.x Practice dial does not opt in. Only supply timing from the
  /// shared 4.x fixture, keeping all the old dial's unrelated bands.
  private func make(_ row: Fixture.Stroke) throws -> HandThrow {
    var dial = try PracticePitch(appVersion: "test").dial
    #expect(HandThrow(dial: dial) == nil)
    #expect(dial.deadDeg == row.deadDeg)
    dial.timing = row.timing
    return try #require(HandThrow(dial: dial, guided: row.guided, lag: row.lagMs / 1000))
  }

  private func replay(
    _ row: Fixture.Stroke, hand: HandThrow, button: HandThrow.Button, hz: Double
  ) throws -> HandThrow.Event {
    var input = hand
    var frame = row.pressesMs[0] / 1000
    var event: HandThrow.Event?
    let words = HandWords(languages: ["en"])
    for (index, ms) in row.pressesMs.enumerated() {
      let t = ms / 1000
      while frame < t {
        _ = input.frame(at: frame)
        let expired = input.expire(through: frame)
        #expect(expired == nil)
        frame += 1 / hz
      }
      if index > 0 {
        let shown = try #require(input.frame(at: t))
        #expect(words.cue(shown) == words.message(row.cues[index - 1]))
      }
      // Even a predicted display frame beyond the press cannot move it.
      _ = input.frame(at: frame + 0.3)
      let key = index == 0 && button == .remoteDirection ? HandThrow.Button.remoteSelect : button
      event = input.press(key, at: t, onThrowButton: index == 0)
      if index == 0 { #expect(event == .started && input.aimLocked) }
      if index == 1 { #expect(event == .swinging) }
      #expect(input.press(key, at: t + 0.002) == nil)
      input.lift(key)
      #expect(input.press(key, at: t + 0.004, repeating: true) == nil)
    }
    #expect(!input.aimLocked && input.frame(at: frame) == nil)
    return try #require(event)
  }

  @Test func allButtonsMatchWebAtLowAndHighRefreshRates() throws {
    for row in try strokes() {
      let input = try make(row)
      for button in HandThrow.Button.allCases {
        let slow = try replay(row, hand: input, button: button, hz: 12)
        let fast = try replay(row, hand: input, button: button, hz: 120)
        #expect(slow == fast)
        switch slow {
        case .release(let measured):
          let expected = try #require(row.hand)
          #expect(row.event == "release")
          #expect(abs(measured.back - expected.back) < 1e-9)
          #expect(abs(measured.stop - expected.stop) < 1e-9)
        case .letDown(let reason):
          #expect(row.event == "letdown" && row.hand == nil)
          #expect("timedHand.\(reason.rawValue)" == row.cues.last)
        default: Issue.record("Incomplete swing in \(row.id)")
        }
      }
    }
  }

  @Test func guideWaitsForArrivalAndConfirmationAtBothMarks() throws {
    var input = try make(strokes()[0])
    #expect(input.press(.touch, at: 0) == nil)
    input.lift(.touch)
    #expect(input.press(.remoteDirection, at: 1) == nil)
    input.lift(.remoteDirection)
    #expect(input.press(.remoteSelect, at: 2) == .started)
    input.lift(.remoteSelect)
    for (time, mark) in [(2.1, -input.timing.back), (12.2, input.timing.stop)] {
      #expect(input.press(.remoteDirection, at: time) == nil)
      input.lift(.remoteDirection)
      #expect(input.expire(through: time + 10) == nil)
      #expect(input.frame(at: time + 10)?.arm == mark)
      #expect(input.press(.remoteDirection, at: time + 10) != nil)
      input.lift(.remoteDirection)
    }
    #expect(input.press(.remoteSelect, at: 30) == nil)
  }

  @Test func letDownNeverSubmitsAndRearmsOnlyAfterHalfASecond() throws {
    var input = try make(strokes()[2])
    #expect(input.press(.space, at: 1) == .started)
    input.lift(.space)
    #expect(input.press(.space, at: 1.125) == .letDown(.start))
    input.lift(.space)
    #expect(input.press(.space, at: 1.624) == nil)
    input.lift(.space)
    #expect(input.press(.space, at: 1.625) == .started)
    input.lift(.space)
    #expect(input.expire(through: 5) == .letDown(.missedPower))
    #expect(input.press(.controllerA, at: 6) == .started)
    input.lift(.controllerA)
    #expect(input.press(.rightTrigger, at: 7) == .swinging)
    input.lift(.rightTrigger)
    #expect(input.press(.controllerA, at: 9) == .letDown(.missedRelease))
  }

  @Test func livePressOutsideThePaintedBandsUsesTheDialSpeedsAndStaysRaw() throws {
    let timing = HandTiming(back: 105, stop: 40, descent: 80, sweep: 300,
      powerLo: 98, powerHi: 112, releaseLo: 26, releaseHi: 54)
    var input = try #require(HandThrow(timing: timing, deadDeg: 30))
    #expect(input.press(.primaryClick, at: 1) == .started)
    input.lift(.primaryClick)
    #expect(input.press(.primaryClick, at: 1.5) == .swinging)
    input.lift(.primaryClick)
    guard case .release(let hand) = input.press(.primaryClick, at: 1.9) else {
      Issue.record("A legal off-mark release must throw")
      return
    }
    #expect(hand.back == 40 && abs(hand.stop - 80) < 1e-9)
    input.lift(.primaryClick)
    #expect(input.press(.primaryClick, at: 2.0) == nil)
  }

  @Test func interruptionAndDuplicateSourcesCannotThrow() throws {
    var input = try make(strokes()[2])
    #expect(input.press(.enter, at: 10) == .started)
    #expect(input.press(.primaryClick, at: 10.01) == nil)
    input.lift(.primaryClick)
    input.lift(.enter)
    #expect(input.press(.controllerA, at: 11) == .swinging)
    input.interrupt()
    #expect(input.frame(at: 11.3) == nil && !input.aimLocked)
    input.lift(.controllerA)
    #expect(input.press(.controllerA, at: 11.4) == nil)
    #expect(input.expire(through: 25) == nil)
  }

  @Test func regionalFallbackLongLabelAndNativePlurals() {
    #expect(HandWords.current.button(.throw) != "timedHand.throw")
    let words = HandWords(languages: ["de-AT"])
    #expect(words.button(.release) == "LOSLASSEN")
    #expect(words.finalScore(a: 9, b: 4) == "Endstand, 9 zu 4")
    #expect(HandWords(languages: ["sv-SE"]).button(.release) == "SLÄPP")
    #expect(words.message("timedHand.set") == "Drücke KRAFT, um nach vorn zu schwingen.")
    #expect(words.message("active.failed") == "Das hat nicht geklappt. Versuche es gleich noch einmal.")
    #expect(words.runs(5) == "5 Runs")
    #expect(HandWords(languages: ["sv-SE"]).message("timedHand.ready") == "Tryck på KASTA. Följ spetsen.")
    #expect(HandWords(languages: ["sv"]).finalScore(a: 0, b: 5) == "Slutresultat, 0 mot 5")
    let spanish = HandWords(languages: ["es-MX"])
    #expect(spanish.button(.throw) == "LANZAR")
    #expect(spanish.button(.release) == "SOLTAR")
    #expect(spanish.message("timedHand.ready") == "Pulsa LANZAR. Fíjate en la punta.")
    #expect(spanish.runs(0) == "0 carreras")
    #expect(spanish.runs(1) == "1 carrera")
    #expect(spanish.runs(2) == "2 carreras")
    let english = HandWords(languages: ["fi-FI"])
    #expect(english.button(.release) == "RELEASE")
    #expect(english.button(.throw) == "THROW")
    #expect(english.runs(0) == "0 runs")
    #expect(english.runs(1) == "1 run")
    #expect(english.runs(2) == "2 runs")
    #expect(english.message("active.failed") == "That did not work. Try again in a moment.")
  }

  @Test func missingTranslationFallsBackPerEntry() throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
    defer { try? FileManager.default.removeItem(at: path) }
    for (code, strings) in ["en": ["timedHand.throw": "THROW", "timedHand.release": "RELEASE"],
      "sv": ["timedHand.throw": "KASTA"]]
    {
      let directory = path.appendingPathComponent(code + ".lproj")
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      let data = try PropertyListSerialization.data(fromPropertyList: strings, format: .xml, options: 0)
      try data.write(to: directory.appendingPathComponent("Game.strings"))
    }
    let words = HandWords(languages: ["sv-SE"], resources: try #require(Bundle(url: path)))
    #expect(words.button(.throw) == "KASTA")
    #expect(words.button(.release) == "RELEASE")
  }

  /// The web's handBox: in the middle upright, over the controls and under the far pitch;
  /// over the button at the meter's side on a wide screen.
  @Test func theHandLeavesTheButtonAndTheFarPitchClear() {
    for size in [CGSize(width: 390, height: 844), CGSize(width: 844, height: 390),
      CGSize(width: 1024, height: 1366), CGSize(width: 1366, height: 1024)]
    {
      let safe = ScreenInsets(top: 44, left: 12, bottom: 30, right: 14)
      for side in [MeterSide.left, .right] {
        let wide = WideLayout.isWide(size)
        let button = wide ? MatchLook.wide(size: size, safe: safe, side: side).hint
          : MatchLook.tall(size: size, safe: safe, side: side, headerBottom: nil).hint
        let place = HandOverlay.place(size: size, safe: safe, side: side, over: button), box = place.box
        #expect(box.maxY < button.minY && box.minY >= safe.top && place.k <= 1.25 && box.width > 150)
        #expect(box.minX >= 0 && box.maxX <= size.width)
        if wide {
          #expect(side == .left ? abs(box.minX - safe.left - 10) < 0.01 : abs(box.maxX - (size.width - safe.right - 10)) < 0.01)
          #expect(box.maxX < size.width / 2 || box.minX > size.width / 2)
        } else {
          #expect(place.x == size.width / 2 && box.minY >= (box.maxY + 6) * 0.3 - 0.01)
        }
        // small it stands on the same foot
        let small = place.grown(HandGrowth.rest)
        #expect(abs(small.box.maxY - box.maxY) < 0.01 && small.k < place.k)
      }
    }
    // a short lesson keeps the swing between its words and its near target
    let lesson = HandOverlay.place(size: CGSize(width: 375, height: 667), safe: .init(), over: .zero, lesson: true)
    #expect(lesson.y == 0.45 * 667 && abs(lesson.reach - 0.13 * 667) < 0.01)
  }

  @Test func theHandGrowsAsTheSwingStartsAndGoesAtOnce() {
    var growth = HandGrowth()
    #expect(growth.scale(shown: true, at: 1, reduceMotion: false) == HandGrowth.rest)
    var last = HandGrowth.rest
    for i in 1...20 {
      let now = growth.scale(shown: true, at: 1 + Double(i) / 60, reduceMotion: false)
      #expect(now >= last)
      last = now
    }
    #expect(last == 1)
    #expect(growth.scale(shown: false, at: 2, reduceMotion: false) == HandGrowth.rest)
    #expect(growth.scale(shown: true, at: 2.01, reduceMotion: true) == 1)
  }

  /// Between a release and a quarter of a second after it the empty hand shows, and a throw
  /// let down leaves none.
  @Test func theEmptyHandShowsForAMomentAfterTheRelease() throws {
    #expect(HandPose(nil, stop: 40, at: 5, now: 5.24) != nil)
    #expect(HandPose(nil, stop: 40, at: 5, now: 5.25) == nil)
    #expect(HandPose(nil, stop: 40, at: 5, now: 4.9) == nil)
    #expect(HandPose(nil, stop: nil, at: 5, now: 5.1) == nil)
    let place = HandOverlay.Place(x: 180, y: 180, k: 1)
    func ink(_ since: Double) -> Int {
      SceneLooksTests.pixels(SceneLooksTests.picture(CGSize(width: 360, height: 360), scale: 1) { c in
        HandOverlay.draw(in: c, at: place, pose: .thrown(stop: 40, since: since), words: .init(languages: ["en"]))
      }).enumerated().reduce(0) { $0 + ($1.offset % 4 == 3 ? Int($1.element) : 0) }
    }
    #expect(ink(0) > ink(0.1) && ink(0.1) > ink(0.2) && ink(0.2) > 0)
  }

  @Test func theHandsArtIsTheWebs() throws {
    let paint = try #require(HandPaint.read, "Places.json is in the bundle")
    #expect(paint.fingers.count == 4 && paint.fingers.allSatisfy { $0.count == 3 })
    #expect(paint.skin.across.count == 3 && paint.sleeve.across.count == 3)
    #expect(paint.button.baton.count == 2 && paint.button.stripes.count == 2)
    #expect(paint.parts.arm.d.path.boundingBox.width > 30)
  }

  @Test func assembledGripIsTranslucentAndOnlyShownDuringTheSwing() throws {
    let size = CGSize(width: 360, height: 360)
    var input = try make(strokes()[0])
    let words = HandWords(languages: ["de"]), place = HandOverlay.Place(x: 180, y: 180, k: 1)
    func pixels() -> [UInt8] {
      SceneLooksTests.pixels(SceneLooksTests.picture(size, scale: 1) { c in
        let original = c.ctm
        HandOverlay.draw(in: c, at: place, pose: HandPose(input.frame(at: 1)), words: words)
        #expect(c.ctm == original)
      })
    }
    #expect(!pixels().contains(where: { $0 != 0 }))
    #expect(input.press(.space, at: 1) == .started)
    let drawn = pixels()
    // Multiple painted layers meet at the middle of the fist.
    let alpha = drawn[(245 * 360 + 180) * 4 + 3]
    #expect(alpha > 150 && alpha < 190)
    input.interrupt()
    #expect(!pixels().contains(where: { $0 != 0 }))
  }

  @Test(arguments: ["en", "de-AT", "es-ES"]) func picturesAtBothMarks(locale: String) throws {
    let app = try PracticePitch(appVersion: "test")
    let size = CGSize(width: 390, height: 844), safe = ScreenInsets(top: 44, bottom: 34)
    let place = HandOverlay.place(size: size, safe: safe, over: MatchLook.tall(size: size, safe: safe, side: .right, headerBottom: nil).hint)
    let words = HandWords(languages: [locale])
    var input = try make(strokes()[0])
    func keep(_ name: String, _ pose: HandPose, _ piece: HandOverlay.Piece, mono: Bool = false) {
      let ctx = SceneLooksTests.picture(size, scale: 2) { c in
        PitchRenderer.draw(in: c, size: size, camera: app.shownCamera, scene: app.scene)
        HandOverlay.draw(in: c, at: place, pose: pose, piece: piece, words: words, mono: mono)
      }
      SceneLooksTests.keep(ctx, "hand-\(locale)-\(name)")
    }
    for (index, time) in [1.0, 3.5].enumerated() {
      #expect(input.press(.touch, at: time, onThrowButton: index == 0) != nil)
      input.lift(.touch)
      let frame = try #require(input.frame(at: time + 2))
      let piece = locale == "en" || index == 0 ? HandOverlay.Piece.baton : .kubb
      keep(frame.step.rawValue, .swinging(frame), piece)
      if locale == "en" { keep(frame.step.rawValue + "-bw", .swinging(frame), piece, mono: true) }
    }
    keep("thrown", .thrown(stop: 40, since: 0.08), .baton)
  }
}

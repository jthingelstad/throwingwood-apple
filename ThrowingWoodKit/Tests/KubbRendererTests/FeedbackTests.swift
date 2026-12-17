import Foundation
import Testing

@testable import KubbRenderer

private struct FeelFixture: Decodable {
  let projectile: Recording.Projectile, timeline: Recording.Timeline
  var cues: [TimedFeedback] { timeline.feedback(projectileID: projectile.id) }
}

private func data(_ name: String) throws -> Data {
  let url = try #require(
    Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/feel"))
  return try Data(contentsOf: url)
}
private func fixture(_ name: String) throws -> FeelFixture {
  try JSONDecoder().decode(FeelFixture.self, from: data(name))
}

struct FeedbackTests {
  @Test(arguments: ["clean", "multi", "king", "miss-grass", "miss-sand", "miss-snow"])
  func recordedCues(name: String) throws {
    // Independent expected strikes, in 240 Hz solver steps, from the six fixture throws.
    // Recorded under Wasmoon on engine 1.11.0, the flat pitch (node tools/feel-fixtures.mjs).
    // Contact times can fall between 240 Hz ticks at the engine's substep boundary.
    typealias Strike = (tick: Double, gain: Double?, haptic: PitchHaptic)
    let land: Strike = (212.75, nil, .landing(.grass, 0.33858804808147946))
    let first: Strike = (209.625, 0.7200000000000001, .contact(1.0))
    let strikes: [Strike]
    switch name {
    case "clean": strikes = [first, land]
    case "multi":
      strikes = [first, (210.75, 0.31120227352298385, .contact(0.24296717319071082)), land]
    case "king":
      strikes = [(92.125, 0.8, .contact(1.0)), (92.125, nil, .king), (109, nil, .landing(.grass, 0.28665047829387147))]
    case "miss-grass": strikes = [(133, nil, .landing(.grass, 0.41164040040808136))]
    case "miss-sand": strikes = [(133, nil, .landing(.sand, 0.38312847678259165))]
    default: strikes = [(133, nil, .landing(.snow, 0.34792542371805985))]
    }
    let cues = try fixture(name).cues
    try #require(cues.count == strikes.count)
    for (cue, strike) in zip(cues, strikes) {
      #expect(abs(cue.time - strike.tick / 240) < 1e-10)
      #expect(cue.cue.haptic == strike.haptic)
      if let gain = strike.gain {
        guard case .knock(let value) = cue.cue.sound else {
          Issue.record("Missing knock")
          continue
        }
        #expect(abs(value - gain) < 1e-9)
      } else {
        #expect(cue.cue.sound == (strike.haptic == .king ? .kingChord : nil))
      }
    }
  }

  @Test func legacyTouchesStillKnock() throws {
    let timeline = try JSONDecoder().decode(
      Recording.Timeline.self,
      from: Data(
        #"{"bursts":[],"touches":[{"id":"a","kind":"kubb","t":0.5},{"id":"baton","kind":"baton","t":0.5}]}"#
          .utf8))
    let cues = timeline.feedback(projectileID: "baton")
    #expect(cues == [TimedFeedback(time: 0.5, cue: .init(sound: .knock(gain: 0.8 * 0.9)))])
  }

  @Test func patternShapes() {
    #expect(PitchHaptic.band.pulses == [Pulse(0, 0.18, 0.75)])
    #expect(PitchHaptic.release.pulses == [Pulse(0, 0.78, 0.65)])
    #expect(PitchHaptic.contact(0.5).pulses == [Pulse(0, 0.55, 0.65)])
    for (s, sharp) in [(Surface.grass, 0.20), (.sand, 0.10), (.snow, 0.04), (.grid, 0.55), (.regolith, 0.10)] {
      #expect(PitchHaptic.landing(s, 0.5).pulses == [Pulse(0, 0.275, sharp)])
    }
    // the Court's foam mat: soft and dull
    #expect(PitchHaptic.landing(.foam, 0.5).pulses == [Pulse(0, 0.275 * 0.7, 0.06)])
    #expect(PitchHaptic.king.pulses == [Pulse(0, 0.90, 0.32), Pulse(0.085, 0.66, 0.18)])
    #expect(PitchHaptic.win.pulses == [Pulse(0, 0.40, 0.45), Pulse(0.095, 0.72, 0.70)])
    #expect(PitchHaptic.handoff.pulses == [Pulse(0, 0.32, 0.4)])
  }

  @MainActor @Test(arguments: ["court", "mars"])
  func venueLandingBuildsItsHapticPulse(scene: String) throws {
    let board = try PitchSession(appVersion: "test")
    try board.practice(scene: scene)
    let fixture = try #require(JSONSerialization.jsonObject(with: data("miss-grass")) as? [String: Any])
    let action = try JSONSerialization.data(withJSONObject: #require(fixture["action"]))
    struct Applied: Decodable { let recording: Recording }
    let applied: Applied = try board.read("apply", String(decoding: action, as: UTF8.self))
    let landing = try #require(applied.recording.timeline.batonLanding)
    #expect(landing.surface == (scene == "court" ? .foam : .regolith))
    var landed = false
    board.onFeedback = { cue in
      if case .landing(let surface, let strength) = cue.haptic {
        #expect(surface == landing.surface && strength == landing.strength)
        #expect(cue.haptic?.pulses.count == 1)
        landed = true
      }
    }
    try board.beginPlayback(applied.recording)
    for _ in 0..<2000 where board.playing && !landed { try board.tick(1.0 / 60) }
    #expect(landed)
  }

  @MainActor @Test(arguments: [false, true]) func pictureClockAndSkip(skip: Bool) throws {
    let board = try PitchSession(appVersion: "test")
    // Replay the same recorded clean throw. SKIP lands during its approach in slow motion.
    let object = try #require(JSONSerialization.jsonObject(with: data("clean")) as? [String: Any])
    let action = try JSONSerialization.data(withJSONObject: #require(object["action"]))
    struct Applied: Decodable { let recording: Recording }
    let applied: Applied = try board.read("apply", String(decoding: action, as: UTF8.self))
    // The cues of the throw as this engine plays it. The fixture's own timeline was
    // recorded on engine 1.11; engine 3.2's contact and rounded pieces replay the same
    // action a little softer (a 0.96 strike, not 1.0, and a lighter landing), so the
    // picture's clock is checked against the recording it plays, still one strike and the
    // landing.
    let expected = applied.recording.timeline.feedback(projectileID: applied.recording.projectile.id)
    try #require(expected.count == 2)
    guard case .contact = expected[0].cue.haptic, case .landing(.grass, _) = expected[1].cue.haptic else {
      Issue.record("a strike, then the landing: \(expected)")
      return
    }
    var emitted: [PitchFeedback] = []
    var cancelled = 0
    var sawSlow = false
    board.onFeedback = { emitted.append($0) }
    board.cancelFeedback = { cancelled += 1 }
    try board.beginPlayback(applied.recording)
    let dt = 1.0 / 120
    for _ in 0..<2000 {
      guard let p = board.playback else { break }
      let shown = min(p.recording.duration, p.nextTime)
      try board.tick(dt)
      sawSlow = sawSlow || board.slow
      #expect(emitted == expected.filter { $0.time <= shown }.map(\.cue))
      if skip && board.slow {
        try board.skipPlayback()
        for _ in 0..<240 { try board.tick(dt) }
        break
      }
    }
    #expect(sawSlow && !board.playing)
    #expect(cancelled == (skip ? 1 : 0))
    #expect(emitted == (skip ? [] : expected.map(\.cue)))
  }
}

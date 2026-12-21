import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// The timed throw (TimedThrow.swift), the web's src/game/timed.js: pull, let go, tap.
@Suite(.tags(.everyChange)) @MainActor struct TimedThrowTests {
  private let unit = 390.0

  /// A stroke pulled to `back` degrees and let go at `swingAt`.
  private func swinging(back: Double, at swingAt: Double = 10) -> TimedThrow {
    var s = TimedThrow(y: 500, time: swingAt - 0.5, unit: unit)
    s.track(y: 500 + back / TimedThrow.tune.pullPerUnit * unit)
    let started = s.start(at: swingAt)
    #expect(started)
    return s
  }

  @Test func onlyTheFirstSampleMarksTheTimedSweep() throws {
    let data = Data(TimedThrow.frame(back: 120, stop: 60).utf8)
    let frame = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let samples = try #require(frame["touch"] as? [[String: Any]])
    #expect(samples.first?["timed"] as? Bool == true)
    #expect(samples.dropFirst().allSatisfy { $0["timed"] == nil })
  }

  /// Pinned copy of the reference web client's tests/fixtures/timed-throw.csv.
  @Test func sharedTimedThrows() throws {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/timed-throw", withExtension: "csv"))
    let rows = try String(contentsOf: url, encoding: .utf8).split(whereSeparator: \.isNewline)
    try #require(rows.first == "case,backDegrees,elapsedSeconds,outcome,stopDegrees" && rows.count > 1)
    for row in rows.dropFirst() {
      let fields = row.split(separator: ",", omittingEmptySubsequences: false)
      try #require(fields.count == 5)
      let back = try #require(Double(fields[1]))
      let elapsed = try #require(Double(fields[2]))
      var stroke = TimedThrow(y: 0, time: -0.5, unit: 400)
      stroke.track(y: back)
      let started = stroke.start(at: 0)
      #expect(started == (fields[3] != "pull"), "case \(fields[0])")
      let expected: TimedThrow.Release
      switch fields[3] {
      case "pull": expected = .pull
      case "early": expected = .early
      case "late": expected = .late
      case "release": expected = .thrown(back: back, stop: try #require(Double(fields[4])))
      default:
        Issue.record("Unknown timed throw outcome in \(row)")
        continue
      }
      #expect(stroke.release(at: elapsed) == expected, "case \(fields[0])")
    }
  }

  /// The THROW tap's descent and the POWER tap, by level: vectors from the reference web
  /// client's src/game/timed.js (beginDescent, powerTap, timedLate, timedRelease) at web
  /// 3.1, pinned here.
  @Test func sharedPowerTaps() throws {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/timed-power", withExtension: "csv"))
    let rows = try String(contentsOf: url, encoding: .utf8).split(whereSeparator: \.isNewline)
    try #require(
      rows.first == "case,level,powerSeconds,powerOutcome,backDegrees,releaseSeconds,releaseOutcome,stopDegrees"
        && rows.count > 1)
    for row in rows.dropFirst() {
      let f = row.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
      try #require(f.count == 8)
      let name = f[0], level = f[1]
      let p = try #require(Double(f[2])), r = try #require(Double(f[5]))
      var s = TimedThrow(descentAt: 0, level: level)
      #expect(s.isPower && s.phase == .descent, "case \(name)")
      if f[3] == "late" {
        #expect(s.late(at: p), "case \(name)")
        continue
      }
      #expect(!s.late(at: p), "case \(name)")
      let tap = s.powerTap(at: p)
      switch f[3] {
      case "early":
        #expect(tap == .early && s.phase == .descent, "case \(name)")
        continue
      case "swing":
        guard case .swing(let back) = tap else {
          Issue.record("case \(name): \(tap)")
          continue
        }
        #expect(abs(back - (try #require(Double(f[4])))) < 1e-9, "case \(name)")
      default:
        Issue.record("Unknown power outcome in \(row)")
        continue
      }
      let release = s.release(at: p + r)
      switch f[6] {
      case "early": #expect(release == .early, "case \(name)")
      case "late": #expect(release == .late && s.late(at: p + r), "case \(name)")
      case "release":
        guard case .thrown(_, let stop) = release else {
          Issue.record("case \(name): \(release)")
          continue
        }
        #expect(abs(stop - (try #require(Double(f[7])))) < 1e-9, "case \(name)")
      default: Issue.record("Unknown release outcome in \(row)")
      }
    }
  }

  @Test func theDescentRunsAtTheLevelsSpeed() {
    #expect(TimedThrow.sweep(for: "easy") == 240 && TimedThrow.descent(for: "easy") == 54)
    #expect(TimedThrow.sweep(for: nil) == 400 && TimedThrow.descent(for: nil) == 90)
    #expect(TimedThrow.sweep(for: "hard") == 400 && TimedThrow.descent(for: "hard") == 90)
    #expect(TimedThrow.sweep(for: "nonsense") == 400 && TimedThrow.descent(for: "nonsense") == 90)
    let s = TimedThrow(descentAt: 2, level: "standard")
    #expect(s.arm(at: 2) == 0 && abs(s.arm(at: 3) + 90) < 1e-9)
    #expect(s.arm(at: 10) == -TimedThrow.tune.maxBack)  // it stops at the bottom
    #expect(abs(s.descentTime - 175.0 / 90) < 1e-9)
    #expect(abs(TimedThrow.descentAt(back: 90, descent: 90) - 1) < 1e-9)
    // a tap with no descent is not a power tap
    var pulled = TimedThrow(y: 0, time: 0, unit: 400)
    #expect(pulled.powerTap(at: 1) == .pull && !pulled.isPower)
  }

  @Test func powerWaitsForTheEngineToArmAndReleasesAtHighArc() throws {
    for level in ["easy", "standard", "hard", "kid"] {
      let pitch = try PracticePitch(appVersion: "test")
      try pitch.replan("setArc", #"{"deg":165}"#)
      let dial = pitch.dial
      var stroke = TimedThrow(descentAt: 10000, level: level)
      let at = stroke.t0 + TimedThrow.descentAt(back: dial.deadDeg, descent: stroke.descent)
      #expect(stroke.powerTap(at: at - 0.001, dial: dial) == .early)
      #expect(stroke.phase == .descent)
      let contact = try #require(pitch.beginMeterInput())
      guard case .swing(let back) = stroke.powerTap(at: at, dial: dial) else {
        Issue.record("Minimum power rejected at \(level)")
        return
      }
      #expect(abs(back - dial.deadDeg) < 1e-9)
      let release = try #require(pitch.release)
      guard case .thrown(_, let stop) = stroke.release(at: at + (back + release) / stroke.sweep) else {
        Issue.record("High ARC did not release at \(level)")
        return
      }
      #expect(try pitch.applyTimedThrow(back: back, stop: stop, contact: contact))
      try pitch.finishFlight()
      let action = try JSONNode.parse(try #require(pitch.trail.actions.first).text)
      #expect(action["swing"]?["back"]?.double == dial.deadDeg)
      #expect(action["swing"]?["stop"]?.double == 165)
    }
  }

  @Test func onlyEmittedSamplesUseTheDialsLastSafeTick() throws {
    var dial = try PracticePitch(appVersion: "test").dial
    var stroke = TimedThrow(descentAt: 0)
    stroke.powerTap(at: 1, dial: dial)
    dial.timedStopMax = nil
    #expect(dial.timedSampleStop(180) == 180)
    dial.timedStopMax = 179.98
    #expect(dial.timed(stroke, arm: 165).timedStopMax == 179.98)
    for stop in [165.0, 179.9996, 180, 180.001] {
      let release = stroke.release(at: 1 + (stroke.back + stop) / stroke.sweep)
      if stop > TimedThrow.tune.cap {
        #expect(release == .late)
        continue
      }
      guard case .thrown(_, let raw) = release else {
        Issue.record("A valid release was let down")
        return
      }
      #expect(abs(raw - stop) < 1e-9)
      #expect(dial.timedSampleStop(raw) == min(raw, 179.98))
    }
  }

  @Test func throwDismissesOnlyTheReleasedSpinPeek() throws {
    let pitch = try PitchSession(appVersion: "test")
    try pitch.practice(scene: "day")
    try pitch.practiceDrill(true)
    pitch.slide(.side, to: 0.75, phase: .down)
    #expect(pitch.beginMeterInput() == nil)
    #expect(pitch.held == .side)
    pitch.slide(.side, to: 0.25, phase: .up)
    // Until the pending value reaches the engine the old bands are stale.
    #expect(pitch.beginMeterInput() == nil)
    try pitch.tick(1.0 / 60)
    #expect(pitch.sideStep == -1.5 && pitch.showsSide)
    let contact = try #require(pitch.beginMeterInput())
    #expect(!pitch.showsSide && pitch.isMeterContact(contact))
    #expect(pitch.sideStep == -1.5)
  }

  /// The same SPIN positions and centred taps as the web's field-practice test.
  @Test func developmentDrillSpin() throws {
    guard let folder = ProcessInfo.processInfo.environment["KUBB_DEVELOPMENT_ENGINE"] else { return }
    let catalog = EngineCatalog(newest: URL(fileURLWithPath: folder))
    let pitch = try PitchSession(appVersion: "test", catalog: catalog)
    let cases: [(Double, Double)] = [
      (0, 0), (0.001, 0.025), (0.125, 3.125), (0.25, 6.25), (0.5, 12.5),
      (1, 25), (1.5, 36), (2, 47), (3, 69),
    ]
    for (position, rate) in cases {
      for sign in position == 0 ? [1.0] : [-1.0, 1.0] {
        try pitch.practice(scene: "day")
        try pitch.practiceDrill(true)
        try pitch.tapPlate(.tilt)
        let slider = try #require(pitch.sideControl)
        let taps = position * sign
        pitch.slide(.side, to: slider.fraction(taps), phase: .down)
        pitch.slide(.side, to: slider.fraction(taps), phase: .up)
        // BoardView closes the plate and presses THROW before the next frame.
        try pitch.tapPlate(nil)
        let spin = try #require(pitch.sideStep)
        #expect(abs(spin - taps) < 1e-9)
        if position == 0.001 {
          #expect(PlanScale.sideLabel(spin, kubb: true) == (sign < 0 ? "SPIN <0.01L" : "SPIN <0.01R"))
        }
        let contact = try #require(pitch.beginMeterInput())
        let dial = pitch.dial
        let marks = try bands(dial)
        var stroke = TimedThrow(descentAt: 0, level: "standard")
        let power = TimedThrow.descentAt(back: marks.back, descent: stroke.descent)
        stroke.powerTap(at: power, dial: dial)
        let release = power + (stroke.back + marks.stop) / stroke.sweep
        guard case .thrown(let back, let stop) = stroke.release(at: release) else {
          Issue.record("A centred drill was let down at SPIN \(taps)")
          return
        }
        try #require(try pitch.applyTimedThrow(back: back, stop: dial.timedSampleStop(stop), contact: contact))
        try pitch.finishFlight()
        let action = try JSONNode.parse(try #require(pitch.trail.actions.last).text)
        #expect(action["input"]?.string == "touch")
        #expect(action["how"]?.string == "drill")
        #expect(action["verdicts"]?["powerV"]?.double == 0)
        #expect(action["verdicts"]?["releaseV"]?.double == 0)
        #expect(abs(try #require(action["plan"]?["spin"]?.double) - taps) < 1e-9)
        #expect(abs(try #require(action["launch"]?["spin"]?.double) - sign * rate) < 1e-9)
        #expect(action["launch"]?["wobble"]?.double == 0)
      }
    }
  }

  @Test func developmentPieceProfileTimedEndpoint() throws {
    let env = ProcessInfo.processInfo.environment
    guard env["KUBB_FIELD_PRACTICE"] == "1" else { return }
    let folder = try #require(env["KUBB_DEVELOPMENT_ENGINE"])
    let catalog = EngineCatalog(newest: URL(fileURLWithPath: folder))
    let pitch = try PitchSession(appVersion: "test", catalog: catalog)
    try pitch.practice(scene: "day")
    try pitch.standStep(dx: 0, dy: -0.8)
    try pitch.replan("setArc", #"{"deg":165}"#)
    let contact = try #require(pitch.beginMeterInput())
    let dial = pitch.dial
    let limit = try #require(dial.timedStopMax)
    #expect(limit < 180)
    #expect(try #require(dial.releaseHi) > 180)
    var stroke = TimedThrow(descentAt: 0, level: "standard")
    let power = TimedThrow.descentAt(back: 68, descent: stroke.descent)
    stroke.powerTap(at: power, dial: dial)
    let at = power + (stroke.back + 179.9996) / stroke.sweep
    guard case .thrown(let back, let stop) = stroke.release(at: at) else {
      Issue.record("An on-bar release was let down")
      return
    }
    let sampled = dial.timedSampleStop(stop)
    #expect(try pitch.applyTimedThrow(back: back, stop: sampled, contact: contact))
    try pitch.finishFlight()
    let action = try JSONNode.parse(try #require(pitch.trail.actions.first).text)
    #expect(action["swing"]?["stop"]?.double == limit)
    #expect(action["verdicts"]?["releaseV"]?.double == 0)
    #expect(abs(try #require(action["launch"]?["loft"]?.double) - 51.3) < 0.001)
    #expect(abs(try #require(action["launch"]?["swivel"]?.double)) < 0.03)
  }

  @Test func thePowerPromptsAreTheWebs() throws {
    let dial = try PracticePitch(appVersion: "test").dial
    var s = TimedThrow(descentAt: 0)
    #expect(s.prompt(dial: dial) == "POWER")
    #expect(dial.timed(s, arm: s.arm(at: 1)).back == 90)
    s.powerTap(at: 1)
    #expect(s.prompt(dial: dial) == "RELEASE")
    #expect(TimedThrow.idlePrompt == "THROW")
  }

  @Test func thePullFollowsTheFingerAndIsCapped() {
    var s = TimedThrow(y: 500, time: 0, unit: unit)
    #expect(s.phase == .pull && s.back == 0)
    s.track(y: 500 + unit / 4)
    #expect(abs(s.back - 100) < 1e-9)
    s.track(y: 500 + unit / 8)  // easing back is allowed
    #expect(abs(s.back - 50) < 1e-9)
    s.track(y: 400)  // above the press winds nothing
    #expect(s.back == 0)
    s.track(y: 500 + unit * 2)
    #expect(s.back == TimedThrow.tune.maxBack)
    #expect(s.arm(at: 5) == -TimedThrow.tune.maxBack)
  }

  @Test func aShortPullIsLetDownAndAPullLetGoBeforeTheSwingThrowsNothing() {
    var s = TimedThrow(y: 0, time: 0, unit: unit)
    s.track(y: (TimedThrow.tune.minBack - 1) / TimedThrow.tune.pullPerUnit * unit)
    let started = s.start(at: 1)
    #expect(!started)
    #expect(s.phase == .pull)
    #expect(s.release(at: 1.2) == .pull)
  }

  @Test func theSweepIsOneTempoAndTheTapIsJudgedOnItsOwnTime() {
    let s = swinging(back: 100)
    #expect(s.sweep == 400)
    #expect(abs(s.arm(at: 10.25) - 0) < 1e-9)
    #expect(abs(s.arm(at: 10.5) - 100) < 1e-9)
    guard case .thrown(let back, let stop) = s.release(at: 10.5) else {
      Issue.record("no throw")
      return
    }
    #expect(back == 100 && abs(stop - 100) < 1e-9)
    // 10 ms late is 4 degrees on: the time, never a frame, decides it
    guard case .thrown(_, let later) = s.release(at: 10.51) else { return }
    #expect(abs(later - 104) < 1e-9)
    #expect(abs((s.offMs(stop: later, releaseLo: 90, releaseHi: 110) ?? 0) - 10) < 1e-9)
    #expect(s.offMs(stop: later, releaseLo: nil, releaseHi: 110) == nil)
  }

  @Test func tooEarlyAndTooLate() {
    let s = swinging(back: 100)
    #expect(s.release(at: 10.2) == .early)  // still behind six o'clock
    let late = 10 + (100 + TimedThrow.tune.cap + 1) / 400
    #expect(s.late(at: late))
    #expect(s.release(at: late) == .late)
    #expect(!s.late(at: 10.5))
  }

  @Test func theSamplesAreTheWebsFlick() {
    let samples = TimedThrow.samples(back: 120, stop: 90)
    #expect(samples.first == .init(phase: .down, x: 0, y: 0, t: 0))
    #expect(samples[1] == .init(phase: .move, x: 0, y: 0.2, t: 0.3))
    #expect(samples[2] == .init(phase: .move, x: 0, y: 0.2, t: 0.4))
    // 210 degrees at 1300 a second, 120 samples a second: 20 steps
    #expect(samples.count == 3 + 20)
    let last = samples[samples.count - 1]
    #expect(last.phase == .up)
    #expect(abs(last.y - -0.15) < 1e-12)
    #expect(abs(last.t - (0.4 + 210.0 / 1300)) < 1e-12)
    #expect(samples.dropFirst(3).dropLast().allSatisfy { $0.phase == .move })
  }

  private func bands(_ dial: DialState) throws -> (back: Double, stop: Double) {
    let back = (try #require(dial.powerLo) + #require(dial.powerHi)) / 2
    let stop = (try #require(dial.releaseLo) + #require(dial.releaseHi)) / 2
    return (back, stop)
  }

  /// The pull's scale follows the room under the press (the web's Game.pullUnit): a press
  /// mid-screen on a phone keeps one short edge; a low press on a tall iPad window gets a
  /// quicker pull, so the whole 175 degrees fits above the foot.
  @Test func thePullFitsTheRoomUnderThePress() {
    let phone = CGSize(width: 402, height: 874)
    #expect(TimedThrow.pullUnit(y: 437, size: phone) == 402)
    let ipad = CGSize(width: 1032, height: 1376)
    for y in [1000.0, 1100, 1250] {
      let unit = TimedThrow.pullUnit(y: y, size: ipad)
      #expect(unit < 1032)
      // the pull for the whole backswing ends above the foot
      #expect(y + 175 / TimedThrow.tune.pullPerUnit * unit <= 1376 - 8 + 1e-9)
    }
    // at the very foot a quarter's room still: a quarter of the short edge per 175
    #expect(abs(TimedThrow.pullUnit(y: 1376, size: ipad) - 1032 * 0.25) < 1e-9)
    var s = TimedThrow(y: 1100, time: 0, unit: TimedThrow.pullUnit(y: 1100, size: ipad))
    s.track(y: 1376 - 8)
    #expect(abs(s.back - 175) < 1e-6)
  }

  /// The heads-up display draws its stripes and solid mark from the dial it is handed: the
  /// practice pitch's, while pulling and swinging, the tap's held arm and the ghost all keep
  /// the engine's bands. At 8 m on the standard throw the power band is 4 degrees, as the
  /// web's tests/engine/meter.test.mjs has it, so its stripes are a sliver of a few points.
  @Test func theHudsDialKeepsThePracticeBands() throws {
    let pitch = try PracticePitch(appVersion: "test")
    let d = pitch.dial
    let lo = try #require(d.powerLo), hi = try #require(d.powerHi)
    #expect(abs((hi - lo) - 4) < 0.01)
    let s = swinging(back: (lo + hi) / 2)
    var pulling = TimedThrow(y: 500, time: 0, unit: unit)
    pulling.track(y: 600)
    let ghost = ThrowHud.ghostDial(d, ThrowHud.ghostAt(1.0, d))
    for shown in [
      d.timed(pulling, arm: pulling.arm(at: 0.2)), d.timed(s, arm: s.arm(at: 10.1)),
      d.drawn(phase: "swinging", arm: 60, back: 100, prompt: nil), ghost,
    ] {
      #expect(shown.powerLo == d.powerLo && shown.powerHi == d.powerHi)
      #expect(shown.releaseLo == d.releaseLo && shown.releaseHi == d.releaseHi)
    }
  }

  @Test func aTapOnTheReleaseBarThrowsOnceAtThatAngle() throws {
    let pitch = try PracticePitch(appVersion: "test")
    let d = try bands(pitch.dial)
    let contact = try #require(pitch.beginMeterInput())
    let s = swinging(back: d.back)
    guard case .thrown(let back, let stop) = s.release(at: 10 + (d.back + d.stop) / 400) else {
      Issue.record("no throw")
      return
    }
    #expect(try pitch.applyTimedThrow(back: back, stop: stop, contact: contact))
    #expect(!pitch.isMeterContact(contact))
    #expect(try !pitch.applyTimedThrow(back: back, stop: stop, contact: contact))
    try pitch.finishFlight()
    try pitch.finishFlight()
    #expect(pitch.trail.actions.count == 1)
    let action = try JSONNode.parse(try #require(pitch.trail.actions.first).text)
    #expect(action["type"]?.string == "throw")
    #expect(action["input"]?.string == "touch")
    let thrownStop = try #require(action["swing"]?["stop"]?.double)
    let thrownBack = try #require(action["swing"]?["back"]?.double)
    // the engine reads the flick a tick at a time: the angle within a tick's travel
    #expect(abs(thrownStop - d.stop) < 1300.0 / 120)
    #expect(abs(thrownBack - d.back) < 1)
  }

  @Test func aCancelledContactCannotThrow() throws {
    let pitch = try PracticePitch(appVersion: "test")
    let d = try bands(pitch.dial)
    let contact = try #require(pitch.beginMeterInput())
    try pitch.cancelInput()
    #expect(try !pitch.applyTimedThrow(back: d.back, stop: d.stop, contact: contact))
    #expect(!pitch.playing && pitch.trail.actions.isEmpty)
    let next = try #require(pitch.beginMeterInput())
    #expect(try pitch.applyTimedThrow(back: d.back, stop: d.stop, contact: next))
  }

  @Test func theWordsAreTheWebTrials() throws {
    let pitch = try PracticePitch(appVersion: "test")
    let dial = pitch.dial
    let lo = try #require(dial.powerLo), hi = try #require(dial.powerHi)
    var s = TimedThrow(y: 0, time: 0, unit: unit)
    #expect(s.prompt(dial: dial) == "PULL DOWN ↓")
    s.track(y: (lo + 1) / TimedThrow.tune.pullPerUnit * unit)
    #expect(s.prompt(dial: dial) == "LET GO TO SWING!")
    s.track(y: (hi + 7) / TimedThrow.tune.pullPerUnit * unit)
    #expect(s.prompt(dial: dial) == "EASE OFF ↑")
    let started = s.start(at: 1)
    #expect(started)
    #expect(s.prompt(dial: dial) == "TAP ON THE SOLID MARK!")
    #expect(TimedThrow.words(.pull, offMs: nil) == "PULL FURTHER, THEN LET GO")
    #expect(TimedThrow.words(.late, offMs: nil) == "TOO LATE")
    #expect(TimedThrow.words(.early, offMs: nil) == "TOO EARLY")
    #expect(TimedThrow.words(.thrown(back: 1, stop: 1), offMs: nil) == nil)
    #expect(TimedThrow.words(.thrown(back: 1, stop: 1), offMs: -4.4) == "RIGHT ON TIME")
    #expect(TimedThrow.words(.thrown(back: 1, stop: 1), offMs: 23.4) == "23 MS LATE")
    #expect(TimedThrow.words(.thrown(back: 1, stop: 1), offMs: -40) == "40 MS EARLY")
  }

  @Test func theMeterIsDrawnFromTheStroke() throws {
    let pitch = try PracticePitch(appVersion: "test")
    let dial = pitch.dial
    let s = swinging(back: 100)
    let drawn = dial.timed(s, arm: s.arm(at: 10.5))
    #expect(drawn.phase == "swinging" && abs(drawn.arm - 100) < 1e-9 && drawn.crank == drawn.arm)
    #expect(drawn.back == 100 && drawn.prompt == "TAP ON THE SOLID MARK!")
    #expect(drawn.powerLo == dial.powerLo && drawn.releaseHi == dial.releaseHi && drawn.lastStop == dial.lastStop)
    let pulling = dial.timed(TimedThrow(y: 0, time: 0, unit: unit), arm: 0)
    #expect(pulling.phase == "winding" && pulling.prompt == "PULL DOWN ↓")
  }

  /// Between two throws of a turn the button says what comes next (the web's hintFor).
  @Test func theButtonSaysNextBetweenThrowsOfATurn() {
    #expect(TimedThrow.nextWords(flag: "HIT!", railN: 2, projectile: "baton") == "NEXT BATON")
    #expect(TimedThrow.nextWords(flag: "IN", railN: 3, projectile: "kubb") == "NEXT KUBB")
    // the turn's first, no flag showing, or practice (no rail count): the step's own word
    #expect(TimedThrow.nextWords(flag: "MISS", railN: 1, projectile: "baton") == nil)
    #expect(TimedThrow.nextWords(flag: nil, railN: 2, projectile: "baton") == nil)
    #expect(TimedThrow.nextWords(flag: "", railN: 2, projectile: "baton") == nil)
    #expect(TimedThrow.nextWords(flag: "HIT!", railN: nil, projectile: "baton") == nil)
  }

  /// A let-down holds THROW half a second, as the web's timedRearmed does; a thrown stroke
  /// holds nothing.
  @Test func aLetDownHoldsThrowHalfASecond() {
    #expect(TimedThrow.tune.rearm == 0.5)
    #expect(TimedThrow.rearmed(letDownAt: nil, now: 0))
    #expect(!TimedThrow.rearmed(letDownAt: 1, now: 1))
    #expect(!TimedThrow.rearmed(letDownAt: 1, now: 1.499))
    #expect(TimedThrow.rearmed(letDownAt: 1, now: 1.5))
  }
}

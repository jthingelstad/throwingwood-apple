import CoreGraphics
import Foundation
import Testing

@testable import KubbRenderer

/// The timed throw from the sofa (CouchThrow.swift): the TV's lag measured and taken off,
/// and the remote's left and right stepping between targets.
@MainActor struct CouchThrowTests {
  @Test func couchRecordingBelongsToTheStartingAccountAndOnlyOneMatch() throws {
    let session = try PitchSession(appVersion: "test")
    for current in ["second", "first"] {
      let trail = CouchRecording(owner: "first")
      try session.startCouchSolo(name: "Mighty Maple", scene: "day", level: "club", throw: nil, save: trail.save)
      // Play through the throw for first. A resignation can only be accepted on a regular turn.
      try playToOwnTurn(session)
      session.dismissHandoff()
      try session.resign()
      for _ in 0..<100_000 where session.inFlight { try session.tick(1.0 / 60) }
      try #require(session.need?.kind == "over")
      try #require(trail.save.finishedMatch()?.complete == true)
      let message = trail.finish(current: current)
      if current == "first" {
        let text = try #require(message)
        let game = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        #expect(game["client"] as? String == "tvos")
        #expect(game["mode"] as? String == "solo")
      } else { #expect(message == nil) }
      #expect(trail.finish(current: "first") == nil)
      #expect(!FileManager.default.fileExists(atPath: trail.save.file.path))
    }
    let abandoned = CouchRecording(owner: "first")
    try session.startCouchSolo(name: "Mighty Maple", scene: "day", level: "club", throw: nil, save: abandoned.save)
    #expect(abandoned.finish(current: "first") == nil)
  }

  private func clicked(_ offsets: [Double]) -> LatencyCheck {
    var c = LatencyCheck(start: 100)
    for (i, o) in offsets.enumerated() { c.click(at: c.markTime(i) + o) }
    return c
  }

  @Test func theLagIsTheMedianOfTheLastSixClicks() throws {
    let tune = LatencyCheck.tune
    #expect(tune.passes == 8 && tune.counted == 6 && tune.cap == 0.25)
    var c = LatencyCheck(start: 100)
    // the arm crosses the mark at the throw's tempo
    #expect(abs((c.arm(at: c.markTime(3)) ?? 0) - tune.mark) < 1e-9)
    #expect(abs((c.arm(at: c.markTime(3) + 0.1) ?? 0) - tune.mark - TimedThrow.tune.sweep * 0.1) < 1e-9)
    let dial = LatencyCheck.dial(arm: tune.mark)
    #expect(dial.releaseLo! < tune.mark && dial.releaseHi! > tune.mark && dial.powerLo == nil)
    #expect(c.arm(at: 100) == nil && c.pass(at: 100) == nil)
    #expect(c.pass(at: c.markTime(7)) == 7)
    #expect(c.result == nil)
    let far = c.click(at: c.markTime(0) - 1)
    #expect(!far, "a click far from any mark")
    // the first two clicks are the feel; the last six make it
    c = clicked([0.3, -0.2, 0.08, 0.08, 0.09, 0.07, 0.08, 0.08])
    let r = try #require(c.result)
    #expect(abs(r.correction - 0.08) < 1e-9)
    #expect(r.spread < 0.01 && !r.wide)
    #expect(c.done(at: c.markTime(7) + 0.5))
    #expect(!c.done(at: c.markTime(7)))
  }

  @Test func theLagIsCappedNeverBelowNothingAndUnevenClicksSaySo() throws {
    #expect(clicked(Array(repeating: 0.35, count: 8)).result?.correction == 0.25)
    #expect(clicked(Array(repeating: -0.05, count: 8)).result?.correction == 0)
    let uneven = try #require(clicked([0.05, 0.11, 0.05, 0.11, 0.05, 0.11, 0.05, 0.11]).result)
    #expect(abs(uneven.correction - 0.08) < 1e-9)
    #expect(uneven.wide)
    // a pass without a click: the last six clicks still make it, from seven
    var c = LatencyCheck(start: 0)
    for i in 1..<8 { c.click(at: c.markTime(i) + 0.1) }
    #expect(c.clicks == 7 && abs((c.result?.correction ?? 0) - 0.1) < 1e-9)
    // too few
    c = LatencyCheck(start: 0)
    for i in 0..<5 { c.click(at: c.markTime(i)) }
    #expect(c.result == nil)
    // one click a pass
    c = LatencyCheck(start: 0)
    let one = c.click(at: c.markTime(0))
    let two = c.click(at: c.markTime(0) + 0.01)
    #expect(one && !two)
  }

  /// Left and right go round the standing kubbs across the screen, each aim on a kubb.
  @Test func leftAndRightStepBetweenTheKubbs() throws {
    let pitch = try PracticePitch(appVersion: "test")
    let size = CGSize(width: 1920, height: 1080)
    var seen: [String] = []
    func here() -> String { pitch.scene.marker.map { String(format: "%.2f,%.2f", $0.x, $0.y) } ?? "" }
    let kubbs = pitch.scene.items.filter { $0.kind == "kubb" && $0.y > 0.5 }.map { String(format: "%.2f,%.2f", $0.x, $0.y) }
    #expect(kubbs.count >= 2)
    for _ in 0..<kubbs.count {
      try pitch.stepTarget(1, size: size)
      seen.append(here())
    }
    #expect(Set(seen).count == kubbs.count, "every kubb once: \(seen)")
    #expect(Set(seen).isSubset(of: Set(kubbs)), "\(seen) on \(kubbs)")
    try pitch.stepTarget(1, size: size)
    #expect(here() == seen[0], "round the ends")
    try pitch.stepTarget(-1, size: size)
    #expect(here() == seen[kubbs.count - 1])
    // and across the screen in order
    let p = pitch.scene.projection(size, pitch.camera)
    let xs = seen.compactMap { s -> Double? in
      let v = s.split(separator: ",").compactMap { Double($0) }
      return p.project(V3(v[0], v[1], p.height(v[0], v[1]))).map { Double($0.x) }
    }
    // from wherever it started, left to right and round
    let low = try #require(xs.indices.min { xs[$0] < xs[$1] })
    let round = Array(xs[low...] + xs[..<low])
    #expect(round == round.sorted(), "left to right: \(xs)")
  }

  /// The TV's match against the computer raises by itself: a person who only throws (and
  /// the computer's turns skipped) reaches their third turn without being asked to raise
  /// or place a kubb.
  @Test func theTVsMatchRaisesByItself() throws {
    let app = try PitchSession(appVersion: "test")
    try app.startCouchSolo(name: "Mighty Maple", scene: "day", level: "club", throw: nil)
    try playToOwnTurn(app)
  }

  private func playToOwnTurn(_ app: PitchSession) throws {
    var asked = false
    for _ in 0..<20000 {
      app.dismissHandoff()
      if (app.need?.turn ?? 0) >= 3, app.need?.cpu != true { break }
      if let k = app.need?.kind, k == "raise" || k == "punish", app.need?.cpu != true, !app.playing, app.acceptsInput {
        asked = true
      }
      if app.playing {
        try app.skipPlayback()
      } else if app.canAim, app.need?.cpu != true {
        let d = app.dial
        let back = ((d.powerLo ?? 90) + (d.powerHi ?? 90)) / 2, stop = ((d.releaseLo ?? 60) + (d.releaseHi ?? 60)) / 2
        let id = try #require(app.beginMeterInput())
        _ = try app.applyTimedThrow(back: back, stop: stop, contact: id)
        try app.finishFlight()
      } else if app.need?.kind == "throw", app.need?.cpu == true {
        try app.skipComputer()
      } else {
        try app.tick(0.05)
      }
    }
    #expect((app.need?.turn ?? 0) >= 3, "stuck at \(app.need?.kind ?? "nil")")
    #expect(!asked)
  }
}

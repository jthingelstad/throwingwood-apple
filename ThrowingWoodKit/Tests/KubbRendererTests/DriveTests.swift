import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch
import Testing
import simd

@testable import KubbRenderer

/// Engine 0.16's drive (kubb-engine docs/notes/throw.md "The drive"; the web's
/// plan-sliders.js, tray.js and coach.js): ARC reaches down through flat to a downward
/// drive, its range from `aim.controls.arc` whenever it is drawn, the side view draws the
/// planned flight down as well as up, a close drive does not flip, and the words say so.
/// The position is the web's tests/fixtures/snap-advantage.json: a computer match with
/// Team A handed to a person, a group of field kubbs off the advantage line, copied byte
/// for byte as Fixtures/solo/snap-advantage.json (the app's own advantage.json is another
/// position, whose advantage line keeps a thrower 1.45 m short at the closest). The close
/// drive is 1 m short since engine 3.2, as the web's drive.test.mjs and plan-client
/// stand: 3.2's short hand holds the baton level with no turn through 1.1 m, its default
/// line falls 3.1 degrees at 1 m and rises a little by 1.5 m (kubb-engine docs/PIECES.md,
/// docs/SESSION.md "The controls").
@MainActor struct DriveTests {
  private func fixture(_ name: String) throws -> String {
    let file = try #require(
      Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/solo"))
    return try String(contentsOf: file, encoding: .utf8)
  }

  /// Standing `d` m short of the nearest field kubb (a far base kubb from 7.5 m), aimed at
  /// it, as the web's tests stand.
  private func at(_ d: Double) throws -> PitchSession {
    let app = try PitchSession(appVersion: "test")
    try app.restore(fixture("snap-advantage"), save: nil)
    app.dismissHandoff()
    try app.reviewStand(short: d)
    #expect(abs(try #require(app.distance) - d) < 1e-6, "\(d) m")
    return app
  }

  /// A swing that makes the plan: back to `back`, a fast flick to the release band's
  /// middle, then the finger lifts.
  private func swing(_ app: PitchSession, back: Double) throws {
    let dt = 1.0 / 60
    let stop = ((app.dial.releaseHi ?? 48) + (app.dial.releaseLo ?? 32)) / 2
    func arm(_ angle: Double) throws {
      let a = angle * .pi / 180
      app.sample(CGPoint(x: sin(a), y: cos(a)))
      try app.tick(dt)
    }
    try arm(0)
    var a = -5.0
    try arm(a)
    while a > -back {
      a = max(-back, a - 400 * dt)
      try arm(a)
    }
    while a < stop {
      a = min(stop, a + 2400 * dt)
      try arm(a)
    }
    app.sample(nil)
    try app.tick(dt)
  }

  @Test func atAMetreTheDefaultIsADriveThatFallsFromTheHand() throws {
    let app = try at(1)
    let c = try #require(app.arcControl)
    // engine 3.2: the floor under 3 degrees at 1 m (2.70; it was under 1 at 1.5 m)
    #expect(c.min < 3 && c.knee == 15 && c.max == 165)
    #expect(app.isDrive && (app.loft ?? 0) < 0)
    // engine 3.2: 3.1 degrees down at 1 m, the web's number
    #expect(abs((app.loft ?? 0) + 3.1) < 1e-9, "\(app.loft ?? .nan)")
    // the plate's words, the web's: DRIVE −3°, "Arc, 3 degrees down, drive"
    let down = -PlanScale.whole(app.loft)
    #expect(app.arcTitle == "DRIVE \u{2212}\(down)°")
    #expect(PlanScale.arcValueText(loft: app.loft, drive: true) == "Arc, \(down) degrees down, drive")
    #expect(PlanScale.arcValueText(loft: app.loft, drive: true, name: "") == "\(down) degrees down, drive")
    // the side view draws the engine's planned flight as it is: falling from the hand all
    // the way to the kubb's face
    let arc = try #require(app.scene.arc)
    #expect(arc.count > 10)
    for i in 1..<arc.count { #expect(arc[i].z < arc[i - 1].z, "falls at point \(i)") }
    #expect(arc.last!.z > 0.05, "meets the kubb's face, not the ground")
    // the drive part of the track: 30% at a floor of 0, less as it rises
    #expect(abs(app.driveFraction - 0.3 * (15 - c.min) / 15) < 1e-12)
    // engine 3.2 says the baton stays level (`plan.flatBaton`, the web's "a level baton"):
    // the drive's caption, and TILT's hint says level with no lean drawn
    #expect(app.flatBaton == true)
    app.slide(.arc, to: app.arcPlace, phase: .down)
    #expect(app.heldCaption == "LOW AND HARD, NO FLIP.")
    app.cancelSlide()
    app.slide(.side, to: app.sidePlace, phase: .down)
    #expect(app.tiltPreview == nil)
    #expect(app.sideHint == "Baton stays level.")
    #expect(app.heldCaption == "BATON STAYS LEVEL.")
  }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["KUBB_FIELD_PRACTICE"] == "1", "needs KUBB_FIELD_PRACTICE=1 and the trial engine it was written for (KUBB_DEVELOPMENT_ENGINE)"))
  func developmentPieceProfileBatonPreview() throws {
    let env = ProcessInfo.processInfo.environment
    let folder = try #require(env["KUBB_DEVELOPMENT_ENGINE"])
    let catalog = EngineCatalog(newest: URL(fileURLWithPath: folder))
    let app = try PitchSession(appVersion: "test", catalog: catalog)
    try app.practice(scene: "day")
    let mark = try #require(app.scene.marker)
    // Keep the marker and TILT setting while the stance changes the grip and back.
    for (distance, flat) in [(1.0, true), (1.5, false), (1.0, true)] {
      let place = app.standSpan.fraction(x: mark.x, y: mark.y - distance)
      app.stand(fx: place.fx, fy: place.fy, phase: .down)
      app.stand(fx: place.fx, fy: place.fy, phase: .up)
      #expect(app.flatBaton == flat)
      #expect(app.isDrive)
      app.slide(.arc, to: app.arcPlace, phase: .down)
      #expect(app.heldCaption == (flat ? "LOW AND HARD, NO FLIP." : "LOW AND HARD."))
      app.cancelSlide()
      app.slide(.side, to: 0.75, phase: .down)
      try app.tick(1.0 / 60)
      #expect(app.sideStep == 10)
      #expect(app.tiltPreview == (flat ? nil : 10))
      #expect(app.sideHint == (flat ? "Baton stays level." : "Tilt leans the baton to steer it through a group."))
      #expect(app.heldCaption == app.sideHint.uppercased())
      app.cancelSlide()
      #expect(app.tiltPreview == nil)
    }
  }

  /// A quick slide from the closed ARC plate opens it, lifts and closes it before the next
  /// frame: where the finger let go is still planned (Codex on PR #291).
  @Test func aSlideClosedBeforeTheNextFrameStillPlans() throws {
    let app = try at(1)
    let c = try #require(app.arcControl)
    try app.tapPlate(.arc)
    app.slide(.arc, to: 0.9, phase: .down)
    app.slide(.arc, to: 0.2, phase: .up)
    try app.tapPlate(nil)
    try app.tick(1.0 / 60)
    #expect(abs(try #require(app.release) - c.value(at: 0.2)) < 1e-9)
  }

  @Test func theTrackIsTwoScalesJoinedAtTheKnee() throws {
    let app = try at(1)
    let c = try #require(app.arcControl)
    let kf = c.driveFraction
    // 30% at a floor of 0, less as it rises: engine 3.2's floor under 3 degrees at 1 m
    // leaves more than 0.3 x 12/15
    #expect(kf > 0.24 && kf <= 0.3)
    #expect(c.value(at: 0) == c.min && abs(c.value(at: kf) - 15) < 1e-9 && c.value(at: 1) == 165)
    #expect(c.fraction(c.min) == 0 && abs(c.fraction(15) - kf) < 1e-12 && c.fraction(165) == 1)
    for f in stride(from: 0.0, through: 1, by: 0.05) { #expect(abs(c.fraction(c.value(at: f)) - f) < 1e-9) }
    // the marks are the knee's and above, on the upper part; the drive part is hatched
    let marks = c.marks(run: 200)
    #expect(marks.first == 15 && marks.allSatisfy { $0 >= 15 })
    #expect(app.arcMarks(run: 200).allSatisfy { $0.f >= kf - 1e-9 })
    // the slider at its foot plans the floor; the knob sits at the foot
    app.slide(.arc, to: 0, phase: .up)
    try app.tick(1.0 / 60)
    #expect(abs(try #require(app.release) - c.min) < 1e-9 && app.arcPlace < 1e-9)
    // the slider at the knee is no drive; just under it is
    app.slide(.arc, to: kf + 1e-6, phase: .up)
    try app.tick(1.0 / 60)
    #expect(!app.isDrive && app.arcTitle.hasPrefix("ARC "))
    app.slide(.arc, to: kf * 0.9, phase: .up)
    try app.tick(1.0 / 60)
    #expect(app.isDrive)
    // VoiceOver's steps go through the engine (never under the floor)
    for _ in 0..<5 { try app.stepPlan(.arc, by: -1) }
    #expect(abs(try #require(app.release) - c.min) < 1e-9)
    try app.stepPlan(.arc, by: 1)
    #expect(try #require(app.release) > c.min)
  }

  @Test func atFourMetresTheFloorIsHigherAndAtEightThereIsNoDrive() throws {
    let four = try at(4)
    let c4 = try #require(four.arcControl)
    #expect(c4.min > 9 && c4.min < 15)
    #expect(four.driveFraction > 0 && four.driveFraction < 0.1)
    let eight = try at(8)
    let c8 = try #require(eight.arcControl)
    // the floor is the knee: nothing under it is offered, the track straight as before
    #expect(c8.min == 15 && c8.driveKnee == nil && eight.driveFraction == 0 && !eight.isDrive)
    #expect(abs(c8.fraction(90) - 0.5) < 1e-12)
    #expect(eight.arcTitle.hasPrefix("ARC "))
    #expect(PlanScale.caption(.arc, kubb: false, drive: eight.isDrive) == "HIGHER DROPS STEEPER. LOWER DRIVES HARDER.")
  }

  /// The range is the engine's whenever it is drawn: moving the circle with the plate open
  /// moves the floor, and the board is drawn again for it.
  @Test func theRangeFollowsTheCircleWithThePlateOpen() throws {
    let app = try at(1)
    try app.tapPlate(.arc)
    #expect(app.openPlate == .arc)
    let near = try #require(app.arcControl).min
    let r = app.revision
    // a far base kubb: the floor goes up to the knee
    try app.reviewStand(short: 8)
    #expect(try #require(app.arcControl).min == 15 && near < 3)
    #expect(app.revision > r)
    #expect(app.openPlate == .arc && app.driveFraction == 0)
  }

  /// A close drive leaves the hand level (engine 3.2's short hand: a level baton with zero
  /// turn through 1.1 m; it stood upright before) and does not turn end over end: the spin
  /// drawing (Spin.swift) never ghosts it.
  @Test func aCloseDriveDoesNotFlip() throws {
    for floor in [false, true] {
      let app = try at(1)
      if floor {
        app.slide(.arc, to: 0, phase: .up)
        // the side view's peek goes before the meter takes a swing
        for _ in 0..<90 { try app.tick(1.0 / 60) }
      }
      #expect(app.isDrive)
      let back = ((app.dial.powerHi ?? 100) + (app.dial.powerLo ?? 80)) / 2
      let rail = app.railAt
      try swing(app, back: back)
      #expect(app.playing, "released")
      // the header keeps its count of field kubbs while the throw plays
      #expect(app.railAt == rail)
      var first: Piece?
      var frames = 0
      for _ in 0..<40 where app.playing {
        try app.tick(1.0 / 60)
        guard let b = app.scene.items.first(where: { $0.kind == "baton" && $0.z > 0.1 }) else { continue }
        first = first ?? b
        frames += 1
        #expect(app.scene.spins?[b.id] == nil, "no spin drawn (\(floor ? "floor" : "default"))")
      }
      #expect(frames > 3)
      let b = try #require(first)
      // its long axis within 25 degrees of level as it leaves the hand (the web's > 65
      // degrees from upright)
      let up = 1 - 2 * (b.qx * b.qx + b.qy * b.qy)
      #expect(acos(max(-1, min(1, up))) * 180 / .pi > 65, "level at release")
    }
  }

  /// The coach after a drive that fell SHORT leads with A DRIVE NEEDS MORE POWER.; a SLOW
  /// flick wins; a throw that is no drive is not coached for being short.
  @Test func aDriveThatFallsShortIsCoached() throws {
    #expect(Coach.line(thrown: 9, slow: false, short: true, stage: .rest)?.lead == "A DRIVE NEEDS MORE POWER.")
    #expect(Coach.line(thrown: 9, slow: true, short: true, stage: .rest)?.lead == "SLOW FLICK. FLICK FASTER.")
    #expect(Coach.line(thrown: 9, slow: false, short: false, stage: .rest) == nil)
    #expect(Coach.shortDrive(power: "SHORT", drive: true) && !Coach.shortDrive(power: "SHORT", drive: false))
    for drive in [true, false] {
      let app = try at(drive ? 1 : 8)
      #expect(app.isDrive == drive)
      let lo = try #require(app.dial.powerLo)
      try swing(app, back: lo - 30)
      for _ in 0..<2000 where app.result == nil { try app.tick(1.0 / 60) }
      #expect(app.result?.verdicts?.power == "SHORT")
      #expect(app.coachShort == drive)
    }
  }

  /// The coach judges the throw that was made, not the one the engine has ready behind it:
  /// the release's answer already carries the next throw's aim, whose default at 4 m is a
  /// drive again.
  @Test func theCoachReadsTheThrowThatWasMadeNotTheNextOne() throws {
    let app = try at(4)
    #expect(app.isDrive)
    app.slide(.arc, to: 0.6, phase: .up)
    try app.tapPlate(nil)
    for _ in 0..<120 { try app.tick(1.0 / 60) }
    #expect(!app.isDrive)
    let lo = try #require(app.dial.powerLo)
    try swing(app, back: lo - 30)
    for _ in 0..<2000 where app.result == nil { try app.tick(1.0 / 60) }
    #expect(app.result?.verdicts?.power == "SHORT")
    #expect(!app.coachShort)
  }

  /// The meter at a drive: the power band far round, short of the overpowered zone, so the
  /// red starts at the engine's mark, never over the band (the web's drive.test.mjs).
  @Test func theMeterAtADriveKeepsItsBandClearOfTheOverpoweredZone() throws {
    for (d, floor) in [(4.0, false), (4.0, true), (1.5, true)] {
      let app = try at(d)
      if floor {
        app.slide(.arc, to: 0, phase: .up)
        try app.tick(1.0 / 60)
      }
      let lo = try #require(app.dial.powerLo), hi = try #require(app.dial.powerHi)
      let tag = "\(d) m\(floor ? " at the floor" : "")"
      // engine 1.10.0's band at 4 m starts at about 118 (the ground's relief and the
      // measured aim tables); it is the engine's number, never the app's
      #expect(lo >= 115 && hi <= 150, "\(tag): \(lo) to \(hi)")
      #expect(hi < app.dial.overDeg, "\(tag): the zone starts past the band")
    }
  }

  /// A thrown kubb has no drive: its range starts at the knee and its words are its own.
  @Test func aThrownKubbHasNoDrive() throws {
    let app = try PitchSession(appVersion: "test")
    try app.restore(fixture("inkast"), save: nil)
    app.dismissHandoff()
    #expect(app.throwsKubb)
    #expect(try #require(app.arcControl).min >= 15)
    #expect(app.driveFraction == 0 && !app.isDrive && app.arcTitle.hasPrefix("ARC "))
    #expect(PlanScale.caption(.arc, kubb: true) == "HIGHER DROPS STEEPER. LOWER SKIDS IN.")
  }
}

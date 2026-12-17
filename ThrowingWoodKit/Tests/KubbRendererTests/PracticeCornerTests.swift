import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// Practice's corner row (the web's startPractice tray and practiceDo): BATONS or KUBBS
/// through the engine's `setDrill`, RESET through its `reset`, each an op in the report's
/// trail; a press while a throw plays skips the throw, then is made.
@MainActor struct PracticeCornerTests {
  @Test func theInitialPitchAcceptsCornerButtonsWithoutRestartingPractice() throws {
    let app = try PitchSession(appVersion: "test")
    #expect(app.practicing && !app.drilling)
    try app.practiceDrill(true)
    #expect(app.drilling)
    try app.practiceReset()
    #expect(app.trail.actions.count == 2)
  }

  @Test func kubbsDrillsAndBatonsThrowBatons() throws {
    let app = try PitchSession(appVersion: "test")
    try app.practice()
    #expect(app.practicing)
    #expect(!app.drilling)
    try app.practiceDrill(true)
    #expect(app.drilling)
    // the pressed one again does nothing
    let ops = app.trail.actions.count
    try app.practiceDrill(true)
    #expect(app.trail.actions.count == ops)
    try app.practiceDrill(false)
    #expect(!app.drilling)
    #expect(
      app.trail.actions.map(\.description) == [
        #"{"type":"drill","on":true}"#, #"{"type":"drill","on":false}"#,
      ])
  }

  @Test func resetSetsThePitchUpAgain() throws {
    let app = try PitchSession(appVersion: "test")
    try app.practice()
    try app.practiceReset()
    #expect(app.practicing && app.canAim)
    #expect(app.trail.actions.map(\.description) == [#"{"type":"reset"}"#])
  }

  /// RESET or KUBBS pressed after THROW, while the ring drops: the throw under way is let
  /// down, so no later tap throws on the changed pitch.
  @Test func aPressLetsDownTheThrowUnderWay() throws {
    let app = try PitchSession(appVersion: "test")
    try app.practice()
    let contact = try #require(app.beginMeterInput())
    #expect(app.isMeterContact(contact))
    try app.practiceDrill(true)
    #expect(!app.isMeterContact(contact))
    #expect(try !app.applyTimedThrow(back: 60, stop: 20, contact: contact))
    let again = try #require(app.beginMeterInput())
    try app.practiceReset()
    #expect(!app.isMeterContact(again))
  }

  /// RESET pressed while a throw plays: the throw is skipped to its end, then the pitch
  /// is set up again (the web's whilePlaying), never dropped.
  @Test func aPressWhileAThrowPlaysSkipsIt() async throws {
    let app = try PitchSession(appVersion: "test")
    try app.practice()
    let d = app.dial
    let back = try #require(d.powerLo.flatMap { lo in d.powerHi.map { (lo + $0) / 2 } })
    let stop = try #require(d.releaseLo.flatMap { lo in d.releaseHi.map { (lo + $0) / 2 } })
    var a = -5.0
    var angles = [0.0, a]
    while a > -back { a = max(-back, a - 400 / 60); angles.append(a) }
    while a < stop { a = min(stop, a + 2400 / 60); angles.append(a) }
    for a in angles {
      app.sample(CGPoint(x: sin(a * .pi / 180), y: cos(a * .pi / 180)))
      try app.tick(1.0 / 60)
    }
    app.sample(nil)
    for _ in 0..<120 where !app.playing { try app.tick(1.0 / 60) }
    try #require(app.playing)
    try app.practiceReset()
    #expect(!app.playing)
    try await Task.sleep(for: .milliseconds(50))
    #expect(app.trail.actions.last?.description == #"{"type":"reset"}"#)
    #expect(app.result == nil)
    #expect(app.practicing && app.canAim)
  }
}

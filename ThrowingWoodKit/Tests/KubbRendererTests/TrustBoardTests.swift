import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// An engine for a fixture's snapshot: the one it was made on (`PitchSession.engineOf`;
/// the fixtures are matches kept before engine 1.5, so the carried 1.4).
@MainActor func fixtureEngine(_ snapshot: String) throws -> Engine {
  try Engine(minor: PitchSession.engineOf(snapshot), appVersion: "test")
}

/// What engine 1.5.0 changes on the board and for a kept match (docs/ONLINE.md "A match you
/// do not have to trust", docs/MATCH.md): the blind throw to go sealed at the release, the
/// out-of-step words, and a kept match restored on the engine that made it.
@MainActor struct TrustBoardTests {
  private func armPoints(_ d: DialState) throws -> [CGPoint] {
    let dt = 1.0 / 60
    let back = try #require(d.powerLo.flatMap { lo in d.powerHi.map { (lo + $0) / 2 } })
    let stop = try #require(d.releaseLo.flatMap { lo in d.releaseHi.map { (lo + $0) / 2 } })
    var a = -5.0
    var angles = [0.0, a]
    while a > -back {
      a = max(-back, a - 400 * dt)
      angles.append(a)
    }
    while a < stop {
      a = min(stop, a + 2400 * dt)
      angles.append(a)
    }
    return angles.map { a in CGPoint(x: sin(a * .pi / 180), y: cos(a * .pi / 180)) }
  }

  /// The web's words (its src/ui/out-of-step.js), in the app's casing; what was refused is
  /// kept for the diagnostics only.
  @Test func theOutOfStepWordsAreTheWebs() {
    #expect(TrustWords.title == "Out of step")
    #expect(TrustWords.line(host: false) == "This match is out of step. Wait for the host, or leave the pitch.")
    #expect(
      TrustWords.line(host: true)
        == "This match is out of step. You can take a player off this pitch, start a new match, or leave.")
    #expect([TrustWords.wait, TrustWords.leave, TrustWords.newMatch] == ["WAIT", "LEAVE THE PITCH", "NEW MATCH"])
    #expect(TrustWords.takeOff("Bold Birch") == "TAKE OFF BOLD BIRCH")
    #expect(TrustWords.status == "THIS MATCH IS OUT OF STEP.")
    #expect(TrustWords.takeOffLabel("Bold Birch") == "Take Bold Birch off this pitch")
    #expect(TrustWords.takeOffQuestion == "Take off this pitch?")
    #expect(
      TrustWords.takeOffDetail("Bold Birch")
        == "Bold Birch leaves this pitch and cannot join it again. Anyone else can still join with the link.")
    #expect(TrustWords.kickedTitle == "Taken off this pitch")
    #expect(TrustWords.hostOnlyDuringMatch == "Only the host changes the pitch during a match.")
    let refused = OutOfStep(kind: .refused, from: "M_B", why: "a throw for the other side", refused: "sender", seq: 3)
    #expect(refused.diagnostic == "out of step: refused refused=sender why=a throw for the other side seq=3")
  }

  /// A kept match is restored on the engine that made it. A snapshot names its engine
  /// (1.5 on); one that names none was made by 1.4 or older, which this build no longer
  /// carries: an old match, refused before anything changes (docs/ENGINES.md).
  @Test func aKeptMatchPlaysOnTheEngineThatMadeIt() throws {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/solo/advantage", withExtension: "json"))
    var object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    object["engine"] = nil
    let old = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    #expect(PitchSession.engineOf(old) == "1.4")
    let app = try PitchSession(appVersion: "test")
    #expect(throws: OldMatch(engine: "1.4")) { try app.restore(old, save: nil) }
    #expect(app.need == nil)
    // the newest refuses it too, saying which engine to restore it on
    let newest = try Engine(appVersion: "test")
    #expect(throws: EngineError.self) { _ = try newest.call("restore", json: old) }
    // a match started now is on the newest and names it
    try app.startSolo(name: "Mighty Maple", selections: app.options.withoutTogo, save: nil)
    #expect(app.engine.minor == Engine.newest)
    let snap = try app.engine.call("snapshot")
    #expect(PitchSession.engineOf(snap) == Engine.newest)
    let again = try PitchSession(appVersion: "test")
    try again.restore(snap, save: nil)
    #expect(again.engine.minor == Engine.newest)
  }
}

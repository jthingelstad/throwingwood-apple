import CoreGraphics
import Foundation
import Testing

@testable import KubbRenderer

/// The TV's match against the computer takes the remote's first throw (2026-12-04: the
/// match sat on "Turn 1 · baton 1 of 1", its throw to go, and no swipe threw).
@MainActor struct CouchSoloFirstThrowTests {
  /// A solo match on the TV, set out as TVPlay sets it (the hand-off a cue, the player's
  /// side view at the TV's size), accepts its first throw from the remote's three clicks:
  /// THROW, POWER in the stripes, RELEASE on the solid mark.
  @Test func aCouchSoloTakesTheFirstThrowFromTheClicks() throws {
    let s = try PitchSession(appVersion: "test")
    s.handoffCues = true
    try s.startCouchSolo(name: "Mighty Maple", scene: "day", level: "club", throw: nil)
    let size = CGSize(width: 1920, height: 1080)
    let safe = ScreenInsets(top: 60, left: 80, bottom: 60, right: 80)
    for _ in 0..<60 {
      s.sideView(size: size, safe: safe)
      try s.tick(1.0 / 60)
    }
    #expect(s.need?.kind == "togo", "the match opens on the throw to go")
    #expect(s.canAim && s.handoff == nil, "and it is the player's to throw")

    let d = s.dial
    let back = ((d.powerLo ?? 100) + (d.powerHi ?? 100)) / 2
    let mid = ((d.releaseLo ?? 60) + (d.releaseHi ?? 60)) / 2
    let t = 10.0
    var stroke = TimedThrow(descentAt: t)
    let power = t + TimedThrow.descentAt(back: back)
    #expect(!stroke.late(at: power))
    guard case .swing(let b0) = stroke.powerTap(at: power) else {
      Issue.record("POWER in the stripes swings")
      return
    }
    #expect(abs(b0 - back) < 1e-9)
    guard case .thrown(let b, let stop) = stroke.release(at: power + (mid + back) / stroke.sweep) else {
      Issue.record("the click in the band throws")
      return
    }
    let id = try #require(s.beginMeterInput())
    #expect(try s.applyTimedThrow(back: b, stop: stop, contact: id))
    #expect(s.playing, "the baton is in the air")
  }
}

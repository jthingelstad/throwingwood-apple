import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch

#if DEBUG
  extension SoloReplay {
    /// The review pictures' kept match (MATCH_REVIEW replay, replayend; Debug only): a short
    /// match against the bots made here, the person's throws on the dial until the
    /// computer's first turn, then RESIGN, kept in a save of its own and read back finished.
    public static func reviewMatch(appVersion: String) throws -> FinishedSoloMatch {
      let dir = URL.temporaryDirectory.appending(path: "review-replay-" + UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: dir) }
      let save = MatchSave(file: dir.appending(path: "solo-match.json"))
      let app = try PitchSession(appVersion: appVersion)
      try app.startSolo(name: "Brave Birch", selections: app.options.defaults.merging(["togo": "off"]) { $1 }, save: save)
      for _ in 0..<20000 {
        app.dismissHandoff()
        if app.need?.kind == "throw", app.need?.cpu == true, !app.playing, !app.raiseShowing { break }
        if app.playing {
          try app.skipPlayback()
        } else if app.canAim, app.need?.cpu != true {
          for p in armPoints(app.dial) {
            app.sample(p)
            try app.tick(1.0 / 60)
          }
          app.sample(nil)
          try app.tick(1.0 / 60)
        } else {
          try app.tick(0.05)
        }
      }
      try app.resign()
      for _ in 0..<100_000 where app.inFlight || app.need?.kind != "over" { try app.tick(1.0 / 60) }
      guard let match = save.finishedMatch() else { throw PitchError("review match") }
      return match
    }

    /// A swing back to the middle of the power band and through to the middle of the release.
    private static func armPoints(_ d: DialState) -> [CGPoint] {
      let dt = 1.0 / 60
      let back = ((d.powerLo ?? 80) + (d.powerHi ?? 100)) / 2
      let stop = ((d.releaseLo ?? -10) + (d.releaseHi ?? 10)) / 2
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
  }
#endif

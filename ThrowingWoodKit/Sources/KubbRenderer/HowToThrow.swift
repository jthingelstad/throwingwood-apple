import KubbPitch
import CoreGraphics
import Foundation

/// HOW TO THROW (the web's src/ui/howto.js, web 3.1): the one throw, the timed
/// backswing, in four short steps (throw, power, release, aim if you like), the touch
/// words. The picture is the game's own: the heads-up bar and the idle ghost of the
/// gesture (ThrowGhost.swift), drawn on a patch of the pitch's green with the player's
/// bands when a match has them. Each step plays its part of the ghost's timeline
/// (`window`); the last plays it all. So when the throw's display changes, this picture
/// changes with it.
public enum HowToThrow {
  public enum Part: String, Sendable { case `throw`, power, tap, all }

  public struct Step: Sendable, Equatable {
    public let title: String
    public let text: String
    public let part: Part
  }

  public static var title: String { gameText("How to throw") }
  public static var steps: [Step] {
    [
      Step(title: gameText("Throw"), text: gameText("Tap THROW. The ring drops on its own."), part: .throw),
      Step(title: gameText("Power"), text: gameText("Tap again in the stripes. Lower throws farther."), part: .power),
      Step(title: gameText("Release"), text: gameText("Tap again on the solid mark."), part: .tap),
      Step(
        title: gameText("Aim if you like"),
        text:
          gameText("Tap the pitch to move the target, or drag it. Tap ARC or TILT to change the throw. Drag two fingers to step along your line. Or just throw: the target starts on a good spot."),
        part: .all),
    ]
  }
  public static func count(_ i: Int) -> String { gameText("\(i + 1) OF \(steps.count)") }
  public static var next: String { gameText("NEXT") }
  public static var play: String { gameText("PLAY") }
  public static var back: String { gameText("BACK") }
  public static var close: String { gameText("CLOSE") }

  /// The bands the picture shows when there is no match yet (the Standard throw at about
  /// 8 m, the web's HOWTO_BANDS); a match's own replace them.
  public static func dial(_ d: DialState? = nil) -> DialState {
    DialState(
      phase: "idle", arm: 0, crank: 0, back: 0, deadDeg: 0, overDeg: 0, powerLo: d?.powerLo ?? 100,
      powerHi: d?.powerHi ?? 116, releaseLo: d?.releaseLo ?? 52, releaseHi: d?.releaseHi ?? 66, lastBack: nil,
      lastStop: nil, crossings: nil, prompt: nil)
  }

  /// s: a step's last frame holds this long before it plays again.
  public static let hold = 0.6

  /// The part of the ghost's timeline a step plays, in seconds (the web's ghostWindow), at
  /// a throw level's sweep and descent.
  public static func window(
    _ part: Part, _ d: DialState, sweep: Double = TimedThrow.tune.sweep,
    descent: Double = TimedThrow.descent(for: nil), tune g: ThrowHud.GhostTune = ThrowHud.ghostTune
  ) -> ClosedRange<Double> {
    let T = ThrowHud.ghostTimes(d, sweep: sweep, descent: descent, tune: g)
    switch part {
    case .throw: return 0...(T.thrown + 0.35)
    case .power: return (g.fadeIn - 0.1)...(T.power + 0.15)
    // from just before the swing to the tap's ring: the knob at rest on the mark after it
    // would hide the mark
    case .tap: return (T.power - 0.2)...(T.release + 0.45)
    // the whole throw, to the tap's ring fading (the rest after it draws nothing)
    case .all: return 0...(T.release + g.after + 0.3)
    }
  }

  /// The stills: THROW's press, the ring in the stripes, and the tap at the mark. The
  /// final step has its own still of the aim circle.
  public static func stillTime(
    _ part: Part, _ d: DialState, sweep: Double = TimedThrow.tune.sweep,
    descent: Double = TimedThrow.descent(for: nil)
  ) -> Double {
    let T = ThrowHud.ghostTimes(d, sweep: sweep, descent: descent)
    switch part {
    case .throw: return T.thrown - 0.05
    case .power: return T.power - 0.01
    case .tap: return T.release - 0.01
    case .all: return 0
    }
  }

  /// The ghost's time for a step `t` s after it opened (the web's ghostTime): the last
  /// step loops the whole gesture; the others play their span, hold, and start again.
  public static func time(
    _ part: Part, _ t: Double, _ d: DialState, sweep: Double = TimedThrow.tune.sweep,
    descent: Double = TimedThrow.descent(for: nil)
  ) -> Double {
    let w = window(part, d, sweep: sweep, descent: descent)
    let span = w.upperBound - w.lowerBound
    if part == .all { return w.lowerBound + t.truncatingRemainder(dividingBy: span) }
    let u = t.truncatingRemainder(dividingBy: span + hold)
    return min(w.upperBound, w.lowerBound + u)
  }

  /// The pitch's green the picture stands on (the Park's, the engine's palette).
  public static var green: CGColor { ThrowHud.rgb(UInt32(GroundColors(.grass).pitch)) }

  /// The fingertip's distance outside the bar in the picture (the web's FINGER_BESIDE):
  /// nearer than over a match, so it stays inside the picture.
  public static let fingerBeside: CGFloat = 36
  public static var tune: ThrowHud.Tune {
    var t = ThrowHud.tune
    t.offset = fingerBeside
    return t
  }

  /// The game's bar fitted to a picture of `size` (the web's howtoGeometry): its rail fills
  /// the height less `pad`, its knob `edge` from the right edge (the iPhone has no Throw
  /// side), its words toward the middle and the fingertip outside it.
  public static func geometry(_ size: CGSize, _ d: DialState, pad: CGFloat = 14, edge: CGFloat = 62)
    -> LinearMeter
  {
    // the web's howtoGeometry: the bar keeps its own widths and words; only its height
    // is fitted, so the rail runs from pad to pad, its knob `edge` from the right
    // the rail's span grows in step with the box's height past a fixed part: two probes
    // give the height whose rail fills the picture
    func span(_ h: CGFloat) -> CGFloat {
      let e = ThrowHud.railEnds(LinearMeter(box: CGRect(x: 0, y: 0, width: 72, height: h), side: .right), d)
      return e.bottom - e.top
    }
    let a = span(400), b = span(800)
    let per = max(0.01, (b - a) / 400)
    let h = 400 + (size.height - 2 * pad - a) / per
    let sized = LinearMeter(box: CGRect(x: 0, y: 0, width: 72, height: h), side: .right)
    let top = ThrowHud.railEnds(sized, d).top
    return LinearMeter(
      box: CGRect(x: size.width - edge - sized.knobX, y: pad - top, width: 72, height: h), side: .right)
  }
}

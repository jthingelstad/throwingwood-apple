import KubbPitch
import CoreGraphics
import Foundation

// The idle hint as a ghost of the one throw (the web's ghostAt and drawThrowGhost, web 3.1):
// THROW is pressed, the ring drops on its own, the POWER tap catches it in the stripes,
// it swings forward and the RELEASE tap lands on the solid mark; then rests and loops. It
// only draws: the next press takes it away. Where the THROW button shows, the button is
// pressed instead of a fingertip drawn (`drawGhost(finger: false)`). Under Reduce Motion
// it is one still picture, the ring in the stripes.

extension ThrowHud {
  /// The ghost's timeline, in seconds, and how strongly it draws.
  public struct GhostTune: Sendable {
    public var fadeIn = 0.45  // the fingertip comes down
    public var press = 0.2  // a tap's press
    public var after = 1.0  // the tap's ring, the bar still
    public var rest = 0.9  // quiet before it loops
    public var alpha: CGFloat = 0.6  // the ghost display, of the real one
    public var ring: CGFloat = 18  // the tap ring's first radius
    public var ringGrow: CGFloat = 26
    public var tipDown: CGFloat = 21  // the fingertip's radius pressed
    public var tipUp: CGFloat = 24  // and lifted
    public var skin: UInt32 = 0xf4e4d4
  }

  public static let ghostTune = GhostTune()

  /// One step of the ghost, and its words (the game's own labels).
  public enum GhostStep: String, Sendable {
    case `throw`, power, tap, done

    public var words: String? {
      switch self {
      case .throw: gameText("THROW")
      case .power: gameText("POWER")
      case .tap: gameText("RELEASE")
      case .done: nil
      }
    }
  }

  /// One frame of the ghost: the knob's arm, how far back it is, the step, how visible
  /// the fingertip is (0...1), whether it is pressed, the tap ring's progress (0...1) and
  /// the whole ghost's alpha.
  public struct GhostFrame: Equatable, Sendable {
    public var arm: Double
    public var back: Double
    public var step: GhostStep
    public var finger: Double
    public var down: Bool
    public var tap: Double
    public var alpha: Double
  }

  /// The backswing the ghost shows: the power band's middle.
  public static func ghostBack(_ d: DialState) -> Double { ((d.powerLo ?? 90) + (d.powerHi ?? 110)) / 2 }
  /// Where the ghost taps: the release band's middle.
  public static func ghostRelease(_ d: DialState) -> Double { ((d.releaseLo ?? 50) + (d.releaseHi ?? 70)) / 2 }

  /// The ghost's moments, seconds: THROW's tap ends, POWER's tap, the RELEASE tap, the end.
  public struct GhostTimes: Equatable, Sendable {
    public var thrown, power, release, length: Double
  }

  public static func ghostTimes(
    _ d: DialState, sweep: Double = TimedThrow.tune.sweep, descent: Double = TimedThrow.descent(for: nil),
    tune t: GhostTune = ghostTune
  ) -> GhostTimes {
    let thrown = t.fadeIn + t.press
    let power = thrown + TimedThrow.descentAt(back: ghostBack(d), descent: descent)
    let release = power + (ghostBack(d) + ghostRelease(d)) / sweep
    return GhostTimes(thrown: thrown, power: power, release: release, length: release + t.after + t.rest)
  }

  /// The loop's length for the dial `d`'s bands.
  public static func ghostLength(
    _ d: DialState, sweep: Double = TimedThrow.tune.sweep, descent: Double = TimedThrow.descent(for: nil),
    tune t: GhostTune = ghostTune
  ) -> Double {
    ghostTimes(d, sweep: sweep, descent: descent, tune: t).length
  }

  /// The ghost at `time` s into its loop (it loops by itself).
  public static func ghostAt(
    _ time: Double, _ d: DialState, sweep: Double = TimedThrow.tune.sweep,
    descent: Double = TimedThrow.descent(for: nil), reduced: Bool = false, tune t: GhostTune = ghostTune
  ) -> GhostFrame {
    let back = ghostBack(d), rel = ghostRelease(d)
    func frame(
      _ arm: Double, _ step: GhostStep, _ finger: Double, _ down: Bool, _ tap: Double = 0, _ alpha: Double = 1
    ) -> GhostFrame {
      GhostFrame(
        arm: arm, back: step == .tap || step == .done ? back : max(0, -arm), step: step, finger: finger,
        down: down, tap: tap, alpha: alpha)
    }
    if reduced { return frame(-back, .power, 1, true) }
    let T = ghostTimes(d, sweep: sweep, descent: descent, tune: t)
    var u = time.truncatingRemainder(dividingBy: T.length)
    if u < 0 { u += T.length }
    if u < t.fadeIn { return frame(0, .throw, u / t.fadeIn, false) }
    if u < T.thrown { return frame(0, .throw, 1, true) }
    if u < T.power {
      let a = min(TimedThrow.tune.maxBack, descent * max(0, u - T.thrown))
      return frame(-a, .power, 1, u - T.thrown < 0.1)
    }
    if u < T.release {
      let v = u - T.power
      return frame(-back + sweep * v, .tap, 1, v < 0.12, v < 0.4 ? v / 0.4 : 0)
    }
    let v = u - T.release
    if v < t.after { return frame(rel, .done, max(0, 1 - v / t.after), v < 0.15, v / t.after) }
    return frame(rel, .done, 0, false, 0, max(0, 1 - (v - t.after) / 0.3))
  }

  /// The dial the ghost display shows for frame `f`, with the real dial's bands.
  public static func ghostDial(_ d: DialState, _ f: GhostFrame) -> DialState {
    DialState(
      phase: f.step == .tap || f.step == .done ? "swinging" : "winding", arm: f.arm, crank: f.arm, back: f.back,
      deadDeg: 0, overDeg: 0, powerLo: d.powerLo, powerHi: d.powerHi, releaseLo: d.releaseLo,
      releaseHi: d.releaseHi, lastBack: nil, lastStop: nil, crossings: nil, prompt: f.step.words)
  }

  /// Where the fingertip is: beside the bar, `offset` away on the press's side, following
  /// the ring down to the power tap and staying there (the release's tap is anywhere).
  public static func ghostFinger(_ g: LinearMeter, _ f: GhostFrame, tune t: Tune = tune) -> CGPoint {
    CGPoint(
      x: g.knobX - beside(g.side, tune: t), y: g.y(arm: f.step == .throw || f.step == .power ? f.arm : -f.back))
  }

  /// Draws the ghost's marks (the display at `ghostTune.alpha`, the fingertip, the tap
  /// ring); the words are the app's, from `ghostDial(...).prompt`.
  public static func drawGhost(
    _ ctx: CGContext, _ g: LinearMeter, _ d: DialState, _ f: GhostFrame, alpha: CGFloat = 1, mono: Bool = false,
    finger: Bool = true, tune t: Tune = tune, ghost gt: GhostTune = ghostTune
  ) {
    let a = alpha * CGFloat(f.alpha)
    guard a > 0 else { return }
    draw(ctx, g, ghostDial(d, f), alpha: a * gt.alpha, mono: mono, tune: t)
    guard finger else { return }
    let p = ghostFinger(g, f, tune: t)
    ctx.saveGState()
    if f.tap > 0 {
      let r = gt.ring + gt.ringGrow * CGFloat(f.tap)
      ctx.setAlpha(a * CGFloat(1 - f.tap) * 0.9)
      ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
      ctx.setLineWidth(3)
      ctx.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    }
    if f.finger > 0 {
      let r = f.down ? gt.tipDown : gt.tipUp
      let tip = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
      ctx.setAlpha(a * CGFloat(f.finger) * (mono ? 1 : 0.8))
      ctx.setFillColor(mono ? CGColor(gray: 1, alpha: 1) : rgb(gt.skin))
      ctx.fillEllipse(in: tip)
      ctx.setAlpha(a * CGFloat(f.finger) * 0.8)
      ctx.setStrokeColor(CGColor(gray: 0, alpha: 1))
      ctx.setLineWidth(2)
      ctx.strokeEllipse(in: tip)
    }
    ctx.restoreGState()
  }
}

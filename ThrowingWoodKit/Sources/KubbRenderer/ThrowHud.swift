import KubbPitch
import CoreGraphics
import Foundation

/// The timed throw as a heads-up display (the owner, 2026-12-04, of the heavy bar: "Think
/// more like a heads up display, something that's kind of transparent and light that
/// appears when you start pulling down"). The web's render/throw-hud.js: the linear
/// meter's geometry (`LinearMeter`, its arm-to-y scale), so the pull, the sweep and the
/// tap read as the bar's, but drawn as light marks over the pitch: a thin rail, the power
/// band as a few light stripes, the release band as one marigold mark, a small knob and a
/// home tick. It appears beside where the pull starts (`summon`, `offset` toward the
/// screen's middle so the finger never hides it), stays through the swing, holds the tap's
/// arm `hold` s and fades out by `fadeEnd` s.
///
/// Pure Core Graphics, so the Vision Pro and TV apps may use it too. The words beside the
/// knob are the app's to draw (fonts live there), laid out by `wordsLayout`. Black & White (`mono`):
/// every mark black or white, nothing see-through.
public enum ThrowHud {
  /// The web's hudTune (2026-12-04, web PR 240 at bd93041), its px as points.
  public struct Tune: Sendable {
    public var rail: CGFloat = 6  // the rail's width
    public var band: CGFloat = 28  // the bands' width, centred on the rail
    public var knob: CGFloat = 14  // the knob's radius
    /// From the finger to the rail, toward the screen's middle (the owner, 2026-12-04:
    /// "It's good but it appears right under your finger. I imagine it being wider so
    /// your finger doesn't hide it.").
    public var offset: CGFloat = 64
    public var railAlpha: CGFloat = 0.45
    public var stripeAlpha: CGFloat = 0.7
    /// Past the knob's edge on each side, the power band's two end marks (web PR 242): a
    /// narrow band (4 degrees at 8 m on the Standard throw, a few points) still shows round
    /// the knob pulled into it; the knob is also a ring while pulling, so the stripes show
    /// through it.
    public var wing: CGFloat = 7
    public var shadowAlpha: CGFloat = 0.35  // the soft shadow under every mark
    public var shadowBlur: CGFloat = 4
    public var release: UInt32 = 0xffd23f  // the solid mark: the game's go colour, marigold
    public var text: CGFloat = 19  // the words' size
    public var textMin: CGFloat = 13  // two lines are never smaller than this
    public var textGap: CGFloat = 10  // from the band's edge to the words
    public var textEdge: CGFloat = 8  // the words keep this far from the screen's edge
    public var lineHeight: CGFloat = 1.15  // of the words' size, for two lines
    public var pad: CGFloat = 8  // the summoned bar's box keeps this far inside the safe area
    /// s the tap's arm is held, the end of the fade, and how long the last words stay
    /// (the web's drawTimedMeter: 1200 ms, 1600 ms, 3000 ms).
    public var hold: Double = 1.2
    public var fadeEnd: Double = 1.6
    public var words: Double = 3
    /// The words at the foot while aiming, until the device has thrown `hintThrows` times
    /// (the web's drawSummonHint), `footLift` pt over the safe bottom, `footIn` in from
    /// the safe right.
    public var hintThrows = 3
    public var footLift: CGFloat = 24
    public var footIn: CGFloat = 14
    /// Another's throw (the computer's, another player's) on the same marks, faded (the
    /// web's drawHudMeter with st.faded, 1.26.0).
    public var watchAlpha: CGFloat = 0.55
    public init() {}
  }
  public static let tune = Tune()

  /// The THROW button's words while the throw waits (the web's hint, web 3.1.15).
  public static var summonWords: String { gameText("THROW") }
  /// Beside the knob while another throws, on the thrower's team colour.
  public static var watchWords: String { gameText("WATCH") }

  /// The THROW button (the web's hint in the throw tray, web 3.1.15; Jamie, 2026-12-14:
  /// "I think the throw button should do it"): a press is THROW, then POWER, then RELEASE.
  /// The 1.0 design has no throw tray, so the button stands at the foot of the meter's
  /// side, where the throwing thumb lands (the ARC and TILT column is at the other edge,
  /// `Tray.uprightEdge`), its foot level with the column's; the bar's home is over it, so
  /// a finger on the button never covers the bar.
  public struct Button: Sendable {
    public var width: CGFloat = 140
    public var height: CGFloat = 48  // every pressable thing 48 pt on a phone
    public var edge: CGFloat = 10  // in from the safe edge (Tray.edge)
    public var foot: CGFloat = 8  // over the safe bottom (Tray.foot)
    public var gap: CGFloat = 10  // from the bar's box to the button
    public init() {}
  }
  public static let button = Button()

  /// The THROW button's frame on this screen, at the meter's side.
  public static func throwButton(size: CGSize, safe: ScreenInsets, side: MeterSide = .right, button b: Button = button)
    -> CGRect
  {
    let x = side == .left ? safe.left + b.edge : size.width - safe.right - b.edge - b.width
    return CGRect(x: x, y: size.height - safe.bottom - b.foot - b.height, width: b.width, height: b.height)
  }

  /// The bar at its home (the web's L.dial): the linear meter's box for this screen at
  /// `side`, its foot over the THROW button. Where the throw is shown: the player's own
  /// while the ring runs, another's throw faded, and the idle ghost.
  public static func home(size: CGSize, safe: ScreenInsets, side: MeterSide = .right, button b: Button = button)
    -> LinearMeter
  {
    var box = baseBox(size: size, safe: safe, side: side)
    let floor = throwButton(size: size, safe: safe, side: side, button: b).minY - b.gap
    if box.maxY > floor {
      // up over the button, the top kept under what stands over the meter
      let ceiling =
        WideLayout.isWide(size)
        ? safe.top + WideLayout.edge
        : WideLayout.uprightMinimap(size: size, safe: safe).maxY + 10
      let top = max(ceiling, floor - box.height)
      box = CGRect(x: box.minX, y: top, width: box.width, height: max(0, floor - top))
    }
    return LinearMeter(box: box, side: side)
  }

  /// The bar summoned by a pull from `p` (the web's summonBar and barAt): the linear
  /// meter's box for this screen (or, where it has no room, one as tall as the safe height
  /// allows), at the press's side of the screen, moved so its home is level with the press
  /// and `offset` beside it toward the middle (a press on the right half: the bar to the
  /// finger's left), kept on the screen.
  public static func summon(at p: CGPoint, size: CGSize, safe: ScreenInsets, tune t: Tune = tune) -> LinearMeter {
    let side: MeterSide = p.x > size.width / 2 ? .right : .left
    let box = baseBox(size: size, safe: safe, side: side)
    let g = LinearMeter(box: box, side: side)
    var dx = p.x + beside(side, tune: t) - g.knobX
    var dy = p.y - g.yHome
    dx = max(safe.left + t.pad - box.minX, min(size.width - safe.right - t.pad - box.maxX, dx))
    dy = max(safe.top + t.pad - box.minY, min(size.height - safe.bottom - t.pad - box.maxY, dy))
    return LinearMeter(box: box.offsetBy(dx: dx, dy: dy), side: side)
  }

  /// The bar's box before it is moved: the linear meter's where it fits, else its width
  /// and as much of `heightMax` as the safe height leaves.
  static func baseBox(size: CGSize, safe: ScreenInsets, side: MeterSide) -> CGRect {
    if let m = LinearMeter.layout(
      size: size, safeTop: safe.top, safeBottom: safe.bottom, safeLeft: safe.left, safeRight: safe.right, side: side)
    {
      return m.box
    }
    let lt = LinearMeter.tune
    let w = max(lt.widthMin, min(lt.widthMax, size.width * lt.widthShare))
    let h = max(0, min(lt.heightMax, size.height - safe.top - safe.bottom - 2 * lt.margin))
    let x = side == .left ? safe.left + lt.margin : size.width - safe.right - lt.margin - w
    return CGRect(x: x, y: size.height - safe.bottom - lt.margin - h, width: w, height: h)
  }

  /// The rail's ends: past the release band at the top, past the power band (or the
  /// pull, if further) at the foot.
  public static func railEnds(_ g: LinearMeter, _ d: DialState) -> (top: CGFloat, bottom: CGFloat) {
    let top = g.y(arm: min(180, (d.releaseHi ?? 90) + 50))
    let bottom = g.y(arm: -min(180, max(d.powerHi ?? 120, d.back) + 20))
    return (top, bottom)
  }

  /// From the finger to the rail for a bar summoned at `side`: toward the middle.
  public static func beside(_ side: MeterSide, tune t: Tune = tune) -> CGFloat {
    side == .right ? -t.offset : t.offset
  }

  /// The words beside the knob, laid out (the web's drawThrowHud): one line toward the
  /// screen's middle, away from the finger; where that side has no room, the other side;
  /// where neither has, two lines (the prompt over the distance) on the roomier side,
  /// smaller if they must be (never under `textMin`). `measure(text, size)` is the width
  /// of the words at a size, in the app's font. Each row's point is where it ends
  /// (`right`) or starts, at its middle height.
  public struct Words: Equatable, Sendable {
    public var rows: [String]
    public var points: [CGPoint]
    public var size: CGFloat
    public var right: Bool
  }

  public static func wordsLayout(
    _ g: LinearMeter, _ d: DialState, lines: [String], width: CGFloat, tune t: Tune = tune,
    measure: (String, CGFloat) -> CGFloat
  ) -> Words? {
    let lines = lines.filter { !$0.isEmpty }
    guard !lines.isEmpty else { return nil }
    let x = g.knobX
    let gap = t.band + t.textGap
    let roomL = x - gap - t.textEdge
    let roomR = width - t.textEdge - (x + gap)
    var size = t.text
    let joined = lines.joined(separator: " · ")
    let one = measure(joined, size)
    let wantLeft = g.tabDirection < 0
    var left: Bool
    var rows: [String]
    if (wantLeft ? roomL : roomR) >= one {
      left = wantLeft
      rows = [joined]
    } else if max(roomL, roomR) >= one {
      left = roomL >= one
      rows = [joined]
    } else {
      left = roomL > roomR
      rows = lines
      let widest = rows.map { measure($0, size) }.max() ?? 0
      let room = max(roomL, roomR)
      if widest > room { size = max(t.textMin, (size * room / widest).rounded(.down)) }
    }
    let ends = railEnds(g, d)
    let mid = max(ends.top + 10, min(ends.bottom - 10, g.y(arm: d.arm)))
    let tx = left ? x - gap : x + gap
    let lh = size * t.lineHeight
    let points = rows.indices.map { i in
      CGPoint(x: tx, y: mid + (CGFloat(i) - CGFloat(rows.count - 1) / 2) * lh)
    }
    return Words(rows: rows, points: points, size: size, right: left)
  }

  /// The display's alpha `since` s after the tap (or the let-down): whole while the arm is
  /// held, then fading to nothing at `fadeEnd`.
  public static func fade(since: Double, tune t: Tune = tune) -> CGFloat {
    since < t.hold ? 1 : CGFloat(max(0, (t.fadeEnd - since) / (t.fadeEnd - t.hold)))
  }

  /// Draws the marks (everything but the words) for the dial `d` on the bar `g`.
  public static func draw(
    _ ctx: CGContext, _ g: LinearMeter, _ d: DialState, alpha: CGFloat = 1, mono: Bool = false, tune t: Tune = tune
  ) {
    let x = g.knobX
    let ends = railEnds(g, d)
    let white = CGColor(gray: 1, alpha: 1)
    let black = CGColor(gray: 0, alpha: 1)
    ctx.saveGState()
    ctx.setLineCap(.round)
    func soft(_ draw: () -> Void) {
      ctx.saveGState()
      if !mono {
        ctx.setShadow(offset: CGSize(width: 0, height: 1), blur: t.shadowBlur, color: CGColor(gray: 0, alpha: t.shadowAlpha))
      }
      draw()
      ctx.restoreGState()
    }
    func line(_ a: CGPoint, _ b: CGPoint, _ c: CGColor, _ w: CGFloat, _ a2: CGFloat) {
      ctx.setAlpha(alpha * a2)
      ctx.setStrokeColor(c)
      ctx.setLineWidth(w)
      ctx.beginPath()
      ctx.move(to: a)
      ctx.addLine(to: b)
      ctx.strokePath()
    }
    // the rail
    soft { line(CGPoint(x: x, y: ends.top), CGPoint(x: x, y: ends.bottom), white, t.rail, mono ? 1 : t.railAlpha) }
    if mono {
      // a black edge each side, so the white rail reads on white snow too
      for dx in [-t.rail / 2 - 0.5, t.rail / 2 + 0.5] {
        line(CGPoint(x: x + dx, y: ends.top), CGPoint(x: x + dx, y: ends.bottom), black, 1, 1)
      }
    }
    // home: a short cross tick where the pull starts
    line(CGPoint(x: x - t.band / 2, y: g.yHome), CGPoint(x: x + t.band / 2, y: g.yHome), white, 2, mono ? 1 : 0.8)
    // the power band: light stripes across the rail, whole once the pull reaches it
    if let lo = d.powerLo, let hi = d.powerHi {
      let y1 = g.y(arm: -lo), y2 = g.y(arm: -hi)
      let reached = d.back >= lo
      let n = max(2, Int((abs(y2 - y1) / 5).rounded()))
      let wing = t.knob + t.wing
      soft {
        for i in 0...n {
          let y = y1 + (y2 - y1) * CGFloat(i) / CGFloat(n)
          // the two ends reach past the knob, the stripes between them the band's width
          let w = i == 0 || i == n ? wing : t.band / 2
          line(
            CGPoint(x: x - w, y: y), CGPoint(x: x + w, y: y), white, 2,
            mono || reached ? 1 : t.stripeAlpha)
        }
      }
    }
    // the release band: one solid mark
    if let lo = d.releaseLo, let hi = d.releaseHi {
      let y1 = g.y(arm: lo), y2 = g.y(arm: hi)
      let w = t.band + 2
      let r = CGRect(x: x - w / 2, y: min(y1, y2), width: w, height: abs(y2 - y1))
      let path = CGPath(roundedRect: r, cornerWidth: min(3, r.height / 2), cornerHeight: min(3, r.height / 2), transform: nil)
      soft {
        ctx.setAlpha(alpha)
        ctx.setFillColor(mono ? white : rgb(t.release))
        ctx.addPath(path)
        ctx.fillPath()
      }
      if mono {
        ctx.setAlpha(alpha)
        ctx.setStrokeColor(black)
        ctx.setLineWidth(1.5)
        ctx.addPath(path)
        ctx.strokePath()
      }
    }
    // how far it was pulled, once it swings: a small notch on the rail
    if d.phase == "swinging", d.back > 0 {
      let y = g.y(arm: -d.back)
      line(CGPoint(x: x - t.band / 2 - 3, y: y), CGPoint(x: x + t.band / 2 + 3, y: y), white, 2, mono ? 1 : 0.7)
    }
    // the knob: solid as it swings; a ring while it is pulled, so the power band under it
    // shows through
    let ky = g.y(arm: d.arm)
    let ring = d.phase != "swinging"
    func circle(_ r: CGFloat) -> CGRect { CGRect(x: x - r, y: ky - r, width: 2 * r, height: 2 * r) }
    soft {
      ctx.setAlpha(alpha * (mono ? 1 : 0.95))
      if ring {
        ctx.setStrokeColor(white)
        ctx.setLineWidth(4)
        ctx.strokeEllipse(in: circle(t.knob - 2))
      } else {
        ctx.setFillColor(white)
        ctx.fillEllipse(in: circle(t.knob))
      }
    }
    ctx.setAlpha(alpha)
    ctx.setStrokeColor(black)
    ctx.setLineWidth(mono ? 2 : 1.5)
    ctx.strokeEllipse(in: circle(t.knob))
    if ring {
      ctx.setLineWidth(1)
      ctx.strokeEllipse(in: circle(t.knob - 4))
    }
    ctx.restoreGState()
  }

  static func rgb(_ hex: UInt32) -> CGColor {
    CGColor(
      red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
      blue: CGFloat(hex & 0xff) / 255, alpha: 1)
  }
}

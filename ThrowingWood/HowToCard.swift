import KubbPitch
import KubbRenderer
import SwiftUI

/// HOW TO THROW (the web's src/ui/howto.js, web 3.0.15): the one throw in four short
/// steps on a card, "1 OF 4" over each step's title and words, beside a picture of the
/// game's own heads-up bar and the ghost of the gesture (`HowToThrow`), each step playing
/// its part. CLOSE (quiet), BACK and NEXT; the last step says DONE when returning to a menu. Any of them
/// closing goes back where the card was opened from.
struct HowToCard: View {
  let model: GameModel
  @State private var step = 0
  @State private var opened = Date()
  @Environment(\.screenGeometry) private var screen

  private var current: HowToThrow.Step { HowToThrow.steps[step] }
  private var last: Bool { step == HowToThrow.steps.count - 1 }

  private var nextTitle: String {
    guard last else { return HowToThrow.next }
    return model.howToReturn == .match ? HowToThrow.play : gameText("DONE")
  }

  var body: some View {
    CardScreen(width: screen.wide ? 600 : 400) {
      VStack(alignment: .leading, spacing: TW.rowGap) {
        Text(HowToThrow.title).cardTitle().accessibilityAddTraits(.isHeader)
        #if targetEnvironment(macCatalyst)
        Text(gameText("Drag or use arrows to aim. Click or press Space for each step. Move with W A S D, adjust arc with R / F and tilt or spin with Q / E. Esc opens the menu."))
          .font(bodyFont(16)).foregroundStyle(Color.woodInk).fixedSize(horizontal: false, vertical: true)
        #endif
        if screen.wide {
          HStack(alignment: .top, spacing: 20) { picture; words }
        } else {
          VStack(alignment: .leading, spacing: 14) {
            picture.frame(maxWidth: .infinity)
            words
          }
        }
      }
    } buttons: {
      ButtonRow {
        QuietButton(HowToThrow.close) { done() }.accessibilityIdentifier("howto-close")
      } trailing: {
        HStack(spacing: 12) {
          Button(HowToThrow.back) { go(step - 1) }
            .buttonStyle(WoodButton())
            .disabled(step == 0)
            .accessibilityIdentifier("howto-back")
          Button { go(step + 1) } label: { Text(nextTitle).frame(minWidth: 96).contentTransition(.identity) }
            .buttonStyle(WoodButton(accent: true))
            .accessibilityIdentifier("howto-next")
        }
      }
    }
  }

  private var words: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(HowToThrow.count(step)).labelStyle().foregroundStyle(Color.woodMuted)
        .accessibilityIdentifier("howto-count")
      Text(current.title).font(displayFont(26, relativeTo: .title2)).foregroundStyle(Color.woodInk)
        .accessibilityIdentifier("howto-title")
      Text(current.text).font(bodyFont(17)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var picture: some View {
    // Leave room for the heading, the pinned buttons and the card's margins.
    let available = screen.size.height - screen.safe.top - screen.safe.bottom
    let height = screen.wide ? min(260, max(140, available - 194)) : 260
    return HowToPicture(
      part: current.part, opened: opened, dial: HowToThrow.dial(model.pitch?.dial), level: model.timedThrowLevel)
      .frame(width: 240, height: height)
      .accessibilityHidden(true)
      .accessibilityIdentifier("howto-picture")
  }

  private func go(_ n: Int) {
    if n >= HowToThrow.steps.count { return done() }
    step = max(0, n)
    opened = Date()
  }

  private func done() { model.screen = model.howToReturn }
}

/// The step's part of the ghost, looping: the pitch's green, the game's bar fitted to the
/// picture, the fingertip beside it and the bar's own words (HUD words, BoardView's).
/// Reduce Motion gives each step a still picture.
struct HowToPicture: View {
  let part: HowToThrow.Part
  let opened: Date
  let dial: DialState
  /// The throw level, for the sweep and the descent.
  let level: String
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    TimelineView(.animation(paused: reduced)) { tl in
      Canvas { ctx, size in
        let t = tl.date.timeIntervalSince(opened)
        ctx.withCGContext { cg in draw(cg, size: size, t: max(0, t)) }
      }
    }
  }

  private func draw(_ cg: CGContext, size: CGSize, t: Double) {
    cg.setFillColor(HowToThrow.green)
    cg.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size), cornerWidth: 10, cornerHeight: 10, transform: nil))
    cg.fillPath()
    if reduced && part == .all {
      let center = CGPoint(x: size.width / 2, y: size.height / 2)
      cg.setStrokeColor(UIColor.white.cgColor)
      cg.setLineWidth(3)
      cg.strokeEllipse(in: CGRect(x: center.x - 48, y: center.y - 24, width: 96, height: 48))
      cg.strokeLineSegments(between: [
        CGPoint(x: center.x - 16, y: center.y), CGPoint(x: center.x + 16, y: center.y),
        CGPoint(x: center.x, y: center.y - 12), CGPoint(x: center.x, y: center.y + 12),
      ])
      return
    }
    let bar = HowToThrow.geometry(size, dial)
    let sweep = TimedThrow.sweep(for: level), descent = TimedThrow.descent(for: level)
    let time =
      reduced
      ? HowToThrow.stillTime(part, dial, sweep: sweep, descent: descent)
      : HowToThrow.time(part, t, dial, sweep: sweep, descent: descent)
    let f = ThrowHud.ghostAt(time, dial, sweep: sweep, descent: descent)
    cg.saveGState()
    // the ghost's own fainter look is for over a match; here it is the picture
    ThrowHud.drawGhost(cg, bar, dial, f, alpha: 1 / ThrowHud.ghostTune.alpha, tune: HowToThrow.tune)
    UIGraphicsPushContext(cg)
    PracticeHUD(context: cg, size: size).hudWords(
      bar, ThrowHud.ghostDial(dial, f), lines: [f.step.words].compactMap { $0 }, width: size.width,
      alpha: CGFloat(f.alpha))
    UIGraphicsPopContext()
    cg.restoreGState()
  }
}

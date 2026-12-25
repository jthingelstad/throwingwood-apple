import KubbPitch
import KubbRenderer
import QuartzCore
import SwiftUI

/// What VoiceOver reads of the pitch's drawn controls, in the build list's order: after
/// the header, the prompt and the distance ("Wind back, 8 metres"), then the meter; after
/// the tray, the minimap as one image with a spoken summary (`MapReader`). The meter and
/// the minimap are drawn by BoardView (Core Graphics); these are invisible elements on
/// their frames, so the order is the screen's and nothing drawn is left unread.
struct MeterReader: View {
  /// `need`: the match's; nil on the practice pitch, where every throw is yours.
  let model: GameModel, pitch: PitchSession, need: MatchNeed?, playing: Bool
  /// The session's revision: SwiftUI compares a view's stored values to decide whether to
  /// run its body again, and the hand-off going (or a raise show ending) changes nothing
  /// else here (the same need, the same session), so without it the meter stayed out of
  /// VoiceOver for the first throw of every turn.
  let revision: Int
  @Environment(\.screenGeometry) private var screen

  var body: some View {
    // read, so that this runs again when only that turns
    let aims = model.aims
    let shown = (!playing || aims) && !pitch.playing && !pitch.raiseShowing && need?.aims != false && pitch.handoff == nil && !pitch.wideOn && need?.winner == nil
    ZStack(alignment: .topLeading) {
      Color.clear
      // a UI test's count of the batons thrown here: there through a throw too, so that a
      // count that is missing is never read as none
      if TimedThrowInput.tested {
        Color.clear.frame(width: 2, height: 2).accessibilityElement()
          .accessibilityLabel(String(model.batonsThrown)).accessibilityIdentifier("hand.thrown")
      }
      if shown {
        let meter = model.meter.layout(
          bounds: CGRect(origin: .zero, size: screen.size),
          safe: UIEdgeInsets(top: screen.safe.top, left: screen.safe.left, bottom: screen.safe.bottom, right: screen.safe.right))
        let watching = !pitch.canAim
        let linear = meter.linear != nil
        let prompt: String? = watching ? MeterWords.watch : timedWords(pitch.dial.prompt, linear: linear)
        let frames = Self.frames(meter)
        if let words = MeterWords.spokenPrompt(prompt, metres: watching ? nil : pitch.distance) {
          element(frames.prompt)
            .accessibilityLabel(words)
            .accessibilitySortPriority(2)
        }
        element(frames.meter)
          .accessibilityLabel(MeterWords.spokenMeter(watching: watching, hand: pitch.throwsHand))
          .accessibilitySortPriority(1)
        if !watching {
          // the THROW button BoardView draws (web 3.1.15): THROW, then POWER, then RELEASE
          let b = model.throwButton(
            size: screen.size,
            safe: ScreenInsets(
              top: screen.safe.top, left: screen.safe.left, bottom: screen.safe.bottom, right: screen.safe.right))
          Color.clear.frame(width: b.width, height: b.height)
            .offset(x: b.minX, y: b.minY)
            .accessibilityElement()
            .accessibilityLabel(MeterWords.spokenStep(model.throwStep))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("throw-button")
            .accessibilityAction { model.throwPress?(CACurrentMediaTime()) }
            // the pitch takes a finger to aim, which VoiceOver has not got
            .accessibilityAction(named: gameText("Aim left")) { aim(-1) }
            .accessibilityAction(named: gameText("Aim right")) { aim(1) }
            .accessibilitySortPriority(3)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .ignoresSafeArea()
    .allowsHitTesting(false)
    .accessibilityElement(children: .contain)
  }

  /// To the next kubb that way across the screen, as Page Up and Page Down.
  private func aim(_ step: Int) {
    guard model.throwStep == nil || model.throwStep == "throw" else { return }
    model.perform { try pitch.stepTarget(step, size: screen.size) }
    if let words = pitch.spokenAim { AccessibilityNotification.Announcement(words).post() }
  }

  private func element(_ f: CGRect) -> some View {
    Color.clear.frame(width: max(1, f.width), height: max(1, f.height))
      .offset(x: f.minX, y: f.minY)
      .accessibilityElement()
      .accessibilityAddTraits(.isStaticText)
  }

  /// The prompt's and the meter's frames, as BoardView draws them.
  static func frames(_ meter: MeterLayout) -> (prompt: CGRect, meter: CGRect) {
    switch meter {
    case .clock(let c):
      let p = CGRect(x: c.center.x - 90, y: c.center.y - c.radius - 38, width: 180, height: 36)
      let m = CGRect(x: c.center.x - c.radius, y: c.center.y - c.radius, width: 2 * c.radius, height: 2 * c.radius)
      return (p, m)
    case .linear(let l):
      return (l.tab, l.cover)
    }
  }
}

/// The minimap as one image with a spoken summary (PitchScene.mapSummary), on its frame.
struct MapReader: View {
  let model: GameModel, pitch: PitchSession, need: MatchNeed
  /// The session's revision, as MeterReader's: the hand-off going changes nothing else.
  let revision: Int
  @Environment(\.screenGeometry) private var screen

  var body: some View {
    ZStack(alignment: .topLeading) {
      Color.clear
      if need.aims, pitch.handoff == nil, !pitch.wideOn, need.winner == nil, !pitch.raiseShowing,
        let f = BoardView.minimapFrame(model: model, size: screen.size, safe: screen.safe)
      {
        Color.clear.frame(width: f.width, height: f.height)
          .offset(x: f.minX, y: f.minY)
          .accessibilityElement()
          .accessibilityAddTraits(.isImage)
          .accessibilityLabel(
            MeterWords.mapSummary(
              standing: need.standing, teams: SeatWords.shownTeams(need.teams, level: model.botLevel), metres: pitch.canAim ? pitch.distance : nil,
              kidLine: pitch.kidLineOut))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .ignoresSafeArea()
    .allowsHitTesting(false)
    .accessibilityElement(children: .contain)
  }
}

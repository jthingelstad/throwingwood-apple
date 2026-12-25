import KubbPitch
import KubbRenderer
import SwiftUI

/// The set-up tray (TrayLayout.swift, the 1.0 design's aim layout): ARC, TILT (SPIN for
/// a kubb) and STAND as three closed plates of one size, each a wood band with its value
/// over a small picture of its setting. A tap opens that one plate large (the other two
/// stay plates); ARC open shows the side view until it closes. The open plate's band, a
/// tap on its closed plate, or a tap outside closes it. Upright an open plate grows
/// upward in the column; on a wide screen it stands beside the column (or over it, in a
/// window too narrow), `WideLayout.Plan.open`.
///
/// VoiceOver reads the tray after the meter: Arc, Tilt, Stand with their values, each
/// adjustable a step at a time as the open sliders are, and a double tap opens Arc or
/// Tilt. STAND has no plate since the timed throw (two fingers walk the stance), so its
/// element has no picture.
struct TrayView: View {
  /// Runs a change, with its fault said where this board says them.
  let perform: @MainActor (() throws -> Void) -> Void
  let pitch: PitchSession, revision: Int
  /// The tray on this screen (TrayFrames), in whole-screen points.
  let tray: TrayFrames
  var grouped = true
  var wide: Bool { tray.wide }
  /// A press on a closed ARC or TILT plate (the web's tray.js bindSlide, web 3.1): past
  /// `slideSlop` along the control's way the plate opens and its control follows the
  /// finger, matched to the open track's length, until the finger lifts and the plate
  /// closes again; a tap still opens it.
  @State private var press: SlidePress?
  struct SlidePress: Equatable {
    var plate: TrayPlate
    /// Moved past the slop in any way: no longer a tap.
    var slid = false
    var on = false, opened = false
    var skip: CGFloat = 0, f0 = 0.0, span: CGFloat = 1, at = 0.0
  }
  /// pt along the control's way before a press on a closed plate slides it (SLIDE_SLOP).
  static let slideSlop: CGFloat = 8

  var body: some View {
    let frames = tray.plates(open: pitch.openPlate)
    let open = pitch.openPlate.flatMap { frames[$0] }
    ZStack(alignment: .topLeading) {
      Color.clear
      ForEach(TrayPlate.column, id: \.self) { p in
        // the plate a slide opened keeps its closed face, unseen and in the same place,
        // under the finger that holds the slide until it lifts (one view throughout, so
        // the press goes on)
        let hidden = p == pitch.openPlate
        if let f = hidden ? (press?.plate == p && press?.on == true ? tray.stack()[p] : nil) : frames[p] {
          closed(p, selected: false)
            .frame(width: f.width, height: f.height)
            #if targetEnvironment(macCatalyst)
            .modifier(PadPlan(arc: p == .arc))
            #endif
            .offset(x: f.minX, y: f.minY)
            .opacity(hidden ? 0 : 1)
            .accessibilityHidden(hidden)
            .accessibilitySortPriority(Double(3 - (TrayPlate.column.firstIndex(of: p) ?? 0)))
        }
      }
      // STAND has no plate (two fingers swiped across the pitch walk the stance):
      // VoiceOver keeps it as an adjustable element of its own
      if !frames.isEmpty {
        Color.clear
          .frame(width: 1, height: 1)
          .accessibilityElement()
          .accessibilityLabel(gameText("Stand"))
          .accessibilityValue(pitch.standValueText)
          .accessibilityHint(gameText("Swipe up or down to move along the line."))
          .accessibilityAdjustableAction { direction in
            let s = direction == .increment ? 1 : (direction == .decrement ? -1 : 0)
            guard s != 0 else { return }
            perform { try pitch.standStep(dx: Double(s) * StandPad.keyStep, dy: 0) }
          }
          .accessibilitySortPriority(0.5)
      }
      if let p = pitch.openPlate, let f = open {
        opened(p, f)
          // VoiceOver cannot tap outside: the open plate closes from its own actions
          .accessibilityAction(named: gameText("Close")) { tap(nil) }
          .frame(width: f.width, height: f.height, alignment: .bottom)
          .offset(x: f.minX, y: f.minY)
          .accessibilitySortPriority(4)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .modifier(TrayGroup(on: grouped))
  }

  /// VoiceOver's "Throw set-up" round the plates. It is as large as the screen, and what lies
  /// under it cannot be reached by VoiceOver or a test: a mode has buttons there and goes without.
  private struct TrayGroup: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
      if on {
        content.accessibilityElement(children: .contain).accessibilityLabel(gameText("Throw set-up"))
      } else {
        content
      }
    }
  }

  private func tap(_ p: TrayPlate?) { perform { try pitch.tapPlate(p) } }

  /// The closed plate's press: a tap opens it (or closes it, open), a slide along its way
  /// moves its control from where it is with no jump (the slop not counted) by the open
  /// track's length, the web's bindSlide, slideAlong and slideTo.
  private func slideGesture(_ p: TrayPlate) -> some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .global)
      .onChanged { v in
        var s = press?.plate == p ? press! : SlidePress(plate: p)
        let dx = v.translation.width, dy = v.translation.height
        let along = p == .arc ? -dy : dx
        if !s.on {
          if hypot(dx, dy) >= Self.slideSlop { s.slid = true }
          guard abs(along) >= Self.slideSlop, pitch.canAim else {
            press = s
            return
          }
          if pitch.openPlate != p {
            tap(p)
            s.opened = true
          }
          s.skip = along > 0 ? Self.slideSlop : -Self.slideSlop
          s.f0 = p == .arc ? pitch.arcPlace : pitch.sidePlace
          s.span = slideSpan(p)
          s.on = true
          s.at = s.f0
          perform { pitch.slide(p == .arc ? .arc : .side, to: s.f0, phase: .down) }
        }
        s.at = PlanScale.slideTo(from: s.f0, along: Double(along - s.skip), span: Double(s.span))
        press = s
        let at = s.at
        perform { pitch.slide(p == .arc ? .arc : .side, to: at, phase: .move) }
      }
      .onEnded { _ in
        let s = press
        press = nil
        guard let s, s.plate == p else { return tap(pitch.openPlate == p ? nil : p) }
        if s.on {
          perform { pitch.slide(p == .arc ? .arc : .side, to: s.at, phase: .up) }
          if s.opened, pitch.openPlate == p { tap(nil) }
        } else if !s.slid {
          tap(pitch.openPlate == p ? nil : p)
        }
      }
  }

  /// The open control's track length for plate `p` (ArcSlider's and SideSlider's runs).
  private func slideSpan(_ p: TrayPlate) -> CGFloat {
    guard let f = tray.plates(open: p)[p] else { return 1 }
    return p == .arc ? Tray.body(f.height) - 2 * ArcSlider.inset : f.width - 2 * SideSlider.inset
  }

  // MARK: Closed

  @ViewBuilder private func closed(_ p: TrayPlate, selected: Bool) -> some View {
    if tray.row {
      dressed(p, selected: selected) { lookPlate(p) }
    } else {
      dressed(p, selected: selected) { woodPlate(p, selected: selected) }
    }
  }

  /// A closed plate in the throw tray (the web's .plate, the GTray board): its word over
  /// its value, light on its own dark ground (SceneSkin.lookPlate: the tray has none since
  /// 3.1), a 2 pt light outline, no picture.
  private func lookPlate(_ p: TrayPlate) -> some View {
    let parts = title(p).split(separator: " ", maxSplits: 1).map(String.init)
    return VStack(spacing: 1) {
      Text(parts.first ?? "").font(bodyFont(11, .bold)).tracking(0.66).lineLimit(1)
      Text(parts.count > 1 ? parts[1] : "").font(.custom("LondrinaSolid-Black", size: 19)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(.horizontal, p == .tilt ? 8 : 0) // leave room for the arrows beside <0.01R
    }
    .foregroundStyle(Color(skin.lookPlateInk))
    .frame(width: tray.plate.width, height: tray.plate.height)
    .background(Color(skin.lookPlate), in: RoundedRectangle(cornerRadius: 8))
    .overlay { SlideArrows(across: p != .arc, edge: 3).foregroundStyle(Color(skin.lookPlateInk)) }
    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(skin.lookPlateInk), lineWidth: 2))
    .contentShape(Rectangle())
    // the words are set at the web's size: Dynamic Type grows them only so far
    .dynamicTypeSize(.xSmall ... .large)
  }

  private func woodPlate(_ p: TrayPlate, selected: Bool) -> some View {
    let size = Tray.plate(wide: wide)
    return VStack(spacing: 0) {
      Text(title(p)).font(displayFont(17, relativeTo: .headline)).lineLimit(1).minimumScaleFactor(0.4)
        .foregroundStyle(selected ? Color.woodPaper : Color.woodInk)
        .padding(.top, TW.line).padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: Tray.band + TW.line)
        .background(selected ? Color.woodInk : Color.woodHeader)
      Rectangle().fill(Color.woodInk).frame(height: TW.line)
      Canvas { ctx, s in picture(p, ctx, s) }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .frame(width: size.width, height: size.height)
    .background(Color.woodBaton)
    .overlay { SlideArrows(across: p != .arc).foregroundStyle(Color.woodInk) }
    .clipShape(RoundedRectangle(cornerRadius: TW.controlRadius))
    .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(
      RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.woodDrop)
        .offset(x: TW.controlShadow, y: TW.controlShadow))
    .contentShape(Rectangle())
  }

  private func dressed(_ p: TrayPlate, selected: Bool, @ViewBuilder _ face: () -> some View) -> some View {
    face()
    .gesture(slideGesture(p))
    .accessibilityElement(children: .ignore)
    .accessibilityAction { tap(p) }
    .accessibilityShowsLargeContentViewer {
      Text(title(p))
    }
    .accessibilityLabel(spokenName(p))
    .accessibilityValue(spokenValue(p))
    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    .accessibilityHint(selected ? gameText("Closes it.") : gameText("Opens it large. Swipe up or down to adjust."))
    .accessibilityAdjustableAction { direction in
      let s = direction == .increment ? 1 : (direction == .decrement ? -1 : 0)
      guard s != 0 else { return }
      perform {
        switch p {
        case .arc: try pitch.stepPlan(.arc, by: s)
        case .tilt: try pitch.stepPlan(.side, by: s)
        case .stand: try pitch.standStep(dx: Double(s) * StandPad.keyStep, dy: 0)
        }
      }
    }
  }

  private func title(_ p: TrayPlate) -> String {
    switch p {
    case .arc: pitch.arcTitle
    case .tilt: PlanScale.sideLabel(pitch.sideStep ?? 0, kubb: pitch.throwsKubb)
    case .stand: gameText("STAND")
    }
  }
  private func spokenName(_ p: TrayPlate) -> String {
    switch p {
    case .arc: gameText("Arc")
    case .tilt: pitch.throwsKubb ? gameText("Spin") : gameText("Tilt")
    case .stand: gameText("Stand")
    }
  }
  private func spokenValue(_ p: TrayPlate) -> String {
    switch p {
    case .arc: PlanScale.arcValueText(loft: pitch.loft, drive: pitch.isDrive, name: "")
    case .tilt: PlanScale.sideAmountText(pitch.sideStep ?? 0, kubb: pitch.throwsKubb)
    case .stand: pitch.standValueText
    }
  }

  /// The plate's small picture of its setting (the design's: a dashed arc as high as the
  /// loft, the baton leaning by the tilt or a kubb turning by the spin, the throwing line
  /// with the thrower's ring where they stand).
  private func picture(_ p: TrayPlate, _ ctx: GraphicsContext, _ s: CGSize) {
    let ink = Color.woodInk
    let w = s.width, h = s.height
    switch p {
    case .arc where pitch.isDrive:
      // a drive (engine 0.16; the web's platePicture): from the hand, high at the left,
      // down into the kubb's face at the right, falling from the start when the loft is
      // under 0; nothing assumes the arc rises first. The web's 70 by 32 picture, scaled.
      let sx = w / 70, sy = h / 32
      let loft = min(7, max(-15, pitch.loft ?? 0))
      var path = Path()
      path.move(to: CGPoint(x: 6 * sx, y: 10 * sy))
      path.addQuadCurve(to: CGPoint(x: 60 * sx, y: 23 * sy), control: CGPoint(x: 35 * sx, y: (10 - loft * 0.9) * sy))
      ctx.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [5, 4]))
      let kubb = Path(roundedRect: CGRect(x: 60 * sx, y: 16 * sy, width: 6 * sx, height: 14 * sy), cornerRadius: 1)
      ctx.fill(kubb, with: .color(Color(skin.knob)))
      ctx.stroke(kubb, with: .color(ink), lineWidth: 2)
    case .arc:
      let loft = Double(pitch.arcDegrees ?? 30)
      let k = min(1, max(0.2, loft / 45))
      var path = Path()
      let y0 = h - 5
      path.move(to: CGPoint(x: 8, y: y0))
      path.addQuadCurve(to: CGPoint(x: w - 8, y: y0), control: CGPoint(x: w / 2, y: y0 - (h * 2 - 8) * k))
      ctx.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [5, 4]))
    case .tilt:
      let value = pitch.sideStep ?? 0
      if pitch.throwsKubb {
        // a kubb end on, an arrow round it the way it spins
        let r = CGRect(x: w / 2 - 6, y: h / 2 - 9, width: 12, height: 18)
        ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(Color(skin.knob)))
        ctx.stroke(Path(roundedRect: r, cornerRadius: 2), with: .color(ink), lineWidth: 2.5)
        if value != 0 {
          let right = value > 0
          var a = Path()
          let c = CGPoint(x: w / 2, y: h / 2)
          a.addArc(center: c, radius: 15, startAngle: .degrees(right ? 200 : -20), endAngle: .degrees(right ? 330 : -150), clockwise: !right)
          ctx.stroke(a, with: .color(ink), lineWidth: 2)
          let tip = CGPoint(x: c.x + (right ? 13 : -13), y: c.y - 7.5)
          var head = Path()
          head.move(to: CGPoint(x: tip.x + (right ? 4 : -4), y: tip.y + 1))
          head.addLine(to: CGPoint(x: tip.x - (right ? 3 : -3), y: tip.y - 3))
          head.addLine(to: CGPoint(x: tip.x - (right ? 1 : -1), y: tip.y + 5))
          head.closeSubpath()
          ctx.fill(head, with: .color(ink))
        }
      } else {
        for x in [w * 0.17, w * 0.83] {
          var l = Path()
          l.move(to: CGPoint(x: x - 5, y: h / 2))
          l.addLine(to: CGPoint(x: x + 5, y: h / 2))
          ctx.stroke(l, with: .color(ink), lineWidth: 2)
        }
        var c = ctx
        c.translateBy(x: w / 2, y: h / 2)
        c.rotate(by: .degrees(value))
        let r = CGRect(x: -4, y: -h / 2 + 4, width: 8, height: h - 8)
        c.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(Color(skin.knob)))
        c.stroke(Path(roundedRect: r, cornerRadius: 3), with: .color(ink), lineWidth: 2.5)
      }
    case .stand:
      let span = pitch.standSpan
      let f = span.fraction(x: pitch.standPoint.x, y: pitch.standPoint.y)
      let y = h * 0.62
      var line = Path()
      line.move(to: CGPoint(x: 6, y: y))
      line.addLine(to: CGPoint(x: w - 6, y: y))
      ctx.stroke(line, with: .color(ink), lineWidth: 3)
      let x = 10 + (w - 20) * min(1, max(0, f.fx))
      let ring = Path(ellipseIn: CGRect(x: x - 6, y: y - 6, width: 12, height: 12))
      ctx.fill(ring, with: .color(Color(skin.standRing)))
      ctx.stroke(ring, with: .color(ink), lineWidth: 3)
    }
  }

  // MARK: Open

  @ViewBuilder private func opened(_ p: TrayPlate, _ f: CGRect) -> some View {
    let body = Tray.body(f.height)
    let enabled = pitch.canAim
    let close = { tap(nil) }
    switch p {
    case .arc:
      ArcSlider(
        place: pitch.arcPlace, held: pitch.held == .arc ? pitch.heldFraction : nil,
        title: pitch.arcTitle,
        valueText: PlanScale.arcValueText(loft: pitch.loft, drive: pitch.isDrive, name: gameText("Arc ")),
        hint: PlanScale.arcHint(kubb: pitch.throwsKubb), drive: pitch.driveFraction,
        marks: pitch.arcMarks(run:),
        enabled: enabled,
        slide: { fr, phase in perform { pitch.slide(.arc, to: fr, phase: phase) } },
        step: { s in perform { try pitch.stepPlan(.arc, by: s) } },
        width: f.width, height: body, close: close)
    case .tilt:
      SideSlider(
        value: pitch.sideStep ?? 0, place: pitch.sidePlace, kubb: pitch.throwsKubb,
        held: pitch.held == .side ? pitch.heldFraction : nil, hint: pitch.sideHint, marks: pitch.sideMarks(run:),
        enabled: enabled,
        slide: { fr, phase in perform { pitch.slide(.side, to: fr, phase: phase) } },
        step: { s in perform { try pitch.stepPlan(.side, by: s) } },
        width: f.width, height: body, close: close)
    case .stand:
      StandPlate(
        span: pitch.standSpan, thrower: pitch.standPoint, held: pitch.standHeld, enabled: enabled,
        valueText: pitch.standValueText,
        stand: { fx, fy, phase in perform { pitch.stand(fx: fx, fy: fy, phase: phase) } },
        step: { dx, dy in perform { try pitch.standStep(dx: dx, dy: dy) } },
        width: f.width, height: body, close: close)
    }
  }
}

extension TrayView {
  init(model: GameModel, pitch: PitchSession, revision: Int, tray: TrayFrames) {
    self.init(perform: { model.perform($0) }, pitch: pitch, revision: revision, tray: tray)
  }
  /// The tray on this screen, in whole-screen points (TrayLayout.swift, MatchLook).
  @MainActor static func frames(
    size: CGSize, safe: ScreenInsets, side: MeterSide, headerBottom: CGFloat?, stripHeight: CGFloat?
  ) -> TrayFrames {
    if WideLayout.isWide(size) {
      // in the rail over the emote button's row (the web's railParts)
      return MatchLook.wide(size: size, safe: safe, side: side, stripHeight: stripHeight).plates
    }
    // the throw tray at the foot (the new look, web 3.1.8): ARC and TILT side by side
    return MatchLook.tall(size: size, safe: safe, side: side, headerBottom: headerBottom).plates
  }
}

/// The two small arrows on a closed ARC or TILT plate's edges that say which way it
/// slides (the web's .plate-toggle ::before and ::after): up and down for ARC, across
/// for TILT and SPIN, 8 by 4, faint.
private struct SlideArrows: View {
  let across: Bool
  /// pt in from the plate's edge (the web's 1 inside the look's 2 pt outline).
  var edge: CGFloat = TW.line + 2
  var body: some View {
    Canvas { ctx, size in
      let w: CGFloat = 8, h: CGFloat = 4, edge = self.edge
      var a = Path(), b = Path()
      if across {
        let y = size.height / 2
        a.move(to: CGPoint(x: edge, y: y))
        a.addLine(to: CGPoint(x: edge + h, y: y - w / 2))
        a.addLine(to: CGPoint(x: edge + h, y: y + w / 2))
        b.move(to: CGPoint(x: size.width - edge, y: y))
        b.addLine(to: CGPoint(x: size.width - edge - h, y: y - w / 2))
        b.addLine(to: CGPoint(x: size.width - edge - h, y: y + w / 2))
      } else {
        let x = size.width / 2
        a.move(to: CGPoint(x: x, y: edge))
        a.addLine(to: CGPoint(x: x - w / 2, y: edge + h))
        a.addLine(to: CGPoint(x: x + w / 2, y: edge + h))
        b.move(to: CGPoint(x: x, y: size.height - edge))
        b.addLine(to: CGPoint(x: x - w / 2, y: size.height - edge - h))
        b.addLine(to: CGPoint(x: x + w / 2, y: size.height - edge - h))
      }
      a.closeSubpath()
      b.closeSubpath()
      ctx.fill(a, with: .foreground)
      ctx.fill(b, with: .foreground)
    }
    .opacity(0.55)
    .allowsHitTesting(false)
  }
}

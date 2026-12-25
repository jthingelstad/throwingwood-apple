import KubbPitch
#if targetEnvironment(macCatalyst)
import GameController
import KubbRenderer
import SwiftUI

struct MacControls: ViewModifier {
  let model: GameModel
  @Environment(\.scenePhase) private var phase
  private var input: MacInput { model.mac }
  /// The controller is this view's: the lesson and the modes bind it to their own board.
  private var ordinary: Bool { phase == .active && model.modeLaunch == nil }

  func body(content: Content) -> some View {
    content
      .allowsHitTesting(!input.showControls)
      .accessibilityHidden(input.showControls)
      .overlay(alignment: .bottom) {
        // gone while the throw's verdict stands: they share the pitch's foot
        if input.usingPad && model.onPitch && model.macUnobstructed &&
            model.pitch?.canAim == true && model.pitch?.result == nil && model.throwStep == nil {
          HStack(spacing: 8) {
            Image(systemName: "dpad.left.filled")
            Text(input.planArc ? gameText("ARC") : model.pitch?.need?.setup?.projectile == "kubb" ? gameText("SPIN") : gameText("TILT"))
            Image(systemName: "dpad.right.filled")
            Divider().frame(height: 18)
            Image(systemName: input.controller.selectGlyph)
            Text(gameText("THROW"))
          }
          .font(bodyFont(14, .bold)).modifier(Plate(inset: 8))
          .padding(.bottom, 12)
          .allowsHitTesting(false)
        }
      }
      .overlay {
        if input.showControls { MacControlsCard(input: input) }
      }
      .onChange(of: phase, initial: true) { _, phase in
        if ordinary { input.controller.reclaim(model) }
        else if model.modeLaunch != nil { input.controller.stopRepeats() }
        else {
          input.controller.disconnect()
          input.timing = nil
        }
      }
      .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { _ in
        if ordinary { input.controller.connect(model) }
      }
      .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in
        if ordinary { input.controller.connect(model) }
      }
      // back from a lesson or a mode: at once, and again when its board has let go (the cover
      // closes after the launch has gone)
      .onChange(of: model.modeLaunch == nil) { _, _ in
        if ordinary { input.controller.reclaim(model) } else { input.controller.stopRepeats() }
      }
      .onReceive(NotificationCenter.default.publisher(for: .handLeftController)) { _ in
        if ordinary { input.controller.reclaim(model) }
      }
      .onDisappear { input.controller.disconnect() }
      .onKeyPress(.escape, phases: .down) { _ in
        guard model.canMacCommand(.back), !model.onPitch || input.showControls else { return .ignored }
        model.macCommand(.back)
        return .handled
      }
  }
}

private struct MacControlsCard: View {
  let input: MacInput
  @FocusState private var focused: Bool
  @State private var finished = false

  var body: some View {
    ZStack {
      Color.black.opacity(0.46).ignoresSafeArea()
      VStack(alignment: .leading, spacing: 16) {
        HStack {
          Text(gameText("Controls & timing")).cardTitle()
          Spacer()
          Button(gameText("DONE")) { input.showControls = false }.buttonStyle(WoodButton())
        }
        if let check = input.timing {
          timing(check)
            .task(id: check.start) {
              finished = false
              let tune = LatencyCheck.tune
              let end = check.markTime(tune.passes - 1) + tune.window + 0.05
              do { try await Task.sleep(for: .seconds(max(0, end - CACurrentMediaTime()))) } catch { return }
              finished = true
            }
        } else {
          Grid(alignment: .leading, horizontalSpacing: 32, verticalSpacing: 12) {
            GridRow {
              Text(gameText("ACTION"))
              Text(gameText("KEYBOARD & MOUSE"))
              Text(gameText("CONTROLLER"))
            }.labelStyle()
            Divider()
            keys(gameText("Throw"), gameText("Click, Space or Return"), gameText("Bottom button or right trigger"))
            keys(gameText("Aim"), gameText("Drag or arrows"), gameText("Left stick"))
            keys(gameText("Target"), gameText("Page Up / Page Down"), gameText("Left / right bumper"))
            keys(gameText("Stand"), "W A S D", gameText("Right stick"))
            keys(gameText("Arc"), "R / F", gameText("D-pad up, then left / right"))
            keys(gameText("Tilt or spin"), "Q / E", gameText("D-pad down, then left / right"))
            keys(gameText("View while watching"), "V", gameText("Top button"))
            keys(gameText("Menu / back"), gameText("Esc"), gameText("Start / right button"))
            keys(gameText("Skip or select"), gameText("Space or Return"), gameText("Bottom button"))
          }
          .font(bodyFont(16))
          Divider()
          Text(gameText("Press once for THROW, again for POWER, then once more for RELEASE."))
            .font(bodyFont(16, .bold))
          Text(gameText("Using an external display? Check its timing in the window or full screen."))
            .font(bodyFont(16))
          HStack(spacing: 16) {
            Button(gameText("CHECK TIMING")) { input.timingPress(at: CACurrentMediaTime()) }
              .buttonStyle(WoodButton(accent: true))
            Text(gameText("Space or \(input.controller.selectName)")).font(bodyFont(15))
            Spacer()
            if input.correction > 0 {
              Text("\(Int((input.correction * 1000).rounded())) ms").font(bodyFont(16))
              Button(gameText("RESET")) { input.correction = 0 }.buttonStyle(WoodButton())
            }
          }
        }
      }
      .frame(maxWidth: 760)
      .foregroundStyle(Color.woodInk)
      .modifier(Plate(inset: 24))
      .padding(24)
    }
    .focusable().focusEffectDisabled().focused($focused)
    .onAppear { focused = true }
    .onKeyPress(keys: [.space, .return], phases: [.down, .repeat]) { press in
      if press.phase == .down { input.timingPress(at: CACurrentMediaTime()) }
      return .handled
    }
    .onKeyPress(.escape, phases: .down) { _ in input.showControls = false; return .handled }
    .accessibilityAddTraits(.isModal)
  }

  private func keys(_ action: String, _ keyboard: String, _ pad: String) -> some View {
    GridRow {
      Text(action).font(bodyFont(16, .bold))
      Text(keyboard)
      Text(pad)
    }
  }

  @ViewBuilder private func timing(_ check: LatencyCheck) -> some View {
    TimelineView(.animation(paused: finished)) { _ in
      let now = CACurrentMediaTime()
      if check.done(at: now) {
        VStack(alignment: .leading, spacing: 16) {
          if let result = check.result {
            Text(gameText("Measured delay: \(Int((result.correction * 1000).rounded())) ms")).cardTitle(26)
            Text(gameText("Space or \(input.controller.selectName) saves the result. Esc cancels.")).font(bodyFont(16))
            if result.wide { Text(gameText("Timing varied. Try again with Game Mode on.")).font(bodyFont(16)) }
            Button(gameText("USE TIMING")) {
              input.correction = result.correction
              input.timing = nil
            }.buttonStyle(WoodButton(accent: true))
          } else {
            Text(gameText("Too few taps. Try to hit the mark on each pass.")).font(bodyFont(17))
          }
          Button(gameText("TRY AGAIN")) { input.timing = LatencyCheck(start: CACurrentMediaTime()) }.buttonStyle(WoodButton())
        }
      } else {
        HStack(spacing: 50) {
          let box = CGRect(x: 0, y: 0, width: LinearMeter.tune.widthMax, height: LinearMeter.tune.heightMax)
          Canvas { context, _ in
            let dial = LatencyCheck.dial(arm: check.arm(at: now) ?? LatencyCheck.tune.from)
            context.withCGContext { ThrowHud.draw($0, LinearMeter(box: box, side: .right), dial, alpha: 1) }
          }.frame(width: box.width, height: box.height)
          VStack(alignment: .leading, spacing: 16) {
            Text(gameText("Tap on the solid mark")).cardTitle(26)
            Text(gameText("Press Space, click TAP or use the bottom button on each of eight passes."))
              .font(bodyFont(17))
            Text(gameText("\(check.clicks) taps")).font(bodyFont(16, .bold))
            Button(gameText("TAP")) { input.timingPress(at: CACurrentMediaTime()) }
              .buttonStyle(WoodButton(accent: true))
          }
        }
      }
    }
  }
}
#endif

#if targetEnvironment(macCatalyst)
import GameController
import KubbRenderer
import SwiftUI

struct MacControls: ViewModifier {
  let model: GameModel
  @Environment(\.scenePhase) private var phase
  private var input: MacInput { model.mac }

  func body(content: Content) -> some View {
    content
      .allowsHitTesting(!input.showControls)
      .accessibilityHidden(input.showControls)
      .overlay(alignment: .bottom) {
        if input.usingPad && model.onPitch && model.macUnobstructed &&
            model.pitch?.canAim == true && model.throwStep == nil {
          HStack(spacing: 8) {
            Image(systemName: "dpad.left.filled")
            Text(input.planArc ? "ARC" : model.pitch?.need?.setup?.projectile == "kubb" ? "SPIN" : "TILT")
            Image(systemName: "dpad.right.filled")
            Divider().frame(height: 18)
            Image(systemName: input.controller.selectGlyph)
            Text("THROW")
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
        if phase == .active { input.controller.connect(model) }
        else {
          input.controller.disconnect()
          input.timing = nil
        }
      }
      .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { _ in
        if phase == .active { input.controller.connect(model) }
      }
      .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in
        if phase == .active { input.controller.connect(model) }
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
          Text("Controls & timing").cardTitle()
          Spacer()
          Button("DONE") { input.showControls = false }.buttonStyle(WoodButton())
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
              Text("ACTION")
              Text("KEYBOARD & MOUSE")
              Text("CONTROLLER")
            }.labelStyle()
            Divider()
            keys("Throw", "Click, Space or Return", "Bottom button or right trigger")
            keys("Aim", "Drag or arrows", "Left stick")
            keys("Target", "Page Up / Page Down", "Left / right bumper")
            keys("Stand", "W A S D", "Right stick")
            keys("Arc", "R / F", "D-pad up, then left / right")
            keys("Tilt or spin", "Q / E", "D-pad down, then left / right")
            keys("View while watching", "V", "Top button")
            keys("Menu / back", "Esc", "Start / right button")
            keys("Skip or select", "Space or Return", "Bottom button")
          }
          .font(bodyFont(16))
          Divider()
          Text("Press once for THROW, again for POWER, then once more for RELEASE.")
            .font(bodyFont(16, .bold))
          Text("Using an external display? Check its timing in the window or full screen.")
            .font(bodyFont(16))
          HStack(spacing: 16) {
            Button("CHECK TIMING") { input.timingPress(at: CACurrentMediaTime()) }
              .buttonStyle(WoodButton(accent: true))
            Text("Space or \(input.controller.selectName)").font(bodyFont(15))
            Spacer()
            if input.correction > 0 {
              Text("\(Int((input.correction * 1000).rounded())) ms").font(bodyFont(16))
              Button("RESET") { input.correction = 0 }.buttonStyle(WoodButton())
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
            Text("Measured delay: \(Int((result.correction * 1000).rounded())) ms").cardTitle(26)
            Text("Space or \(input.controller.selectName) saves the result. Esc cancels.").font(bodyFont(16))
            if result.wide { Text("Timing varied. Try again with Game Mode on.").font(bodyFont(16)) }
            Button("USE TIMING") {
              input.correction = result.correction
              input.timing = nil
            }.buttonStyle(WoodButton(accent: true))
          } else {
            Text("Too few taps. Try to hit the mark on each pass.").font(bodyFont(17))
          }
          Button("TRY AGAIN") { input.timing = LatencyCheck(start: CACurrentMediaTime()) }.buttonStyle(WoodButton())
        }
      } else {
        HStack(spacing: 50) {
          let box = CGRect(x: 0, y: 0, width: LinearMeter.tune.widthMax, height: LinearMeter.tune.heightMax)
          Canvas { context, _ in
            let dial = LatencyCheck.dial(arm: check.arm(at: now) ?? LatencyCheck.tune.from)
            context.withCGContext { ThrowHud.draw($0, LinearMeter(box: box, side: .right), dial, alpha: 1) }
          }.frame(width: box.width, height: box.height)
          VStack(alignment: .leading, spacing: 16) {
            Text("Tap on the solid mark").cardTitle(26)
            Text("Press Space, click TAP or use the bottom button on each of eight passes.")
              .font(bodyFont(17))
            Text("\(check.clicks) taps").font(bodyFont(16, .bold))
            Button("TAP") { input.timingPress(at: CACurrentMediaTime()) }
              .buttonStyle(WoodButton(accent: true))
          }
        }
      }
    }
  }
}
#endif

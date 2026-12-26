#if targetEnvironment(macCatalyst)
import GameController
import KubbPitch
import KubbRenderer
import SwiftUI

/// Buttons are edge triggered. Only directions repeat, with a neutral zone and a
/// slower cadence on cards. No frame polling or repeating timer while idle.
@MainActor final class MacController {
  enum Axis: Hashable { case aim, stand, plan }
  enum Action: Equatable {
    case select, trigger, back, menu, view, previous, next
    case move(Axis, Int, Int)
  }

  private weak var model: GameModel?
  private var controller: GCController?
  var selectName: String { controller?.extendedGamepad?.buttonA.localizedName ?? "A" }
  private var held: [Axis: Action] = [:]
  private var repeats: [Axis: Task<Void, Never>] = [:]

  /// The controllers there are; the smoke check has its own.
  var devices: () -> [GCController] = { GCController.controllers() }

  /// Sets every handler again, the same controller's too: a lesson or a mode has had them.
  func reclaim(_ model: GameModel) {
    disconnect()
    connect(model)
  }

  func connect(_ model: GameModel, devices: [GCController]? = nil) {
    self.model = model
    let devices = devices ?? self.devices()
    let device = devices.first { $0.extendedGamepad != nil }
    guard controller !== device else { return }
    disconnect()
    guard let device, let pad = device.extendedGamepad else { return }
    controller = device
    device.handlerQueue = .main

    func button(_ button: GCControllerButtonInput, _ action: Action) {
      button.pressedChangedHandler = { [weak self, weak device] _, _, pressed in
        guard pressed else { return }
        MainActor.assumeIsolated {
          guard let self, let device, self.controller === device else { return }
          let stamp = device.physicalInputProfile.lastEventTimestamp
          let now = CACurrentMediaTime()
          self.send(action, at: abs(stamp - now) < 1 ? stamp : now)
        }
      }
    }
    button(pad.buttonA, .select)
    button(pad.rightTrigger, .trigger)
    button(pad.buttonB, .back)
    button(pad.buttonMenu, .menu)
    button(pad.buttonY, .view)
    button(pad.leftShoulder, .previous)
    button(pad.rightShoulder, .next)

    func axis(_ input: GCControllerDirectionPad, _ axis: Axis) {
      input.valueChangedHandler = { [weak self, weak device] _, x, y in
        MainActor.assumeIsolated {
          guard let self, let device, self.controller === device else { return }
          self.move(axis, x: x, y: y)
        }
      }
    }
    axis(pad.leftThumbstick, .aim)
    axis(pad.rightThumbstick, .stand)
    axis(pad.dpad, .plan)
  }

  func stopRepeats() {
    for task in repeats.values { task.cancel() }
    repeats.removeAll()
    held.removeAll()
  }

  func disconnect() {
    stopRepeats()
    if let pad = controller?.extendedGamepad {
      for button in [pad.buttonA, pad.buttonB, pad.buttonMenu, pad.buttonY, pad.rightTrigger,
                     pad.leftShoulder, pad.rightShoulder] { button.pressedChangedHandler = nil }
      for axis in [pad.dpad, pad.leftThumbstick, pad.rightThumbstick] { axis.valueChangedHandler = nil }
    }
    controller = nil
    if model?.mac.usingPad == true { InputMarks.shared.use(nil) }
  }

  private func move(_ axis: Axis, x: Float, y: Float) {
    let dx = abs(x) < 0.35 ? 0 : x > 0 ? 1 : -1
    let dy = abs(y) < 0.35 ? 0 : y > 0 ? -1 : 1
    let action = Action.move(axis, dx, dy)
    guard held[axis] != action else { return }
    repeats.removeValue(forKey: axis)?.cancel()
    held[axis] = action
    guard dx != 0 || dy != 0 else { return }
    send(action, at: CACurrentMediaTime())
    let fast = model?.onPitch == true && axis != .plan
    repeats[axis] = Task { @MainActor [weak self] in
      do {
        try await Task.sleep(for: .milliseconds(fast ? 140 : 360))
        while let self, self.held[axis] == action, !Task.isCancelled {
          self.send(action, at: CACurrentMediaTime())
          try await Task.sleep(for: .milliseconds(fast ? 42 : 150))
        }
      } catch {}
    }
  }

  func send(_ action: Action, at time: TimeInterval) {
    guard let model, let window = model.mac.window, window.isKeyWindow,
          window.windowScene?.activationState == .foregroundActive,
          model.error == nil, model.notice == nil, model.update != .updateToKeepPlaying else { return }
    let input = model.mac
    InputMarks.shared.use(InputMarks.family(controller))
    if input.showControls {
      switch action {
      case .back, .menu: input.showControls = false
      case .trigger, .select: input.timingPress(at: time)
      default: break
      }
      return
    }
    if input.hasPresentation {
      // Leave native pickers, share sheets and alerts to UIKit.
      return
    }
    if action == .back || action == .menu {
      if model.emoteOpen { model.emoteOpen = false; return }
      model.macCommand(action == .menu && model.canMacCommand(.menu) ? .menu : .back)
      return
    }
    if model.onPitch, model.macUnobstructed, let board = input.board, board.pitch === model.pitch,
       board.pitch.need?.winner == nil {
      if board.pitch.handoff != nil {
        if action == .select { board.pitch.dismissHandoff(); model.refresh(); board.wake() }
        return
      }
      board.pad(action, at: time)
      return
    }
    switch action {
    case .select: input.activate()
    case .move(let axis, let x, let y) where axis != .stand:
      if !input.turnModes(dx: x, dy: y) { input.moveFocus(dx: x, dy: y) }
    case .next, .previous:
      guard model.screen == .home, model.macUnobstructed, !model.settingsOver, model.homePath.isEmpty,
        let index = model.homeTabs.firstIndex(of: model.shownTab) else { return }
      let tabs = model.homeTabs
      input.resetFocus()
      model.showTab(tabs[(index + (action == .next ? 1 : -1) + tabs.count) % tabs.count])
    default: break
    }
  }
}

extension MacInput {
  var targets: [MacButtonTarget] {
    buttons.allObjects.filter { $0.window === window && $0.scope == layers.last?.id && $0.available }
  }

  /// Focus the nearest button in the requested half-plane, preferring a common row
  /// or column. Use live window rectangles so resizing needs no second layout map.
  func moveFocus(dx: Int, dy: Int) {
    let choices = targets
    guard let current = focused, choices.contains(current) else { return takeFocus() }
    let from = current.rect
    func score(_ target: MacButtonTarget) -> CGFloat {
      let rect = target.rect
      let x = rect.midX - from.midX, y = rect.midY - from.midY
      let ahead = dx != 0 ? CGFloat(dx) * x : CGFloat(dy) * y
      guard ahead > 2 else { return .infinity }
      let across = dx != 0 ? abs(y) : abs(x)
      let room = dx != 0 ? (rect.height + from.height) / 2 : (rect.width + from.width) / 2
      return ahead + across * 0.5 + max(0, across - room) * 4
    }
    if let target = choices.min(by: { score($0) < score($1) }), score(target).isFinite { focus(target) }
  }

  /// One button chosen with the keyboard or a controller, and still there.
  var holds: Bool { focused.map { targets.contains($0) } ?? false }

  /// The screen's own first button: its go button, else the topmost.
  func takeFocus() {
    guard !holds else { return }
    let seen = targets.filter { $0.rect.intersects(window?.bounds ?? .zero) }.sorted { $0.before($1) }
    focus(seen.first { $0.leads } ?? seen.first)
  }

  /// Tab: the next button down the screen, round the end.
  func stepFocus(_ by: Int) {
    guard let focused, holds else { return takeFocus() }
    let all = targets.sorted { $0.before($1) }
    guard let at = all.firstIndex(of: focused) else { return }
    focus(all[(at + by + all.count) % all.count])
  }

  /// A screen has changed: the keys are heard again, and with a keyboard or a controller in
  /// use its first button has the focus.
  func settle() {
    settling?.cancel()
    settling = Task { @MainActor [weak self] in
      for wait in [60, 300, 600] {
        do { try await Task.sleep(for: .milliseconds(wait)) } catch { return }
        guard let self else { return }
        self.keys?.listen()
        if InputMarks.shared.kind != nil, !self.free(), self.keys?.typing != true { self.takeFocus() }
      }
    }
  }

  func focus(_ target: MacButtonTarget?) {
    resetFocus()
    focused = target
    target?.selected = true
    guard let target else { return }
    var parent = target.superview
    while let view = parent {
      if let scroll = view as? UIScrollView {
        scroll.scrollRectToVisible(target.convert(target.bounds, to: scroll), animated: !UIAccessibility.isReduceMotionEnabled)
      }
      parent = view.superview
    }
  }

  func activate() {
    guard let focused, targets.contains(focused) else {
      moveFocus(dx: 0, dy: 1)
      return
    }
    guard focused.rect.intersects(window?.bounds ?? .zero) else { return }
    focused.trigger?()
  }
}
#endif

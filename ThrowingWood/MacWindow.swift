#if targetEnvironment(macCatalyst)
import GameController
import KubbRenderer
import SwiftUI

/// One game scene. Persist Mac display coordinates (including negative display origins),
/// never the scaled iPad content bounds or the transient frame of a full-screen space.
@MainActor final class MacWindow {
  static let frameKey = "pitch.mac.window"
  private weak var scene: UIWindowScene?
  private var observer: NSKeyValueObservation?
  private var pending: Task<Void, Never>?
  private var ready = false

  static func usable(_ frame: CGRect) -> Bool {
    frame.width.isFinite && frame.height.isFinite && frame.origin.x.isFinite && frame.origin.y.isFinite
      && frame.width >= 400 && frame.height >= 300
  }

  func attach(_ scene: UIWindowScene) {
    guard scene !== self.scene else { return }
    self.scene = scene
    ready = false
    scene.sizeRestrictions?.allowsFullScreen = true
    observer = scene.observe(\.effectiveGeometry, options: [.new]) { [weak self] _, _ in
      Task { @MainActor in self?.scheduleSave() }
    }
    Task { @MainActor [weak self, weak scene] in
      guard let self, let scene, self.scene === scene else { return }
      if !scene.isFullScreen, let value = UserDefaults.standard.string(forKey: Self.frameKey) {
        let saved = NSCoder.cgRect(for: value)
        if Self.usable(saved) {
          // The scene's own default size lands a moment after the first request and undoes it:
          // asked for until it has held twice, two seconds at most. WindowServer accounts for
          // unavailable displays and the visible work area, so it may never hold.
          var held = 0
          for _ in 0..<10 where held < 2 {
            if scene.effectiveGeometry.systemFrame == saved {
              held += 1
            } else {
              held = 0
              scene.requestGeometryUpdate(.Mac(systemFrame: saved)) { _ in }
            }
            try? await Task.sleep(for: .milliseconds(200))
            guard self.scene === scene, !scene.isFullScreen else { break }
          }
        }
      }
      self.ready = true
    }
  }

  func scheduleSave() {
    pending?.cancel()
    guard ready, scene?.isFullScreen == false else { return }
    pending = Task { @MainActor [weak self] in
      do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
      self?.save()
    }
  }

  func save() {
    guard ready, let scene, !scene.isFullScreen, !scene.effectiveGeometry.isInteractivelyResizing else { return }
    let frame = scene.effectiveGeometry.systemFrame
    guard Self.usable(frame) else { return }
    let value = NSCoder.string(for: frame)
    if value != UserDefaults.standard.string(forKey: Self.frameKey) {
      UserDefaults.standard.set(value, forKey: Self.frameKey)
    }
  }
}

@MainActor @Observable final class MacInput {
  @ObservationIgnored weak var window: UIWindow?
  @ObservationIgnored weak var board: BoardView?
  @ObservationIgnored let placement = MacWindow()
  @ObservationIgnored let buttons = NSHashTable<MacButtonTarget>.weakObjects()
  @ObservationIgnored weak var focused: MacButtonTarget?
  @ObservationIgnored let controller = MacController()
  /// A controller was used last (the marks on the buttons are its own).
  var usingPad: Bool { InputMarks.shared.kind.map { $0 != .keys } ?? false }
  /// Hears the keyboard wherever no text field or pitch does.
  @ObservationIgnored weak var keys: MacSceneView.Host?
  /// Whether the pitch is open under the player's hands: no button takes the focus there.
  @ObservationIgnored var free: () -> Bool = { false }
  @ObservationIgnored var settling: Task<Void, Never>?
  var showControls = false {
    didSet {
      controller.stopRepeats()
      resetFocus()
      timing = nil
    }
  }
  var timing: LatencyCheck?
  var correction = min(LatencyCheck.tune.cap, max(0, UserDefaults.standard.double(forKey: "pitch.mac.latency"))) {
    didSet { UserDefaults.standard.set(correction, forKey: "pitch.mac.latency") }
  }
  func timingPress(at time: TimeInterval) {
    guard showControls else { return }
    if let check = timing {
      if !check.done(at: time) { timing?.click(at: time); return }
      if let result = check.result {
        correction = result.correction
        timing = nil
        return
      }
    }
    timing = LatencyCheck(start: time)
  }
  var layers: [(id: UUID, dismiss: () -> Void)] = [] { didSet { settle() } }
  var hasPresentation: Bool { window?.rootViewController?.presentedViewController != nil }
  /// The modes on Home (`ModeCarousel`): what Left and Right do there, and where it is.
  @ObservationIgnored var modes: (area: CGRect, turn: (Int) -> Void)?
  /// Left and Right change the mode while nothing has the focus or the modes have it.
  func turnModes(dx: Int, dy: Int) -> Bool {
    guard dx != 0, dy == 0, layers.isEmpty, let modes else { return false }
    if let focused, targets.contains(focused), !modes.area.contains(CGPoint(x: focused.rect.midX, y: focused.rect.midY)) { return false }
    modes.turn(dx)
    if !holds { focus(targets.first { $0.rect.width > 120 && modes.area.contains(CGPoint(x: $0.rect.midX, y: $0.rect.midY)) }) }
    return true
  }
  func resetFocus() {
    focused?.selected = false
    focused = nil
  }
}

struct MacSceneView: UIViewRepresentable {
  let model: GameModel
  func makeUIView(context: Context) -> Host {
    let host = Host()
    host.isUserInteractionEnabled = false
    host.model = model
    return host
  }
  func updateUIView(_ view: Host, context: Context) {}

  final class Host: UIView {
    weak var model: GameModel?
    override func didMoveToWindow() {
      super.didMoveToWindow()
      guard let model, let window, let scene = window.windowScene else { return }
      if model.mac.window !== window {
        let interaction = GCEventInteraction()
        interaction.handledEventTypes = .gamepad
        window.rootViewController?.view.addInteraction(interaction)
        // the mouse moved or pressed: no marks, no focus
        let hover = UIHoverGestureRecognizer(target: self, action: #selector(moused(_:)))
        hover.cancelsTouchesInView = false
        window.addGestureRecognizer(hover)
      }
      model.mac.keys = self
      model.mac.free = { [weak model] in model.map { $0.onPitch && $0.macUnobstructed && $0.pitch?.need?.winner == nil } ?? false }
      InputMarks.shared.changed = { [weak model] in model?.mac.board?.wake() }
      for name in [UITextField.textDidEndEditingNotification, UITextView.textDidEndEditingNotification, .handLeftController] {
        NotificationCenter.default.addObserver(self, selector: #selector(freed), name: name, object: nil)
      }
      model.mac.window = window
      model.mac.placement.attach(scene)
      listen()
    }

    private var mouse = CGPoint.zero
    @objc private func moused(_ hover: UIHoverGestureRecognizer) {
      let at = hover.location(in: nil)
      defer { mouse = at }
      guard hover.state == .changed, hypot(at.x - mouse.x, at.y - mouse.y) > 1, InputMarks.shared.kind != nil else { return }
      InputMarks.shared.use(nil)
      model?.mac.resetFocus()
    }
    @objc private func freed() { Task { @MainActor [weak self] in self?.listen() } }

    override var canBecomeFirstResponder: Bool { true }
    /// Someone types in a field.
    var typing: Bool {
      Found.responder = nil
      UIApplication.shared.sendAction(#selector(UIResponder.reportFirst), to: nil, from: nil, for: nil)
      return Found.responder is any UITextInput
    }
    /// Never from a field someone types in, a pitch that plays, or a cover over it all.
    func listen() {
      guard window != nil, !isFirstResponder, model?.mac.hasPresentation == false else { return }
      Found.responder = nil
      UIApplication.shared.sendAction(#selector(UIResponder.reportFirst), to: nil, from: nil, for: nil)
      if let taken = Found.responder as? UIView, !(taken is UIWindow), taken.canBecomeFirstResponder { return }
      becomeFirstResponder()
    }

    override var keyCommands: [UIKeyCommand]? { KeyTab.commands(#selector(tabbed(_:))) }
    @objc private func tabbed(_ key: UIKeyCommand) {
      model?.macKey(key.modifierFlags.contains(.shift) ? .reverse : .tab)
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
      var rest = presses
      for press in presses {
        guard let key = press.key, key.modifierFlags.intersection([.command, .control, .alternate]).isEmpty,
          let action = MacKey(key.keyCode), model?.macKey(action) == true else { continue }
        rest.remove(press)
      }
      if !rest.isEmpty { super.pressesBegan(rest, with: event) }
    }
  }
}

private struct MacLayerKey: EnvironmentKey {
  static let defaultValue: UUID? = nil
}
extension EnvironmentValues {
  var macLayer: UUID? {
    get { self[MacLayerKey.self] }
    set { self[MacLayerKey.self] = newValue }
  }
}

/// Keep game shortcuts and controller selection behind a modal card disabled.
struct MacLayer: ViewModifier {
  @Environment(MacInput.self) private var mac: MacInput?
  @State private var id = UUID()
  let close: () -> Void
  func body(content: Content) -> some View {
    content.environment(\.macLayer, id)
      .onAppear {
        mac?.resetFocus()
        mac?.layers.append((id, close))
      }
      .onDisappear {
        mac?.resetFocus()
        mac?.layers.removeAll { $0.id == id }
      }
  }
}

private struct ButtonFeedback: ViewModifier {
  var leads = false
  let trigger: () -> Void
  @Environment(MacInput.self) private var input: MacInput?
  @Environment(\.isEnabled) private var enabled
  @State private var hovered = false
  func body(content: Content) -> some View {
    content
      .handReach(trigger)
      .overlay {
        if enabled && hovered {
          RoundedRectangle(cornerRadius: 8)
            .fill(Color.white.opacity(0.12))
            .strokeBorder(Color.woodInk.opacity(0.7), lineWidth: 2)
            .allowsHitTesting(false)
        }
        if let input {
          MacButtonMarker(input: input, leads: leads, trigger: trigger).allowsHitTesting(false)
        }
      }
      .onHover { inside in
        hovered = inside
        if inside {
        }
      }
  }
}

private struct MacButtonMarker: UIViewRepresentable {
  let input: MacInput
  let leads: Bool
  let trigger: () -> Void
  @Environment(\.isEnabled) private var enabled
  @Environment(\.macLayer) private var layer
  func makeUIView(context: Context) -> MacButtonTarget {
    let target = MacButtonTarget()
    target.isUserInteractionEnabled = false
    input.buttons.add(target)
    return target
  }
  func updateUIView(_ view: MacButtonTarget, context: Context) {
    view.trigger = enabled ? trigger : nil
    view.scope = layer
    view.leads = leads
  }
  static func dismantleUIView(_ view: MacButtonTarget, coordinator: ()) { view.trigger = nil }
}

final class MacButtonTarget: UIView {
  var scope: UUID?
  var trigger: (() -> Void)?
  var leads = false
  private let ring = ButtonRing()
  var selected = false { didSet { if selected != oldValue { ring.show(selected, in: self) } } }
  override func layoutSubviews() {
    super.layoutSubviews()
    ring.place(in: self)
  }
  var rect: CGRect { convert(bounds, to: window) }
  /// Reading order: down the screen, and from the left in a row.
  func before(_ other: MacButtonTarget) -> Bool {
    let a = rect, b = other.rect
    return abs(a.midY - b.midY) > min(a.height, b.height) / 2 ? a.midY < b.midY : a.minX < b.minX
  }
  var available: Bool {
    guard window != nil, trigger != nil, !bounds.isEmpty else { return false }
    var parent = superview
    while let view = parent {
      if view.isHidden || view.alpha < 0.01 { return false }
      parent = view.superview
    }
    return true
  }
}
#else
import KubbRenderer
import SwiftUI

/// Over a mode's game an iPad's keyboard, or a controller, reaches the app's own buttons too.
private struct ButtonFeedback: ViewModifier {
  var leads = false
  let trigger: () -> Void
  func body(content: Content) -> some View { content.handReach(trigger) }
}
#endif

/// A primitive style exposes the same trigger used by the mouse. The inner Button keeps
/// SwiftUI's press handling, accessibility, keyboard activation and disabled appearance.
protocol GameButtonStyle: PrimitiveButtonStyle {
  associatedtype Appearance: View
  var leads: Bool { get }
  func makeBody(configuration: ButtonStyleConfiguration) -> Appearance
}
extension GameButtonStyle {
  var leads: Bool { false }
  func makeBody(configuration: PrimitiveButtonStyleConfiguration) -> some View {
    Button(configuration).buttonStyle(GameAppearance(style: self))
      .modifier(ButtonFeedback(leads: leads, trigger: configuration.trigger))
  }
}
private struct GameAppearance<Style: GameButtonStyle>: ButtonStyle {
  let style: Style
  func makeBody(configuration: Configuration) -> some View {
    style.makeBody(configuration: configuration)
  }
}

struct GamePlain: PrimitiveButtonStyle {
  /// It has the focus first where the screen has no go button.
  var leads = false
  func makeBody(configuration: Configuration) -> some View {
    Button(configuration).buttonStyle(.plain)
      .modifier(ButtonFeedback(leads: leads, trigger: configuration.trigger))
  }
}
extension PrimitiveButtonStyle where Self == GamePlain {
  static var gamePlain: GamePlain { GamePlain() }
}

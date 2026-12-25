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
  var usingPad = false
  var planArc = true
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
  var layers: [(id: UUID, dismiss: () -> Void)] = []
  var hasPresentation: Bool { window?.rootViewController?.presentedViewController != nil }
  /// The modes on Home (`ModeCarousel`): what Left and Right do there, and where it is.
  @ObservationIgnored var modes: (area: CGRect, turn: (Int) -> Void)?
  /// Left and Right change the mode while nothing has the focus or the modes have it.
  func turnModes(dx: Int, dy: Int) -> Bool {
    guard dx != 0, dy == 0, layers.isEmpty, let modes else { return false }
    if let focused, targets.contains(focused), !modes.area.contains(CGPoint(x: focused.rect.midX, y: focused.rect.midY)) { return false }
    modes.turn(dx)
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
      }
      model.mac.window = window
      model.mac.placement.attach(scene)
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
          MacButtonMarker(input: input, trigger: trigger).allowsHitTesting(false)
        }
      }
      .onHover { inside in
        hovered = inside
        if inside {
          input?.resetFocus()
          input?.usingPad = false
        }
      }
  }
}

private struct MacButtonMarker: UIViewRepresentable {
  let input: MacInput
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
  }
  static func dismantleUIView(_ view: MacButtonTarget, coordinator: ()) { view.trigger = nil }
}

final class MacButtonTarget: UIView {
  var scope: UUID?
  var trigger: (() -> Void)?
  var selected = false {
    didSet {
      layer.borderColor = UIColor.systemBlue.cgColor
      layer.cornerRadius = 8
      layer.borderWidth = selected ? 4 : 0
    }
  }
  var rect: CGRect { convert(bounds, to: window) }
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
  let trigger: () -> Void
  func body(content: Content) -> some View { content.handReach(trigger) }
}
#endif

/// A primitive style exposes the same trigger used by the mouse. The inner Button keeps
/// SwiftUI's press handling, accessibility, keyboard activation and disabled appearance.
protocol GameButtonStyle: PrimitiveButtonStyle {
  associatedtype Appearance: View
  func makeBody(configuration: ButtonStyleConfiguration) -> Appearance
}
extension GameButtonStyle {
  func makeBody(configuration: PrimitiveButtonStyleConfiguration) -> some View {
    Button(configuration).buttonStyle(GameAppearance(style: self))
      .modifier(ButtonFeedback(trigger: configuration.trigger))
  }
}
private struct GameAppearance<Style: GameButtonStyle>: ButtonStyle {
  let style: Style
  func makeBody(configuration: Configuration) -> some View {
    style.makeBody(configuration: configuration)
  }
}

struct GamePlain: PrimitiveButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Button(configuration).buttonStyle(.plain)
      .modifier(ButtonFeedback(trigger: configuration.trigger))
  }
}
extension PrimitiveButtonStyle where Self == GamePlain {
  static var gamePlain: GamePlain { GamePlain() }
}

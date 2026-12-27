import KubbPitch
import KubbRenderer
import SwiftUI
import UIKit

// Attract mode (docs/TVOS.md "Attract mode"): the start screen over a match of the computer
// against the computer. After a while with nobody at the remote its buttons go, and the QR
// code stays for anyone in the room to scan and play.

@MainActor enum KioskWords {
  static var playHere: String { gameText("PLAY ON THIS TV") }
  static var changeScene: String { gameText("CHANGE SCENE") }
  static var name: String { "Kubb: Throwing Wood" }
  static var stayOn: String { gameText("STAY ON AS A KIOSK") }
  static var stayOnLine: String { gameText("On: the \(DisplayDevice.word) never sleeps on this screen, and anyone can scan its code and play.") }
  static var sound: String { gameText("SCREENSAVER SOUND") }
  static var on: String { gameText("ON") }
  static var off: String { gameText("OFF") }
  static var quiet: String { gameText("QUIET") }
  /// "1:45", "0:09".
  static func clock(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }
  static func backIn(_ s: Int) -> String { gameText("Back to the screensaver in \(clock(s)).") }
  static func emptyMatch(_ s: Int) -> String { gameText("Everyone has left. Back to the screensaver in \(clock(s)).") }
}

/// The start screen: the attract match full screen, the menu over it until it fades, then
/// the screensaver's few words and its cover, which takes the remote's first press.
struct DisplayAttract: View {
  #if targetEnvironment(simulator)
    @MainActor static let reviewEmotes: PitchEmotes = {
      let e = PitchEmotes()
      e.review(mine: nil, playing: [(.far, "on-fire", "SALTY MOSS"), (.near, "ready", "BRAVE BIRCH"), (.crowd, "crown-tip", "CROWD · JOLLY PINE")])
      return e
    }()
  #endif
  @Bindable var model: DisplayModel
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    ZStack {
      DisplayAttractBoard(model: model).ignoresSafeArea()
      // the menu's dim: the pitch stays the picture, the menu reads over it
      Color(SceneSkin.day.ink).opacity(model.menuShown ? 0.28 : 0).ignoresSafeArea()
        .allowsHitTesting(false)
      if !model.menuShown { DisplayScreensaver(model: model).displayScaled().transition(.opacity) }
      start
        .displayScaled()
        .opacity(model.menuShown && DisplayModel.review != "emotes" ? 1 : 0)
        .disabled(!model.menuShown)
        .accessibilityHidden(!model.menuShown)
      if !model.menuShown { DisplayWakeCover(model: model) }
      #if targetEnvironment(simulator)
        if DisplayModel.review == "emotes" {
          // one emote at each place at TV size over a pitch (TV_REVIEW=emotes; invented
          // names, the art from the site's stand-in on 127.0.0.1), the menu put away
          EmotePlacesView(emotes: Self.reviewEmotes, spots: .tv).displayScaled()
        }
      #endif
      if DisplayModel.probing {
        Text(model.attractProbe).font(bigText(14)).opacity(0.01)
          .accessibilityIdentifier("attract-probe").accessibilityLabel(model.attractProbe)
      }
    }
    // Reduce Motion: the menu goes and comes back with no fade
    .animation(reduced ? nil : .easeInOut(duration: KioskTune.fade), value: model.menuShown)
    .background(RemoteActivity(model: model))
  }

  @ViewBuilder private var start: some View {
    #if os(tvOS)
      if model.playing { TVPlayPage(model: model) } else { DisplayStart(model: model) }
    #else
      DisplayStart(model: model)
    #endif
  }
}

/// The screensaver: the match, in its lower left the join card, smaller, and the game's name
/// small in a corner. A replay says so in the corner. The words move a few points every few
/// minutes, so a TV left on is spared.
struct DisplayScreensaver: View {
  let model: DisplayModel
  var body: some View {
    let look = model.attractLook
    let paint = DisplayPaint(SceneSkin.of(look), look: look)
    ZStack {
      VStack {
        HStack(alignment: .top) {
          if model.attractReplay != nil {
            Text(DisplayWords.replay).font(bigDisplay(30)).onPitch(paint, shadow: 2).opacity(0.85)
          }
          Spacer()
          Text(KioskWords.name).font(bigDisplay(32)).onPitch(paint, shadow: 2).opacity(0.8)
            .accessibilityIdentifier("screensaver-name")
        }
        Spacer()
        HStack(alignment: .bottom) {
          if let code = model.kioskCode { DisplayJoinCard(code: code, quiet: true) }
          Spacer()
        }
      }
      .offset(model.drift)
      .padding(.horizontal, 70).padding(.vertical, 56)
    }
  }

}

/// The screensaver's cover: the one thing with the focus while the menu is away, so the
/// remote's first press (SELECT, a direction, Play/Pause or Menu) only brings the menu
/// back, and never presses a menu button nobody can see.
struct DisplayWakeCover: View {
  let model: DisplayModel
  @FocusState private var focused: Bool
  var body: some View {
    Button { model.wake() } label: {
      Color.clear.contentShape(Rectangle()).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .buttonStyle(BareButton())
    .focused($focused)
    .onAppear { focused = true }
    .onRemoteMove { model.wake() }
    .onRemotePlayPause { model.wake() }
    .onRemoteExit { model.wake() }
    .ignoresSafeArea()
    .accessibilityLabel(gameText("Show the menu"))
    .accessibilityIdentifier("screensaver")
  }
}

/// The attract match, full screen, drawn by the kit's renderer as a pitch's match is
/// (DisplayBoardView): a display link moves it on while the start screen shows.
struct DisplayAttractBoard: UIViewRepresentable {
  let model: DisplayModel
  func makeUIView(context: Context) -> DisplayAttractView { DisplayAttractView(model: model) }
  func updateUIView(_ view: DisplayAttractView, context: Context) { view.setNeedsDisplay() }
}

@MainActor final class DisplayAttractView: UIView {
  private let model: DisplayModel
  private lazy var clock = DisplayClock { [weak self] _, dt in self?.step(dt) }

  init(model: DisplayModel) {
    self.model = model
    super.init(frame: .zero)
    isOpaque = true
    backgroundColor = UIColor(Color(SceneSkin.day.field))
    contentMode = .redraw
    contentScaleFactor = DisplayBoardView.scale(nil)
    isUserInteractionEnabled = false
    PitchLayer.host(self) { [weak self] in self?.paint($0) }
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    contentScaleFactor = DisplayBoardView.scale(window)
    PitchLayer.refresh(self)
    clock.setAttached(window != nil)
  }

  private func step(_ dt: CFTimeInterval) {
    if model.attractFrame(dt) { setNeedsDisplay() }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    setNeedsDisplay()
  }

  override func draw(_ rect: CGRect) {
    guard let ctx = UIGraphicsGetCurrentContext() else { return }
    paint(ctx)
  }
  override class var layerClass: AnyClass { PitchLayer.kind }

  private func paint(_ ctx: PitchCanvas) {
    guard let a = model.attract, a.begun > 0 else { return }
    let board = a.board
    let reduced = UIAccessibility.isReduceMotionEnabled
    let look = board.scene.look ?? "day"
    let filter: CALayerContentsFilter = SceneID.shown(look) == "bw" ? .nearest : .linear
    if layer.magnificationFilter != filter { layer.magnificationFilter = filter }
    board.useLook(look, reduced: reduced)
    if let replay = model.attractReplay {
      PitchRenderer.draw(
        in: ctx, size: bounds.size, camera: replay.camera, scene: replay.scene, look: look, reduced: reduced,
        scenery: true)
    } else {
      PitchRenderer.draw(
        in: ctx, size: bounds.size, camera: board.shownCamera, scene: board.scene, look: look,
        effects: board.effects, time: board.lookTime, reduced: reduced, scenery: true)
    }
  }
}

/// Every press on the remote, wherever the focus is, counted as someone at the TV (the
/// menu's idle time, a kiosk pitch's waits). A gesture recognizer on the window that
/// never recognizes: it notes the press and fails at once, so the press goes on to the
/// focused control exactly as before.
struct RemoteActivity: UIViewRepresentable {
  let model: DisplayModel
  func makeUIView(context: Context) -> Host { Host(model: model) }
  func updateUIView(_ view: Host, context: Context) {}

  final class Host: UIView {
    let model: DisplayModel
    init(model: DisplayModel) {
      self.model = model
      super.init(frame: .zero)
      isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    override func didMoveToWindow() {
      super.didMoveToWindow()
      guard let window else { return }
      // the iPad's window outlives a pitch display: one recognizer, told the newest model
      if let r = window.gestureRecognizers?.lazy.compactMap({ $0 as? Recognizer }).first {
        r.model = model
        return
      }
      let r = Recognizer(target: nil, action: nil)
      r.model = model
      window.addGestureRecognizer(r)
    }
  }

  final class Recognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    weak var model: DisplayModel?
    override init(target: Any?, action: Selector?) {
      super.init(target: target, action: action)
      cancelsTouchesInView = false
      delaysTouchesBegan = false
      delaysTouchesEnded = false
      delegate = self
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      model?.remote()
      state = .failed
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
      model?.remote()
      state = .failed
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
      true
    }
  }
}

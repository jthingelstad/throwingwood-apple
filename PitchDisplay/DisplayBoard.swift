import KubbRenderer
import SwiftUI
import UIKit

/// The pitch, full screen: the board (or a replay) drawn by the kit's renderer, the same
/// picture the iPhone draws, at 1080p. A display link moves the match on;
/// the picture is drawn again only when something changed.
struct DisplayBoard: UIViewRepresentable {
  let model: DisplayModel
  func makeUIView(context: Context) -> DisplayBoardView { DisplayBoardView(model: model) }
  func updateUIView(_ view: DisplayBoardView, context: Context) { view.setNeedsDisplay() }
}

@MainActor final class DisplayBoardView: UIView {
  private let model: DisplayModel
  private lazy var clock = DisplayClock { [weak self] _, dt in self?.step(dt) }
  /// Toppling the king (KingMoment, web 3.1.29): the picture shakes, KING! over it (the
  /// pitch's live throws, not the instant replay).
  private var king = KingMoment.Clock()
  private let kingWord = KingWordView(), togoCount = TogoCountView()
  /// The ink-and-paper scenes draw sharp at 1x on a TV, which scales the 1080p picture up;
  /// an iPad draws at its screen's scale, at most 2, as the iPhone app's board does.
  static func scale(_ window: UIWindow?) -> CGFloat {
    DisplayDevice.isTV ? 1 : min(window?.traitCollection.displayScale ?? 2, 2)
  }

  init(model: DisplayModel) {
    self.model = model
    super.init(frame: .zero)
    isOpaque = true
    backgroundColor = .black
    contentMode = .redraw
    contentScaleFactor = Self.scale(nil)
    isUserInteractionEnabled = false
    addSubview(kingWord)
    addSubview(togoCount)
    PitchLayer.host(self) { [weak self] in self?.paint($0) }
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    contentScaleFactor = Self.scale(window)
    PitchLayer.refresh(self)
    clock.setAttached(window != nil)
  }

  private func step(_ dt: CFTimeInterval) {
    let moved = model.frame(dt, size: bounds.size)
    // the king's moment is stepped every frame, whatever moved (Codex on #313: `moved ||`
    // skipped it through the whole playback)
    let kingLive = stepKing()
    if moved || kingLive { setNeedsDisplay() }
  }

  private func stepKing() -> Bool {
    let now = CACurrentMediaTime()
    guard let board = model.online?.board else {
      kingWord.show(nil, in: bounds.size, skin: .day)
      togoCount.show(nil, in: bounds.size, calm: true, skin: .day)
      return false
    }
    // the count moves on under the instant replay too, but nothing plays there
    king.sync(count: board.kingMoments, now: now, visible: window != nil && model.replay == nil)
    let shown = model.replay == nil
    // a watcher sees the count too
    _ = try? board.togoStep(now: now, swinging: false, letDown: nil) { _ in false }
    togoCount.show(
      shown ? board.togo.shown : nil, in: bounds.size, scale: max(1, bounds.height / 720),
      calm: UIAccessibility.isReduceMotionEnabled, skin: SceneSkin.of(board.scene.look))
    kingWord.show(
      shown ? king.word(now: now, reduced: UIAccessibility.isReduceMotionEnabled) : nil, in: bounds.size,
      skin: SceneSkin.of(board.scene.look))
    return shown && king.live(now: now)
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
    guard let board = model.online?.board else { return }
    let reduced = UIAccessibility.isReduceMotionEnabled
    let look = board.scene.look ?? "day"
    // Black & White is one bit: scaled up pixel for pixel, never blended into greys
    let filter: CALayerContentsFilter = SceneID.shown(look) == "bw" ? .nearest : .linear
    if layer.magnificationFilter != filter { layer.magnificationFilter = filter }
    board.useLook(look, reduced: reduced)
    if let replay = model.replay {
      PitchRenderer.draw(
        in: ctx, size: bounds.size, camera: replay.camera, scene: replay.scene, look: look, reduced: reduced,
        scenery: true)
    } else {
      king.shaken(ctx, size: bounds.size, now: CACurrentMediaTime(), reduced: reduced) {
        PitchRenderer.draw(
          in: ctx, size: bounds.size, camera: board.shownCamera, scene: board.scene, look: look,
          effects: board.effects, time: board.lookTime, reduced: reduced, scenery: true)
      }
    }
  }
}

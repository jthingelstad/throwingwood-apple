import KubbPitch
import KubbRenderer
import SwiftUI
import UIKit

// The TV's own pitch on screen (TVPlay.swift): the pitch full screen, the score and the
// turn's line in a corner, the throw's meter on the right, and the latency check over a
// plain field. The remote's touches and presses are read by a recognizer on the window,
// with each one's own timestamp, never a display frame.

struct TVPlayScreen: View {
  @Bindable var model: DisplayModel
  let play: TVPlay
  @FocusState private var focused: Bool
  var body: some View {
    ZStack {
      // the board's display link is the clock for the check as well as the match: with no
      // session (CHECK THE REMOTE alone) it draws a plain field and still moves the check on
      TVPlayBoard(play: play).ignoresSafeArea()
      // the picture holds the focus, so the remote's Menu comes here and not to the system
      .focusable()
      .focusEffectDisabled()
      .focused($focused)
      .onAppear { focused = true }
      .accessibilityLabel(play.kind == nil ? TVPlayWords.checkTitle : gameText("The pitch"))
      if play.check == nil, play.kind != nil {
        TVPlayHeader(play: play)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .padding(.top, TVPlay.safe.top).padding(.leading, TVPlay.safe.left)
          .allowsHitTesting(false)
        TVSetupList(play: play)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
          .padding(.bottom, TVPlay.safe.bottom).padding(.leading, TVPlay.safe.left)
          .allowsHitTesting(false)
        TVPlayHud(play: play)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
          .padding(.trailing, 110)
          .allowsHitTesting(false)
      }
      if play.check != nil {
        TVCheckCard(play: play)
          .allowsHitTesting(false)
      }
    }
    .background(TVPlayInput(play: play))
    .onExitCommand { if play.menu() { model.endPlay() } }
    // the ring's directions and Play/Pause go to the focused picture as commands (the
    // focus engine takes the presses before the window's recognizer sees them)
    .onMoveCommand { d in
      let p: TVPress? =
        switch d {
        case .left: .left
        case .right: .right
        case .up: .up
        case .down: .down
        @unknown default: nil
        }
      if let p { play.press(p, at: TVPlay.now()) }
    }
    .onPlayPauseCommand { play.press(.next, at: TVPlay.now()) }
  }
}

/// The score bug in the top corner: the turn, the kubbs standing, the turn's line, and
/// what the remote does now when that is not the set-up list's to say. Small, so the
/// pitch stays the picture.
struct TVPlayHeader: View {
  let play: TVPlay
  var body: some View {
    let _ = play.revision
    VStack(alignment: .leading, spacing: 4) {
      if !play.title.isEmpty { Text(play.title).font(bigDisplay(30)) }
      if let counts = play.counts { Text(counts).font(bigText(20, .bold)) }
      if !play.line.isEmpty { Text(play.line).font(bigText(22, .semibold)) }
      if let chips = play.chipsEarned { Text(gameText("+\(chips) chips")).font(bigText(22, .semibold)) }
      if !play.help.isEmpty { Text(play.help).font(bigText(20)).opacity(0.85) }
    }
    .foregroundStyle(Color.displayInk)
    .padding(.horizontal, 18)
    .padding(.vertical, 12)
    .background(RoundedRectangle(cornerRadius: 10).fill(Color.displayPaper.opacity(0.88)))
    .frame(maxWidth: 620, alignment: .leading)
  }
}

/// The throw's set-up on the person's turn, in the bottom corner: AIM, ARC, TILT or SPIN,
/// STAND, the chosen row inked. The ring's up and down choose, left and right change.
struct TVSetupList: View {
  let play: TVPlay
  var body: some View {
    let _ = play.revision
    if play.showsSetup {
      VStack(alignment: .leading, spacing: 0) {
        ForEach(TVSetting.allCases, id: \.self) { r in
          let on = r == play.setting
          let i = TVSetting.allCases.firstIndex(of: r) ?? 0
          let row = i < play.setupRows.count ? play.setupRows[i] : play.row(r)
          HStack(spacing: 12) {
            Image(systemName: "chevron.left").font(.system(size: 18, weight: .heavy)).opacity(on ? 1 : 0)
              .frame(width: 16)
            Text(row.name).font(bigDisplay(22)).frame(width: 110, alignment: .leading)
            Text(row.value).font(bigText(20, .semibold)).lineLimit(1).minimumScaleFactor(0.6)
              .frame(width: 300, alignment: .leading)
            Image(systemName: "chevron.right").font(.system(size: 18, weight: .heavy)).opacity(on ? 1 : 0)
              .frame(width: 16)
          }
          .padding(.horizontal, 14).padding(.vertical, 7)
          .frame(maxWidth: .infinity, alignment: .leading)
          .foregroundStyle(on ? Color.displayPaper : Color.displayInk)
          .background(on ? Color.displayInk : Color.clear)
          .accessibilityElement(children: .combine)
          .accessibilityAddTraits(on ? .isSelected : [])
          .accessibilityIdentifier("tv-setup-\(r)")
        }
        Text(TVPlayWords.aimHelp + " · " + TVPlayWords.setupHelp).font(bigText(18)).lineLimit(3)
          .fixedSize(horizontal: false, vertical: true)
          .foregroundStyle(Color.displayInk).opacity(0.85)
          .padding(.horizontal, 14).padding(.vertical, 8)
      }
      .frame(width: 520, alignment: .leading)
      .background(RoundedRectangle(cornerRadius: 10).fill(Color.displayPaper.opacity(0.88)))
      .clipShape(RoundedRectangle(cornerRadius: 10))
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("tv-setup")
    }
  }
}

/// The iPhone's light meter (`ThrowHud`) at television size, its words beside it.
struct TVPlayHud: View {
  let play: TVPlay
  static let box = CGRect(x: 0, y: 0, width: LinearMeter.tune.widthMax, height: LinearMeter.tune.heightMax)
  static let bar = LinearMeter(box: box, side: .right)
  static let scale: CGFloat = 1.5
  /// The hand's own growth from picture to picture.
  @MainActor private final class Grown { var hand = HandGrowth() }
  @State private var grown = Grown()
  @Environment(\.accessibilityReduceMotion) private var reduced
  /// The hand with its marks inside 400 points.
  private static let place = HandOverlay.Place(x: 200, y: 200, k: 1.1)
  var body: some View {
    let _ = play.revision
    TimelineView(.animation) { context in
      let _ = context.date
      let now = TVPlay.now(), pose = play.pose(at: now)
      let place = Self.place.grown(grown.hand.scale(shown: pose != nil, at: now, reduceMotion: reduced))
      if let shown = play.hud(at: now) {
        HStack(alignment: .center, spacing: 24) {
          VStack(alignment: .trailing, spacing: 8) {
            ForEach(shown.words, id: \.self) { line in
              Text(line).font(bigDisplay(44)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.55), radius: 4, y: 2)
            }
          }
          .opacity(shown.alpha)
          if shown.dial.timing == nil { TVMeter(dial: shown.dial, alpha: shown.alpha) }
          else if let pose { hand(pose, place) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.words.joined(separator: ", "))
        .accessibilityIdentifier("tv-meter")
      } else if let pose {
        hand(pose, place).accessibilityHidden(true)
      }
    }
  }

  private func hand(_ pose: HandPose, _ place: HandOverlay.Place) -> some View {
    Canvas { context, _ in
      context.withCGContext { cg in
        HandOverlay.draw(in: cg, at: place, pose: pose, piece: play.session?.projectile == "kubb" ? .kubb : .baton,
                         words: .selected, mono: play.session.map { SceneSkin.of($0.scene.look).mono } ?? false)
      }
    }.frame(width: 400, height: 400)
  }
}

/// One meter drawing, at the HUD's scale.
struct TVMeter: View {
  let dial: DialState
  let alpha: Double
  var body: some View {
    Canvas { ctx, _ in
      ctx.scaleBy(x: TVPlayHud.scale, y: TVPlayHud.scale)
      ctx.withCGContext { cg in ThrowHud.draw(cg, TVPlayHud.bar, dial, alpha: CGFloat(alpha)) }
    }
    .frame(width: TVPlayHud.box.width * TVPlayHud.scale, height: TVPlayHud.box.height * TVPlayHud.scale)
  }
}

/// The latency check: what it is, the arm sweeping past the mark eight times, the result.
struct TVCheckCard: View {
  let play: TVPlay
  var body: some View {
    let _ = play.revision
    HStack(alignment: .center, spacing: 80) {
      DisplayPlate {
        VStack(alignment: .leading, spacing: 20) {
          Text(TVPlayWords.checkTitle).font(bigDisplay(64))
          switch play.check {
          case .intro?:
            Text(TVPlayWords.checkIntro).font(bigText(30))
            Text(TVPlayWords.checkStart).font(bigText(30, .bold))
          case .running(let c)?:
            Text(TVPlayWords.checkIntro).font(bigText(30))
            TimelineView(.animation) { context in
              let _ = context.date
              let n = (c.pass(at: TVPlay.now()) ?? (LatencyCheck.tune.passes - 1)) + 1
              Text(TVPlayWords.checkPass(n, of: LatencyCheck.tune.passes)).font(bigDisplay(40))
            }
          case .done(let r)?:
            Text(TVPlayWords.checkDone(r.correction)).font(bigText(34, .bold))
            if r.wide { Text(TVPlayWords.checkWide).font(bigText(28)) }
            Text(play.kind == nil ? TVPlayWords.checkAgainBack : TVPlayWords.checkAgain).font(bigText(28))
          case .failed?:
            Text(TVPlayWords.checkFailed).font(bigText(30, .bold))
          case nil:
            EmptyView()
          }
        }
        .foregroundStyle(Color.displayInk)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 820, alignment: .leading)
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("latency-check")
      VStack(spacing: 24) {
        TimelineView(.animation) { context in
          let _ = context.date
          TVMeter(dial: play.checkDial(at: TVPlay.now()) ?? LatencyCheck.dial(arm: LatencyCheck.tune.from), alpha: 1)
        }
        Text(TVPlayWords.checkClick).font(bigDisplay(36)).foregroundStyle(.white)
          .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
      }
    }
    .padding(80)
  }
}

// MARK: - The pitch

struct TVPlayBoard: UIViewRepresentable {
  let play: TVPlay
  func makeUIView(context: Context) -> TVPlayBoardView { TVPlayBoardView(play: play) }
  func updateUIView(_ view: TVPlayBoardView, context: Context) { view.setNeedsDisplay() }
}

/// The TV's own pitch, drawn by the kit's renderer as a watched pitch is (TVBoardView): a
/// display link moves the match on and draws it again when something changed.
@MainActor final class TVPlayBoardView: UIView {
  private let play: TVPlay
  private lazy var clock = DisplayClock { [weak self] now, dt in self?.step(now, dt) }
  /// Toppling the king (KingMoment, web 3.1.29): the picture shakes, KING! over it.
  private var king = KingMoment.Clock()
  private let kingWord = KingWordView()

  init(play: TVPlay) {
    self.play = play
    super.init(frame: .zero)
    isOpaque = true
    backgroundColor = UIColor(Color(SceneSkin.day.field))
    contentMode = .redraw
    contentScaleFactor = 1
    isUserInteractionEnabled = false
    addSubview(kingWord)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    contentScaleFactor = 1
    clock.setAttached(window != nil)
  }

  private func step(_ now: CFTimeInterval, _ dt: CFTimeInterval) {
    let moved = play.frame(dt, size: bounds.size)
    let kingLive = stepKing()
    if moved || kingLive {
      setNeedsDisplay()
      drawnAt = now
    } else if !UIAccessibility.isReduceMotionEnabled, now - (drawnAt ?? 0) >= Self.calm {
      // the scene lives between throws (its scenery, the night's stars, the fire's
      // flicker): drawn on at the calm rate, as the iPhone's board, unless Reduce Motion
      setNeedsDisplay()
      drawnAt = now
    }
  }
  private var drawnAt: CFTimeInterval?

  /// A king toppled in the match's playback: its moment, while the board is in a window.
  private func stepKing() -> Bool {
    guard let board = play.session else {
      kingWord.show(nil, in: bounds.size, skin: .day)
      return false
    }
    let now = CACurrentMediaTime()
    king.sync(count: board.kingMoments, now: now, visible: window != nil)
    kingWord.show(
      king.word(now: now, reduced: UIAccessibility.isReduceMotionEnabled), in: bounds.size,
      skin: SceneSkin.of(board.scene.look))
    return king.live(now: now)
  }
  /// Between throws, a frame this often, s (the iPhone board's calm 30 a second).
  static let calm = 1.0 / 30

  override func layoutSubviews() {
    super.layoutSubviews()
    setNeedsDisplay()
  }

  override func draw(_ rect: CGRect) {
    guard let ctx = UIGraphicsGetCurrentContext() else { return }
    guard let board = play.session, play.check == nil else {
      // the check, on its own or before the first throw, whose match has no picture yet: a
      // plain field, the lesson's grass, behind its white words
      ctx.setFillColor(HowToThrow.green)
      ctx.fill(bounds)
      return
    }
    let reduced = UIAccessibility.isReduceMotionEnabled
    let look = board.scene.look ?? "day"
    let filter: CALayerContentsFilter = SceneID.shown(look) == "bw" ? .nearest : .linear
    if layer.magnificationFilter != filter { layer.magnificationFilter = filter }
    board.useLook(look, reduced: reduced)
    king.shaken(ctx, size: bounds.size, now: CACurrentMediaTime(), reduced: reduced) {
      PitchRenderer.draw(
        in: ctx, size: bounds.size, camera: board.shownCamera, scene: board.scene, look: look,
        effects: board.effects, time: board.lookTime, reduced: reduced, scenery: true)
    }
  }
}

// MARK: - The remote's input

/// Reads the Siri Remote's clickpad touches and the presses (a game controller's A and
/// d-pad come as the same presses) on the window, with their own timestamps, while the
/// play screen shows. It never recognizes, so the focused view still gets Menu.
struct TVPlayInput: UIViewRepresentable {
  let play: TVPlay
  func makeUIView(context: Context) -> Host { Host(play: play) }
  func updateUIView(_ view: Host, context: Context) {}
  static func dismantleUIView(_ view: Host, coordinator: ()) { view.detach() }

  final class Host: UIView {
    let play: TVPlay
    private var recognizer: Recognizer?
    init(play: TVPlay) {
      self.play = play
      super.init(frame: .zero)
      isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    override func didMoveToWindow() {
      super.didMoveToWindow()
      detach()
      guard let window else { return }
      let r = Recognizer(target: nil, action: nil)
      r.play = play
      window.addGestureRecognizer(r)
      recognizer = r
    }
    func detach() {
      if let r = recognizer { r.view?.removeGestureRecognizer(r) }
      recognizer = nil
    }
  }

  final class Recognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    weak var play: TVPlay?
    private var live = Set<UITouch>()
    override init(target: Any?, action: Selector?) {
      super.init(target: target, action: action)
      cancelsTouchesInView = false
      delaysTouchesBegan = false
      delaysTouchesEnded = false
      delegate = self
    }
    // the clickpad's touches throw nothing since the timed backswing (the click is the
    // throw); they are let pass, and the recognizer fails once the last lifts
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
      for t in touches { live.insert(t) }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
      for t in touches { live.remove(t) }
      if live.isEmpty { state = .failed }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
      for t in touches { live.remove(t) }
      if live.isEmpty { state = .failed }
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      for p in presses {
        let kind: TVPress? =
          switch p.type {
          case .select: .select
          case .leftArrow: .left
          case .rightArrow: .right
          case .upArrow: .up
          case .downArrow: .down
          case .playPause: .next
          default: nil
          }
        if let kind { play?.press(kind, at: p.timestamp, from: .window) }
      }
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      if live.isEmpty { state = .failed }
    }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) {
      if live.isEmpty { state = .failed }
    }
    override func reset() {
      super.reset()
      live.removeAll()
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
      true
    }
  }
}

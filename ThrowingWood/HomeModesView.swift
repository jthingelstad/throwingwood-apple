import KubbPitch
import KubbRenderer
import SwiftUI
import UIKit

// The game modes on Home (the web's src/ui/look/modes.jsx and modes.css, scenery.js, and its
// docs/MODES.md "Home"): the shown mode's picture floating over its scenery with an arrow
// either side, the list of them all, its card and its levels.

/// What lies over the home.
enum HomeOver: Equatable {
  case modes
  case levels(String)
  /// How the mode plays.
  case rules(String)
}

/// The picked mode's picture behind the home, one faded in over the one before it.
struct HomeScenery: View {
  let mode: String
  @State private var under: String?
  @Environment(\.accessibilityReduceMotion) private var still
  var body: some View {
    GeometryReader { g in
      ZStack {
        if let under { Layer(mode: under, size: g.size) }
        Layer(mode: mode, size: g.size)
          .keyframeAnimator(initialValue: 1.0, trigger: mode) { view, shown in
            view.opacity(shown)
          } keyframes: { _ in
            MoveKeyframe(still ? 1 : 0)
            LinearKeyframe(1, duration: HomeArt.look.fade)
          }
      }
      .onChange(of: mode) { was, _ in under = was }
      .modifier(WarmScenery(size: g.size))
    }
    .accessibilityHidden(true)
  }

  private struct Layer: View {
    let mode: String
    let size: CGSize
    @Environment(\.displayScale) private var scale
    var body: some View {
      ZStack {
        if let image = HomeArt.scenery(mode, size: CGSize(width: size.width * scale, height: size.height * scale)) {
          Image(decorative: image, scale: scale).resizable().saturation(HomeArt.look.saturation)
        }
        Color(cgColor: HomeArt.look.overColor).opacity(HomeArt.look.dim)
      }
      .frame(width: size.width, height: size.height)
    }
  }

  /// The others drawn ahead, so that a swipe has nothing to wait for.
  private struct WarmScenery: ViewModifier {
    let size: CGSize
    @Environment(\.displayScale) private var scale
    func body(content: Content) -> some View {
      content.task(id: size) {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        await Task.detached(priority: .utility) {
          for id in [HomeMode.kubb] + ModeAccess.modes { _ = HomeArt.scenery(id, size: pixels) }
        }.value
      }
    }
  }
}

/// The shown mode's picture with an arrow either side. The arrows, a sideways swipe and the
/// arrow keys change the mode, round the end; a tap on the picture shows them all.
struct ModeCarousel: View {
  let modes: [HomeMode]
  let mode: HomeMode
  let art: CGFloat
  let wide: Bool
  /// A phone on its side.
  var small = false
  /// The arrow keys are this carousel's: nothing lies over the home.
  let keys: Bool
  let pick: HomeModePick
  let onAll: () -> Void
  @State private var turn = Turn()
  @Environment(\.accessibilityReduceMotion) private var still

  #if targetEnvironment(macCatalyst)
    @Environment(MacInput.self) private var mac: MacInput?
    @State private var area = CGRect.zero
    private struct Reach: Equatable { let area: CGRect, mode: String, keys: Bool }
  #endif

  private struct Turn: Equatable {
    var count = 0
    /// The way it comes in from: 1 the right, -1 the left.
    var from: CGFloat = 0
  }

  var body: some View {
    HStack(spacing: 0) {
      arrow(-1)
      Button(action: onAll) { middle }
        .buttonStyle(.gamePlain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeModeWords.all(mode.name))
        .accessibilityValue(mode.locked ? mode.line + ". " + ModeLaunch.lockedLine : mode.line)
        .accessibilityIdentifier("modes-now")
        .frame(maxWidth: .infinity)
      arrow(1)
    }
    .contentShape(Rectangle())
    .gesture(SidewaysSwipe { swipe in if let by = HomeModes.step(swipe: swipe) { go(by) } })
    #if targetEnvironment(macCatalyst)
      // Left and Right on the keyboard and a controller (MacKeys)
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { area = $0 }
      .onChange(of: Reach(area: area, mode: mode.id, keys: keys), initial: true) { _, now in
        mac?.modes = now.keys ? (now.area, go) : nil
      }
      .onDisappear { mac?.modes = nil }
    #else
    .background { if keys { ArrowKeys(turn: go) } }
    #endif
    .accessibilityElement(children: .contain)
    .accessibilityLabel(HomeModeWords.region(mode.name))
    .accessibilityIdentifier("look-modes")
  }

  private func go(_ by: Int) {
    // from the one shown now: a key's action can be an earlier drawing's
    guard let next = HomeModes.beside(pick.shown(in: modes).id, by: by, in: modes) else { return }
    turn = Turn(count: turn.count + 1, from: CGFloat(by))
    pick.choose(next)
  }

  private var middle: some View {
    VStack(spacing: 0) {
      ModeArt(mode: mode, width: art)
        .phaseAnimator(still ? [0] : [0, ModeLook.float]) { view, y in
          view.offset(y: y)
        } animation: { _ in .easeInOut(duration: ModeLook.floatTime) }
        // A new picture is new, and its place its parent's alone: the slow float would else
        // fade the last one out under it, and slide it in at the float's own pace.
        .id(mode.id).transition(.identity).geometryGroup()
      if mode.locked { LockPlate() }
      PopTitle(text: mode.name, size: wide ? 60 : small ? 27 : 38)
      OutlinedLine(text: mode.line, font: bodyFont(wide ? 19 : 15, .bold, relativeTo: .subheadline)).padding(.top, 3)
    }
    .contentShape(Rectangle())
    .keyframeAnimator(initialValue: 0.0, trigger: turn) { view, x in
      view.offset(x: x)
    } keyframes: { _ in
      MoveKeyframe(still ? 0 : turn.from * 1000)
      LinearKeyframe(0, duration: ModeLook.slideTime, timingCurve: ModeLook.slide)
    }
  }

  private func arrow(_ by: Int) -> some View {
    let to = HomeModes.beside(mode.id, by: by, in: modes) ?? mode
    let size = wide ? CGSize(width: 72, height: 120) : CGSize(width: small ? 44 : 52, height: 88)
    return Button { go(by) } label: {
      ArrowMark(back: by < 0, height: wide ? 90 : 68)
        .frame(width: size.width, height: size.height).contentShape(Rectangle())
    }
    .buttonStyle(HomePress())
    .accessibilityLabel(by < 0 ? HomeModeWords.previous(to.name) : HomeModeWords.next(to.name))
    .accessibilityIdentifier(by < 0 ? "modes-prev" : "modes-next")
    .zIndex(1)
  }
}

#if !targetEnvironment(macCatalyst)
/// Left and Right on a keyboard. SwiftUI's own shortcuts lose an arrow to the system, which
/// moves its focus with it, so these are key commands that come first. They are heard while
/// no text field has the keyboard.
private struct ArrowKeys: UIViewRepresentable {
  let turn: (Int) -> Void
  func makeUIView(context: Context) -> Keys { Keys() }
  func updateUIView(_ view: Keys, context: Context) {
    view.turn = turn
    view.listen()
  }

  final class Keys: UIView {
    var turn: (Int) -> Void = { _ in }
    override init(frame: CGRect) {
      super.init(frame: frame)
      isUserInteractionEnabled = false
      NotificationCenter.default.addObserver(
        self, selector: #selector(freed), name: UITextField.textDidEndEditingNotification, object: nil)
    }
    required init?(coder: NSCoder) { nil }
    override var canBecomeFirstResponder: Bool { true }
    override var keyCommands: [UIKeyCommand]? {
      [UIKeyCommand.inputLeftArrow, UIKeyCommand.inputRightArrow].map {
        let key = UIKeyCommand(input: $0, modifierFlags: [], action: #selector(pressed(_:)))
        key.wantsPriorityOverSystemBehavior = true
        return key
      }
    }
    @objc private func pressed(_ key: UIKeyCommand) { turn(key.input == UIKeyCommand.inputLeftArrow ? -1 : 1) }
    @objc private func freed() { Task { @MainActor [weak self] in self?.listen() } }
    override func didMoveToWindow() {
      super.didMoveToWindow()
      listen()
    }
    /// Never from a field someone types in, or a game over the home.
    func listen() {
      guard window != nil, !isFirstResponder else { return }
      Found.responder = nil
      UIApplication.shared.sendAction(#selector(UIResponder.reportFirst), to: nil, from: nil, for: nil)
      if let taken = Found.responder as? UIView, !(taken is UIWindow) { return }
      becomeFirstResponder()
    }
  }
}
#endif
@MainActor enum Found { static weak var responder: UIResponder? }
extension UIResponder {
  @objc func reportFirst() { Found.responder = self }
}

/// A sideways pan alone: one that starts up or down is the page's, to scroll.
private struct SidewaysSwipe: UIGestureRecognizerRepresentable {
  let ended: (CGSize) -> Void
  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
  func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
    let pan = UIPanGestureRecognizer()
    pan.delegate = context.coordinator
    pan.maximumNumberOfTouches = 1
    // a trackpad's two fingers too
    pan.allowedScrollTypesMask = .continuous
    return pan
  }
  func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
    guard pan.state == .ended else { return }
    let moved = pan.translation(in: pan.view)
    ended(CGSize(width: moved.x, height: moved.y))
  }
  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
      guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
      let v = pan.velocity(in: pan.view)
      return abs(v.x) > abs(v.y)
    }
  }
}

/// A mode's card in the Backyard's place: where it is played, who against, PLAY. A locked
/// one's has the lock and the line, and nothing to press.
struct ModeCard: View {
  let model: GameModel
  let mode: HomeMode
  let wide: Bool
  let onLevel: () -> Void
  @Environment(\.displayScale) private var scale
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    let head = type.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
    let chips = model.shownChips
    let today = chips?.modes.first { $0.id == mode.id }
    VStack(spacing: 12) {
      head {
        if mode.locked {
          LockMark().frame(width: 52, height: 52)
            .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: 2.5))
        } else if let image = HomeArt.mode(scenery: mode.id, points: 52, scale: scale) {
          Image(decorative: image, scale: scale).resizable().scaledToFill().frame(width: 52, height: 52).clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: 2.5))
        }
        VStack(alignment: .leading, spacing: 4) {
          Text(mode.place).font(displayFont(24, relativeTo: .title2)).foregroundStyle(Color.woodInk)
            .accessibilityAddTraits(.isHeader)
          Text(mode.locked ? ModeLaunch.lockedLine : mode.versus(HomeModes.level(mode.id)))
            .font(bodyFont(15, relativeTo: .subheadline))
            .foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(mode.locked ? "mode-locked-line" : "mode-card-line")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !mode.locked && !mode.resumeOnly {
          Button(action: onLevel) {
            Text(PlayWords.change).font(displayFont(18, relativeTo: .headline)).underline()
              .foregroundStyle(Color.woodInk).lineLimit(1).fixedSize()
              .frame(minWidth: TW.touch, minHeight: TW.touch).contentShape(Rectangle())
          }
          .buttonStyle(.gamePlain)
          .accessibilityIdentifier("mode-level")
        }
      }
      if !mode.locked {
        BigGo(word: mode.go, wide: wide) { model.showMode(mode.id) }
          .accessibilityIdentifier("mode-play")
        HomeChipLine(model: model, paid: today?.paid, of: today?.of)
      }
    }
    .modifier(HomeCard(wide: wide))
    .overlay(alignment: .topLeading) {
      if mode.beta && !mode.locked {
        Text(gameText("Preview")).font(bodyFont(14, .bold, relativeTo: .footnote)).tracking(0.56)
          .foregroundStyle(Color.woodInk).padding(.horizontal, 7).padding(.vertical, 2)
          .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 6))
          .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.woodInk, lineWidth: 2))
          // over the card's edge by its foot, clear of the head however big the words are
          .visualEffect { tag, room in tag.offset(x: 18, y: 10 - room.size.height) }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(mode.locked ? "mode-locked" : "mode-card")
  }
}

extension HomeArt {
  /// The scenery small and round, for a card's head: the middle of it, `points` high.
  static func mode(scenery id: String, points: CGFloat, scale: CGFloat) -> CGImage? {
    scenery(id, size: CGSize(width: (points * 1.5 * scale).rounded(), height: (points * scale).rounded()))
  }
}

/// Every mode, or a mode's levels, over the home and its bars.
struct HomeOverLayer: View {
  let over: HomeOver
  let model: GameModel
  let modes: [HomeMode]
  let wide: Bool
  let close: () -> Void

  var body: some View {
    Group {
      switch over {
      case .modes:
        ModePicker(modes: modes, shown: model.homeMode.shown(in: modes).id, wide: wide, close: close) { mode in
          model.homeMode.choose(mode)
          close()
        }
      case .levels(let id):
        LevelCard(level: HomeModes.level(id), wide: wide, close: close) { level in
          HomeModes.setLevel(level, for: id)
          close()
        }
      case .rules(let id):
        ModeRulesPage(id: id, close: close)
      }
    }
    #if targetEnvironment(macCatalyst)
      .modifier(MacLayer(close: close))
    #endif
    .accessibilityAddTraits(.isModal)
    .accessibilityAction(.escape, close)
  }
}

private struct ModePicker: View {
  let modes: [HomeMode]
  let shown: String
  let wide: Bool
  let close: () -> Void
  let pick: (HomeMode) -> Void
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    GeometryReader { g in
      ScrollView {
        VStack(spacing: 10) {
          Text(HomeModeWords.title).font(displayFont(wide ? 52 : 36, relativeTo: .largeTitle)).foregroundStyle(Color.woodInk)
            .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader).accessibilityIdentifier("modes-title")
          Text(HomeModeWords.sub).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
            .multilineTextAlignment(.center).padding(.bottom, 14)
          grid(g.size.width)
          Button(action: close) {
            Text(HomeModeWords.close).font(displayFont(20, relativeTo: .headline)).underline().foregroundStyle(Color.woodInk)
              .padding(.horizontal, 12).frame(minHeight: TW.touch).contentShape(Rectangle())
          }
          .buttonStyle(.gamePlain)
          .keyboardShortcut(.cancelAction)
          .accessibilityIdentifier("modes-close")
        }
        .padding(.horizontal, 12).padding(.vertical, 24)
        .frame(maxWidth: .infinity, minHeight: g.size.height)
        .contentShape(Rectangle())
        .onTapGesture(perform: close)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .background { Rectangle().fill(.ultraThinMaterial).overlay(Color.woodPaper.opacity(0.9)).ignoresSafeArea() }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(HomeModeWords.title)
    .accessibilityIdentifier("modes-all")
  }

  @ViewBuilder private func grid(_ width: CGFloat) -> some View {
    if wide && !type.isAccessibilitySize {
      let gap = min(48, width * 0.024)
      let each = min(300, (width - 24 - gap * CGFloat(modes.count - 1)) / CGFloat(modes.count))
      HStack(alignment: .top, spacing: gap) {
        ForEach(modes) { tile($0, art: min(260, each), name: min(40, width * 0.034)).frame(width: each) }
      }
    } else {
      // one below the other where the words are large
      let across = type.isAccessibilitySize ? 1 : 2
      let room = min(480, width - 24)
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: across), spacing: 20) {
        ForEach(modes) { tile($0, art: min(160, (room - 8) / 2), name: 27) }
      }
      .frame(width: room)
    }
  }

  private func tile(_ mode: HomeMode, art: CGFloat, name: CGFloat) -> some View {
    let now = mode.id == shown && !mode.locked
    let status = mode.status(shown: mode.id == shown)
    return Button {
      // a locked one starts nothing, and says so again
      if mode.locked { AccessibilityNotification.Announcement(ModeLaunch.lockedLine).post() } else { pick(mode) }
    } label: {
      VStack(spacing: 0) {
        ModeArt(mode: mode, width: art)
        if mode.locked { LockPlate() }
        PopTitle(text: mode.name, size: name)
        Text(mode.about).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodInk).padding(.top, 1)
        VStack(spacing: 4) { // the line as long as its words
          if now { Rectangle().fill(Color.woodGold).frame(height: 6) }
          Text(status).font(bodyFont(14, .bold, relativeTo: .footnote)).tracking(0.56).foregroundStyle(Color.woodInk)
        }
        .fixedSize(horizontal: now, vertical: false)
        .frame(minHeight: 24, alignment: .top).padding(.top, 6)
      }
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity)
      .contentShape(Rectangle())
    }
    .buttonStyle(GamePlain(leads: now))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel([mode.name, mode.about, status].filter { !$0.isEmpty }.joined(separator: ". "))
    .accessibilityAddTraits(now ? [.isButton, .isSelected] : mode.locked ? [] : .isButton)
    .accessibilityIdentifier((mode.locked ? "mode-locked." : "mode.") + mode.id)
  }
}

private struct LevelCard: View {
  let level: String
  let wide: Bool
  let close: () -> Void
  let pick: (String) -> Void
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
    ZStack {
      Color(red: 22 / 255, green: 19 / 255, blue: 15 / 255).opacity(0.45).ignoresSafeArea()
        .contentShape(Rectangle()).onTapGesture(perform: close).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 10) {
        Text(HomeModeWords.levels).font(displayFont(28, relativeTo: .title)).foregroundStyle(Color.woodInk)
          .fixedSize(horizontal: false, vertical: true).padding(.trailing, 24).accessibilityAddTraits(.isHeader)
        row {
          ForEach(HomeModes.levels, id: \.self) { id in
            let on = id == level
            Button { pick(id) } label: {
              VStack(spacing: 6) {
                BotFace(level: id)
                Text(SeatWords.botName(id)).font(displayFont(17, relativeTo: .headline)).foregroundStyle(on ? Color.woodOnGold : Color.woodInk)
                  .multilineTextAlignment(.center)
              }
              .padding(.horizontal, 4).padding(.vertical, 10).frame(maxWidth: .infinity)
              .background(on ? Color.woodGold : .clear, in: RoundedRectangle(cornerRadius: TW.controlRadius))
              .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(on ? Color.woodInk : .clear, lineWidth: TW.line))
              .contentShape(Rectangle())
            }
            .buttonStyle(.gamePlain)
            .accessibilityLabel(SeatWords.botName(id))
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("mode-level." + id)
          }
        }
      }
      .modifier(HomeCard(wide: true))
      .overlay(alignment: .topTrailing) {
        Button(action: close) {
          Image(systemName: "xmark").font(.system(size: 16, weight: .heavy)).foregroundStyle(Color.woodInk)
            .frame(width: 40, height: 40).modifier(InkPlate(shape: Circle()))
            .frame(width: TW.touch, height: TW.touch).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel(HomeModeWords.close.capitalized)
        .accessibilityIdentifier("mode-levels-close")
        .offset(x: 16, y: -18)
      }
      .frame(maxWidth: wide ? 440 : 420)
      // (room above and beside for the ✕ and, with the keys, the mark on its corner)
      .padding(.horizontal, 32).padding(.top, 34).padding(.bottom, TW.cardShadow + 1)
      .modifier(FitOrScroll())
      .padding(.horizontal, -16).padding(.bottom, 16)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("mode-levels")
  }
}

/// How a mode plays: from Home's tile, and from the menu of its game.
struct ModeRulesPage: View {
  let id: String
  let close: () -> Void
  var body: some View {
    GeometryReader { g in
      ModeRules(id: id, card: g.size.width >= 700 && g.size.height >= 600) {
        Button(action: close) {
          Text(ModeRules<EmptyView>.gotIt).font(displayFont(26, relativeTo: .title2)).foregroundStyle(Color.woodOnGold)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color.woodGold, in: RoundedRectangle(cornerRadius: TW.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
            .background(RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.woodInk).offset(x: 3, y: 3))
            .contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier("mode-rules-close")
      }
    }
  }
}

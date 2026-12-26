#if os(tvOS)
import KubbPitch
import KubbRenderer
import SwiftUI

// PLAY ON THIS TV, over the start screen: games with the remote or a controller. The web's
// wide Home at couch size (src/ui/look): the shown mode's scenery, its picture in the middle
// with an arrow either side, its card at the bottom left and the ways more to play at the
// bottom right. Left and Right on the picture change the mode, round the end; Select on it
// shows them all. Menu or BACK is the start screen again. No account, chips or pitches here:
// those are the phones' (docs/TVOS.md).

/// The page: its focus, and what opens over it.
struct TVPlayPage: View {
  @Bindable var model: DisplayModel
  @FocusState private var focus: Spot?
  enum Spot: Hashable {
    /// The edges are where the focus is turned back.
    case back, play, change, picture, edge(Int), tile(String)
  }
  /// What is over it: every mode, a mode's bot or a mode's rules.
  private enum Over: Equatable { case modes, level(String), rules(String) }
  @State private var over: Over?
  /// The system picks what lay under a closed card's button first; the page's own pick wins
  /// until then.
  @State private var settled = true
  @State private var landed: Task<Void, Never>?
  private var covered: Bool { over != nil || model.picking != nil }
  private var modes: [HomeMode] { HomeModes.list(access: model.modes, player: nil) }
  private var mode: HomeMode { model.homeMode.shown(in: modes) }
  private var landing: Spot { mode.locked ? .picture : .play }

  var body: some View {
    let modes = modes, mode = mode
    ZStack {
      TVHome(model: model, modes: modes, mode: mode, focus: $focus) { act($0, mode) }
        .opacity(model.picking == nil ? 1 : 0)
        .disabled(covered)
        .accessibilityHidden(covered)
      switch over {
      case .modes:
        TVModePicker(modes: modes, shown: mode.id) { picked in
          if let picked { model.homeMode.choose(picked) }
          over = nil
        }
      case .level(let id):
        TVLevelPicker(level: HomeModes.level(id)) { level in
          if let level { HomeModes.setLevel(level, for: id) }
          over = nil
        }
      case .rules(let id): TVModeRules(id: id) { over = nil }
      case nil: EmptyView()
      }
      if let what = model.picking, let scenery = model.attract?.board.scene.scenery {
        DisplayScenePicker(model: model, what: what, scenery: scenery)
      }
    }
    .background { TVScenery(mode: mode.id) }
    .onRemoteExit { close() }
    .onChange(of: modes, initial: true) { _, now in model.homeMode.opened(now) }
    .onAppear { land() }
    .onChange(of: covered) { _, now in if !now { land() } }
    .onChange(of: model.modeLaunch == nil) { _, home in if home { land() } }
    // back from Watch bots
    .onChange(of: model.menuShown) { _, shown in if shown { land() } }
    .onChange(of: focus) { old, new in
      guard let new, !covered else { return }
      if new != landing, !settled {
        focus = landing
        return
      }
      // it picks the picture, the nearest to the middle, a while after PLAY was asked. No
      // arrow goes there from PLAY: up is CHANGE, which only a waiting game's card lacks
      if old == .play, new == .picture, !mode.resumeOnly {
        focus = .play
        return
      }
      turned(old, new)
      model.someoneHere()
    }
  }

  private func close() { model.playing = false }

  private func land() {
    landed?.cancel()
    settled = false
    focus = landing
    landed = Task { @MainActor in
      await FocusHold.until(0.4) {
        guard !covered, model.menuShown else { return nil }
        if focus == landing { return true }
        focus = landing
        return false
      }
      if !Task.isCancelled { settled = true }
    }
  }

  /// A sideways move off the picture gives it its focus back (the picture turned the mode,
  /// TVCarousel); Down from it is the big button.
  private func turned(_ old: Spot?, _ new: Spot) {
    switch new {
    case .edge:
      focus = .picture
    case .tile, .change:
      if old == .picture { focus = .play }
    default: break
    }
  }

  private func act(_ what: TVHome.Act, _ mode: HomeMode) {
    model.remote()
    model.notice = ""
    switch what {
    case .back: close()
    case .play: if mode.isKubb { model.playComputer() } else { model.mode(mode.id) }
    case .change: if mode.isKubb { model.pickScene(for: .bot) } else { over = .level(mode.id) }
    case .all: over = .modes
    case .practice: model.pickScene(for: .practice)
    case .watch: model.watchBots()
    case .rules: over = .rules(mode.id)
    }
  }
}

/// The shown mode's scenery, the whole screen.
struct TVScenery: View {
  let mode: String
  @Environment(\.displayScale) private var scale
  @Environment(\.accessibilityReduceMotion) private var still
  var body: some View {
    GeometryReader { g in
      ZStack {
        if let image = HomeArt.scenery(mode, size: CGSize(width: g.size.width * scale, height: g.size.height * scale)) {
          Image(decorative: image, scale: scale).resizable().saturation(HomeArt.look.saturation)
            .id(mode).transition(.opacity)
        }
        Color(cgColor: HomeArt.look.overColor).opacity(HomeArt.look.dim)
      }
      .animation(still ? nil : .linear(duration: HomeArt.look.fade), value: mode)
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}

/// What the page shows.
struct TVHome: View {
  let model: DisplayModel
  let modes: [HomeMode]
  let mode: HomeMode
  let focus: FocusState<TVPlayPage.Spot?>.Binding
  let act: (Act) -> Void
  enum Act { case back, play, change, all, practice, watch, rules }

  var body: some View {
    ZStack {
      HStack(alignment: .top) {
        TVPop(text: hello, size: 60)
          .accessibilityElement(children: .ignore).accessibilityLabel(hello).accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("tv-hello")
        Spacer(minLength: 0)
        DisplayButton(title: DisplayWords.back, small: true) { act(.back) }
          .focused(focus, equals: .back)
          .accessibilityIdentifier("tv-back")
      }
      .remoteSection()
      .frame(maxHeight: .infinity, alignment: .top)
      VStack(spacing: 0) {
        Spacer(minLength: 0)
        if modes.count > 1 { TVCarousel(modes: modes, mode: mode, focus: focus, choose: model.homeMode.choose) { act(.all) } }
        Spacer(minLength: 0)
      }
      .padding(.top, 20).padding(.bottom, 270)
      HStack(alignment: .bottom) {
        card.frame(width: 620)
        Spacer(minLength: 20)
        if !model.notice.isEmpty {
          // why nothing started
          DisplayPlate {
            Text(model.notice).font(bigText(28, .bold)).foregroundStyle(Color.displayInk)
              .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("tv-notice")
          }
          .frame(maxWidth: 520)
          Spacer(minLength: 20)
        }
        if !mode.locked && !mode.resumeOnly { tiles.frame(width: 500) }
      }
      // the whole row, so that Down from the picture has somewhere to go (the start screen
      // makes it the big button)
      .frame(maxWidth: .infinity)
      .remoteSection()
      .frame(maxHeight: .infinity, alignment: .bottom)
      .padding(.trailing, 6).padding(.bottom, 6)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("tv-home")
  }

  private var hello: String { mode.hello ?? PlayWords.hello(nil) }

  private var line: String {
    if mode.locked { return ModeLaunch.lockedLine }
    guard mode.isKubb else { return mode.versus(HomeModes.level(mode.id)) }
    let scene = model.lastScene
    return (SceneWords.info[scene] != nil ? SceneID.entry(scene).name : scene) + " · " + PickWords.youVs(SeatWords.botName(model.playLevel))
  }

  private var card: some View {
    VStack(spacing: 18) {
      HStack(spacing: 18) {
        face.frame(width: 80, height: 80)
        VStack(alignment: .leading, spacing: 2) {
          Text(mode.place).font(bigDisplay(42)).foregroundStyle(Color.displayInk).lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityAddTraits(.isHeader)
          Text(line).font(bigText(25)).foregroundStyle(Color.displayMuted).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(mode.locked ? "tv-mode-locked-line" : "tv-mode-line")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !mode.locked && !mode.resumeOnly {
          DisplayLink(title: PlayWords.change, size: 30) { act(.change) }
            .focused(focus, equals: .change)
            .accessibilityLabel(mode.isKubb ? PlayWords.changeLabel : PlayWords.change)
            .accessibilityIdentifier("tv-change")
        }
      }
      if !mode.locked {
        Button { act(.play) } label: {
          Lit { focused in
            Text(mode.go).font(bigDisplay(54)).foregroundStyle(Color.displayOnGo).lineLimit(1).minimumScaleFactor(0.6)
              .frame(maxWidth: .infinity).frame(height: 100)
              .background(RoundedRectangle(cornerRadius: 10).fill(Color.displayGo))
              .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.displayInk, lineWidth: focused ? 9 : 4))
              .background(RoundedRectangle(cornerRadius: 10).fill(Color.displayInk).offset(x: 7, y: 7))
          }
        }
        .buttonStyle(BareButton())
        .accessibilityLabel([mode.go.capitalized, mode.isKubb ? mode.place : mode.name, line].joined(separator: ", "))
        .focused(focus, equals: .play)
        .accessibilityIdentifier(mode.isKubb ? "tv-play-computer" : "tv-mode-play")
      }
    }
    .padding(26)
    .background(Plate(shape: RoundedRectangle(cornerRadius: 16), fill: .displayPaper))
    .overlay(alignment: .topLeading) {
      if mode.beta && !mode.locked {
        Text(gameText("Preview")).font(bigText(24, .bold)).foregroundStyle(Color.displayInk)
          .padding(.horizontal, 12).padding(.vertical, 3)
          .background(RoundedRectangle(cornerRadius: 8).fill(Color.displayPaper))
          .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.displayInk, lineWidth: 3))
          .offset(x: 26, y: -22)
      }
    }
    .remoteSection()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("tv-card")
  }

  @Environment(\.displayScale) private var scale
  @ViewBuilder private var face: some View {
    if mode.locked {
      LockMark().scaleEffect(1.6)
    } else if mode.isKubb {
      TVBotFace(level: model.playLevel, size: 80)
    } else if let image = HomeArt.scenery(mode.id, size: CGSize(width: 120 * scale, height: 80 * scale)) {
      Image(decorative: image, scale: scale).resizable().scaledToFill().frame(width: 80, height: 80).clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.displayInk, lineWidth: 4))
    }
  }

  /// Kubb's two. A mode has its rules.
  private var tiles: some View {
    VStack(spacing: 16) {
      if mode.isKubb {
        tile("practice", "target", PlayWords.practice, PlayWords.practiceLine, .practice)
        tile("watch", "eye", PlayWords.watch, PlayWords.watchLine, .watch)
      } else {
        tile("how", "scroll", HomeModeWords.how, HomeModeWords.howLine, .rules)
      }
    }
    .remoteSection()
  }

  private func tile(_ id: String, _ icon: String, _ word: String, _ line: String, _ what: Act) -> some View {
    Button { act(what) } label: {
      Lit { focused in
        HStack(spacing: 20) {
          Image(systemName: icon).font(.system(size: 34, weight: .semibold)).frame(width: 52)
          VStack(alignment: .leading, spacing: 2) {
            Text(word).font(bigDisplay(32))
            Text(line).font(bigText(23)).foregroundStyle(Color.displayMuted)
          }
          .lineLimit(1).minimumScaleFactor(0.7)
          Spacer(minLength: 0)
        }
        .foregroundStyle(Color.displayInk)
        .padding(.horizontal, 18).frame(height: 88)
        .background(Plate(shape: RoundedRectangle(cornerRadius: 10), fill: .white, line: focused ? 8 : 4))
        .focusRim(RoundedRectangle(cornerRadius: 14), focused, 4)
      }
    }
    .buttonStyle(BareButton())
    .accessibilityLabel(word + ", " + line)
    .focused(focus, equals: .tile(id))
    .accessibilityIdentifier("tv-" + id)
  }
}

/// The mode's picture, name and line, an arrow either side. The picture turns the
/// mode; the arrows are where a sideways move ends, and the start screen gives it back its focus.
private struct TVCarousel: View {
  let modes: [HomeMode]
  let mode: HomeMode
  let focus: FocusState<TVPlayPage.Spot?>.Binding
  let choose: (HomeMode) -> Void
  let all: () -> Void
  @State private var turns = 0
  @State private var from: CGFloat = 0
  @Environment(\.accessibilityReduceMotion) private var still

  var body: some View {
    HStack(spacing: 0) {
      edge(-1)
      Button(action: all) { Picture(mode: mode) }
        .buttonStyle(BareButton())
        .accessibilityLabel(HomeModeWords.all(mode.name))
        .accessibilityValue(mode.locked ? mode.line + ". " + ModeLaunch.lockedLine : mode.line)
        .focused(focus, equals: .picture)
        // a card with two lines of words stands up beside the picture: nothing is under it then
        // and a sideways press turns the mode here, not by the focus's own move: while the
        // picture slides the focus finds no arrow, and the press would be lost
        .onMoveCommand { d in
          switch d {
          case .down: if !mode.locked { focus.wrappedValue = .play }
          case .left: turn(-1)
          case .right: turn(1)
          default: break
          }
        }
        .accessibilityIdentifier("tv-modes-now")
        .keyframeAnimator(initialValue: 0.0, trigger: turns) { view, x in
          view.offset(x: x)
        } keyframes: { _ in
          MoveKeyframe(still ? 0 : from * 1400)
          LinearKeyframe(0, duration: ModeLook.slideTime, timingCurve: ModeLook.slide)
        }
        .frame(width: 620)
      edge(1)
    }
    // the whole row, so that Up from a corner's card comes to it
    .frame(maxWidth: .infinity)
    .remoteSection()
    .onChange(of: mode.id) { was, now in
      from = HomeModes.beside(was, by: 1, in: modes)?.id == now ? 1 : HomeModes.beside(was, by: -1, in: modes)?.id == now ? -1 : 0
      turns += 1
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(HomeModeWords.region(mode.name))
    .accessibilityIdentifier("tv-modes")
  }

  private func turn(_ by: Int) {
    if let next = HomeModes.beside(mode.id, by: by, in: modes) { choose(next) }
  }

  @ViewBuilder private func edge(_ by: Int) -> some View {
    if let to = HomeModes.beside(mode.id, by: by, in: modes) {
      ArrowMark(back: by < 0, height: 130)
        .frame(width: 110, height: 420).contentShape(Rectangle())
        .focusable()
        .focused(focus, equals: .edge(by))
        // a second press before the picture has the focus back turns the mode again
        .onMoveCommand { if $0 == (by < 0 ? .left : .right) { choose(to) } }
        .accessibilityElement()
        .accessibilityLabel(by < 0 ? HomeModeWords.previous(to.name) : HomeModeWords.next(to.name))
        .accessibilityIdentifier(by < 0 ? "tv-modes-prev" : "tv-modes-next")
    }
  }

  private struct Picture: View {
    let mode: HomeMode
    @Environment(\.isFocused) private var focused
    var body: some View {
      VStack(spacing: 0) {
        ModeArt(mode: mode, width: 430)
        if mode.locked { LockPlate().scaleEffect(1.6) }
        TVPop(text: mode.name, size: 84)
        OutlinedLine(text: mode.line, font: bigText(30, .bold), line: 4)
      }
      .padding(.horizontal, 30).padding(.vertical, 8)
      .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.displayPaper, lineWidth: focused ? 7 : 0))
      .scaleEffect(focused ? 1.03 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
    }
  }
}

/// A button's label that knows it has the focus, and lifts.
private struct Lit<Content: View>: View {
  @ViewBuilder let content: (Bool) -> Content
  @Environment(\.isFocused) private var focused
  var body: some View {
    content(focused)
      .scaleEffect(focused ? 1.05 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
  }
}

/// A filled shape with the ink line and the hard shadow.
private struct Plate<S: InsettableShape>: View {
  let shape: S
  let fill: Color
  var line: CGFloat = 4
  var body: some View {
    shape.fill(fill).overlay(shape.strokeBorder(Color.displayInk, lineWidth: line))
      .background(shape.fill(Color.displayInk).offset(x: 6, y: 6))
  }
}

#endif

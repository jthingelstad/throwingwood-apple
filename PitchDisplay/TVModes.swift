#if os(tvOS)
import KubbPitch
import KubbRenderer
import SwiftUI

// The game modes on the television's start screen (the web's Home, src/ui/look/modes.jsx):
// the shown mode's picture over its scenery with an arrow either side, its card under it.
// Left and Right on the remote change the mode, round the end; Select on PLAY plays it, and
// on the picture shows them all; Up and Down leave.

/// The stage at the head of the list. `bind` gives a part the menu's focus.
struct TVModeStage: View {
  enum Part { case play, picture, edge(Int) }
  let modes: [HomeMode]
  let mode: HomeMode
  let line: String
  let play: () -> Void
  let all: () -> Void
  let bind: (Part, AnyView) -> AnyView
  @State private var turn = 0
  @State private var from: CGFloat = 0
  @Environment(\.accessibilityReduceMotion) private var still

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 12)
    VStack(spacing: 14) {
      HStack(spacing: 0) {
        edge(-1)
        VStack(spacing: 12) {
          if modes.count > 1 {
            bind(.picture, AnyView(
              Button(action: all) { Picture(mode: mode) }
                .buttonStyle(BareButton())
                .accessibilityLabel(HomeModeWords.all(mode.name))
                .accessibilityValue(mode.locked ? mode.line + ". " + ModeLaunch.lockedLine : mode.line)
                .accessibilityIdentifier("tv-modes-now")))
              .keyframeAnimator(initialValue: 0.0, trigger: turn) { view, x in
                view.offset(x: x)
              } keyframes: { _ in
                MoveKeyframe(still ? 0 : from * 1400)
                LinearKeyframe(0, duration: ModeLook.slideTime, timingCurve: ModeLook.slide)
              }
              // the whole row, so that Up from PLAY comes to the picture and not past it
              .frame(maxWidth: .infinity).remoteSection()
          }
          card.frame(maxWidth: .infinity).remoteSection()
        }
        .frame(maxWidth: .infinity)
        edge(1)
      }
    }
    .padding(.vertical, 20)
    .background { StageScenery(mode: mode.id) }
    .clipShape(shape)
    .overlay(shape.stroke(Color.displayInk, lineWidth: 4))
    .onChange(of: mode.id) { was, now in
      from = HomeModes.beside(was, by: 1, in: modes)?.id == now ? 1 : HomeModes.beside(was, by: -1, in: modes)?.id == now ? -1 : 0
      turn += 1
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(modes.count > 1 ? HomeModeWords.region(mode.name) : PickWords.backyard)
    .accessibilityIdentifier("tv-modes")
  }

  /// An arrow, the stage's whole height, so that no sideways move goes past it.
  @ViewBuilder private func edge(_ by: Int) -> some View {
    if modes.count > 1, let to = HomeModes.beside(mode.id, by: by, in: modes) {
      bind(.edge(by), AnyView(
        ArrowMark(back: by < 0, height: 110)
          .frame(width: 110).frame(maxHeight: .infinity).contentShape(Rectangle())
          .focusable()
          .accessibilityElement()
          .accessibilityLabel(by < 0 ? HomeModeWords.previous(to.name) : HomeModeWords.next(to.name))
          .accessibilityIdentifier(by < 0 ? "tv-modes-prev" : "tv-modes-next")))
    }
  }

  private var card: some View {
    HStack(spacing: 28) {
      if mode.locked { LockMark().scaleEffect(1.6).frame(width: 60, height: 60) }
      VStack(alignment: .leading, spacing: 4) {
        Text(mode.place).font(bigDisplay(42)).foregroundStyle(Color.displayInk).lineLimit(1).minimumScaleFactor(0.7)
        Text(mode.locked ? ModeLaunch.lockedLine : line).font(bigText(26)).foregroundStyle(Color.displayMuted)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier(mode.locked ? "tv-mode-locked-line" : "tv-mode-line")
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if !mode.locked {
        bind(.play, AnyView(
          DisplayButton(title: mode.go, go: true, action: play)
            .accessibilityLabel([mode.go.capitalized, mode.isKubb ? mode.place : mode.name, line].joined(separator: ", "))
            .accessibilityIdentifier(mode.isKubb ? "tv-play-computer" : "tv-mode-play")))
      }
    }
    .padding(.horizontal, 28).padding(.vertical, 18)
    .frame(maxWidth: 980)
    .background(RoundedRectangle(cornerRadius: 12).fill(Color.displayPaper))
    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.displayInk, lineWidth: 4))
    .background(RoundedRectangle(cornerRadius: 12).fill(Color.displayInk).offset(x: 6, y: 6))
    .overlay(alignment: .topLeading) {
      if mode.beta && !mode.locked {
        Text(gameText("Beta")).font(bigText(24, .bold)).foregroundStyle(Color.displayInk)
          .padding(.horizontal, 12).padding(.vertical, 3)
          .background(RoundedRectangle(cornerRadius: 8).fill(Color.displayPaper))
          .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.displayInk, lineWidth: 3))
          .offset(x: 24, y: -20)
      }
    }
  }

  private struct Picture: View {
    let mode: HomeMode
    @Environment(\.isFocused) private var focused
    var body: some View {
      VStack(spacing: 0) {
        ModeArt(mode: mode, width: 270)
        if mode.locked { LockPlate().scaleEffect(1.6) }
        TVPop(text: mode.name, size: 60)
        OutlinedLine(text: mode.line, font: bigText(28, .bold), line: 4)
      }
      .padding(.horizontal, 30).padding(.vertical, 6)
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.displayPaper, lineWidth: focused ? 6 : 0))
      .scaleEffect(focused ? 1.04 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
    }
  }

  private struct StageScenery: View {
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
      .accessibilityHidden(true)
    }
  }
}

/// The outlined title at couch size (the phone's `PopTitle`).
struct TVPop: View {
  let text: String
  let size: CGFloat
  var body: some View {
    let face = Text(text).font(bigDisplay(size)).lineLimit(1).minimumScaleFactor(0.6)
    ZStack {
      ForEach(0..<12, id: \.self) { i in
        let turn = Double(i) * .pi / 6
        face.foregroundStyle(Color.displayInk).offset(x: 4 * cos(turn), y: 4 * sin(turn))
      }
      face.foregroundStyle(Color.displayInk).offset(x: 6, y: 7)
      face.foregroundStyle(Color.displayPaper)
    }
    .padding(.horizontal, 8).padding(.bottom, 6)
  }
}

/// Every mode, over the menu. Select picks one; Menu goes back as it was. A locked one says
/// what opens it and starts nothing.
struct TVModePicker: View {
  let modes: [HomeMode]
  let shown: String
  let done: (HomeMode?) -> Void
  @FocusState private var focus: String?
  var body: some View {
    DisplayPlate {
      VStack(spacing: 20) {
        Text(HomeModeWords.title).font(bigDisplay(84)).foregroundStyle(Color.displayInk).accessibilityAddTraits(.isHeader)
        Text(HomeModeWords.sub).font(bigText(30)).foregroundStyle(Color.displayMuted)
        HStack(alignment: .top, spacing: 24) {
          ForEach(modes) { mode in
            Button { if !mode.locked { done(mode) } } label: { Tile(mode: mode, now: mode.id == shown) }
              .buttonStyle(BareButton())
              .focused($focus, equals: mode.id)
              .accessibilityLabel([mode.name, mode.about, mode.status(shown: mode.id == shown)].filter { !$0.isEmpty }.joined(separator: ". "))
              .accessibilityAddTraits(mode.id == shown && !mode.locked ? .isSelected : [])
              .accessibilityIdentifier((mode.locked ? "tv-locked-" : "tv-") + mode.id)
          }
        }
        .remoteSection()
        .padding(.top, 20)
        DisplayLink(title: HomeModeWords.close, size: 36) { done(nil) }
          .focused($focus, equals: "close")
          .accessibilityIdentifier("tv-modes-close")
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .padding(.horizontal, 20).padding(.vertical, 10)
    .onRemoteExit { done(nil) }
    .defaultFocus($focus, shown)
    .task {
      // the system's own first pick is the first tile
      focus = shown
      try? await Task.sleep(for: .milliseconds(80))
      focus = shown
      try? await Task.sleep(for: .milliseconds(500))
      if focus == nil { focus = shown }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("tv-modes-all")
  }

  private struct Tile: View {
    let mode: HomeMode
    let now: Bool
    @Environment(\.isFocused) private var focused
    var body: some View {
      VStack(spacing: 6) {
        ModeArt(mode: mode, width: 330)
        if mode.locked { LockPlate().scaleEffect(1.6) }
        TVPop(text: mode.name, size: 52)
        Text(mode.about).font(bigText(26)).foregroundStyle(Color.displayInk)
        VStack(spacing: 4) {
          if now && !mode.locked { Rectangle().fill(Color.displayGo).frame(height: 8) }
          Text(mode.status(shown: now)).font(bigText(26, .bold)).foregroundStyle(Color.displayInk)
        }
        .fixedSize(horizontal: now && !mode.locked, vertical: false)
      }
      .multilineTextAlignment(.center)
      .padding(16)
      .frame(width: 400)
      .background(RoundedRectangle(cornerRadius: 12).fill(focused ? Color.white : .clear))
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.displayInk, lineWidth: focused ? 6 : 0))
      .background(RoundedRectangle(cornerRadius: 12).fill(focused ? Color.displayInk : .clear).offset(x: 8, y: 8))
      .scaleEffect(focused ? 1.03 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
    }
  }
}
#endif

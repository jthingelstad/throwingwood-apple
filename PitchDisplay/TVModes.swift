#if os(tvOS)
import KubbPitch
import KubbRenderer
import SwiftUI

// What opens over the television's Home (TVHome.swift; the web's src/ui/look/modes.jsx):
// every mode, a mode's bot and a mode's rules. Menu closes each.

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

/// "Who do you play?": a mode's bot, from its card's CHANGE.
struct TVLevelPicker: View {
  let level: String
  let done: (String?) -> Void
  @FocusState private var focus: String?
  var body: some View {
    ZStack {
      Color.displayInk.opacity(0.5).ignoresSafeArea()
      DisplayPlate {
        VStack(alignment: .leading, spacing: 28) {
          Text(HomeModeWords.levels).font(bigDisplay(64)).foregroundStyle(Color.displayInk).accessibilityAddTraits(.isHeader)
          HStack(alignment: .top, spacing: 24) {
            ForEach(HomeModes.levels, id: \.self) { id in
              Button { done(id) } label: { Row(id: id, on: id == level) }
                .buttonStyle(BareButton())
                .focused($focus, equals: id)
                .accessibilityLabel(SeatWords.botName(id))
                .accessibilityAddTraits(id == level ? .isSelected : [])
                .accessibilityIdentifier("tv-level-" + id)
            }
          }
        }
      }
    }
    .onRemoteExit { done(nil) }
    .defaultFocus($focus, level)
    .onAppear { focus = level }
  }

  private struct Row: View {
    let id: String
    let on: Bool
    @Environment(\.isFocused) private var focused
    var body: some View {
      VStack(spacing: 12) {
        TVBotFace(level: id, size: 120)
        Text(SeatWords.botName(id)).font(bigDisplay(36)).foregroundStyle(on ? Color.displayOnGo : Color.displayInk)
          .multilineTextAlignment(.center)
      }
      .padding(20).frame(width: 260)
      .background(RoundedRectangle(cornerRadius: 12).fill(on ? Color.displayGo : .clear))
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.displayInk, lineWidth: focused ? 8 : on ? 4 : 0))
      .scaleEffect(focused ? 1.05 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
    }
  }
}

/// "How it plays": the mode's rules, closed by GOT IT or Menu.
struct TVModeRules: View {
  let id: String
  let close: () -> Void
  @FocusState private var focused: Bool
  var body: some View {
    ModeRules(id: id, card: true) {
      DisplayButton(title: ModeRules<EmptyView>.gotIt, go: true, action: close)
        .focused($focused)
        .accessibilityIdentifier("tv-rules-close")
    }
    .onRemoteExit(close)
    .onAppear { focused = true }
  }
}

struct TVBotFace: View {
  let level: String
  let size: CGFloat
  @Environment(\.displayScale) private var scale
  var body: some View {
    Group {
      if let image = Art.bot(level, points: size, scale: scale) { Image(decorative: image, scale: 1).resizable().interpolation(.high) }
    }
    .frame(width: size, height: size)
  }
}
#endif

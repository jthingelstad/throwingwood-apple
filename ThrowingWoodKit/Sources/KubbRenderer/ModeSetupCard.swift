#if os(iOS) || os(tvOS)
import KubbPitch
import SwiftUI

/// The card before a new game in a mode, over the mode's own scenery (the web's
/// src/modes/solo.js `setupCard` and `gamesCard`): Baseball's innings, Power's word of
/// warning, or which of Speed's games. The computer's level is Home's choice, but for a
/// mode with two games, where each has its own here.
struct ModeSetupCard: View {
  struct Game: Identifiable {
    let mode: HandGame.Mode
    let id, name, line: String
    /// Its computers' level is kept under this; the first game's is Home's own.
    let levelKey: String
  }
  let mode: HomeMode
  /// For a friend's pitch: no computer to pick a level for.
  var friend = false
  @Binding var innings: Int
  let start: (HandGame.Mode, _ computer: String) -> Void
  let home: () -> Void
  /// Drawn again when a level is picked.
  @State private var levels: [String: String] = [:]
  #if os(iOS)
  @Environment(\.verticalSizeClass) private var tall
  /// A phone on its side: the games beside each other, or the second is under the fold.
  private var beside: Bool { tall == .compact }
  #else
  private var beside: Bool { false }
  #endif

  static func games(_ variant: String) -> [Game] {
    variant != "speed" ? [] : [
      Game(mode: .kingrace, id: "kingrace", name: "King Race", line: gameText("First to clear five and the king"), levelKey: "speed"),
      Game(mode: .many, id: "many", name: "Kubb 99", line: gameText("Last one standing of eight"), levelKey: "speed.many"),
    ]
  }

  private func level(_ key: String) -> String { levels[key] ?? HomeModes.level(key) }

  var body: some View {
    let games = Self.games(mode.id)
    BeforeCard(mode: mode, title: games.isEmpty ? gameText("Set up your game") : gameText("Pick a game"),
               widest: beside && games.count > 1 ? 680 : 420) {
      if games.isEmpty {
        if mode.beta { Text(gameText("Moves and balance may change.")).font(.setup(15)) }
        if mode.id == "baseball" { InningsRow(innings: innings) { innings = $0 }.padding(.vertical, 12) }
        Button(mode.go) { start(HandGame.Mode(rawValue: mode.id) ?? .kubb, level(mode.id)) }
          .buttonStyle(SetupButton(go: true, big: true))
          .accessibilityIdentifier("hand.start")
      } else {
        let row = beside ? AnyLayout(HStackLayout(alignment: .top, spacing: 10)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        row { ForEach(games) { game in
          VStack(alignment: .leading, spacing: 6) {
            Button(game.name.uppercased()) { start(game.mode, level(game.levelKey)) }
              .buttonStyle(SetupButton(go: game.id == games[0].id))
              .accessibilityLabel(game.name)
              .accessibilityIdentifier("hand.game." + game.id)
            Text(game.line).font(.setup(15)).padding(.top, 6)
            if !friend { levelRow(game) }
          }
          .padding(10)
          .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.setupInk.opacity(0.2), lineWidth: 2))
          .setupSection()
        } }
      }
    } foot: {
      Spacer(minLength: 0)
      Button(action: home) { BackLabel(gameText("HOME")) }.buttonStyle(SetupLink()).accessibilityIdentifier("hand.exit")
    }
  }

  private func levelRow(_ game: Game) -> some View {
    let now = level(game.levelKey)
    let row = ForEach(HomeModes.levels, id: \.self) { id in
      Button(Self.word(id)) {
        HomeModes.setLevel(id, for: game.levelKey)
        levels[game.levelKey] = id
      }
      .buttonStyle(SetupChoice(on: id == now, shape: .pill))
      .accessibilityAddTraits(id == now ? .isSelected : [])
      .accessibilityIdentifier("hand.bot.\(game.id).\(id)")
    }
    return ViewThatFits(in: .horizontal) {
      HStack(spacing: 6) { row }.fixedSize()
      VStack(alignment: .leading, spacing: 6) { row }
    }
    .padding(.top, 2)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(gameText("\(game.name): how well the computer plays"))
  }

  static func word(_ level: String) -> String {
    switch level {
    case "club": gameText("Club")
    case "pro": gameText("Pro")
    default: gameText("Beginner")
    }
  }

  /// The innings picked last; six until then.
  static let inningsKey = "home.innings"
  static func innings(_ defaults: UserDefaults = .standard) -> Int {
    let kept = defaults.integer(forKey: inningsKey)
    return (6...9).contains(kept) ? kept : 6
  }
}

/// Baseball's innings, on the card before a game and on a pitch while its host waits (the
/// web's src/modes/options.js).
struct InningsRow: View {
  let innings: Int, pick: (Int) -> Void
  var body: some View {
    SegmentRow(name: gameText("Innings"), id: "hand.innings", narrow: 172, now: innings,
               choices: (6...9).map { ($0, String($0), ScreenWords.shared.label("\($0) innings")) }, pick: pick)
  }
}

/// How well the computers that fill a Kubb 99 play (the web's hall-lobby.js).
struct ComputersRow: View {
  let level: String, pick: (String) -> Void
  var body: some View {
    SegmentRow(name: gameText("Computers"), id: "hand.level", narrow: 230, now: level,
               choices: [("beginner", gameText("Beginner")), ("club", gameText("Club")), ("pro", gameText("Pro"))]
                 .map { ($0.0, $0.1, ModeLobbyCard.computers($0.0)) }, pick: pick)
  }
}

/// A name and its choices in one frame, on one line where they fit.
private struct SegmentRow<Value: Hashable>: View {
  let name: String, id: String, narrow: CGFloat, now: Value
  /// What is picked, its words, and what is spoken.
  let choices: [(Value, String, String)], pick: (Value) -> Void

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 10) {
        title.fixedSize()
        row.frame(minWidth: narrow * HandScale.of)
      }
      VStack(alignment: .leading, spacing: 6) { title; row }
    }
    .setupSection()
  }
  private var title: some View { Text(name).font(.setup(16, .bold)).accessibilityHidden(true) }
  private var row: some View {
    HStack(spacing: 0) {
      ForEach(choices, id: \.0) { value, words, spoken in
        if value != choices.first?.0 { Rectangle().fill(Color.setupInk).frame(width: 2) }
        Button { pick(value) } label: { Text(words).frame(maxWidth: .infinity) }
          .buttonStyle(SetupChoice(on: now == value, shape: .segment))
          .accessibilityLabel(spoken)
          .accessibilityAddTraits(now == value ? .isSelected : [])
          .accessibilityIdentifier("\(id).\(value)")
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .clipShape(RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.setupInk, lineWidth: 2))
    .accessibilityElement(children: .contain)
    .accessibilityLabel(name)
  }
}

/// A card before a game, in the mode's name, over its picture (the web's `beforeCard`).
/// The card over the mode's scenery when a game is kept (the web's solo.js `cards.notice`):
/// it is waiting, or it cannot go on and why. `resume` is nil for one that cannot, and
/// `fresh` while the mode takes no new game.
struct ModeKeptCard: View {
  let mode: HomeMode
  let title: String
  let text: String
  let resume: (() -> Void)?
  let fresh: (() -> Void)?
  let home: () -> Void

  var body: some View {
    BeforeCard(mode: HomeMode(id: mode.id), title: title) {
      if !text.isEmpty {
        Text(text).font(.setup(16)).fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("hand.brief")
      }
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 14) { buttons }.fixedSize(horizontal: true, vertical: false)
        VStack(alignment: .leading, spacing: 10) { buttons }
      }
      .setupSection().padding(.top, 8)
    } foot: {}
  }
  @ViewBuilder private var buttons: some View {
    if let resume {
      Button(gameText("RESUME"), action: resume).buttonStyle(SetupButton(go: true)).accessibilityIdentifier("hand.resume")
    }
    if let fresh {
      Button(gameText("NEW GAME"), action: fresh).buttonStyle(SetupButton(go: resume == nil)).accessibilityIdentifier("hand.fresh")
    }
    Button(action: home) { BackLabel(gameText("HOME")) }.buttonStyle(SetupLink()).accessibilityIdentifier("hand.exit")
  }
}

struct BeforeCard<Content: View, Foot: View>: View {
  let mode: HomeMode
  let title: String
  var widest: CGFloat = 420
  @ViewBuilder let content: Content
  @ViewBuilder let foot: Foot

  var body: some View {
    ZStack {
      ModeScenery(id: mode.id).ignoresSafeArea()
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          Text((mode.beta ? mode.name + " · " + gameText("Beta") : mode.name).uppercased())
            .font(.setup(14, .heavy)).tracking(1.1).foregroundStyle(Color.setupMuted)
          Text(title).font(.setupDisplay(32)).padding(.bottom, 2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
          content
          HStack(spacing: 18 * HandScale.of) { foot }.setupSection()
        }
        .environment(\.handCard, true)
        .foregroundStyle(Color.setupInk)
        .environment(\.colorScheme, .light)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 14)
        .background(Color.setupPaper, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.setupInk, lineWidth: 3))
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.setupInk).offset(x: 6, y: 6))
        .frame(maxWidth: widest * HandScale.of)
        .padding(.horizontal, 24).padding(.vertical, 14)
        .frame(maxWidth: .infinity)
      }
      .scrollBounceBehavior(.basedOnSize)
      .defaultScrollAnchor(.center, for: .alignment)
    }
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
  }
}

/// A mode's own picture over the whole screen, dimmed as on the web's `.mode-games-scrim`.
struct ModeScenery: View {
  let id: String
  @Environment(\.displayScale) private var scale
  var body: some View {
    GeometryReader { room in
      let size = CGSize(width: room.size.width * scale, height: room.size.height * scale)
      if let image = HomeArt.scenery(id, size: size) {
        Image(decorative: image, scale: scale).resizable()
      }
    }
    .overlay(Color(red: 33 / 255, green: 27 / 255, blue: 27 / 255).opacity(0.38))
    .accessibilityHidden(true)
  }
}

extension Color {
  private static func paint(_ p: SkinPaint) -> Color { Color(.sRGB, red: p.r, green: p.g, blue: p.b, opacity: p.a) }
  static let setupInk = paint(SceneSkin.day.ink)
  static let setupPaper = paint(SceneSkin.day.paper)
  static let setupGo = paint(SceneSkin.day.accent)
  static let setupMuted = paint(SceneSkin.day.muted)
}
extension View {
  /// The remote's Up and Down reach a row from anywhere under or over it.
  @ViewBuilder func setupSection() -> some View {
    #if os(tvOS)
    focusSection()
    #else
    self
    #endif
  }
}

// The buttons' look, each inside a style that marks what a keyboard, a controller or the
// remote has chosen.
#if os(tvOS)
struct SetupButton: ButtonStyle {
  var go = false, big = false, high: CGFloat = 44
  func makeBody(configuration: Configuration) -> some View { SetupFace(configuration: configuration, look: .button(go: go, big: big, high: high)) }
}
struct SetupLink: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View { SetupFace(configuration: configuration, look: .link) }
}
struct SetupRow: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View { SetupFace(configuration: configuration, look: .row) }
}
struct SetupChoice: ButtonStyle {
  let on: Bool
  let shape: SetupLook.Shape
  func makeBody(configuration: Configuration) -> some View { SetupFace(configuration: configuration, look: .choice(on: on, shape)) }
}
#else
struct SetupButton: PrimitiveButtonStyle {
  var go = false, big = false, high: CGFloat = 44
  func makeBody(configuration: Configuration) -> some View {
    SetupPress(configuration: configuration, look: .button(go: go, big: big, high: high), main: go)
  }
}
struct SetupLink: PrimitiveButtonStyle {
  func makeBody(configuration: Configuration) -> some View { SetupPress(configuration: configuration, look: .link) }
}
struct SetupRow: PrimitiveButtonStyle {
  func makeBody(configuration: Configuration) -> some View { SetupPress(configuration: configuration, look: .row) }
}
struct SetupChoice: PrimitiveButtonStyle {
  let on: Bool
  let shape: SetupLook.Shape
  func makeBody(configuration: Configuration) -> some View { SetupPress(configuration: configuration, look: .choice(on: on, shape)) }
}
private struct SetupPress: View {
  let configuration: PrimitiveButtonStyleConfiguration
  let look: SetupLook
  var main = false
  private struct Look: ButtonStyle {
    let look: SetupLook
    func makeBody(configuration: Configuration) -> some View { SetupFace(configuration: configuration, look: look) }
  }
  var body: some View {
    Button(configuration).buttonStyle(Look(look: look))
      .overlay(HandMarker(main: main, trigger: configuration.trigger).allowsHitTesting(false).accessibilityHidden(true))
  }
}
#endif

enum SetupLook {
  enum Shape { case pill, segment }
  case button(go: Bool, big: Bool, high: CGFloat), link, row, choice(on: Bool, Shape)
}

private struct SetupFace: View {
  let configuration: ButtonStyleConfiguration
  let look: SetupLook
  #if os(tvOS)
  @Environment(\.isFocused) private var focused
  #else
  private let focused = false
  #endif
  @Environment(\.isEnabled) private var enabled
  private var scale: CGFloat { HandScale.of }

  var body: some View {
    let pressed = configuration.isPressed
    Group {
      switch look {
      case .button(let go, let big, let high):
        configuration.label.font(.setupDisplay(big ? 26 : 20)).multilineTextAlignment(.center)
          .padding(.horizontal, 16).padding(.vertical, 6)
          .frame(maxWidth: .infinity, minHeight: (big ? 56 : high) * scale)
          .background(go ? Color.setupGo : Color.setupPaper, in: RoundedRectangle(cornerRadius: 6))
          .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.setupInk, lineWidth: 3))
          .offset(x: pressed ? 3 : 0, y: pressed ? 3 : 0)
          .background(RoundedRectangle(cornerRadius: 6).fill(Color.setupInk).offset(x: 3, y: 3))
      case .link:
        configuration.label.font(.setupDisplay(20))
          .padding(.bottom, 1)
          .overlay(alignment: .bottom) { Rectangle().fill(Color.setupInk).frame(height: 2) }
          .padding(.horizontal, 8)
          .frame(minHeight: 44 * scale)
          .opacity(pressed ? 0.6 : 1)
      case .row:
        configuration.label
          .padding(.horizontal, 12).padding(.vertical, 6)
          .frame(maxWidth: .infinity, minHeight: 72 * scale, alignment: .leading)
          .background(Color.setupInk.opacity(pressed ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 12))
          .compositingGroup()
          .opacity(enabled ? 1 : 0.5)
      case .choice(let on, .pill):
        configuration.label.font(.setup(14, .semibold))
          .foregroundStyle(on ? Color.setupPaper : Color.setupInk)
          .padding(.horizontal, 12).padding(.vertical, 4)
          .frame(minHeight: 34 * scale)
          .background(on ? Color.setupInk : .clear, in: Capsule())
          .overlay(Capsule().strokeBorder(Color.setupInk, lineWidth: 2))
          .padding(.vertical, 5) // 44 to touch
      case .choice(let on, .segment):
        configuration.label.font(.setupDisplay(20))
          .foregroundStyle(on ? Color.setupPaper : Color.setupInk)
          .frame(maxWidth: .infinity, minHeight: 44 * scale)
          .background(on ? Color.setupInk : .clear)
          .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(on ? Color.setupGo : Color.setupInk, lineWidth: focused ? 5 : 0).padding(5))
      }
    }
    .contentShape(Rectangle())
    .overlay { if focused, !inside { FocusRing() } }
    .scaleEffect(focused && !inside ? 1.02 : 1)
  }
  /// A segment is clipped to its row, so its mark is inside it.
  private var inside: Bool { if case .choice(_, .segment) = look { true } else { false } }
}

/// The remote's mark, as HandFace draws it.
private struct FocusRing: View {
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 10).strokeBorder(.black, lineWidth: 5).padding(-4)
      RoundedRectangle(cornerRadius: 13).strokeBorder(.white, lineWidth: 3).padding(-7)
    }
  }
}
#endif

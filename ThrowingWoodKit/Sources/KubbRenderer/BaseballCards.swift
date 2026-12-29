#if os(iOS) || os(tvOS)
import KubbPitch
import SwiftUI

// What Baseball Kubb lays over the pitch (the web's modes/baseball/style.css, in points): the
// big word, the card between halves with the box score, and the choice after the lag.

private let cardWood = Color(red: 0xec / 255, green: 0xd0 / 255, blue: 0x9a / 255)
private let cardGreen = Color(red: 0xcf / 255, green: 0xe6 / 255, blue: 0xb8 / 255)
private let cardPage = Color(red: 0xf7 / 255, green: 0xf0 / 255, blue: 0xde / 255)
private let wordRed = Color(red: 0xff / 255, green: 0x6a / 255, blue: 0x5e / 255)

private func display(_ size: CGFloat) -> Font { .custom("LondrinaSolid-Black", fixedSize: size) }

/// A word over the middle of the pitch: gold, red or paper in a thick ink edge, and a pill
/// under it. It pops in, stands, and goes up and out as its time ends.
struct BaseballWord: View {
  let flash: BaseballFlash
  let size: CGSize
  /// How far the pitch's middle stands from the window's, as the word came up.
  var middle: () -> CGFloat = { 0 }
  @State private var aside: CGFloat = 0
  @Environment(\.accessibilityReduceMotion) private var reduced
  private struct Pose { var opacity = 0.0, scale = 0.7, up = 0.0 }

  /// The web's clamp(64px, 22vmin, 132px), and a smaller one for a long word.
  static func type(_ word: String, in size: CGSize) -> CGFloat {
    let side = min(size.width, size.height) / HandScale.of
    return HandScale.of * (word.count > 8 ? min(112, max(48, side * 0.16)) : min(132, max(64, side * 0.22)))
  }

  var body: some View {
    let ms = Double(flash.ms) / 1000
    let short = size.height <= 480 && size.width > size.height
    VStack(spacing: 6 * HandScale.of) {
      word
      if let sub = flash.sub {
        Text(sub).font(display(18 * HandScale.of)).foregroundStyle(boardPaper).multilineTextAlignment(.center)
          .padding(.horizontal, 14 * HandScale.of).padding(.vertical, 5 * HandScale.of)
          .background(boardInk, in: RoundedRectangle(cornerRadius: 16 * HandScale.of))
          .frame(maxWidth: 420 * HandScale.of)
      }
    }
    .padding(.horizontal, 12)
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("hand.moment")
    .keyframeAnimator(initialValue: Pose()) { [reduced] view, pose in
      view.opacity(reduced ? 1 : pose.opacity).scaleEffect(reduced ? 1 : pose.scale).offset(y: reduced ? 0 : pose.up)
    } keyframes: { _ in
      KeyframeTrack(\.opacity) {
        LinearKeyframe(1, duration: ms * 0.10)
        LinearKeyframe(1, duration: ms * 0.76)
        LinearKeyframe(0, duration: ms * 0.14)
      }
      KeyframeTrack(\.scale) {
        LinearKeyframe(1.06, duration: ms * 0.10)
        LinearKeyframe(1, duration: ms * 0.06)
      }
      KeyframeTrack(\.up) {
        LinearKeyframe(0, duration: ms * 0.86)
        LinearKeyframe(-8, duration: ms * 0.14)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .padding(.top, size.height * (short ? 0.42 : 0.46))
    .offset(x: aside)
    .onAppear { aside = middle() }
    .ignoresSafeArea()
    .allowsHitTesting(false)
  }

  private var word: some View {
    let edge = 5 * HandScale.of
    let text = Text(flash.word.uppercased(with: ScreenWords.shared.locale(english: "en")))
      .font(display(Self.type(flash.word, in: size)))
    return text.foregroundStyle(flash.tone == .good ? boardGold : flash.tone == .bad ? wordRed : boardPaper)
      .background {
        // the web's 10 px stroke behind the letters shows 5 px of ink all round them
        ZStack {
          ForEach(0..<24, id: \.self) { i in
            let a = Double(i) / 24 * 2 * .pi
            text.foregroundStyle(boardInk).offset(x: cos(a) * edge, y: sin(a) * edge)
          }
        }
        .compositingGroup()
        .shadow(color: boardInk.opacity(0.35), radius: 0, x: 4 * HandScale.of, y: 5 * HandScale.of)
        .accessibilityHidden(true)
      }
      .multilineTextAlignment(.center)
      .minimumScaleFactor(0.6)
      .lineLimit(2)
  }
}

/// A paper card at the foot of the pitch, at the right on a phone on its side: `.bb-card`.
private struct BaseballCard<Content: View>: View {
  let size: CGSize
  /// A phone on its side: the card is at the right and smaller (the web's `max-height: 480px`).
  static func short(_ size: CGSize) -> Bool { size.height <= 480 && size.width > size.height }
  @ViewBuilder let content: Content
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var up = false
  var body: some View {
    let short = Self.short(size)
    GeometryReader { area in
      // 12 pt off the edge, or the safe area where that is more
      let edge = area.safeAreaInsets
      placed(short).padding(.leading, max(0, 12 - edge.leading)).padding(.trailing, max(0, 12 - edge.trailing))
    }
  }
  private func placed(_ short: Bool) -> some View {
    ViewThatFits(in: .vertical) {
      card(short)
      ScrollView { card(short) }
    }
    .frame(maxWidth: (short ? 380 : 420) * HandScale.of)
    .offset(y: up || reduced ? 0 : 24).opacity(up || reduced ? 1 : 0)
    .onAppear { withAnimation(.easeOut(duration: 0.22)) { up = true } }
    .padding(.vertical, short ? 8 : 16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: short ? .trailing : .bottom)
    .environment(\.handCard, true)
    .environment(\.colorScheme, .light)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
  }
  private func card(_ short: Bool) -> some View {
    VStack(alignment: .leading, spacing: 0) { content }
      .foregroundStyle(boardInk)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, (short ? 12 : 16) * HandScale.of).padding(.horizontal, (short ? 14 : 16) * HandScale.of)
      .background(boardPaper, in: RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(boardInk, lineWidth: 3))
      .background(RoundedRectangle(cornerRadius: 10).fill(boardInk).offset(x: 5, y: 5))
      .padding(.trailing, 5).padding(.bottom, 5)
  }
}

private struct Eyebrow: View {
  let text: String
  var body: some View {
    Text(text.uppercased(with: ScreenWords.shared.locale(english: "en")))
      .font(.setup(14, .bold)).kerning(0.8).foregroundStyle(cardBrown)
  }
}

/// The card between halves: what ended it, what happened and who bats next. Its button fills
/// as the card's time runs.
struct BaseballHalfCard: View {
  let half: BaseballHalf
  let size: CGSize
  let reading, kept: Bool
  var watched = false
  let box: () -> Void
  let go: () -> Void
  @State private var full = false
  @FocusState private var going: Bool

  var body: some View {
    let short = BaseballCard<EmptyView>.short(size)
    return BaseballCard(size: size) {
      if let eyebrow = half.eyebrow { Eyebrow(text: eyebrow) }
      Text(half.title).font(display((short ? 27 : 32) * HandScale.of)).padding(.top, 2).padding(.bottom, 6)
        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("hand.half")
      VStack(alignment: .leading, spacing: short ? 6 : 10) {
        ForEach(Array(half.rows.enumerated()), id: \.offset) { _, row in
          HStack(spacing: 12) {
            Text(row.mark).font(display((short ? 17 : 20) * HandScale.of)).foregroundStyle(row.tone == .note ? boardPaper : boardInk)
              .frame(width: (short ? 30 : 36) * HandScale.of, height: (short ? 30 : 36) * HandScale.of)
              .background(fill(row.tone), in: RoundedRectangle(cornerRadius: 6))
              .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(boardInk, lineWidth: 3))
              .accessibilityHidden(true)
            Text(row.text).font(.setup(16)).fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      .padding(.top, short ? 8 : 12).padding(.bottom, short ? 12 : 16)
      if !watched { HStack(spacing: 12) {
        // as wide as its words: the way on has the rest
        Button(action: box) { Text(gameText("Box score")).padding(.horizontal, 8).frame(maxHeight: .infinity) }.buttonStyle(HandButton())
          .fixedSize(horizontal: true, vertical: false)
          .accessibilityIdentifier("hand.half.box")
        Button(action: go) {
          // two lines in the longer languages
          Text(half.go).lineSpacing(-3).fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48 * HandScale.of)
            .background(alignment: .leading) {
              if !kept {
                Rectangle().fill(.white.opacity(0.45)).scaleEffect(x: full ? 1 : 0, anchor: .leading).padding(.horizontal, -6)
              }
            }
        }
        .buttonStyle(HandButton(active: true, main: true))
        .focused($going)
        .accessibilityIdentifier("hand.half.go")
      }
      .fixedSize(horizontal: false, vertical: true)
      .textCase(.uppercase) }
    }
    .defaultFocus($going, true)
    .onChange(of: reading) { if !reading { going = true } }
    .onAppear {
      going = true
      withAnimation(.linear(duration: Double(half.ms) / 1000)) { full = true }
    }
  }
  private func fill(_ tone: BaseballHalf.Tone) -> Color {
    switch tone {
    case .run: boardGold
    case .wood: cardWood
    case .next: cardGreen
    case .note: boardInk
    }
  }
}

/// The box score by itself, opened between halves: the game waits while it is read.
struct BaseballBoxPage: View {
  let score: BaseballScore
  let names: [String: String]
  let status: String
  let size: CGSize
  let close: () -> Void

  var body: some View {
    BaseballPage(eyebrow: "Baseball Kubb", title: gameText("Box score"), titleID: "hand.box.title", status: status, size: size) {
      BaseballFinal(score: score, names: names, winner: nil)
    } foot: {
      Button(gameText("Back to the game"), action: close)
        .buttonStyle(HandButton(active: true, main: true)).accessibilityIdentifier("hand.half.back")
        .textCase(.uppercase)
    }
  }
}

/// Baseball's page, over the whole of a phone and a card on a wide screen (`.bb-page`).
struct BaseballPage<Content: View, Foot: View>: View {
  let eyebrow, title, titleID: String
  let status: String?
  let size: CGSize
  @ViewBuilder let content: Content
  @ViewBuilder let foot: Foot

  var body: some View {
    let wide = size.width >= 700 && size.height >= 600
    ZStack {
      boardInk.opacity(0.45).ignoresSafeArea()
      VStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 5) {
          Eyebrow(text: eyebrow)
          Text(title).font(display(38 * HandScale.of)).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader).accessibilityIdentifier(titleID)
          if let status { Text(status).font(.setup(16)).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        .background { cardWood.ignoresSafeArea(edges: wide ? [] : [.top, .horizontal]) }
        Rectangle().fill(boardInk).frame(height: 3)
        ViewThatFits(in: .vertical) {
          middle
          ScrollView { middle }
        }
        .frame(maxHeight: wide ? nil : .infinity, alignment: .top)
        foot.padding(.horizontal, 16).padding(.vertical, 12)
      }
      .foregroundStyle(boardInk)
      .background { cardPage.ignoresSafeArea(edges: wide ? [] : .all) }
      .overlay { if wide { RoundedRectangle(cornerRadius: 10).strokeBorder(boardInk, lineWidth: 3) } }
      .clipShape(RoundedRectangle(cornerRadius: wide ? 10 : 0).inset(by: wide ? 0 : -200))
      .background { if wide { RoundedRectangle(cornerRadius: 10).fill(boardInk).offset(x: 6, y: 6) } }
      .frame(maxWidth: wide ? 600 * HandScale.of : .infinity)
      .padding(wide ? 24 : 0)
    }
    .environment(\.handCard, true)
    .environment(\.colorScheme, .light)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
  }
  private var middle: some View { VStack(alignment: .leading, spacing: 16) { content }.padding(16) }
}

/// The whole screen's size as it is now: a phone can be turned while a card is up.
private struct WholeScreen<Content: View>: View {
  @ViewBuilder let content: (CGSize) -> Content
  var body: some View {
    GeometryReader { area in
      let edge = area.safeAreaInsets
      content(CGSize(width: area.size.width + edge.leading + edge.trailing, height: area.size.height + edge.top + edge.bottom))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
}

/// The lag's winner chooses: away bats first, home last.
struct BaseballChoice: View {
  let bat: (_ first: Bool) -> Void
  var body: some View { WholeScreen { card($0) } }
  private func card(_ size: CGSize) -> some View {
    let short = BaseballCard<EmptyView>.short(size)
    return BaseballCard(size: size) {
      Eyebrow(text: gameText("The lag"))
      Text(gameText("You won the lag")).font(display((short ? 27 : 32) * HandScale.of)).padding(.top, 2).padding(.bottom, 6)
        .accessibilityAddTraits(.isHeader)
      Text(gameText("Your baton came to rest closest to the king.")).font(.setup(16))
        .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 12) {
        side(gameText("Away", sense: "baseball"), gameText("Bat first"), first: true, short: short)
        side(gameText("Home", sense: "baseball"), gameText("Bat last"), first: false, short: short)
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding(.top, short ? 10 : 14).padding(.bottom, short ? 8 : 12)
      Text(gameText("Home bats in the bottom of each inning, so home has the last word."))
        .font(.setup(14)).foregroundStyle(cardBrown).fixedSize(horizontal: false, vertical: true)
    }
  }
  private func side(_ title: String, _ line: String, first: Bool, short: Bool) -> some View {
    Button { bat(first) } label: {
      VStack(spacing: 4) {
        Text(title.uppercased(with: ScreenWords.shared.locale(english: "en"))).font(display(26 * HandScale.of))
        Text(line).font(.setup(15, .bold)).textCase(nil)
      }
      .frame(minHeight: (short ? 60 : 72) * HandScale.of)
    }
    .buttonStyle(HandButton(active: !first, main: !first))
    .accessibilityLabel(title + ": " + line)
    .accessibilityIdentifier(first ? "hand.batFirst" : "hand.batLast")
  }
}

/// All of it, over a baseball game: what stands now, and the touch that ends a word.
struct BaseballOverlay: View {
  let moments: BaseballMoments
  let need: MatchNeed?
  let names: [String: String]
  /// The sides in a sentence: "Your side" where several play on it.
  let said: [String: String]
  let board: PitchSession
  /// A room's display: nobody there presses anything, and the card goes by itself.
  var watched = false

  /// A wide screen draws the pitch off its own middle: the words stand over the king (the
  /// web's flashEl).
  private func aside(_ size: CGSize) -> CGFloat {
    guard let king = board.scene.projection(size, board.shownCamera).project(V3(0, 4, 0)) else { return 0 }
    return BaseballWords.aside(king: king.x, in: size)
  }

  private func words(_ shown: BaseballMoments.Shown) -> BaseballWords {
    BaseballWords(score: shown.score) { [said] in said[$0] ?? "" }
  }
  var body: some View { WholeScreen { layers($0) } }
  private func layers(_ size: CGSize) -> some View {
    ZStack {
      if let shown = moments.shown {
        switch shown.step {
        case .word(let event):
          if let flash = words(shown).flash(event) {
            Color.clear.contentShape(Rectangle()).ignoresSafeArea()
              #if !os(tvOS)
              .onTapGesture { moments.skip() }
              #endif
              .accessibilityHidden(true)
            BaseballWord(flash: flash, size: size, middle: { aside(size) }).id(shown.id)
          }
        case .half(let event):
          if let half = words(shown).halfCard(event, need: need) {
            BaseballHalfCard(half: half, size: size, reading: moments.reading, kept: moments.kept, watched: watched, box: { moments.read(true) }, go: { moments.skip() })
              .id(shown.id)
              // the keys and a controller go to the page over it
              .disabled(moments.reading)
              .accessibilityHidden(moments.reading)
            if moments.reading {
              BaseballBoxPage(score: shown.score, names: names, status: words(shown).status(nil), size: size) { moments.read(false) }
            }
          }
        }
      } else if let opening = moments.opening, case .word(let event) = opening.step {
        BaseballWord(flash: words(opening).opening(chooser: event.side ?? "A"), size: size, middle: { aside(size) }).id(opening.id)
      }
    }
  }
}
#endif

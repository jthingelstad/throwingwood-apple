#if os(iOS) || os(tvOS)
import KubbPitch
import SwiftUI

// What Baseball Kubb lays over the pitch (the web's modes/baseball/style.css, in points): the
// big word, the card between halves with the box score, and the choice after the lag.

private let cardBrown = Color(red: 0x5b / 255, green: 0x4a / 255, blue: 0x2c / 255)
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
    .keyframeAnimator(initialValue: Pose()) { view, pose in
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
  @ViewBuilder let content: Content
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var up = false
  var body: some View {
    let short = size.height <= 480 && size.width > size.height
    ViewThatFits(in: .vertical) {
      card
      ScrollView { card }
    }
    .frame(maxWidth: (short ? 380 : 420) * HandScale.of)
    .offset(y: up || reduced ? 0 : 24).opacity(up || reduced ? 1 : 0)
    .onAppear { withAnimation(.easeOut(duration: 0.22)) { up = true } }
    .padding(.horizontal, 12).padding(.vertical, short ? 8 : 16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: short ? .trailing : .bottom)
    .environment(\.handCard, true)
    .environment(\.colorScheme, .light)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
  }
  private var card: some View {
    VStack(alignment: .leading, spacing: 0) { content }
      .foregroundStyle(boardInk)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(16 * HandScale.of)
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
      .font(.system(size: 14 * HandScale.of, weight: .bold)).kerning(0.8).foregroundStyle(cardBrown)
  }
}

/// The card between halves: what ended it, what happened and who bats next. Its button fills
/// as the card's time runs.
struct BaseballHalfCard: View {
  let half: BaseballHalf
  let size: CGSize
  let reading, kept: Bool
  let box: () -> Void
  let go: () -> Void
  @State private var full = false
  @FocusState private var going: Bool

  var body: some View {
    BaseballCard(size: size) {
      if let eyebrow = half.eyebrow { Eyebrow(text: eyebrow) }
      Text(half.title).font(display(32 * HandScale.of)).padding(.top, 2).padding(.bottom, 6)
        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("hand.half")
      VStack(alignment: .leading, spacing: 10) {
        ForEach(Array(half.rows.enumerated()), id: \.offset) { _, row in
          HStack(spacing: 12) {
            Text(row.mark).font(display(20 * HandScale.of)).foregroundStyle(row.tone == .note ? boardPaper : boardInk)
              .frame(width: 36 * HandScale.of, height: 36 * HandScale.of)
              .background(fill(row.tone), in: RoundedRectangle(cornerRadius: 6))
              .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(boardInk, lineWidth: 3))
              .accessibilityHidden(true)
            Text(row.text).font(.system(size: 16 * HandScale.of)).fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      .padding(.top, 12).padding(.bottom, 16)
      HStack(spacing: 12) {
        Button(gameText("Box score"), action: box).buttonStyle(HandButton())
          .accessibilityIdentifier("hand.half.box")
        Button(action: go) {
          Text(half.go).frame(maxWidth: .infinity, minHeight: 48 * HandScale.of)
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
      .textCase(.uppercase)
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
    let wide = size.width >= 700 && size.height >= 600
    ZStack {
      boardInk.opacity(0.45).ignoresSafeArea()
      VStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 5) {
          Eyebrow(text: "Baseball Kubb")
          Text(gameText("Box score")).font(display(38 * HandScale.of)).accessibilityAddTraits(.isHeader)
          Text(status).font(.system(size: 16 * HandScale.of))
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        .background { cardWood.ignoresSafeArea(edges: wide ? [] : [.top, .horizontal]) }
        Rectangle().fill(boardInk).frame(height: 3)
        ViewThatFits(in: .vertical) {
          tables
          ScrollView { tables }
        }
        .frame(maxHeight: wide ? nil : .infinity, alignment: .top)
        Button(gameText("Back to the game"), action: close)
          .buttonStyle(HandButton(active: true, main: true)).accessibilityIdentifier("hand.half.back")
          .textCase(.uppercase)
          .padding(.horizontal, 16).padding(.vertical, 12)
      }
      .foregroundStyle(boardInk)
      .background { cardPage.ignoresSafeArea(edges: wide ? [] : .all) }
      .overlay { if wide { RoundedRectangle(cornerRadius: 10).strokeBorder(boardInk, lineWidth: 3) } }
      .clipShape(RoundedRectangle(cornerRadius: wide ? 10 : 0).inset(by: wide ? 0 : -200))
      .frame(maxWidth: wide ? 600 * HandScale.of : .infinity)
      .padding(wide ? 24 : 0)
    }
    .environment(\.handCard, true)
    .environment(\.colorScheme, .light)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
  }
  private var tables: some View {
    VStack(alignment: .leading, spacing: 16) { BaseballFinal(score: score, names: names, winner: nil) }.padding(16)
  }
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
    BaseballCard(size: size) {
      Eyebrow(text: gameText("The lag"))
      Text(gameText("You won the lag")).font(display(32 * HandScale.of)).padding(.top, 2).padding(.bottom, 6)
        .accessibilityAddTraits(.isHeader)
      Text(gameText("Your baton came to rest closest to the king.")).font(.system(size: 16 * HandScale.of))
        .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 12) {
        side(gameText("Away", sense: "baseball"), gameText("Bat first"), first: true)
        side(gameText("Home", sense: "baseball"), gameText("Bat last"), first: false)
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding(.top, 14).padding(.bottom, 12)
      Text(gameText("Home bats in the bottom of each inning, so home has the last word."))
        .font(.system(size: 14 * HandScale.of)).foregroundStyle(cardBrown).fixedSize(horizontal: false, vertical: true)
    }
  }
  private func side(_ title: String, _ line: String, first: Bool) -> some View {
    Button { bat(first) } label: {
      VStack(spacing: 4) {
        Text(title.uppercased(with: ScreenWords.shared.locale(english: "en"))).font(display(26 * HandScale.of))
        Text(line).font(.system(size: 15 * HandScale.of, weight: .bold))
      }
      .frame(minHeight: 72 * HandScale.of)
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

  private func words(_ shown: BaseballMoments.Shown) -> BaseballWords {
    BaseballWords(score: shown.score) { [names] in names[$0] ?? "" }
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
            BaseballWord(flash: flash, size: size).id(shown.id)
          }
        case .half(let event):
          if let half = words(shown).halfCard(event, need: need) {
            BaseballHalfCard(half: half, size: size, reading: moments.reading, kept: moments.kept, box: { moments.read(true) }, go: { moments.skip() })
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
        BaseballWord(flash: words(opening).opening(chooser: event.side ?? "A"), size: size).id(opening.id)
      }
    }
  }
}
#endif

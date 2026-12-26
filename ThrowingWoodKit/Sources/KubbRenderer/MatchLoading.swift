#if os(iOS) || os(tvOS)
import KubbPitch
import SwiftUI

/// The page over a match arrived at part way until it is made again from its log (the web's
/// .loading.match-loading): the game's name on grass, and what it is doing.
public struct MatchLoading: View {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var bright = false

  public init() {}

  public var body: some View {
    GeometryReader { area in
      // clamp(64px, 16vw, 140px)
      let type = min(140, max(64, area.size.width * 0.16))
      VStack(spacing: 10) {
        VStack(spacing: 0) {
          line("Kubb", type, boardPaper)
          line("Throwing Wood", type * 0.36, Color(red: 0xec / 255, green: 0xd0 / 255, blue: 0x9a / 255))
        }
        Text(gameText("Setting out the pitch..."))
          .font(.custom("Inter", fixedSize: 16).weight(.bold)).tracking(0.64)
          .foregroundStyle(boardPaper)
          .opacity(reduced || bright ? 1 : 0.55)
          .animation(reduced ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: bright)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .background(Color(red: 0x4f / 255, green: 0x9a / 255, blue: 0x3b / 255))
    .ignoresSafeArea()
    .onAppear { bright = true }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("match-loading")
  }

  /// A line of the name: 1.5 points of ink round the letters, and its shadow under them.
  private func line(_ words: String, _ size: CGFloat, _ fill: Color) -> some View {
    let text = Text(verbatim: words).font(.custom("LondrinaSolid-Black", fixedSize: size))
    return text.foregroundStyle(fill)
      .background {
        ZStack {
          text.foregroundStyle(boardInk).offset(x: 6, y: 6)
          ForEach(0..<12, id: \.self) { step in
            let a = Double(step) * .pi / 6
            text.foregroundStyle(boardInk).offset(x: cos(a) * 1.5, y: sin(a) * 1.5)
          }
        }
        .accessibilityHidden(true)
      }
      .frame(height: size * 0.9)
  }
}
#endif

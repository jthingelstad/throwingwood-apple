import KubbRenderer
import SwiftUI

/// What the words over the throw stand clear of (the web's hud.js CUE_UNDER): the score
/// strip and its pill, the turn's cue, the verdict, who has gone, Practice's buttons.
private struct CueClear: PreferenceKey {
  static let defaultValue: [Anchor<CGRect>] = []
  static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) { value += nextValue() }
}

extension View {
  func cueClear() -> some View { anchorPreference(key: CueClear.self, value: .bounds) { [$0] } }
  /// The words that teach the throw, over a match or a practice.
  func throwCue(_ model: GameModel) -> some View { modifier(ThrowCue(model: model)) }
}

private struct ThrowCue: ViewModifier {
  let model: GameModel
  @Environment(\.screenGeometry) private var screen

  private var foot: Bool {
    CuePlace.foot(screen.size, practice: model.screen == .practice, swinging: model.throwStep != nil)
  }

  func body(content: Content) -> some View {
    content
      .overlayPreferenceValue(CueClear.self) { marks in
        GeometryReader { all in
          if let cue = model.throwCue, !model.emoteOpen {
            CueLayout(size: screen.size, safe: screen.safe, under: marks.map { all[$0] }, foot: foot) {
              plate(HandWords.selected.teach(cue))
            }
          }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
      }
      .onChange(of: model.throwCue) { _, cue in
        if cue == nil { model.cueBottom = nil }
        // the two taps are said as steps already (GameView)
        guard let cue, !cue.swinging, UIAccessibility.isVoiceOverRunning else { return }
        AccessibilityNotification.Announcement(HandWords.selected.teach(cue)).post()
      }
  }

  private func plate(_ words: String) -> some View {
    Text(words)
      .font(bodyFont(CuePlace.font(screen.size), .bold))
      .multilineTextAlignment(.center)
      .foregroundStyle(Color.woodPaper)
      .padding(.horizontal, 14).padding(.vertical, 8)
      .background(Color.woodInk, in: RoundedRectangle(cornerRadius: 16))
      .accessibilityIdentifier("throw-cue")
      // the far side's emote goes under it (the web's --cue-b)
      .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { model.cueBottom = $0 }
  }
}

/// CuePlace, for a plate as large as its words.
private struct CueLayout: Layout {
  let size: CGSize, safe: ScreenInsets, under: [CGRect], foot: Bool
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    proposal.replacingUnspecifiedDimensions(by: size)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    guard let plate = subviews.first else { return }
    let fit = plate.sizeThatFits(ProposedViewSize(width: CuePlace.most(size, foot: foot), height: nil))
    let at = CuePlace.frame(fit, size: size, safe: safe, under: under, foot: foot)
    plate.place(at: CGPoint(x: bounds.minX + at.minX, y: bounds.minY + at.minY), proposal: ProposedViewSize(fit))
  }
}

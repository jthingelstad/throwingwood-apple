import KubbRenderer
import SwiftUI

/// The picture beside a name wherever a player acts on a pitch (3.0, web #403, the web's
/// `faceImg`): a signed-in member's card avatar, a bot's level avatar, or a guest's grey
/// mark (the Park king, greyed, as the Player board shows a guest). Shared by the iPhone,
/// iPad and Apple TV. Decorative: the name beside it says who.
struct FacePicture: View {
  let face: PitchFace
  var size: CGFloat = 24
  @Environment(\.displayScale) private var scale
  var body: some View {
    Group {
      if let image = Art.face(face, points: size, scale: scale) {
        Image(decorative: image, scale: 1).resizable().interpolation(.high)
      } else {
        Circle().fill(Color.gray.opacity(0.3))
      }
    }
    .grayscale(face == .guest ? 1 : 0)
    .opacity(face == .guest ? 0.5 : 1)
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

/// Names with their faces, wrapping as words do (the watch card's teams and watchers).
struct FacedNames: View {
  let names: [(id: String, name: String, face: PitchFace?)]
  var size: CGFloat = 22
  var body: some View {
    FaceFlow(spacing: 10) {
      ForEach(names, id: \.id) { n in
        HStack(spacing: 4) {
          if let face = n.face { FacePicture(face: face, size: size) }
          Text(n.name)
        }
      }
    }
  }
}

/// A row that wraps its items onto more lines where they do not fit.
struct FaceFlow: Layout {
  var spacing: CGFloat = 8
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? .infinity
    var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
    for s in subviews {
      let size = fit(s, width)
      if x > 0, x + size.width > width {
        y += line + spacing / 2
        x = 0
        line = 0
      }
      x += size.width + spacing
      line = max(line, size.height)
      widest = max(widest, x - spacing)
    }
    return CGSize(width: min(widest, width), height: y + line)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
    for s in subviews {
      let size = fit(s, bounds.width)
      if x > bounds.minX, x + size.width > bounds.maxX {
        y += line + spacing / 2
        x = bounds.minX
        line = 0
      }
      s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
      x += size.width + spacing
      line = max(line, size.height)
    }
  }
  /// An item's own size, or, wider than the row, its size at the row's width so its
  /// words wrap inside it rather than run past the pill.
  private func fit(_ s: LayoutSubview, _ width: CGFloat) -> CGSize {
    let ideal = s.sizeThatFits(.unspecified)
    guard width.isFinite, ideal.width > width else { return ideal }
    let wrapped = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
    return CGSize(width: min(wrapped.width, width), height: wrapped.height)
  }
}

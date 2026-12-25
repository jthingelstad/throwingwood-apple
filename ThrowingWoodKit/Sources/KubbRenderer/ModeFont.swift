import SwiftUI

/// The modes' two faces, the web's: Inter to read and Londrina Solid to shout. Sizes are the
/// web's px, half as large again on a TV.
extension Font {
  @MainActor static func setup(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .custom("Inter", size: size * HandScale.of, relativeTo: .body).weight(weight)
  }
  @MainActor static func setupDisplay(_ size: CGFloat) -> Font {
    .custom("LondrinaSolid-Black", size: size * HandScale.of, relativeTo: .title)
  }
  /// Inter where the text's box is measured, so it keeps its size.
  static func plate(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .custom("Inter", fixedSize: size).weight(weight)
  }
}

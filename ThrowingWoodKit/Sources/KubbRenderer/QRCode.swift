import CoreImage.CIFilterBuiltins
import SwiftUI

/// The join link as a QR code, black on white with its quiet zone (the screensaver's on
/// the paper colour, which a TV left on is kinder to than white).
public struct QRCode: View {
  private let text: String, ground: Color, small: Bool
  /// `small`: the lowest error correction, which draws the same link in fewer, bigger squares.
  public init(text: String, ground: Color = .white, small: Bool = false) {
    (self.text, self.ground, self.small) = (text, ground, small)
  }
  public var body: some View {
    if let image = Self.image(text, level: small ? "L" : "M") {
      Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFit()
        .colorMultiply(ground)
        // (a rectangle: a colour alone runs on to the screen's edge from the unsafe area)
        .padding(small ? 0 : ground == .white ? 24 : 14).background { Rectangle().fill(ground) }
    }
  }
  private static func image(_ text: String, level: String) -> CGImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(text.utf8)
    filter.correctionLevel = level
    guard let out = filter.outputImage else { return nil }
    return CIContext().createCGImage(out, from: out.extent)
  }
}

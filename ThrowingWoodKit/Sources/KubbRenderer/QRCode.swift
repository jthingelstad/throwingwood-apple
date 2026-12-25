import CoreImage.CIFilterBuiltins
import SwiftUI

/// The join link as a QR code, black on white with its quiet zone (the screensaver's on
/// the paper colour, which a TV left on is kinder to than white).
public struct QRCode: View {
  private let text: String, ground: Color
  public init(text: String, ground: Color = .white) { (self.text, self.ground) = (text, ground) }
  public var body: some View {
    if let image = Self.image(text) {
      Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFit()
        .colorMultiply(ground)
        .padding(ground == .white ? 24 : 14).background(ground)
    }
  }
  private static func image(_ text: String) -> CGImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(text.utf8)
    filter.correctionLevel = "M"
    guard let out = filter.outputImage else { return nil }
    return CIContext().createCGImage(out, from: out.extent)
  }
}

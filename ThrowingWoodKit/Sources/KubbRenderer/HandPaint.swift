import CoreGraphics

/// The web's drawing of the throw with the hand (Places.json "hand", which
/// scripts/vendor-places.sh writes from the web's source): its colours and its outlines.
struct HandPaint: Decodable {
  typealias Hex = Places.Hex
  struct Contact: Decodable { let fill, edge: Hex }
  /// Light, the colour itself and its shade, across the part.
  struct Skin: Decodable { let across: [Hex]; let shade: Hex }
  struct Wood: Decodable {
    let shade, top, light, endShade, end, ring, grain, bevel, under: Hex
    /// How much of `under` darkens the wood below the fingers.
    let underAlpha: CGFloat
    /// The baton's grain, an outline.
    let lines: Line
  }
  /// One solid part: its outline, and the outline of the shade over it.
  struct Part: Decodable { let d: Line; var by: Line? = nil }
  struct Parts: Decodable { let arm, thumb, sleeve, cuff, baton, kubb: Part }
  /// THROW's small baton, and the stripes of POWER.
  struct Button: Decodable { let baton, stripes: [Hex] }

  /// Where the last throw first touched.
  let contact: Contact
  let ink, release, good, bad: Hex
  let skin, sleeve: Skin
  let wood: Wood
  let parts: Parts
  /// Each finger's middle, and its two ends.
  let fingers: [[CGFloat]]
  let button: Button

  /// An SVG path, read once.
  struct Line: Decodable, @unchecked Sendable {  // never changed once read
    let path: CGPath
    init(from decoder: Decoder) throws {
      let d = try decoder.singleValueContainer().decode(String.self)
      guard let read = VectorArt.path(d) else {
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: d))
      }
      path = read
    }
  }

  /// None when the file cannot be read: the hand is then not drawn.
  static let read: HandPaint? = try? Places.read("hand")
}

extension Places.Hex {
  var cg: CGColor { ThrowHud.rgb(UInt32(rgb)) }
}

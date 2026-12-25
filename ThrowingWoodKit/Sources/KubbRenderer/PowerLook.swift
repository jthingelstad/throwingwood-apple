import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

/// Power Kubb's look as the web has it: the moves' icons, the colours of the tray, of the
/// aiming of a move and of the moves on the pitch, and the timings of the meter's moments.
/// `scripts/vendor-power-art.sh` reads them from the web's src/modes/power/ into
/// `PowerArt/`; nothing of it is typed here.
enum PowerLook {
  struct File: Decodable {
    struct Icon: Decodable { let path, sha256: String }
    let web: String
    let icons: [String: Icon]
    let colors: [String: [Double]]
    let shade, fire: [[Double]]
    let tune: [String: Double]
    /// An amount's type by how much it is (hud.js `tune.size`).
    let sizes: [String: Double]?
    /// How long each moment on the pitch lasts, s (fx.js `LIFE`).
    let life: [String: Double]?
    /// The Forge's colours, each a list in the web's order, and its sizes (forge.js `PAINT`
    /// and `tune`).
    struct Forge: Decodable {
      let colors: [String: [[Double]]]
      let tune: [String: Double]
      /// The forged iron: the tones of the kubbs, the king and the stakes, the outlines and
      /// each side's band, and the seam where the fire shows (`IRON` and `FORGE_PAINT`).
      struct Iron: Decodable {
        struct Band: Decodable { let from, to: Double, color: [Double] }
        let wood, king, stake, colors: [String: [Double]]
        let bands: [Band]
      }
      let iron: Iron?
    }
    let forge: Forge?
  }

  static let folder = "PowerArt"
  /// Where the vendored files are in this build.
  static var directory: URL? { Bundle.module.url(forResource: folder, withExtension: nil) }
  static let file: File? = {
    guard let url = Bundle.module.url(forResource: "look", withExtension: "json", subdirectory: folder),
      let data = try? Data(contentsOf: url)
    else { return nil }
    return try? JSONDecoder().decode(File.self, from: data)
  }()

  private static func paint(_ c: [Double]?) -> Color {
    guard let c, c.count == 4 else { return .clear }
    return Color(.sRGB, red: c[0] / 255, green: c[1] / 255, blue: c[2] / 255, opacity: c[3])
  }
  /// A colour by the name look.json gives it (`row`, `price`, `pickOk`...).
  static func color(_ name: String) -> Color { paint(file?.colors[name]) }
  /// The shade behind the open tray, from the meter's edge outwards.
  static var shade: [Color] { (file?.shade ?? []).map(paint) }
  /// The fire's tones, the hottest first.
  static var fire: [Color] { (file?.fire ?? []).map(paint) }
  /// One of hud.js's `tune` numbers, as the web has it (seconds, milliseconds or px).
  static func tune(_ name: String) -> Double { file?.tune[name] ?? 0 }

  static var ink: Color { color("ink") }
  static var paper: Color { color("paper") }
  static var gold: Color { color("gold") }

  @MainActor private static var drawn: [String: CGImage] = [:]
  /// A move's icon; one this build has no picture for gets the bolt, as on the web.
  @MainActor static func icon(_ id: String) -> CGImage? {
    let name = file?.icons[id] == nil ? "bolt" : id
    if let image = drawn[name] { return image }
    guard let path = file?.icons[name]?.path,
      let url = Bundle.module.url(forResource: path, withExtension: nil, subdirectory: folder),
      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }
    drawn[name] = image
    return image
  }
}

/// A move's icon at `size` pt.
struct PowerIcon: View {
  let id: String
  let size: CGFloat
  var body: some View {
    if let image = PowerLook.icon(id) {
      Image(decorative: image, scale: 1).resizable().interpolation(.high).frame(width: size, height: size)
    } else {
      Color.clear.frame(width: size, height: size)
    }
  }
}

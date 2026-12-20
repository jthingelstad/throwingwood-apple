import ImageIO
import KubbEngine
import KubbPitch
import KubbRenderer
import SwiftUI

/// Every badge: the site's served `/badges.json` once one is held (3.0; the web's
/// docs/VERSIONS.md "What the Apple apps mirror"), else the newest engine's `badges.list`,
/// read once. Neither shows anything when it fails.
@MainActor enum BadgeDefs {
  /// The served list, observed: a view that read `current` is drawn again when a fetch
  /// brings one (Codex on #239).
  @Observable final class Served {
    var list: BadgeList?
  }
  private static var read: BadgeList??
  private static let served = Served()
  static var current: BadgeList? { served.list ?? engine }
  static var engine: BadgeList? {
    if let read { return read }
    let list = (try? Engine(appVersion: DisplayModel.version)).flatMap { BadgeList.of($0) }
    read = .some(list)
    return list
  }
  /// A good served list, for every screen from now (BadgeCheck).
  static func hold(_ list: BadgeList) { if served.list != list { served.list = list } }
  /// The app's fetch of `/badges.json`, as the hollers' (HollerCheck).
  static let check = BadgeCheck(take: { BadgeDefs.hold($0) })
}

/// A served badge icon (`icon` of `/badges.json`, filled in), for a badge the app has no
/// art for: a plain GET of the site, 200 only, at most 1 MB, kept for the launch.
@MainActor enum ServedBadgeArt {
  private static var kept: [String: CGImage] = [:]
  static func image(_ path: String) async -> CGImage? {
    if let hit = kept[path] { return hit }
    guard let url = URL(string: path, relativeTo: PitchEndpoints.site),
      let data = try? await UpdateCheck.get(url, maxBytes: 1 << 20),
      let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }
    kept[path] = image
    return image
  }
}

/// A badge's icon at a level (2.1.2, the web's badgeImg), or nothing for a badge the art
/// does not have.
struct BadgeIcon: View {
  let badge: String
  let level: String
  var size: CGFloat = 52
  @Environment(\.displayScale) private var scale
  /// The served icon, for a badge the app has no art for (3.0), with the path it was
  /// fetched from: a new list, level or size asks again (Codex on #239).
  @State private var served: (path: String, image: CGImage)?
  var body: some View {
    let bundled = Art.badge(badge, level: level, points: size, scale: scale)
    let path = bundled == nil ? BadgeDefs.current?.iconPath(badge, level: level, px: Double(size * scale)) : nil
    Group {
      if let image = bundled ?? served.flatMap({ $0.path == path ? $0.image : nil }) {
        Image(decorative: image, scale: 1).resizable().interpolation(.high)
      } else {
        Color.clear
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
    .task(id: path) {
      guard let path, served?.path != path else { return }
      if let image = await ServedBadgeArt.image(path) { served = (path, image) }
    }
  }
}

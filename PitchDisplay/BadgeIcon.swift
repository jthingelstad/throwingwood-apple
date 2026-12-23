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
  /// A served badge's picture at the site, nil while no list is held. The engine's list
  /// names no pictures, so none is started to ask it.
  static func iconPath(_ badge: String, level: String, px: Double) -> String? {
    served.list?.iconPath(badge, level: level, px: px)
  }
  static var engine: BadgeList? {
    if let read { return read }
    let list = (try? Engine(appVersion: DisplayModel.version)).flatMap { BadgeList.of($0) }
    read = .some(list)
    return list
  }
  /// A good served list, for every screen from now (BadgeCheck).
  static func hold(_ list: BadgeList) { if served.list != list { served.list = list } }
  /// The app's fetch of `/badges.json`, as the look's (LookCheck).
  static let check = BadgeCheck(take: { BadgeDefs.hold($0) })
}

/// A badge's icon at a level (2.1.2, the web's badgeImg): the site's picture once a copy is
/// kept (`BadgeArt`), else the app's own; nothing for a badge neither has. The site is asked
/// while it is shown, and a new picture takes the old one's place in the same frame.
struct BadgeIcon: View {
  let badge: String
  let level: String
  var size: CGFloat = 52
  var modeBadge = false
  @Environment(\.displayScale) private var scale
  @Environment(\.scenePhase) private var phase
  private struct Ask: Equatable {
    let path: String?
    let active: Bool
  }
  var body: some View {
    // no path before a served list is held: the app's own then
    let path = modeBadge
      ? ModeBadgeGroup.icon(badge, level: level, px: Double(size * scale))
      : BadgeDefs.iconPath(badge, level: level, px: Double(size * scale))
    let kept = path.flatMap { BadgeArt.shared.picture($0).image }
    Group {
      if let image = kept ?? Art.badge(badge, level: level, points: size, scale: scale) {
        Image(decorative: image, scale: 1).resizable().interpolation(.high)
      } else {
        if modeBadge {
          Image(systemName: "medal.fill").resizable().scaledToFit().foregroundStyle(.secondary)
        } else { Color.clear }
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
    // and again each time the app comes to the front: Home's stays on screen for days, and
    // an ask may have found no network (`BadgeArt` keeps to once a day)
    .task(id: Ask(path: path, active: phase == .active)) {
      if let path, phase == .active { await BadgeArt.shared.ask(path) }
    }
  }
}

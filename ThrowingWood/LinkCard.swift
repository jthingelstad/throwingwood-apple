import KubbRenderer
import KubbPitch
import Network
import SwiftUI

/// Whether the device has a network path: a share asked for offline sends nothing and
/// says so. Watched from launch, so the first press already knows.
@MainActor final class NetworkPath {
  static let shared = NetworkPath()
  static let online = Notification.Name("ThrowingWood.networkOnline")
  private(set) var reachable = true
  private let monitor = NWPathMonitor()
  private init() {
    monitor.pathUpdateHandler = { path in
      let ok = path.status == .satisfied
      Task { @MainActor in
        let was = NetworkPath.shared.reachable
        NetworkPath.shared.reachable = ok
        // back online: a pitch waiting out its reconnect backoff tries at once
        if ok && !was { NotificationCenter.default.post(name: NetworkPath.online, object: nil) }
      }
    }
    monitor.start(queue: DispatchQueue(label: "network-path"))
  }
}

extension GameModel {
  /// SHARE on a finished match: the link card for a pitch code and, when known, the
  /// finished match it is for (its number and hash). A match against the bot, once
  /// shared, opens it with its code and tag.
  func openLink(code: String, match: FinishedMatch? = nil, tag: String? = nil) {
    linkCard = MatchLink(code: code, match: match, tag: tag)
    linkReturn = screen
    screen = .link
  }

  /// BACK: to where the card was opened, or, on a pitch that has moved since (a
  /// rematch's lobby, a reconnect), to the pitch's own screen as it is now.
  func closeLink() {
    if let online {
      screen = online.stage == .match ? .match : .pitch
    } else {
      screen = linkReturn
    }
  }

  /// The online winner card's link: a finished pitch whose match carries its replay.
  var onlineLinkCode: String? {
    guard let online, online.controller.finishedWithReplay else { return nil }
    return online.link.code
  }

  /// The highlight reels this app once downloaded (to Caches/reels, before 3.0): nothing
  /// reads them now, so they go.
  static func dropOldReels() {
    try? FileManager.default.removeItem(at: URL.cachesDirectory.appending(path: "reels"))
  }
}

/// The link card (the web's `openShareCard`, its src/ui/cards.js): "Share this match", the
/// link with COPY LINK, and BACK.
struct LinkCard: View {
  let model: GameModel
  let card: MatchLink
  @State private var copied = false

  private var ipad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(LinkWords.title).cardTitle()
      Text(card.link.absoluteString)
        .font(.system(size: 14, design: .monospaced)).textSelection(.enabled)
      if copied { Text(LinkWords.copied).font(bodyFont(14, relativeTo: .footnote)) }
      HStack {
        Button(LinkWords.copyLink) {
          UIPasteboard.general.string = card.link.absoluteString
          copied = true
        }.buttonStyle(WoodButton())
        Spacer(minLength: 0)
        QuietButton(LinkWords.back) { model.closeLink() }
      }
    }
    .cardScreen(width: ipad ? 520 : 400)
  }
}

/// A bar that fills slowly toward the end of the time a check takes and never claims to
/// be done: it is not the server's progress, which the server does not report.
struct SlowBar: View {
  let since: Date
  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { context in
      let t = max(0, context.date.timeIntervalSince(since))
      let f = reviewing ? 0.42 : min(0.94, 1 - exp(-t / 45))
      GeometryReader { box in
        ZStack(alignment: .leading) {
          RoundedRectangle(cornerRadius: 3).fill(Color.woodInk.opacity(0.12))
          RoundedRectangle(cornerRadius: 3).fill(Color.woodGold)
            .frame(width: max(8, box.size.width * f))
            .animation(.linear(duration: 0.5), value: f)
        }
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.woodInk, lineWidth: 2))
      }.frame(height: 16)
    }
    .accessibilityElement().accessibilityLabel(gameText("Checking the match"))
  }
  private var reviewing: Bool {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      ProcessInfo.processInfo.environment["SHARE_REVIEW"] != nil
    #else
      false
    #endif
  }
}

import Foundation

/// The site's served badge list (3.0; the web's docs/VERSIONS.md "/badges.json" and its
/// "What the Apple apps mirror"), fetched as the hollers are (BadgeCheck): a plain GET in an
/// ephemeral session, no cookies, 10 s, 200 only, at most 64 KB, at launch and on coming
/// back to the front once the list last read is 5 minutes old (30 seconds after a failed
/// ask). The last good text is kept on the device and held at launch, before the fetch
/// answers (`giveKept`). A failed fetch, or a text that is not exactly the list's shape
/// (`BadgeList(json:)`), changes nothing: the list held stays (the engine's `badges.list`
/// until a good one comes), and nothing is shown.
@MainActor public final class BadgeCheck {
  public typealias Fetch = @Sendable (URL) async throws -> Data
  static let keptKey = "badges.served"
  static let askedKey = "badges.askedAt"
  static let answeredKey = "badges.answeredAt"

  public let url: URL
  private let store: UserDefaults
  private let fetch: Fetch
  private let now: () -> Date
  private let take: @MainActor (BadgeList) -> Void
  private var asking = false
  private var gaveKept = false

  /// `take` holds a good list for every screen (the app's `BadgeDefs.hold`).
  public init(
    url: URL = PitchEndpoints.badges, store: UserDefaults = .standard,
    fetch: @escaping Fetch = BadgeCheck.plainGet, now: @escaping () -> Date = Date.init,
    take: @escaping @MainActor (BadgeList) -> Void
  ) {
    self.url = url
    self.store = store
    self.fetch = fetch
    self.now = now
    self.take = take
  }

  /// The kept list, held now (at launch, before any is asked).
  public func giveKept() {
    guard !gaveKept else { return }
    gaveKept = true
    guard let text = store.string(forKey: Self.keptKey) else { return }
    if let list = BadgeList(json: text) { take(list) } else { store.removeObject(forKey: Self.keptKey) }
  }

  /// Asks the site when it is time to. True when it asked.
  @discardableResult public func ask() async -> Bool {
    let t = now().timeIntervalSince1970
    let answered = store.double(forKey: Self.answeredKey)
    let asked = store.double(forKey: Self.askedKey)
    let fresh = answered > 0 && t - answered >= 0 && t - answered < 300
    let recent = asked > 0 && t - asked >= 0 && t - asked < 30
    guard !asking, !fresh, !recent else { return false }
    asking = true
    defer { asking = false }
    store.set(t, forKey: Self.askedKey)
    guard let data = try? await fetch(url), data.count <= BadgeList.maxBytes,
      let text = String(data: data, encoding: .utf8), let list = BadgeList(json: text)
    else { return true }
    take(list)
    store.set(text, forKey: Self.keptKey)
    store.set(t, forKey: Self.answeredKey)
    return true
  }

  public static let plainGet: Fetch = { url in try await UpdateCheck.get(url, maxBytes: BadgeList.maxBytes) }
}

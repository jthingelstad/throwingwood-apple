import CryptoKit
import Foundation
import Observation

/// The emotes' catalog and art, from the site (the web's `createEmoteCatalog`; Jamie,
/// 2026-12-14: "I do want to be able to add new ones without an App Store build"). Nothing
/// of it is bundled.
///
/// - The catalog (`PitchEndpoints.emotes`, served with a 5-minute cache) is asked on first
///   need and again once 5 minutes old (`load`). The last good one is kept on the device
///   (Application Support) and held at once, before any ask; a failed ask, or a text this
///   build cannot read (`EmoteCatalog.read`), keeps it.
/// - The art (stills, animations, the bubbles' shells, the button, the chips' icons) is
///   fetched by the catalog's addresses and kept in Caches. Stills and animations are
///   content-addressed (`<id>.<hash>.png`), so a kept file is good for ever; the rest is
///   kept under the catalog's revision. An animation the catalog gives a SHA-256 for is
///   kept only when it matches. A new catalog removes the files it no longer names.
/// - Only the quick eight's animations are fetched ahead (`prefetch`): each is about a MB.
@MainActor @Observable public final class EmoteStore {
  public typealias Fetch = @Sendable (URL, Int) async throws -> Data

  /// The app's, one for every screen.
  public static let shared = EmoteStore()

  /// The catalog is asked again once it is this old (the site's cache).
  public static let fresh: TimeInterval = 300
  /// A piece of art is never larger than this (an animation is about 0.6 to 1.8 MB).
  nonisolated public static let artMaxBytes = 4 << 20

  /// The catalog held now: the newest good one, nil until one is had.
  public private(set) var catalog: EmoteCatalog?

  public let url: URL
  @ObservationIgnored private let folder: URL
  @ObservationIgnored private let keptFile: URL
  @ObservationIgnored private let fetch: Fetch
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private var askedAt: Date?
  @ObservationIgnored private var asking: Task<EmoteCatalog?, Never>?
  @ObservationIgnored private var gaveKept = false
  @ObservationIgnored private var inFlight: [String: Task<Data?, Never>] = [:]
  @ObservationIgnored private let memory = NSCache<NSString, NSData>()

  public init(
    url: URL = PitchEndpoints.emotes,
    folder: URL = URL.cachesDirectory.appending(path: "emotes", directoryHint: .isDirectory),
    kept: URL = URL.applicationSupportDirectory.appending(path: "emotes-catalog.json"),
    fetch: @escaping Fetch = EmoteStore.plainGet, now: @escaping () -> Date = Date.init
  ) {
    self.url = url
    self.folder = folder
    self.keptFile = kept
    self.fetch = fetch
    self.now = now
    memory.totalCostLimit = 24 << 20
  }

  /// The kept catalog, held now (before any ask).
  public func giveKept() {
    guard !gaveKept else { return }
    gaveKept = true
    guard catalog == nil, let data = try? Data(contentsOf: keptFile) else { return }
    if let kept = EmoteCatalog.read(data, url: url) { catalog = kept } else { try? FileManager.default.removeItem(at: keptFile) }
  }

  /// The catalog, asked of the site when none was asked in the last 5 minutes (`again`:
  /// whatever its age). Never throws: the last good one stays.
  @discardableResult public func load(again: Bool = false) async -> EmoteCatalog? {
    giveKept()
    if let asking {
      _ = await asking.value
      return catalog
    }
    if !again, let at = askedAt, catalog != nil, now().timeIntervalSince(at) < Self.fresh, now() >= at {
      return catalog
    }
    let task = Task<EmoteCatalog?, Never> { [weak self, fetch, url] in
      guard let data = try? await fetch(url, EmoteCatalog.maxBytes), let got = EmoteCatalog.read(data, url: url) else {
        return nil
      }
      // kept on the device for the next launch, the cache pruned to what it names; taken
      // here, so every caller waiting on this ask finds it in `catalog` when it resumes
      self?.keep(data, got)
      if let self, got != catalog { catalog = got }
      return got
    }
    asking = task
    askedAt = now()
    _ = await task.value
    if asking == task { asking = nil }
    return catalog
  }

  private func keep(_ data: Data, _ cat: EmoteCatalog) {
    try? FileManager.default.createDirectory(at: keptFile.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: keptFile, options: .atomic)
    prune(cat)
  }

  // MARK: The art

  /// A still's bytes (PNG), kept on the device once fetched; nil when it cannot be had.
  public func still(_ e: Emote) async -> Data? { await art(e.still, sha: nil, bytes: nil) }
  /// An animation's bytes (APNG), checked against the catalog's SHA-256 when it has one.
  public func animation(_ e: Emote) async -> Data? { await art(e.anim, sha: e.sha256, bytes: e.bytes) }
  /// Any other art the catalog names (a shell, the button, a chip icon).
  public func art(_ url: URL) async -> Data? { await art(url, sha: nil, bytes: nil) }

  /// Kept in memory already: drawn at once with no wait.
  public func held(_ url: URL) -> Data? { memory.object(forKey: key(url) as NSString) as Data? }

  /// The quick eight's animations, stills and list bubbles, fetched ahead.
  public func prefetch(_ ids: [String]) {
    guard let catalog else { return }
    var art: Set<URL> = []
    for id in ids {
      guard let e = catalog.emote(id) else { continue }
      Task { _ = await animation(e) }
      art.insert(e.still)
      if let shell = catalog.listShell(for: e) { art.insert(shell) }
    }
    // their stills and bubbles too, so the picker opens drawn
    for u in art { Task { _ = await self.art(u) } }
  }

  private func art(_ address: URL, sha: String?, bytes: Int?) async -> Data? {
    let name = key(address)
    if let data = memory.object(forKey: name as NSString) { return data as Data }
    if let running = inFlight[name] { return await running.value }
    let file = folder.appending(path: name)
    let task = Task<Data?, Never> { [fetch] in
      if let data = await Self.read(file), Self.good(data, sha: sha, bytes: bytes) { return data }
      guard let data = try? await fetch(address, Self.artMaxBytes), Self.good(data, sha: sha, bytes: bytes) else {
        return nil
      }
      await Self.write(data, to: file)
      return data
    }
    inFlight[name] = task
    let data = await task.value
    inFlight[name] = nil
    if let data { memory.setObject(data as NSData, forKey: name as NSString, cost: data.count) }
    return data
  }

  /// A file's name in the cache: a content-addressed path as it is; any other under the
  /// catalog's revision.
  func key(_ address: URL, revision: String? = nil) -> String {
    let parts = address.path.split(separator: "/").map(String.init)
    let tail = parts.suffix(2).joined(separator: "_")
    if address.lastPathComponent.range(of: #"\.[0-9a-f]{12}\.png$"#, options: .regularExpression) != nil { return tail }
    let rev = (revision ?? catalog?.revision ?? "").filter { $0.isLetter || $0.isNumber }
    return "r\(rev)_\(tail)"
  }

  /// Every file the catalog names; the cache's others go.
  private func prune(_ cat: EmoteCatalog) {
    var named = Set(cat.list.flatMap { [key($0.still), key($0.anim)] })
    for u in cat.allShells + [cat.listShell(for: nil), cat.button.url, cat.chipIcon, cat.chipCounter].compactMap({ $0 }) {
      named.insert(key(u, revision: cat.revision))
    }
    let fm = FileManager.default
    for name in (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] where !named.contains(name) {
      try? fm.removeItem(at: folder.appending(path: name))
    }
  }

  nonisolated private static func good(_ data: Data, sha: String?, bytes: Int?) -> Bool {
    guard !data.isEmpty, data.count <= artMaxBytes else { return false }
    if let bytes, data.count != bytes { return false }
    if let sha {
      let hex = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
      return hex == sha
    }
    return true
  }

  nonisolated private static func read(_ file: URL) async -> Data? {
    await Task.detached(priority: .utility) { try? Data(contentsOf: file) }.value
  }

  nonisolated private static func write(_ data: Data, to file: URL) async {
    await Task.detached(priority: .utility) {
      try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try? data.write(to: file, options: .atomic)
    }.value
  }

  /// A plain GET (no cookies, 10 s, 200 only, at most `max` bytes).
  public static let plainGet: Fetch = { url, max in try await UpdateCheck.get(url, maxBytes: max) }
}

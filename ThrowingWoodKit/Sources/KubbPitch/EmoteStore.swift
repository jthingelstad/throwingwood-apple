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
/// - The art (stills, animations, the bubbles' shells, the button) is
///   fetched by the catalog's addresses and kept in Application Support (`keptArt`, not
///   backed up; Caches until 3.1, which iOS may empty, so art came again). Stills and animations are
///   content-addressed (`<id>.<hash>.png`), so a kept file is good for ever; the rest is
///   kept under the catalog's revision. An animation the catalog gives a SHA-256 for is
///   kept only when it matches. A new catalog removes the files it no longer names.
/// - The quick eight's animations are fetched ahead (`prefetch`), and the ready set behind
///   the opening, the rest on Wi-Fi (`GamePreload`).
/// - The sound index (`sound-index.json`, beside the catalog) is asked with the catalog and
///   kept the same way. A sound (a 240 KB WAV, content-addressed `<id>.<hash>.wav`) is
///   fetched with its animation, the first time the emote plays (or ahead with the quick
///   eight while SOUND is on), and kept only when its SHA-256 matches (`sound`). It is
///   given to the pitch only from memory (`heldSound`): one not in yet plays silent.
@MainActor @Observable public final class EmoteStore {
  public typealias Fetch = @Sendable (URL, Int) async throws -> Data

  /// The app's, one for every screen.
  public static let shared = EmoteStore(folder: keptArt())

  /// The catalog is asked again once it is this old (the site's cache).
  public static let fresh: TimeInterval = 300
  /// A piece of art is never larger than this (an animation is about 0.6 to 1.8 MB).
  nonisolated public static let artMaxBytes = 4 << 20

  /// The catalog held now: the newest good one, nil until one is had.
  public private(set) var catalog: EmoteCatalog?
  /// The sound index held now: the newest good one, nil until one is had (all silent).
  public private(set) var sounds: EmoteSoundIndex?

  public let url: URL
  @ObservationIgnored private let folder: URL
  @ObservationIgnored private let keptFile: URL
  @ObservationIgnored private let keptSounds: URL
  @ObservationIgnored private let fetch: Fetch
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private var askedAt: Date?
  @ObservationIgnored private var asking: Task<EmoteCatalog?, Never>?
  @ObservationIgnored private var soundsAsking: Task<Void, Never>?
  @ObservationIgnored private var gaveKept = false
  @ObservationIgnored private var inFlight: [String: Task<Data?, Never>] = [:]
  @ObservationIgnored private let memory = NSCache<NSString, NSData>()
  /// The decoded sounds, not in an NSCache: the system empties one when memory is short, and
  /// an emote whose sound is not held plays silent.
  @ObservationIgnored private var prepared = HeldSamples(limit: 6 << 20)
  @ObservationIgnored private var decoding: [String: Task<[Float]?, Never>] = [:]

  public init(
    url: URL = PitchEndpoints.emotes,
    folder: URL = EmoteStore.artFolder,
    kept: URL = URL.applicationSupportDirectory.appending(path: "emotes-catalog.json"),
    fetch: @escaping Fetch = EmoteStore.plainGet, now: @escaping () -> Date = Date.init
  ) {
    self.url = url
    self.folder = folder
    self.keptFile = kept
    self.keptSounds = kept.deletingLastPathComponent().appending(path: "emotes-sound-index.json")
    self.fetch = fetch
    self.now = now
    memory.totalCostLimit = 24 << 20
  }

  /// Where the art is kept: Application Support, out of the backup.
  nonisolated public static let artFolder = URL.applicationSupportDirectory.appending(path: "emotes", directoryHint: .isDirectory)

  /// The art folder, made ready: the art kept in Caches before 3.1 moved over once, and the
  /// folder kept out of the backup (the site has it all).
  nonisolated public static func keptArt(
    _ folder: URL = artFolder, old: URL = URL.cachesDirectory.appending(path: "emotes", directoryHint: .isDirectory)
  ) -> URL {
    let fm = FileManager.default
    if !fm.fileExists(atPath: folder.path), fm.fileExists(atPath: old.path) {
      try? fm.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
      try? fm.moveItem(at: old, to: folder)
    }
    try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
    try? fm.removeItem(at: old)
    var dir = folder
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? dir.setResourceValues(values)
    return folder
  }

  /// The kept catalog, held now (before any ask).
  public func giveKept() {
    guard !gaveKept else { return }
    gaveKept = true
    if sounds == nil, let data = try? Data(contentsOf: keptSounds) {
      if let kept = EmoteSoundIndex.read(data, url: soundsURL) { sounds = kept } else { try? FileManager.default.removeItem(at: keptSounds) }
    }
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
    // the sound index beside it, asked on its own: it never holds up the catalog, and its
    // failure keeps the last good one (Codex on #285)
    askSounds()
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

  /// The sound index's address, beside the catalog.
  public var soundsURL: URL { EmoteSoundIndex.beside(url) }

  private func askSounds() {
    guard soundsAsking == nil else { return }
    soundsAsking = Task { [weak self, fetch, soundsURL] in
      if let data = try? await fetch(soundsURL, EmoteSoundIndex.maxBytes), let index = EmoteSoundIndex.read(data, url: soundsURL) {
        self?.keepSounds(data, index)
      }
      self?.soundsAsking = nil
    }
  }

  /// The sound index's ask now out, if any, done (the tests).
  func soundsAsked() async { await soundsAsking?.value }

  private func keepSounds(_ data: Data, _ index: EmoteSoundIndex) {
    try? FileManager.default.createDirectory(at: keptSounds.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: keptSounds, options: .atomic)
    if index != sounds { sounds = index }
    // the cache pruned to what the catalog and this index name
    if let catalog { prune(catalog) }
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
  /// Any other art the catalog names (a shell, the button).
  public func art(_ url: URL) async -> Data? { await art(url, sha: nil, bytes: nil) }

  /// An emote's sound (a WAV), only when the index is this catalog's, was made for this
  /// emote's animation, and the file's SHA-256 matches; else nil (it plays silent).
  public func sound(_ e: Emote) async -> Data? {
    guard let s = soundEntry(e) else { return nil }
    guard let data = await art(s.url, sha: s.sha256, bytes: s.bytes) else { return nil }
    // Convert PCM away from the frame callback. Concurrent requests share
    // one conversion and a catalog change cannot substitute a different WAV.
    let soundKey = s.url.absoluteString + "#" + s.sha256
    if prepared[soundKey] == nil {
      let job = decoding[soundKey] ?? Task.detached { EmoteWav.samples(data) }
      decoding[soundKey] = job
      if let samples = await job.value { prepared.hold(samples, for: soundKey) }
      decoding[soundKey] = nil
    }
    return data
  }

  public func heldSamples(_ e: Emote) -> [Float]? {
    guard let s = soundEntry(e) else { return nil }
    let soundKey = s.url.absoluteString + "#" + s.sha256
    return prepared[soundKey]
  }

  /// The sound in memory already, checked: what the pitch plays as the animation starts.
  /// Nil when it is not in yet, or does not check out against the catalog held now.
  public func heldSound(_ e: Emote) -> Data? {
    guard let s = soundEntry(e) else { return nil }
    return held(s.url)
  }

  private func soundEntry(_ e: Emote) -> EmoteSound? {
    guard let catalog, let sounds else { return nil }
    return sounds.sound(for: e, in: catalog)
  }

  /// Kept in memory already: drawn at once with no wait.
  public func held(_ url: URL) -> Data? { memory.object(forKey: key(url) as NSString) as Data? }

  /// The quick eight's animations, stills and list bubbles, fetched ahead; their sounds
  /// too when `sounds` (SOUND is on).
  public func prefetch(_ ids: [String], sounds: Bool = false) {
    guard let catalog else { return }
    var art: Set<URL> = []
    for id in ids {
      guard let e = catalog.emote(id) else { continue }
      Task { _ = await animation(e) }
      if sounds { Task { _ = await sound(e) } }
      art.insert(e.still)
      if let shell = catalog.listShell(for: e) { art.insert(shell) }
    }
    // their stills and bubbles too, so the picker opens drawn
    for u in art { Task { _ = await self.art(u) } }
  }

  /// A file on the device, fetched if it is not (the background fill): never held in
  /// memory. True when it is kept and checks out.
  func stash(_ address: URL, sha: String?, bytes: Int?) async -> Bool {
    await art(address, sha: sha, bytes: bytes, hold: false) != nil
  }

  private func art(_ address: URL, sha: String?, bytes: Int?, hold: Bool = true) async -> Data? {
    let name = key(address)
    if let data = memory.object(forKey: name as NSString) { return data as Data }
    if let running = inFlight[name] {
      // joining another ask (the fill's, which keeps nothing in memory): held here if asked
      let data = await running.value
      if hold, let data { memory.setObject(data as NSData, forKey: name as NSString, cost: data.count) }
      return data
    }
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
    if hold, let data { memory.setObject(data as NSData, forKey: name as NSString, cost: data.count) }
    return data
  }

  /// A file's name in the cache: a content-addressed path as it is; any other under the
  /// catalog's revision.
  func key(_ address: URL, revision: String? = nil) -> String {
    let parts = address.path.split(separator: "/").map(String.init)
    let tail = parts.suffix(2).joined(separator: "_")
    if address.lastPathComponent.range(of: #"\.[0-9a-f]{12}\.(png|wav)$"#, options: .regularExpression) != nil { return tail }
    let rev = (revision ?? catalog?.revision ?? "").filter { $0.isLetter || $0.isNumber }
    return "r\(rev)_\(tail)"
  }

  /// Every file the catalog names; the cache's others go.
  private func prune(_ cat: EmoteCatalog) {
    var named = Set(cat.list.flatMap { [key($0.still), key($0.anim)] })
    for s in (sounds?.sounds.values).map(Array.init) ?? [] { named.insert(key(s.url)) }
    for u in cat.allShells + [cat.listShell(for: nil), cat.button.url].compactMap({ $0 }) {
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

  /// A plain GET (no cookies, 10 s, 200 only, at most `max` bytes). The catalog and the
  /// sound index are asked again with their ETag (`KeptFetch`); the art is kept here.
  public static let plainGet: Fetch = { url, max in
    try await UpdateCheck.get(url, maxBytes: max, kept: max <= KeptFetch.maxKept ? .shared : nil)
  }
}

/// Decoded sounds up to `limit` bytes: past it the ones held longest go first, never the newest.
struct HeldSamples {
  let limit: Int
  private var held: [String: [Float]] = [:]
  private var order: [String] = []
  private(set) var bytes = 0

  init(limit: Int) { self.limit = limit }

  subscript(key: String) -> [Float]? { held[key] }

  mutating func hold(_ samples: [Float], for key: String) {
    drop(key)
    held[key] = samples
    order.append(key)
    bytes += Self.size(samples)
    while bytes > limit, order.count > 1 { drop(order[0]) }
  }

  private mutating func drop(_ key: String) {
    guard let old = held.removeValue(forKey: key) else { return }
    order.removeAll { $0 == key }
    bytes -= Self.size(old)
  }

  private static func size(_ samples: [Float]) -> Int { samples.count * MemoryLayout<Float>.stride }
}

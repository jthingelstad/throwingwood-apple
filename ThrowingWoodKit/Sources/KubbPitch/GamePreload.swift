import Foundation
import Network
import Observation

/// The emotes' art brought onto the device while the opening plays (the web's
/// `src/net/preload.js`; Jamie, 2026-12-15: "we will need those assets. So it would make
/// sense to me that we would bring them local. And only kind of re-download when there's a
/// change in art or a new emote added").
///
/// - The ready set: the catalog, the sound index while SOUND is on, every still, the
///   bubbles' shells, the button, the chips' icons, and the free eight's animations (and
///   sounds while SOUND is on): about 15 MB the first time, nothing but a check after.
/// - Progress is by bytes (`fraction`), a picture counted as 50 KB until it is in. A file
///   that fails counts as done: the opening never waits on the network for ever.
/// - The rest (every other animation and sound) is fetched afterwards one file at a time,
///   only on Wi-Fi or a cable, never in Low Data Mode or Low Power Mode (`mayFill`).
/// - Every file goes through `EmoteStore`, so it is checked, kept by its content address
///   and pruned by the catalog: a file already kept is never fetched again.
@MainActor @Observable public final class GamePreload {
  /// The app's (only the iPhone and iPad app starts it; the TV and Vision Pro have no emotes).
  public static let shared = GamePreload(store: .shared)

  /// A picture's weight until it is in; the catalog's and the sound index's.
  nonisolated static let pictureBytes = 50_000
  nonisolated static let headBytes = 60_000
  /// Files fetched side by side in the ready set.
  nonisolated static let atOnce = 4

  /// What one file is: a picture, an emote's animation or its sound.
  public enum Kind: Equatable, Sendable { case picture, animation, sound }
  public struct Item: Equatable, Sendable {
    public let url: URL
    /// Its weight in the progress.
    public let bytes: Int
    public let kind: Kind
    /// What the file must be, when the catalog or the sound index says.
    public let sha256: String?
    public let size: Int?
  }

  public private(set) var started = false
  public private(set) var finished = false
  public private(set) var done = 0
  public private(set) var total = 0
  /// Filled in the background, for the tests.
  public private(set) var filled = 0

  /// How far along the ready set is, 0 to 1.
  public var fraction: Double { finished ? 1 : total > 0 ? min(1, Double(done) / Double(total)) : 0 }

  @ObservationIgnored private let store: EmoteStore
  @ObservationIgnored private let allowFill: @MainActor () async -> Bool
  @ObservationIgnored private var filling: Task<Void, Never>?

  public init(store: EmoteStore, allowFill: (@MainActor () async -> Bool)? = nil) {
    self.store = store
    self.allowFill = allowFill ?? { await GamePreload.networkAllowsFill() }
  }

  /// Starts the ready set once a launch (`sound`: SOUND is on), then the fill. Returns
  /// when the ready set is in.
  public func start(sound: Bool, fill: Bool = true) async {
    guard !started else { return }
    started = true
    total = Self.headBytes
    await store.load()
    if sound { await store.soundsAsked() }
    guard let cat = store.catalog else {
      finish()
      return
    }
    let sounds = sound ? store.sounds : nil
    let ready = Self.readySet(cat, quick: cat.free, sounds: sounds)
    total = Self.headBytes + ready.reduce(0) { $0 + $1.bytes }
    done = Self.headBytes
    var next = 0
    var workers: [Task<Void, Never>] = []
    for _ in 0..<min(Self.atOnce, ready.count) {
      workers.append(
        Task { @MainActor [weak self] in
          while let self, next < ready.count {
            let item = ready[next]
            next += 1
            _ = await self.store.stash(item.url, sha: item.sha256, bytes: item.size)
            self.done += item.bytes
          }
        })
    }
    for w in workers { await w.value }
    finish()
    guard fill else { return }
    let rest = Self.restSet(cat, quick: cat.free, sounds: sounds)
    filling = Task { @MainActor [weak self] in await self?.fill(rest) }
  }

  private func finish() {
    done = total
    finished = true
  }

  /// The background fill's own task, done (the tests).
  func filled() async { await filling?.value }

  private func fill(_ rest: [Item]) async {
    for item in rest {
      guard !Task.isCancelled, await allowFill() else { return }
      if await store.stash(item.url, sha: item.sha256, bytes: item.size) { filled += 1 }
    }
  }

  /// The ready set (the web's `readySet`): every still, the shells, the button and chips'
  /// icons, then `quick`'s animations and, given the sound index, their sounds.
  nonisolated public static func readySet(_ cat: EmoteCatalog, quick: [String], sounds: EmoteSoundIndex?) -> [Item] {
    var seen = Set<URL>()
    var items: [Item] = []
    func add(_ url: URL?, _ bytes: Int, _ kind: Kind) {
      guard let url, seen.insert(url).inserted else { return }
      items.append(Item(url: url, bytes: bytes, kind: kind, sha256: nil, size: nil))
    }
    for e in cat.list { add(e.still, pictureBytes, .picture) }
    for u in cat.allShells + [cat.listShell(for: nil), cat.button.url, cat.chipIcon, cat.chipCounter] {
      add(u, pictureBytes, .picture)
    }
    for id in quick { if let e = cat.emote(id) { items += emoteItems(e, cat, sounds, &seen) } }
    return items
  }

  /// Everything else the catalog names: the other emotes' animations and sounds.
  nonisolated public static func restSet(_ cat: EmoteCatalog, quick: [String], sounds: EmoteSoundIndex?) -> [Item] {
    var seen = Set(readySet(cat, quick: quick, sounds: sounds).map(\.url))
    return cat.list.flatMap { emoteItems($0, cat, sounds, &seen) }
  }

  nonisolated private static func emoteItems(_ e: Emote, _ cat: EmoteCatalog, _ sounds: EmoteSoundIndex?, _ seen: inout Set<URL>) -> [Item] {
    var items: [Item] = []
    if seen.insert(e.anim).inserted {
      items.append(Item(url: e.anim, bytes: e.bytes ?? 1_000_000, kind: .animation, sha256: e.sha256, size: e.bytes))
    }
    if let s = sounds?.sound(for: e, in: cat), seen.insert(s.url).inserted {
      items.append(Item(url: s.url, bytes: s.bytes, kind: .sound, sha256: s.sha256, size: s.bytes))
    }
    return items
  }

  /// The fill's rule (the web's `mayFill`): Wi-Fi or a cable, not Low Data Mode, not Low
  /// Power Mode.
  nonisolated public static func mayFill(satisfied: Bool, expensive: Bool, constrained: Bool, lowPower: Bool) -> Bool {
    satisfied && !expensive && !constrained && !lowPower
  }

  /// The network now, asked of the system once.
  static func networkAllowsFill() async -> Bool {
    let path = await withCheckedContinuation { (done: CheckedContinuation<NWPath, Never>) in
      let monitor = NWPathMonitor()
      let once = Once()
      monitor.pathUpdateHandler = { path in
        guard once.first() else { return }
        monitor.cancel()
        done.resume(returning: path)
      }
      monitor.start(queue: .global(qos: .utility))
    }
    return mayFill(
      satisfied: path.status == .satisfied, expensive: path.isExpensive, constrained: path.isConstrained,
      lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
  }

  private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false
    func first() -> Bool {
      lock.withLock {
        defer { used = true }
        return !used
      }
    }
  }
}

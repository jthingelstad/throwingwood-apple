import Foundation

// What the app last heard from the api's read calls, kept so a tab shows it at once and
// asks again behind it (stale while revalidate). The web's src/net/read-cache.js (web
// 3.1.11, the owner 2026-12-14: "there is noticable lag from when I open a page before
// the API responses fill in"), number for number: docs/ROOMS-CLIENT.md "Kept answers".
//
//   kept.read(key, wait:, onFresh:) { load }
//       the kept answer at once when there is one (any age up to `keepFor`), else
//       load()'s; an answer older than `freshFor`, or kept from an earlier launch, is
//       asked for again (one ask a key at a time), and onFresh hears that a newer answer
//       that differs from the one shown is kept (read again to have it)
//       wait: the api's answer, never the kept one (and kept for the next)
//   kept.peek(key)          the kept answer or nil
//   kept.put(key, answer)   keep an answer (a write's own answer, a list's first page)
//   kept.setScope(id)       the account these answers belong to (nil signed out): a
//                           change forgets everything kept for another
//   kept.afterWrite(...)    what a write to the api does to them
//   kept.clear()            forget everything, here and on the device
//
// Only reads are kept, and only the calls a tab opens on (`KeptAnswers.keeps`). Every
// write through the account's door forgets them (`AccountAPI.call`): chips after a
// purchase, a pitch after it is followed, are asked for afresh. A signed-out answer
// forgets everything. Answers are kept on the device under the account's id, at most
// `keepFor`, and gone on signing out.

/// Where the kept answers live between launches.
@MainActor public protocol KeptStorage: AnyObject {
  func load() -> KeptAnswers.Snapshot?
  func save(_ snapshot: KeptAnswers.Snapshot)
}

/// Kept in memory only (tests, the TV's guest calls).
@MainActor public final class MemoryKeptStorage: KeptStorage {
  public private(set) var snapshot: KeptAnswers.Snapshot?
  public init(_ snapshot: KeptAnswers.Snapshot? = nil) { self.snapshot = snapshot }
  public func load() -> KeptAnswers.Snapshot? { snapshot }
  public func save(_ snapshot: KeptAnswers.Snapshot) { self.snapshot = snapshot }
}

/// Kept in one file in the app's caches (the system may empty it; nothing is lost but
/// a moment's wait), protected with the device's lock.
@MainActor public final class FileKeptStorage: KeptStorage {
  let url: URL
  public init(url: URL) { self.url = url }
  /// The app's own file: Caches/kept-answers.json.
  public static func app() -> FileKeptStorage {
    let dir = (try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
      ?? URL.temporaryDirectory
    return FileKeptStorage(url: dir.appending(path: "kept-answers.json"))
  }
  public func load() -> KeptAnswers.Snapshot? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    return try? JSONDecoder().decode(KeptAnswers.Snapshot.self, from: data)
  }
  public func save(_ snapshot: KeptAnswers.Snapshot) {
    guard let data = try? JSONEncoder().encode(snapshot) else { return }
    #if os(iOS) || os(tvOS)
      try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    #else
      try? data.write(to: url, options: [.atomic])
    #endif
  }
}

@MainActor public final class KeptAnswers {
  /// Asked again after this (the web's READ_FRESH_MS).
  public nonisolated static let freshFor: TimeInterval = 20
  /// Shown at most this old (the web's READ_KEEP_MS).
  public nonisolated static let keepFor: TimeInterval = 24 * 3600

  /// The account's own answer (`GET account`).
  public nonisolated static let account = "account"
  /// The calls a tab opens on, kept by their path (the web's `cached: true` callers):
  /// the account, chips, badges, the account's pitches and its emotes. Pick a pitch's
  /// first pages are kept by `listKey`.
  public nonisolated static let kept: Set<String> = [account, "account/chips", ChipsCalls.every, "account/badges", "account/emotes"]
  /// Calls that change nothing kept here: questions asked by POST, and the language, which
  /// the app sends right after Home's answer (the web's `afterWrite`).
  nonisolated static let asks: Set<String> = [
    "account/card-token", "account/games/match", "account/chips/match", "account/language",
  ]
  public nonisolated static func keeps(_ path: String) -> Bool { kept.contains(path) }

  /// What is kept on the device: whose answers they are, and each answer with when it was
  /// heard and whose it is.
  public struct Snapshot: Codable, Equatable, Sendable {
    public var scope: String?
    public var entries: [String: Stored]
    public init(scope: String?, entries: [String: Stored]) {
      self.scope = scope
      self.entries = entries
    }
  }
  public struct Stored: Codable, Equatable, Sendable {
    /// The answer's JSON text.
    public var v: String
    /// When it was heard, seconds since 1970.
    public var at: Double
    /// Whose it is (the account's id), nil signed out.
    public var s: String?
  }

  private final class Ask {
    var task: Task<String, Error>?
    var told: [@MainActor () -> Void] = []
  }
  private final class Entry {
    var value: String?
    var at: Double = 0
    /// Asked for since launch: a kept answer from an earlier launch is asked for again
    /// once, whatever its age (another device may have changed it).
    var seen = false
    /// Moves on every put and forget: an ask from before it is dropped.
    var gen = 0
    var pending: Ask?
  }

  private let storage: KeptStorage
  private let now: () -> Date
  private let freshFor: TimeInterval
  private let keepFor: TimeInterval
  private var entries: [String: Entry] = [:]
  /// Moves on every forget: an answer asked for before it is not kept (`stamp`).
  private var epoch = 0
  private var device: [String: Stored]
  /// The account these answers belong to; nil signed out.
  public private(set) var scope: String?

  public init(
    storage: KeptStorage = MemoryKeptStorage(), now: @escaping () -> Date = Date.init,
    freshFor: TimeInterval = KeptAnswers.freshFor, keepFor: TimeInterval = KeptAnswers.keepFor
  ) {
    self.storage = storage
    self.now = now
    self.freshFor = freshFor
    self.keepFor = keepFor
    let snap = storage.load()
    scope = snap?.scope
    device = snap?.entries ?? [:]
  }

  private var clock: Double { now().timeIntervalSince1970 }
  private func persist() { storage.save(Snapshot(scope: scope, entries: device)) }

  private func entry(_ key: String) -> Entry {
    if let e = entries[key] {
      // kept a day at most, in this launch too (Codex on #299)
      if e.value != nil, !(clock - e.at < keepFor) {
        drop(e)
        if device[key] != nil {
          device[key] = nil
          persist()
        }
      }
      return e
    }
    let e = Entry()
    // from the device, when it is this scope's and young enough
    if let o = device[key] {
      if o.s == scope, o.at.isFinite, clock - o.at < keepFor {
        e.value = o.v
        e.at = o.at
      } else {
        device[key] = nil
        persist()
      }
    }
    entries[key] = e
    return e
  }

  /// The kept answer, or nil.
  public func peek(_ key: String) -> JSONNode? {
    entry(key).value.flatMap { try? JSONNode.parse($0) }
  }

  /// Whether there is a kept answer heard in this launch and not yet stale.
  public func young(_ key: String) -> Bool {
    let e = entry(key)
    return e.value != nil && e.seen && clock - e.at < freshFor
  }

  /// Keep an answer.
  public func put(_ key: String, _ answer: JSONNode) { put(key, text: answer.raw.text) }

  /// Where the kept answers stand: taken before an ask, and given back to `put(_:_:since:)`.
  public var stamp: Int { epoch }

  /// Keep an answer asked for at `stamp`, unless a write, a sign out or another account
  /// has forgotten answers since (Codex on #299).
  public func put(_ key: String, _ answer: JSONNode, since stamp: Int) {
    guard stamp == epoch else { return }
    put(key, answer)
  }

  private func put(_ key: String, text: String) {
    let e = entry(key)
    e.value = text
    e.at = clock
    e.seen = true
    e.gen += 1
    device[key] = Stored(v: text, at: e.at, s: scope)
    persist()
  }

  /// Forget everything, here and on the device.
  public func clear() {
    epoch += 1
    for e in entries.values { drop(e) }
    entries = [:]
    device = [:]
    persist()
  }

  /// Forget the kept answers but `keep`'s, here and on the device.
  public func forget(keeping keep: Set<String> = []) {
    epoch += 1
    for (key, e) in entries where !keep.contains(key) {
      drop(e)
      entries[key] = nil
    }
    device = device.filter { keep.contains($0.key) }
    persist()
  }

  private func drop(_ e: Entry) {
    e.value = nil
    e.at = 0
    e.gen += 1
    e.pending = nil
  }

  /// Whose answers these are (the account's id, nil signed out): another forgets them all.
  public func setScope(_ id: String?) {
    guard id != scope else { return }
    clear()
    scope = id
    persist()
  }

  /// The kept answer at once when there is one, else the api's; a stale one (or one from
  /// an earlier launch) is asked for again behind it. `wait`: always the api's answer.
  /// `scopeOf`: for the account's own answer, the id it names.
  public func read(
    _ key: String, wait: Bool = false, onFresh: (@MainActor () -> Void)? = nil,
    scopeOf: ((JSONNode) -> String?)? = nil, load: @escaping @MainActor () async throws -> JSONNode
  ) async throws -> JSONNode {
    let e = entry(key)
    if wait || e.value == nil {
      let text = try await ask(key, e, load: load, onFresh: onFresh, scopeOf: scopeOf, own: wait).value
      return try JSONNode.parse(text)
    }
    let shown = e.value!
    if !e.seen || clock - e.at >= freshFor {
      _ = ask(key, e, load: load, onFresh: onFresh, scopeOf: scopeOf)
    }
    return try JSONNode.parse(shown)
  }

  /// One ask of the api for `key`. `own`: a caller that waits asks for itself, never
  /// sharing an ask in flight; a caller that joins an ask in flight hears its answer too.
  private func ask(
    _ key: String, _ e: Entry, load: @escaping @MainActor () async throws -> JSONNode,
    onFresh: (@MainActor () -> Void)?, scopeOf: ((JSONNode) -> String?)?, own: Bool = false
  ) -> Task<String, Error> {
    if let p = e.pending, let task = p.task, !own {
      if let onFresh { p.told.append(onFresh) }
      return task
    }
    let had = e.value
    let asked = scope
    let gen = e.gen
    let a = Ask()
    if let onFresh { a.told.append(onFresh) }
    let task = Task { @MainActor [weak self] () throws -> String in
      let node: JSONNode
      do {
        node = try await load()
      } catch {
        if e.pending === a { e.pending = nil }
        if (error as? PitchError)?.code == "signed-out" { self?.clear() }
        throw error
      }
      if e.pending === a { e.pending = nil }
      let text = node.raw.text
      guard let self else { return text }
      // forgotten or replaced since it was asked (a write, a sign out, another account, a
      // newer answer): the caller gets it, nothing keeps or hears it
      guard self.entries[key] === e, e.gen == gen, asked == self.scope else { return text }
      if let scopeOf {
        let was = self.scope
        self.setScope(scopeOf(node))
        self.put(key, text: text)
        if had != nil, was != self.scope || had != text { for fn in a.told { fn() } }
        return text
      }
      let changed = had != text
      self.put(key, text: text)
      if changed, had != nil { for fn in a.told { fn() } }
      return text
    }
    a.task = task
    e.pending = a
    return task
  }

  /// What a write to the api does to the kept answers (the web's `afterWrite`): signing
  /// out or deleting the account forgets them all; any other write forgets all but the
  /// account's own, which a write that answers with the account (a sign-in, a saved
  /// profile) replaces.
  public func afterWrite(call: String, method: String, answer: JSONNode?) {
    if call == "account/signout" || (call == "account" && method == "DELETE") {
      setScope(nil)
      clear()
      return
    }
    // a call that writes nothing the account shows (the pitch's card, a question asked by POST)
    if Self.asks.contains(call) { return }
    let acct = answer?["account"]
    let id = acct?["id"]?.string
    if let id { setScope(id) }
    forget(keeping: [Self.account])
    if id != nil, let acct, let wrapped = try? JSONNode.parse(#"{"account":\#(acct.raw.text)}"#) {
      put(Self.account, wrapped)
    }
  }

  /// A Pick a pitch first page's key: a filter's first page, never a search, a place or a
  /// later page (those are asked each time); nil when it is not kept.
  public nonisolated static func listKey(_ query: PitchListQuery) -> String? {
    let items = query.items
    guard query.cursor == nil, !items.contains(where: { ["q", "lat", "lon", "cursor"].contains($0.name) }) else {
      return nil
    }
    var parts = URLComponents()
    parts.queryItems = items
    return "pitches/list?\(parts.percentEncodedQuery ?? "")"
  }
}

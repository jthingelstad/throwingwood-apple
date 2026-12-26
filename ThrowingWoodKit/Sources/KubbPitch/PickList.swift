import Foundation
import Observation

/// The list's asking, drawing and paging (the web's mountPickPitch), apart from the view.
@MainActor @Observable public final class PickList {
  public enum State: Equatable, Sendable { case loading, ready, failed, offline, nearAsk, signedOut, badTag, noCode }

  public private(set) var filter = PickFilter.all
  public private(set) var scene: String?
  public private(set) var q = ""
  public private(set) var rows: [PitchRow] = []
  public private(set) var next: String?
  public private(set) var total: Int?
  public private(set) var fallback: [PitchRow] = []
  public private(set) var state = State.loading
  public private(set) var loadingMore = false
  /// Who is signed in, as the list was last asked for: nil not known yet.
  public private(set) var signedIn: Bool?
  /// The Backyard's bot level, sent so a house pitch of that level ranks first for a guest.
  public var level: String?

  @ObservationIgnored private var point: PitchPoint?
  @ObservationIgnored private var asking = 0
  @ObservationIgnored private var paged = false
  @ObservationIgnored var refreshInterval = PickTiming.every
  /// The time it waits on: the system's, or a test's (`KitClock`).
  @ObservationIgnored private let clock: any KitClock
  @ObservationIgnored private var timer: Task<Void, Never>?
  @ObservationIgnored private var searching: Task<Void, Never>?
  @ObservationIgnored private var stopped = true
  @ObservationIgnored private let api: () -> AccountAPI?
  @ObservationIgnored private let online: () -> Bool
  @ObservationIgnored private let locate: () async throws -> PitchPoint
  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    /// PICK_REVIEW's invented list in place of the api (PickReview.swift).
    @ObservationIgnored public var review: ((PitchListQuery) -> PitchListPage)?
  #endif

  /// `online`: whether the device has a network path; `locate`: the device's place, for
  /// Near me (a TV, which never offers Near me, may throw).
  public init(
    api: @escaping () -> AccountAPI?, online: @escaping () -> Bool,
    locate: @escaping () async throws -> PitchPoint, clock: any KitClock = SystemClock()
  ) {
    self.clock = clock
    self.api = api
    self.online = online
    self.locate = locate
  }

  /// The Backyard row shows: All, nothing searched, or offline whatever the filter (the
  /// filters and the field are off then, and the Backyard is the one game left).
  public var showsBackyard: Bool { (filter == .all && q.isEmpty) || state == .offline }

  public func start() {
    guard stopped else { return }
    stopped = false
    Task { await ask() }
  }
  public func stop() {
    stopped = true
    asking += 1
    timer?.cancel()
    searching?.cancel()
  }
  /// The app back in front: the first page again, quietly.
  public func resumed() {
    guard !stopped, !paged else { return }
    Task { await ask(quiet: true) }
  }

  /// A sign-in here (or out) asks again: the list is ranked for the player.
  public func setSignedIn(_ v: Bool) {
    let was = signedIn
    signedIn = v
    guard !stopped else { return }
    if (was != nil && was != v) || (state == .signedOut && v) { Task { await ask() } }
  }

  public func press(_ f: PickFilter) {
    guard f != filter else { return }
    filter = f
    if f != .near { point = nil }
    if f != .scene { scene = nil }
    Task { f == .near ? await askNear() : await ask() }
  }
  public func pick(scene id: String) {
    scene = id
    Task { await ask() }
  }
  public func retry() {
    Task { filter == .near && point == nil ? await askNear() : await ask() }
  }
  public func more() {
    guard let next, !loadingMore else { return }
    paged = true
    loadingMore = true
    Task {
      await ask(cursor: next)
      loadingMore = false
    }
  }

  /// A pitch pulled up from its card leaves the list at once (the next ask agrees).
  public func forget(_ code: String) {
    rows.removeAll { $0.code == code }
    fallback.removeAll { $0.code == code }
  }

  /// Typing searches the filter that is on, 300 ms after the last letter.
  public func typed(_ text: String) {
    searching?.cancel()
    searching = Task { [clock] in
      try? await clock.sleep(for: PickTiming.search)
      guard !Task.isCancelled else { return }
      let t = FieldIntent.searchText(text)
      guard t != q else { return }
      q = t
      await ask()
    }
  }

  /// Where the field's go key leads: a tag's page, a pitch to join, or nowhere (a search,
  /// or a bad tag said under the field).
  public enum Go: Equatable { case tag(String), code(String) }
  public func submit(_ typed: String) async -> Go? {
    searching?.cancel()
    let text = FieldIntent.searchText(typed)
    let intent = FieldIntent.of(typed, rows: !text.isEmpty && text == q && state == .ready ? rows : nil)
    switch intent {
    case .tag(let tag): return .tag(tag)
    case .badTag:
      state = .badTag
      return nil
    case .code(let code):
      // a word that could be either: search first (unless this text's search answered),
      // and join only if no pitch has it
      if !text.isEmpty && (text != q || state != .ready) {
        q = text
        await ask()
        guard q == text, state == .ready || state == .signedOut else { return nil }
        let found = state == .ready ? rows : []
        guard case .code = FieldIntent.of(typed, rows: found) else { return nil }
        return await known(code)
      }
      // a pasted link says it all, a watch link's and a game's too
      return text.isEmpty ? .code(code) : await known(code)
    case .name(let name):
      if name != q {
        q = name
        await ask()
      }
      return nil
    }
  }

  /// A typed code opens its pitch; one that names none says so under the field (the web's
  /// `openTyped`): the pitch server opens any unused code, with no friend on it.
  private func known(_ code: String) async -> Go? {
    let n = asking
    guard let api = api(), online() else { return .code(code) }
    let known = await api.knows(code: code)
    guard n == asking else { return nil }
    if known { return .code(code) }
    state = .noCode
    return nil
  }

  // MARK: - asking

  private func schedule() {
    timer?.cancel()
    guard !stopped else { return }
    let interval = refreshInterval
    timer = Task { [weak self, clock] in
      try? await clock.sleep(for: interval)
      guard let self, !Task.isCancelled, !self.stopped else { return }
      // ask cancels a pending timer. This task has already fired and now owns the request.
      self.timer = nil
      if self.paged { return self.schedule() }
      await self.ask(quiet: true)
    }
  }

  private func askNear() async {
    state = .loading
    do { point = try await locate() } catch { point = nil }  // the api may have the card's place
    if filter == .near { await ask() }
  }

  public func ask(quiet: Bool = false, cursor: String? = nil) async {
    guard !stopped else { return }
    asking += 1
    let n = asking
    timer?.cancel()
    if cursor == nil { paged = false }
    if !online() {
      state = .offline
      rows = []
      return
    }
    if filter.needsSignIn && signedIn == false {
      state = .signedOut
      return
    }
    if filter == .scene && scene == nil {
      state = .ready
      rows = []
      next = nil
      total = nil
      fallback = []
      return
    }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review {
        let page = review(PitchListQuery(filter: filter, q: q, scene: scene, level: level, point: point, cursor: cursor))
        (rows, next, total, fallback, state) = (page.pitches, page.next, page.total, page.fallback, .ready)
        return
      }
    #endif
    guard let api = api() else {
      state = .failed
      return
    }
    let query = PitchListQuery(filter: filter, q: q, scene: scene, level: level, point: point, cursor: cursor)
    // a filter's first page as it was last heard, shown at once and asked for again
    // behind it (KeptAnswers.listKey: no search and no place, those are asked each time)
    var quiet = quiet
    if !quiet, cursor == nil, let had = api.keptPitchList(query) {
      (rows, next, total, fallback, state) = (had.pitches, had.next, had.total, had.fallback, .ready)
      quiet = true
    }
    if !quiet && cursor == nil { state = .loading }
    do {
      let page = try await api.pitchList(query)
      guard n == asking else { return }
      rows = page.appending(to: cursor == nil ? [] : rows)
      next = page.next
      total = page.total
      fallback = page.fallback
      state = .ready
      if cursor == nil { schedule() }
    } catch {
      guard n == asking else { return }
      let code = (error as? PitchError)?.code
      if code == "signed-out" {
        signedIn = false
        state = .signedOut
      } else if code == "bad-place" {
        state = .nearAsk
      } else if !online() {
        state = .offline
      } else if !quiet || state != .ready {
        state = .failed
      }
      if state == .ready { schedule() }
    }
  }
}

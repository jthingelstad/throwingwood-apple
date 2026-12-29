import Foundation
import Observation

/// Which game modes this app offers (the web's src/modes/availability.js): every one it
/// carries, to everybody, but those the last good `GET modes` said are paused. No answer, an
/// old server's or an error hides nothing. An account's own list is never asked: the pitch
/// server decides who may join.
@Observable @MainActor public final class ModeAccess {
  public struct PublicList: Codable, Equatable, Sendable {
    public let engine: String
    public let available, disabled, beta: [String]
    private enum CodingKeys: String, CodingKey { case engine, available = "public", disabled, beta }

    /// The answer for the modes this app carries. A mode from a later app is left out, and
    /// the rest of the answer, its pauses included, still counts.
    static func validated(_ data: Data) -> Self? {
      guard let item = try? JSONDecoder().decode(Self.self, from: data), item.engine == "4.1" else { return nil }
      func known(_ ids: [String]) -> [String] { ModeAccess.modes.filter(ids.contains) }
      return Self(engine: item.engine, available: known(item.available), disabled: known(item.disabled), beta: known(item.beta))
    }
  }

  /// In the order Home shows them, the web's (its src/modes/index.js; Art/home/home.json).
  public nonisolated static let modes = ["baseball", "power", "speed"]

  private let defaults: UserDefaults
  private let api: AccountAPI
  private let key: String
  public private(set) var list: PublicList?
  private var played: Bool
  @ObservationIgnored private let before: @MainActor () -> Bool
  @ObservationIgnored private var asked: String?
  private var revision = 0
  /// When the api last answered (this run of the app), and how long that is good for when
  /// the app comes back (the web's MODES_FRESH_MS).
  @ObservationIgnored private var answered: Date?
  static let freshFor: TimeInterval = 5 * 60
  @ObservationIgnored private let clock: any KitClock

  /// Not a brand-new player, for whom Home shows the other modes locked (the web's
  /// docs/MODES.md "Who may open one"): a match of any mode finished here (`finished`), a
  /// throw made before 4.0 (`before`), or games on their account.
  public var returning: Bool { played || before() }

  public init(api: AccountAPI, defaults: UserDefaults = .standard, returning: Bool = false,
              before: @escaping @MainActor () -> Bool = { false }, clock: any KitClock = SystemClock()) {
    self.defaults = defaults
    self.clock = clock
    self.api = AccountAPI(base: api.base, appVersion: api.appVersion, session: MemoryAccountSession(), fetch: api.fetch)
    key = "pitch.publicModes.4.1." + api.base.absoluteString
    list = defaults.data(forKey: key).flatMap(PublicList.validated)
    self.before = before
    played = returning || defaults.bool(forKey: "pitch.finishedGame")
  }

  public func finished() {
    played = true
    defaults.set(true, forKey: "pitch.finishedGame")
  }

  /// An app from before 4.0 on this device kept no finished games (the TV's): one that has
  /// thrown here (`played`) before the 4.0 lesson (`taught`) counts as returning, once.
  public func upgraded(played: Bool, taught: Bool) {
    // Asked at the first launch only: 4.0 itself measures a new TV before its lesson.
    guard !defaults.bool(forKey: "pitch.upgradeAsked") else { return }
    defaults.set(true, forKey: "pitch.upgradeAsked")
    if played, !taught, !returning { finished() }
  }

  /// Somebody signed in on a new device: games on their account say they are no new player.
  public func history(api: AccountAPI, player: @MainActor () -> String?) async {
    guard !returning, let id = player(), asked != id else { return }
    asked = id
    do {
      let page = try await api.games()
      if player() == id, !page.games.isEmpty { finished() }
    } catch {
      if asked == id { asked = nil }
    }
  }

  /// The app opened or came back: the last answer while it is fresh.
  public func opened() async {
    if let answered, (0..<Self.freshFor).contains(clock.date.timeIntervalSince(answered)) { return }
    await refresh()
  }

  /// Asked now: before a new game.
  public func refresh() async {
    revision += 1
    let request = revision
    guard let raw = try? await api.send("modes"), !Task.isCancelled, request == revision else { return }
    heard(raw)
  }

  /// The modes as `GET modes` or a Home call answered them.
  public func heard(_ answer: JSONNode) {
    revision += 1
    update(Data(answer.raw.text.utf8))
  }

  func update(_ data: Data) {
    guard let valid = PublicList.validated(data) else { return }
    list = valid
    answered = clock.date
    if let clean = try? JSONEncoder().encode(valid) { defaults.set(clean, forKey: key) }
  }

  /// A paused mode starts no new game. One under way is played to its end.
  public func paused(_ mode: String) -> Bool { list?.disabled.contains(mode) == true }

  public func offers(_ mode: String) -> Bool { Self.modes.contains(mode) && !paused(mode) }
}

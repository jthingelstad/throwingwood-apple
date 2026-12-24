import Foundation
import Observation

/// /modes is deliberately fetched without a session. No response to
/// /account (or a private invitation) can grant a guest access later.
@Observable @MainActor public final class ModeAccess {
  public struct PublicList: Codable, Equatable, Sendable {
    public let engine: String
    public let available, disabled, beta: [String]
    private enum CodingKeys: String, CodingKey { case engine, available = "public", disabled, beta }

    static func validated(_ data: Data) -> Self? {
      guard let item = try? JSONDecoder().decode(Self.self, from: data),
        item.engine == "4.1", [item.available, item.disabled, item.beta].allSatisfy({
          Set($0).count == $0.count && Set($0).isSubset(of: ["baseball", "speed", "power"])
        }) else { return nil }
      return item
    }
  }

  private let defaults: UserDefaults
  private let api: AccountAPI
  private let key: String
  public private(set) var list: PublicList?
  public private(set) var returning: Bool
  private var revision = 0

  public init(api: AccountAPI, defaults: UserDefaults = .standard, returning: Bool = false) {
    self.defaults = defaults
    self.api = AccountAPI(base: api.base, appVersion: api.appVersion, session: MemoryAccountSession())
    key = "pitch.publicModes.4.1." + api.base.absoluteString
    list = defaults.data(forKey: key).flatMap(PublicList.validated)
    self.returning = returning || defaults.bool(forKey: "pitch.finishedGame")
  }

  public func finished() {
    returning = true
    defaults.set(true, forKey: "pitch.finishedGame")
  }

  /// An app from before 4.0 on this device kept no finished games (the TV's): one that has
  /// thrown here (`played`) before the 4.0 lesson (`taught`) counts as returning, once.
  public func upgraded(played: Bool, taught: Bool) {
    if played, !taught, !returning { finished() }
  }

  public func refresh() async {
    revision += 1
    let request = revision
    guard let raw = try? await api.send("modes"), !Task.isCancelled, request == revision else { return }
    update(Data(raw.raw.text.utf8))
  }

  func update(_ data: Data) {
    guard let valid = PublicList.validated(data) else { return }
    list = valid
    if let clean = try? JSONEncoder().encode(valid) { defaults.set(clean, forKey: key) }
  }

  public func allowed(_ mode: String, for player: Account?) -> Bool {
    guard ["baseball", "speed", "power"].contains(mode), list?.disabled.contains(mode) != true else { return false }
    return player?.modes.contains(mode) ?? (list?.available.contains(mode) == true)
  }
}

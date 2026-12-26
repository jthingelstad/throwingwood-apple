import Foundation

/// The optional receipt for this exact POST game. A missing or zero payment leaves
/// the end card blank, even when another match just paid on the same account.
public struct MatchReceipt: Sendable {
  public let amount: Int
  public let balance: Int
  public let preview: Bool

  public static func read(_ answer: JSONNode) -> Self? {
    guard let reward = answer["reward"], let amount = reward["amount"]?.int, amount > 0,
      let balance = reward["balance"]?.int, balance >= 0
    else { return nil }
    return Self(amount: amount, balance: balance, preview: reward["preview"]?.bool == true)
  }
}

/// Keep signed recordings separate from transferable guest games. Reserve before
/// requesting the badge baseline so activation cannot race the initial POST.
@MainActor public final class SoloRecordings {
  public static let shared = SoloRecordings()
  public struct Game: Codable, Sendable {
    fileprivate let token: UUID
    fileprivate let owner: String
    fileprivate let message: String
    fileprivate let at: Date
    fileprivate var attempts: Int
  }

  /// What says nothing of the game itself: no connection, a slow or busy api, an ask given
  /// up. The game waits, for its day, and none of these is one of its two tries.
  static let passing: Set<String> = ["closed", "timeout", "unavailable", "failed", "slow-down"]

  /// The api took a game, now or on a later visit: its player, the message, the api's id.
  public var taken: ((_ owner: String, _ message: String, _ id: String) -> Void)?

  private let defaults: UserDefaults
  private let key = "pitch.pendingSolo"
  private var sending = Set<UUID>()

  public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

  private var games: [Game] {
    get {
      guard let data = defaults.data(forKey: key),
        let list = try? JSONDecoder().decode([Game].self, from: data)
      else { return [] }
      return list.filter { Date().timeIntervalSince($0.at) < 86_400 }
    }
    set {
      if newValue.isEmpty { defaults.removeObject(forKey: key) }
      else { defaults.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }
  }

  public func begin(owner: String, message: String) -> Game {
    let game = Game(token: UUID(), owner: owner, message: message, at: Date(), attempts: 0)
    sending.insert(game.token)
    if message.utf8.count <= GuestBackyardGames.messageMost {
      games = Array(([game] + games).prefix(GuestBackyardGames.mostKept))
    }
    return game
  }

  public func send(_ game: Game, current: String?, using call: WatchCalls.Send) async -> JSONNode? {
    try? await attempt(game, current: current, using: call)
  }

  public func attempt(_ game: Game, current: String?, using call: WatchCalls.Send) async throws -> JSONNode? {
    defer { sending.remove(game.token) }
    guard current == game.owner else { return nil }
    let body = JS.object([("g", .raw(JSONText(game.message))), ("forAccount", .string(game.owner))])
    do {
      let result = try await call("game", "POST", body)
      games.removeAll { $0.token == game.token }
      if let id = result["id"]?.string { taken?(game.owner, game.message, id) }
      return result
    } catch {
      var list = games
      if let i = list.firstIndex(where: { $0.token == game.token }) {
        let code = (error as? PitchError)?.code ?? ""
        if !(error is CancellationError), !Self.passing.contains(code) { list[i].attempts += 1 }
        if list[i].attempts >= 2 || ["variant", "bad-message", "too-big", "bad-variant"].contains(code) {
          list.remove(at: i)
        }
        games = list
      }
      throw error
    }
  }

  @discardableResult
  public func retry(current: () -> String?, using call: WatchCalls.Send) async -> Int {
    var count = 0
    let pending = games
    games = pending
    for game in pending where game.owner == current() {
      guard games.contains(where: { $0.token == game.token && $0.attempts == game.attempts }),
        sending.insert(game.token).inserted else { continue }
      if await send(game, current: current(), using: call) != nil { count += 1 }
    }
    return count
  }
}

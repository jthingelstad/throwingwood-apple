import Foundation

/// A guest's Backyard games of today (the 3.0 polish's Games board, Jamie, 2026-12-11:
/// "games played as this guest move to the new account"; the web's
/// src/net/guest-games.js, its `device` kind). Each solo game this device finished signed
/// out today is kept here only, shown on Your games as the guest's list, and sent once
/// someone signs in (`POST game` with the session, the same `g` a signed-in player's game
/// sends), so the api keeps it for the account. An interrupted send can resume for the same player today.
///
/// At most `mostKept` a day; a game whose `g` is over `messageMost` bytes is shown but
/// not kept to send. Pitch games stay with their own claim (Your games' SIGN IN).
public struct GuestBackyardGame: Codable, Hashable, Sendable {
  /// When it ended (epoch ms).
  public let at: Int
  /// From the player's side; nil when no side won.
  public let won: Bool?
  /// The other side by name (bots: "Club Bot").
  public let vs: [String]
  /// The player's own side's bots by name.
  public let with: [String]
  public let scene: String?
  /// The match's last hash: the same game is kept once.
  public let key: String?
  /// The `g` to send, as ASCII JSON text; nil when it was too big to keep.
  public let message: String?
  /// A game mode's ("baseball"): sent like the others, never in Your games (the mode's own
  /// list has it), and counted apart.
  public let variant: String?
  fileprivate var owner: String?

  public init(
    at: Int, won: Bool?, vs: [String], with: [String], scene: String?, key: String?, message: String?,
    variant: String? = nil
  ) {
    self.variant = variant
    (self.at, self.won, self.vs, self.with, self.scene, self.key) =
      (at, won, Self.names(vs), Self.names(with), scene, key)
    self.message = message.flatMap { $0.utf8.count > GuestBackyardGames.messageMost ? nil : $0 }
  }

  /// Names as the web keeps them: trimmed, at most 40 characters, at most six.
  static func names(_ xs: [String]) -> [String] {
    Array(
      xs.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        .map { String($0.prefix(40)) }.prefix(6))
  }

  /// As a Your games row: "Backyard", the result, "vs Club Bot".
  public var row: PlayedGame {
    PlayedGame(
      tag: nil, at: at, kind: .device, won: won,
      with: with.map { PlayedGame.Person(name: $0) }, vs: vs.map { PlayedGame.Person(name: $0) }, scene: scene)
  }
}

public struct GuestBackyardGames {
  public static let mostKept = 8
  /// And as many of the game modes' (the web's MODES_KEPT).
  public static let modesKept = 4
  public static let messageMost = 300 * 1024
  static let key = "guestBackyardGames"

  let defaults: UserDefaults
  let calendar: Calendar
  public init(defaults: UserDefaults = .standard, calendar: Calendar = .current) {
    (self.defaults, self.calendar) = (defaults, calendar)
  }

  private func all() -> [GuestBackyardGame] {
    guard let data = defaults.data(forKey: Self.key),
      let list = try? JSONDecoder().decode([GuestBackyardGame].self, from: data)
    else { return [] }
    return list.filter { $0.at >= 0 }
  }

  /// Today's (this device's day), newest first.
  public func today(now: Date = Date()) -> [GuestBackyardGame] {
    current(now).filter { $0.owner == nil && $0.variant == nil }
  }

  private func current(_ now: Date) -> [GuestBackyardGame] {
    all().filter { calendar.isDate(Date(timeIntervalSince1970: Double($0.at) / 1000), inSameDayAs: now) }
      .sorted { $0.at > $1.at }
  }

  /// After a guest's game ends: first in the list, today's only. A game is kept once
  /// ever (by its key, remembered apart from the list): its end card shown again, after
  /// midnight or after the list went with a sign-in, neither redates nor brings it back.
  public func keep(_ game: GuestBackyardGame, now: Date = Date()) {
    if let key = game.key {
      var seen = defaults.stringArray(forKey: Self.seenKey) ?? []
      if seen.contains(key) { return }
      seen.append(key)
      defaults.set(Array(seen.suffix(64)), forKey: Self.seenKey)
    }
    let same = { (x: GuestBackyardGame) in game.key != nil ? x.key == game.key : x.at == game.at }
    let list = [game] + current(now).filter { !same($0) }
    save(Array(list.filter { $0.variant == nil }.prefix(Self.mostKept))
      + list.filter { $0.variant != nil }.prefix(Self.modesKept))
  }
  static let seenKey = "guestBackyardSeen"

  public func forget() { defaults.removeObject(forKey: Self.key) }

  private func save(_ list: [GuestBackyardGame]) {
    if let data = try? JSONEncoder().encode(list) { defaults.set(data, forKey: Self.key) }
  }

  /// Bind a guest game before the first request. A sign-out hides pending games
  /// from guests, and a different account cannot inherit an unfinished transfer.
  public func reserve(for owner: String, now: Date = Date()) -> [GuestBackyardGame] {
    var games = current(now).filter { $0.message != nil }
    for i in games.indices where games[i].owner == nil { games[i].owner = owner }
    save(games)
    return current(now).filter { $0.owner == owner }
  }

  public func finished(_ game: GuestBackyardGame) {
    guard game.owner != nil else { return }
    save(all().filter { $0 != game })
  }

  // The earlier app marked a claim tried before sending. Respect those marks on upgrade.
  static let claimedKey = "guestPitchClaimed"
  static let claimDayKey = "guestPitchClaimedDay"
  static let pendingKey = "guestPitchOwners"
  static func dayStamp(_ d: Date, _ c: Calendar) -> String {
    let p = c.dateComponents([.year, .month, .day], from: d)
    return "\(p.year ?? 0)-\(p.month ?? 0)-\(p.day ?? 0)"
  }

  /// Pitch proofs stay in the Keychain. Here we keep only the intended account
  /// for each game in today's list and the keys whose claims have finished.
  public func reservePitchClaims(_ keys: [String], for owner: String, now: Date = Date()) -> [String] {
    let day = Self.dayStamp(now, calendar)
    if defaults.string(forKey: Self.claimDayKey) != day {
      defaults.removeObject(forKey: Self.claimedKey)
      defaults.removeObject(forKey: Self.pendingKey)
      defaults.set(day, forKey: Self.claimDayKey)
    }
    let done = Set(defaults.stringArray(forKey: Self.claimedKey) ?? [])
    var owners = defaults.dictionary(forKey: Self.pendingKey) as? [String: String] ?? [:]
    for key in keys where !done.contains(key) && owners[key] == nil { owners[key] = owner }
    defaults.set(owners, forKey: Self.pendingKey)
    return keys.filter { !done.contains($0) && owners[$0] == owner }
  }

  public func finishedPitch(_ key: String, for owner: String, now: Date = Date()) {
    guard defaults.string(forKey: Self.claimDayKey) == Self.dayStamp(now, calendar),
      defaults.dictionary(forKey: Self.pendingKey)?[key] as? String == owner
    else { return }
    var done = defaults.stringArray(forKey: Self.claimedKey) ?? []
    if !done.contains(key) { done.append(key) }
    defaults.set(done, forKey: Self.claimedKey)
  }
}

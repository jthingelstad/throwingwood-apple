import Foundation

/// Who this device was last signed in as, kept beside the session (never the session or the
/// email). Opened with no connection, or before a slow api has answered, a signed-in player
/// is still themselves: their games are saved and sent as theirs. The api's answer replaces
/// it, and it goes when the session does.
struct KeptPlayer: Codable, Equatable {
  static let key = "account.lastPlayer"
  let id: String
  let name: String?
  let king: String?

  init(_ account: Account) {
    id = account.id
    name = account.card?.name
    king = account.card?.king
  }

  var account: Account {
    var card: AccountCard?
    if let name, let king { card = AccountCard(name: name, king: king, city: nil) }
    return Account(id: id, email: "", newsletter: false, card: card)
  }

  static func load(_ defaults: UserDefaults) -> Account? {
    defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(KeptPlayer.self, from: $0) }?.account
  }

  static func save(_ account: Account?, _ defaults: UserDefaults) {
    guard let account else { return defaults.removeObject(forKey: key) }
    if let data = try? JSONEncoder().encode(KeptPlayer(account)) { defaults.set(data, forKey: key) }
  }
}

/// The same for the Apple TV's account, which has no AccountStore.
@MainActor public enum KeptAccount {
  public static func load() -> Account? { KeptPlayer.load(.standard) }
  public static func save(_ account: Account?) { KeptPlayer.save(account, .standard) }
}

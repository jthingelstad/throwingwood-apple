import Foundation
import KubbPitch
import Observation

/// Who plays a mode's shared pitches on this device: the app's account, or a guest, whose
/// seats are this device's as on Kubb's pitches. Or a local test identity, separate from
/// the app's account, card and 3.x pitches: only pitch-dev receives its synthetic email. No
/// URL, credentials or authority are ever taken from an invitation. The code is in the
/// local server's console.
@MainActor @Observable final class BaseballPlayer {
  private let socket: URL
  private let version: String
  /// The local test identity, which signs in by itself; else the app's (`owner` nil: a guest).
  let testing: Bool
  private let owner: String?
  private let guestName: String
  let variant: String
  let email: String
  /// Nil on a display that has none: it may only watch a pitch it has the link of.
  let api: AccountAPI?
  let playPort: Int?
  private let defaults: UserDefaults
  private let session: MemoryAccountSession
  private let keychain: KeychainAccountSession?
  private let scope: String
  private(set) var player: Account?
  private(set) var sent = false
  private(set) var recent: PitchLink?

  /// No `account`: a guest, by the name this device goes by.
  init(socket: URL, account: Account?, name: String, api: AccountAPI?, version: String, variant: String, defaults: UserDefaults) {
    self.api = api
    self.socket = socket
    self.version = version
    self.variant = variant
    self.defaults = defaults
    testing = false
    guestName = name
    owner = account?.id
    scope = "com.throwingwood.modes." + variant
    playPort = nil
    email = ""
    session = MemoryAccountSession()
    keychain = nil
    player = account
    recent = Self.recent(variant, owner: account?.id, defaults: defaults)
  }

  /// Where this device keeps what a player has on a mode's pitches, a guest's apart.
  private static func key(_ scope: String, _ owner: String?) -> String { scope + "." + (owner ?? "guest") }

  /// The last pitch of a mode this player opened here.
  static func recent(_ variant: String, owner: String?, defaults: UserDefaults) -> PitchLink? {
    defaults.string(forKey: key("com.throwingwood.modes." + variant, owner)).flatMap(PitchLink.init)
  }
  /// It has gone: nothing to go back to.
  static func forget(_ pitch: String, _ variant: String, owner: String?, defaults: UserDefaults) {
    guard recent(variant, owner: owner, defaults: defaults)?.code == pitch else { return }
    defaults.removeObject(forKey: key("com.throwingwood.modes." + variant, owner))
  }

  #if DEBUG
  init?(environment env: [String: String], version: String, defaults: UserDefaults) {
    guard let port = env["TW_SHARED_PORT"].flatMap(Int.init),
      let apiPort = Int(env["TW_SHARED_API_PORT"] ?? String(port)),
      let slot = Int(env["TW_SHARED_PLAYER"] ?? "1"), (1...99).contains(slot),
      let ws = URL(string: "ws://127.0.0.1:\(port)"),
      let url = URL(string: "http://127.0.0.1:\(apiPort)/api"),
      let server = try? BaseballPitch.Server(pitch: ws, api: url)
    else { return nil }
    socket = server.socket
    self.version = version
    testing = true
    guestName = ""
    owner = nil
    variant = "baseball"
    self.defaults = defaults
    playPort = env["TW_SHARED_PLAY_PORT"].flatMap(Int.init).flatMap { (1...65535).contains($0) ? $0 : nil }
    scope = "com.throwingwood.development.\(apiPort).\(port).\(slot)"
    email = "apple-\(slot)@example.invalid"
    session = MemoryAccountSession()
    keychain = KeychainAccountSession(service: scope)
    if let kept = keychain?.load(), kept.name == "tw_session" {
      session.save(name: kept.name, value: kept.value)
    }
    let api = AccountAPI(base: url, appVersion: version, session: session)
    api.inUse = false
    self.api = api
  }

  #endif

  func send() async throws {
    guard testing, let api else { throw PitchError("account-changed") }
    try await api.start(email: email, newsletter: false, language: ScreenWords.shared.language)
    sent = true
  }

  func verify(_ code: String, name: String) async throws {
    guard testing, let api else { throw PitchError("account-changed") }
    let account = try await api.verify(email: email, code: AccountInput.cleanCode(code))
    guard let kept = session.load(), kept.name == "tw_session" else { throw PitchError("signed-out") }
    keychain?.save(name: kept.name, value: kept.value)
    sent = false
    if account.card == nil { _ = try await api.saveCard(name: name, king: "day", city: nil) }
    try await refresh()
  }

  func refresh() async throws {
    guard testing, let api, api.holdsSession else { return }
    do {
      let result = try await api.send("account")
      guard let node = result["account"], let user = Account.read(node), user.email == email, user.card != nil else { throw PitchError("no-card") }
      player = user
      recent = defaults.string(forKey: scope + "." + user.id).flatMap(PitchLink.init)
    } catch {
      player = nil
      if (error as? PitchError)?.code == "signed-out" {
        session.clear()
        keychain?.clear()
        return
      }
      throw error
    }
  }

  func open(
    _ role: BaseballPitch.Role, link: PitchLink?, plays: String? = nil, welcomes: Bool = false, late: Bool = false, innings: Int, level: String, lag: TimeInterval,
    configure: (@MainActor (OnlinePitch) -> Void)? = nil
  ) async throws -> BaseballPitch {
    if testing || player != nil { guard api?.holdsSession == true, player != nil else { throw PitchError("signed-out") } }
    let key = Self.key(scope, player?.id), before = player == nil ? nil : Self.key(scope, nil)
    let room = try await BaseballPitch.open(
      socket: socket, api: api, version: version,
      player: player.map { .account($0.id, name: guestName) } ?? .guest(name: guestName),
      role: role, link: link, welcomes: welcomes, late: late, innings: innings, variant: plays ?? variant, level: level, lag: lag, defaults: defaults,
      identities: role == .watch ? ObserverPitchIdentities.shared
        : SeatIdentities(KeychainPitchIdentities(service: key), guest: before.map { KeychainPitchIdentities(service: $0) }),
      reveals: role == .watch ? MemoryPitchReveals()
        : SeatReveals(KeychainPitchReveals(service: key + ".reveal"), guest: before.map { KeychainPitchReveals(service: $0 + ".reveal") }),
      configure: configure)
    guard room.accountID == player?.id, !Task.isCancelled else { room.close(); throw PitchError("account-changed") }
    if role != .watch {
      recent = room.online.link
      defaults.set(room.online.link.code, forKey: key)
    }
    return room
  }

  /// A bare code is useful with any local client. Link directly to the
  /// matching development web client only if the launcher configured it.
  func invitation(_ link: PitchLink) -> String {
    if !testing { return link.url.appending(queryItems: [.init(name: "variant", value: variant)]).absoluteString }
    guard let playPort else { return link.code.uppercased() }
    return "http://127.0.0.1:\(playPort)/p/\(link.code)?variant=baseball"
  }
}

/// This player's members on a mode's pitches. One taken here before signing in is used until
/// the player has their own: shown with the card it becomes the account's, as on Kubb's.
@MainActor final class SeatIdentities: PitchIdentityStore {
  private let own: any PitchIdentityStore, guest: (any PitchIdentityStore)?
  init(_ own: any PitchIdentityStore, guest: (any PitchIdentityStore)?) { (self.own, self.guest) = (own, guest) }

  func load(pitch: String, observing: Bool) -> PitchIdentity? {
    own.load(pitch: pitch, observing: observing) ?? guest?.load(pitch: pitch, observing: observing)
  }
  func save(pitch: String, observing: Bool, _ identity: PitchIdentity) { own.save(pitch: pitch, observing: observing, identity) }
  /// The one that was shown and refused.
  func forget(pitch: String, observing: Bool) {
    (own.load(pitch: pitch, observing: observing) == nil ? guest : own)?.forget(pitch: pitch, observing: observing)
  }
}

/// The same for the blind opening throw a player still has to show.
@MainActor final class SeatReveals: PitchRevealStore {
  private let own: any PitchRevealStore, guest: (any PitchRevealStore)?
  init(_ own: any PitchRevealStore, guest: (any PitchRevealStore)?) { (self.own, self.guest) = (own, guest) }

  func load(pitch: String) -> (n: Int, reveals: [String: JSONText])? { own.load(pitch: pitch) ?? guest?.load(pitch: pitch) }
  func save(pitch: String, n: Int, reveals: [String: JSONText]) { own.save(pitch: pitch, n: n, reveals: reveals) }
  func forget(pitch: String) {
    own.forget(pitch: pitch)
    guest?.forget(pitch: pitch)
  }
}

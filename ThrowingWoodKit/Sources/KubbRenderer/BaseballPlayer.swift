import Foundation
import KubbPitch
import Observation

/// A local test identity, separate from the app's account, card and 3.x pitches.
/// Only pitch-dev receives its synthetic email. No URL, credentials or authority
/// are ever taken from an invitation. The code is in the local server's console.
@MainActor @Observable final class BaseballPlayer {
  private let socket: URL
  private let owner: String?
  let variant: String
  let email: String
  let api: AccountAPI
  let playPort: Int?
  private let defaults: UserDefaults
  private let session: MemoryAccountSession
  private let keychain: KeychainAccountSession?
  private let scope: String
  private(set) var player: Account?
  private(set) var enabled = false
  private(set) var sent = false
  private(set) var recent: PitchLink?

  init(socket: URL, account: Account, api: AccountAPI, variant: String, defaults: UserDefaults) {
    self.api = api
    self.socket = socket
    self.variant = variant
    self.defaults = defaults
    owner = account.id
    scope = "com.throwingwood.modes." + variant
    playPort = nil
    email = ""
    session = MemoryAccountSession()
    keychain = nil
    player = account
    enabled = account.modes.contains(variant)
    recent = defaults.string(forKey: scope + "." + account.id).flatMap(PitchLink.init)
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
    api = AccountAPI(base: url, appVersion: version, session: session)
    api.inUse = false
  }

  #endif

  func send() async throws {
    guard owner == nil else { throw PitchError("account-changed") }
    try await api.start(email: email, newsletter: false, language: ScreenWords.shared.language)
    sent = true
  }

  func verify(_ code: String, name: String) async throws {
    guard owner == nil else { throw PitchError("account-changed") }
    let account = try await api.verify(email: email, code: AccountInput.cleanCode(code))
    guard let kept = session.load(), kept.name == "tw_session" else { throw PitchError("signed-out") }
    keychain?.save(name: kept.name, value: kept.value)
    sent = false
    if account.card == nil { _ = try await api.saveCard(name: name, king: "day", city: nil) }
    try await refresh()
  }

  func refresh() async throws {
    guard api.holdsSession else { return }
    do {
      let result = try await api.send("account")
      guard let node = result["account"], let user = Account.read(node), (owner == nil ? user.email == email : user.id == owner),
        user.card != nil else { throw PitchError("no-card") }
      enabled = node["modes"]?.items.contains { $0.string == variant } == true
      let ended = node["modesEnded"]?.items.contains { $0.string == variant } == true
      guard enabled || ended else { throw PitchError("variant") }
      player = user
      recent = defaults.string(forKey: scope + "." + user.id).flatMap(PitchLink.init)
    } catch {
      player = nil
      enabled = false
      if (error as? PitchError)?.code == "signed-out" {
        session.clear()
        keychain?.clear()
        return
      }
      throw error
    }
  }

  func open(
    _ role: BaseballPitch.Role, link: PitchLink?, innings: Int, level: String, lag: TimeInterval,
    configure: (@MainActor (OnlinePitch) -> Void)? = nil
  ) async throws -> BaseballPitch {
    guard let player, api.holdsSession else { throw PitchError("signed-out") }
    let key = scope + "." + player.id
    let room = try await BaseballPitch.open(
      socket: socket, api: api, owner: player.id, role: role, link: link, innings: innings,
      variant: variant, level: level, lag: lag, defaults: defaults,
      identities: role == .watch ? ObserverPitchIdentities.shared : KeychainPitchIdentities(service: key),
      reveals: role == .watch ? MemoryPitchReveals() : KeychainPitchReveals(service: key + ".reveal"),
      configure: configure)
    guard room.accountID == player.id, !Task.isCancelled else { room.close(); throw PitchError("account-changed") }
    if role != .watch {
      recent = room.online.link
      defaults.set(room.online.link.code, forKey: key)
    }
    return room
  }

  /// A bare code is useful with any local client. Link directly to the
  /// matching development web client only if the launcher configured it.
  func invitation(_ link: PitchLink) -> String {
    if owner != nil { return link.url.appending(queryItems: [.init(name: "variant", value: variant)]).absoluteString }
    guard let playPort else { return link.code.uppercased() }
    return "http://127.0.0.1:\(playPort)/p/\(link.code)?variant=baseball"
  }
}

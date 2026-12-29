import Foundation
import Observation

/// The device's sign-in, one for the app (the web's accountSection state): the account
/// once the api has answered, the card for the pitch, and the hooks other parts hang on
/// a sign-in and a sign-out (Watch a pitch takes its push token off the account first).
/// Accounts show only while /versions.json's `social.accounts` is exactly true (`isOn`).
@Observable @MainActor public final class AccountStore {
  @ObservationIgnored public let api: AccountAPI
  @ObservationIgnored public let cards: CardKeeper
  @ObservationIgnored public let language: LanguageSettings
  /// The account, nil when signed out (or not yet checked: see `checked`).
  public private(set) var account: Account?
  /// Who the kept session was last for, until the api answers (KeptPlayer).
  private var expected: Account?
  /// The player at this device: the account, or before the api has answered (offline, a
  /// slow start) the one its session was last for. What a game is saved and sent under;
  /// `account` is for what only the api can say.
  public var player: Account? { account ?? (isOn ? expected : nil) }
  // Survives dismissing Settings, never a relaunch or a replacement session.
  public struct SteamRequest {
    public let code: SteamPairCode
    public let expires: Date?
    let deadline: Date
  }
  private var reservedSteam: SteamRequest?
  public var pendingSteam: SteamRequest? {
    guard let request = reservedSteam, request.deadline > Date() else { return nil }
    return request
  }
  /// The api has answered once since launch (or the device holds no session at all).
  public private(set) var checked = false
  /// The last call could not reach the api (the kept session stays; the next check asks again).
  public private(set) var unreachable = false
  /// Accounts are on (`social.accounts`); off shows nothing about them anywhere.
  public var isOn = false
  /// Run, in order, before a sign-out, a sign-out everywhere or a deleted account, while
  /// the session still works.
  @ObservationIgnored public var willSignOut: [@MainActor () async -> Void] = []
  /// Run after every sign-in, with the account.
  @ObservationIgnored public var didSignIn: [@MainActor (Account) -> Void] = []
  /// Run whenever this device stops being signed in, however it came about: signed out here,
  /// or the session ended elsewhere (then with no call of the api left to make).
  @ObservationIgnored public var didSignOut: [@MainActor () -> Void] = []
  @ObservationIgnored private let defaults: UserDefaults
  /// Run whenever the card changes (saved, or signed in or out): the pitch's name follows it.
  @ObservationIgnored public var cardChanged: [@MainActor (AccountCard?) -> Void] = []

  /// The account's session ended elsewhere (another device signed in, or SIGN OUT
  /// EVERYWHERE): the one plain line home and the account card show until the next
  /// sign-in (`AccountWords.endedElsewhere`).
  public private(set) var endedElsewhere = false
  // The same player can sign back in while a previous request is still running.
  @ObservationIgnored private var generation = 0
  /// Only a session established through Apple needs a device credential
  /// check. A temporary failure is not a revocation.
  @ObservationIgnored public var appleAuthorized: (@MainActor (String) async throws -> Bool)?

  public init(api: AccountAPI, defaults: UserDefaults = .standard, languages: [String] = Locale.preferredLanguages) {
    self.api = api
    self.defaults = defaults
    language = LanguageSettings(api: api, defaults: defaults, languages: languages)
    cards = CardKeeper(api: api)
    if api.holdsSession {
      expected = KeptPlayer.load(defaults)
    } else {
      checked = true
      cards.forget()
    }
    api.onSignedOut = { [weak self] in self?.sessionEnded() }
    language.didSave = { [weak self] saved in
      guard let self, let current = self.account, current.id == saved.id else { return }
      self.account = self.language.preservingLanguage(in: current)
    }
  }

  /// A call answered `signed-out` while this device was signed in: back to the guest,
  /// quietly, with one plain line (Jamie, 2026-12-10: one sign-in at a time).
  func sessionEnded() {
    guard account != nil else {
      if expected != nil {
        checked = true
        set(nil)
      }
      return
    }
    endedElsewhere = true
    checked = true
    set(nil)
  }
  /// The line was read (the account card closed, or a sign-in).
  public func forgetEnded() { endedElsewhere = false }

  public var signedIn: Bool { account != nil }

  /// Ask the api who this device is (at launch, and when the app comes back).
  public func refresh() async {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if reviewing { return }
    #endif
    guard api.holdsSession else {
      set(nil)
      checked = true
      return
    }
    let current = generation
    do {
      if let user = api.session.appleUser, let check = appleAuthorized {
        let cookie = api.sessionCookie
        let allowed = try? await check(user)
        guard generation == current, cookie == api.sessionCookie, !Task.isCancelled else { return }
        if allowed == false {
          try? await signOut()
          checked = true
          return
        }
      }
      let before = account?.card
      let revision = language.revision
      // (the TV's own session is not the device in use: its Home shows none of the parts)
      let refreshed = api.inUse ? try await api.home() : try await api.me()
      guard generation == current else { return }
      set(refreshed.map { language.refreshed($0, since: revision) })
      unreachable = false
      // a card changed elsewhere (the web) is signed again now, and one made since the
      // api last said `no-card` is asked for (Codex on #204)
      if let card = account?.card {
        // (at launch the card asked for on the way in is this one: not asked for twice)
        if card != before, before != nil || cards.none { await cards.renew() } else { await cards.ensure() }
      }
    } catch is CancellationError {
      return
    } catch {
      guard generation == current else { return }
      unreachable = true
    }
    checked = true
  }

  /// Who this device is, asked now unless the api has said: for a door that opens only to a
  /// signed-in player, so nobody signed in is asked to sign in while the app starts.
  public func settle() async {
    guard account == nil, api.holdsSession, !checked || unreachable else { return }
    await refresh()
  }

  /// A sign-in the sheet finished: kept, the card asked for, the hooks told.
  public func signedIn(_ account: Account) {
    reservedSteam = nil
    generation += 1
    endedElsewhere = false
    unreachable = false
    cards.allow()
    language.replaceSession(account)
    set(account)
    checked = true
    for hook in didSignIn { hook(account) }
    Task { await cards.renew() }
  }

  /// The api answered a new account (card or newsletter saved).
  public func update(_ account: Account) {
    // A saved profile can populate a restored session, but it cannot
    // establish a different player or revive a session after sign-out.
    if let active = self.account {
      guard active.id == account.id else { return }
    } else {
      guard !checked, generation == 0, api.holdsSession else { return }
      language.replaceSession(account, report: false)
    }
    let cardMoved = account.card != self.account?.card
    set(language.preservingLanguage(in: account))
    if cardMoved { Task { await cards.renew() } }
  }

  public func saveCard(name: String, king: String, city: AccountCity?) async throws {
    let current = generation
    let saved = try await api.saveCard(name: name, king: king, city: city)
    guard generation == current else { throw CancellationError() }
    update(saved)
  }

  public func setTurnNotices(_ on: Bool, player: String) async throws {
    guard account?.id == player, let old = account?.turnNotices else { throw CancellationError() }
    guard old != on else { return }
    let current = generation
    let saved = try await api.setTurnNotices(on)
    guard generation == current, saved.id == player, account?.id == player else { throw CancellationError() }
    guard saved.turnNotices == on else { throw PitchError("turn-notices") }
    // A notification reply cannot roll back a concurrently saved profile or language.
    account?.turnNotices = on
  }

  public func setNewsletter(_ on: Bool) async throws {
    let current = generation
    let saved = try await api.setNewsletter(on)
    guard generation == current else { throw CancellationError() }
    update(saved)
  }

  /// A link changes methods on the existing session. It never runs the
  /// sign-in hooks or replaces the player with a later response.
  public func linkApple(_ attempt: AppleAttempt, player: String) async throws {
    let current = generation
    guard account?.id == player else { throw PitchError("account-changed") }
    try await attempt.link(to: player)
    guard generation == current, account?.id == player else { throw CancellationError() }
    guard let result = try await api.me(), result.id == player, result.linked.contains("apple"),
      generation == current, account?.id == player else { throw PitchError("account-changed") }
    update(result)
  }

  private func methods(_ path: String, player: String, fields: [(String, JS)]) async throws -> JSONNode {
    guard account?.id == player else { throw PitchError("account-changed") }
    let current = generation
    let body = JS.object([("account", .string(player))] + fields)
    let reply = try await api.send("account/" + path, method: "POST", body: body)
    guard generation == current, account?.id == player else { throw CancellationError() }
    return reply
  }

  /// Reserve this player for desktop confirmation. The phone never receives a
  /// Steam ticket, polling secret or new session.
  public func approveSteam(player: String, code: SteamPairCode) async throws -> Date {
    guard account?.linked.contains("steam") != true else { throw PitchError("steam-linked") }
    let current = generation
    let limit = Date().addingTimeInterval(600)
    do {
      let reply = try await methods("steam/pair/approve", player: player, fields: [("code", .string(code.value))])
      guard reply["approved"]?.bool == true, let end = reply["expires"]?.double, end > 0
      else { throw PitchError("unexpected-reply") }
      let expiry = Date(timeIntervalSince1970: end / 1000)
      reservedSteam = SteamRequest(code: code, expires: expiry, deadline: min(expiry, limit))
      return expiry
    } catch let error as PitchError where ["timeout", "closed", "failed", "unexpected-reply"].contains(error.code) {
      if generation == current, account?.id == player {
        reservedSteam = SteamRequest(code: code, expires: nil, deadline: limit)
      }
      throw error
    }
  }

  public func cancelSteam(player: String, code: SteamPairCode) async throws {
    let current = generation
    do {
      let reply = try await methods("steam/pair/cancel", player: player, fields: [("code", .string(code.value))])
      guard reply["cancelled"]?.bool == true else { throw PitchError("unexpected-reply") }
    } catch let error as PitchError where error.code == "pair-expired" {
      if generation == current, reservedSteam?.code == code { reservedSteam = nil }
      throw error
    }
    if reservedSteam?.code == code { reservedSteam = nil }
  }

  public func recovery(player: String, email: String, code: String? = nil) async throws {
    var fields: [(String, JS)] = [("email", .string(email.trimmingCharacters(in: .whitespacesAndNewlines)))]
    if let code {
      fields.append(("code", .string(AccountInput.cleanCode(code))))
      let reply = try await methods("recovery/verify", player: player, fields: fields)
      guard let updated = Account.read(reply["account"]), updated.id == player else { throw PitchError("account-changed") }
      update(updated)
    } else {
      _ = try await methods("recovery/start", player: player, fields: fields)
    }
  }

  public func checkDisconnect(player: String, method: String) async throws {
    let reply = try await methods("disconnect/check", player: player, fields: [("method", .string(method))])
    guard reply["ready"]?.bool == true else { throw PitchError(reply["reason"]?.string ?? "email-required") }
  }

  public func disconnect(player: String, method: String) async throws {
    let reply = try await methods("disconnect", player: player, fields: [("method", .string(method))])
    guard let updated = Account.read(reply["account"]), updated.id == player else { throw PitchError("account-changed") }
    update(updated)
  }

  public func signOut(everywhere: Bool = false) async throws {
    let current = generation
    for hook in willSignOut {
      await hook()
      guard generation == current else { throw CancellationError() }
    }
    defer {
      if generation == current {
        set(nil)
        endedElsewhere = false
      }
    }
    try await api.signOut(everywhere: everywhere)
  }

  public func remove() async throws {
    let current = generation
    for hook in willSignOut {
      await hook()
      guard generation == current else { throw CancellationError() }
    }
    try await api.remove()
    guard generation == current else { return }
    set(nil)
    endedElsewhere = false
  }

  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    /// The review pictures' signed-in account (the simulator's REVIEW_ACCOUNT, an invented
    /// player): shown as signed in, no api asked.
    public func review(_ next: Account) {
      reviewing = true
      language.replaceSession(next, report: false)
      set(next)
      checked = true
    }
    @ObservationIgnored private var reviewing = false
  #endif

  private func set(_ next: Account?) {
    if next?.id != account?.id || next?.linked.contains("steam") == true { reservedSteam = nil }
    let before = account?.card
    account = next
    // another player's kept answers go at once, whichever way this one signed in
    api.kept.setScope(next?.id)
    expected = nil
    KeptPlayer.save(next, defaults)
    if next == nil {
      for hook in didSignOut { hook() }
      language.replaceSession(nil)
      generation += 1
      cards.forget()
    }
    if next?.card != before { for hook in cardChanged { hook(next?.card) } }
  }
}

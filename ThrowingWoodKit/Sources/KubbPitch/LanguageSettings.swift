import Foundation
import Observation

/// Stable account values. A missing preference follows this device's languages
/// in order, even when the account last played on a different device.
public enum GameLanguage: String, CaseIterable, Sendable {
  case en, sv, de, es, da, fr, nl
  public static let choices: [GameLanguage?] = [nil] + allCases.map(Optional.some)

  public static func preferred(_ languages: [String]) -> Self {
    for tag in languages {
      let code = tag.prefix { $0 != "-" && $0 != "_" }.lowercased()
      if let supported = Self(rawValue: code) { return supported }
    }
    return .en
  }
}

extension AccountAPI {
  /// Device-only reports must omit language. A deliberate return to
  /// Automatic sends an explicit null instead.
  public enum LanguageUpdate: Sendable { case selection(GameLanguage?), deviceOnly }

  public func saveLanguage(
    for player: String, _ update: LanguageUpdate, device: GameLanguage
  ) async throws -> Account {
    var fields: [(String, JS)] = [("account", .string(player))]
    if case .selection(let choice) = update {
      fields.append(("language", choice.map { .string($0.rawValue) } ?? .null))
    }
    fields.append(("deviceLanguage", .string(device.rawValue)))
    let result = try await send("account/language", method: "PUT", body: .object(fields))
    guard let account = Account.read(result["account"]), account.id == player else {
      throw PitchError("account-changed")
    }
    guard account.deviceLanguage == device else { throw PitchError("unexpected-reply") }
    if case .selection(let choice) = update, account.language != choice { throw PitchError("unexpected-reply") }
    return account
  }
}

/// Shared by the phone, iPad, Catalyst and TV. Guest settings never become
/// account settings. The account preference is held only for this session.
@Observable @MainActor public final class LanguageSettings {
  private struct Player {
    let id: String
    let language, deviceLanguage: GameLanguage?
    init(_ account: Account) {
      id = account.id
      language = account.language
      deviceLanguage = account.deviceLanguage
    }
  }

  private static let key = "throwingwood.guest.language"
  @ObservationIgnored private let api: AccountAPI
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private var job: Task<Void, Never>?
  @ObservationIgnored public private(set) var revision = 0
  @ObservationIgnored public var didSave: (@MainActor (Account) -> Void)?
  private var player: Player?
  private var guest: GameLanguage?
  private var pending: GameLanguage?
  public private(set) var device: GameLanguage
  public private(set) var saving = false
  public private(set) var failed = false
  public private(set) var session = 0
  public var signedIn: Bool { player != nil }
  public var selection: GameLanguage? { saving ? pending : (signedIn ? player?.language : guest) }
  public var effective: GameLanguage { selection ?? device }

  public init(api: AccountAPI, defaults: UserDefaults = .standard, languages: [String] = Locale.preferredLanguages) {
    self.api = api
    self.defaults = defaults
    guest = defaults.string(forKey: Self.key).flatMap(GameLanguage.init(rawValue:))
    device = GameLanguage.preferred(languages)
  }

  /// A real sign-in, sign-out or session replacement invalidates any queued
  /// selection, even when the same player immediately signs back in.
  public func replaceSession(_ account: Account?, report: Bool = true) {
    session += 1
    invalidate()
    player = account.map(Player.init)
    failed = false
    if report { reportIfNeeded() }
  }

  /// Capture revision before GET account. A refresh that overlaps a save
  /// can still update the card and other profile fields.
  public func refreshed(_ account: Account, since before: Int) -> Account {
    if player?.id != account.id {
      replaceSession(account)
    } else if before != revision || saving {
      return preservingLanguage(in: account)
    } else {
      // An older device-only reply must not undo a newer explicit choice
      // that just arrived on a foreground refresh.
      if job != nil, account.language != nil || account.deviceLanguage == device { invalidate() }
      player = Player(account)
      reportIfNeeded()
    }
    return account
  }

  /// Card and newsletter saves may have started before the language changed.
  public func preservingLanguage(in incoming: Account) -> Account {
    guard let player, incoming.id == player.id else { return incoming }
    var merged = incoming
    merged.language = player.language
    merged.deviceLanguage = player.deviceLanguage
    return merged
  }

  public func systemChanged(_ languages: [String] = Locale.preferredLanguages) {
    let next = GameLanguage.preferred(languages)
    guard next != device else { return }
    device = next
    if !saving {
      invalidate()
      reportIfNeeded()
    }
  }

  public func select(_ language: GameLanguage?) {
    guard !saving, selection != language || failed else { return }
    failed = false
    guard player != nil else {
      // A saved session can still be loading offline. Do not overwrite
      // the guest's choice while the owner is unknown.
      guard !api.holdsSession else { failed = true; return }
      guest = language
      defaults.set(language?.rawValue, forKey: Self.key)
      return
    }
    invalidate()
    pending = language
    saving = true
    send(.selection(language))
  }

  private func invalidate() {
    revision += 1
    job?.cancel()
    job = nil
    saving = false
    pending = nil
  }

  private func reportIfNeeded() {
    guard let player, player.language == nil, player.deviceLanguage != device,
      api.holdsSession, job == nil else { return }
    send(.deviceOnly)
  }

  private func send(_ change: AccountAPI.LanguageUpdate) {
    guard let player, let cookie = api.sessionCookie else {
      failed = saving
      saving = false
      return
    }
    let token = revision
    let sent = device
    job = Task { [weak self, api] in
      guard self?.revision == token, !Task.isCancelled else { return }
      guard api.sessionCookie == cookie else {
        self?.failed = self?.saving == true
        self?.invalidate()
        return
      }
      let saved = try? await api.saveLanguage(for: player.id, change, device: sent)
      guard let self, self.revision == token else { return }
      self.revision += 1
      self.job = nil
      self.failed = self.saving && saved == nil
      self.saving = false
      self.pending = nil
      guard let saved else { return }
      self.player = Player(saved)
      self.didSave?(saved)
      if sent != self.device { self.reportIfNeeded() }
    }
  }

  /// Tests can drain a submitted request without making sign-in wait for it.
  func settled() async { await job?.value }
}

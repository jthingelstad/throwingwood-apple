import Foundation

// Telling the player to update (the owner, 2026-11-28: "we should make sure that Throwing
// Wood is able to push users to update so we can push old Kubb Engines out ASAP"). The
// site says which versions are current in one small file, /versions.json (the web
// repository's docs/VERSIONS.md, its contract); this build reads it at launch and on PLAY
// ONLINE, at most every few hours, and fails silently. docs/ONLINE.md "Telling a player
// to update". Since 2026-12-08 it is the apps' one remote settings file (the owner: "one
// remote settings file for the apps"): each platform's versions, the pitch server, feature
// switches and one line to show (the web's docs/VERSIONS.md "What the Apple apps mirror";
// `RemoteSettings`).

/// A "1.2.0" version, compared part by part.
public struct AppVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
  public let major: Int, minor: Int, patch: Int
  /// "1.2.0" only: three parts of digits. Anything else is no version.
  public init?(_ text: String) {
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 3,
      parts.allSatisfy({ !$0.isEmpty && $0.count <= 6 && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
      let a = Int(parts[0]), let b = Int(parts[1]), let c = Int(parts[2])
    else { return nil }
    (major, minor, patch) = (a, b, c)
  }
  public static func < (l: AppVersion, r: AppVersion) -> Bool {
    (l.major, l.minor, l.patch) < (r.major, r.minor, r.patch)
  }
  public var description: String { "\(major).\(minor).\(patch)" }
}

/// What /versions.json says of the iPhone app (its `ios`): the newest version in the App
/// Store, the oldest that may play online, and the oldest that may be played at all.
public struct AppVersions: Equatable, Sendable {
  public let appStore: AppVersion
  public let onlinePlay: AppVersion?
  public let supported: AppVersion?

  public init(appStore: AppVersion, onlinePlay: AppVersion? = nil, supported: AppVersion? = nil) {
    self.appStore = appStore
    self.onlinePlay = onlinePlay
    self.supported = supported
  }

  /// The file's version this build reads (docs/VERSIONS.md `schema`).
  public static let schema = 1
  /// A file larger than this is not the site's.
  public static let maxBytes = 16 * 1024

  /// This platform's block of the file as the site serves it, or nil for anything this
  /// build cannot trust: not JSON, another `schema`, a version that is not "1.2.3", or one
  /// an app would be sent to that is newer than the App Store's (a player is never told to
  /// update to a version they cannot get), or `appStore` null (the platform is in no
  /// store). Fields it does not know are left alone. nil says nothing.
  public static func parse(_ data: Data, platform: ApplePlatform = .current) -> AppVersions? {
    RemoteSettings.parse(data, platform: platform)?.versions
  }

  /// One platform's block (`ios`, `tvos` or `visionos`), as `parse` reads it.
  static func block(_ value: Any?) -> AppVersions? {
    guard let block = value as? [String: Any], let text = block["appStore"] as? String,
      let store = AppVersion(text)
    else { return nil }
    var floors: [AppVersion?] = []
    for key in ["onlinePlay", "supported"] {
      switch block[key] {
      case nil, is NSNull: floors.append(nil)
      case let text as String:
        guard let v = AppVersion(text), v <= store else { return nil }
        floors.append(v)
      default: return nil
      }
    }
    return AppVersions(appStore: store, onlinePlay: floors[0], supported: floors[1])
  }
}

/// The Apple platform this build is for, and the block of /versions.json it reads: the
/// iPhone and iPad `ios`, the Apple TV `tvos`, the Vision Pro `visionos`.
public enum ApplePlatform: String, Sendable, CaseIterable {
  case ios, tvos, visionos

  public static var current: ApplePlatform {
    #if os(tvOS)
      .tvos
    #else
      .ios
    #endif
  }
}

/// The apps' riskier features, each with a switch in /versions.json's `features` for a
/// fault found in the field (the web's docs/VERSIONS.md). Off hides its way in, never
/// stops what is under way.
/// `reels` is not one: the highlight reels went in web 3.0.24, and this build has none, so
/// the switch, kept on for the App Store's older apps, is a name it ignores.
public enum RemoteFeature: String, Sendable, CaseIterable {
  /// Sharing a match against the computer (the api's `share`).
  case share
  /// The open games list (the pitch server's `GET /open`); a link or code still joins.
  case openGames
  /// A host's best-of series in the lobby; a series under way plays on.
  case bestOf
  /// The app's error reports (the api's `report`, `kind: "error"`).
  case errorReports
}

/// The social release's switches (2.1; the web's docs/VERSIONS.md, `social.<name>`): each
/// on only when the file says exactly `true`, the opposite of `RemoteFeature`.
public enum SocialPart: String, Sendable, CaseIterable {
  /// Signing in, the player card, its status on home and the account card.
  case accounts
  /// Revision 3 joins with the card, house pitches, Playing now, near me, Watch a pitch.
  case pitches
  case badges
  case names
  case bots
  /// (3.0) A signed-in player types their own name and a lasting pitch's name; the api
  /// judges each (backend/api/API.md "Typed names"). Ships off.
  case typedNames
  /// (3.0) Chips on your profile: the balance, today's five baseline kubbs and the newest
  /// payments (backend/api/API.md "Chips"). The api pays them whatever this says; this
  /// only shows them, and the api's `preview` shows them first to the accounts it names.
  /// Ships off.
  case chips
  /// (3.0) Emotes (the web's docs/EMOTES.md): the emote button in a match, the shop and favorites from the profile, Most used on a profile and a pitch's
  /// card. The api's `preview` (the chips answer's) shows them first to the accounts it
  /// names. Needs `accounts`, `pitches` and `badges`. Ships off.
  case emotes
  case appleSignIn, appleLink, appleCreate, accountRecovery, steamPair
}

/// The whole of /versions.json as this build reads it (the web's docs/VERSIONS.md "What
/// the Apple apps mirror"): this platform's versions, the pitch server to play on, the
/// switches, and the announcement. A file that is not JSON, or whose `schema` is not 1,
/// is no file (`parse` is nil: keep what was last read, else the build's own defaults).
/// Within a readable file each part stands alone: one that is missing or not valid says
/// nothing (the default) and the others still count.
public struct RemoteSettings: Equatable, Sendable {
  /// This platform's block, nil when it says nothing.
  public let versions: AppVersions?
  /// The first address in `pitch.servers` an app may take, nil for none.
  public let pitchServer: URL?
  /// The switches that are exactly `false`.
  public let off: Set<RemoteFeature>
  /// One plain line to show on the first screen, nil for none.
  public let announcement: String?
  /// The social switches that are exactly `true`.
  public let social: Set<SocialPart>

  public init(
    versions: AppVersions? = nil, pitchServer: URL? = nil, off: Set<RemoteFeature> = [],
    announcement: String? = nil, social: Set<SocialPart> = []
  ) {
    self.versions = versions
    self.pitchServer = pitchServer
    self.off = off
    self.announcement = announcement
    self.social = social
  }

  /// A social part is on only when the file says exactly `true`.
  public func socialOn(_ part: SocialPart) -> Bool { social.contains(part) }

  /// A feature is off only when the file says exactly `false`; anything else, and no
  /// file, is on.
  public func isOn(_ feature: RemoteFeature) -> Bool { !off.contains(feature) }

  /// The most characters an announcement may have.
  public static let announcementMax = 120

  public static func parse(_ data: Data, platform: ApplePlatform = .current) -> RemoteSettings? {
    guard data.count <= AppVersions.maxBytes,
      let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let schema = file["schema"] as? NSNumber, CFGetTypeID(schema) == CFNumberGetTypeID(),
      schema.intValue == AppVersions.schema, schema.doubleValue == Double(AppVersions.schema)
    else { return nil }
    let servers = (file["pitch"] as? [String: Any])?["servers"] as? [Any] ?? []
    let features = file["features"] as? [String: Any] ?? [:]
    var off: Set<RemoteFeature> = []
    for feature in RemoteFeature.allCases {
      if let v = features[feature.rawValue] as? NSNumber, CFGetTypeID(v) == CFBooleanGetTypeID(), !v.boolValue {
        off.insert(feature)
      }
    }
    let socialBlock = file["social"] as? [String: Any] ?? [:]
    var social: Set<SocialPart> = []
    for part in SocialPart.allCases {
      if let v = socialBlock[part.rawValue] as? NSNumber, CFGetTypeID(v) == CFBooleanGetTypeID(), v.boolValue {
        social.insert(part)
      }
    }
    return RemoteSettings(
      versions: AppVersions.block(file[platform.rawValue]),
      pitchServer: servers.lazy.compactMap { ($0 as? String).flatMap(pitchServer) }.first,
      off: off,
      announcement: (file["announcement"] as? String).flatMap(announcement),
      social: social)
  }

  /// An address an app may take: `wss://<name>.throwingwood.workers.dev`, with no user,
  /// port, path, query or fragment (the web's `PITCH_SERVER`).
  static func pitchServer(_ text: String) -> URL? {
    guard text.wholeMatch(of: /wss:\/\/[a-z0-9-]{1,63}\.throwingwood\.workers\.dev/) != nil else { return nil }
    return URL(string: text)
  }

  /// A line an app may show: text of 1 to 120 characters, not blank, with no control
  /// character or line break. It is shown as plain text, never as Markdown or a link.
  static func announcement(_ text: String) -> String? {
    let scalars = text.unicodeScalars
    guard !scalars.isEmpty, scalars.count <= announcementMax,
      !text.trimmingCharacters(in: .whitespaces).isEmpty,
      !scalars.contains(where: { $0.properties.generalCategory == .control || $0 == "\u{2028}" || $0 == "\u{2029}" })
    else { return nil }
    return text
  }
}

/// The announcements a player closed (the web's docs/VERSIONS.md, "Announcement"):
/// closing one hides that exact text on this device for good, and a different text shows
/// afresh. The last few closed are kept.
public enum ClosedAnnouncements {
  static let key = "announcement.closed"
  static let kept = 20

  /// The line to show: `text`, unless the player closed that exact text.
  public static func shown(_ text: String?, store: UserDefaults = .standard) -> String? {
    guard let text, !(store.stringArray(forKey: key) ?? []).contains(text) else { return nil }
    return text
  }

  /// The player closed `text`.
  public static func close(_ text: String, store: UserDefaults = .standard) {
    var closed = (store.stringArray(forKey: key) ?? []).filter { $0 != text }
    closed.append(text)
    store.set(Array(closed.suffix(kept)), forKey: key)
  }
}

/// What this build tells its player, calmest first.
public enum UpdateState: Equatable, Sendable {
  /// Nothing to say: this build is the App Store's or newer (a TestFlight build), or the
  /// file is missing or could not be read.
  case current
  /// A newer version is in the App Store: a quiet line on home, never in the way of play.
  case available
  /// Older than the oldest that plays online: online play is one card; the computer and
  /// practice play on.
  case updateToPlayOnline
  /// Older than the oldest supported at all (only if the owner sets it, off by default):
  /// one card on launch.
  case updateToKeepPlaying

  /// This build (`app`, its CFBundleShortVersionString) against the file. An app version
  /// that is not "1.2.3", or no file, is `current`.
  public static func of(app: String, versions: AppVersions?) -> UpdateState {
    guard let versions, let mine = AppVersion(app) else { return .current }
    if let floor = versions.supported, mine < floor { return .updateToKeepPlaying }
    if let floor = versions.onlinePlay, mine < floor { return .updateToPlayOnline }
    if mine < versions.appStore { return .available }
    return .current
  }

  /// Online play is held behind the update card.
  public var blocksOnline: Bool { self == .updateToPlayOnline || self == .updateToKeepPlaying }
}

/// Asks the site for /versions.json, at launch and on PLAY ONLINE, at most once every
/// `every` after an answer it could read (and `retry` after one it could not), keeping
/// the last good answer on the device so a launch offline says what the last one said.
/// A missing, malformed or unreachable file changes nothing. The ask is a plain GET with
/// no cookies, no cache and nothing about the player or the device.
@MainActor public final class UpdateCheck {
  public typealias Fetch = @Sendable (URL) async throws -> Data

  /// About four asks a day at most.
  public static let every: TimeInterval = 6 * 60 * 60
  /// After an ask that failed (offline, or a file it could not read), once a file was read.
  public static let retry: TimeInterval = 30 * 60
  /// How long the app waits before each new ask while no file was ever read: 15 s, twice
  /// as long each time, `retry` at most.
  public static func firstWait(_ failures: Int) -> TimeInterval {
    min(retry, 15 * pow(2, Double(min(max(failures, 0), 10))))
  }
  static let keptKey = "update.versions"
  static let askedKey = "update.askedAt"
  static let answeredKey = "update.answeredAt"

  public let url: URL
  public let app: String
  /// The whole file last read (kept on the device), nil before any.
  public private(set) var settings: RemoteSettings?
  /// This platform's block of it.
  public var versions: AppVersions? { settings?.versions }
  public var state: UpdateState { .of(app: app, versions: versions) }
  /// Whether a feature's way in shows (`RemoteSettings.isOn`; on with no file).
  public func isOn(_ feature: RemoteFeature) -> Bool { settings?.isOn(feature) ?? true }
  /// The announcement to show, nil for none.
  public var announcement: String? { settings?.announcement }
  /// Called on the main actor when `state` changes.
  public var onChange: ((UpdateState) -> Void)?
  /// Called on the main actor when anything the file says changes.
  public var onSettings: ((RemoteSettings) -> Void)?

  private let store: UserDefaults
  private let fetch: Fetch
  private let now: () -> Date
  private var asking = false

  public init(
    url: URL, app: String, store: UserDefaults = .standard, fetch: @escaping Fetch = UpdateCheck.plainGet,
    now: @escaping () -> Date = Date.init
  ) {
    self.url = url
    self.app = app
    self.store = store
    self.fetch = fetch
    self.now = now
    settings = store.data(forKey: Self.keptKey).flatMap { RemoteSettings.parse($0) }
  }

  /// Asks the site now when it is time to; quietly does nothing otherwise, or on any
  /// failure. Returns whether it asked.
  @discardableResult public func ask() async -> Bool {
    let t = now().timeIntervalSince1970
    let answered = store.double(forKey: Self.answeredKey)
    let asked = store.double(forKey: Self.askedKey)
    // a clock set back makes every gap negative: ask again then
    let fresh = answered > 0 && t - answered >= 0 && t - answered < Self.every
    // with no file ever read (a first launch offline) there is no wait: Sign in and the
    // rest of the social parts show only once it is
    let recent = settings != nil && asked > 0 && t - asked >= 0 && t - asked < Self.retry
    guard !asking, !fresh, !recent else { return false }
    asking = true
    defer { asking = false }
    store.set(t, forKey: Self.askedKey)
    guard let data = try? await fetch(url), let read = RemoteSettings.parse(data) else { return true }
    store.set(data, forKey: Self.keptKey)
    store.set(t, forKey: Self.answeredKey)
    let before = state
    let changed = read != settings
    settings = read
    if state != before { onChange?(state) }
    if changed { onSettings?(read) }
    return true
  }

  /// No file was ever read (a first launch with no network): goes on asking, ever more
  /// slowly (`firstWait`), until one is. Returns at once when one is kept.
  public func askUntilRead(
    wait: (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
  ) async {
    var failures = 0
    while settings == nil {
      guard (try? await wait(Self.firstWait(failures))) != nil else { return }
      await ask()
      failures += 1
    }
  }

  /// The site's file, fetched as plainly as a file can be: an ephemeral session (no
  /// cookies, no cache, no credentials), a GET, 10 s, 200 only, 16 KB at most.
  public static let plainGet: Fetch = { url in try await get(url, maxBytes: AppVersions.maxBytes) }

  /// How the site's files are asked for: no cookies, no URL cache, 10 s.
  nonisolated static var plain: URLSessionConfiguration {
    let config = URLSessionConfiguration.ephemeral
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    config.httpShouldSetCookies = false
    config.httpCookieAcceptPolicy = .never
    config.urlCache = nil
    config.timeoutIntervalForRequest = 10
    config.timeoutIntervalForResource = 15
    return config
  }

  /// A plain GET of one of the site's files: an ephemeral session, no cookies, no URL
  /// cache, 10 s, 200 only, at most `maxBytes`. A file is kept with its ETag (`kept`) and
  /// asked again with `If-None-Match`; a 304 answers from the kept copy (`KeptFetch`).
  public static func get(_ url: URL, maxBytes: Int, kept: KeptFetch? = .shared) async throws -> Data {
    let session = URLSession(configuration: plain)
    defer { session.finishTasksAndInvalidate() }
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    if let kept { request = kept.request(url) }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    if let kept {
      return try kept.answer(url, status: http.statusCode, tag: http.value(forHTTPHeaderField: "ETag"), data: data, maxBytes: maxBytes)
    }
    guard http.statusCode == 200, data.count <= maxBytes else { throw URLError(.badServerResponse) }
    return data
  }
}

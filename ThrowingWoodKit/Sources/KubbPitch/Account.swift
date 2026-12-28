import Foundation
import Security

// Accounts (Throwing Wood 2.1; the web's src/net/account.js and backend/api/API.md
// "Accounts"). An account is an email address no other player ever sees, and a player card
// everyone on a pitch with you sees: a generated name, one of the nine scene kings and a
// city picked from the api's search (Jamie, 2026-12-08). Nothing on the card is typed.
// Accounts are optional and for players 13 and older: one unticked box, no birth date.
//
// The session is the api's cookie (`__Host-tw_session` in production, `tw_session` on the
// local stand-in). The app never lets URLSession keep it: it reads the cookie from each
// answer's Set-Cookie, keeps it in the Keychain (this device only), and sends it as a
// Cookie header on the account calls alone. It is never logged or put in a report.

/// A city as the api's search gives it: `{ name, region, country, lat, lon }`, the point
/// rounded to 0.1 degree. Kept as the api sent it, so a card saved sends back exactly
/// what the search answered (the api asks the search again and compares).
public struct AccountCity: Equatable, Sendable, Identifiable {
  public let raw: JSONText
  public let name: String
  public let region: String
  public let country: String
  public var id: String { raw.text }

  public static func read(_ node: JSONNode?) -> AccountCity? {
    guard let node, node.kind == .object, let name = node["name"]?.string, !name.isEmpty else { return nil }
    return AccountCity(
      raw: node.raw, name: name, region: node["region"]?.string ?? "", country: node["country"]?.string ?? "")
  }

  /// "Saint Paul, Minnesota, United States" (the web's cityText).
  public var text: String { [name, region, country].filter { !$0.isEmpty }.joined(separator: ", ") }

  /// "Saint Paul, Minnesota": as a profile line says it (the web's `cityWords`).
  public var line: String { [name, region].filter { !$0.isEmpty }.joined(separator: ", ") }
}

/// The player card: `{ name, king, city }`.
public struct AccountCard: Equatable, Sendable {
  public let name: String
  /// A scene id (`day`, `beach`, `night`, `tournament`, `court`, `snow`, `bw`, `neon`,
  /// `mars`): that scene's king.
  public let king: String
  public let city: AccountCity?

  public init(name: String, king: String, city: AccountCity?) {
    self.name = name
    self.king = king
    self.city = city
  }

  static func read(_ node: JSONNode?) -> AccountCard? {
    guard let node, node.kind == .object, let name = node["name"]?.string, let king = node["king"]?.string
    else { return nil }
    return AccountCard(name: name, king: king, city: AccountCity.read(node["city"]))
  }
}

/// `account`: `{ id, email, newsletter, card, created, tag }`.
public struct Account: Equatable, Sendable {
  public let id: String
  public let email: String
  public let newsletter: Bool
  public let card: AccountCard?
  /// The player's tag (3.0, "#K7QM3RXT"), or nil when the answer has none.
  public let tag: String?
  /// Their most used emotes (3.0, `emotes: [{ id, count }]`), as the api gave them.
  public var emotes: [EmoteCount] = []
  public var linked: [String] = []
  public var recoveryEmail: String?
  public var emailDisabled = false
  public var appleInactive = false
  public var language: GameLanguage?
  public var deviceLanguage: GameLanguage?
  /// Omitted when this account has no modes. This choice follows the player.
  public var turnNotices: Bool?

  public init(
    id: String, email: String, newsletter: Bool, card: AccountCard?, tag: String? = nil, emotes: [EmoteCount] = []
  ) {
    self.id = id
    self.email = email
    self.newsletter = newsletter
    self.card = card
    self.tag = tag
    self.emotes = emotes
  }

  package static func read(_ node: JSONNode?) -> Account? {
    guard let node, node.kind == .object, let id = node["id"]?.string, let email = node["email"]?.string
    else { return nil }
    var account = Account(
      id: id, email: email, newsletter: node["newsletter"]?.bool == true, card: AccountCard.read(node["card"]),
      tag: Tags.read(node["tag"]?.string), emotes: EmoteCount.list(node["emotes"]))
    account.linked = node["linked"]?.items.compactMap { $0.string } ?? []
    account.recoveryEmail = node["recoveryEmail"]?.string
    account.emailDisabled = node["emailDisabled"]?.bool == true
    account.appleInactive = node["appleInactive"]?.bool == true
    account.turnNotices = node["turnNotices"]?.bool
    account.language = node["language"]?.string.flatMap(GameLanguage.init(rawValue:))
    account.deviceLanguage = node["deviceLanguage"]?.string.flatMap(GameLanguage.init(rawValue:))
    return account
  }
}

/// The scene kings a card may wear, in the engine's catalogue order (the api's `KINGS`).
public enum AccountKings {
  public static let ids = ["day", "beach", "night", "tournament", "court", "snow", "bw", "neon", "mars"]
}

/// What a person types, checked before anything is sent (the web's account.js). The api
/// checks again; these only keep SEND off until it could work.
public enum AccountInput {
  /// A name, an at sign, a domain with a dot, no spaces, at most 254 characters.
  public static func validEmail(_ text: String) -> Bool {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.count <= 254 && t.wholeMatch(of: /[^\s@]{1,64}@[^\s@]+\.[^\s@.]{2,}/) != nil
  }
  /// SEND is on only when the address looks right.
  public static func canSend(email: String) -> Bool { validEmail(email) }
  /// Six digits, as the mail shows them; spaces and dashes typed between are dropped.
  public static func cleanCode(_ text: String) -> String { text.filter { $0 != " " && $0 != "-" } }
  public static func validCode(_ text: String) -> Bool {
    cleanCode(text).wholeMatch(of: /[0-9]{6}/) != nil
  }
}

/// The browser and app both require the prefix. A TV code is never a Steam request.
public struct SteamPairCode: Equatable, Sendable {
  public let value: String

  public init?(_ input: String) {
    let code = input.filter { !$0.isWhitespace && $0 != "-" }
    guard code.utf8.count == 13, code.allSatisfy({ $0.isASCII }) else { return nil }
    let upper = code.uppercased()
    let suffix = upper.dropFirst(5)
    guard upper.hasPrefix("STEAM"), suffix.allSatisfy({ "23456789ABCDEFGHJKMNPQRSTVWXYZ".contains($0) })
    else { return nil }
    value = "STEAM-\(suffix.prefix(4))-\(suffix.suffix(4))"
  }
}

/// The api's error codes in the game's words (the web's ACCOUNT_WORDS).
public enum AccountWords {
  public static var byCode: [String: String] {
    [
      "bad-email": gameText("That does not look like an email address."),
      "not-13": gameText("Accounts are for players 13 and older."),
      "turnstile": gameText("The check did not go through. Try again."),
      "slow-down": gameText("Too many tries. Wait a few minutes and try again."),
      "expired": gameText("That code or link has run out. Send a new one."),
      "bad-code": gameText("That code is not right. Check the mail and try again."),
      "signed-out": gameText("You are signed out."),
      "bad-name": gameText("That name cannot be used. Shuffle for another."),
      "bad-king": gameText("Pick one of the kings."),
      "bad-city": gameText("Pick a city from the list."),
      "accounts-off": gameText("Accounts are not open yet."),
    ]
  }
  public static var unreachable: String { gameText("Could not reach the server. Check the connection and try again.") }
  /// One sign-in at a time (API.md): this device was signed out by a sign-in elsewhere.
  public static var endedElsewhere: String { gameText("You were signed out because your account signed in on another device.") }
  public static func of(_ error: Error) -> String {
    (error as? PitchError).flatMap { byCode[$0.code] } ?? unreachable
  }
}

// MARK: - The session

/// Where the device keeps its sign-in: the cookie's name and value.
@MainActor public protocol AccountSessionStore: AnyObject {
  func load() -> (name: String, value: String)?
  var appleUser: String? { get }
  func save(name: String, value: String, appleUser: String?)
  func clear()
}

extension AccountSessionStore {
  public func save(name: String, value: String) { save(name: name, value: value, appleUser: nil) }
}

// Only an Apple sign-in stores the credential identifier. The same encrypted
// item holds both fields so a replaced cookie cannot inherit another user.
struct AppleSessionRecord: Codable {
  let cookie: String
  let user: String
}

/// The session in the Keychain, this device only, after its first unlock: service
/// `com.throwingwood.account`, account `session`.
@MainActor public final class KeychainAccountSession: AccountSessionStore {
  public static let shared = KeychainAccountSession()
  let service: String
  public init(service: String = "com.throwingwood.account") { self.service = service }
  private var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
      kSecAttrAccount as String: "session",
    ]
  }
  private func data() -> Data? {
    var q = query
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
    return data
  }
  public func load() -> (name: String, value: String)? {
    guard let data = data() else { return nil }
    let record = try? JSONDecoder().decode(AppleSessionRecord.self, from: data)
    return AccountCookie.decode(record?.cookie ?? String(decoding: data, as: UTF8.self))
  }
  public var appleUser: String? {
    guard let data = data() else { return nil }
    return (try? JSONDecoder().decode(AppleSessionRecord.self, from: data))?.user
  }
  public func save(name: String, value: String, appleUser: String?) {
    let cookie = "\(name)=\(value)"
    var data = Data(cookie.utf8)
    if let appleUser {
      guard let encoded = try? JSONEncoder().encode(AppleSessionRecord(cookie: cookie, user: appleUser)) else { return }
      data = encoded
    }
    let found = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    guard found == errSecItemNotFound else { return }
    var add = query
    add[kSecValueData as String] = data
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    SecItemAdd(add as CFDictionary, nil)
  }
  public func clear() { SecItemDelete(query as CFDictionary) }
}

/// The session in memory (tests).
@MainActor public final class MemoryAccountSession: AccountSessionStore {
  public var kept: (name: String, value: String)?
  public init() {}
  public func load() -> (name: String, value: String)? { kept }
  public private(set) var appleUser: String?
  public func save(name: String, value: String, appleUser: String?) {
    kept = (name, value)
    self.appleUser = appleUser
  }
  public func clear() {
    kept = nil
    appleUser = nil
  }
}

/// Where this build came from (3.0; the web's docs/VERSIONS.md "What the Apple apps mirror"
/// 8): `testflight` for a TestFlight build (its receipt is the sandbox's), nil for an App
/// Store build, a Debug build and the simulator.
public enum BuildChannel {
  public static let current: String? = {
    #if DEBUG || targetEnvironment(simulator)
      return nil
    #else
      return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" ? "testflight" : nil
    #endif
  }()
}

/// The api's session cookie, read from a Set-Cookie header.
public enum AccountCookie {
  /// Production's (on throwingwood.com) and the local stand-in's.
  public static let names = ["__Host-tw_session", "tw_session"]

  /// What one answer says about the session: `.set(name, value)`, `.cleared` (the cookie
  /// emptied or made to expire), or nil when it says nothing about it.
  public enum Change: Equatable, Sendable {
    case set(name: String, value: String)
    case cleared
  }

  /// Every Set-Cookie line of an answer. HTTPURLResponse joins repeated headers with
  /// commas, and a cookie's Expires holds one too, so each line is found by its name.
  public static func change(_ header: String?) -> Change? {
    guard let header else { return nil }
    for name in names {
      guard let start = header.range(of: name + "=") else { continue }
      // a longer cookie's name ending in this one (`x__Host-tw_session`) is not this one
      if start.lowerBound > header.startIndex {
        let before = header[header.index(before: start.lowerBound)]
        guard before == "," || before == " " || before == ";" else { continue }
      }
      let rest = header[start.upperBound...]
      let value = String(rest.prefix { $0 != ";" && $0 != "," }).trimmingCharacters(in: .whitespaces)
      // the api clears it with an empty value and `Max-Age=0` (backend/api/accounts.mjs)
      let attributes = rest.split(separator: ";").dropFirst().prefix(6).map {
        $0.trimmingCharacters(in: .whitespaces).lowercased()
      }
      if value.isEmpty || attributes.contains("max-age=0") { return .cleared }
      guard value.wholeMatch(of: /[A-Za-z0-9._~+\/=-]{8,512}/) != nil else { return nil }
      return .set(name: name, value: value)
    }
    return nil
  }

  static func decode(_ text: String) -> (name: String, value: String)? {
    guard let eq = text.firstIndex(of: "=") else { return nil }
    let name = String(text[..<eq])
    let value = String(text[text.index(after: eq)...])
    guard names.contains(name), !value.isEmpty else { return nil }
    return (name, value)
  }
}

// MARK: - The calls

/// The api's account calls (backend/api/API.md "Accounts"), at `<base><call>` with the
/// session as a Cookie header. No `Origin` header: the api answers a request without one
/// as the app's. Each failure throws a `PitchError` whose code is the api's (`bad-email`,
/// `not-13`, `turnstile`, `slow-down`, `expired`, `bad-code`, `signed-out`, `bad-name`,
/// `bad-king`, `bad-city`, `no-card`, `accounts-off`), or the network's (`timeout`,
/// `closed`, `unavailable`). A `signed-out` answer forgets the kept session.
@MainActor public final class AccountAPI {
  public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)
  public let base: URL
  public let appVersion: String
  public var timeout: TimeInterval = 15
  let session: any AccountSessionStore
  private let fetch: Fetch
  /// Told when a call this device made with a session answers `signed-out`: the session
  /// ended on the server (one sign-in at a time, API.md: signing in on another device signs
  /// this one out; or SIGN OUT EVERYWHERE elsewhere). `AccountStore` goes back to the guest.
  public var onSignedOut: (@MainActor () -> Void)?
  /// The answers the tabs open on, kept (KeptAnswers; the web's read-cache.js): every
  /// write through this door forgets them, a signed-out answer forgets everything.
  public let kept: KeptAnswers
  /// Whether this device's signed-in calls say it plays as the account
  /// (`x-throwing-wood-active: 1`, API.md "The device in use", web 3.2.25): the iPhone,
  /// iPad and Vision Pro do; the Apple TV's session is apart (DisplayAccount turns it off).
  public var inUse = true
  public static let inUseHeader = "x-throwing-wood-active"
  /// Told the game modes a Home call answered (`home()`).
  public var homeModes: (@MainActor (JSONNode) -> Void)?
  /// The gifts the last Home call named, until they are taken (`takeNews`).
  var news: GiftNews?

  /// Never URLSession's own cookie jar: the session is the Keychain's alone. One for all
  /// the calls, so they share a connection.
  private nonisolated static let calls: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.httpCookieStorage = nil
    config.httpShouldSetCookies = false
    config.httpCookieAcceptPolicy = .never
    config.urlCache = nil
    return URLSession(configuration: config)
  }()

  public init(
    base: URL, appVersion: String, session: any AccountSessionStore, kept: KeptAnswers? = nil, fetch: Fetch? = nil
  ) {
    self.base = base
    self.appVersion = appVersion
    self.session = session
    self.kept = kept ?? KeptAnswers()
    self.fetch = fetch ?? { try await Self.calls.data(for: $0) }
  }

  /// The device holds a session (it may have ended on the server: `me()` says).
  public var holdsSession: Bool { session.load() != nil }
  /// The kept session as a Cookie header's value, for the one other call that carries it
  /// (`PitchAPI.share`, so the api vouches for the sharer's own name). Never logged.
  public var sessionCookie: String? { session.load().map { "\($0.name)=\($0.value)" } }

  func request(_ call: String, method: String = "GET", query: [URLQueryItem] = [], body: JS? = nil) -> URLRequest {
    // a call through `WatchCalls.Send` carries its query in its path ("account/chips?variant=any")
    let named = call.split(separator: "?", maxSplits: 1).map(String.init)
    let call = named.first ?? call
    let query = named.count > 1 ? (URLComponents(string: "?" + named[1])?.queryItems ?? []) + query : query
    var parts = URLComponents(url: base.appendingPathComponent(call), resolvingAgainstBaseURL: false)!
    if !query.isEmpty { parts.queryItems = query }
    var request = URLRequest(url: parts.url!)
    request.httpMethod = method
    request.timeoutInterval = timeout
    request.httpShouldHandleCookies = false
    request.setValue("ThrowingWood/\(appVersion) (ios)", forHTTPHeaderField: "User-Agent")
    if appVersion.hasPrefix("4.") { request.setValue("4.1", forHTTPHeaderField: "x-throwing-wood-modes") }
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let kept = session.load() { request.setValue("\(kept.name)=\(kept.value)", forHTTPHeaderField: "Cookie") }
    // a TestFlight build says so on its signed-in calls, for the Tester badge (API.md "Badges")
    if let channel = BuildChannel.current, session.load() != nil {
      request.setValue(channel, forHTTPHeaderField: "x-throwing-wood-channel")
    }
    // the player's time zone on every signed-in call, for the day chips run in (3.0, API.md
    // "Chips")
    if session.load() != nil, let zone = ChipsZone.name() {
      request.setValue(zone, forHTTPHeaderField: ChipsZone.header)
    }
    // one device in use at a time (API.md "The device in use"): a call without it never
    // holds the account and is never refused
    if inUse, session.load() != nil, !call.hasPrefix("account/steam/pair/") {
      request.setValue("1", forHTTPHeaderField: Self.inUseHeader)
    }
    if let body {
      if method == "GET" { request.httpMethod = "POST" }
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      if appVersion.hasPrefix("4."), call == "account/device", method == "PUT", case .object(let fields) = body {
        request.httpBody = Data(JS.object(fields + [("modeTurns", .bool(true))]).ascii.utf8)
      } else {
        request.httpBody = Data(body.ascii.utf8)
      }
    }
    return request
  }

  /// Any signed-in call of the api (Watch a pitch, badges, places): the session sent, its
  /// answer read as `call` reads it.
  @discardableResult
  public func send(
    _ path: String, method: String = "GET", query: [URLQueryItem] = [], body: JS? = nil, notFound: String? = nil
  ) async throws -> JSONNode {
    try await call(request(path, method: method, query: query, body: body), notFound: notFound)
  }

  /// One call: the session the answer sets or clears is kept, a refusal throws its code,
  /// and a 2xx answer with no body (204) is an empty object.
  @discardableResult
  /// `notFound`: a 404 throws this code whatever its body (a code the api has no answer
  /// for may be answered by CloudFront's HTML: API.md "The pitch record").
  func call(_ request: URLRequest, notFound: String? = nil, appleUser: String? = nil, allowChoice: Bool = false) async throws -> JSONNode {
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await fetch(request)
    } catch let error as URLError {
      throw PitchError(error.code == .timedOut ? "timeout" : "closed")
    } catch let error as PitchError {
      throw error
    } catch {
      throw PitchError("closed")
    }
    // Requests outlive screens and sometimes the entire sign-in. A previous
    // account's reply must never touch the current cookie or reach the caller.
    guard request.value(forHTTPHeaderField: "Cookie") == sessionCookie else { throw CancellationError() }
    try Task.checkCancellation()
    let http = response as? HTTPURLResponse
    let status = http?.statusCode ?? 200
    switch AccountCookie.change(http?.value(forHTTPHeaderField: "Set-Cookie")) {
    case .set(let name, let value)?: session.save(name: name, value: value, appleUser: appleUser)
    case .cleared?: session.clear()
    case nil: break
    }
    let text = String(decoding: data, as: UTF8.self)
    let node = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : try? JSONNode.parse(text)
    // a write the api answered, even with a refusal (a purchase that ran out of chips has
    // changed nothing, but a signed-out one has ended the session): the kept answers it
    // may have made stale are forgotten (the web's onWrite)
    let method = request.httpMethod ?? "GET"
    if method != "GET" {
      let ok = (200..<300).contains(status) && node?["error"] == nil
      kept.afterWrite(call: callName(request), method: method, answer: ok ? node : nil)
    }
    if status == 404, let notFound { throw PitchError(notFound) }
    let sent = request.value(forHTTPHeaderField: "Cookie") != nil
    if let code = node?["error"]?.string {
      if allowChoice, status == 409, code == "no-player", let proof = node?["proof"]?.string, !proof.isEmpty {
        throw EmailChoice(proof: proof)
      }
      if code == "signed-out" {
        session.clear()
        kept.clear()
        if sent { onSignedOut?() }
      }
      // a typed name refused (3.0): its why, suggestions and picker
      if code == "bad-name", let node, let refusal = NameRefusal.read(node) { throw refusal }
      throw PitchError(code, node?["message"]?.string ?? "")
    }
    guard (200..<300).contains(status) else {
      if status == 401 {
        session.clear()
        kept.clear()
        if sent { onSignedOut?() }
      }
      throw PitchError(status == 401 ? "signed-out" : status == 503 ? "unavailable" : status >= 500 ? "failed" : "unexpected-reply")
    }
    if let node {
      guard node.kind == .object else { throw PitchError("unexpected-reply") }
      return node
    }
    return try JSONNode.parse("{}")
  }

  /// A game was checked, or a gift taken, with no write from here to say so: the kept chips
  /// and badges are asked for again.
  public func forgetKept() { kept.forget(keeping: [KeptAnswers.account]) }

  /// A request's call, as the api names it ("account/chips"): its path under `base`.
  func callName(_ request: URLRequest) -> String {
    let path = request.url?.path ?? ""
    let root = base.path
    let rest = path.hasPrefix(root) ? String(path.dropFirst(root.count)) : path
    return rest.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
  }

  /// A read a tab opens on, through the kept answers (KeptAnswers): the kept answer at
  /// once when there is one, asked again behind it when stale; `onFresh` hears that a
  /// newer one is kept (read again to have it). `wait`: always the api's answer. `young`:
  /// only a kept answer that is not stale, else the api's.
  public func keptRead(
    _ path: String, query: [URLQueryItem] = [], wait: Bool = false, young: Bool = false,
    onFresh: (@MainActor () -> Void)? = nil
  ) async throws -> JSONNode {
    let wait = wait || (young && !kept.young(path))
    return try await kept.read(path, wait: wait, onFresh: onFresh) { [self] in try await self.send(path, query: query) }
  }

  /// The account's door as Watch, Badges, Chips and Emotes take it, with the reads a tab
  /// opens on kept: a GET of a kept call (`KeptAnswers.keeps`) answers from what is kept.
  public func keptSend(onFresh: (@MainActor () -> Void)? = nil) -> WatchCalls.Send {
    { [self] path, method, body in
      if method == "GET", body == nil, KeptAnswers.keeps(path) {
        return try await self.keptRead(path, onFresh: onFresh)
      }
      return try await self.send(path, method: method, body: body)
    }
  }

  private func account(_ node: JSONNode) throws -> Account {
    guard let account = Account.read(node["account"]) else { throw PitchError("unexpected-reply") }
    return account
  }

  /// `POST account/start`: mail a link and a six-digit code. `turnstile` is Cloudflare's
  /// token where the app has one; the api checks it (observe mode refuses nothing).
  public func start(email: String, newsletter: Bool, turnstile: String? = nil, existing: Bool = false,
    language: GameLanguage? = nil) async throws {
    var fields: [(String, JS)] = [
      ("email", .string(email.trimmingCharacters(in: .whitespacesAndNewlines))),
    ]
    if let turnstile, !turnstile.isEmpty { fields.append(("turnstile", .string(turnstile))) }
    fields.append(("newsletter", .bool(newsletter)))
    if existing { fields.append(("intent", .string("existing"))) }
    // the mail's language, for an address the api has none for (API.md "Language")
    if let language { fields.append(("language", .string(language.rawValue))) }
    try await call(request("account/start", method: "POST", body: .object(fields)))
  }

  /// `POST account/verify { email, code }`: signs in, the session kept.
  public func verify(email: String, code: String) async throws -> Account {
    try await verified(email: email, code: code).account
  }

  /// The same, with whether this sign-in made the account: the api's `made` (web #354),
  /// true only at the first verify of an address. The app counts `account_created` on it
  /// alone (the web's #359; docs/ANALYTICS.md), so signing back in never counts again.
  public func verified(email: String, code: String, existing: Bool = false) async throws -> (account: Account, made: Bool) {
    var fields: [(String, JS)] = [
      ("email", .string(email.trimmingCharacters(in: .whitespacesAndNewlines))),
      ("code", .string(AccountInput.cleanCode(code))),
    ]
    if existing { fields.append(("intent", .string("existing"))) }
    let body = JS.object(fields)
    // a code that has run out is 404 expired, through CloudFront an HTML /404.html
    let reply = try await call(request("account/verify", method: "POST", body: body), notFound: "expired", allowChoice: existing)
    return (try account(reply), reply["made"]?.bool == true)
  }

  /// `POST account/verify { token }`: a mailed link's token, opened in the app.
  public func verify(token: String) async throws -> Account {
    try account(
      try await call(
        request("account/verify", method: "POST", body: .object([("token", .string(token))])), notFound: "expired"))
  }

  /// `GET account`: the account, or nil when signed out (asks nothing without a session).
  /// `cached`: the kept account at once, asked again behind it, `onFresh` told of a
  /// different one; else the api's answer, kept with whose the kept answers are.
  public func me(cached: Bool = false, onFresh: (@MainActor () -> Void)? = nil) async throws -> Account? {
    guard holdsSession else {
      kept.setScope(nil)
      kept.clear()
      return nil
    }
    do {
      let node = try await kept.read(
        KeptAnswers.account, wait: !cached, onFresh: onFresh, scopeOf: { $0["account"]?["id"]?.string }
      ) { [self] in try await self.call(self.request("account")) }
      return try account(node)
    } catch let error as PitchError where error.code == "signed-out" {
      return nil
    }
  }

  /// `PUT account/card { name, king, city }`; no city is `city: null` (API.md "city
  /// optional").
  public func saveCard(name: String, king: String, city: AccountCity?) async throws -> Account {
    let body = JS.object([("name", .string(name)), ("king", .string(king)), ("city", city.map { .raw($0.raw) } ?? .null)])
    return try account(try await call(request("account/card", method: "PUT", body: body)))
  }

  /// `GET places?q=`: the city search, at most 8; nothing asked for under two characters.
  public func places(_ q: String) async throws -> [AccountCity] {
    let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.count >= 2 else { return [] }
    let reply = try await call(request("places", query: [URLQueryItem(name: "q", value: String(text.prefix(60)))]))
    return Array(reply["places"]?.items.compactMap(AccountCity.read).prefix(8) ?? [])
  }

  /// This switch affects every registered device. Following pitches is unchanged.
  public func setTurnNotices(_ on: Bool) async throws -> Account {
    try account(try await call(request("account/turn-notices", method: "PUT", body: .object([("on", .bool(on))]))))
  }

  /// `PUT account/newsletter { on }`.
  public func setNewsletter(_ on: Bool) async throws -> Account {
    try account(try await call(request("account/newsletter", method: "PUT", body: .object([("on", .bool(on))]))))
  }

  /// `POST account/signout`: this device, or with `everywhere` every session. The kept
  /// session goes whatever the api answers.
  public func signOut(everywhere: Bool = false) async throws {
    let original = sessionCookie
    defer {
      if sessionCookie == original {
        session.clear()
        // signed out here whatever the api said, and with it every kept answer (Codex
        // on #299: a timeout never reached the write's own forgetting)
        kept.setScope(nil)
        kept.clear()
      }
    }
    try await call(
      request("account/signout", method: "POST", body: .object(everywhere ? [("everywhere", .bool(true))] : [])))
  }

  /// `GET account/export`: everything kept about the account, as the api's JSON text.
  public func exportData() async throws -> JSONText {
    try await call(request("account/export")).raw
  }

  /// `POST account/use-here`: this device becomes the one in use, whoever held it (USE
  /// HERE; API.md "The device in use"). The other device's player is stopped by its pitch.
  public func useHere() async throws {
    let reply = try await call(request("account/use-here", method: "POST"))
    guard reply["here"]?.bool == true else { throw PitchError("unexpected-reply") }
  }

  /// `DELETE account`: the account and everything kept with it.
  public func remove() async throws {
    let original = sessionCookie
    try await call(request("account", method: "DELETE"))
    if sessionCookie == original { session.clear() }
  }

  /// `POST account/card-token`: the card signed for the pitch server, good for an hour.
  /// `pitch`: the pitch it is for, with `watch` when this device watches it (API.md "The
  /// device in use": a player's card for a pitch keeps this device the one in use; off a
  /// pitch, no body). Throws `active-elsewhere` while another device holds the account.
  public func cardToken(pitch: String? = nil, watch: Bool = false) async throws -> (card: String, expires: Date) {
    let body: JS? = pitch.map { code in .object([("pitch", .string(code))] + (watch ? [("watch", .bool(true))] : [])) }
    let reply = try await call(request("account/card-token", method: "POST", body: body))
    guard let card = reply["card"]?.string, card.hasPrefix("tw1."), card.count <= 1600,
      let ms = reply["expires"]?.double
    else { throw PitchError("unexpected-reply") }
    return (card, Date(timeIntervalSince1970: ms / 1000))
  }
}

// MARK: - The card for the pitch

/// The signed card a revision 3 join shows (PROTOCOL.md section 3b; the web's
/// cardKeeper): kept in memory, asked for again when it has under five minutes left, and
/// forgotten on sign-out. `current` never waits: a join without a fresh card goes as a
/// guest and the next one has it.
@MainActor public final class CardKeeper {
  public static let renewBefore: TimeInterval = 5 * 60
  private let ask: @MainActor (_ pitch: String?, _ watch: Bool) async throws -> (card: String, expires: Date)
  /// The time it reads and waits on: the system's, or a test's (`KitClock`).
  private let clock: any KitClock
  private var token: String?
  private var expires = Date.distantPast
  private var asking: Task<String?, Never>?
  /// The api said there is no card to have (signed out, no card, accounts off).
  public private(set) var none = false
  /// The api's last answer was that another device of the account is the one in use
  /// (`409 active-elsewhere`, API.md "The device in use"): no card until USE HERE. Not
  /// `none`: the next join asks again.
  public private(set) var elsewhere = false
  /// The pitch the cards are asked for (`use(pitch:watch:)`), and whether it is watched.
  public private(set) var pitch: String?
  public private(set) var watch = false
  /// Moves on every forget and renew: an answer asked for before is dropped, so a sign-out
  /// while a card is on its way never brings the old account's card back (Codex on #204).
  private var epoch = 0

  public init(
    ask: @escaping @MainActor (_ pitch: String?, _ watch: Bool) async throws -> (card: String, expires: Date),
    clock: any KitClock = SystemClock()
  ) {
    self.ask = ask
    self.clock = clock
  }
  public convenience init(api: AccountAPI) {
    self.init(ask: { [unowned api] pitch, watch in try await api.cardToken(pitch: pitch, watch: watch) })
  }

  /// The cards are for this pitch now (nil: off every pitch), as a player or a watcher
  /// (the web's cardKeeper `{ pitch, watch }`). Another pitch than the one held drops the
  /// card, so the next one is asked for it: a player's card asked for a pitch is what
  /// keeps this device the one in use, and so is its renewal while it stays there.
  public func use(pitch: String?, watch: Bool) {
    guard pitch != self.pitch || watch != self.watch else { return }
    self.pitch = pitch
    self.watch = watch
    epoch += 1
    asking = nil
    token = nil
    expires = .distantPast
    elsewhere = false
  }

  private var fresh: Bool { token != nil && expires.timeIntervalSince(clock.date) >= Self.renewBefore }

  /// The card to show on a join now, or nil (and one is asked for, for the next join).
  public func current() -> String? {
    if fresh { return token }
    if !none, !elsewhere { Task { _ = await self.ensure() } }
    return nil
  }

  /// A fresh card, asking the api when the one held is old.
  @discardableResult public func ensure() async -> String? {
    if fresh { return token }
    if none { return nil }
    if let asking { return await asking.value }
    let mine = epoch
    let (pitch, watch) = (self.pitch, self.watch)
    let task = Task<String?, Never> { @MainActor in
      defer { if self.epoch == mine { self.asking = nil } }
      do {
        let r = try await self.ask(pitch, watch)
        guard self.epoch == mine else { return nil }
        self.token = r.card
        self.expires = r.expires
        self.none = false
        self.elsewhere = false
        self.schedule()
      } catch let error as PitchError where error.code == "active-elsewhere" {
        guard self.epoch == mine else { return nil }
        self.token = nil
        self.elsewhere = true
      } catch let error as PitchError where ["signed-out", "no-card", "accounts-off"].contains(error.code) {
        guard self.epoch == mine else { return nil }
        self.token = nil
        self.none = true
      } catch {}
      return self.epoch == mine && self.fresh ? self.token : nil
    }
    asking = task
    return await task.value
  }

  /// A new card asked for a minute before the one held gets old, so a join (a reconnect
  /// among them) always has a fresh one (the web's cardKeeper schedule).
  private var timer: Task<Void, Never>?
  private func schedule() {
    timer?.cancel()
    guard token != nil else { return }
    let wait = max(1, expires.timeIntervalSince(clock.date) - Self.renewBefore - 60)
    timer = Task { @MainActor [weak self, clock] in
      do { try await clock.sleep(for: .seconds(wait)) } catch { return }
      guard let self, !self.none else { return }
      await self.renew()
    }
  }

  /// The card changed or the pitch said it expired: the next ask goes to the api.
  @discardableResult public func renew() async -> String? {
    epoch += 1
    asking = nil
    token = nil
    none = false
    return await ensure()
  }

  /// Signed out: nothing is shown on a join until a new sign-in.
  public func forget() {
    epoch += 1
    asking = nil
    token = nil
    elsewhere = false
    expires = .distantPast
    none = true
    timer?.cancel()
    timer = nil
  }
  /// Signed in again: the next ask goes to the api.
  public func allow() { none = false }
}

/// Another member's card as a revision 3 member view carries it:
/// `card: { name, king, country, signedIn: true, adorn?, city?, badges? }`. The name, king
/// and country beside the name, with a signed-in mark; the city (while the pitch server's
/// `CARD_CITY` is on) and the badges on their sheet (2.1.2, the Player board; the web's
/// `cardOf`, read as strictly).
public struct MemberCard: Equatable, Sendable {
  public let name: String
  public let king: String
  public let country: String
  /// The city on their profile, its name ("Göteborg"); nil when the card has none.
  public var city: String? = nil
  /// Their badges, `{ id: count and level 0...3 }`; nil when the card has none.
  public var badges: [String: BadgeCount]? = nil
  /// The pitches they play on most (3.0, pitch server 25: Open pitches only, names only,
  /// up to three); empty when the card has none.
  public var pitches: [String] = []
  /// Their tag (3.0, pitch server: the signed card's `t`), or nil when the card has none.
  public var tag: String? = nil
  /// From `tag/<TAG>` only (the 3.0 polish): the city's region ("MN"), when the card
  /// has one; when each badge reached its level (epoch ms); the Open pitches they play
  /// on (at most 3) and how many there are; the games the session shared with them.
  public var region: String? = nil
  public var earned: [String: Int] = [:]
  public var pitchList: [PlayerPitch] = []
  public var pitchesTotal: Int = 0
  public var withYou: Int = 0
  /// From `tag/<TAG>` only (3.0): their most used emotes, as the api gave them.
  public var emotes: [EmoteCount] = []
  /// From `tag/<TAG>` only: their Backyard's code, unless they hide it, and whether they
  /// are in the game now.
  public var backyard: String? = nil
  public var backyardHere = false
  /// "Bemidji, MN": the city as a profile line says it (the web's `cityWords`).
  public var cityLine: String? {
    guard let city else { return nil }
    return [city, region].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
  }

  public init(
    name: String, king: String, country: String, city: String? = nil, badges: [String: BadgeCount]? = nil,
    pitches: [String] = [], tag: String? = nil
  ) {
    self.name = name
    self.king = king
    self.country = country
    self.city = city
    self.badges = badges
    self.pitches = pitches
    self.tag = tag
  }

  public static func of(_ member: JSONNode?) -> MemberCard? {
    guard let card = member?["card"], card.kind == .object, card["signedIn"]?.bool == true,
      let name = card["name"]?.string
    else { return nil }
    return MemberCard(
      name: name, king: card["king"]?.string ?? "", country: card["country"]?.string ?? "",
      city: cityOf(card["city"]), badges: badgesOf(card["badges"]), pitches: pitchesOf(card["pitches"]),
      tag: Tags.read(card["tag"]?.string))
  }

  /// The web's `cardOf` pitches: names of 1 to 80 characters, the first three.
  static func pitchesOf(_ v: JSONNode?) -> [String] {
    Array((v?.items ?? []).compactMap { $0.string }.filter { !$0.isEmpty && $0.count <= 80 }.prefix(3))
  }

  /// "Göteborg, Sweden": the city and the country; the country alone without a city.
  public var place: String { [city ?? "", country].filter { !$0.isEmpty }.joined(separator: ", ") }

  /// The web's `cityOf`: a name of 1 to 80 characters.
  static func cityOf(_ v: JSONNode?) -> String? {
    guard let v, v.kind == .object, let name = v["name"]?.string, !name.isEmpty, name.count <= 80 else { return nil }
    return name
  }

  /// The web's `badgesOf`: at most 40 entries, each `id: [count, level]` with a letters-only
  /// id of 1 to 32, a count of 0 or more and a level of 0 to 3; nil when none is left.
  static func badgesOf(_ v: JSONNode?) -> [String: BadgeCount]? {
    guard let v, v.kind == .object else { return nil }
    var out: [String: BadgeCount] = [:]
    for (n, (id, x)) in v.members.enumerated() {
      if n >= 40 { break }
      guard (1...32).contains(id.count), id.allSatisfy({ $0.isASCII && $0.isLetter }), x.kind == .array,
        x.items.count == 2, let count = x.items[0].int, count >= 0, let level = x.items[1].int,
        (0...3).contains(level)
      else { continue }
      out[id] = BadgeCount(count, level)
    }
    return out.isEmpty ? nil : out
  }
}

extension Account {
  /// The linked methods Sign-in methods offers to manage, and so disconnect, by the site's
  /// switches (the api's rule, web #816): Apple while any of linking, signing in or recovery
  /// is open, so no stage of the rollout leaves a player linked with no way out; Steam with
  /// recovery. The api still asks for proof of an independent email. Whether this build can
  /// ask Apple anything does not matter: a disconnect never does.
  public func manageable(_ on: (SocialPart) -> Bool) -> [String] {
    var methods: [String] = []
    if linked.contains("apple"), on(.appleLink) || on(.appleSignIn) || on(.accountRecovery) { methods.append("apple") }
    if linked.contains("steam"), on(.accountRecovery) { methods.append("steam") }
    return methods
  }
}

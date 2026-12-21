import Foundation
import KubbEngine
import KubbPitch

// The apps' own errors, sent through the feedback channel (the owner, 2026-12-08: "through
// the existing feedback mechanism so it is one channel"): `POST report` with `kind:
// "error"` (the web's backend/api/API.md "An error report from an app"). Each distinct
// error once a launch, at most 5 a launch and 20 a UTC day on the device, never retried,
// from a release device build alone (never a test run), and only while versions.json's
// `errorReports` is not false. Version 2 (API.md "Version 2") adds the moment, the last
// crumbs and the match with every name a placeholder (ErrorDetail.swift). Nothing of the
// player's goes: no name, member id, pitch code, device model, locale or anything typed.

/// Where in the app an error happened (the API's `mode`).
public enum ErrorMode: String, Sendable, CaseIterable {
  case home, practice, solo, watch, pitch, observe, settings, other
}

/// One report's `r`, exactly the API's fields for an app.
public struct ErrorReport: Equatable, Sendable {
  public static let messageMax = 300
  public static let stackLines = 60
  public static let stackMax = 8000
  /// A whole report's body, ASCII JSON: over it the game goes, then the crumbs, then the
  /// stack.
  public static let bodyMax = 200 * 1024

  public let source = "error"
  public let message: String
  /// `#fileID:#line` frames, the throw's (where known) and the catch's.
  public let stack: [String]
  public let version: String?
  public let build: String?
  public let engine: String?
  public let client: ApplePlatform
  /// The device (`AppleDevice`): an iPhone, an iPad, the Mac app or an Apple TV.
  public let os: AppleDevice
  public let mode: ErrorMode?
  /// Version 2's parts (ErrorDetail.swift): `context`, an object; `crumbs`, a list; `game`.
  public var context: JS?
  public var crumbs: JS?
  public var game: JS?

  /// The report, or nil for a message that is blank once scrubbed.
  public init?(
    message: String, stack: [String], version: String?, build: String?, engine: String?,
    client: ApplePlatform, os: AppleDevice = .current, mode: ErrorMode?
  ) {
    // the api counts code points (`[...message].length`), so the cut is by scalars, never
    // by Characters (an emoji with a skin tone is one Character and two code points)
    let text = Self.cut(ErrorScrub.message(message).trimmingCharacters(in: .whitespacesAndNewlines), Self.messageMax)
    guard !text.isEmpty else { return nil }
    self.message = text
    var frames: [String] = []
    var chars = 0
    for frame in stack.prefix(Self.stackLines) {
      let f = ErrorScrub.message(frame)
      let n = f.unicodeScalars.count
      guard !f.isEmpty, chars + n + (frames.isEmpty ? 0 : 1) <= Self.stackMax else { break }
      chars += n + (frames.isEmpty ? 0 : 1)
      frames.append(f)
    }
    self.stack = frames
    self.version = version.flatMap { $0.wholeMatch(of: /[0-9]+\.[0-9]+\.[0-9]+/) != nil ? $0 : nil }
    self.build = build.flatMap { $0.wholeMatch(of: /[0-9]{1,6}/) != nil ? $0 : nil }
    self.engine = engine.flatMap { $0.wholeMatch(of: /[0-9]+\.[0-9]+\.[0-9]+/) != nil ? $0 : nil }
    self.client = client
    self.os = os
    self.mode = mode
  }

  /// `text`'s first `max` code points.
  static func cut(_ text: String, _ max: Int) -> String {
    var scalars = String.UnicodeScalarView()
    scalars.append(contentsOf: text.unicodeScalars.prefix(max))
    return String(scalars)
  }

  /// What makes two reports the same error: its source, message and first frame.
  public var key: String { [source, message, stack.first ?? ""].joined(separator: "\n") }

  /// The request's body, `{ "r": { ... } }`, nothing but the API's fields.
  public var body: JS { body(stack: stack) }

  func body(stack: [String]) -> JS {
    var r: [(String, JS)] = [("kind", .string("error")), ("source", .string(source)), ("message", .string(message))]
    if !stack.isEmpty { r.append(("stack", .string(stack.joined(separator: "\n")))) }
    if let version { r.append(("version", .string(version))) }
    if let build { r.append(("build", .string(build))) }
    if let engine { r.append(("engine", .string(engine))) }
    r.append(("client", .string(client.rawValue)))
    if let mode { r.append(("mode", .string(mode.rawValue))) }
    // the device (web f6aaa1c7): ios, ipados, mac or tvos; the app stays `client`
    r.append(("os", .string(os.rawValue)))
    if context != nil || crumbs != nil || game != nil {
      r.append(("v", .int(2)))
      if let context { r.append(("context", context)) }
      if let crumbs { r.append(("crumbs", crumbs)) }
      if let game { r.append(("game", game)) }
    }
    return .object([("r", .object(r))])
  }

  /// The body cut to `bodyMax`: the game first, then the crumbs, then the stack.
  public var fittedBody: String {
    var r = self
    var text = r.body.ascii
    if text.utf8.count > Self.bodyMax { r.game = nil; text = r.body.ascii }
    if text.utf8.count > Self.bodyMax { r.crumbs = nil; text = r.body.ascii }
    if text.utf8.count > Self.bodyMax { text = r.body(stack: []).ascii }
    return text
  }
}

/// The web's `scrubMessage` (src/net/errors.js), before a report leaves the device: every
/// URL loses its query and fragment, a pitch's `/p/<code>` or `/e/<code>` its code, and,
/// outside an address, anything shaped like a pitch code; anywhere, a UUID and a home
/// directory's name. Control characters become spaces.
public enum ErrorScrub {
  public static func message(_ text: String) -> String {
    var s = String(String.UnicodeScalarView(text.unicodeScalars.map { scalar -> Unicode.Scalar in
      let v = scalar.value
      return (v <= 0x08 || (0x0B...0x1F).contains(v) || v == 0x7F) ? " " : scalar
    }))
    s = s.replacing(/(?i)\b(?:https?|blob|wss?):\/\/[^\s'"()<>]+/) { m in
      let url = String(m.output)
      guard let cut = url.firstIndex(where: { $0 == "?" || $0 == "#" }) else { return url }
      return String(url[..<cut])
    }
    s = s.replacing(/(?i)\/(t|api\/tag)\/[a-z0-9]{8}\b/) { "/\($0.output.1)/-" }
    s = s.replacing(/(?i)#[23456789ABCDEFGHJKMNPQRSTVWXYZ]{8}\b/, with: "#-")
    s = s.replacing(/\/(p|e)\/[A-Za-z0-9]{4,40}/) { "/\($0.output.1)/-" }
    s = s.replacing(/(?i)\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/, with: "-")
    s = s.replacing(/\/(Users|home)\/[^\/\s'"()<>:]+/) { "/\($0.output.1)/-" }
    // a pitch code outside an address: 8 to 24 of its letters and digits, one of each
    let address = /(?i)\b(?:https?|blob|wss?):\/\/[^\s'"()<>]+/
    var out = ""
    var rest = s[...]
    while let m = rest.firstMatch(of: address) {
      out += codeless(rest[..<m.range.lowerBound]) + rest[m.range]
      rest = rest[m.range.upperBound...]
    }
    return out + codeless(rest)
  }

  private static func codeless(_ text: Substring) -> String {
    String(text.replacing(/\b(?=[2-9a-hjkmnp-z]*[2-9])(?=[2-9a-hjkmnp-z]*[a-hjkmnp-z])[2-9a-hjkmnp-z]{8,24}\b/, with: "-"))
  }
}

/// Sends the app's errors, within the caps. One for the app (`shared`); tests make their
/// own with a stubbed send, store and clock.
@MainActor public final class ErrorReporter {
  public typealias Send = @Sendable (URLRequest) async -> Void
  public static let perLaunch = 5
  public static let perDay = 20
  static let dayKey = "errors.day"
  static let countKey = "errors.count"

  /// The app's: a release device build only, as the counts are (`CountGate`: never a debug,
  /// simulator or Mac build, the kit's tests, nor a test run of any build).
  public static let shared: ErrorReporter = {
    let allowed = CountGate.here
    let info = Bundle.main.infoDictionary
    return ErrorReporter(
      allowed: allowed, url: PitchEndpoints.api.appendingPathComponent("report"),
      version: info?["CFBundleShortVersionString"] as? String, build: info?["CFBundleVersion"] as? String)
  }()

  let allowed: Bool
  let url: URL
  let version: String?
  let build: String?
  let client: ApplePlatform
  /// The device, else `AppleDevice.current` at each report (the app says it at launch).
  let os: AppleDevice?
  private let store: UserDefaults
  private let send: Send
  private let now: () -> Date
  /// versions.json's `errorReports` switch, asked at each report.
  public var isOn: () -> Bool = { true }
  /// The game's part of a report now (version 2): the app's model sets it. With it, a report
  /// also carries the device's context and the crumbs.
  public var detail: (() -> ErrorDetail)?
  private var sent: Set<String> = []
  private var launchCount = 0

  public init(
    allowed: Bool, url: URL, version: String?, build: String?, client: ApplePlatform = .current,
    os: AppleDevice? = nil, store: UserDefaults = .standard, send: Send? = nil, now: @escaping () -> Date = Date.init
  ) {
    self.allowed = allowed
    self.url = url
    self.version = version
    self.build = build
    self.client = client
    self.os = os
    self.store = store
    self.send = send ?? ErrorReporter.plainPost
    self.now = now
  }

  /// Whether an error is worth a report: not one the app expects and says in its own
  /// words (a match on an engine this build does not carry, a match with a name the game
  /// did not make, a pitch's refusal, a network that is not there, a cancelled task).
  public static func worth(_ error: Error) -> Bool {
    switch error {
    case is OldMatch, is BadNamesMatch, is CancellationError, is URLError, is PitchError: false
    case EngineError.notCarried: false
    default: true
    }
  }

  /// Reports a caught error, if it is worth one and the caps allow: `#fileID:#line` of
  /// the catch, after any frames the error carries.
  @discardableResult public func report(
    _ error: Error, engine: String? = nil, mode: ErrorMode? = nil, fileID: String = #fileID, line: Int = #line
  ) -> Bool {
    guard Self.worth(error) else { return false }
    let message = "\(String(describing: type(of: error))): \(String(describing: error))"
    return report(message: message, stack: ["\(fileID):\(line)"], engine: engine, mode: mode)
  }

  /// Reports a message (MetricKit's crash, for one), within the caps. True when sent.
  /// `withDetail: false` for a crash told on the next launch, whose moment is gone.
  @discardableResult public func report(
    message: String, stack: [String], engine: String? = nil, mode: ErrorMode? = nil, withDetail: Bool = true
  ) -> Bool {
    guard allowed, isOn(),
      var report = ErrorReport(
        message: message, stack: stack, version: version, build: build, engine: engine, client: client, os: os ?? .current, mode: mode),
      !sent.contains(report.key), launchCount < Self.perLaunch
    else { return false }
    let day = Self.utcDay(now())
    let today = store.string(forKey: Self.dayKey) == day ? store.integer(forKey: Self.countKey) : 0
    guard today < Self.perDay else { return false }
    sent.insert(report.key)
    launchCount += 1
    store.set(day, forKey: Self.dayKey)
    store.set(today + 1, forKey: Self.countKey)
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = 10
    request.httpShouldHandleCookies = false
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if withDetail { attach(to: &report) }
    request.httpBody = Data(report.fittedBody.utf8)
    let send = self.send
    // sent once: whatever the answer (429 too), never again
    Task.detached { await send(request) }
    return true
  }

  /// Version 2's parts: the device's context and the game's, the crumbs, the match.
  func attach(to report: inout ErrorReport) {
    let game = detail?()
    var context = ErrorContext.device(now: now())
    context.append(("conn", .string(ErrorCrumbs.shared.conn)))
    if let screen = ErrorCrumbs.shared.screen { context.append(("screen", .string(screen))) }
    for (k, v) in game?.context ?? [] where !context.contains(where: { $0.0 == k }) { context.append((k, v)) }
    report.context = .object(context)
    let crumbs = ErrorCrumbs.shared.read(at: now())
    if !crumbs.isEmpty { report.crumbs = .array(crumbs) }
    report.game = game?.game
  }

  static func utcDay(_ date: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let c = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
  }

  /// The plain POST: an ephemeral session, no cookies, no credentials, no cache.
  public static let plainPost: Send = { request in
    let config = URLSessionConfiguration.ephemeral
    config.httpCookieStorage = nil
    config.httpShouldSetCookies = false
    config.urlCredentialStorage = nil
    config.urlCache = nil
    config.timeoutIntervalForRequest = 10
    let session = URLSession(configuration: config)
    _ = try? await session.data(for: request)
    session.finishTasksAndInvalidate()
  }
}

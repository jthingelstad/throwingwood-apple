import Foundation

/// Signing in an Apple TV (Throwing Wood 3.0; the web's backend/api/API.md "Signing in a
/// TV"): the TV asks for a code (`POST account/tv`), shows it with a QR code of
/// play.throwingwood.com/tv/#<code>, and a signed-in phone confirms it there; the TV's
/// poll (`POST account/tv/poll`, with the secret only it holds) then takes a session of
/// its own, kept like any device's (the Keychain).
public struct TVCode: Equatable, Sendable {
  /// 8 characters of the tags' alphabet.
  public let code: String
  /// The TV's secret for its polls: never shown, never logged.
  let poll: String
  /// Epoch ms the code runs out at.
  public let expires: Double
  /// Seconds between polls.
  public let every: Double

  /// The code as the TV shows it, in two fours.
  public var shown: String { "\(code.prefix(4)) \(code.dropFirst(4))" }

  static let alphabet = Set("23456789ABCDEFGHJKMNPQRSTVWXYZ")
  static func read(_ node: JSONNode) -> TVCode? {
    guard let code = node["code"]?.string, code.count == 8, code.allSatisfy({ alphabet.contains($0) }),
      let poll = node["poll"]?.string, poll.count >= 20, poll.count <= 100,
      let expires = node["expires"]?.double ?? node["expires"]?.int.map(Double.init)
    else { return nil }
    let every = node["every"]?.double ?? node["every"]?.int.map(Double.init) ?? 5
    return TVCode(code: code, poll: poll, expires: expires, every: min(max(every, 2), 30))
  }
}

extension AccountAPI {
  /// `POST account/tv`: a code for this TV, ten minutes long.
  public func startTV() async throws -> TVCode {
    guard let code = TVCode.read(try await call(request("account/tv", method: "POST", body: .object([]))))
    else { throw PitchError("unexpected-reply") }
    return code
  }

  /// `POST account/tv/poll`: nil while no phone has confirmed it; once confirmed, the
  /// account, its session kept. `expired` once the code has run out or was used.
  public func pollTV(_ code: TVCode) async throws -> Account? {
    let body = JS.object([("code", .string(code.code)), ("poll", .string(code.poll))])
    // run out or used: 404 expired, through CloudFront an HTML /404.html
    let reply = try await call(request("account/tv/poll", method: "POST", body: body), notFound: "expired")
    if reply["waiting"]?.bool == true { return nil }
    guard let account = Account.read(reply["account"]) else { throw PitchError("unexpected-reply") }
    return account
  }
}

/// The TV's sign-in card, as a model: the code, polling at the api's pace, until a phone
/// confirms it or it runs out (then a fresh code, once asked for: SHOW A NEW CODE).
@MainActor @Observable public final class TVSignInModel {
  public enum Stage: Equatable, Sendable {
    case asking
    case showing(TVCode)
    case expired
    case failed(String)
    case signedIn(Account)
  }
  public private(set) var stage: Stage = .asking
  /// A code is up, or on its way, and a phone is to answer it.
  public var waiting: Bool {
    switch stage {
    case .asking: task != nil
    case .showing: true
    default: false
    }
  }
  private let api: AccountAPI
  private let now: @Sendable () -> Double
  private let sleep: @Sendable (Double) async throws -> Void
  private var task: Task<Void, Never>?

  public init(
    api: AccountAPI,
    now: @escaping @Sendable () -> Double = { Date().timeIntervalSince1970 * 1000 },
    sleep: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
  ) {
    self.api = api
    self.now = now
    self.sleep = sleep
  }

  /// Ask for a code and poll until it is confirmed, runs out or the card closes.
  public func begin() {
    task?.cancel()
    stage = .asking
    task = Task { [weak self] in await self?.run() }
  }

  #if DEBUG || targetEnvironment(simulator)
    /// Review pictures only (the simulator's `TV_REVIEW=signin`): a code shown, no api.
    public func review(code: String) {
      task?.cancel()
      stage = .showing(TVCode(code: code, poll: "", expires: .infinity, every: 5))
    }
  #endif

  /// The card closed: no more polls.
  public func stop() {
    task?.cancel()
    task = nil
  }

  /// One poll that got no answer, or a server's 5xx ("unavailable", "failed"): the code is
  /// still good.
  private static let missed: Set<String> = ["slow-down", "timeout", "closed", "unavailable", "failed"]

  private func run() async {
    let code: TVCode
    do {
      code = try await api.startTV()
    } catch {
      if !Task.isCancelled { stage = .failed(TVSignInWords.said(error)) }
      return
    }
    guard !Task.isCancelled else { return }
    stage = .showing(code)
    while !Task.isCancelled {
      if now() >= code.expires {
        stage = .expired
        return
      }
      do {
        try await sleep(code.every)
      } catch { return }
      guard !Task.isCancelled else { return }
      do {
        if let account = try await api.pollTV(code) {
          stage = .signedIn(account)
          return
        }
      } catch let error as PitchError where error.code == "expired" {
        stage = .expired
        return
      } catch let error as PitchError where Self.missed.contains(error.code) {
        // a missed poll: the next one tries again
        continue
      } catch {
        if !Task.isCancelled { stage = .failed(TVSignInWords.said(error)) }
        return
      }
    }
  }
}

/// The TV sign-in card's words (the web's src/ui/tv-signin.js, TV side).
public enum TVSignInWords {
  public static var title: String { gameText("Sign in this TV") }
  public static var how: String { gameText("On your phone, scan the code or open") }
  public static var thenConfirm: String { gameText("Sign in there, then confirm the code below.") }
  public static var asking: String { gameText("Getting a code...") }
  public static var expired: String { gameText("That code has run out.") }
  public static var newCode: String { gameText("SHOW A NEW CODE") }
  public static var close: String { gameText("CLOSE") }
  public static var signIn: String { gameText("SIGN IN THIS TV") }
  public static var signOut: String { gameText("SIGN OUT") }
  public static var signedOut: String { gameText("Sign in to host your own pitches on this TV.") }
  public static func signedIn(_ name: String?) -> String {
    name.map { gameText("Signed in as \($0).") } ?? gameText("Signed in.")
  }
  public static var yourPitches: String { gameText("YOUR PITCHES") }
  public static var noPitches: String { gameText("No pitches yet. Make one on your phone, then host it here.") }
  public static var loading: String { gameText("Looking...") }
  public static var failedPitches: String { gameText("Could not get your pitches. Try again.") }
  public static func said(_ error: Error) -> String { AccountWords.of(error) }
}

import Foundation

/// An email code proved possession, but this address has no player yet.
public struct EmailChoice: Error {
  let proof: String
}

extension AccountAPI {
  public func create(email: String, choice: EmailChoice) async throws -> Account {
    let body = JS.object([
      ("email", .string(email.trimmingCharacters(in: .whitespacesAndNewlines))),
      ("proof", .string(choice.proof)),
    ])
    let reply = try await call(request("account/create", method: "POST", body: body), notFound: "expired")
    guard let result = Account.read(reply["account"]) else { throw PitchError("unexpected-reply") }
    return result
  }
}

/// An attempt lives only as long as its card. State and nonce go to Apple.
/// The verifier never leaves the device except in calls to our own API.
@MainActor public final class AppleAttempt {
  public enum Outcome: Sendable {
    case signedIn(Account)
    case unlinked(canCreate: Bool)
    case confirmLink
  }

  public let state: String
  public let nonce: String
  private let api: AccountAPI
  private let accountID: String?
  private let verifier: String
  private let expires: Date
  private let original: String?
  private var proof: [(String, JS)] { [("state", .string(state)), ("verifier", .string(verifier))] }
  private enum Step { case ready, checking, link, create, finished }
  private var step = Step.ready
  private var user: String?

  public init(api: AccountAPI, audience: String, accountID: String? = nil) async throws {
    self.api = api
    self.accountID = accountID
    original = api.sessionCookie
    var fields: [(String, JS)] = [("intent", .string(accountID == nil ? "sign-in" : "link"))]
    if let accountID { fields.append(("account", .string(accountID))) }
    let reply = try await api.send("account/apple/challenge", method: "POST", body: .object(fields))
    guard !audience.isEmpty, reply["audience"]?.string == audience, reply["redirectUri"] == nil,
      let state = reply["state"]?.string, !state.isEmpty, let nonce = reply["nonce"]?.string, !nonce.isEmpty,
      let verifier = reply["verifier"]?.string, !verifier.isEmpty, let end = reply["expires"]?.double
    else { throw PitchError("apple-proof") }
    self.state = state
    self.nonce = nonce
    self.verifier = verifier
    expires = Date(timeIntervalSince1970: end / 1000)
    try check(.ready)
  }

  private func check(_ expected: Step) throws {
    try Task.checkCancellation()
    guard step == expected, expires > Date(), original == api.sessionCookie else { throw PitchError("expired") }
  }

  public func cancel() async {
    guard step != .finished else { return }
    step = .finished
    _ = try? await api.send("account/apple/cancel", method: "POST", body: .object(proof))
  }

  public func verify(state: String?, identityToken: String, code: String, user: String) async throws -> Outcome {
    try check(.ready)
    guard state == self.state, !identityToken.isEmpty, !code.isEmpty, !user.isEmpty else { throw PitchError("apple-proof") }
    step = .checking
    let fields = proof + [("identityToken", JS.string(identityToken)), ("code", JS.string(code))]
    let reply = try await api.call(api.request("account/apple/verify", method: "POST", body: .object(fields)),
                                   notFound: "expired", appleUser: accountID == nil ? user : nil)
    guard step == .checking else { throw CancellationError() }
    if let accountID {
      guard reply["confirm"]?.bool == true, reply["account"]?.string == accountID else { throw PitchError("account-changed") }
      step = .link
      return .confirmLink
    }
    if let player = Account.read(reply["account"]), api.session.appleUser == user {
      step = .finished
      return .signedIn(player)
    }
    guard reply["unlinked"]?.bool == true else { throw PitchError("unexpected-reply") }
    let allowed = reply["canCreate"]?.bool == true
    self.user = user
    if allowed { step = .create }
    return .unlinked(canCreate: allowed)
  }

  public func create() async throws -> Account {
    try check(.create)
    guard let user else { throw PitchError("apple-proof") }
    step = .finished
    let reply = try await api.call(api.request("account/apple/create", method: "POST", body: .object(proof)),
                                   notFound: "expired", appleUser: user)
    guard let player = Account.read(reply["account"]), api.session.appleUser == user, reply["made"]?.bool == true
    else { throw PitchError("unexpected-reply") }
    return player
  }

  public func link(to player: String) async throws {
    try check(.link)
    guard player == accountID else { throw PitchError("account-changed") }
    step = .finished
    let body = JS.object(proof + [("account", .string(player))])
    let reply = try await api.send("account/apple/link", method: "POST", body: body, notFound: "expired")
    guard reply["linked"]?.bool == true else { throw PitchError("unexpected-reply") }
  }
}

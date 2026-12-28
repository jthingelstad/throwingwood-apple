import Foundation

// What the app's Home shows, in one call (API.md "Home in one call"; the web's
// src/net/home.ts): GET account/home answers the account, the modes, the Backyard, the
// chips with the gifts not seen, both badge lists, the pitches and the first page of
// every mode's games. Before it a Home that opened sent 13 calls or more. Its parts are
// put with the kept answers (KeptAnswers), so the reads Home makes next ask nothing. A
// part the api could not read is null: that read then makes its own call.

/// A player's own pitch (API.md "Backyards"), theirs for as long as their account is.
public struct OwnBackyard: Equatable, Sendable {
  public let code: String
  public let tag: String?
  /// Off everybody's list: only who has the link comes.
  public let hidden: Bool

  static func read(_ node: JSONNode?) -> OwnBackyard? {
    guard let node, let code = node["code"]?.string, OpenGames.isCode(code) else { return nil }
    return OwnBackyard(code: code, tag: Tags.read(node["tag"]?.string), hidden: node["hidden"]?.bool == true)
  }
}

extension AccountAPI {
  static let backyardKey = "account/backyard"
  static let modeBadgesKey = "account/badges?variant=any"
  package static let pitchesKey = "account/pitches?variant=any"
  package static func gamesKey(_ variant: String) -> String {
    variant == "kubb" ? "account/games" : "account/games?variant=\(variant)"
  }

  /// `GET account/home`: the account, or nil signed out, with every part kept. An api with
  /// no such call is asked for the account alone. An answer a write overtook (a purchase, a
  /// sign out) may be from before it: Home is asked once more, and one overtaken again is
  /// not kept.
  public func home() async throws -> Account? { try await home(again: true) }
  private func home(again: Bool) async throws -> Account? {
    guard holdsSession else { return try await me() }
    let stamp = kept.stamp
    let answer: JSONNode
    do {
      answer = try await send("account/home", notFound: "no-home")
    } catch let error as PitchError where error.code == "no-home" {
      return try await me()
    } catch let error as PitchError where error.code == "signed-out" {
      return nil
    }
    if let modes = answer["modes"], modes.kind == .object { homeModes?(modes) }
    guard kept.stamp == stamp else {
      return again ? try await home(again: false) : answer["account"].flatMap(Account.read)
    }
    guard let node = answer["account"], node.kind == .object else {
      // the session has ended
      kept.clear()
      return nil
    }
    guard let account = Account.read(node) else { throw PitchError("unexpected-reply") }
    kept.setScope(account.id)
    kept.put(KeptAnswers.account, try JSONNode.parse(#"{"account":\#(node.raw.text)}"#))
    func put(_ key: String, _ part: JSONNode?) {
      if let part, part.kind == .object { kept.put(key, part) }
    }
    put(ChipsCalls.every, answer["chips"])
    put("account/badges", answer["badges"])
    put(Self.modeBadgesKey, answer["modeBadges"])
    put(Self.backyardKey, answer["backyard"])
    if let pitches = answer["pitches"], pitches.kind == .array {
      kept.put(Self.pitchesKey, try JSONNode.parse(#"{"pitches":\#(pitches.raw.text)}"#))
    }
    for variant in ["kubb"] + ModeAccess.modes { put(Self.gamesKey(variant), answer["games"]?[variant]) }
    news = answer["chips"].flatMap { $0["news"]?.kind == .array ? GiftNews.read($0) : nil }
    return account
  }

  /// The gifts the last Home call named, once: a gift seen elsewhere since is not shown
  /// again from a copy.
  public func takeNews() -> GiftNews? {
    defer { news = nil }
    return news
  }

  /// One match's row of `account/games`, by its pitch and number or its id; nil while the
  /// api has none (API.md "What one match paid").
  public func matchGame(_ variant: String, _ match: [(String, JS)]) async throws -> JSONNode? {
    let answer = try await send(
      "account/games/match", method: "POST", body: .object([("variant", .string(variant))] + match))
    return answer["game"].flatMap { $0.kind == .object ? $0 : nil }
  }

  /// The player's Backyard, made the first time Home is asked for; nil for an account with
  /// no player card, which has none. Only Home's answer names it: with none kept (a write
  /// since forgot it) Home is asked again.
  public func backyard() async throws -> OwnBackyard? {
    if let node = kept.peek(Self.backyardKey) { return OwnBackyard.read(node) }
    _ = try await home()
    return kept.peek(Self.backyardKey).flatMap(OwnBackyard.read)
  }

  /// `PUT account/backyard { hidden }`: off the list of pitches, or on it again.
  public func hideBackyard(_ hidden: Bool) async throws -> OwnBackyard? {
    let answer = try await send("account/backyard", method: "PUT", body: .object([("hidden", .bool(hidden))]))
    guard let node = answer["backyard"], let now = OwnBackyard.read(node) else { throw PitchError("unexpected-reply") }
    kept.put(Self.backyardKey, node)
    return now
  }
}

import Foundation

/// Typed names (3.0; Jamie, 2026-12-10: a signed-in player types their own name and the
/// name of each lasting pitch they make, and names stay family friendly with nobody
/// reviewing them). Only while /versions.json's `social.typedNames` is on. The web's
/// src/ui/typed-name.js and backend/api/API.md "Typed names".
public enum TypedKind: String, Sendable { case player, pitch }

/// The engine's answer for a typed name's shape.
public struct TypedCheck: Equatable, Sendable {
  public let ok: Bool
  /// The clean text (one space, plain apostrophes), when ok.
  public let text: String?
  /// The engine's code for what is wrong.
  public let why: String?
}

/// The api's refusal of a typed name: `400 bad-name` with `why`, up to three
/// `suggestions` it judged fine, and `picker` (offer the game's own names instead).
public struct NameRefusal: Error, Equatable, Sendable {
  public let why: String
  public let message: String
  public let suggestions: [String]
  public let picker: Bool

  public init(why: String, message: String = "", suggestions: [String] = [], picker: Bool = false) {
    (self.why, self.message, self.suggestions, self.picker) = (why, message, suggestions, picker)
  }

  static func read(_ node: JSONNode) -> NameRefusal? {
    guard let why = node["why"]?.string, !why.isEmpty, why.count <= 40 else { return nil }
    let list = (node["suggestions"]?.items ?? []).compactMap { $0.string }
      .filter { !$0.isEmpty && $0.count <= 24 }
    return NameRefusal(
      why: why, message: node["message"]?.string ?? "", suggestions: Array(list.prefix(3)),
      picker: node["picker"]?.bool == true)
  }

  /// What the player is told.
  public var words: String { TypedWords.why[why] ?? (message.isEmpty ? TypedWords.never : message) }
}

/// The web's `TYPED_WORDS` (its tests hold them to the api's).
public enum TypedWords {
  public static let max = 24
  public static var type: String { gameText("TYPE A NAME") }
  public static var pick: String { gameText("PICK WITH WORDS") }
  public static func placeholder(_ kind: TypedKind) -> String {
    kind == .player ? gameText("Type your name") : gameText("Type a name for the pitch")
  }
  public static var hint: String { gameText("Up to 24 letters. Every name is checked to keep the game family friendly.") }
  public static var ok: String { gameText("Looks good. It is checked when you save.") }
  public static var suggest: String { gameText("Try one of these:") }
  public static func take(_ name: String) -> String { gameText("Use \(name)") }
  public static var never: String { gameText("Pick another name.") }
  public static var why: [String: String] {
    [
      "short": gameText("That name is too short."),
      "long": gameText("That name is too long."),
      "handle": gameText("A name cannot be an email or a handle."),
      "link": gameText("A name cannot be a link."),
      "character": gameText("Use letters, numbers, spaces and ' - . & only."),
      "letter": gameText("A name needs a letter."),
      "digits": gameText("That is a lot of numbers for a name."),
      "punctuation": gameText("Put ' - . & between letters."),
      "clean": gameText("Take out the extra spaces."),
      "text": gameText("That is not a name."),
      "default": gameText("That name is the game's own."),
      "bot": gameText("Only bots are bots."),
      "staff": gameText("That name sounds like it runs the game."),
      "game": gameText("That name sounds like the game itself."),
      "house": gameText("That is a house pitch's name."),
      "never": gameText("Pick another name."),
      "words": gameText("That name is not family friendly."),
      "judged": gameText("That name is not family friendly."),
      "unavailable": gameText("Names cannot be checked right now. Pick one instead."),
      "off": gameText("Pick a name the game makes."),
    ]
  }
  /// What the field says of its text as typed (the web's `live`).
  public static func live(_ check: TypedCheck?) -> String {
    guard let check else { return hint }
    return check.ok ? ok : (why[check.why ?? ""] ?? never)
  }
}

/// The signed card token (`tw1.<payload>.<mac>`, backend/api/API.md "The card token"):
/// the name the pitch will take from it, read without checking the mac (the pitch checks
/// it). The web's cardPayload(token).name.
public enum CardToken {
  public static func name(_ token: String?) -> String? {
    guard let token, token.hasPrefix("tw1.") else { return nil }
    let parts = token.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 3 else { return nil }
    var b64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    while b64.count % 4 != 0 { b64 += "=" }
    guard let data = Data(base64Encoded: b64),
      let node = try? JSONNode.parse(String(decoding: data, as: UTF8.self)),
      let name = node["name"]?.string, !name.isEmpty, name.count <= TypedWords.max
    else { return nil }
    return name
  }
}

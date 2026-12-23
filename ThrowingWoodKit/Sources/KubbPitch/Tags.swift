import Foundation

/// Tags (Throwing Wood 3.0; the web's src/net/tags.js and backend/api/API.md "Tags"): the
/// IDs people see. A tag is "#" and 8 characters of `alphabet` (#K7QM3RXT), and names one
/// player, lasting pitch or kept game for good. The api and the pitch server carry it with
/// its "#" and a screen shows it as it comes; an address carries the 8 characters alone
/// (`https://play.throwingwood.com/t/K7QM3RXT`). The rules are the engine's
/// `names.tagRules` (kubb-engine 3.0.2), written out as the web writes them.
public enum Tags {
  public static let alphabet = "23456789ABCDEFGHJKMNPQRSTVWXYZ"
  public static let length = 8
  public static let prefix = "#"

  /// "#K7QM3RXT" from the tag with or without "#", in any case, spaces at the ends
  /// trimmed; nil for anything else (the web's `readTag`).
  public static func read(_ text: String?) -> String? {
    guard var t = text?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
    if t.hasPrefix(prefix) { t.removeFirst(prefix.count) }
    t = t.uppercased()
    guard t.count == length, t.allSatisfy({ $0.isASCII && alphabet.contains($0) }) else { return nil }
    return prefix + t
  }

  /// "K7QM3RXT", for an address (the web's `tagCode`).
  public static func code(_ tag: String?) -> String? { read(tag).map { String($0.dropFirst(prefix.count)) } }

  /// What a tag names on the game's host, `https://play.throwingwood.com/t/<code>`, always
  /// production's as a pitch's link is (the web's `tagLink`); nil for no tag.
  public static func link(_ tag: String?) -> URL? {
    code(tag).map { URL(string: "https://\(PitchEndpoints.linkHost)/t/\($0)")! }
  }

  /// A tag's page on the game's host as `PitchEndpoints.game` gives it (this machine's on
  /// a simulator): where WATCH plays a kept game's replay, in the web's page, until the app
  /// has a replay viewer of its own.
  public static func page(_ tag: String?, on origin: URL = PitchEndpoints.game) -> URL? {
    let base = origin.absoluteString.hasSuffix("/") ? String(origin.absoluteString.dropLast()) : origin.absoluteString
    return code(tag).map { URL(string: "\(base)/t/\($0)")! }
  }

  /// The tag line's words (the web's `TAG_LINE_TEXT`).
  public static var copy: String { gameText("COPY") }
  public static var copied: String { gameText("COPIED") }
  public static func copyLabel(_ tag: String) -> String { gameText("Copy the tag \(tag)") }
  /// How long COPIED shows (the web's `COPIED_MS`).
  public static let copiedFor: Duration = .milliseconds(1600)
}

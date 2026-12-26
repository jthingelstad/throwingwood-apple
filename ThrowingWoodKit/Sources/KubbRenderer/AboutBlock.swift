import Foundation

/// One block of About's credits. About.json is the web's contract/about.json byte for byte
/// (scripts/vendor-words.sh), so the names, the links and the words change on the web.
public struct AboutBlock: Decodable, Equatable, Sendable {
  public enum Kind: String, Decodable, Sendable { case lede, heading, text, item }
  public struct Part: Decodable, Equatable, Sendable {
    public let text: String
    public let href: URL?
  }

  public let kind: Kind
  public let parts: [Part]

  /// The words alone, for a screen that opens no web page (the Apple TV).
  public var plain: String { parts.map(\.text).joined() }

  /// The words with their links, underlined.
  public var linked: AttributedString {
    parts.reduce(into: AttributedString()) { out, part in
      var piece = AttributedString(part.text)
      if let href = part.href {
        piece.link = href
        piece.underlineStyle = .single
      }
      out += piece
    }
  }

  private struct File: Decodable { let languages: [String: [AboutBlock]] }

  public static let languages: [String: [AboutBlock]] = {
    guard let url = Bundle.module.url(forResource: "About", withExtension: "json"),
      let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(File.self, from: data)
    else { return [:] }
    return file.languages
  }()
}

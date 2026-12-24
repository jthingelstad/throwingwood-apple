import Foundation
import Observation
import Synchronization

/// Only a literal can be a lookup key. Interpolated values such as player
/// names and pitch codes are carried separately, never looked up as words.
public struct ScreenPhrase: ExpressibleByStringInterpolation, Sendable {
  fileprivate let key: String
  fileprivate let arguments: [String]
  public init(stringLiteral value: String) {
    key = value
    arguments = []
  }

  public struct StringInterpolation: StringInterpolationProtocol {
    fileprivate var key = ""
    fileprivate var arguments: [String] = []
    public init(literalCapacity: Int, interpolationCount: Int) {
      key.reserveCapacity(literalCapacity)
      arguments.reserveCapacity(interpolationCount)
    }
    public mutating func appendLiteral(_ literal: String) { key += literal }
    public mutating func appendInterpolation<T>(_ value: T) {
      key += "{\(arguments.count)}"
      arguments.append(String(describing: value))
    }
  }
  public init(stringInterpolation value: StringInterpolation) {
    key = value.key
    arguments = value.arguments
  }
}

/// The phone and the TV each run one game. A display opened from an iPad
/// shares the phone app's preference. Observation updates visible labels
/// without recreating the match, navigation stack or account session.
public final class ScreenWords: Sendable, Observable {
  @TaskLocal public static var shared = ScreenWords()
  private let observation = ObservationRegistrar()
  private let selected = Mutex<GameLanguage>(.en)
  private static let tables: [GameLanguage: Bundle] = {
    var tables: [GameLanguage: Bundle] = [:]
    for language in GameLanguage.allCases {
      if let url = Bundle.module.url(forResource: language.rawValue, withExtension: "lproj") {
        tables[language] = Bundle(url: url)
      }
    }
    return tables
  }()

  public var language: GameLanguage {
    observation.access(self, keyPath: \.language)
    return selected.withLock { $0 }
  }

  @MainActor public func use(_ language: GameLanguage) {
    guard language != self.language else { return }
    observation.withMutation(of: self, keyPath: \.language) {
      selected.withLock { $0 = language }
    }
  }

  public func locale(english: String) -> Locale {
    let selection = language
    return Locale(identifier: selection == .en ? english : selection.rawValue)
  }

  /// Localize a pre-rounded decimal in a display value only. The engine
  /// owns precision, including trailing zeroes and the raw replay text.
  public func decimal(_ number: String) -> String {
    switch language {
    case .en: number
    default: number.replacingOccurrences(of: ".", with: ",")
    }
  }

  /// Only for engine-owned display labels whose source is a data table.
  /// Player and server text must be passed as interpolation arguments.
  public func label(_ source: String) -> String {
    let language = language
    guard language != .en, let table = Self.tables[language] else { return source }
    return table.localizedString(forKey: source, value: source, table: "Screens")
  }

  public func render(_ phrase: ScreenPhrase, sense: String = "") -> String {
    var text = label(sense + phrase.key)
    if !sense.isEmpty, text == sense + phrase.key { text = label(phrase.key) }
    guard !phrase.arguments.isEmpty else { return text }
    var result = ""
    var remaining = text[...]
    // Scan only the template. A name like "{1}" stays exactly that name.
    while let open = remaining.firstIndex(of: "{"), let close = remaining[open...].firstIndex(of: "}") {
      result += remaining[..<open]
      if let index = Int(remaining[remaining.index(after: open)..<close]), phrase.arguments.indices.contains(index) {
        result += phrase.arguments[index]
      } else {
        result += remaining[open...close]
      }
      remaining = remaining[remaining.index(after: close)...]
    }
    result += remaining
    return result
  }
}

public func gameText(_ literal: ScreenPhrase) -> String { ScreenWords.shared.render(literal) }

/// One English word that other languages say in two ways: "Throw" over Easy, Standard and
/// Hard is a noun, and on a step a verb. The table's key is "heading.Throw", in
/// scripts/apple-phrases.json; without one the plain word stands in.
public func gameText(_ literal: ScreenPhrase, sense: StaticString) -> String {
  ScreenWords.shared.render(literal, sense: "\(sense).")
}

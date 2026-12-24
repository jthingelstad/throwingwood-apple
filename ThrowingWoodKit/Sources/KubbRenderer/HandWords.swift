import KubbPitch
import Foundation

/// Localized prompts for the stable button and VoiceOver. The game sends
/// only angles to the engine, regardless of language or prompt length.
public struct HandWords: Sendable {
  private static let languages = Dictionary(uniqueKeysWithValues: GameLanguage.allCases.map {
    ($0, HandWords(languages: [$0.rawValue]))
  })
  public static var selected: HandWords { languages[ScreenWords.shared.language] ?? .current }
  public static var current: HandWords { HandWords() }

  private let language: Bundle
  private let english: Bundle

  public init(languages: [String] = Locale.preferredLanguages) {
    self.init(languages: languages, resources: .module)
  }

  init(languages: [String], resources: Bundle) {
    func bundle(_ code: String) -> Bundle? {
      resources.url(forResource: code, withExtension: "lproj").flatMap(Bundle.init(url:))
    }
    english = bundle("en") ?? resources
    language = bundle(GameLanguage.preferred(languages).rawValue) ?? english
  }

  func message(_ key: String) -> String {
    let fallback = english.localizedString(forKey: key, value: nil, table: "Game")
    return language.localizedString(forKey: key, value: fallback, table: "Game")
  }

  public func button(_ step: HandThrow.Step) -> String {
    message("timedHand.\(step.rawValue)")
  }

  public func cue(_ miss: HandThrow.Miss) -> String {
    message("timedHand.\(miss.rawValue)")
  }

  public func cue(_ frame: HandThrow.Frame) -> String {
    let power = frame.step == .power
    if frame.guided {
      return message(power
        ? (frame.atMark ? "timedHand.set" : "timedHand.waitWhite")
        : (frame.atMark ? "timedHand.letGo" : "timedHand.waitGold"))
    }
    return message(power ? "timedHand.white" : "timedHand.gold")
  }

  public func runs(_ count: Int) -> String {
    String.localizedStringWithFormat(message("baseball.runs"), Int64(count))
  }

  public func finalScore(a: Int, b: Int) -> String {
    String.localizedStringWithFormat(message("baseball.final"), Int64(a), Int64(b))
  }
}

/// A snapshot for a single render. SwiftUI observes the preference so an
/// open sheet or the next frame picks up a new choice immediately.
extension LanguageSettings {
  public var words: HandWords { HandWords(languages: [effective.rawValue]) }
  public var languageStatus: String {
    let id = saving ? "saving" : failed ? "failed" : signedIn ? "account" : "guest"
    return words.message("language." + id)
  }
}

extension HandWords {
  public var languageTitle: String { message("language.title") }
  public func languageName(_ choice: GameLanguage?) -> String {
    message("language." + (choice?.rawValue ?? "automatic"))
  }

  public var invite: String { message("sharePitch.invite") }
  public var share: String { message("sharePitch.share") }
  public var close: String { message("sharePitch.close") }
  public var skipPin: String { message("sharePitch.skip") }
  public func skipNote(_ skip: Bool) -> String { message(skip ? "sharePitch.skipOn" : "sharePitch.skipOff") }

  private func phrase(_ key: String, _ name: String?, fallback: String) -> String {
    guard let name else { return message("sharePitch." + fallback) }
    return String.localizedStringWithFormat(message("sharePitch." + key), name)
  }

  public func shareTitle(_ name: String?) -> String { phrase("title", name, fallback: "titleQuick") }
  public func shareMessage(_ name: String?) -> String { phrase("message", name, fallback: "messageQuick") }
  public func askMaker(_ name: String?) -> String { phrase("askMaker", name, fallback: "askOwner") }
}

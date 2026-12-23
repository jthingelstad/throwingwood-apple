import Foundation

/// Localized prompts for the stable button and VoiceOver. The game sends
/// only angles to the engine, regardless of language or prompt length.
public struct HandWords: Sendable {
  static let catalog = Bundle.module
  public static let current = HandWords()

  private let language: Bundle
  private let english: Bundle

  public init(languages: [String] = Locale.preferredLanguages) {
    self.init(languages: languages, resources: Self.catalog)
  }

  init(languages: [String], resources: Bundle) {
    func bundle(_ code: String) -> Bundle? {
      resources.url(forResource: code, withExtension: "lproj").flatMap(Bundle.init(url:))
    }
    let preferred = Bundle.preferredLocalizations(from: resources.localizations, forPreferences: languages + ["en"])
    english = bundle("en") ?? resources
    language = preferred.first.flatMap(bundle) ?? english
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

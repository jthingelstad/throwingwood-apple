import Foundation
import KubbEngine
import KubbPitch

/// Why a pitch's game does not play again, in the web's words (src/replay/player.js
/// `problemText` and `expiredTitle`, src/net/pitch.js `watchGame`).
public struct ReplayRefusal: Error, Equatable {
  public let title: String, text: String

  static var cannot: String { gameText("Cannot replay this match") }
  static func none(_ n: Int) -> String { gameText("No replay of game \(n)") }

  public static var old: ReplayRefusal { .init(title: cannot, text: VersionWords.oldMatch) }
  static var names: ReplayRefusal { .init(title: cannot, text: NameWords.badMatch) }
  static var failed: ReplayRefusal { .init(title: cannot, text: gameText("This replay could not be played here.")) }
  static func missing(_ n: Int) -> ReplayRefusal {
    .init(title: none(n), text: gameText("This pitch keeps no replay of that game."))
  }
  /// The api could not be asked, which says nothing of what the pitch keeps.
  static func unanswered(_ n: Int) -> ReplayRefusal { .init(title: none(n), text: failed.text) }
  static func expired(_ n: Int, winner: String?) -> ReplayRefusal {
    let how = winner.map(TagWords.won) ?? TagWords.over
    return .init(title: gameText("Game \(n): \(how)"), text: TagWords.expired)
  }
}

/// One finished game of a pitch, asked of the api and set out to play again here. It joins
/// nothing. Every way it may not play throws a `ReplayRefusal`.
@MainActor public enum OnlineReplay {
  public static func open(
    pitch: String, n: Int, appVersion: String, catalog: EngineCatalog = .bundled,
    ask: @MainActor () async throws -> ReplayAnswer
  ) async throws -> SoloReplay {
    let answer: ReplayAnswer
    do { answer = try await ask() } catch {
      try Task.checkCancellation()
      throw ReplayRefusal.unanswered(n)
    }
    try Task.checkCancellation()
    switch answer {
    case .kept(let kept): return try play(kept, appVersion: appVersion, catalog: catalog)
    case .expired(let winner): throw ReplayRefusal.expired(n, winner: winner)
    case .none: throw ReplayRefusal.missing(n)
    }
  }

  /// A mode's game, which the api gives only to a client that names the mode.
  static func open(pitch: String, n: Int, mode: String, api: AccountAPI, appVersion: String) async throws -> SoloReplay {
    try await open(pitch: pitch, n: n, appVersion: appVersion, catalog: .development()) {
      let answer = try await api.send("replay", query: PitchAPI.replayQuery(pitch: pitch, n: n, variant: mode))
      return try ReplayAnswer.read(answer, pitch: pitch, n: n, variant: mode)
    }
  }

  /// A replay in hand (a tag's own, a shared match's).
  public static func play(_ kept: KeptReplay, appVersion: String, catalog: EngineCatalog = .bundled) throws -> SoloReplay {
    do {
      return try SoloReplay(kept: kept, appVersion: appVersion, catalog: catalog)
    } catch is OldMatch {
      throw ReplayRefusal.old
    } catch is BadNamesMatch {
      throw ReplayRefusal.names
    } catch {
      throw ReplayRefusal.failed
    }
  }
}

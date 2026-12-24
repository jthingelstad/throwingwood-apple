import Foundation

/// What a pitch's code opens: Kubb, or one of the game modes (the web's API.md "Modes": a
/// client with only a code asks `pitch/<code>?variant=any`).
public enum PitchDoor: Equatable, Sendable {
  case kubb
  case mode(String)
  /// Nothing this app can open: another mode than the link named, or one it does not know.
  case none

  public static let modes: Set<String> = ["baseball", "power", "speed"]
  /// How long the api may take before an ordinary link opens without it.
  static let patience: TimeInterval = 5

  /// `named`: the mode the link itself names. Without one, no answer opens Kubb: the pitch
  /// server is apart from the api and may be well, and it refuses a mode's pitch to a join
  /// that names no mode (`no-pitch`, PROTOCOL.md 4e), so nothing opens in the wrong game.
  /// A link that names a mode throws what went wrong.
  @MainActor public static func find(_ code: String, named: String? = nil, api: AccountAPI) async throws -> PitchDoor {
    var request = api.request("pitch/" + code, query: [.init(name: "variant", value: "any")])
    if named == nil { request.timeoutInterval = min(request.timeoutInterval, patience) }
    let answer: JSONNode
    do {
      answer = try await api.call(request, notFound: "no-pitch")
    } catch {
      try Task.checkCancellation()
      // a 404 is a pitch from before 3.0, which the api never recorded
      if named == nil { return .kubb }
      if (error as? PitchError)?.code == "no-pitch" { return .none }
      throw error
    }
    guard PitchRecord.read(answer["pitch"])?.code == code else { return .none }
    guard let mode = answer["pitch"]?["variant"]?.string else { return named == nil ? .kubb : .none }
    return modes.contains(mode) && (named == nil || named == mode) ? .mode(mode) : .none
  }

  /// Seconds before each ask of `mode(of:)`.
  static let asks: [Double] = [0, 3, 8, 20, 40]

  /// The game mode a pitch turned out to be of. A slow api opens an ordinary link as Kubb
  /// (`find`), and a mode's pitch then refuses that join as an app too old for it. So
  /// before anybody is told to update, or while they are, the api is asked again without
  /// hurry. Nil when it is no mode's this app carries, or no answer came.
  @MainActor public static func mode(
    of code: String, api: AccountAPI, clock: any KitClock = SystemClock()
  ) async -> String? {
    for wait in asks {
      do {
        try await clock.sleep(for: .seconds(wait))
        let answer = try await api.send("pitch/" + code, query: [.init(name: "variant", value: "any")], notFound: "no-pitch")
        guard PitchRecord.read(answer["pitch"])?.code == code, let mode = answer["pitch"]?["variant"]?.string,
          modes.contains(mode) else { return nil }
        return mode
      } catch let error as PitchError where error.code == "no-pitch" {
        return nil
      } catch {
        if Task.isCancelled { return nil }
      }
    }
    return nil
  }
}

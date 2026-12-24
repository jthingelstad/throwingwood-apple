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
}

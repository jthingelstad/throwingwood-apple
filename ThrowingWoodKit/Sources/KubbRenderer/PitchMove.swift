import Foundation
import KubbPitch

/// A move only recommends a new pitch. Resolve the live record before
/// leaving. The new pitch still checks the member's card and engine.
public struct PitchMove: Equatable, Sendable {
  public let link: PitchLink
  public let variant: String?
  init?(code: String, variant: String?, from source: PitchLink, current: String?) {
    guard code != source.code, let link = PitchLink(code), link.code == code, current != variant,
          variant == nil || PitchClient.modeScenes[variant ?? ""] != nil else { return nil }
    self.link = link.observing(source.observe)
    self.variant = variant
  }

  func matches(_ value: JSONNode?) -> Bool {
    guard let value, let record = PitchRecord.read(value), record.code == link.code, record.faded == nil,
          value["variant"]?.string == variant, value["house"] == nil || value["house"]?.raw == .null else { return false }
    if let variant {
      return value["scene"]?.string == PitchClient.modeScenes[variant] &&
        (value["game"]?.string == nil || (variant == "speed" && value["game"]?.string == "kingrace"))
    }
    return (value["variant"]?.raw ?? .null) == .null && value["game"]?.string == nil
  }

  @MainActor public func verify(api: AccountAPI) async throws {
    let answer = try await api.send("pitch/\(link.code)", query: [.init(name: "variant", value: "any")])
    guard matches(answer["pitch"]) else { throw PitchError("no-pitch") }
  }
}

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

  /// A moved observer can arrive before any player. A fresh watch tap,
  /// a different room or a refusal for another reason must never retry.
  public struct Watcher: Equatable, Sendable {
    public let link: PitchLink
    private var remaining = 11  // 12 attempts including the initial join
    public init?(_ move: PitchMove) {
      guard move.link.observe, move.variant == nil else { return nil }
      link = move.link
    }
    public func retry(_ current: PitchLink, stage: OnlinePitch.Stage) -> Watcher? {
      guard link == current, stage == .noGame, remaining > 0 else { return nil }
      var next = self
      next.remaining -= 1
      return next
    }
  }

  /// Whether a follower goes where the group went: signed in and offered the mode, with the
  /// new pitch's own record agreeing. False (or no destination at all): say that the others
  /// went, and stay.
  @MainActor public static func follows(
    _ target: PitchMove?, signedIn: Bool, offers: (String) -> Bool, api: AccountAPI
  ) async -> Bool {
    guard let target, target.variant.map({ signedIn && offers($0) }) != false else { return false }
    return (try? await target.verify(api: api)) != nil
  }

  @MainActor public func verify(api: AccountAPI) async throws {
    let answer = try await api.send("pitch/\(link.code)", query: [.init(name: "variant", value: "any")])
    guard matches(answer["pitch"]) else { throw PitchError("no-pitch") }
  }
}

import Foundation

// Watch a pitch (Throwing Wood 2.1; the plan's "Watch a pitch", Jamie, 2026-12-08; the
// web's backend/api/API.md "Watch a pitch"): a signed-in player watches pitches, and when
// someone comes to one's lobby their iPhone or iPad says so, "2 players on Driftwood Cove
// (Club). Tap to join.", naming the pitch and how many are on it, never a player. Since
// Jamie's 2026-12-09 change ("Watching on its own", API.md) every pitch a signed-in player
// plays on is watched for them, but the house pitches; STOP (or WATCHING) silences one for
// good, and WATCH again lifts that. The watch
// list is the account's, so it follows the player to every device; the alert goes to every
// iPhone and iPad the account registered (`account/device`). The Apple TV and the Vision
// Pro get no alerts. Permission is asked after the first online match a signed-in player
// finishes (or on a tap of WATCH), never at launch.

/// A pitch the account watches (`account/watch`'s `watch`): its name and scene from the
/// pitch's place, nil without one; `at` when it was watched (epoch ms); `auto` when
/// playing there watched it.
public struct WatchedPitch: Sendable, Equatable, Identifiable {
  public let code: String
  public let name: String?
  public let scene: String?
  public let at: Int?
  public let auto: Bool
  public var id: String { code }
  public init(code: String, name: String? = nil, scene: String? = nil, at: Int? = nil, auto: Bool = false) {
    self.code = code
    self.name = name
    self.scene = scene
    self.at = at
    self.auto = auto
  }

  static func read(_ node: JSONNode) -> WatchedPitch? {
    guard let code = node["code"]?.string, WatchCalls.isCode(code) else { return nil }
    return WatchedPitch(
      code: code, name: node["name"]?.string, scene: node["scene"]?.string, at: node["at"]?.int,
      auto: node["auto"]?.bool == true)
  }
}

/// The signed-in calls of Watch a pitch, through the account's one door (`AccountAPI.send`):
/// `send(path, method, body)` with the session, a refusal thrown as its code.
public struct WatchCalls: Sendable {
  public typealias Send = @Sendable (_ path: String, _ method: String, _ body: JS?) async throws -> JSONNode
  private let send: Send
  public init(send: @escaping Send) { self.send = send }

  /// A pitch code as the pitch server makes them (PitchAPI.checkCode's).
  public static func isCode(_ code: String) -> Bool {
    code.range(of: "^[2-9a-hjkmnp-z]{8,24}$", options: .regularExpression) != nil
  }

  /// `GET account/watch`: the pitches the account watches, in the api's order, whatever
  /// mode each plays now (`variant=any`).
  public func watching() async throws -> [WatchedPitch] {
    let reply = try await send("account/watch?variant=any", "GET", nil)
    return (reply["watching"]?.items ?? []).compactMap(WatchedPitch.read)
  }
  /// `PUT account/watch/<code>`: watch it (again changes nothing; `too-many` past 50).
  public func watch(_ code: String) async throws {
    guard Self.isCode(code) else { throw PitchError("bad-pitch") }
    _ = try await send("account/watch/\(code)?variant=any", "PUT", nil)
  }
  /// `DELETE account/watch/<code>`: silenced for good (playing there again does not
  /// watch it again; `watch` does).
  public func unwatch(_ code: String) async throws {
    guard Self.isCode(code) else { throw PitchError("bad-pitch") }
    _ = try await send("account/watch/\(code)", "DELETE", nil)
  }
  /// `PUT account/device { token, platform: "ios", sandbox? }`: this iPhone or iPad's APNs
  /// token for the signed-in account (a token belongs to one account: signed in to
  /// another, it moves). `sandbox` for a build Xcode signed for development.
  public func register(token: String, sandbox: Bool) async throws {
    var fields: [(String, JS)] = [("token", .string(token)), ("platform", .string(ApiNames.pushPlatform))]
    if sandbox { fields.append(("sandbox", .bool(true))) }
    _ = try await send("account/device", "PUT", .object(fields))
  }
  /// `DELETE account/device { token }`: before signing out, so a signed-out phone is told
  /// nothing more.
  public func forget(token: String) async throws {
    _ = try await send("account/device", "DELETE", .object([("token", .string(token))]))
  }
}

/// This device's token on the signed-in account, given once: iOS hands the token over each
/// time it is asked, and more than one thing asks after a sign-in. A registration already
/// given, or on its way, is not sent again; one that failed is, the next time.
@MainActor public final class DeviceRegistration {
  /// The registration last taken by the api (`PushToken.registration`).
  static let sentKey = "push.sentTo"
  private let store: UserDefaults
  private var sending: String?
  /// Counts attempts and sign-outs, so an answer from before a sign-out is not kept.
  private var turn = 0

  public init(store: UserDefaults = .standard) { self.store = store }

  /// `current`: the same player and token still, when the answer comes.
  public func give(
    player: String, token: String, sandbox: Bool, calls: WatchCalls, current: @MainActor () -> Bool
  ) async {
    let key = PushToken.registration(player: player, token: token, sandbox: sandbox)
    guard current(), sending != key, store.string(forKey: Self.sentKey) != key else { return }
    turn += 1
    let mine = turn
    sending = key
    let taken = (try? await calls.register(token: token, sandbox: sandbox)) != nil
    guard mine == turn else { return }
    sending = nil
    if taken, current() { store.set(key, forKey: Self.sentKey) }
  }

  /// Before signing out: off the account, and given again at the next sign-in.
  public func takeOff(token: String, calls: WatchCalls) async {
    try? await calls.forget(token: token)
    ended()
  }

  /// The session is over, here or by another device (SIGN OUT EVERYWHERE takes every token
  /// off the account): the next sign-in gives the token again.
  public func ended() {
    turn += 1
    sending = nil
    store.removeObject(forKey: Self.sentKey)
  }
}

/// An APNs token as the api takes it: lower-case hex.
public enum PushToken {
  /// The 3.x cache stored just player and token. Register again on upgrade
  /// so an unchanged APNs token gains the modeTurns capability.
  public static func registration(player: String, token: String, sandbox: Bool) -> String {
    "\(player) \(token) \(sandbox ? "sandbox" : "production") modeTurns"
  }

  public static func hex(_ data: Data) -> String {
    data.map { String(format: "%02x", $0) }.joined()
  }

  /// The pitch an alert is about: the push's `pitch` (backend/api/accounts-services.mjs
  /// `apnsRequest`), when it is a pitch code.
  public static func pitch(_ userInfo: [AnyHashable: Any]) -> String? {
    guard let code = userInfo["pitch"] as? String, WatchCalls.isCode(code) else { return nil }
    return code
  }

  /// Whether this build's signature asks for Apple's development push server: a build
  /// Xcode signed carries an embedded profile whose `aps-environment` is `development`;
  /// TestFlight and the App Store carry none and use production.
  public static func sandbox(profile: Data?) -> Bool {
    guard let profile else { return false }
    let text = String(decoding: profile, as: UTF8.self)
    guard let key = text.range(of: "<key>aps-environment</key>") else { return false }
    let rest = text[key.upperBound...]
    guard let open = rest.range(of: "<string>"), let close = rest.range(of: "</string>"),
      open.upperBound <= close.lowerBound
    else { return false }
    return rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces) == "development"
  }
}

/// The words of Follow a pitch ("watch" in the api's routes and records; Jamie,
/// 2026-12-09: "watch" means watching live, "follow" means alerts), the web's (src/net/finding.js `FIND_WORDS`), with the
/// device's own name where the web says what an iPhone does.
public enum WatchWords {
  public static var watchPitch: String { gameText("FOLLOW") }
  public static var watchingPitch: String { gameText("FOLLOWING") }
  public static var unfollowPitch: String { gameText("Following. Press to unfollow") }
  public static var followSignedOut: String { gameText("Sign in to follow this pitch.") }
  public static func note(device: String) -> String {
    gameText("Pitches you play on are followed for you. Your \(device) tells you when this one is playing; tap FOLLOWING to unfollow.")
  }
  public static var watchingTitle: String { gameText("Pitches you follow") }
  public static var watchingNone: String {
    gameText("No pitches yet. When you're signed in, you follow every pitch you play on, except house pitches.")
  }
  public static func watchingNote(device: String) -> String {
    gameText("You follow every pitch you play on, except house pitches. Your \(device) tells you when one is playing. Use UNFOLLOW to stop.")
  }
  /// The ask after a player's first online match (the MatchEnd board's third panel; the
  /// web has none until web push): the pitch's name, or "this pitch" before it has one.
  public static func askTitle(pitch: String?) -> String {
    gameText("Want a ping when \(pitch ?? gameText("this pitch")) plays?")
  }
  public static func askBody(device: String) -> String {
    gameText("Follow this pitch and your \(device) tells you when a match starts on it. You can stop any time from the pitch or from home.")
  }
  public static var notNow: String { gameText("NOT NOW") }
  public static var unwatch: String { gameText("UNFOLLOW") }
  public static var open: String { gameText("OPEN") }
  public static var aPitch: String { gameText("A pitch") }
  /// Notifications are off for the app: watching still keeps the pitch on the list.
  public static func alertsOff(device: String) -> String {
    gameText("Alerts are off for Throwing Wood. Turn them on in the \(device)'s Settings to hear about this pitch.")
  }
  public static var offline: String { gameText("Couldn't reach the server. Check the connection and try again.") }
  public static var refused: [String: String] {
    [
      "too-many": gameText("You follow 50 pitches already. Unfollow one first."),
      "signed-out": gameText("Sign in to follow this pitch."),
      "pin": LobbyWords.followPin, "taken-off": LobbyWords.followOff,
      "slow-down": gameText("Too many changes. Wait a few minutes and try again."),
    ]
  }
  public static func refusal(_ code: String) -> String { refused[code] ?? offline }
}

/// FOLLOW / FOLLOWING in a pitch lobby's head (the web's src/net/pitch.js `toggleFollow`,
/// src/ui/lobby.jsx, 2026-12-19: "I could not see any way in the game to 'follow' a pitch
/// and get a push notification when a player comes to the pitch").
public enum LobbyFollow {
  /// Whether FOLLOW is offered: signed in, on a pitch with a lasting record that is not
  /// yours, not a Quick Pitch, not faded, not a house pitch, and never to a watcher.
  public static func offered(signedIn: Bool, record: PitchRecord?, house: Bool, observing: Bool) -> Bool {
    guard signedIn, !house, !observing, let record else { return false }
    return !record.mine && !record.quick && record.faded == nil
  }

  /// What came of the iPhone's or iPad's alerts on a follow.
  public enum Alerts: Sendable { case on, denied, quiet }

  /// The line under the toggle after a tap: unfollowed, or followed with what came of the
  /// alerts, or why the call failed (`too-many` has its own).
  public static func said(on: Bool, alerts: Alerts?, device: String) -> String {
    guard on else { return LobbyWords.unfollowed }
    switch alerts {
    case .on: return LobbyWords.followOn
    case .denied: return LobbyWords.followDenied(device: device)
    case .quiet, nil: return LobbyWords.followQuiet
    }
  }

  public static func refused(_ code: String?) -> String {
    PitchCardWords.followRefused(code)
  }
}

import CryptoKit
import Foundation

/// Pitch places and Pitches near me (Throwing Wood 2.1, the plan's "Pitches near me"; the
/// web's src/ui/pitch-place.js, src/ui/playing-now.js and src/net/finding.js, their words;
/// backend/api/API.md "Pitch places" and "Pitches near me").
///
/// A pitch's place is a point, not a town (Jamie, 2026-12-09): the device's location
/// (USE MY LOCATION, asked only on that tap) or a town from the city search, whose point
/// it sends, rounded here to 0.01 degree (about 1 km) and again by the api, which tells it
/// only to the place's maker. Near me searches from the device's point when the player
/// gave it, else from the signed-in card's city.
public struct PitchPoint: Equatable, Sendable {
  public let lat, lon: Double
  /// Rounded to 0.01 degree, within the world.
  public init?(lat: Double, lon: Double) {
    guard lat.isFinite, lon.isFinite, (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
    self.lat = (lat * 100).rounded() / 100
    self.lon = (lon * 100).rounded() / 100
  }
  public static func read(_ node: JSONNode?) -> PitchPoint? {
    guard let node, node.kind == .object, let lat = node["lat"]?.double, let lon = node["lon"]?.double else { return nil }
    return PitchPoint(lat: lat, lon: lon)
  }
  public var json: JS { .object([("lat", .number(lat)), ("lon", .number(lon))]) }
  public var query: [URLQueryItem] {
    [URLQueryItem(name: "lat", value: String(format: "%.2f", lat)), URLQueryItem(name: "lon", value: String(format: "%.2f", lon))]
  }
}

extension AccountCity {
  /// The town's point as the search gave it (`lat`, `lon`), for a pitch's place.
  public var point: PitchPoint? { PitchPoint.read(try? JSONNode.parse(raw)) }
}

/// A pitch's place as the api answers it.
public struct PitchPlace: Equatable, Sendable {
  /// Its typed name, or nil (web #408: a spun name is answered as none; the pitch goes by
  /// its tag).
  public let name: String?
  public let tag: String?
  public let scene: String?
  /// Told only to the place's maker.
  public let point: PitchPoint?
  public let listed, mine: Bool
  public let regulars, games: Int
  public static func read(_ node: JSONNode?) -> PitchPlace? {
    guard let node, node.kind == .object else { return nil }
    return PitchPlace(
      name: node["name"]?.string.flatMap { $0.isEmpty ? nil : $0 }, tag: Tags.read(node["tag"]?.string), scene: node["scene"]?.string, point: PitchPoint.read(node["point"]),
      listed: node["listed"]?.bool == true, mine: node["mine"]?.bool == true,
      regulars: node["regulars"]?.int ?? 0, games: node["games"]?.int ?? 0)
  }
}

/// One listed pitch near the player.
public struct NearPitch: Equatable, Sendable, Identifiable {
  public let code: String
  public let name: String?
  /// Its tag (web #408), what it goes by with no name.
  public var tag: String? = nil
  public let km: Int?
  public let regulars, games: Int
  public var id: String { code }
  public static func read(_ node: JSONNode) -> NearPitch? {
    guard node.kind == .object, let code = node["code"]?.string, OpenGames.isCode(code) else { return nil }
    return NearPitch(
      code: code, name: node["name"]?.string, tag: Tags.read(node["tag"]?.string), km: node["km"]?.double.map { max(1, Int($0.rounded())) },
      regulars: node["regulars"]?.int ?? 0, games: node["games"]?.int ?? 0)
  }
  /// What it goes by: its name, else its tag.
  public var title: String? { name ?? tag }
}

/// The words (the web's FIND_WORDS).
public enum PlaceWords {
  public static var nearTitle: String { gameText("Pitches near me") }
  public static var nearLead: String { gameText("Pitches their makers listed, nearest first. Anyone can open one.") }
  public static var nearByCity: String { gameText("Nearest to your profile's city.") }
  public static var nearByHere: String { gameText("Nearest to where you are.") }
  public static var nearAsk: String { gameText("Use your location to see listed pitches near you.") }
  public static var nearUse: String { gameText("USE MY LOCATION") }
  public static var nearNone: String { gameText("No pitches set near you yet. Start one and set its place.") }
  public static var nearDenied: String {
    #if targetEnvironment(macCatalyst)
      gameText("This Mac didn't share your location. Allow it in System Settings, or add a city to your profile in Settings to search from it.")
    #else
      gameText("The iPhone didn't share your location. Allow it in Settings, or add a city to your profile in Settings to search from it.")
    #endif
  }
  public static var nearNoFix: String { gameText("Your location couldn't be found just now. Try again.") }
  public static var offline: String { gameText("Couldn't load pitches.") }
  public static func nearLine(_ p: NearPitch) -> String {
    [
      p.km.map { gameText("\($0) km") },
      p.regulars == 1 ? gameText("1 regular") : gameText("\(p.regulars) regulars"),
      p.games == 1 ? gameText("1 game") : gameText("\(p.games) games"),
    ].compactMap { $0 }.joined(separator: " · ")
  }

  public static var title: String { gameText("About this pitch") }
  public static var lead: String {
    gameText("Set where this pitch is. Open, nearby, it shows in Pitches near me for anyone nearby.")
  }
  public static var none: String { gameText("No place yet.") }
  public static var edit: String { gameText("SET ITS PLACE") }
  public static var save: String { gameText("SAVE") }
  public static var cancel: String { gameText("CANCEL") }
  public static var name: String { gameText("Name") }
  public static var whereLabel: String { gameText("Where") }
  public static var useHere: String { gameText("USE MY LOCATION") }
  public static var hereSet: String { gameText("Your location, to about 1 km") }
  public static var kept: String { gameText("Its spot is kept to about 1 km. Others see only how far away it is.") }
  public static var orTown: String { gameText("Or pick a town") }
  public static var townPrompt: String { gameText("Search for its town") }
  // Who can find it (2.1.2, the canvas's Lobby board): one choice in place of Who can
  // join and Listed
  public static var visTitle: String { gameText("Who can find it") }
  public static var visSignIn: String { gameText("Sign in to put this pitch in Pitches near me.") }
  public static var visUnknown: String { gameText("Couldn't check where this pitch is listed. Try again.") }
  public static var visFailed: String { gameText("Couldn't change who can join. Try again.") }
  public static var saved: String { gameText("Saved.") }
  static var denied: String {
    #if targetEnvironment(macCatalyst)
      gameText("This Mac didn't share your location. Allow it in System Settings, or pick a town.")
    #else
      gameText("The iPhone didn't share your location. Allow it in Settings, or pick a town.")
    #endif
  }
  public static var byCode: [String: String] {
    [
      "not-maker": gameText("Only the player who made this pitch can set its place."),
      "bad-name": gameText("That name can't be used. Shuffle for another."),
      "bad-point": gameText("Set where it is: use your location or pick a town."),
      "denied": denied,
      "no-fix": gameText("Your location couldn't be found just now. Try again, or pick a town."),
      "bad-town": gameText("Pick a town from the list."),
      "signed-out": gameText("Sign in to set this pitch's place."),
      "slow-down": gameText("Too many changes. Wait a few minutes and try again."),
    ]
  }
  public static var unreachable: String { gameText("Couldn't reach the server. Check the connection and try again.") }
  public static func of(_ error: Error) -> String {
    (error as? PitchError).flatMap { byCode[$0.code] } ?? unreachable
  }
  /// The place's line: its name, or "No place yet." (whether it is listed is Who can
  /// find it's).
  /// A place set says the pitch it is by its name, or (3.0, a pitch with no typed name)
  /// its tag; "No place yet." only where there is no place.
  public static func line(_ place: PitchPlace?) -> String {
    guard let place else { return none }
    return place.name ?? place.tag ?? none
  }
}

/// Who can find it (2.1.2, the web's #340 `VISIBILITY` and `visibilityOf`; the canvas's
/// Lobby board, Jamie, 2026-12-09): Invite only (the document invite only, the place
/// unlisted), Open (the document open, on Playing now; the place unlisted) or Open, nearby
/// (open, and the place listed for Pitches near me, which only its maker can write).
public enum PitchVisibility: String, CaseIterable, Sendable {
  case invite, open, nearby
  public var words: String {
    switch self {
    case .invite: gameText("Invite only")
    case .open: gameText("Open")
    case .nearby: gameText("Open, nearby")
    }
  }
  public var note: String {
    switch self {
    case .invite: gameText("Only people with the link can join.")
    case .open: gameText("On Playing now: anyone can join.")
    case .nearby: gameText("On Playing now, and in Pitches near me for players nearby: anyone can join.")
    }
  }
  /// The choice from both halves: invite only whenever the document is.
  public static func of(open: Bool, place: PitchPlace?) -> PitchVisibility {
    !open ? .invite : place?.listed == true ? .nearby : .open
  }
}

extension AccountAPI {
  private static func placePath(_ code: String) -> String { "pitch/\(code)/place" }

  /// `GET pitch/<code>/place`: nil before it has one.
  public func place(code: String) async throws -> PitchPlace? {
    guard OpenGames.isCode(code) else { return nil }
    do {
      return PitchPlace.read(try await send(Self.placePath(code), query: [Self.anyMode])["place"])
    } catch let error as PitchError where error.code == "no-place" {
      return nil
    }
  }

  /// `PUT pitch/<code>/place { name, scene, point, listed, proof? }`.
  public func setPlace(
    code: String, name: String, scene: String, point: PitchPoint, listed: Bool, proof: String?
  ) async throws -> PitchPlace? {
    guard OpenGames.isCode(code) else { throw PitchError("bad-pitch") }
    var body: [(String, JS)] = [
      ("name", .string(name)), ("scene", .string(scene)), ("point", point.json), ("listed", .bool(listed)),
    ]
    if let proof { body.append(("proof", .string(proof))) }
    return PitchPlace.read(try await send(Self.placePath(code), method: "PUT", body: .object(body))["place"])
  }

  /// `GET pitches/near`: from `here` when given, else the session's card's city.
  public func near(_ here: PitchPoint?) async throws -> [NearPitch] {
    let reply = try await send("pitches/near", query: here?.query ?? [])
    return reply["pitches"]?.items.compactMap(NearPitch.read) ?? []
  }
}

extension PitchClient {
  /// The maker's proof of this pitch's member key (API.md "Pitch places"): sha256, hex,
  /// of `throwing-wood maker <code> <member key>`. The key never leaves the device; nil
  /// before the pitch gave one.
  public func makerProof() -> String? {
    guard let key = memberKey, !key.isEmpty else { return nil }
    return Self.makerProof(code: code, key: key)
  }
  nonisolated public static func makerProof(code: String, key: String) -> String {
    SHA256.hash(data: Data("throwing-wood maker \(code) \(key)".utf8)).map { String(format: "%02x", $0) }.joined()
  }
}

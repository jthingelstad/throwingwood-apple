import Foundation
import Testing

@testable import KubbPitch

/// The web's contract beyond its words (contract/words.json, vendored by
/// scripts/vendor-words.sh): the analytics names and platform spellings, the names the
/// api takes, and the numbers both native clients share with the web. Each test holds
/// what the app has to the contract and lists every other entry with the reason, so a
/// new contract entry, or a new name here, fails until it is handled.
enum Contract {
  static func read() throws -> [String: Any] {
    let url = try #require(Bundle.module.url(forResource: "words", withExtension: "json", subdirectory: "Fixtures"))
    return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
  }
  static func section(_ name: String) throws -> [String: Any] {
    try #require(try read()[name] as? [String: Any], "the contract has no \(name)")
  }
}

@Suite(.tags(.everyChange)) struct AnalyticsContractTests {
  /// Contract names the apps do not count, each with why.
  static let notCounted: [String: String] = [
    "/watch": "Watch the computer is the web's alone",
    "watch_started": "Watch the computer is the web's alone",
    "match_started_kid": "a Kid match counts nothing in the apps since 2.1 (docs/ANALYTICS.md)",
    "match_finished_kid": "a Kid match counts nothing in the apps since 2.1 (docs/ANALYTICS.md)",
  ]

  /// Names the apps count that the contract does not list, each with why: the screens
  /// and actions of apps the web has no counterpart for (Apple TV, the iPad as the pitch
  /// display, Vision Pro), and update_required_shown. The web's docs/ANALYTICS.md names
  /// every one in its table of who counts what; its contract lists only the web's own.
  static let appleOnly: [String: String] = [
    "/tv/start": "Apple TV's own screen", "/tv/lobby": "Apple TV's own screen",
    "/tv/match": "Apple TV's own screen",
    "/display/start": "the pitch display's own screen", "/display/lobby": "the pitch display's own screen",
    "/display/match": "the pitch display's own screen",
    "/vision/home": "Vision Pro's own window", "/vision/life-size": "Vision Pro's own window",
    "/vision/tabletop": "Vision Pro's own window", "/vision/set-inspector": "Vision Pro's own window",
    "/vision/position-inspector": "Vision Pro's own window",
    "pitch_hosted": "Apple TV and the pitch display", "play_again": "Apple TV and the pitch display",
    "computer_added": "Apple TV and the pitch display", "attract_started": "Apple TV and the pitch display",
    "kiosk_joined": "Apple TV and the pitch display", "display_opened": "the pitch display",
    "update_required_shown": "the apps' update card; the web reloads instead",
  ]

  @Test func everyNameTheAppsCountIsTheContractsOrListed() throws {
    let a = try Contract.section("analytics")
    let screens = Set(try #require(a["screens"] as? [String]))
    let actions = Set(try #require(a["actions"] as? [String]))
    let mineScreens = Set(CountedScreen.allCases.map(\.rawValue))
    let mineActions = Set(CountedAction.allCases.map(\.rawValue))
    let strays = mineScreens.subtracting(screens).union(mineActions.subtracting(actions))
      .subtracting(Self.appleOnly.keys).sorted()
    #expect(strays.isEmpty, "counted here, not in the contract and not listed: \(strays)")
    let missing = screens.subtracting(mineScreens).union(actions.subtracting(mineActions))
      .subtracting(Self.notCounted.keys).sorted()
    #expect(missing.isEmpty, "contract names the apps neither count nor list: \(missing)")
    // the lists stay true: nothing listed is both counted and in the contract, or gone
    for name in Self.appleOnly.keys {
      #expect(mineScreens.contains(name) || mineActions.contains(name), "\(name) is no longer counted")
      #expect(!screens.contains(name) && !actions.contains(name), "\(name) is in the contract now")
    }
    for name in Self.notCounted.keys {
      #expect(screens.contains(name) || actions.contains(name), "\(name) is no longer in the contract")
      #expect(!mineScreens.contains(name) && !mineActions.contains(name), "\(name) is counted now")
    }
    // the Kid actions are the contract's kidActions, which the apps leave out
    #expect(Set(try #require(a["kidActions"] as? [String])) == ["match_started_kid", "match_finished_kid"])
  }

  @Test func thePlatformsAreTheContractsSpellings() throws {
    let platforms = try #require(try Contract.section("analytics")["platforms"] as? [String])
    for p in CountPlatform.allCases { #expect(platforms.contains(p.rawValue), "\(p.rawValue)") }
    // the rest are other clients'
    let others = Set(platforms).subtracting(CountPlatform.allCases.map(\.rawValue))
    #expect(others == ["Web", "Android", "Steam macOS arm64", "Steam Windows x64", "Steam Linux x64"])
  }
}

@Suite(.tags(.everyChange)) struct ApiContractTests {
  @Test func theNamesTheApiTakes() throws {
    let api = try Contract.section("api")
    let platforms = try #require(api["devicePlatforms"] as? [String])
    let fronts = try #require(api["fronts"] as? [String])
    #expect(platforms.contains(ApiNames.pushPlatform))
    #expect(fronts.contains(ApiNames.client))
    // an error report names its app (`client`, a front) and its device (`os`, one of the
    // api's accepted OSes, `api.errorOses`, web 65a0c96e); a pitch member's `c` names the
    // device too, and the api counts it by front
    let oses = try #require(api["errorOses"] as? [String])
    for p in ApplePlatform.allCases { #expect(fronts.contains(p.rawValue), "\(p.rawValue)") }
    for d in AppleDevice.allCases {
      #expect(oses.contains(d.rawValue), "os \(d.rawValue)")
      #expect(fronts.contains(d.rawValue), "\(d.rawValue)")
      #expect(fronts.contains(d.wire), "\(d.wire)")
    }
    // the rest are other clients': android and web push, and the web's, Android's and Steam's fronts
    #expect(Set(platforms).subtracting([ApiNames.pushPlatform]) == ["android", "web"])
    #expect(Set(fronts).subtracting(AppleDevice.allCases.map(\.rawValue)) == ["web", "android", "steam"])
  }
}

@MainActor @Suite(.tags(.everyChange)) struct NumbersContractTests {
  /// Contract numbers the app has no counterpart for, each with why.
  static let notHere: [String: String] = [
    "pitch.actWindow": "gap: the app does not pace its own actions; the pitch server's limit is the only one",
    "pitch.actBurst": "gap: as actWindow",
    "pitch.actRate": "gap: as actWindow",
    "pitch.rateRetryMs": "gap: as actWindow",
    "emotes.replayCapMs": "gap: the app's replays show no emotes",
    "emotes.kept": "the pitch keeps them (emotesKept); the app keeps none",
  ]

  static func ms(_ d: Duration) -> Int { Int(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000) }

  /// The app's counterpart of each contract number.
  static var mine: [String: Double] {
    let t = PitchClient.Timing()
    return [
      "aim.hz": Double(1000 / PitchController.aimEvery),
      "aim.delayMs": Double(AimBuffer().delay),
      "aim.holdMaxMs": Double(AimBuffer.holdMax),
      "aim.staleMs": Double(AimBuffer.stale),
      "pitch.pingMs": Double(ms(t.ping)),
      "pitch.pongMs": Double(ms(t.pong)),
      "pitch.firstRetryMs": Double(ms(t.firstRetry)),
      "pitch.retryMs": Double(ms(t.retry)),
      "pitch.retryMaxMs": Double(ms(t.retryMax)),
      "pitch.answerMs": Double(ms(t.answer)),
      "pitch.hostLateMs": Double(ms(t.hostLate)),
      "pitch.logRetryMs": Double(ms(t.logRetry)),
      "pitch.retryJitter": t.retryJitter,
      "emotes.playMs": Double(EmoteTune.playMs),
      "emotes.cooldownMs": Double(EmoteTune.cooldownMs),
      "emotes.quick": Double(EmoteTune.quick),
      "emotes.favMax": Double(EmoteTune.favMax),
      "emotes.top": Double(EmoteTune.top),
    ]
  }

  @Test func theSharedNumbersAreTheWebs() throws {
    let numbers = try Contract.section("numbers")
    var web: [String: Double] = [:]
    for (group, value) in numbers {
      let table = try #require(value as? [String: Any], "numbers.\(group)")
      for (key, n) in table { web["\(group).\(key)"] = try #require(n as? NSNumber, "\(group).\(key)").doubleValue }
    }
    let unknown = Set(web.keys).subtracting(Self.mine.keys).subtracting(Self.notHere.keys).sorted()
    #expect(unknown.isEmpty, "contract numbers the app neither has nor lists: \(unknown)")
    let gone = Set(Self.mine.keys).union(Self.notHere.keys).subtracting(web.keys).sorted()
    #expect(gone.isEmpty, "numbers listed here that the contract no longer has: \(gone)")
    for (key, n) in Self.mine { #expect(web[key] == n, "\(key): app \(n), web \(web[key] ?? .nan)") }
  }

  /// The aim goes at most hz times a second: one cast every 1000/hz ms, rounded down (the
  /// controller allows 1 ms early for the timer's slack).
  @Test func theAimPaceIsTheWebsHz() throws {
    let aim = try #require(try Contract.section("numbers")["aim"] as? [String: Any])
    let hz = try #require(aim["hz"] as? Int)
    #expect(PitchController.aimEvery == 1000 / hz)
  }
}

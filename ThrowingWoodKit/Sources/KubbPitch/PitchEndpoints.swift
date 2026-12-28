import Foundation

/// Where the app plays online and what it calls, one value each.
///
/// - `server`: the pitch server, whose `/ws?pitch=<code>` is one pitch's socket and
///   whose `/open` is the open games list. Production is the pitch Worker's address,
///   `pitch.throwingwood.workers.dev` since 2026-12-04 (the web's
///   backend/pitch-server/README.md "Two addresses"). Builds up to 1.11 carry the older
///   `throwingwood-pitches.throwingwood.workers.dev`, which reaches the same pitches and
///   stays up while they are in use. If it moves, change it here.
/// - `api`: the HTTPS calls that are not live play (report, replay, share, accounts).
/// - `site`: the website, which serves /versions.json and the other files the app reads.
/// - `game`: the game's own host, where the app opens a game's replay (WATCH in Your
///   online games). A game's shared link is always production's (`PitchLink`).
///
/// A debug build takes `PITCH_SERVER_URL`, `PITCH_API_URL` and `REELS_URL` from the
/// environment (a scheme's arguments), so it can play against a local pitch server
/// (`wrangler dev` on 127.0.0.1). A simulator build with none set uses 127.0.0.1:
/// `PITCH_DEV_PORT` (8797) for the pitch server, `API_DEV_PORT` (8798) for the API and
/// `REELS_DEV_PORT` (4322, the web's `npm run preview`) for the site and the game's pages
/// (`GAME_URL` overrides the last; `REELS_URL` and `REELS_DEV_PORT` keep the names they
/// had when the site served highlight reels, which went in web 3.0.24). Never production
/// while testing.
public enum PitchEndpoints {
  static let productionServer = URL(string: "wss://pitch.throwingwood.workers.dev")!
  static let productionAPI = URL(string: "https://throwingwood.com/api/")!
  /// The website, production's, whatever the build.
  public static let productionSite = URL(string: "https://throwingwood.com")!
  static let productionGame = URL(string: "https://play.throwingwood.com")!

  // MARK: - A pitch's link, always production's

  /// The game's host, where a pitch's link lives (the owner, 2026-12-04: "the replay URLs
  /// feel like they should be on the play URL"; the web's EMBED_ORIGIN).
  public static let linkHost = "play.throwingwood.com"
  /// `https://play.throwingwood.com/p/`: a pitch's link but for its code.
  public static let linkPrefix = "https://\(linkHost)/p/"
  /// The hosts whose `/p/<code>` is read as a pitch's link: the game's, the website's (as
  /// builds before 1.11 gave) and the old name's.
  public static let linkHosts = [linkHost, "throwingwood.com", "kubb.thingelstad.xyz"]
  /// The hosts a person may type before `/p/<code>` (as the TV and the web show it).
  public static let typedLinkHosts = [linkHost, "throwingwood.com", "www.throwingwood.com"]
  /// A pitch's link, `https://play.throwingwood.com/p/<code>`.
  public static func link(_ code: String) -> URL { URL(string: linkPrefix + code)! }
  /// One game of a pitch: its link with `#<n>`.
  public static func link(_ code: String, game n: Int) -> URL { URL(string: linkPrefix + "\(code)#\(n)")! }
  /// A pitch's link as a screen shows it, without its scheme: `play.throwingwood.com/p/<code>`.
  /// To be read and typed, never opened: Inter draws the x of `5x9` as a times sign, so a
  /// zero-width non-joiner stands before an x that follows a digit.
  public static func shownLink(_ code: String) -> String {
    "\(linkHost)/p/" + code.replacing(/([0-9])x/) { "\($0.output.1)\u{200C}x" }
  }
  /// Where a phone signs in this TV (3.0; the web's /tv/ page): the code in the fragment,
  /// so no server log keeps it.
  public static func tvSignIn(_ code: String) -> URL { URL(string: "https://\(linkHost)/tv/#" + code)! }
  /// The same, as the TV prints it for typing.
  public static let shownTvSignIn = "\(linkHost)/tv"
  /// The app's App Store page (app id 6836326990, public): where UPDATE goes.
  public static let appStore = URL(string: "https://apps.apple.com/app/id6836326990")!
  /// What is current (the web's docs/VERSIONS.md): the site's /versions.json, on this
  /// machine's preview on the simulator.
  public static var versions: URL { site.appending(path: "versions.json") }
  /// The newest engine's name words (the web's docs/VERSIONS.md "/names-words.json").
  public static var namesWords: URL { site.appending(path: "names-words.json") }
  /// How the game looks, served (the web's docs/VERSIONS.md "/look.json").
  public static var look: URL { site.appending(path: "look.json") }
  /// Every badge, served (3.0; the web's docs/VERSIONS.md "/badges.json").
  public static var badges: URL { site.appending(path: "badges.json") }
  /// The emotes' catalog (3.0, the web's docs/EMOTES.md "The catalog"): every emote's
  /// name, tier and the addresses of its still and its animation, beside it.
  public static var emotes: URL { site.appending(path: "art/emotes/catalog.json") }

  public static var server: URL { server(from: nil) }

  /// The pitch server a new pitch is joined on: in a release device build the first
  /// address /versions.json lists that an app may take (`RemoteSettings.pitchServer`,
  /// the web's docs/VERSIONS.md), else the build's own `productionServer`. A debug or
  /// simulator build keeps its local server and never takes one from the file. A pitch
  /// already joined keeps the address it was joined on until it ends (`OnlinePitch` holds
  /// its URL).
  public static func server(from settings: RemoteSettings?) -> URL {
    if let url = debugOverride("PITCH_SERVER_URL") { return url }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      return URL(string: "ws://127.0.0.1:\(port("PITCH_DEV_PORT", 8797))")!
    #else
      #if DEBUG
        return productionServer
      #else
        return settings?.pitchServer ?? productionServer
      #endif
    #endif
  }
  public static var api: URL {
    if let url = debugOverride("PITCH_API_URL") { return url }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      return URL(string: "http://127.0.0.1:\(port("API_DEV_PORT", 8798))/api/")!
    #else
      return productionAPI
    #endif
  }
  public static var site: URL {
    if let url = debugOverride("REELS_URL") { return url }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      return URL(string: "http://127.0.0.1:\(port("REELS_DEV_PORT", 4322))")!
    #else
      return productionSite
    #endif
  }

  public static var game: URL {
    if let url = debugOverride("GAME_URL") { return url }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      return URL(string: "http://127.0.0.1:\(port("REELS_DEV_PORT", 4322))")!
    #else
      return productionGame
    #endif
  }

  private static func port(_ name: String, _ fallback: UInt16) -> UInt16 {
    UInt16(ProcessInfo.processInfo.environment[name] ?? "") ?? fallback
  }
  private static func debugOverride(_ name: String) -> URL? {
    #if DEBUG
      guard let text = ProcessInfo.processInfo.environment[name], let url = URL(string: text),
        url.scheme != nil
      else { return nil }
      return url
    #else
      return nil
    #endif
  }
}

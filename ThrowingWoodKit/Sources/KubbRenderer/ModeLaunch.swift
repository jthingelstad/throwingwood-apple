import Foundation
import KubbPitch

/// Present one cover across consecutive rooms. The board inside it
/// uses the launch ID, so each new invitation enters exactly once.
extension Optional where Wrapped == ModeLaunch {
  public var presentsMode: Bool {
    get { self != nil }
    set { if !newValue { self = nil } }
  }
}

/// The shared pitch a mode's screen has open now, nil for none.
@MainActor final class ModeRoom {
  var code: String?
  weak var online: OnlinePitch?
  /// The one a guest left to sign in.
  var back: PitchLink?
}

/// Invitations and in-progress games bypass discovery, and open in a paused mode too: the
/// pitch server says who still has a seat in its match.
@MainActor public struct ModeLaunch: Identifiable {
  public nonisolated let id = UUID()
  public var followingHost = false
  /// `PitchMove.late`: this host lets the players of the pitch they came from sit first.
  public var late = false
  /// A room's display watches it (an Apple TV): its lobby shows the pitch's code, and
  /// nobody's name stands for the display.
  public var screen = false
  /// Home's "Play a friend": the mode opens on its shared pitch.
  public var friend = false
  /// "Play a friend" on the mode's own card: the app's Backyard, in the lobby every game has.
  /// Nil where there is none (the reviews, the TV).
  public var invites: (@MainActor () -> Void)?
  /// Someone else's link on a device that has never thrown: the pitch is seen first
  /// (`ModeWelcome`).
  public var welcomes = false
  /// GAMES on a shared pitch: Home's Games tab. Nil where there is none (a TV).
  public var games: (@MainActor () -> Void)?
  /// The app's own pitch, a match of this mode on it: the lobby before and after is the
  /// app's, and so is the connection. This screen opens for the match and closes with it.
  public var adopted: OnlinePitch? {
    didSet { room.online = adopted; room.code = adopted?.link.code; plays = adopted?.pitch.plays }
  }
  /// What the adopted pitch played as this opened.
  public private(set) var plays: PitchGame?
  /// RESUME in Games: straight into this kept game (a `HandGame.Mode`).
  public var resume: String?
  var kept: HandGame.Mode? { resume.flatMap(HandGame.Mode.init) }
  /// REPLAY in Games: the last game finished here (a `HandGame.Mode`), and back to Games.
  public var replay: String?
  var replayed: HandGame.Mode? { replay.flatMap(HandGame.Mode.init) }
  /// REPLAY of a game played with other people: its pitch and number there, and back to Games.
  public var again: (code: String, n: Int)?
  public let variant: String
  let playerName: String
  let access: ModeAccess
  let store: AccountStore?
  /// Before the api has answered too (AccountStore.player): a game begun offline is saved
  /// in its player's own folder and stays open when the account comes.
  var player: Account? { store?.player ?? television?() }
  var client: AccountAPI? { store?.api ?? displayAPI }
  var language: LanguageSettings? { store?.language ?? displayLanguage }
  private var displayAPI: AccountAPI?
  private var displayLanguage: LanguageSettings?
  private var television: (@MainActor () -> Account?)?
  /// A TV's: how it asks about a pitch, and who is signed in there, nil for nobody. It
  /// watches with neither.
  public mutating func display(api: AccountAPI, language: LanguageSettings, player: @escaping @MainActor () -> Account?) {
    displayAPI = api
    displayLanguage = language
    television = player
  }
  let socket: URL
  /// The pitch on this screen: the one it was opened with, or since then one made or joined
  /// inside the mode, so its alert is not shown over itself.
  public var pitchCode: String? { room.code ?? link?.code }
  public var pitch: OnlinePitch? { room.online }
  /// Where a guest who went to sign in comes back to: the pitch they were on.
  public var signedInTo: PitchLink? { room.back }
  let room = ModeRoom()
  let link: PitchLink?
  let lag: TimeInterval
  let exit: @MainActor (_ learned: Bool, _ wantsAccount: Bool) -> Void
  public var lesson: Bool { variant == "lesson" }
  /// Shared pitches here, for a guest as for an account: not in an app that has to update
  /// first, which is given no store.
  var sharesPitches: Bool { !lesson && (client != nil || link?.observe == true) }
  var canStart: Bool { lesson || access.offers(variant) }
  var title: String { Self.title(variant) }
  var beta: Bool { access.isBeta(variant) }

  public init(variant: String, name: String, access: ModeAccess, account: AccountStore?,
              socket: URL, link: PitchLink? = nil, lag: TimeInterval = 0,
              exit: @escaping @MainActor (_ learned: Bool, _ wantsAccount: Bool) -> Void) {
    self.variant = variant
    self.playerName = name
    self.access = access
    store = account
    self.socket = socket
    self.link = link
    self.lag = lag
    self.exit = exit
  }

  public static func title(_ id: String) -> String {
    switch id {
    case "baseball": "Baseball Kubb"
    case "speed": "Speed Kubb"
    case "power": "Power Kubb · " + gameText("Preview")
    default: gameText("How to throw")
    }
  }

  /// A test's own folder: a kit test must never read or write this Mac's own games.
  @TaskLocal static var testRoot: URL?

  static var root: URL {
    if let testRoot { return testRoot }
    #if DEBUG
      // a UI test's own folder: a game another test left would open a new player's mode
      if let own = ProcessInfo.processInfo.environment["MODE_SAVES_REVIEW"], UUID(uuidString: own) != nil {
        let folder = URL.temporaryDirectory.appending(path: "review-modes-\(own)")
        // a kept game that cannot be read, by its game ("power")
        if let game = ProcessInfo.processInfo.environment["MODE_SAVES_BROKEN"].flatMap(HandGame.Mode.init),
          !FileManager.default.fileExists(atPath: folder.path) {
          try? MatchSave(file: folder.appending(path: game.rawValue + ".json")).write("{")
        }
        return folder
      }
    #endif
    #if os(tvOS)
    return URL.cachesDirectory.appending(path: "solo-modes")
    #else
    return URL.applicationSupportDirectory.appending(path: "solo-modes")
    #endif
  }
  // A save or replay never changes hands with a sign-in or sign-out.
  static func directory(player: Account?) -> URL { directory(owner: player?.id) }
  static func directory(owner: String?) -> URL {
    guard let owner else { return root }
    return root.appending(path: "seat-" + owner.utf8.map { String(format: "%02x", $0) }.joined())
  }
  public static func hasSave(_ id: String, player: Account? = nil) -> Bool {
    HandGame.Mode.allCases.contains { mode in
      guard mode.variant == id else { return false }
      return (try? MatchSave(file: directory(player: player).appending(path: mode.rawValue + ".json")).holdsUnfinished()) == true
    }
  }

  /// Home's. A paused mode stays for what is under way in it: a save here, or the last pitch
  /// this player was on.
  public static func choices(access: ModeAccess, player: Account?, defaults: UserDefaults = .standard) -> [String] {
    ModeAccess.modes.filter { id in
      (access.returning && access.offers(id)) || hasSave(id, player: player)
        || BaseballPlayer.recent(id, owner: player?.id, defaults: defaults) != nil
    }
  }

  /// What a brand-new player's Home shows with a lock, beside `choices`: every other mode a
  /// returning player would be offered. A paused one is left out.
  public static func locked(access: ModeAccess, player: Account?, defaults: UserDefaults = .standard) -> [String] {
    guard !access.returning else { return [] }
    let open = choices(access: access, player: player, defaults: defaults)
    return ModeAccess.modes.filter { access.offers($0) && !open.contains($0) }
  }
  /// Home's rows, in their one order, open and locked.
  public static func home(access: ModeAccess, player: Account?, defaults: UserDefaults = .standard) -> [Row] {
    let open = choices(access: access, player: player, defaults: defaults)
    let shut = locked(access: access, player: player, defaults: defaults)
    return ModeAccess.modes.filter { open.contains($0) || shut.contains($0) }.map { Row(id: $0, locked: shut.contains($0)) }
  }
  public struct Row: Identifiable, Equatable, Sendable { public let id: String, locked: Bool }
  public nonisolated static var lockedLine: String { gameText("Finish a game of Kubb to open this mode.") }
}

extension ModeAccess {
  /// Power Kubb is a preview in this release whatever the api says (the web's betaOnRelease).
  func isBeta(_ id: String) -> Bool { id == "power" || list?.beta.contains(id) == true }
}

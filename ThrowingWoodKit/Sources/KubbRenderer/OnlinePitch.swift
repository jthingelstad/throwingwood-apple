import Foundation
import KubbEngine
import KubbPitch
import Observation

public struct PitchLink: Equatable, Sendable {
  public let code: String
  /// `?observe=1`: watch the pitch as an observer, with no seat (the web's
  /// docs/OBSERVER.md). The pitch's own link (`url`) never carries it.
  public var observe = false
  /// The pitch's link, on the game's host (the owner, 2026-12-04: "the replay URLs feel
  /// like they should be on the play URL"; the web's EMBED_ORIGIN). A link on
  /// throwingwood.com, as builds before 1.11 gave, is still read.
  public var url: URL { PitchEndpoints.link(code) }
  /// The same pitch, joined (`observe` false) or watched as an observer.
  public func observing(_ on: Bool) -> Self {
    var link = self
    link.observe = on
    return link
  }
  public init?(_ input: String) {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    var code = text
    if let url = URLComponents(string: text), url.scheme != nil {
      guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased(),
        PitchEndpoints.linkHosts.contains(host),
        url.user == nil, url.password == nil, url.port == nil
      else { return nil }
      let path = url.path.split(separator: "/")
      guard path.count == 2, path[0] == "p" else { return nil }
      code = String(path[1])
      observe = url.queryItems?.contains { $0.name == "observe" && $0.value == "1" } == true
    }
    code = code.lowercased()
    guard (8...24).contains(code.utf8.count),
      code.allSatisfy({ Self.alphabet.contains($0) })
    else { return nil }
    self.code = code
  }
  private static let alphabet = "abcdefghjkmnpqrstuvwxyz23456789"
  /// A new pitch's code: 12 characters (about 59 bits, the pitch protocol's revision 2), so
  /// a live pitch cannot be found by trying codes, and its member is one of its own.
  public static let freshLength = 12
  public static func fresh() -> Self {
    var g = SystemRandomNumberGenerator()
    return Self(String((0..<freshLength).map { _ in alphabet.randomElement(using: &g)! }))!
  }
}

/// Where a pitch gets the signed-in player's card (2.1; the app's `CardKeeper`): the
/// token for a join now (never waited on), and a new one when the pitch said it expired.
public struct PitchCards {
  public let current: @MainActor () -> String?
  public let renew: @MainActor () async -> String?
  /// A fresh card, asked for when none is held (`CardKeeper.ensure`): the first join waits
  /// for it at most `waitFor` (the web's cardWaitMs). Nil: never waited for.
  public let ready: (@MainActor () async -> String?)?
  /// The api's last answer was that another device of the account is in use (web 3.2.25).
  public let elsewhere: @MainActor () -> Bool
  /// The api said there is no card to have (signed out).
  public let none: @MainActor () -> Bool
  public static let waitFor: Duration = .seconds(3)
  /// A guest's: none to show, and none to be had.
  static var guest: PitchCards { PitchCards(current: { nil }, renew: { nil }, none: { true }) }
  public init(
    current: @escaping @MainActor () -> String?, renew: @escaping @MainActor () async -> String?,
    ready: (@MainActor () async -> String?)? = nil, elsewhere: @escaping @MainActor () -> Bool = { false },
    none: @escaping @MainActor () -> Bool = { false }
  ) {
    self.current = current
    self.renew = renew
    self.ready = ready
    self.elsewhere = elsewhere
    self.none = none
  }
}

/// The first of a card and the wait's end (no `withTaskGroup`, AGENTS.md).
@MainActor private final class CardRace {
  private var done = false
  func first(
    _ work: @escaping @MainActor () async -> String?, within wait: Duration, clock: any KitClock = SystemClock()
  ) async -> String? {
    await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
      Task { @MainActor in
        let token = await work()
        if !self.done {
          self.done = true
          c.resume(returning: token)
        }
      }
      Task { @MainActor in
        try? await clock.sleep(for: wait)
        if !self.done {
          self.done = true
          c.resume(returning: nil)
        }
      }
    }
  }
}

@MainActor final class CardRenewal {
  var at: Date?
  /// The pitch the renewed card's name goes to (3.0), set once it is made.
  weak var pitch: OnlinePitch?
}

/// One watcher of the match, for the Watching row (`OnlinePitch.matchWatchers`).
public struct PitchWatcher: Identifiable, Equatable, Sendable {
  public let id, name: String
  public let face: PitchFace
  /// A signed-in watcher's card (their player card opens from it); nil for a guest.
  public let card: MemberCard?
  /// This device, watching.
  public let you: Bool
  /// The row shows this many faces at most, then "+n" (the web's `max`).
  public static let most = 4
}

public struct PitchMember: Identifiable, Equatable {
  public let id, name: String
  public let connected, host, you: Bool
  public let side: String?
  /// The member's throw (engine 1.3, `me.throw`), nil where the lobby's engine has none;
  /// Standard when the member names none.
  public var throwLevel: String? = nil
  /// The member pressed READY in the lobby (`me.ready`, PROTOCOL.md "me"; the web's
  /// 3.1 LGuest board). Never the host, who starts the game.
  public var ready = false
  /// A signed-in member's card (revision 3, PROTOCOL.md section 3b): its king and
  /// country beside the name, and a signed-in mark. Nil for a guest, and always on
  /// revision 2.
  public var card: MemberCard? = nil
  /// The member's app plays every game, so it stays when the host picks another (`any`).
  public var playsAny = false
  /// They came to watch, and take no place.
  public var observing = false
  public init(
    id: String, name: String, connected: Bool, host: Bool, you: Bool, side: String?, throwLevel: String? = nil,
    ready: Bool = false, card: MemberCard? = nil, playsAny: Bool = false, observing: Bool = false
  ) {
    (self.id, self.name, self.connected, self.host, self.you, self.side) = (id, name, connected, host, you, side)
    self.throwLevel = throwLevel
    self.ready = ready && !host
    self.card = card
    self.playsAny = playsAny
    self.observing = observing
  }
}

/// A computer seat in the lobby (engine 0.17, docs/PITCH.md "Computer seats"): its id
/// (`cpu:<n>`), its name as shown (`PitchController.seatName`), its own level and the level
/// shown (Kid on a Kid pitch), its place in its team's throwing order, and the document's
/// places of the rows either side of it, for a move up or down (the web's lobby.js rows).
public struct LobbySeat: Identifiable, Equatable, Sendable {
  public let id, name, level, shownLevel, side: String
  public let place, of: Int
  public let up, down: Int?
  public var first: Bool { up == nil }
  public var last: Bool { down == nil }
  public var spoken: String { SeatWords.spoken(name, shownLevel, place: place, of: of, side: side) }
}

/// One row of a team in the lobby, in throwing order: a member or a computer seat.
public enum LobbyEntry: Identifiable, Equatable {
  case member(PitchMember), seat(LobbySeat)
  public var id: String {
    switch self {
    case .member(let m): m.id
    case .seat(let s): s.id
    }
  }
  public var seat: LobbySeat? { if case .seat(let s) = self { s } else { nil } }
  public var member: PitchMember? { if case .member(let m) = self { m } else { nil } }
}

@Observable @MainActor public final class OnlinePitch {
  public enum Stage: Equatable {
    case connecting, lobby, match, reconnecting, notFound, full, unreachable, replaced
    /// The host took this member off the pitch (revision 2, `kick`): "Taken off this
    /// pitch", and never joined again.
    case kicked
    /// The pitch takes a newer protocol revision than this build (`error update`, or a
    /// close 4003 `update`): "Update to play online" with UPDATE, never joined again.
    case update
    /// An observer at a pitch nobody has used: the pitch refuses it `no-pitch` and keeps
    /// nothing. "No game here".
    case noGame
    /// A shared match against the computer (the API's replay says `sealed`): watched and
    /// never joined (the web's backend/api/API.md "share", "The sealed pitch"). The app
    /// shows it from its replay.
    case sealed
    /// The match on the pitch holds a name the game did not make (a forged start): not
    /// shown, "Can't show this match" (NameWords).
    case namesRefused
    case sceneUnavailable(String)
    /// The match cannot go on here (engine 1.5.0, `PitchController.outOfStep`): an action
    /// another member sent was refused, or a state the pitch offered could not be checked.
    /// Nothing more is sent for it; the card says why (`outOfStepLine`) and offers HOME,
    /// and the host a new match (`rematch`).
    case outOfStep
    /// 3.0 (PROTOCOL.md 4d): the pitch has faded (pulled up, or long unplayed): its name
    /// and scene when the engine takes them, GoneWords, and no new game.
    case faded(name: String?, scene: String?)
    /// Another device of the account is the one in use (web 3.2.25, API.md "The device in
    /// use"): a player's join refused, or a joined player stopped. `ActiveWords`, USE HERE
    /// (`AccountAPI.useHere`, then the pitch entered again) and HOME. Never a watcher's.
    case elsewhere
  }
  public enum VersionCard: String { case newer, older }
  public let controller: PitchController
  public let board: PitchSession
  public let link: PitchLink
  public let teamMax: Int
  public let appVersion: String
  public private(set) var sealedReplay: KeptReplay?
  /// The house copy to open instead of this one (2.1, `PitchClient.houseGo`): this pitch
  /// has ended, joined nothing, and the screen opens the link it names.
  public private(set) var houseCopy: PitchLink?
  public internal(set) var stage = Stage.connecting
  /// A match arrived at is being made again from its log: nothing of it can be drawn yet,
  /// so the screen stands covered (MatchLoading; the web's coverRebuild).
  public private(set) var arriving = false
  public private(set) var members: [PitchMember] = []
  /// Each team in throwing order, its members on the pitch and its computer seats
  /// (`lobbyOf`'s teams; the web's lobby.js `shown`).
  public private(set) var roster: [String: [LobbyEntry]] = ["A": [], "B": []]
  /// The Computer setting is Kid: every computer plays as Kid (its seat keeps its own
  /// level for when Kid is switched off).
  public private(set) var kidPitch = false
  /// The Computer row's form beside the seats (SeatWords.computerRow), nil for no row.
  public private(set) var computerRow: SeatWords.ComputerRow?
  /// The last change the host made to a seat, said once to VoiceOver (SeatWords.says),
  /// with a count so the same words twice are said twice.
  public private(set) var seatNews: (count: Int, text: String)?
  public var anySeat: Bool { roster.values.contains { $0.contains { $0.seat != nil } } }
  public func players(_ side: String) -> [LobbyEntry] { roster[side] ?? [] }
  public private(set) var isHost = false
  /// The host's Sides (the document's own `sides`, 1, 2, 3 or 6): how many seats each
  /// side shows in the lobby. A match plays whoever sits.
  public private(set) var sides = 1
  /// This member pressed READY (`me.ready`): shown on its seat to everyone, and nothing
  /// waits on it. Off again when the member leaves its seat or the match starts.
  public private(set) var readyMe = false
  /// The READY this device sent that the pitch has not sent back yet.
  private var readySent: Bool?
  /// What the lobby shows of the game mode played here; nil for Kubb.
  public private(set) var lobbyGame: LobbyGame?
  /// A mode's options as they are set, said: "9 innings".
  public private(set) var modeLine = ""
  /// The bots a race takes along, in the lanes nobody has.
  public private(set) var fillers: [LobbyFiller] = []
  /// A race: a lane each and no sides.
  public var isRace: Bool { pitch.variant == "speed" }
  /// Its people in the order they take their lanes.
  public var racers: [PitchMember] {
    LobbyPlan.lanes(players("A").compactMap(\.member), players("B").compactMap(\.member))
  }
  /// The most a side takes, the engine's to say.
  public var seatMax: Int { lobbyGame?.seats ?? teamMax }
  public private(set) var canStart = false
  /// Why START would be refused for the lineup itself (engine 0.17's `startCheck` `text`:
  /// "A match needs at least one person." for a pitch of computers only), nil while it
  /// would not. `canStart` does not wait on it: START says it again when pressed.
  public private(set) var lineupRefusal: String?
  /// Why the pitch cannot start, in a player's words, when the room has no engine every
  /// player carries (`pitch.engineFor`); nil while it can. Shown in the lobby.
  public private(set) var engineLine: String?
  public private(set) var isOpen = false
  /// A house pitch's level (2.1, the document's `house` mark; PROTOCOL.md section 4b),
  /// nil on any other pitch. A house pitch stays open at its level, and nobody is taken
  /// off it: the lobby offers no TAKE OFF, door or bot level there.
  public private(set) var houseLevel: String?
  /// The pitch's own name as shown (`PitchNaming.shown`): a house pitch's fixed name,
  /// else the document's when it is a typed one. With none, the pitch goes by its tag.
  public private(set) var pitchName: String?
  /// The pitch's tag (3.0; the document's `pitchTag`, which the pitch server or the
  /// maker writes from the record), a Quick Pitch's too (web #408): shown under its name
  /// with COPY, or alone in its place when it has no name. The web's `pitchTag`.
  public private(set) var pitchTag: String?
  /// What the pitch goes by: its name, else its tag (the web's `pitchTitle`).
  public var pitchTitle: String? { pitchName ?? pitchTag }
  /// Each side's team name as shown (the document's `teamNames` when it passes, else
  /// "Team A" / "Team B"): a side of several plays under it, and the lobby shows PLAYS AS.
  public private(set) var teamNames: [String: String] = ["A": gameText("Team A"), "B": gameText("Team B")]
  public private(set) var options: [String: String] = [:]
  /// The rows the lobby offers: the lobby engine's card for the room's scene
  /// (`pitch.optionRows({ scene })`, since 0.14): Scene first, a Surface row only where
  /// the scene leaves one, then Computer (Beginner, Club, Pro: never Kid, which is gone
  /// from the apps since 2.1, even on a 1.13 pitch whose engine still lists it), Opening,
  /// Raising and Wind, in the solo card's order (`SoloOptions.ordered`), never `hiddenRows`.
  public private(set) var optionRows: [MatchOption] = []
  /// The newest engine's settings the next game's engine lacks (`PitchController.newerRows`,
  /// the web's lobby `newerRows`): each shown as not on this pitch, with the reason.
  public private(set) var newerRows: [PitchController.NewerRow] = []
  /// The newest engine's major.minor, for the reason ("Needs every player on version 3.3.").
  public var newestMinor: String { controller.newestMinor }
  /// The line under the seats while a newer setting is on and this game cannot play it.
  public var newerOff: String? {
    let on = newerRows.filter(\.on).map { LobbyWords.rows[$0.id] ?? $0.label }
    return on.isEmpty ? nil : LobbyWords.newerOff(on)
  }
  /// Rows the lobby never shows (the web's HIDDEN_ROWS): the set, which the scene
  /// decides (the 1.0 design), as on the solo card; the engine's card has no Kubbs row
  /// while no scene allows two sets; and Games (2.1.2, No Games setting: every START is
  /// one game, and a best of kept from before is not put on a new pitch). A 2.0 host's best
  /// of on engine 1.13 plays on underneath (`series`), its games shown one by one.
  public static let hiddenRows: Set<String> = ["set", "games"]
  /// Faces beside names (3.0, web #403, while `social.pitches` is on): set once, as the
  /// pitch is joined.
  public var facesOn = false
  /// Each player's face as the match started, by `match.players` id, so one who drops
  /// keeps theirs to the winner card (the web's `takeFaces`); and that match's number.
  private var startFaces: [String: PitchFace] = [:]
  private var facesMatch: Int?

  /// The face beside a member's or seat's name (the web's `faceOf`): a signed-in member's
  /// card, a seat's level, else the face kept from the match's START, else a guest's.
  /// Nil while faces are off.
  public func faceOf(_ id: String?, level: String? = nil) -> PitchFace? {
    guard facesOn, let id, !id.isEmpty else { return nil }
    return liveFace(id, level: level) ?? reviewedFace(id) ?? startFaces[id] ?? .guest
  }
  private func liveFace(_ id: String, level: String?) -> PitchFace? {
    if controller.isSeat(id) {
      let doc = try? JSONNode.parse(pitch.document)
      return .bot(level: level ?? doc?["computers"]?[id]?["level"]?.string ?? faceBotLevel)
    }
    // read from the pitch's members as they are now, never the lobby's list, which a
    // watcher or player joining a started match never fills (Codex on #255)
    guard pitch.speaksCards, let m = pitch.members.first(where: { $0["id"]?.string == id }),
      let card = MemberCard.of(m), !card.king.isEmpty
    else { return nil }
    return .card(king: card.king)
  }
  /// The pitch's bot level for a face (the web's `botLevel`): the lobby's options, or for
  /// a watcher or player who came after START (whose lobby options are never read) the
  /// document's, as the match plays them (Codex on #255).
  private var faceBotLevel: String {
    if let level = options["computer"] { return level }
    if options.isEmpty, let level = (try? controller.roomOptions(pitch.document))?["computer"] { return level }
    return "club"
  }
  /// The face of a throw's thrower as the board plays it (the header names the thrower of
  /// the throw on the board, which during playback is behind the controller's need).
  public func throwerFace(key: String?, cpu: Bool?, level: String?) -> PitchFace? {
    guard facesOn, stage == .match else { return nil }
    if cpu == true, key == nil || !(controller.isSeat(key)) { return .bot(level: level ?? faceBotLevel) }
    return faceOf(key, level: level)
  }
  private func takeFaces(_ match: JSONNode) {
    startFaces = [:]
    for side in match["players"]?.members.map(\.key) ?? [] {
      for p in match["players"]?[side]?.items ?? [] {
        guard let id = p["id"]?.string else { continue }
        startFaces[id] = liveFace(id, level: p["level"]?.string) ?? .guest
      }
    }
  }
  /// The face beside the whose-turn words (the web's `actorFace`); `owner` the throw's
  /// owner's, which the header names.
  /// The faces the header shows, kept as the turn words are: whoever `turnLabel` names,
  /// and the throw's owner.
  public private(set) var turnFace: PitchFace?
  public private(set) var ownerFace: PitchFace?
  public func actorFace(owner: Bool = false) -> PitchFace? {
    guard facesOn, stage == .match else { return nil }
    switch controller.actorFace(owner: owner) {
    case .bot(let level): return .bot(level: level ?? faceBotLevel)
    case .member(let id, let level): return faceOf(id, level: level)
    case nil: return nil
    }
  }
  /// The winning side's faces, by the match's players (the web's `winnerFaces`), or empty.
  public func winnerFaces(_ side: String?) -> [PitchFace] {
    guard facesOn, let side, side == "A" || side == "B", let m = controller.match else { return [] }
    if m["cpu"]?.string == side { return [.bot(level: faceBotLevel)] }
    return (m["players"]?[side]?.items ?? []).compactMap { p in
      if p["cpu"]?.bool == true, p["id"]?.string == nil {
        return .bot(level: p["level"]?.string ?? faceBotLevel)
      }
      return faceOf(p["id"]?.string, level: p["level"]?.string)
    }
  }

  /// The sides of the match on screen as the end card shows them (the web's `endSides`):
  /// each player's name and face, a bot "<Level> Bot", an account's first name for the
  /// headline. `me` is this device's side (nil for a watcher).
  public func endSides() -> EndSides {
    var out = EndSides()
    let m = controller.match
    let you = pitch.you
    for side in ["A", "B"] {
      let ps = m?["players"]?[side]?.items ?? []
      for p in ps {
        let id = p["id"]?.string
        let bot = (p["cpu"]?.bool == true && id == nil) || m?["cpu"]?.string == side || controller.isSeat(id)
        let level = p["level"]?.string ?? faceBotLevel
        if bot {
          let raw = id.map(controller.seatName) ?? p["name"]?.string ?? ""
          let name = SeatWords.saysBot(raw) ? SeatWords.seatLabel(raw) : SeatWords.botName(level)
          out.people[side, default: []].append(
            EndPerson(name: name, face: .bot(level: level), kind: .bot(level: level)))
          continue
        }
        let member = pitch.members.first { $0["id"]?.string == id }
        let card = pitch.speaksCards ? member.flatMap(MemberCard.of) : nil
        let name = controller.nameOf(id)
        let short = card != nil ? String(name.split(separator: " ").first ?? Substring(name)) : nil
        if id == you, out.me == nil { out.me = side }
        out.people[side, default: []].append(
          EndPerson(
            name: name, short: short, face: faceOf(id, level: p["level"]?.string) ?? .guest,
            kind: id == you ? .me : .member(id: id ?? "", card: card)))
      }
      // the bot that took a side nobody sat on is in the match's `cpu` alone
      if ps.isEmpty, m?["cpu"]?.string == side {
        out.people[side, default: []].append(
          EndPerson(name: SeatWords.botName(faceBotLevel), face: .bot(level: faceBotLevel), kind: .bot(level: faceBotLevel)))
      }
      out.names[side] = matchSideName(side)
    }
    if observing { out.me = nil }
    return out
  }

  /// Whether this lobby names pitches (2.1, versions.json's `social` accounts and names,
  /// the web's `namesOn`): false shows no pitch name and no tag.
  /// Set once, as the pitch is joined.
  public var pitchNames = true
  /// The scene the lobby shows: the room's `settings.scene` on an engine that takes one,
  /// else the day. An id this build does not draw is the day, and kept in the room.
  public var lobbyScene: String {
    optionRows.contains { $0.id == "scene" } ? SceneID.shown(options["scene"]) : "day"
  }
  /// The pitch's finished games (2.1.2, No Games setting; the api's `games`, the web's
  /// `pitchGames`): looked for as the lobby shows, and again every 5 s while a result is
  /// being verified (at most 12 times a game).
  public private(set) var games: [GameLine] = []
  private var gamesLook: Task<Void, Never>?
  private var gamesLatest = 0
  private var gamesLooks = 0
  /// "Tonight: Team A 2 · Team B 1" under the lobby's and the watch card's title, or nil.
  public func tonight(now: Date? = nil) -> String? {
    let now = now ?? clock.date
    return PitchGames.tonight(games, now: Int(now.timeIntervalSince1970 * 1000)).map(PitchGames.tonightWords)
  }
  /// The scene's name for THIS PITCH'S GAMES' head.
  public var lobbySceneName: String { pitch.variant.map { HomeMode(id: $0).place } ?? SceneID.catalogue.first { $0.id == lobbyScene }?.name ?? gameText("Park") }
  /// A side's name in a games line as a screen shows it: the match's "Computer" is "Bot".
  public static func shownSide(_ name: String) -> String { SeatWords.shown(name, level: nil) }
  /// The host's answer to PLAY AGAIN (the document's `again`, engine 1.13.1): starts the
  /// next match as START does. Nil starts it here; the TV sets its own (it counts it).
  public var startAgain: (() -> Void)?
  /// The match number whose `again` this host has answered: once each, so a start the
  /// engine refuses is said once and left to the host's START (the web's `againFor`).
  private var againFor: Int?
  public private(set) var versionCard: VersionCard?
  /// The PIN (2.1.2, PROTOCOL.md 4c): the pitch has one (revision 3 only).
  public private(set) var pinOn = false
  /// The PIN this device set as host, in memory only (never stored): forgotten when the
  /// pitch has none, another member sets one, or after a reconnect (a PIN set meanwhile
  /// would not be known here).
  private var pinDigits: String?
  /// The host's own digits as the lobby shows them: only once the pitch says it has a
  /// PIN (a set it refused shows none).
  public var shownPinDigits: String? { pinOn ? (pinDigits ?? madePin) : nil }
  /// A pitch this device made through the api (3.0, the pitch record): the record's
  /// scene, who can join and name, written with the game's options on the first join,
  /// and its PIN, carried on every join and shown here with SHOW (the web's `madePin`).
  public let made: PitchMade?
  private var madePin: String?
  /// The pitch's own fields (scene, who can join, name, PIN) are fixed when it is made
  /// (engine 3.0, `pitch.features().pitchFixed`): the lobby shows them and changes none.
  public var pitchFixed: Bool { controller.lobbyPitchFixed() }
  /// The arriving card at a pitch with a PIN, while it stands (`PinGate`): from the
  /// pitch's first `pin` refusal until a join is taken; nil once a later refusal (full,
  /// no pitch) or anything else ends the pitch.
  public private(set) var pinGate: PinGate?
  /// The PIN the link carried (`#pin=4821`, the owner's "Let the link skip the PIN"):
  /// answers the pitch's first `pin` refusal, once; the gate asks only if it was not it.
  /// Memory only, never shown.
  private var linkPin: String?
  /// The lobby's PIN row's note (`PinWords.rowNote`), nil when the row is not shown:
  /// revision 3 only, never on a house pitch or for a watcher.
  public var pinRowNote: String? {
    guard pitch.speaksCards || pinReviewed, houseLevel == nil, !observing else { return nil }
    if pitchFixed { return PinWords.fixedRowNote(host: isHost, on: pinOn, mine: shownPinDigits) }
    return PinWords.rowNote(host: isHost, on: pinOn, mine: shownPinDigits)
  }
  /// This member was ever joined on this pitch (a later `open` is a reconnect).
  private var everOpen = false
  public private(set) var turnLabel = ""
  /// The turn words are this device's own.
  private(set) var turnMine = false
  /// The line under the header when the member whose turn it is has gone (the web's
  /// `awayLine`, under its status pill; `PitchController.awayLine`): empty otherwise, and
  /// while the match is not the current one (reconnecting, out of step).
  public private(set) var awayLine = ""
  /// A device with no side in a match under way is told so for its first seconds here (the
  /// web's `watchNoteUntil`, pitch-tune.js `watchNoteMs`): the match it was said for, and until
  /// when.
  @ObservationIgnored private var watchNote: (n: Int, until: Int)?
  /// Someone else's turn starting, while this device watches: the handoff card's words
  /// as a banner for `HandoffBanner.seconds`, so the remote dial shows under it instead
  /// of behind a card. The thrower's own card stays the modal THROW card.
  public private(set) var watchHandoff: HandoffBanner?
  public var note = ""
  public private(set) var name: String
  /// The person's throw, the device's (`ThrowChoice`), sent as `me.throw`.
  public private(set) var throwLevel: String
  public var changed: (() -> Void)?
  private let create: Bool
  private var firstJoin = true
  /// This pitch has had a lobby since it was opened here: with none now, it is gone.
  private var hadLobby = false
  private var suspended = false
  private var ended = false
  private var timeout: Task<Void, Never>?
  private var shownVersionKey: String?
  /// The match (its `n`) whose snapshot the board refused through the strict door: shown
  /// as "Can't show this match" until another match or the lobby.
  private var boardRefused: (match: Int, stage: Stage)?
  /// Actions to show, each with when it may play (this device's ms): a peer's throw waits
  /// for its aim to play out first (`AimBuffer.holdFor`).
  private var queue: [(JSONText, JSONNode, Int)] = []
  private var holding: Task<Void, Never>?
  /// The board was busy (playing or watching a raise) at the end of the last frame.
  private var wasBusy = false
  /// This member's own action was submitted during the current tick.
  private var released = false
  private var displayControl: JSONText?
  private var displayedRace = 0
  private var displayedMatch: Int?
  private(set) var displayedSeq = 0
  /// The action number the board shows (the local cross-play probe waits on it).
  public var displayedSeqForProbe: Int { displayedSeq }
  private var writing = false
  private var openKey: JSONText?
  private var openAt = 0
  /// Someone else's aim, played behind the pitch's clock (`AimBuffer`).
  /// (internal for the tests, which hand it casts as the pitch would)
  var aims = AimBuffer()
  private var shownAim: JSONText?
  public private(set) var shownAims = 0
  public private(set) var displayCorrections = 0
  public var displayedHash: String { (try? board.engine.hash()) ?? "" }
  public var pitch: PitchClient { controller.pitch }
  /// The API, for the sealed check of a pitch with nobody on it; nil skips it.
  private let api: PitchAPI?
  /// An observer (`link.observe`): a member with no seat that never acts, never writes
  /// the document and is never host (PitchController.observing).
  public var observing: Bool { controller.observing }
  /// Whether this device's throw is locked (the web's `throwLock`, Jamie, 2026-12-19:
  /// "once the game starts, you should not be able to change your difficulty level"):
  /// while a match this device has a seat in runs, the throw rows are shown disabled with
  /// `LobbyWords.throwLocked`, and the pitch keeps the seat's level whatever a `me` says
  /// (PROTOCOL.md section 5 "me"). Free again on the end card and in the lobby.
  public var throwLocked: Bool {
    stage == .match && board.need?.kind != "over" && !observing && controller.playingSide != nil
  }
  private let defaults: UserDefaults

  /// The lobby options this device last picked as a host, for the next pitch it hosts
  /// (the web's `pitchOptions`): `[key: value]`, each set as it is picked.
  static let hostOptionsKey = "pitch.hostOptions"
  /// Before 0.5 only the scene was kept, here (read once into `hostOptionsKey`).
  static let hostSceneKey = "pitch.hostScene"
  /// The kept host options. A kept scene is put on a new pitch only when it is one of
  /// the Scene row's (an old or unknown value is dropped); the controller then drops
  /// whatever the new pitch's engine does not take (`PitchController.takenOptions`).
  static func keptOptions(_ defaults: UserDefaults) -> [String: String] {
    var kept = storedOptions(defaults)
    if let scene = kept["scene"], SceneID.entry(scene).id != scene {
      kept["scene"] = nil
    }
    return kept
  }
  /// What is stored, the older lone scene read in when nothing newer is.
  private static func storedOptions(_ defaults: UserDefaults) -> [String: String] {
    if let all = defaults.dictionary(forKey: hostOptionsKey) {
      return all.compactMapValues { $0 as? String }
    }
    if let scene = defaults.string(forKey: hostSceneKey) { return ["scene": scene] }
    return [:]
  }
  /// One option the host picked, kept with the rest (and the older key dropped).
  static func keep(_ key: String, _ value: String, in defaults: UserDefaults) {
    var all = storedOptions(defaults)
    all[key] = value
    defaults.set(all, forKey: hostOptionsKey)
    defaults.removeObject(forKey: hostSceneKey)
  }

  private var renewal: CardRenewal?
  /// The cards, kept for the first join's wait (`connect`).
  private var cards: PitchCards?
  /// The first join has waited for its card.
  private var cardWaited = false
  /// (3.0) Emotes on this pitch: the picker's, the button's and the three places'
  /// (`PitchEmotes`).
  public let emotes: PitchEmotes
  /// nil destination means others have gone to play a mode we cannot enter.
  public var onMove: (@MainActor (PitchMove?) -> Void)? {
    didSet { pitch.moves = onMove != nil }
  }
  /// How long this device waits before it follows the host to another pitch, whose first
  /// comers take the places: whoever played plays on, and the rest have what is left. A host
  /// with no place goes at once and sits as late as the rest (the
  /// web's modes/other.js, PROTOCOL.md section 5 "move"). A display takes no place.
  struct MoveWait {
    var played = Duration.seconds(1), others = Duration.seconds(4)
    /// The wait itself, which a test ends by hand.
    var pause: @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    static let web = MoveWait()
  }
  var moveWait = MoveWait.web
  private var following: Task<Void, Never>?
  /// A place in the match here, or in the lobby.
  private var placed: Bool {
    (stage == .match ? controller.playingSide : members.first { $0.you }?.side) != nil
  }
  private func follow(_ move: PitchMove) {
    guard !observing else { onMove?(move); return }
    let wait = placed ? moveWait.played : moveWait.others
    following?.cancel()
    following = Task { [weak self] in
      try? await Task.sleep(for: wait)
      guard !Task.isCancelled, let self, !ended else { return }
      onMove?(move)
    }
  }
  public var mayMove: Bool {
    guard !ended, onMove != nil, !observing, isHost, houseLevel == nil,
          pitch.status == .open, pitch.isJoined, pitch.speaksCards,
          pitch.joinedRevision >= PitchClient.revisionCards else { return false }
    return stage == .lobby || (stage == .match && board.need?.kind == "over" && !controller.pending)
  }
  private var moving = false
  public func move(to id: String?, api: AccountAPI) async throws -> PitchMove {
    guard mayMove, !moving, let plays = PitchGame(id), plays != pitch.plays else { throw PitchError("not-host") }
    moving = true
    defer { moving = false }
    let late = !placed
    let made = try await api.makeFriendPitch(plays, quick: !api.holdsSession)
    guard let code = made?["code"]?.string,
          var move = PitchMove(code: code, plays: plays, from: link, current: pitch.plays),
          move.matches(made) else { throw PitchError("no-pitch") }
    try Task.checkCancellation()
    guard mayMove else { throw PitchError("not-host") }
    try await pitch.moveEveryone(code: code, plays: plays)
    move.late = late
    return move
  }
  /// The host's pick of another game on this same pitch, where every app here plays any.
  public func playNext(_ plays: PitchGame) async throws {
    guard mayMove, !moving, plays != pitch.plays else { throw PitchError("not-host") }
    moving = true
    defer { moving = false }
    let scene = Self.keptOptions(defaults)["scene"] ?? "day"
    guard try await controller.playNext(plays, scene: scene, win: pitch.plays.isMany ? nil : winSide) else { throw PitchError("variant") }
    try refreshPitch()
    changed?()
  }
  /// The host may change the scene here: a pitch that plays every mode, in its lobby.
  public var picksScene: Bool { pitch.playsAny && isHost && !observing && houseLevel == nil && stage == .lobby }
  /// The host's other scene for the game played here next.
  public func playScene(_ id: String) async throws {
    guard picksScene, try await controller.playScene(id) else { throw PitchError("not-host") }
    if pitch.variant == nil { Self.keep("scene", id, in: defaults) }
    try refreshPitch()
  }
  /// The names of those who could not come along to `id` (`PitchGame.id`; the web's `whoStays`); nobody
  /// where the pitch does not say.
  public func stayers(to id: String?) async -> [String] {
    if pitch.playsAny { return members.filter { $0.connected && !$0.playsAny && !$0.you }.map(\.name) }
    guard mayMove, !moving, let plays = PitchGame(id), let ids = try? await pitch.whoStays(plays: plays) else { return [] }
    return ids.compactMap { id in members.first { $0.id == id }?.name }
  }
  /// (3.0) The signed card's name, when it is a typed one, goes on the pitch in place of
  /// the device's (`PitchController.cardName`); a generated card name is the device's.
  func followCardName(_ token: String?) {
    guard !controller.pitch.observing else { return }
    let name = CardToken.name(token)
    controller.cardName = name.flatMap { controller.names.passes(.player, $0) ? nil : $0 }
  }

  public init(
    url: URL, link: PitchLink, create: Bool, name: String, throw level: String = ThrowChoice.standard,
    appVersion: String, store: any MemberIDStore = DeviceMemberIDStore(),
    observerStore: any MemberIDStore = ObserverMemberIDStore.shared,
    timing: PitchClient.Timing = .init(), defaults: UserDefaults = .standard,
    api: PitchAPI? = nil, identities: (any PitchIdentityStore)? = nil, 
    factory: PitchClient.Factory? = nil, catalog: EngineCatalog = .bundled, baseball: Bool = false, variant: String? = nil, playsAny: Bool = false,
    cards: PitchCards? = nil, made: PitchMade? = nil, madePin: String? = nil, linkPin: String? = nil,
    clock: any KitClock = SystemClock()
  ) throws {
    self.clock = clock
    self.link = link
    self.linkPin = linkPin.flatMap { PinWords.isPin($0) ? $0 : nil }
    self.made = made
    let carried = made != nil && PinWords.isPin(madePin ?? "") ? madePin : nil
    self.madePin = carried
    self.api = api
    self.defaults = defaults
    self.create = create
    self.appVersion = appVersion
    let emotes = PitchEmotes(clock: clock)
    emotes.cards = cards
    self.emotes = emotes
    board = try PitchSession(appVersion: appVersion, catalog: catalog)
    let engines = try EngineShelf(appVersion: appVersion, catalog: catalog)
    let engine = engines.newest
    teamMax = try JSONNode.parse(engine.call("pitch.constants"))["value"]!["TEAM_MAX"]!.int!
    // the device's name, a generated one (PlayerName): sent in classic words until the
    // pitch may take a themed one (PitchController.wireName)
    self.name = name
    throwLevel = level
    let client = try PitchClient(
      url: url, pitch: link.code, appVersion: appVersion,
      // a watcher joins with an id of its own, never the player's: a member's role is
      // fixed while it is on the pitch
      store: store.joining(observing: link.observe, observer: observerStore),
      observing: link.observe, create: create, baseball: baseball, variant: variant, playsAny: playsAny, timing: timing, identities: identities, clock: clock,
      factory: factory ?? { WebSocketTransport(request: $0) })
    // revision 3 (2.1): the signed-in player's card on every join (PROTOCOL.md 3b)
    self.cards = cards
    if let cards {
      client.speaksCards = true
      let last = CardRenewal()
      renewal = last
      // every join reads the newest card (a saved card, a refresh), and its typed name
      // follows it (Codex on PR #242)
      client.card = {
        let token = cards.current()
        last.pitch?.followCardName(token)
        return token
      }
      client.renewCard = {
        if let token = await cards.renew() {
          last.pitch?.followCardName(token)
          return .card
        }
        return cards.elsewhere() ? .elsewhere : cards.none() ? .none : .later
      }
      client.onCard = { [weak client] taken, why in
        guard let client else { return }
        // an expired card: a new one, and the pitch joined again with it, at most once a
        // minute (a device clock far off would otherwise rejoin for ever)
        // a watcher's too (web #404): it joins with its card
        guard !taken, why == "expired" else { return }
        if let at = last.at, clock.date.timeIntervalSince(at) < 60 { return }
        last.at = clock.date
        Task { @MainActor [weak client] in
          guard let token = await cards.renew(), token.hasPrefix("tw1."), let client else { return }
          last.pitch?.followCardName(token)
          if client.cardStatus?.why == "expired" { client.rejoin() }
        }
      }
    }
    // (3.0) a join says `emotes: 1` while emotes are shown here
    client.emotes = { [weak emotes] in emotes?.on == true }
    // the maker's PIN, carried from the first join (PROTOCOL.md 4d)
    client.carryPin(carried)
    controller = try PitchController(pitch: client, engines: engines)
    // (engine 1.7.0) the pitch's engine computes throws a slice a frame, pumped by `tick`
    controller.raceEngine = board.engine
    controller.slicing = true
    try controller.setMe(name: self.name, throw: level)
    // (3.0) a typed card name is this member's name on the pitch (PROTOCOL.md 6b)
    if let cards, !link.observe { followCardName(cards.current()) }
    renewal?.pitch = self
    emotes.owner = self
    board.playerSide = { [weak controller] in controller?.playingSide }
    board.acceptsInput = false
    board.runsComputer = false
    board.onlineAction = { [weak self] in try self?.submit($0) }
    board.togoShared = { [weak self] in self?.togoClock($0) }
    controller.present = { [weak self] in try self?.present($0) }
    controller.didReceive = { [weak self] in self?.receive($0) }
    controller.onClock = { [weak self] in self?.clock($0) }
    controller.resignRefused = { [weak self] in self?.sayResignRefused() }
    controller.jobEnded = { [weak self] in self?.jobEnded() }
  }

  /// A job of the pitch's engine ended (the rebuild of a match from the pitch's log, for one
  /// arriving mid-match, or another member's throw): what it made goes on the screen now,
  /// the match or the out-of-step card, without waiting for another event from the pitch,
  /// and the screen is told once, after all of it. Whoever ran the last slice: a frame, or
  /// the presence clock when frames are slow (a device catching up on a long match; the
  /// release gate's run, 2026-12-02, where the frame then saw nothing end and the screen
  /// was never told). A failure there is the pitch's, shown as any refresh's is.
  private func jobEnded() {
    guard !ended, !suspended else { return }
    do {
      arriving = false
      // a drop that waited for the job is on the screen already ("Reconnecting"): the
      // join's answer brings the match back, not this
      if pitch.status == .open { try refreshPitch() }
      try seat()
    } catch { fail(error) }
    changed?()
  }

  /// Foreground on handheld, Mac and the two display clients. An open
  /// socket is pinged, a disconnected one reconnects with its outbox.
  public func foreground() {
    guard !ended else { return }
    connect()
    pitch.retryNow()
  }

  public func connect() {
    guard !ended else { return }
    suspended = false
    // the first join waits a moment for a card asked for this pitch (the web's
    // cardWaitMs): a player whose account is in use on another device is told so and not
    // joined as a guest (web 3.2.25, API.md "The device in use"); a watcher watches on
    if let cards, let ready = cards.ready, !cardWaited {
      cardWaited = true
      Task { @MainActor [weak self, clock] in
        let token = await CardRace().first(ready, within: PitchCards.waitFor, clock: clock)
        guard let self, !self.ended, !self.suspended else { return }
        if token == nil, !self.link.observe, cards.elsewhere() {
          self.finish(.elsewhere)
          self.changed?()
          return
        }
        self.controller.connect()
        if token == nil {
          let late = await ready()
          self.cardCame(late, cards: cards)
        }
      }
      return
    }
    controller.connect()
  }
  /// The card asked for at the first join came after the wait (the web's `cardCame`):
  /// refused because another device is in use, the guest joined meanwhile leaves and the
  /// player is told (Codex on web #556); a card, and the pitch is joined again with it.
  private func cardCame(_ token: String?, cards: PitchCards) {
    guard !ended, houseCopy == nil, !link.observe else { return }
    if token == nil {
      guard cards.elsewhere() else { return }
      finish(.elsewhere)
      changed?()
      return
    }
    guard token?.hasPrefix("tw1.") == true, stage != .match else { return }
    pitch.rejoin()
  }
  /// (engine 1.7.0) Every throw in flight completes now, on the board and the pitch's
  /// engine: this device's own is applied and in the pitch client's outbox when this
  /// returns (the board's landing hands it to the controller, which takes it at once).
  public func finishFlights() {
    guard !ended else { return }
    controller.finishFlight()
    try? board.finishFlight()
    // a baton to go released this frame, not yet handed over (`submitTogo`)
    sendWaitingTogo()
    controller.finishFlight()
  }
  /// A baton to go released and not yet handed to the controller (`submitTogo`).
  private var togoWaiting: (() throws -> Void)?
  public func background() {
    guard !ended else { return }
    finishFlights()
    suspended = true
    timeout?.cancel()
    pitch.close()
    // the right to act goes with the connection: a raise of this device's not yet sent is
    // dropped before it is applied (RaiseWatch), never applied and then refused
    board.dropUnsentRaise()
    board.acceptsInput = false
    board.runsComputer = false
  }
  public func close() {
    // a throw still being computed is completed and handed over first (Codex on PR #76)
    finishFlights()
    ended = true
    timeout?.cancel()
    holding?.cancel()
    gamesLook?.cancel()
    changed = nil
    controller.close()
    board.onlineAction = nil
  }
  /// Signed in on the welcome (the Join board): the pitch joined again with the card,
  /// the member and its seat kept (the web's `joinSignedIn`).
  public func joinSignedIn() {
    // every join reads the newest card and follows its name (`client.card`)
    guard !ended, !link.observe else { return }
    pitch.rejoin()
  }
  public func leave() async {
    // HOME with this device's throw still being computed (the menu stops the board's frames):
    // it is completed and handed to the pitch, which takes it before the leave (Codex on PR #76)
    finishFlights()
    ended = true
    timeout?.cancel()
    await pitch.leave()
    close()
  }
  /// How long the screen says CONNECTING, never connected yet, before it says the pitch
  /// cannot be reached (the web's stuckMs). The client keeps trying either way, and the
  /// pitch comes back when it answers; a drop after joining stays RECONNECTING.
  public nonisolated static let reconnectingFor: Duration = .seconds(8)  // the web's pitch.js stuckMs
  private func receive(_ event: PitchClient.Event) {
    guard !suspended, !ended else { return }
    do {
      switch event {
      case .pin(let on, let by):
        pinOn = on
        // the digits this device set go once the pitch has none, or another member (a
        // host after this one) set a new PIN
        if !on || (by != nil && by != pitch.you) {
          pinDigits = nil
          madePin = nil
        }
      case .pinAsk(let ask):
        // the pitch wants its PIN before it makes this member: the gate (no timeout to
        // "Can't reach the server" while it stands; the socket is open)
        timeout?.cancel()
        if let gate = pinGate {
          gate.ask(ask)
        } else if ask.why == .needed, let pin = linkPin {
          // the link carried it: join with it once (the web's askPin)
          linkPin = nil
          pitch.joinWithPin(pin)
        } else {
          // the refusal's names are someone else's words: shown only where the engine
          // takes them (a pitch's name by `checkName`, the host's as a player's name),
          // else the gate's own words ("A pitch with a PIN", "The host")
          let judged = PinAsk(
            why: ask.why, retry: ask.retry,
            name: PitchNaming.isShown(controller.engines.newest, ask.name) ? ask.name : nil,
            scene: ask.scene,
            host: controller.names.passes(.player, ask.host) ? ask.host : nil)
          let gate = PinGate(judged)
          gate.onJoin = { [weak self] digits in self?.pitch.joinWithPin(digits) }
          pinGate = gate
        }
      case .status(let status):
        timeout?.cancel()
        openKey = nil
        if status != .open && status != .reconnecting && status != .connecting { closePinGate() }
        switch status {
        case .open:
          // joined: the gate goes; back after a drop, the digits this device set are not
          // shown as the pitch's any more
          closePinGate()
          if everOpen { pinDigits = nil }
          everOpen = true
          // answered after all: the lobby or the match follows, for a long one a moment later
          if stage == .unreachable { stage = .connecting }
          changed?()
          return
        case .replaced: finish(pitch.elsewhere ? .elsewhere : pitch.kicked ? .kicked : .replaced)
        case .closed:
          if let go = pitch.houseGo, let next = PitchLink(go) {
            // a busy house copy sent this player on to the next (2.1, PROTOCOL.md 4b
            // "Nobody waits"): the screen opens it, and says nothing of the move
            ended = true
            timeout?.cancel()
            stage = .connecting
            houseCopy = next
          } else if pitch.needsUpdate {
            finish(.update)
          } else if pitch.elsewhere {
            finish(.elsewhere)
          } else if pitch.finalError != nil {
            // a second bad-key, bad-message or unreadable frames: final, never reconnected
            // on a return to the foreground (review finding 10)
            finish(.unreachable)
          } else {
            stage = .unreachable
          }
        case .reconnecting: stage = .reconnecting
        case .connecting:
          stage = .connecting
          // never connected yet: after a while say so (the client keeps trying)
          timeout = Task { [weak self, clock] in
            do { try await clock.sleep(for: Self.reconnectingFor) } catch { return }
            // the sleep may have ended just before the pitch answered, and this run after it
            guard let self, pitch.status == .connecting else { return }
            stage = .unreachable
            changed?()
          }
        }
      case .state:
        aims.reset()
        if let made, create, firstJoin || pitch.document == .null, pitch.isHost, !observing {
          // made through the api: the pitch server wrote its lobby from the record; the
          // maker writes the game's options and the record's own fields (the web's
          // `madeWith`), so nothing is refused `fixed`. Again on a later join that finds
          // it empty (a drop before the first write landed): the pitch is not gone.
          Task { [weak self] in
            guard let self else { return }
            do {
              var kept = Self.keptOptions(defaults)
              kept["games"] = nil
              try await controller.prepareLobby(options: kept, made: made)
            } catch { if !ended && !suspended { note = gameText("Couldn't prepare the lobby.") } }
          }
        } else if pitch.version == 0 && pitch.isHost && pitch.document == .null {
          if observing {
            noGame()
            changed?()
            return
          }
          // made here with no record: laid out now, again on a later join that finds it
          // still empty (a drop, or the emotes coming on, before the first write landed)
          if !create || hadLobby {
            gone()
            changed?()
            return
          }
          Task { [weak self] in
            guard let self else { return }
            do {
              var kept = Self.keptOptions(defaults)
              kept["games"] = nil
              // no name: nothing is spun (web #408), and the pitch goes by its tag
              try await controller.prepareLobby(options: kept)
            } catch { if !ended && !suspended { note = gameText("Couldn't prepare the lobby.") } }
          }
        }
        firstJoin = false
        try refreshPitch()
      case .document:
        if pitch.status == .open { try refreshPitch() }
      case .members, .host:
        if pitch.status == .open { try refreshPitch() }
      case .left: return
      case .message(let m):
        switch m["t"]?.string {
        case "error" where m["re"]?.string == "join":
          // a join refused for good after the PIN: its card, not the gate
          if ["full", "no-pitch", "bad-member", "bad-role", "already-joined", "update", "faded", "elsewhere"].contains(
            m["code"]?.string ?? "")
          {
            closePinGate()
          }
          switch m["code"]?.string {
          case "full": finish(.full)
          case "no-pitch":
            if observing { noGame() } else { gone() }
          case "bad-member", "bad-role", "already-joined": finish(.notFound)
          case "bad-message": stage = .unreachable
          case "update": finish(.update)
          case "elsewhere": finish(.elsewhere)
          case "faded":
            // someone else's words: the name only where the engine takes it
            let said = pitch.faded
            let name = said?.name.flatMap { PitchNaming.isShown(controller.engines.newest, $0) ? $0 : nil }
            let scene = said?.scene.flatMap { s in SceneID.catalogue.contains { $0.id == s } ? s : nil }
            finish(.faded(name: name, scene: scene))
          default: break  // refused for now: the client tries again
          }
        case "error" where m["re"]?.string == "emote":
          // an emote refused (PROTOCOL.md section 5 "emote"): nothing said
          emotes.refused(m["code"]?.string)
          return
        case "move":
          guard onMove != nil, pitch.moves, houseLevel == nil, let host = pitch.host, m["m"]?.string == host,
                let destination = m["to"] else { return }
          if destination.raw == .null { onMove?(nil); return }
          guard let code = destination.string, let plays = PitchGame(of: m),
                let move = PitchMove(code: code, plays: plays, from: link, current: pitch.plays)
          else { return }
          follow(move)
          return
        case "emote":
          // someone else's (unstamped, only to a join that said `emotes: 1`)
          guard let from = m["m"]?.string, let id = m["id"]?.string else { return }
          emotes.heard(from: from, id: id)
          return
        case "cast":
          guard let d = m["d"] else { return }
          // a player's aim; any other cast is dropped without a word
          if d["t"]?.string == "aim", let aim = d["s"], let ts = m["ts"]?.int {
            aims.add(aim, from: m["m"]?.string, ts: ts, k: d["k"]?.int, now: clock.ms)
          }
          return
        case "start", "act", "ok", "refused", "togo":
          // the controller has taken it in (and presented what changed)
          if stage == .match || controller.match != nil { try refreshPitch() }
        default: return
        }
      }
      try seat()
      changed?()
    } catch { fail(error) }
  }

  private func refreshPitch() throws {
    defer { arriving = stage == .match && controller.inFlight && controller.state == .lobby }
    let hostChanged = isHost != pitch.isHost
    isHost = pitch.isHost
    if hostChanged { openKey = nil }
    let doc = try JSONNode.parse(pitch.document)
    if pitch.document != .null { hadLobby = true }
    isOpen = doc["open"]?.bool == true
    houseLevel = PitchNaming.houseLevel(doc)
    if pitch.variant != nil, controller.state == .versionMismatch, doc["started"]?.bool == true {
      stage = .update
      return
    }
    if controller.state == .namesRefused, doc["started"]?.bool == true {
      stage = .namesRefused
      return
    }
    if controller.state == .outOfStep, doc["started"]?.bool == true {
      if controller.outOfStep?.kind == .scene, let message = controller.outOfStep?.why {
        stage = .sceneUnavailable(message)
        board.acceptsInput = false
        board.runsComputer = false
        return
      }
      // the card, or (WAIT) the match on its last good state under the status line
      stage = outOfStepWaiting ? .match : .outOfStep
      if outOfStepWaiting { (turnLabel, turnMine) = (TrustWords.status, false) }
      board.acceptsInput = false
      board.runsComputer = false
      return
    }
    outOfStepWaiting = false
    // the board refused this match's snapshot itself (a watch-only match on an engine
    // this build lacks, which the controller hands over unchecked): the refusal stays
    // with that match through every refresh, until another match or the lobby
    if let m = controller.match, doc["started"]?.bool == true, let refusal = boardRefused, refusal.match == m["n"]?.int {
      stage = refusal.stage
      return
    }
    if let m = controller.match, doc["started"]?.bool == true {
      stage = .match
      // READY is for one game: off again as it starts (the web's pitch.js)
      if readySent != false, readyMe || mine?["me"]?["ready"]?.bool == true { sendReady(false) }
      if controller.lanes != nil { return }
      // the faces of the players as the match starts, or as it is joined or reloaded
      // mid-match (a resync of the same match keeps the ones taken)
      if facesOn, facesMatch != m["n"]?.int {
        facesMatch = m["n"]?.int
        takeFaces(m)
      }
      if controller.state == .versionMismatch {
        // An incompatible spectator tries the match on the newest engine, as the web
        // does: the controller presents it to the board, and never grants a seat.
        let theirs = m["engine"]?.string
        let identity = "match-\(m["n"]?.int ?? 0)/" + (theirs ?? "")
        if identity != shownVersionKey {
          shownVersionKey = identity
          versionCard = card(theirs: Engine.majorMinor(theirs))
        }
      }
      if controller.state == .failed { throw PitchError("session") }
      return
    }
    if stage != .lobby { lookForGames() }
    stage = .lobby
    boardRefused = nil
    queue.removeAll()
    displayedMatch = nil
    let l = try controller.pitchCall("lobbyOf", [("doc", .raw(pitch.document))])
    let teams = l["teams"]
    let a = Set(teams?["A"]?.items.compactMap(\.string) ?? [])
    let b = Set(teams?["B"]?.items.compactMap(\.string) ?? [])
    // every name checked (a generated name or a default, else "Player n"), two alike
    // told apart ("II"): never the text that failed (docs/ONLINE.md "Names")
    let shown = controller.shownNames().apart
    teamNames = ["A": controller.teamNameOf("A"), "B": controller.teamNameOf("B")]
    let takesThrow = controller.lobbyTakesThrow()
    sides = LobbyPlan.sidesOf(doc["sides"]?.int)
    // this member's READY as the pitch keeps it, or as this device last sent it
    let served = mine?["me"]?["ready"]?.bool == true
    if readySent == served { readySent = nil }
    readyMe = readySent ?? served
    // a READY left on: off again once you leave your seat (the web's lobby.js)
    if readyMe, !a.contains(pitch.you), !b.contains(pitch.you) { sendReady(false) }
    members = pitch.members.compactMap { m in
      // a room's display watches for everyone in it: it is no person here (`isScreen`)
      guard let id = m["id"]?.string, id == pitch.you || m["me"]?["screen"]?.bool != true else { return nil }
      return PitchMember(
        id: id, name: shown[id] ?? gameText("Someone"),
        connected: m["connected"]?.bool == true, host: pitch.host == id, you: id == pitch.you,
        side: a.contains(id) ? "A" : b.contains(id) ? "B" : nil,
        throwLevel: takesThrow
          ? (id == pitch.you ? throwLevel : (m["me"]?["throw"]?.string ?? ThrowChoice.standard)) : nil,
        ready: id == pitch.you ? readyMe : m["me"]?["ready"]?.bool == true,
        card: pitch.speaksCards ? MemberCard.of(m) : nil, playsAny: m["any"]?.bool == true,
        observing: m["role"]?.string == "observer")
    }
    isOpen = l["open"]?.bool == true
    pitchName = reviewedName ?? (pitchNames ? PitchNaming.shown(controller.engines.newest, doc: doc) : nil)
    // only a tag in its one form: a document is anyone's to write
    pitchTag = reviewedTag ?? (pitchNames ? Tags.read(l["pitchTag"]?.string).flatMap { $0 == l["pitchTag"]?.string ? $0 : nil } : nil)
    // every option, the engine's own (computer, scene) too, on the engine the next
    // match would run on (PitchController.roomOptions)
    options = try controller.roomOptions(pitch.document)
    // the teams in throwing order, members on the pitch and computer seats (docs/PITCH.md
    // "Computer seats"); a Kid pitch shows every seat as Kid
    kidPitch = options["computer"] == "kid"
    let comps = PitchController.computers(of: l)
    let byId = Dictionary(members.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    var next: [String: [LobbyEntry]] = [:]
    for side in ["A", "B"] {
      let doc = teams?[side]?.items.compactMap(\.string) ?? []
      let ids = doc.filter { controller.isSeat($0) ? comps[$0] != nil : byId[$0] != nil }
      next[side] = ids.enumerated().map { i, id in
        guard let c = comps[id], controller.isSeat(id) else { return .member(byId[id]!) }
        return .seat(
          LobbySeat(
            id: id, name: controller.seatName(id), level: c.level, shownLevel: kidPitch ? "kid" : c.level,
            side: side, place: i + 1, of: ids.count,
            up: i > 0 ? doc.firstIndex(of: ids[i - 1]) : nil,
            down: i < ids.count - 1 ? doc.firstIndex(of: ids[i + 1]) : nil))
      }
    }
    // the review pictures' people (`reviewLobby`, simulator only), after the sides'
    // own people and before their bots, as if they had joined after the host
    for m in reviewedPeople.reversed() {
      members.append(m)
      guard let side = m.side else { continue }
      let row = next[side, default: []]
      let at = row.lastIndex { if case .member = $0 { true } else { false } }.map { $0 + 1 } ?? 0
      next[side, default: []].insert(.member(m), at: at)
    }
    roster = next
    computerRow = SeatWords.computerRow(
      emptySide: roster.values.contains { $0.isEmpty }, anySeat: anySeat)
    let card = controller.optionRows(scene: options["scene"] ?? "day")
    let rows = card?["rows"] ?? (try? controller.optionRows())
    newerRows = controller.newerRows(pitch.document, scene: options["scene"] ?? "day", hidden: Self.hiddenRows)
    optionRows = SoloOptions.ordered(
      ((try? JSONDecoder().decode([MatchOption].self, from: Data((rows?.raw.text ?? "[]").utf8))) ?? []).filter {
        !Self.hiddenRows.contains($0.id)
      }.map { $0.id == "computer" ? MatchOption(id: $0.id, label: $0.label, choices: SeatWords.withoutKid($0.choices)) : $0 })
    // a game mode has its own options and none of Kubb's
    lobbyGame = LobbyGame(pitch.plays, engine: controller.lobbyEngine())
    if let game = lobbyGame {
      let picked = l["variantOptions"]
      optionRows = game.rows
      options = game.values(in: picked)
      modeLine = game.line(in: picked)
      newerRows = []
      computerRow = nil
    } else {
      modeLine = ""
    }
    let lineup = try controller.pitchCall(
      "lineup", [("doc", .raw(pitch.document)), ("members", pitch.membersJSON)])
    fillers = isRace ? (lineup["players"].map(PitchClient.lanes) ?? []).compactMap { lane, racer in
      guard racer["cpu"]?.bool == true else { return nil }
      return LobbyFiller(id: lane, name: racer["name"]?.string ?? "", level: racer["level"]?.string ?? options["level"] ?? "club")
    } : []
    // Which engine the next match would run on: the host and every player (watchers
    // do not count). A version is never shown unless it stops play.
    let chosen = try controller.roomEngine()
    let previous = engineLine
    if !lineup.isNull, chosen["engine"]?.string == nil {
      engineLine = try blocked(chosen)
    } else {
      engineLine = card?["unavailable"]?.string
    }
    if let previous, previous != engineLine, note == previous { note = "" }
    canStart = isHost && !observing && !lineup.isNull && engineLine == nil
    // the lineup START would refuse (no person plays, a team over six), in the engine's
    // own sentence (`startCheck`'s `text`), before START is pressed
    lineupRefusal = nil
    if !lineup.isNull, let players = lineup["players"] {
      let check = try controller.pitchCall(
        "startCheck",
        [
          ("doc", .raw(pitch.document)), ("players", .raw(players.raw)), ("members", pitch.membersJSON),
          ("host", .string(pitch.you)),
        ])
      if let why = check["why"]?.string, why != "scene", let text = check["text"]?.string { lineupRefusal = text }
    }
    if !reviewedPeople.isEmpty {
      canStart = isHost && !observing && engineLine == nil
      lineupRefusal = nil
    }
    // the host rolls a team name for a side that has come to several players, once, so
    // everyone sees what it will play as (the web's rollTeamNames)
    if isHost, !observing { Task { [weak self] in _ = try? await self?.controller.rollTeamNames() } }
    // and keeps the throw to go's setting in a document that lacks it (the web's keepTogo)
    if pitch.variant == nil, isHost, !observing {
      let kept = Self.keptOptions(defaults)
      Task { [weak self] in _ = try? await self?.controller.keepTogo(kept: kept) }
    }
    // PLAY AGAIN or NEXT GAME pressed by any player (engine 1.13.1): the host starts the
    // next match with the same teams and options, once a match number
    if pitch.variant == nil, isHost, !observing, l["again"]?.bool == true, let n = l["n"]?.int, againFor != n {
      againFor = n
      if canStart, lineupRefusal == nil {
        Task { @MainActor [weak self] in
          guard let self, !self.ended, self.stage == .lobby else { return }
          if let startAgain = self.startAgain {
            startAgain()
          } else {
            _ = try? await self.start(seed: Int.random(in: 1...0x7fffffff), at: MatchClock.start().json)
          }
        }
      }
    }
    if !isHost, members.contains(where: { $0.you && $0.side != nil }) {
      let host = try controller.carried(by: pitch.host)
      try checkVersion(host, key: pitch.host ?? "")
    } else {
      versionCard = nil
      shownVersionKey = nil
    }
  }
  /// The lobby's line for a room with no engine every player carries (VersionWords.lobby).
  /// `missing` names those without the engine most of the room shares and `unknown` those
  /// naming none (an older client).
  private func blocked(_ chosen: JSONNode) throws -> String {
    let ids = ((chosen["missing"]?.items ?? []) + (chosen["unknown"]?.items ?? [])).compactMap(\.string)
    // newer or older than this build's newest, by the newest a member carries
    var newer: [String: Bool] = [:]
    for m in members where !m.you {
      newer[m.id] = card(theirs: try controller.carried(by: m.id).first) == .newer
    }
    return VersionWords.lobby(
      missing: ids, you: pitch.you,
      players: members.filter { !$0.you && ($0.side != nil || $0.host) }.map(\.id),
      host: isHost && !observing,
      isNewer: { newer[$0] ?? false },
      name: { id in members.first { $0.id == id }?.name ?? gameText("Someone") })
  }
  /// A seated player's card when the host carries no engine this build does: newer or
  /// older by the newest each carries.
  private func checkVersion(_ theirs: [String], key: String) throws {
    let identity = key + "/" + theirs.joined(separator: ",")
    guard identity != shownVersionKey else { return }
    shownVersionKey = identity
    if theirs.isEmpty || theirs.contains(where: controller.engines.carries) {
      // a host naming no engine is START's to refuse (startCheck's unknown), as before
      versionCard = theirs.isEmpty ? .older : nil
      return
    }
    versionCard = card(theirs: theirs.first)
  }
  private func card(theirs: String?) -> VersionCard {
    let newer = try? controller.newestCall(
      "compareEngines", [("a", theirs.map(JS.string) ?? .null), ("b", .string(controller.engines.newest.minor))])
    return newer?.int == 1 ? .newer : .older
  }
  // MARK: - The PIN (PROTOCOL.md 4c; the web's src/ui/pin.js)

  /// The host may set or clear the PIN from the lobby: never on a 3.0 pitch, whose PIN is
  /// the record's, fixed when it was made (PROTOCOL.md 4d). A screen offers it only then.
  public var canSetPin: Bool { isHost && !observing && houseLevel == nil && !pitchFixed }

  /// The host sets the pitch's PIN (four digits) or clears it (nil): sent to the pitch,
  /// the digits kept in memory to show here. Never on a house pitch or revision 2.
  @discardableResult public func setPin(_ digits: String?) -> Bool {
    guard canSetPin else { return false }
    guard pitch.setPin(digits) else { return false }
    pinDigits = digits
    changed?()
    return true
  }
  private func closePinGate() {
    pinGate?.close()
    pinGate = nil
  }

  /// The out-of-step card's line (TrustWords, the web's): the host's or a player's.
  public var outOfStepLine: String { TrustWords.line(host: isHost && !observing) }
  /// WAIT on the out-of-step card: the match shown on its last good state, under
  /// "MATCH STUCK.", with nothing sent.
  public private(set) var outOfStepWaiting = false
  public func waitOutOfStep() {
    outOfStepWaiting = true
    try? refreshPitch()
    changed?()
  }
  /// The member whose action was refused, for the host's TAKE OFF <NAME> on the card: a
  /// member on the pitch other than this one; nil otherwise.
  public var outOfStepSender: (id: String, name: String)? {
    guard isHost, !observing, let id = controller.outOfStep?.from, id != pitch.you,
      pitch.members.contains(where: { $0["id"]?.string == id })
    else { return nil }
    return (id, controller.nameOf(id))
  }
  /// The host takes a member off the pitch (revision 2, `kick`).
  public func takeOff(_ id: String) {
    guard isHost, !observing, houseLevel == nil else { return }  // never on a house pitch
    controller.kick(id)
  }
  public func watch() {
    versionCard = nil
    changed?()
  }

  /// The device's name (Settings), as the room knows it. A person has no level to send
  /// (engine 0.13: the pitch takes "club" for a member that names none, and changes
  /// nothing with it).
  public func profile(name: String) throws {
    if name != self.name, controller.names.valid(.player, name).ok {
      // in classic words until the pitch may take a themed one (PitchController.wireName)
      controller.rename(name)
      self.name = name
    }
  }
  /// The person's throw (engine 1.3, `ThrowChoice`), as the room knows it (`me.throw`,
  /// which the lineup gives this member's player entry at START).
  public func profile(throw level: String) {
    guard level != throwLevel, ThrowChoice.choices.contains(where: { $0.id == level }) else { return }
    throwLevel = level
    pitch.setMe([("throw", .string(level))])
    members = members.map { m in
      guard m.you, m.throwLevel != nil else { return m }
      var m = m
      m.throwLevel = level
      return m
    }
    changed?()
  }
  /// READY (the web's pitch.js setReady, its LGuest board): this member's own `me.ready`,
  /// which the pitch merges and relays as it does any field of `me` (PROTOCOL.md "me":
  /// true, or null to take it away). Everyone's lobby shows it on the seat. Nothing waits
  /// on it: the host still starts the game. Only with a seat, in the lobby, and never the
  /// host's.
  public func ready(_ on: Bool) {
    guard stage == .lobby, !observing, !isHost, on != readyMe else { return }
    guard !on || members.contains(where: { $0.you && $0.side != nil }) else { return }
    sendReady(on)
    changed?()
  }
  private func sendReady(_ on: Bool) {
    readySent = on
    readyMe = on
    pitch.setMe([("ready", on ? .bool(true) : .null)])
    members = members.map { m in
      guard m.you else { return m }
      var m = m
      m.ready = on && !m.host
      return m
    }
  }
  /// This member as the pitch lists it.
  private var mine: JSONNode? { pitch.members.first { $0["id"]?.string == pitch.you } }
  /// The host's Sides (the options card's first row): 1, 2, 3 or 6, never fewer than a
  /// side already has.
  public func sides(_ n: Int) async throws {
    guard isHost, !observing, n >= max(players("A").count, players("B").count) else { return }
    if try await controller.setSides(n) {
      try refreshPitch()
      changed?()
    }
  }
  /// The host picks a side's team name in the lobby (its name row).
  public func teamName(_ side: String, _ text: String) async throws {
    try await controller.setTeamName(side, text)
  }

  /// The host's name row for a side's team name ("Team A's name"), once the side has a
  /// generated team name (rolled when it came to several players); nil for everyone
  /// else, who read the name as text, and until then.
  public func teamRow(_ side: String) -> NameRowModel? {
    guard isHost, !observing, let text = teamNames[side], controller.names.valid(.team, text).ok else { return nil }
    if let row = teamRows[side] {
      row.set(text)
      return row
    }
    let row = NameRowModel(names: controller.names, kind: .team, text: text, label: gameText("Team \(side)'s name"))
    row.onChange = { [weak self] t in
      Task { [weak self] in try? await self?.teamName(side, t) }
    }
    teamRows[side] = row
    return row
  }
  @ObservationIgnored private var teamRows: [String: NameRowModel] = [:]
  public func team(_ side: String?) async throws { try await controller.joinTeam(side) }

  /// Where this player sits in the lobby, nil with no place.
  public var seatedOn: String? {
    ["A", "B"].first { players($0).contains { $0.member?.id == pitch.you } }
  }
  /// This player has had their place in a mode's lobby here, or sits out.
  private var hadPlace = false
  private var placing = false
  /// The game last seen in this lobby, once whoever came as host has it playing theirs.
  private var lobbyPlays: PitchGame?
  /// Whoever comes to a mode's game takes a place on the side with fewer, once a visit: after
  /// that where they sit, or whether they sit out, is theirs. Somebody with no place once a
  /// game was played here sits out the next one too. Kubb's seats are taken by a tap. (The
  /// web's `fill` and `followGame`.) `picking`: the host's own pick is on its way.
  public func fillPlace(picking: Bool = false) {
    guard stage == .lobby, pitch.isJoined, !observing, !picking, !moving, !placing else { return }
    let plays = pitch.plays
    if let was = lobbyPlays, was != plays, seatedOn == nil, controller.gamesBegun > 0 { hadPlace = true }
    lobbyPlays = plays
    guard pitch.variant != nil, !hadPlace else { return }
    if seatedOn != nil {
      hadPlace = true
      return
    }
    placing = true
    Task { [weak self] in
      guard let self else { return }
      let took = try? await controller.takePlace(most: seatMax)
      placing = false
      if took == true { hadPlace = true }
    }
  }

  // MARK: - Computer seats, the host's (the web's pitch.js addSeat, seatLevel, moveSeat, removeSeat)

  /// A computer player last in `side`'s throwing order, at Club.
  public func addComputer(_ side: String, level: String = "club") async throws {
    guard isHost, !observing else { return }
    guard let id = try await controller.addComputer(side: side, level: level) else {
      if players(side).count >= seatMax { note = gameText("Team \(side) is full.") }
      return
    }
    try refreshPitch()
    say(controller.seatName(id), .add(side: side, level: level))
  }
  public func seatLevel(_ id: String, _ level: String) async throws {
    guard isHost, !observing else { return }
    let before = controller.seatName(id)
    if try await controller.setComputerLevel(id, level) {
      try refreshPitch()
      let after = controller.seatName(id)
      // a bot named by its level is renamed with it (engine 3.0.3)
      say(after != before && SeatWords.saysBot(after) ? before : after, after != before && SeatWords.saysBot(after) ? .renamed(after) : .level(level))
    }
  }
  /// Up or down the team's order (to the document's place of the row beside it), or
  /// last in the other team's.
  public func moveSeat(_ seat: LobbySeat, _ change: SeatWords.Change) async throws {
    guard isHost, !observing else { return }
    let to: (side: String, index: Int?)
    switch change {
    case .up: to = (seat.side, seat.up)
    case .down: to = (seat.side, seat.down)
    case .across(let side): to = (side, nil)
    default: return
    }
    if to.index == nil, change == .up || change == .down { return }
    if try await controller.moveComputer(seat.id, side: to.side, index: to.index) {
      try refreshPitch()
      say(seat.name, change)
    }
  }
  public func removeSeat(_ seat: LobbySeat) async throws {
    guard isHost, !observing else { return }
    if try await controller.removeComputer(seat.id) {
      try refreshPitch()
      say(seat.name, .remove)
    }
  }
  /// The host's MOVE TO TEAM on a player's sheet (the LobbySheets board): another member
  /// to `side`, through the engine's `joinTeam`.
  public func moveMember(_ id: String, to side: String) async throws {
    guard isHost, !observing else { return }
    let name = members.first { $0.id == id }?.name ?? ""
    let full = players(side).count >= seatMax
    if try await controller.moveMember(id, to: side) {
      try refreshPitch()
      say(name, .across(side))
    } else if full {
      note = gameText("Team \(side) is full.")
      changed?()
    }
  }
  /// The host's Shuffle teams (3.1, the pitch menu; the web's pitch.js `shuffleTeams`):
  /// said once when it took, "Couldn't shuffle. Try again." when the deal could not be
  /// seated.
  public func shuffleTeams() async throws {
    guard isHost, !observing else { return }
    switch try await controller.shuffleTeams() {
    case true?:
      try refreshPitch()
      seatNews = ((seatNews?.count ?? 0) + 1, LobbyWords.shuffled)
      changed?()
    case false?:
      note = LobbyWords.noShuffle
      changed?()
    case nil: break
    }
  }
  /// This member is a room's display (an Apple TV, the pitch display), not a person who
  /// watches: no lobby lists it (`me.screen`, the web's too). Before `connect`.
  public func isScreen() { pitch.setMe([("screen", .bool(true))]) }
  /// Everyone on the pitch with no seat but you (the TV lobby's Watching).
  public var watchers: [PitchMember] { members.filter { $0.side == nil && !$0.you && $0.connected } }
  /// Everyone on the pitch with no seat, you first when you have none (the lobby's
  /// Watching, web 3.1.21).
  public var lobbyWatchers: [PitchMember] {
    members.filter { $0.side == nil && $0.you } + watchers
  }
  private func say(_ name: String, _ change: SeatWords.Change) {
    seatNews = ((seatNews?.count ?? 0) + 1, SeatWords.says(name, change))
    changed?()
  }
  public func option(_ key: String, _ value: String) async throws {
    // engine 3.0: the scene is the pitch's, fixed when it was made (kubb-engine
    // docs/CLIENTS.md 3.0.0); the lobby shows it and sends no change
    if key == "scene", controller.lobbyPitchFixed() { return }
    if let game = lobbyGame {
      guard isHost, !observing, stage == .lobby else { return }
      let picked = try JSONNode.parse(pitch.document)["variantOptions"]
      _ = try await controller.reduce(
        "setOptions", fields: [("options", .object([("variantOptions", game.picking(key, value, in: picked))]))])
      return
    }
    // the host's options are kept for the next pitch they host, as the web keeps them
    if isHost { Self.keep(key, value, in: defaults) }
    // the scene goes with every write (engine 0.14: the pitch holds the surface and the
    // set to the named scene's), so a change of scene brings its own ground
    var sent: [(String, JS)] = [(key, .string(value))]
    if key != "scene", controller.lobbyTakesScene() { sent.append(("scene", .string(options["scene"] ?? "day"))) }
    _ = try await controller.reduce("setOptions", fields: [("options", .object(sent))])
  }
  public func access(open: Bool) async throws {
    // engine 3.0: who can join is the pitch's, fixed when it was made; no setAccess
    guard !controller.lobbyPitchFixed() else { return }
    _ = try await controller.reduce("setAccess", fields: [("open", .bool(open))])
  }
  @discardableResult public func start(seed: Int, at: JSONText) async throws -> Bool {
    note = ""
    if pitch.variant != nil, !Engine.playsModes(try controller.roomEngine()["engine"]?.string) {
      note = engineLine ?? VersionWords.needsNewest
      return false
    }
    if isRace {
      // whoever has a place and is not here gives it up: only the people here race
      for _ in 0..<3 where stage == .lobby && racers.contains(where: { !$0.connected }) {
        let here = members.filter(\.connected).map { JS.string($0.id) }
        _ = try await controller.reduce("pruneTeams", fields: [("present", .array(here))])
        try refreshPitch()
      }
    }
    let started: Bool
    do { started = try await controller.start(seed: seed, at: at) }
    catch let error as PitchError {
      guard let words = RefusalWords.start(error) else { throw error }
      note = words
      return false
    }
    // the host's START is answered `ok`, not `start`: its document event came before the
    // controller held the match, so the pitch is taken up here
    if started, !ended { try refreshPitch() }
    if !started, let refusal = controller.startRefusal {
      // the lineup itself (engine 0.17): the engine's own sentence
      note = refusal
    } else if !started, let mismatch = controller.mismatch {
      let m = try JSONNode.parse(mismatch)
      let ids = (m["differ"]?.items ?? []) + (m["unknown"]?.items ?? [])
      let who = ids.map { id in members.first { $0.id == id.string }?.name ?? gameText("Someone") }
      let chosen = try controller.roomEngine()
      note = chosen["engine"]?.string == nil ? try blocked(chosen) : VersionWords.another(who)
    }
    try seat()
    changed?()
    return started
  }
  /// Back to the lobby with the same teams (the host's new match after a match went out
  /// of step, or a scene this build cannot show).
  public func rematch() async throws {
    guard let n = controller.matchNumber else { return }
    _ = try await controller.reduce("backToLobby", fields: [("n", .int(n))])
  }
  /// The winner card's PLAY AGAIN or NEXT GAME (`again`), or LOBBY, any player's since
  /// engine 1.13.1 (the web's pitch.js `rematch`): back to the lobby with the same teams
  /// and the side this device's own engine saw win, counted in a series; `again` asks the
  /// host to start the next match at once (`startAgain`).
  public func playAgain(_ again: Bool) async throws {
    guard !observing, let n = controller.matchNumber else { return }
    var fields: [(String, JS)] = [("n", .int(n))]
    if !pitch.plays.isMany, let win = winSide { fields.append(("win", .string(win))) }
    if again { fields.append(("again", .bool(true))) }
    _ = try await controller.reduce("backToLobby", fields: fields)
  }
  /// The side that won the match on screen ("A" or "B"), or nil.
  private var winSide: String? {
    guard board.need?.kind == "over", let s = board.need?.winner?.winner, s == "A" || s == "B" else { return nil }
    return s
  }

  /// A best-of series' standing (engine 1.13.1 `seriesOf`): nil on a pitch of one game at
  /// a time. `win` counts the match on screen's result as if recorded (the winner card's).
  public struct Series: Equatable {
    public let of, need, played, game: Int
    public let wins: [String: Int]
    public let winner: String?, first: String?
  }
  public func series(win: String? = nil) -> Series? {
    var args: [(String, JS)] = [("doc", .raw(pitch.document))]
    if let win { args.append(("win", .string(win))) }
    guard let sr = try? controller.pitchCall("seriesOf", args), sr.kind == .object,
      let of = sr["of"]?.int, let game = sr["game"]?.int
    else { return nil }
    return Series(
      of: of, need: sr["need"]?.int ?? (of + 1) / 2, played: sr["played"]?.int ?? 0, game: game,
      wins: ["A": sr["wins"]?["A"]?.int ?? 0, "B": sr["wins"]?["B"]?.int ?? 0],
      winner: sr["winner"]?.string, first: sr["first"]?.string)
  }
  /// A side's name in the match on screen: the winner's as the engine gives it, a side of
  /// one under its player's name, the computer's side by its level ("Club Bot", the
  /// 2.1.2 Words board), else the team name (the web's `sideName`).
  /// `shown` false: the engine's own name ("Computer"), as a kept game holds it and
  /// `Names.teamPasses` judges it (Codex on #212).
  /// The host's name now, a match running or not.
  var hostName: String? { pitch.host.map(controller.nameOf) }
  /// A race's people by their lanes, in order.
  var racing: [(lane: String, id: String)] {
    guard let players = controller.match?["players"] else { return [] }
    return PitchClient.lanes(of: players).compactMap { lane, racer in
      racer["cpu"]?.bool == true ? nil : racer["id"]?.string.map { (lane, $0) }
    }
  }
  /// The lanes whose people are not connected now. (`members` is the lobby's, and stands
  /// still while a match runs.)
  var awayLanes: Set<String> {
    let here = Set(pitch.members.filter { $0["connected"]?.bool == true }.compactMap { $0["id"]?.string })
    return Set(racing.filter { !here.contains($0.id) }.map(\.lane))
  }
  private func matchSideName(_ side: String, shown: Bool = true) -> String {
    if let w = board.need?.winner, w.winner == side {
      return shown ? SeatWords.seatLabel(SeatWords.shown(w.winnerName, level: faceBotLevel)) : w.winnerName
    }
    let m = controller.match
    let ps = m?["players"]?[side]?.items ?? []
    if ps.count == 1, let id = ps[0]["id"]?.string {
      return controller.isSeat(id) ? controller.seatName(id) : controller.nameOf(id)
    }
    if m?["cpu"]?.string == side { return shown ? SeatWords.botName(faceBotLevel) : Names.computer }
    return controller.teamNameOf(side)
  }
  /// A side's name as the match keeps it, for Your online games (`OnlineGames`): the
  /// engine's names, never the "Club Bot" shown on screen, which history's name check
  /// would refuse.
  /// Whether my account's card is on this pitch: a mode's game goes on an account only by it,
  /// so without one there are no chips to wait for (the web's `playedHere`).
  var carded: Bool {
    MemberCard.of(pitch.members.first { $0["id"]?.string == pitch.you }) != nil
  }

  public func sideName(_ side: String) -> String { matchSideName(side, shown: false) }
  /// A side's name as the match's screen shows it: "Club Bot" for the bot.
  public func shownName(_ side: String) -> String { matchSideName(side) }
  /// "Us" or "Them" where several play on a side and this device plays: the web's sideLook. Nil
  /// for a side of one, which goes by its player's name, and for whoever only watches.
  func sideWord(_ side: String) -> String? {
    several(side).map { $0 ? SeatWords.us : SeatWords.them }
  }
  /// The same side in a sentence: "Your side wins", never "Us wins".
  func sideSaid(_ side: String) -> String? {
    several(side).map { $0 ? SeatWords.yourSide : SeatWords.otherSide }
  }
  /// Whose throw it is, where several play on the side at bat (the web's baseball/hud.ts).
  func batter(_ side: String, need: MatchNeed?) -> String? {
    guard several(side) != nil, let name = need?.setup?.thrower?.name, !name.isEmpty else { return nil }
    return SeatWords.seatLabel(name)
  }
  /// Whether a side of more than one player is mine; nil for any other side.
  private func several(_ side: String) -> Bool? {
    guard !observing, let mine = controller.playingSide, (controller.match?["players"]?[side]?.items.count ?? 0) > 1 else { return nil }
    return side == mine
  }
  /// The face beside a side's name: its first player's, or the bot's.
  func sideFace(_ side: String) -> PitchFace? {
    let m = controller.match
    if let id = m?["players"]?[side]?.items.first?["id"]?.string { return faceOf(id) }
    return m?["cpu"]?.string == side ? .bot(level: options["computer"] ?? "club") : nil
  }
  /// The wall clock in ms, for callers with no pitch at hand; a pitch reads its own `clock`.
  public static func now() -> Int { Int(Date().timeIntervalSince1970 * 1000) }
  /// The time it reads and waits on: the system's, or a test's (`KitClock`).
  public let clock: any KitClock
  private func clock(_ now: Int) {
    do {
      if pitch.isHost, !observing, isOpen || openKey != nil {
        let listing = try controller.pitchCall(
          "openListing",
          [
            ("doc", .raw(pitch.document)), ("members", pitch.membersJSON),
            ("over", .bool(board.need?.kind == "over" && stage == .match)),
          ]
        )
        // the pitch counts players and watchers itself: only seats and state go
        let info =
          listing.isNull
          ? JSONText.null
          : JS.object([
            ("seats", .raw(listing["seats"]?.raw ?? JSONText("12"))),
            ("state", .raw(listing["state"]?.raw ?? JSONText(#""waiting""#))),
          ]).json
        if info != openKey || now - openAt >= 300_000 {
          if pitch.list(info) {
            openKey = info == .null ? nil : info
            openAt = now
          }
        }
      }
      if let banner = watchHandoff {
        // it stands where the verdict does: it waits for that to go, as a cue does
        if board.playing || now >= banner.until { watchHandoff = nil }
        else if board.result != nil { watchHandoff = HandoffBanner(handoff: banner.handoff, until: now + HandoffBanner.ms) }
      }
      watchersFrame()
      emotes.frame(now: now)
    } catch { fail(error) }
  }

  // MARK: Watchers

  /// It is this device's throw and it may aim now (the web's `aiming`).
  public var aiming: Bool {
    stage == .match && !observing && board.need?.kind == "throw" && board.need?.cpu != true
      && board.acceptsInput && !board.playing && !board.raiseShowing && !writing
  }

  /// Who watches the match (web 3.2.22, `src/ui/watchers-row.js`; Jamie, 2026-12-19: "make
  /// sure that the players can see that there is an observer watching and they should see
  /// the observers icon, and be able to tap that icon to see their player card"): the
  /// connected observers, the newest last, each with their card's face (a guest's mark).
  /// Kept each frame while it changes; empty away from a match. A room's display is nobody.
  public private(set) var matchWatchers: [PitchWatcher] = []
  func watchersNow() -> [PitchWatcher] {
    guard stage == .match else { return [] }
    return pitch.members.compactMap { m in
      guard m["role"]?.string == "observer", m["connected"]?.bool == true, m["me"]?["screen"]?.bool != true,
        let id = m["id"]?.string else { return nil }
      let card = pitch.speaksCards ? MemberCard.of(m) : nil
      let face: PitchFace = card.map { $0.king.isEmpty ? .guest : .card(king: $0.king) } ?? .guest
      return PitchWatcher(id: id, name: controller.nameOf(id), face: face, card: card, you: id == pitch.you)
    }
  }

  /// A watcher (an observer). This device's own when it watches.
  func isWatcher(_ id: String?) -> Bool {
    guard let id else { return false }
    if id == pitch.you { return observing }
    return pitch.members.contains { $0["id"]?.string == id && $0["role"]?.string == "observer" }
  }

  // MARK: RESIGN on a shared pitch (the web's menu and game.js `resign`)

  /// Asked for here while others' actions still play: in after them (the web's `resignNext`).
  private var resignNext: (n: Int, side: String)?
  /// How long a resigned throw to go has stood unfinished, on this device's clock.

  /// RESIGN is for a player in the match, never for one watching or sitting out.
  public var offersResign: Bool {
    stage == .match && !observing && controller.playingSide != nil && board.need.map { $0.kind != "over" } ?? false
  }
  /// Asked for already, and waiting for the side's turn.
  public var resigning: Bool { resignNext != nil || board.need?.resignPending != nil }

  public func resign() throws {
    guard offersResign, !resigning, let n = controller.matchNumber, let side = controller.playingSide else { return }
    resignNext = (n, side)
    try resignWaiting()
    try seat()
  }

  /// The resignation goes in once nothing waits here, unless the match ended first.
  func resignWaiting() throws {
    guard let next = resignNext else { return }
    guard stage == .match, controller.matchNumber == next.n, controller.playingSide == next.side,
      (try? JSONNode.parse(controller.need)["kind"]?.string) != "over" else {
      resignNext = nil
      return
    }
    guard !boardBusy, queue.isEmpty, !writing, controller.mayResign else { return }
    resignNext = nil
    try controller.resign(at: board.stamp())
  }

  private var resignLine: String { controller.resignLine(asked: resignNext?.side) }

  /// A resignation the pitch did not take is said for a moment, or RESIGN looks as if it did
  /// nothing (the web's `resignNoteUntil`).
  private var resignNoteUntil = 0
  static let resignNoteMs = 4000
  private func sayResignRefused() {
    resignNoteUntil = clock.ms + Self.resignNoteMs
    Task { [weak self, clock] in
      self?.seatAgain()
      do { try await clock.sleep(for: .milliseconds(Self.resignNoteMs)) } catch { return }
      self?.seatAgain()
    }
  }
  private func seatAgain() {
    guard !ended else { return }
    do { try seat() } catch {}
    changed?()
  }

  /// Each frame and each clock tick: the watchers' row kept (changed only when it
  /// changes: a view reads it).
  func watchersFrame() {
    let w = watchersNow()
    if matchWatchers != w { matchWatchers = w }
  }

  /// (internal for the tests, which hand it actions as the controller would)
  func present(_ event: PitchController.Presentation) throws {
    switch event {
    case .restore(let m): try restore(m)
    case .apply(let action, let m):
      let now = clock.ms
      let isThrow = (try? JSONNode.parse(action))?["type"]?.string == "throw"
      let hold = isThrow ? aims.holdFor(ts: controller.remoteTs, now: now) : 0
      queue.append((action, m, now + hold))
      if board.raiseShowing { board.actionsWaiting = queue.count }
      try drain()
    }
  }
  private func restore(_ m: JSONNode) throws {
    guard let snap = m["snap"]?.string else { throw PitchError("snapshot") }
    // the pitch's state replaces whatever the board was computing (engine 1.7.0)
    board.dropFlight()
    // The board plays the match on its own engine; one this build does not carry (a
    // spectator's try, as on the web) is shown on the newest.
    let theirs = Engine.majorMinor(m["engine"]?.string)
    try board.useEngine(minor: controller.engines.carries(theirs) ? theirs : nil)
    // a snapshot someone else sent: through restore's strict door, refused before the
    // board changes when its names are not all the game's (a spectator's try of a match
    // on an engine this build lacks comes here unchecked by the controller)
    guard
      let view: ViewOutput = try? board.read(
        "restore", Names.checkedRestore(snap, strict: true))
    else {
      let refusal = SceneUnavailable.inSnapshot(snap, on: board.engine)
      stage = refusal.map { .sceneUnavailable($0.message) } ?? .namesRefused
      boardRefused = (m["n"]?.int ?? -1, stage)
      return
    }
    boardRefused = nil
    board.resetPresentation()
    board.need = view.need
    try board.adopt(view)
    displayedMatch = m["n"]?.int
    displayedSeq = m["seq"]?.int ?? 0
    displayControl = nil
    queue.removeAll()
    board.trail = ReportTrail(snapshot: snap)
  }
  private func seat() throws {
    if let lanes = controller.lanes {
      board.acceptsInput = lanes.side != nil && pitch.status == .open && !suspended && !ended && !lanes.ended && !controller.inFlight
      displayedSeq = lanes.sequence
      if lanes.generation != displayedRace, !controller.inFlight {
        displayedRace = lanes.generation
        board.resetPresentation()
        if lanes.n != nil {
          let view: ViewOutput = try board.read("view")
          board.need = view.need
          try board.adopt(view)
        }
      }
      return
    }
    let current =
      stage == .match && controller.state == .match && pitch.status == .open && !suspended && !ended
    // what a watched raise allows comes from one place (RaiseWatch, docs/ONLINE.md "A
    // watched raise online"; `Seat.decide`)
    let watch = board.raiseWatch
    let seat = Seat.decide(
      current: current, writing: writing, queueEmpty: queue.isEmpty, starting: controller.starting,
      caughtUpSeq: displayedSeq == controller.sequence, mayAct: controller.mayAct, watch: watch)
    let caughtUp = seat.caughtUp
    let wasActing = board.acceptsInput
    board.acceptsInput = seat.acceptsInput
    if seat.dropUnsentRaise { board.dropUnsentRaise() }
    if wasActing && !board.acceptsInput {
      board.resetContact()
    }
    let control = current ? controller.control : JSONText(#"{"sides":[],"cpu":false}"#)
    // (engine 1.7.0) the control changes only between throws: never while one is computed
    // A throw taken over from a player who went away: a host's control names both sides all
    // along, so its text does not change, yet the engine must hear it to leave the dial that
    // player showed for this device's own (4.1.1), and the board still holds theirs.
    let takenOver = !wasActing && board.acceptsInput && board.need?.kind == "throw" && shownAim != nil
    if board.need != nil, control != .null, control != displayControl || takenOver, !board.inFlight {
      if board.need?.cpu == true, !boardBusy,
        (try JSONNode.parse(control))["cpu"]?.bool == true
      {
        _ = try board.engine.call("restore", json: board.engine.call("snapshot"))
      }
      _ = try board.engine.call("setControl", json: control.text)
      displayControl = control
      // the throw to go's need names the baton this device throws from the control
      // (engine 1.4.0, `controlFor`): a stand-in given a team-mate's baton throws it now
      if board.need?.kind == "togo" || takenOver { try board.controlChanged() }
      if takenOver { shownAim = nil }
    }
    // a kubb Baseball asks for is put down on a screen of its own, which only whoever may
    // place it has: the position came before the turn did, so the board is drawn again
    if wasActing != board.acceptsInput, board.placeAsked != nil, !board.inFlight { try board.controlChanged() }
    board.runsComputer = caughtUp && (try? JSONNode.parse(control)["cpu"]?.bool) == true
    // with no side in the match this board watches (the watcher's view and free camera)
    board.watching = stage == .match && (observing || controller.playingSide == nil)
    let gone = current ? resignLine : ""
    awayLine = gone.isEmpty && current ? controller.awayLine : gone
    if gone.isEmpty, current, clock.ms < resignNoteUntil, board.need?.kind != "over" {
      awayLine = gameText("That didn't work. Try again.").uppercased()
    }
    if awayLine.isEmpty, current, pitch.variant == nil { awayLine = watchLine() }
    if current {
      (turnLabel, turnMine) = (controller.actorDescription, controller.mayAct)
      // (3.0, web #403) the face of whoever the turn line names, and the throw owner's
      turnFace = actorFace()
      ownerFace = actorFace(owner: true)
    }
    // Someone else's turn: its card becomes a banner, so the dial shows under it.
    if seat.banner, let c = board.handoff ?? board.cue {
      watchHandoff = HandoffBanner(handoff: c, until: clock.ms + HandoffBanner.ms)
      board.dismissHandoff()
    }
  }
  /// "The match is under way: you are watching…", in the away line's place for a while.
  func watchLine() -> String {
    #if os(tvOS)
      return ""  // a television only ever watches
    #else
      guard stage == .match, controller.playingSide == nil, board.need?.kind != "over",
        let n = controller.matchNumber
      else { return "" }
      if watchNote?.n != n {
        watchNote = (n, clock.ms + Self.watchNoteMs)
        Task { [weak self, clock] in
          do { try await clock.sleep(for: .milliseconds(Self.watchNoteMs)) } catch { return }
          guard let self, !self.ended else { return }
          do { try self.seat() } catch {}
          self.changed?()
        }
      }
      guard clock.ms < watchNote!.until else { return "" }
      return observing
        ? gameText("YOU ARE WATCHING THIS MATCH.")
        : gameText("THE MATCH IS UNDER WAY: YOU ARE WATCHING. PICK A SIDE FOR THE NEXT ONE.")
    #endif
  }
  private static let watchNoteMs = 7000
  private func drain() throws {
    while !board.playing && !board.saying && board.raiseWatch.appliesIncoming, let first = queue.first {
      let wait = first.2 - clock.ms
      // a throw waits for its aim to play out, but not for a watcher behind (more than this
      // one waiting): it catches up (`catchingUp`, the web's pitch.js drain)
      let behind = queue.count > 1 && stage == .match && board.watching
      if wait > 0 && !behind {
        if holding == nil {
          holding = Task { [weak self, clock] in
            do { try await clock.sleep(for: .milliseconds(wait)) } catch { return }
            guard let self, !self.ended else { return }
            self.holding = nil
            do { try self.drain() } catch { self.fail(error) }
            do { try self.seat() } catch {}
            self.changed?()
          }
        }
        return
      }
      let (action, m, _) = queue.removeFirst()
      board.actionsWaiting = queue.count
      // (engine 1.7.0) a throw is computed a slice a frame and played as it is: the hash is
      // compared and the action kept once it is complete, and the queue waits behind it
      var stop = false
      try applyIncoming(action) { [weak self] ok in
        guard let self else { return }
        if !ok || self.displayedHash != m["hash"]?.string {
          self.displayCorrections += 1
          if let latest = self.controller.match { try self.restore(latest) } else { try self.restore(m) }
          stop = true
          return
        }
        self.displayedSeq = m["seq"]?.int ?? 0
        self.track(action)
      }
      if stop { return }
    }
  }
  /// Another member's action on the board, sliced where the board's engine slices (a throw
  /// then plays from the release while it is computed); `then` once it is complete, with
  /// whether the board took it.
  private func applyIncoming(_ action: JSONText, then: @escaping @MainActor (Bool) throws -> Void) throws {
    guard board.slices else { return try then((try? applyOnBoard(action)) != nil) }
    let raised = board.raiseEnd(of: action)
    let text: String
    do {
      text = try board.engine.call("apply", json: Engine.slicing(#"{"a":\#(action.text)}"#, ms: board.sliceBudgetMs))
    } catch { return try then(false) }
    guard (try? JSONNode.parse(text))?["inFlight"]?.bool == true else {
      return try then((try? landOnBoard(action, text, raised: raised)) != nil)
    }
    board.dismissHandoff()
    try board.startFlight(
      .apply(done: { [weak self] text in
        guard let self else { return }
        try then((try? self.landOnBoard(action, text, raised: raised)) != nil)
      }), shows: true)
  }
  private func applyOnBoard(_ action: JSONText) throws {
    // a raise of the kubb on the screen is watched tipping up (AutoRaise.swift), at the
    // sender's pace, before the next action is drawn
    let raised = board.raiseEnd(of: action)
    try landOnBoard(action, board.engine.call("apply", json: action.text), raised: raised)
  }
  /// The board's answer to `action` (`apply`'s, whole or the sliced job's complete one) shown.
  private func landOnBoard(_ action: JSONText, _ text: String, raised: Int?) throws {
    struct Applied: Decodable { let ok: Bool, why: String?, recording: Recording? }
    let out = try JSONDecoder().decode(Applied.self, from: Data(text.utf8))
    refusedWhy = out.ok ? nil : out.why
    guard out.ok else { throw PitchError("refused") }
    board.dismissHandoff()
    if let recording = out.recording {
      try board.beginPlayback(recording)
    } else if board.need?.kind == "raise", let node = try? JSONNode.parse(action.text), node["type"]?.string == "raise" {
      // each action already waiting behind it makes it run faster (RaisePace.catchUp)
      board.actionsWaiting = queue.count
      try board.watchRaise(end: raised, choice: node["choice"]?.int, which: node["which"]?.int)
    } else {
      try board.adopt(board.read("view"))
    }
  }
  private func track(_ action: JSONText) {
    board.trail.append(action, snapshot: (try? board.engine.call("snapshot")) ?? board.trail.now)
  }
  /// Why this board's engine refused the last action made here (its `why`: a code, for
  /// the caller to say in its own words); nil when it took it.
  public private(set) var refusedWhy: String?
  /// Scripted seats use the same release/placement submission as a gesture.
  public func act(_ action: JSONText) throws {
    refusedWhy = nil
    guard board.acceptsInput, !board.playing, !board.raiseWatch.blocksInput else { throw PitchError("not-acting") }
    try applyOnBoard(action)
    try submit(action)
  }
  /// The line dropped after this device's throw was released and before it was computed. The
  /// board has played it, so the controller takes it and the pitch gets it on the next join
  /// (nothing can be released while the board takes no input).
  private var droppedMidThrow: Bool { pitch.status == .reconnecting && !suspended && !ended }
  private func submit(_ action: JSONText) throws {
    let cpu = board.need?.cpu == true && board.runsComputer
    guard board.acceptsInput || cpu || droppedMidThrow, !writing, let n = displayedMatch else {
      throw PitchError("not-acting")
    }
    if PitchController.isTogo(action) { return try submitTogo(action) }
    writing = true
    released = !cpu
    track(action)
    let base = displayedSeq
    displayedSeq += 1
    board.acceptsInput = false
    board.runsComputer = false
    // in the controller's hands now, never behind a task: it is applied and in the pitch
    // client's outbox before any `finishFlights` returns, so the app going to the background
    // with the throw just computed still sends it (on the reconnect if not before)
    let landed: (Result<Bool, Error>) -> Void = { [weak self] result in
      // the screen follows on the next turn of the main queue, as it always did
      Task { @MainActor [weak self] in self?.submitted(result) }
    }
    guard controller.matchNumber == n && controller.sequence == base else { return landed(.success(false)) }
    controller.submit(action, computer: cpu, done: landed)
  }
  /// The pitch took this member's action, or did not: the board follows.
  private func submitted(_ result: Result<Bool, Error>) {
    writing = false
    guard !ended else { return }
    if suspended {
      // away already: a throw not taken still comes off the board, which has played it
      if case .success(true) = result {} else if let latest = controller.match { try? restore(latest) }
      return
    }
    switch result {
    case .success(let ok):
      if !ok, let latest = controller.match { try? restore(latest) }
      try? seat()
    case .failure:
      if let latest = controller.match { try? restore(latest) }
      try? seat()
      note = gameText("That didn't work. Try again.")
    }
    changed?()
  }
  /// A baton to go, or its miss: it has no place in the order and both teams throw at once, so the board goes back to the pitch's state and is shown the baton once the
  /// controller has it in order (PitchController.take), after a peer's that came first.
  ///
  /// The board is put back on the next turn of the main queue (it is mid-frame here), and
  /// the baton handed to the controller then. A baton still waiting for that turn when the
  /// app leaves the screen is handed over at once by `finishFlights`, so it is in the pitch
  /// client's outbox before the pitch closes, as a throw is.
  private func submitTogo(_ action: JSONText) throws {
    guard board.acceptsInput || droppedMidThrow, !writing, let n = displayedMatch else { throw PitchError("not-acting") }
    writing = true
    board.acceptsInput = false
    togoWaiting = { [weak self] in
      guard let self else { return }
      guard controller.matchNumber == n else {
        writing = false
        return
      }
      if let head = controller.match { try restore(head) }
      controller.submit(action) { [weak self] result in
        Task { @MainActor [weak self] in self?.submittedTogo(result) }
      }
    }
    Task { [weak self] in self?.sendWaitingTogo() }
  }
  /// The pitch's count to the throw to go on this device's clock; nil where the pitch plays no
  /// match, and with no time in it while the pitch has given none.
  private func togoClock(_ now: TimeInterval) -> TogoCount.Clock? {
    guard controller.served else { return nil }
    guard let c = controller.togoCount else { return TogoCount.Clock() }
    let mine = controller.togoIn ? controller.playingSide.map { [$0] } ?? [] : []
    return TogoCount.Clock(round: c.round, at: c.at.map { now + Double($0 - c.now) / 1000 }, held: c.held + mine)
  }
  /// The baton to go waiting for its turn of the main queue, handed to the controller now.
  private func sendWaitingTogo() {
    guard let send = togoWaiting else { return }
    togoWaiting = nil
    do { try send() } catch { submittedTogo(.failure(error)) }
  }
  private func submittedTogo(_ result: Result<Bool, Error>) {
    writing = false
    guard !ended && !suspended else { return }
    if case .success(true) = result {} else if let latest = controller.match { try? restore(latest) }
    try? seat()
    changed?()
  }
  public func skip() throws {
    try board.skipPlayback()
    try drain()
    try seat()
    changed?()
  }
  /// A tap during a watched raise (another member's, or this device's automatic one): the
  /// rest of it at once, then the actions waiting behind it are drawn and the seat
  /// updated, as SKIP does for a throw's playback (Codex on PR #46).
  public func skipRaise() throws {
    try board.skipRaise()
    try drain()
    try seat()
    changed?()
  }

  @discardableResult public func applyStroke(
    _ phase: PitchSession.StrokePhase, offset: CGPoint, time: Double, contact: UInt64
  ) throws -> Bool {
    guard board.isMeterContact(contact) else { return false }
    return try withReleaseAim { try board.applyStroke(phase, offset: offset, time: time, contact: contact) }
  }

  @discardableResult public func applyHand(_ hand: HandThrow.Hand, contact: UInt64) throws -> Bool {
    guard board.dial.timing != nil, board.isMeterContact(contact) else { return false }
    return try withReleaseAim { try board.applyHand(hand, contact: contact) }
  }

  @discardableResult public func applyTimedThrow(back: Double, stop: Double, contact: UInt64) throws -> Bool {
    guard board.isMeterContact(contact) else { return false }
    return try withReleaseAim { try board.applyTimedThrow(back: back, stop: stop, contact: contact) }
  }

  @discardableResult public func applyDirectStroke(_ stroke: DirectStroke.Delivery, contact: UInt64) throws -> Bool {
    guard board.isMeterContact(contact) else { return false }
    return try withReleaseAim { try board.applyDirectStroke(stroke, contact: contact) }
  }

  private func withReleaseAim(_ apply: () throws -> Bool) throws -> Bool {
    let aim = stage == .match && !writing && board.need?.kind != "togo"
      ? JSONText(try board.engine.call("aimState")) : nil
    let thrown = try apply()
    if thrown, let aim { try controller.castAim(aim, final: true, now: clock.ms) }
    return thrown
  }

  /// A watcher (an observer, or a member with no side) with others' actions waiting
  /// behind the throw playing skips it, until it is within one throw of live, then plays
  /// at full length again: players skip and move on, and a watcher who played every throw
  /// through fell turns behind (Jamie, 2026-12-19: "I was on turn 12 and the players were
  /// on turn 14"). The web's game.js `catchingUp`. A throw still being computed is skipped
  /// once its recording is there, so its slices stay a frame each. Behind, it skips the
  /// rest after the throw (`skipPlayback` goes straight on) and the raises it would watch
  /// too, another member's and the engine's own after a throw, and takes the next action
  /// without waiting for its aim to play out (`drain`): a watcher who skipped only the
  /// throws still fell behind players who skip everything (web 3.2.23, throwingwood-web
  /// #552). The last action, with nothing behind it, plays at full length with its rest
  /// and raises. Players are never hurried; their watched raises run faster for each
  /// action waiting (`actionsWaiting`, the web's lift.js `catchUp`).
  var catchingUp: Bool { stage == .match && board.watching && !queue.isEmpty }
  private func catchUp() throws {
    if board.raiseShowing { board.actionsWaiting = queue.count }
    guard catchingUp else { return }
    if board.playback != nil, !board.playbackLocal, !board.inFlight { try board.skipPlayback() }
    if board.raiseShowing { try board.finishRaiseShows() }
  }

  /// The board is drawing something the queue waits behind: a throw's playback or a
  /// watched raise.
  private var boardBusy: Bool { board.playing || board.saying || board.raiseWatch != .none }
  @discardableResult public func tick(_ dt: Double) throws -> Bool {
    // a race is made again on the board's own engine: the board waits for it
    if controller.lanes != nil, controller.inFlight {
      controller.pump(budgetMs: Engine.coveredBudgetMs)
      emotes.frame(now: clock.ms)
      return true
    }
    // this member's aim as it stands before the frame: a release in this frame sends it
    // a baton to go is blind (engine 1.4.0): its aim is never cast
    let blind = board.need?.kind == "togo"
    let aim = stage == .match && board.canAim && !writing && !blind ? JSONText(try board.engine.call("aimState")) : nil
    released = false
    // one budget a frame for the throws in flight (engine 1.7.0): the pitch's engine first,
    // the board's the rest of it
    // a job of the pitch's engine that ends in this slice is shown by `jobEnded`
    let spent = controller.pump(budgetMs: arriving ? Engine.coveredBudgetMs : nil)
    try catchUp()
    let drew = try board.tick(dt, budgetMs: board.sliceBudgetMs - spent)
    // the queue drains whenever the board is free and the last frame left it busy or
    // actions wait: from the state, not from catching the moment it ended in this
    // frame, so a playback or a watched raise ended anywhere else (a tap's skip, a resync
    // adopting a snapshot) still lets the waiting actions through on the next frame
    if !boardBusy && (wasBusy || !queue.isEmpty) {
      try drain()
      try seat()
    }
    wasBusy = boardBusy
    try resignWaiting()
    let now = clock.ms
    watchersFrame()
    emotes.frame(now: now)
    if let aim {
      if released {
        // the release's aim goes at once and unthinned (`all`), before the act (the web's
        // AimSender flush), so watchers see the swing finish
        try controller.castAim(aim, final: true, now: now)
      } else if !writing {
        // this member's aim, at most 15 a second while it changes
        try controller.castAim(aim, now: now)
      }
    }
    // a job in flight asks for the next frame: the board draws nothing new meanwhile, and
    // with nothing drawn the app's display link pauses, leaving the job one slice per
    // presence tick (200 ms), a minute and more for a rebuild (QA, 2026-12-02)
    return try showRemoteAim(now: now) || drew || controller.inFlight
  }

  /// Someone else's aim as it stood `AimBuffer.delay` ms ago on the pitch's clock,
  /// moved smoothly between their casts. Only while this board waits on their throw.
  private func showRemoteAim(now: Int) throws -> Bool {
    // a throw held for its aim (`AimBuffer.holdFor`) lets the swing play out first
    let waiting = queue.first.map { $0.2 > now } ?? true
    // nor while a raise is watched (Codex on PR #46): its engine is at the next throw
    // already, and an aim shown then would take the raise view's camera mid-raise; the
    // newest aim is sampled again on the first frame after it, so the watcher is not behind
    guard stage == .match, !board.acceptsInput, !board.playing, !board.saying, board.raiseWatch.drawsRemoteAim, waiting,
      board.need?.kind != "togo",
      let aim = aims.sample(now: now), aim != shownAim,
      let output: AimOutput = try? board.read("showAim", aim.text)
    else { return false }
    shownAim = aim
    board.aim(output.aim, camera: output.camera)
    if let dial = output.dial { board.dial = dial }
    shownAims += 1
    return true
  }
  // A terminal join or replacement must survive a background/foreground cycle.
  // Only a fresh entry from Home can make another attempt with this identity.
  private func finish(_ reason: Stage) {
    ended = true
    closePinGate()
    timeout?.cancel()
    stage = reason
    board.acceptsInput = false
    board.runsComputer = false
    controller.close()
  }
  /// An observer at a pitch nobody has used: "No game here" (the pitch refused it
  /// `no-pitch` and kept nothing).
  private func noGame() {
    ended = true
    closePinGate()
    timeout?.cancel()
    stage = .noGame
    board.acceptsInput = false
    board.runsComputer = false
    board.watching = false
    controller.close()
  }
  /// A link to a pitch with nobody on it that this device did not make: off it at once
  /// (`leave`, so it keeps no member), then the API's replay says whether it is a
  /// shared match against the computer (sealed, shown from its replay) or not there.
  /// The review pictures' PIN (the app's PIN_REVIEW=host, simulator only): the host's
  /// row as if the pitch had taken these digits, whatever revision the local server
  /// speaks. Nothing is sent.
  public func reviewPin(_ digits: String) {
    guard PinWords.isPin(digits) else { return }
    pinReviewed = true
    pinDigits = digits
    pinOn = true
    changed?()
  }
  private var pinReviewed = false
  /// The review pictures' lobby (the TV's TV_REVIEW=lobby, simulator only): people on the
  /// teams as if they had joined, with their cards where they have one, so a picture
  /// shows kings without a signed card from a local pitch server. Nothing is sent, and
  /// the pitch's own members stay as they are.
  public func reviewLobby(_ people: [PitchMember], name: String? = nil, tag: String? = nil) {
    reviewedPeople = people
    reviewedName = name
    reviewedTag = tag
    try? refreshPitch()
    changed?()
  }
  private var reviewedPeople: [PitchMember] = []
  /// The review pictures' players are not the pitch's members: their faces are their own cards'.
  private func reviewedFace(_ id: String) -> PitchFace? {
    reviewedPeople.first { $0.id == id }?.card.map { .card(king: $0.king) }
  }
  private var reviewedName: String?
  private var reviewedTag: String?
  /// The review pictures' games (the app's GAMES_REVIEW, simulator only), shown as if
  /// the api had sent them.
  public func reviewGames(_ lines: [GameLine]) {
    gamesReviewed = true
    gamesLook?.cancel()
    games = lines
    changed?()
  }

  /// The pitch's games from the api (the web's `lookForReplay`, `lookAgainForResults`):
  /// as the lobby shows, then again every 5 s while a game's result is being verified
  /// (`winner` nil, counting for nobody), at most 12 times for the newest game.
  /// Review pictures' games stand; the api is not asked (simulator only).
  private var gamesReviewed = false

  private func lookForGames() {
    guard let api, !gamesReviewed else { return }
    gamesLook?.cancel()
    let code = link.code
    let names = controller.names
    gamesLook = Task { [weak self] in
      guard let raw = try? await api.games(pitch: code) else { return }
      guard let self, !Task.isCancelled, !self.ended else { return }
      let lines = PitchGames.checked(raw) { names.teamPasses($0, players: 1) }
      self.games = lines
      self.changed?()
      let latest = lines.map(\.n).max() ?? 0
      if latest != self.gamesLatest {
        self.gamesLatest = latest
        self.gamesLooks = 0
      }
      guard lines.contains(where: { $0.winner == nil }), self.gamesLooks < PitchGames.resultLooks else {
        if !lines.contains(where: { $0.winner == nil }) { self.gamesLooks = 0 }
        return
      }
      self.gamesLooks += 1
      try? await self.clock.sleep(for: PitchGames.resultLook)
      guard !Task.isCancelled, self.stage == .lobby else { return }
      self.lookForGames()
    }
  }

  private func gone() {
    ended = true
    closePinGate()
    timeout?.cancel()
    stage = .connecting
    board.acceptsInput = false
    board.runsComputer = false
    let controller = controller
    let api = api
    let code = link.code
    Task { [weak self] in
      if controller.pitch.isJoined { await controller.pitch.leave() }
      controller.close()
      let kept = try? await api?.replay(pitch: code)
      guard let self else { return }
      self.sealedReplay = kept?.sealed == true ? kept : nil
      self.stage = self.sealedReplay != nil ? .sealed : .notFound
      self.changed?()
    }
  }
  private func fail(_ error: Error) {
    note = String(describing: error)
    stage = .unreachable
    board.acceptsInput = false
    board.runsComputer = false
    changed?()
  }
}

/// Someone else's turn starting, as a banner over the pitch while this device watches
/// (`OnlinePitch.watchHandoff`): the handoff card's words, gone after `ms`.
public struct HandoffBanner {
  public static let ms = 2500
  public let handoff: MatchNeed.Handoff
  public let until: Int
}

/// The seat's decision from what it knows (OnlinePitch.seat): whether the board is caught
/// up with the pitch, whether this device may act on it, whether a scheduled raise of its
/// own must be dropped before it is applied, and whether another's hand-off may show as a
/// banner. A watched raise's part comes from RaiseWatch (docs/ONLINE.md "A watched raise
/// online").
struct Seat: Equatable {
  let caughtUp, acceptsInput, dropUnsentRaise, banner: Bool

  static func decide(
    current: Bool, writing: Bool, queueEmpty: Bool, starting: Bool, caughtUpSeq: Bool, mayAct: Bool,
    watch: RaiseWatch
  ) -> Seat {
    let caughtUp = current && !writing && queueEmpty && !starting && caughtUpSeq && watch.seatMayAct
    let accepts = caughtUp && mayAct
    return Seat(
      caughtUp: caughtUp, acceptsInput: accepts,
      dropUnsentRaise: watch.holdsUnsentAction && !accepts,
      banner: caughtUp && watch.showsBanner && !mayAct)
  }
}

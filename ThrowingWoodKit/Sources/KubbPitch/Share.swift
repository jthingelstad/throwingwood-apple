import Foundation
import KubbEngine

// Sharing a match against the computer (the web's docs/CHECKS.md "Sharing a match against
// the computer", backend/api/API.md "share", and its src/net/share.js, which this follows
// line for line): the name the share card allows, the `share` message made with the
// engine's own calls, what can be known before sending, and the card's states as a pure
// reducer. The card is the app's ShareCard.swift; once a code comes back the link card
// takes over for it.
//
// What goes: the match's first snapshot and every action since, as the engine renames
// them (`renameStart`: side A takes the name typed on the card, so the name typed for
// the match never leaves the phone), the winner and the number of throws, the engine's
// version and `client: "ios"` (checked by the server, then dropped: never stored, as the
// web's "web" is not). No hashes, no member id, no device name, no clock of the phone's.
// The match's own start, with the day and time it began, is part of the first snapshot.

/// The server's ceilings and this side's wait (the web's SHARE_LIMITS).
public enum ShareLimits {
  /// The whole message, as ASCII JSON.
  public static let bytes = 256 * 1024
  public static let actions = 1000
  public static let startBytes = 16 * 1024
  /// The server plays the match before answering: up to 20 s, and 30 s after the last part.
  public static let wait: Duration = .seconds(45)
}

/// The share card's words, the same on the web and the iPhone (the web's docs/CHECKS.md
/// "The share card" is the contract; `SHARE_WORDS` in its src/net/share.js). Since web
/// 3.0.24 nothing makes a reel, so the words say what a share gives: a link.
public enum ShareWords {
  public static var title: String { gameText("Share this match") }
  public static var about: String {
    gameText("Sharing sends this match to throwingwood.com, where it gets its own link. Anyone with the link can watch the replay for 28 days and see the result for a year.")
  }
  public static var label: String { gameText("Name on the replay") }
  public static var sides: String {
    gameText("Your side is shown by this name. The other side is the bot. Nothing else about you is sent.")
  }
  /// Under a signed-in player's name (the web's fromProfile, #402).
  public static var fromProfile: String { gameText("From your profile.") }
  /// A typed profile name on an engine before 3.0.1, which takes no typed name: the shared
  /// match carries the engine's made name for it (the web's madeForProfile).
  public static var madeForProfile: String { gameText("Shared matches use names the game makes, so your profile name shows as this one.") }
  public static var when: String { gameText("The score sheet shows the day and time the match was played.") }
  public static var share: String { gameText("GET THE LINK") }
  public static var notNow: String { gameText("NOT NOW") }
  public static var checking: String { gameText("CHECKING THE MATCH") }
  public static var checkingText: String { gameText("This takes a few seconds.") }
  public static var link: String { gameText("The link:") }
  public static var failed: String { gameText("This match could not be shared.") }
  public static var notThisTime: String { gameText("This match could not be shared. Not this time.") }
  public static var offline: String { gameText("No connection.") }
  public static var tryAgain: String { gameText("TRY AGAIN") }
  public static var back: String { gameText("BACK") }
  /// Why the name will not do (`ShareName.Problem`): the web's SHARE_WORDS.name.
  public static func name(_ p: ShareName.Problem) -> String {
    switch p {
    case .pick: gameText("Pick a name for your side.")
    }
  }
  /// The line for each why the server (or this side) refuses with.
  public static func why(_ w: ShareWhy) -> String {
    switch w {
    case .name: gameText("Pick a name for your side.")
    case .engine: gameText("This match was played on another version of the game, so it cannot be shared.")
    case .doesNotReplay: gameText("This match did not pass the check, so it cannot be shared.")
    case .busy: gameText("Sharing is busy right now. Try again later.")
    case .tooLong: gameText("This match is too long to share.")
    case .unavailable: gameText("Matches cannot be shared right now.")
    case .tooMany: gameText("Too many matches shared at once. Try again later.")
    }
  }
  /// `https://play.throwingwood.com/p/`, the game's host (the web's EMBED_ORIGIN).
  public static let url = PitchEndpoints.linkPrefix
}

/// A refusal: the server's `why` codes, and the error `too-many`. Anything this build
/// does not know is `unavailable` (the web's `known`).
public enum ShareWhy: String, Equatable, Sendable, CaseIterable {
  /// The server's names check refused the shared name (a name the game did not make).
  case name
  case engine
  case doesNotReplay = "does-not-replay"
  case busy
  case tooLong = "too-long"
  case unavailable
  case tooMany = "too-many"

  public init(code: String?) { self = code.flatMap(ShareWhy.init(rawValue:)) ?? .unavailable }

  /// Refusals this phone cannot change: the card says them again when opened again.
  /// The rest (busy, unavailable, too-many) start over the next time it is opened.
  public var final: Bool { self == .engine || self == .doesNotReplay || self == .tooLong }
}

/// The name on a shared match, as the server's check takes it (the web's nameProblem and
/// nameFromMatch; backend/reels/check.mjs sidesOf): a generated player name, or one of
/// the engine's defaults. The card offers only the name row, so an honest phone never
/// sends another.
public enum ShareName {
  public enum Problem: String, Equatable, Sendable { case pick }

  /// Nil when it may go on the shared match, else why not: a generated name or a default, or (engine
  /// 3.0.1 on) the signed-in player's own typed name, `profile`, in the engine's shape,
  /// which the share check takes when the api vouches it is the sharer's (the web's
  /// nameProblem, #402).
  @MainActor public static func problem(_ name: String, names: Names, profile: String? = nil) -> Problem? {
    if names.passes(.player, name) { return nil }
    guard name == profile else { return .pick }
    let t = names.typed(.player, name)
    return t.ok && t.text == name ? nil : .pick
  }

  /// The name a signed-in player's shared match carries (the web's profileShareName): the profile's
  /// when it is one the game makes or a typed name in the engine's shape; on an older engine
  /// the engine's made name for it (`typed`: the stand-in, not the profile's own). Nil with
  /// no profile, or when no made name can be found (the guest's row then).
  @MainActor public static func profile(_ profile: String?, names: Names) -> (name: String, typed: Bool)? {
    guard let profile, !profile.isEmpty else { return nil }
    if names.passes(.player, profile) { return (profile, false) }
    let own = names.typed(.player, profile)
    if own.ok && own.text == profile { return (profile, false) }
    let made = names.classic(.player, profile)
    return made != profile && names.passes(.player, made) ? (made, true) : nil
  }

  /// What the name row starts with: the name the match was played under when it is a
  /// generated name, else `fallback` (the device's name now).
  @MainActor public static func fromMatch(start: String, names: Names, fallback: String) -> String {
    let n = (try? JSONNode.parse(start))?["opts"]?["teams"]?["A"]?["name"]?.string
    return names.valid(.player, n).ok ? n! : fallback
  }
}

/// A finished match of the person (side A) against the computer (side B), as this phone
/// keeps it: the first snapshot, every action since and the hash after each, the winner,
/// the engine it was played on, and the last snapshot when it is at hand.
public struct ShareSource: Sendable {
  public let engine: String
  public let start: String
  public let actions: [JSONText]
  public let hashes: [String]
  public let winner: String
  public let now: String?
  public init(
    engine: String, start: String, actions: [JSONText], hashes: [String] = [], winner: String,
    now: String? = nil
  ) {
    self.engine = engine
    self.start = start
    self.actions = actions
    self.hashes = hashes
    self.winner = winner
    self.now = now
  }

  /// Whether this may be shared at all (the web's `shareable`): side B alone is the
  /// computer, and there is at least one action.
  public var shareable: Bool {
    guard !actions.isEmpty, let cpu = (try? JSONNode.parse(start))?["opts"]?["cpu"] else {
      return false
    }
    if cpu.string == "B" { return true }
    return cpu.kind == .array && cpu.items.count == 1 && cpu.items[0].string == "B"
  }
}

/// The `share` message, or why it cannot go (known here, nothing sent).
public enum ShareMade: Equatable, Sendable {
  case message(JSONText, bytes: Int)
  case refused(ShareWhy)
}

public enum ShareMessage {
  static func majorMinor(_ v: String) -> String { v.split(separator: ".").prefix(2).joined(separator: ".") }

  /// A value the engine wrote, written again as the web writes it (JSON.stringify's
  /// numbers: the engine's Lua writes `-3.4353675656080334e-05` where JavaScript writes
  /// `-0.000034353675656080334`). The server reads both as the same value; this keeps
  /// the message byte for byte the web's.
  static func js(_ n: JSONNode) -> JS {
    switch n.kind {
    case .null: return .null
    case .bool: return .bool(n.bool ?? false)
    case .number: return .number(n.double ?? 0)
    case .string: return .string(n.string ?? "")
    case .array: return .array(n.items.map(js))
    case .object: return .object(n.members.map { ($0.key, js($0.value)) })
    }
  }

  /// The `share` message for a finished match, renamed by the engine, or a refusal when
  /// it is plainly past what the server keeps (the web's shareMessage). The engine drops
  /// a finished document's log past its LOG_BUDGET, and such a match has no replay: the
  /// log as the document would hold it (each action with the hash after it) and the last
  /// snapshot are both in that document, so when they alone pass the budget the match is
  /// too long. Short of that the server decides (13.4).
  ///
  /// `engine` makes the rename; the message names the engine the match was played on.
  /// A match played on another major.minor than this engine's is refused here (the
  /// server would say the same of a version it does not carry, and this engine's rename
  /// is not that version's).
  public static func make(engine: Engine, source: ShareSource, name: String, id: Int = 1) throws
    -> ShareMade
  {
    guard majorMinor(source.engine) == majorMinor(engine.engineVersion) else {
      return .refused(.engine)
    }
    let args = JS.object([
      ("start", .string(source.start)),
      ("names", .object([("A", .string(name))])),
      ("log", .array(source.actions.map { JS.object([("a", .raw($0))]) })),
    ])
    // the engine renames only a start its own options make (a forged one is refused here)
    guard let renamed = try? engine.call("renameStart", json: args.ascii) else { return .refused(.doesNotReplay) }
    let out = try JSONNode.parse(renamed)
    guard let start = out["start"]?.string else { throw PitchError("bad-rename") }
    let log = out["log"]?.kind == .array ? out["log"]!.items : []
    // The match as it would go, judged whole by the engine (`names.check({ replay })`):
    // a start holding a name or a line the game did not make anywhere (a typed name from
    // before generated names that the rename did not reach, or a forged file) is never
    // sent: "This match did not pass the check, so it cannot be shared."
    let replay = JS.object([("start", .string(start)), ("log", .array(log.map(js)))])
    let checked = try JSONNode.parse(engine.call("names.check", json: JS.object([("replay", replay)]).ascii))
    guard checked["allowed"]?.bool == true else { return .refused(.doesNotReplay) }
    let throwCount = log.filter { $0["a"]?["type"]?.string == "throw" }.count
    let g = JS.object([
      ("client", .string(ApiNames.client)),
      ("engine", .string(source.engine)),
      ("start", .string(start)),
      ("log", .array(log.map(js))),
      ("end", .object([("winner", .string(source.winner)), ("throws", .int(throwCount))])),
    ])
    let message = JS.object([("t", .string("share")), ("id", .int(id)), ("g", g)])
    let text = message.ascii
    let bytes = text.utf8.count
    if bytes > ShareLimits.bytes || log.count > ShareLimits.actions
      || start.utf8.count > ShareLimits.startBytes
    {
      return .refused(.tooLong)
    }
    let budget = try JSONNode.parse(engine.call("pitch.constants"))["value"]?["LOG_BUDGET"]?.int
    let kept =
      JS.array(
        log.enumerated().map { i, e in
          JS.object([
            ("a", e["a"].map(js) ?? .null),
            ("h", .string(i < source.hashes.count ? source.hashes[i] : "")),
          ])
        }
      ).ascii.utf8.count + JS.string(source.now ?? "").ascii.utf8.count
    // a margin for the name's length in the last snapshot, which is the one picked
    if let budget, kept - 4096 > budget { return .refused(.tooLong) }
    return .message(JSONText(text), bytes: bytes)
  }
}

/// What the server said to a `share` (13.2): a code, or none and why.
public struct ShareReply: Equatable, Sendable {
  public let code: String?
  public let v: Int?
  public let why: String?
  /// The shared game's tag (3.0), whose page is then its link; nil when none came.
  public let tag: String?
  public init(code: String?, v: Int?, why: String?, tag: String? = nil) {
    self.code = code
    self.v = v
    self.why = why
    self.tag = tag
  }

  /// One answer from `POST share`: `{ code, v, why? }` (a refusal is thrown by the
  /// call, its `error` the code the card's reducer takes).
  public static func read(_ reply: JSONNode) -> ShareReply {
    let code = reply["code"]?.string
    return ShareReply(
      code: code?.isEmpty == false ? code : nil, v: reply["v"]?.int, why: reply["why"]?.string,
      tag: Tags.read(reply["tag"]?.string))
  }
}

// ---------- the card's states ----------
//
// idle      the name card (GET THE LINK, NOT NOW)
// sending   CHECKING THE MATCH, the slow bar
// shared    a code: the link card takes over
// refused   a why, no TRY AGAIN; final ones stay, the others start over when opened
// error     no connection (TRY AGAIN as often as pressed) or the server could not keep
//           it (TRY AGAIN once)
// failed    the second such failure: "Not this time"

public struct ShareState: Equatable, Sendable {
  public enum Phase: String, Equatable, Sendable { case idle, sending, shared, refused, error, failed }
  public enum ErrorKind: String, Equatable, Sendable { case offline, failed }
  public enum Event: Equatable, Sendable {
    /// GET THE LINK, or TRY AGAIN.
    case send
    /// What `shared` said.
    case answer(ShareReply)
    /// What went wrong asking: the error's code (`too-many`, `too-big`, `bad-message`,
    /// `failed`; `timeout`, `closed`, `unavailable` for no connection).
    case error(String)
    /// Known here, nothing sent.
    case refuse(ShareWhy)
    /// The card opened again.
    case open
  }

  public private(set) var phase = Phase.idle
  public private(set) var code: String?
  /// The shared game's tag (3.0), whose page is its link; nil when none came.
  public private(set) var tag: String?
  public private(set) var v: Int?
  public private(set) var why: ShareWhy?
  public private(set) var error: ErrorKind?
  public private(set) var retried = 0
  public init() {}

  public func step(_ e: Event) -> ShareState {
    var s = self
    switch e {
    case .open:
      // the card opened again: a refusal that may pass later starts over
      if phase == .refused, let why, !why.final {
        s.phase = .idle
        s.why = nil
      }
    case .send:
      if phase == .idle {
        s.phase = .sending
        s.why = nil
      } else if phase == .error {
        if error == .failed, retried >= 1 {
          s.phase = .failed
        } else {
          if error == .failed { s.retried += 1 }
          s.phase = .sending
          s.error = nil
        }
      }
    case .refuse(let why):
      guard phase == .idle || phase == .sending else { return self }
      s.phase = .refused
      s.why = why
    case .answer(let a):
      guard phase == .sending else { return self }
      if let code = a.code {
        s.phase = .shared
        s.code = code
        s.tag = a.tag
        s.v = a.v
        s.why = nil
      } else {
        s.phase = .refused
        s.why = ShareWhy(code: a.why)
      }
    case .error(let code):
      guard phase == .sending else { return self }
      switch code {
      case "too-many": s.phase = .refused; s.why = .tooMany
      case "too-big": s.phase = .refused; s.why = .tooLong
      case "bad-message": s.phase = .refused; s.why = .doesNotReplay
      case "timeout", "closed", "unavailable": s.phase = .error; s.error = .offline
      default:
        if retried >= 1 {
          s.phase = .failed
        } else {
          s.phase = .error
          s.error = .failed
        }
      }
    }
    return s
  }

  /// What the card shows for a state (the web's shareView).
  public struct View: Equatable, Sendable {
    public var phase: Phase
    public var line = ""
    public var text = ""
    public var bar = false
    public var retry = false
    public var form = false
    public var code: String?
  }

  public var view: View {
    var v = View(phase: phase, code: code)
    switch phase {
    case .idle: v.form = true
    case .sending:
      v.line = ShareWords.checking
      v.text = ShareWords.checkingText
      v.bar = true
    case .refused: v.text = ShareWords.why(why ?? .unavailable)
    case .failed: v.text = ShareWords.notThisTime
    case .error:
      v.text = error == .offline ? ShareWords.offline : ShareWords.failed
      v.retry = true
    case .shared: break
    }
    return v
  }
}

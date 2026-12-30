import Foundation
import KubbEngine

/// One pitch on the pitch server (the web's backend/pitch-server/PROTOCOL.md): the
/// socket, the join and resume, the lobby's compare-and-set writes, START, the action
/// outbox and casts. All state and callbacks live on the main actor; the Lua engine never
/// crosses actors and this type knows no Kubb (the controller does).
@MainActor public final class PitchClient {
  public enum Status: String, Sendable { case connecting, open, reconnecting, closed, replaced }
  public enum Event: Sendable {
    case status(Status)
    /// `joined` (after every connect) or `state` (after a `resync`): the whole pitch.
    /// The frame is `lastJoin`.
    case state
    case members, host
    case left(String)
    case document(v: Int, doc: JSONText, mine: Bool)
    /// Every other frame, in order: `start`, `act`, `ok`, `refused`, `cast`, `error`,
    /// `pong`, `bye`. Frames that move `s` arrive here only in order: one past a gap is
    /// held back and a `resync` sent instead.
    case message(JSONNode)
    /// Revision 3 (PROTOCOL.md 4c): whether the pitch has a PIN changed (a `pin` frame,
    /// or `joined` / `state` saying otherwise), and the member who set it when a frame
    /// said so. A new PIN in place of an old one is told too, `on` true again.
    case pin(on: Bool, by: String?)
    /// Revision 3 (PROTOCOL.md 4c): the join was refused for the pitch's PIN; no member
    /// was made. The screen asks for it and calls `joinWithPin`.
    case pinAsk(PinAsk)
  }
  /// The join refusals that end the client (the web's pitch-client.js FINAL). `bad-key`
  /// (revision 2) is final the second time: the first takes a new member id once.
  /// `update` (2026-12-01, PROTOCOL.md section 12 item 12): the pitch takes a newer
  /// revision than this build speaks; never joined again ("Update to play online").
  static let final: Set<String> = [
    "full", "no-pitch", "bad-member", "bad-role", "already-joined", "bad-message", "bad-key", "update", "faded",
    "elsewhere",
  ]
  /// The protocol revision this client speaks (PROTOCOL.md section 3a): every `join` says it.
  public static let revision = 2
  /// The revision that carries player cards (PROTOCOL.md section 3b; the 2.1 apps).
  public static let revisionCards = 3
  /// Speak revision 3 (2.1, while /versions.json's `social.pitches` is on): every `join`
  /// says `rev: 3`, and a player's join shows `card` when there is one. Off, every join
  /// is the 2.0 app's revision 2, byte for byte.
  public var speaksCards = false
  /// Revision 3, PROTOCOL.md §4e. The server returns a seat to its
  /// account on a different device and can assign a different member ID.
  /// Nil for Kubb. On a pitch that plays anything (`playsAny`) it is what the document says
  /// is played now, and moves with it.
  public private(set) var variant: String?
  /// This app follows the pitch to any game its host picks (PROTOCOL.md section 4f): it
  /// joins as `variant: "any"`, and nobody goes to another pitch for another game.
  public let playsAny: Bool
  /// The match in hand is played by the pitch itself (PROTOCOL.md section 5c), nil for one
  /// its apps play between them.
  public private(set) var served: ServedMatch?
  /// What this pitch plays: Kubb 99 only once its document says so.
  public var plays: PitchGame {
    (try? JSONNode.parse(document)).flatMap { PitchGame(of: $0) }.flatMap { $0.variant == variant ? $0 : nil }
      ?? PitchGame(variant) ?? .kubb
  }
  public nonisolated static let modeScenes = ["baseball": "ballpark", "power": "forge", "speed": "speedway"]
  /// The signed-in player's card token for the next join (`CardKeeper.current`), or nil
  /// to join as a guest. Read on every join, never waited on.
  public var card: (@MainActor () -> String?)?
  /// `joined.card` (revision 3): whether the card shown was taken, and why not
  /// (`expired`, `invalid`, `name`, `off`). Nil when the join showed none.
  public private(set) var cardStatus: (taken: Bool, why: String?)?
  /// Told after each `joined` whose join showed a card (PROTOCOL.md section 12 item 16:
  /// on `expired`, ask for a new card and `rejoin()`).
  public var onCard: (@MainActor (_ taken: Bool, _ why: String?) -> Void)?
  /// The revision the pitch answered on the last `joined` (2 or 3).
  public private(set) var joinedRevision = 2
  /// Immutable pitch creation time for exact payment lookup. Older servers omit it.
  public private(set) var paymentMade: Int?
  /// (3.0) Emotes are shown on this device (the switch, or the account's preview): a
  /// revision 3 join says `emotes: 1`, and only then is the connection sent `emote` frames
  /// (PROTOCOL.md section 5 "emote"). Read on every join; nil is off.
  public var emotes: (@MainActor () -> Bool)?
  /// Only join with moves when this surface can route an incoming destination.
  public var moves = false
  /// The pitch has a PIN (revision 3, PROTOCOL.md 4c: `joined` / `state`'s `pin: true`
  /// and the `pin` frames). Always false on revision 2.
  public private(set) var pinOn = false
  /// The PIN this player typed at the gate, carried on every revision 3 join while it is
  /// held. Memory only: never stored, logged or shown.
  private var pin: String?
  /// Joins with a PIN on this socket (past three, a new socket: the pitch's join burst).
  private var pinJoins = 0
  /// The last refusal for the PIN, until a join is taken (the gate's state).
  public private(set) var pinAsked: PinAsk?
  /// A join refused `faded` (3.0, PROTOCOL.md 4d): the pitch's name and scene, for the
  /// card that says so. Nil otherwise.
  public private(set) var faded: (name: String?, scene: String?)?

  /// The PIN of a pitch this player made (3.0, PROTOCOL.md 4d "The PIN is the record's":
  /// the maker's own client carries it like anyone new), carried from the first join.
  /// Memory only. Nothing on revision 2.
  public func carryPin(_ digits: String?) {
    guard speaksCards, let digits, PinWords.isPin(digits) else { return }
    pin = digits
  }
  /// A member id the pitch takes: 8 to 40 of `A-Z a-z 0-9 _ -`.
  nonisolated public static func validMember(_ id: String) -> Bool {
    id.range(of: "^[A-Za-z0-9_-]{8,40}$", options: .regularExpression) != nil
  }
  /// A code made since revision 2 is 12 characters or more: a pitch this device never
  /// joined under its device-wide id, so it gets a member id of its own (section 3a).
  nonisolated public static func ownMemberPitch(_ code: String) -> Bool { code.count >= 12 }

  public struct Timing: Sendable {
    /// Reconnect backoff (the web's pitch-client.js tune): the first retry at a random
    /// wait under `firstRetry`, then `retry` doubling to `retryMax`, each ±25% at random.
    public var firstRetry: Duration = .milliseconds(300)
    public var retry: Duration = .seconds(1)
    public var retryMax: Duration = .seconds(10)
    /// A join, a `set` or a `start` not answered by then counts the socket as gone.
    public var answer: Duration = .seconds(10)
    /// A full `joined` or `state` whose log the pitch could not send now (`match.log:
    /// null`, its budget): asked again this long after (the web's logRetryMs).
    public var logRetry: Duration = .seconds(5)
    /// The keep-alive: the literal `ping` (answered by the runtime, the pitch stays
    /// asleep) this long after the last frame, and the socket counted gone when nothing
    /// comes back within `pong`.
    public var ping: Duration = .seconds(20)
    public var pong: Duration = .seconds(10)
    /// Each backoff wait after the first, ± this share at random (the web's retryJitter).
    public var retryJitter = 0.25
    /// So long after a change of host, or after joining, the host before may still have
    /// acted as host (the web's hostLateMs).
    public var hostLate: Duration = .seconds(10)
    /// Told "too many messages": what is out unanswered goes again.
    public var rateRetry: Duration = .seconds(1)
    public init() {}
  }
  public typealias Reducer = @MainActor (JSONText) throws -> JSONText?
  public typealias Factory = @MainActor (URLRequest) -> any PitchTransport
  /// Where the controller's match stands: what a join asks to resume from (PROTOCOL.md
  /// section 7). Nil when it holds no match.
  public typealias Cursor = @MainActor () -> (n: Int, seq: Int)?

  public let code: String
  /// This member's id on the pitch: its own for a pitch of a 12 character code or more,
  /// else the device's (or the watcher's); a new one once after `bad-key`.
  public private(set) var you: String
  /// The key the pitch minted for this member (revision 2), shown on every join; nil for
  /// a member an older build made, or before the first join. Never logged or shown.
  private var key: String?
  /// The key, inside this module only: the maker's proof is made from it (PitchPlaces).
  var memberKey: String? { key }
  /// Where this member is kept per pitch (nil: for this client's life only).
  private let identities: (any PitchIdentityStore)?
  /// A refused key has been given up for a new member id once.
  private var renewed = false
  /// The host took this member off the pitch (`error replaced` with `why: "kicked"`, or a
  /// close 4001 `kicked`): the client ends, and never joins again.
  public private(set) var kicked = false
  /// Another device of the account is the one in use (server 42, PROTOCOL.md section 5
  /// "release"): a player's join refused `elsewhere`, or a joined player told so and
  /// stopped for good (the pitch closes it 4003). A watcher is never stopped for it.
  public private(set) var elsewhere = false
  /// The pitch takes a newer protocol revision than this build (`error update` on the
  /// join, or a close 4003 `update`): the client ends, never reconnects, and the screen
  /// says "Update to play online" (PROTOCOL.md section 12 item 12).
  public private(set) var needsUpdate = false
  /// A house copy that would have made this player wait sent it on (2.1, PROTOCOL.md
  /// section 4b "Nobody waits": `{ t: "house", go }`, answered only to a revision 3
  /// join): the next copy's code. Nothing was joined; the client has closed, and the
  /// screen opens `go` with the same name and shows nothing for the move.
  public private(set) var houseGo: String?
  /// The match's start and log as the pitch sent them after the last full `joined` or
  /// `state` (revision 2, PROTOCOL.md section 7a), for the engine's `rebuild`; nil when
  /// none came (a resume, a pitch before revision 2, or one still on its way).
  public private(set) var lastLog: MatchLog?
  /// The last full `joined` or `state` said its log could not be sent now
  /// (`match.log: null`): a `resync` goes again after `Timing.logRetry`.
  public private(set) var logWaiting = false
  private var logPages: (n: Int, of: Int, pages: [JSONNode])?
  private var logTimer: Task<Void, Never>?
  /// Joined as an observer: never writes, acts, hosts or casts.
  public let observing: Bool
  public private(set) var status: Status = .closed
  public private(set) var host: String? {
    didSet { if host != oldValue { hostAt = clock.ms } }
  }
  /// When the host last changed, or this member last joined (`clock.ms`).
  private var hostAt = 0
  /// Whether the host before this one may still have acted as host (`Timing.hostLate`).
  var hostIsNew: Bool { .milliseconds(clock.ms - hostAt) < timing.hostLate }
  public private(set) var members: [JSONNode] = []
  public private(set) var version = 0
  public private(set) var document = JSONText.null
  public private(set) var by: String?
  public private(set) var limits: JSONNode?
  /// The last `joined` or `state` frame: its `match` is the controller's to read.
  public private(set) var lastJoin: JSONNode?
  /// The pitch sequence this client holds (PROTOCOL.md section 2).
  public private(set) var s = 0
  /// Resyncs sent for a gap in `s` (tests).
  public private(set) var gaps = 0
  /// Frames this client could not read (not JSON, or nested past `JSONNode.parseFrame`'s
  /// depth): each is dropped; `unreadableLimit` of them end the client, never a loop.
  public private(set) var unreadable = 0
  static let unreadableLimit = 3
  /// Why the client ended itself for good, when it did: a second `bad-key`, `bad-message`,
  /// or unreadable frames. The screen does not reconnect after one (review finding 10).
  public private(set) var finalError: PitchError?
  static let endsForGood: Set<String> = ["bad-key", "bad-message", "unreadable"]
  public var isHost: Bool { host == you }
  public var isJoined: Bool { joined }
  public var membersJSON: JS { .array(members.map { .raw($0.raw) }) }
  public var cursor: Cursor?

  private let url: URL
  private let appVersion: String
  private let factory: Factory
  private let create: Bool
  /// Each timer takes the value as it starts. Settable inside the module so a test can
  /// shorten one.
  var timing: Timing
  /// The time it waits on: the system's, or a test's (`KitClock`).
  let clock: any KitClock
  private var me: [(String, JS)]
  private var observers: [UUID: @MainActor (Event) -> Void] = [:]
  private var observerOrder: [UUID] = []
  private var socket: (any PitchTransport)?
  private var generation = 0
  private var stopped = true
  private var joinedOnce = false
  private var joined = false
  private var resyncing = false
  private var attempt = 0
  /// When this connection joined.
  private var joinedAt = 0
  /// Off the pitch as soon as what was thrown is there (`leave`).
  private var leaving = false
  private var sequence = 0
  private var reader: Task<Void, Never>?
  private var retry: Task<Void, Never>?
  private var pinger: Task<Void, Never>?
  private var joinTimer: Task<Void, Never>?
  private var afterJoin: [CheckedContinuation<Void, Error>] = []
  private var updateTail: Task<Void, Never>?
  private var sendTail: Task<Void, Never>?

  private struct Wait {
    let base: Int
    let doc: JSONText
    let answer: CheckedContinuation<Bool, Error>
    let timer: Task<Void, Never>
    /// A start's match.
    var n: Int?
    var lost = false
  }
  private var sets: [String: Wait] = [:]
  private var starts: [String: Wait] = [:]
  private var moving: [String: Wait] = [:]
  /// Who `whoStays` was told of, by its id.
  private var staying: [String: [String]] = [:]
  /// Actions sent and not yet answered, in order, by id. Each is sent again, as it was,
  /// after a reconnect: the pitch answers one it already has `ok` with `dup: true`.
  public private(set) var outbox: [PendingAct] = []
  private var rateTimer: Task<Void, Never>?
  /// The device this member plays from, its `c` on the join and every action (web
  /// f6aaa1c7, PROTOCOL.md: kept for the pitch's counts, never in a frame).
  public let device: AppleDevice

  public init(
    url: URL, pitch: String, appVersion: String, me: [(String, JS)] = [],
    store: any MemberIDStore = DeviceMemberIDStore(), observing: Bool = false,
    create: Bool = false, baseball: Bool = false, variant: String? = nil, playsAny: Bool = false, timing: Timing = Timing(), identities: (any PitchIdentityStore)? = nil,
    device: AppleDevice = .current, clock: any KitClock = SystemClock(),
    factory: @escaping Factory = { WebSocketTransport(request: $0) }
  ) throws {
    guard pitch.range(of: "^[2-9a-hjkmnp-z]{8,24}$", options: .regularExpression) != nil else {
      throw PitchError("bad-pitch")
    }
    self.url = url
    code = pitch
    self.device = device
    self.appVersion = appVersion
    self.factory = factory
    self.timing = timing
    self.clock = clock
    self.observing = observing
    self.create = create
    self.variant = variant ?? (baseball ? "baseball" : nil)
    self.playsAny = playsAny
    self.me = me
    self.identities = identities
    if let kept = identities?.load(pitch: pitch, observing: observing), Self.validMember(kept.member) {
      // this pitch's own member, and its key, as the last join here kept them
      you = kept.member
      key = kept.key
    } else if Self.ownMemberPitch(pitch) {
      you = Self.randomID(16)
    } else if let id = store.load(), Self.validMember(id) {
      // a shorter code may be one this device joined before revision 2, under its id
      you = id
    } else {
      you = Self.randomID(16)
      store.save(you)
    }
  }

  static func randomID(_ count: Int) -> String {
    let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"
    return String((0..<count).map { _ in alphabet.randomElement()! })
  }

  /// Observers are told in the order they were added (the controller first, then the
  /// screen), so the screen always sees what the controller has already taken in.
  @discardableResult public func observe(_ fn: @escaping @MainActor (Event) -> Void) -> UUID {
    let id = UUID()
    observers[id] = fn
    observerOrder.append(id)
    return id
  }
  public func removeObserver(_ id: UUID) {
    observers[id] = nil
    observerOrder.removeAll { $0 == id }
  }
  private func emit(_ event: Event) {
    for id in observerOrder { observers[id]?(event) }
  }
  private func setStatus(_ next: Status) {
    if status != next {
      status = next
      // an error report's breadcrumb and connection (ErrorCrumbs)
      ErrorCrumbs.shared.add("net", next.rawValue)
      emit(.status(next))
    }
  }

  /// A new card for a mode's pitch that refused the one shown, or none (`renewCard`).
  public enum CardRenewed: Sendable {
    case card
    /// The api did not answer: asked for again after the backoff.
    case later
    /// Another device of the account is the one in use.
    case elsewhere
    /// There is no card to have (signed out).
    case none
  }
  /// Asked when a mode's pitch refuses a join for its card, as a pitch server before 71 does
  /// (PROTOCOL.md section 4e), then joined again. Without it such a refusal is final.
  public var renewCard: (@MainActor () async -> CardRenewed)?
  /// New cards refused since the last join taken, and how many are tried (the web's CARD_ASKS).
  private var cardAsks = 0
  private static let cardTries = 3

  private func renewAndRejoin(_ refused: PitchError, _ renew: @escaping @MainActor () async -> CardRenewed) {
    guard cardAsks < Self.cardTries else { return close(as: .closed, error: refused) }
    joinTimer?.cancel()
    let gen = generation
    Task { [weak self] in
      let got = await renew()
      guard let self, self.generation == gen, !self.stopped else { return }
      switch got {
      case .card:
        self.cardAsks += 1
        self.disconnected(gen, now: self.cardAsks == 1)
      case .later: self.disconnected(gen)
      case .elsewhere:
        self.elsewhere = true
        self.close(as: .closed, error: PitchError("elsewhere"))
      case .none: self.close(as: .closed, error: refused)
      }
    }
  }

  public func connect() {
    guard stopped, status != .replaced, finalError == nil else { return }
    stopped = false
    open()
  }
  public func ready() async throws {
    if joined { return }
    if stopped { throw PitchError(status == .replaced ? "replaced" : "closed") }
    try await withCheckedThrowingContinuation { afterJoin.append($0) }
  }

  /// The socket's address: `/ws?pitch=<code>` on the pitch server.
  public static func socketURL(_ base: URL, pitch: String) -> URL {
    var parts = URLComponents(url: base, resolvingAgainstBaseURL: false)!
    var path = parts.path
    if !path.hasSuffix("/") { path += "/" }
    parts.path = path + "ws"
    parts.queryItems = [URLQueryItem(name: "pitch", value: pitch)]
    return parts.url!
  }
  /// No `Origin` header: the pitch server lets a request without one through (it keeps
  /// other web pages out, not other programs; PROTOCOL.md section 1).
  static func socketRequest(url: URL, appVersion: String) -> URLRequest {
    var request = URLRequest(url: url)
    request.setValue("ThrowingWood/\(appVersion) (ios)", forHTTPHeaderField: "User-Agent")
    return request
  }
  private func open() {
    guard !stopped else { return }
    generation += 1
    let gen = generation
    setStatus(joinedOnce ? .reconnecting : .connecting)
    let transport = factory(Self.socketRequest(url: Self.socketURL(url, pitch: code), appVersion: appVersion))
    socket = transport
    reader = Task { [weak self] in
      do {
        while !Task.isCancelled {
          let frame = try await transport.receive()
          guard let self, self.generation == gen else { return }
          self.receive(frame)
        }
      } catch {
        // a close 4001 is the end of this member's place (kicked: the host took it off)
        if let e = error as? PitchError, e.code == "kicked" || e.code == "replaced" {
          guard let self, self.generation == gen else { return }
          if e.code == "kicked" { self.kicked = true }
          self.close(as: .replaced, error: e)
          return
        }
        // a close 4003 `update`: this build is too old for the pitch, for good
        if let e = error as? PitchError, e.code == "update" {
          guard let self, self.generation == gen else { return }
          self.needsUpdate = true
          self.close(as: .closed, error: e)
          return
        }
        self?.disconnected(gen)
      }
    }
    pinJoins = 0
    enqueue(joinFrame())
    armJoinTimer()
  }
  /// A join not answered within `Timing.answer` counts the socket as gone.
  private func armJoinTimer() {
    let gen = generation
    joinTimer?.cancel()
    joinTimer = Task { [weak self, timing, clock] in
      do { try await clock.sleep(for: timing.answer) } catch { return }
      self?.disconnected(gen)
    }
  }

  /// The `join` (PROTOCOL.md section 5): the member, its role and presence, what it holds
  /// to resume from, and (revision 2) `rev` and the member's key when it holds one.
  private func joinFrame() -> JS {
    // the card first: reading it may set `me`'s name (3.0, a typed card name follows the
    // token this join carries). A watcher joins with its card too (web #404): the pitch
    // server names it by the card and seats nobody for it.
    let token = speaksCards ? card?() : nil
    var fields: [(String, JS)] = [
      ("t", .string("join")), ("member", .string(you)),
      ("role", .string(observing ? "observer" : "player")), ("me", .object(me)),
    ]
    if version > 0 { fields.append(("v", .int(version))) }
    if variant != "speed", let at = cursor?() { fields += [("n", .int(at.n)), ("seq", .int(at.seq))] }
    if create { fields.append(("create", .bool(true))) }
    if playsAny {
      fields += [("variant", .string("any")), ("lanes", .int(1))]
    } else if let variant {
      fields.append(("variant", .string(variant)))
      if variant == "speed" { fields.append(("lanes", .int(1))) }
    }
    fields.append(("rev", .int(speaksCards ? Self.revisionCards : Self.revision)))
    if let token, token.hasPrefix("tw1."), token.count <= 1600 {
      fields.append(("card", .string(token)))
    }
    if speaksCards && !observing { fields.append(("matchPay", .int(1))) }
    if speaksCards, moves { fields.append(("moves", .int(1))) }
    if speaksCards, emotes?() == true { fields.append(("emotes", .int(1))) }
    if let key { fields.append(("key", .string(key))) }
    fields.append(("c", .string(device.wire)))
    // revision 3 (PROTOCOL.md 4c): the PIN typed at the gate, on every join while held
    if speaksCards, let pin { fields.append(("pin", .string(pin))) }
    return .object(fields)
  }

  // MARK: - The PIN (revision 3, PROTOCOL.md section 4c)

  /// Join again with the PIN typed at the gate (after a `pinAsk`): on the same socket,
  /// but past three joins with a PIN on one socket (the pitch's join burst, `rate`) a new
  /// socket, joined with it. Nothing on revision 2, which the pitch never asks.
  public func joinWithPin(_ digits: String) {
    guard speaksCards, PinWords.isPin(digits), !stopped else { return }
    pin = digits
    guard !joined else { return }
    pinJoins += 1
    if pinJoins > 3 || socket == nil {
      disconnected(generation, now: true)
    } else {
      enqueue(joinFrame())
      armJoinTimer()
    }
  }

  /// The host's PIN (`{ t: "pin", pin }`): four digits, or nil to clear it. False when
  /// it was not sent (not joined, an observer, revision 2, not four digits). The pitch's
  /// `pin` frame says whether it took it.
  @discardableResult public func setPin(_ digits: String?) -> Bool {
    guard speaksCards, joinedRevision >= Self.revisionCards, !observing else { return false }
    if let digits, !PinWords.isPin(digits) { return false }
    return send("pin", fields: [("pin", digits.map(JS.string) ?? .null)])
  }

  private func setPinOn(_ on: Bool, by: String?) {
    guard on != pinOn else { return }
    pinOn = on
    emit(.pin(on: on, by: by))
  }

  /// Join again on a new socket now (a card renewed): the member and its state stay, and
  /// a write in flight is settled by the next `joined`, as after any drop.
  public func rejoin() {
    guard !stopped, status != .replaced, status != .closed else { return }
    disconnected(generation, now: true)
  }

  private func disconnected(_ gen: Int, now: Bool = false) {
    guard generation == gen, !stopped else { return }
    generation += 1
    socket?.close()
    socket = nil
    reader?.cancel()
    joinTimer?.cancel()
    pinger?.cancel()
    // One that joins and is dropped at once, again and again, waits longer each time: only a
    // connection that held for as long as the longest wait starts the waits anew.
    if joined, .milliseconds(clock.ms - joinedAt) >= timing.retryMax { attempt = 0 }
    joined = false
    resyncing = false
    for id in Array(sets.keys) {
      sets[id]?.lost = true
      sets[id]?.timer.cancel()
    }
    // A START whose answer was lost is settled by the next join's match, which the
    // controller adopts either way.
    for id in Array(moving.keys) { finish(&moving, id, .failure(PitchError("uncertain"))) }
    for id in Array(starts.keys) { finish(&starts, id, .failure(PitchError("uncertain"))) }
    setStatus(joinedOnce ? .reconnecting : .connecting)
    let delay =
      now
      ? Duration.zero
      : attempt == 0
      ? timing.firstRetry * Double.random(in: 0..<1)
      : min(timing.retry * pow(2, Double(min(attempt - 1, 8))), timing.retryMax) * Double.random(in: (1 - timing.retryJitter)...(1 + timing.retryJitter))
    attempt += 1
    retry?.cancel()
    retry = Task { [weak self, clock] in
      do { try await clock.sleep(for: delay) } catch { return }
      self?.open()
    }
  }

  /// The device came online or the app became active (the web's `online` and
  /// `visibilitychange`): a reconnect waiting out its backoff tries at once, and an open
  /// socket is checked with a `ping` now.
  public func retryNow() {
    guard !stopped else { return }
    if let pending = retry, socket == nil {
      pending.cancel()
      retry = nil
      open()
    } else if joined {
      // any frame back restarts the keep-alive; none within `pong` means a dead socket
      enqueueText("ping")
      pinger?.cancel()
      let gen = generation
      pinger = Task { [weak self, timing, clock] in
        do { try await clock.sleep(for: timing.pong) } catch { return }
        self?.disconnected(gen)
      }
    }
  }

  /// Serialized sends keep frames in order. The generation guard drops queued frames
  /// for a socket that has since closed.
  private func enqueue(_ value: JS) { enqueueText(value.ascii) }
  private func enqueueText(_ text: String) {
    let previous = sendTail
    let gen = generation
    let transport = socket
    sendTail = Task { [weak self] in
      await previous?.value
      guard let self, self.generation == gen, let transport else { return }
      do { try await transport.send(text) } catch { self.disconnected(gen) }
    }
  }

  /// A catch-up or an incremental change is as authoritative as the first
  /// join. A reset to an ordinary lobby must never turn into a game here.
  private func acceptsDocument(_ text: JSONText) -> Bool {
    if playsAny { return follows(text) }
    guard let variant else { return true }
    guard let doc = try? JSONNode.parse(text), PitchGame(of: doc)?.variant == variant, let scene = Self.modeScenes[variant],
      doc["settings"]?["scene"]?.string == scene,
      doc["started"]?.bool != true || Engine.playsModes(doc["match"]?["engine"]?.string)
    else { close(as: .closed, error: PitchError("variant")); return false }
    return true
  }

  /// On a pitch that plays anything the document says what: this app plays along with every
  /// game it knows, and is told to update for one it does not.
  private func follows(_ text: JSONText) -> Bool {
    guard let doc = try? JSONNode.parse(text), doc.kind == .object else { return true }
    guard let game = PitchGame(of: doc),
      game.variant == nil || doc["started"]?.bool != true || Engine.playsModes(doc["match"]?["engine"]?.string)
    else {
      needsUpdate = true
      close(as: .closed, error: PitchError("update"))
      return false
    }
    variant = game.variant
    return true
  }

  private func adopt(_ v: Int, _ doc: JSONText, _ writer: String?, mine: Bool = false) {
    guard v > version, acceptsDocument(doc) else { return }
    version = v
    document = doc
    by = writer
    emit(.document(v: v, doc: doc, mine: mine))
  }

  /// The frames that move `s`: taken only in order (PROTOCOL.md section 2).
  // The monotonic estimate can only move ahead on a more recent stamp.
  private var serverOffset: TimeInterval?
  package var serverMS: Int {
    if let offset = serverOffset { return Int(ProcessInfo.processInfo.systemUptime * 1000 + offset) }
    return clock.ms
  }
  private(set) var raceStart: Int?
  private static let stamped: Set<String> = ["member", "left", "host", "doc", "start", "act", "end", "togo"]

  /// Internal so injected transports and ordering tests exercise the same reader.
  func receive(_ frame: String) {
    keepAlive()
    if frame == "pong" { return }
    guard let msg = try? JSONNode.parseFrame(frame) else {
      // one is counted and dropped; more end the client with a plain error, never a spin
      unreadable += 1
      if unreadable >= Self.unreadableLimit {
        close(as: .closed, error: PitchError("unreadable", gameText("Can't reach the server.")))
      }
      return
    }
    guard let t = msg["t"]?.string else { return }
    if variant != nil || playsAny || served != nil || msg["served"]?.bool == true, let ts = msg["ts"]?.int {
      serverOffset = max(serverOffset ?? -.infinity, Double(ts) - ProcessInfo.processInfo.systemUptime * 1000)
      if t == "start" || (t == "ok" && msg["re"]?.string == "start") { raceStart = ts }
    }
    if t == "house" {
      // a busy house copy names the next (unstamped, to this socket only, before any
      // `joined`): close and let the screen open it (the web's pitch-client.js onHouse)
      guard !joined, !observing, let go = msg["go"]?.string, OpenGames.isCode(go), go != code else { return }
      houseGo = go
      close(as: .closed, error: PitchError("house", gameText("Another copy of this house pitch.")))
      return
    }
    // Nothing counts before this connection's `joined` (a frame for an earlier member).
    if !joined && t != "joined" && t != "error" { return }
    // A group move changes no game state. Its acknowledgement has no
    // sequence number, so only the waiting move may consume it.
    if t == "ok", msg["re"]?.string == "move", let id = msg["id"]?.string, moving[id] != nil {
      staying[id] = msg["who"]?.items.compactMap(\.string)
      finish(&moving, id, .success(true))
      return
    }
    if t == "ok", msg["re"]?.string == "act", msg["dup"]?.bool != true, msg["s"] == nil, served != nil {
      // a baton held for the other side's, or a race's own action: neither moves `s`
      if let id = msg["id"]?.string { settleOK(id, msg) }
      emit(.message(msg))
      return
    }
    if Self.stamped.contains(t) || (t == "ok" && msg["dup"]?.bool != true) {
      guard let next = msg["s"]?.int else { return }
      if next <= s { return }
      if next > s + 1 || resyncing {
        // Something was missed: ask for the whole pitch and take nothing until it comes.
        if !resyncing { resync() }
        if t == "ok", let id = msg["id"]?.string { settleOK(id, msg) }
        return
      }
      s = next
    }
    switch t {
    case "joined", "state":
      if t == "joined" {
        joinTimer?.cancel()
        joinedAt = clock.ms
        cardAsks = 0
        limits = msg["limits"]
        paymentMade = msg["made"]?.int.flatMap { $0 > 0 ? $0 : nil }
        // revision 2, the only one the pitch takes (2026-12-01): every `joined` carries
        // `rev: 2` and the member's key, kept for this pitch and shown on every later join.
        // One without a string key is not from this pitch server (PROTOCOL.md section 12
        // item 2): refused for good, as a malformed answer.
        guard let minted = msg["key"]?.string else {
          close(as: .closed, error: PitchError("bad-message", gameText("The pitch sent no member key.")))
          return
        }
        if variant != nil || playsAny {
          guard msg["rev"]?.int == Self.revisionCards, let member = msg["you"]?.string, Self.validMember(member)
          else { close(as: .closed, error: PitchError("variant")); return }
          you = member
        }
        key = minted
        identities?.save(pitch: code, observing: observing, PitchIdentity(member: you, key: key))
        joinedRevision = msg["rev"]?.int ?? Self.revision
        // revision 3: whether the card was taken (PROTOCOL.md section 3b)
        if let c = msg["card"], c.kind == .object {
          cardStatus = (c["taken"]?.bool == true, c["why"]?.string)
        } else {
          cardStatus = nil
        }
      }
      resyncing = false
      lastJoin = msg
      pinAsked = nil
      s = msg["s"]?.int ?? s
      host = msg["host"]?.string
      hostAt = clock.ms
      members = msg["members"]?.items ?? []
      if let doc = msg["doc"] {
        version = msg["v"]?.int ?? 0
        document = doc.raw
        by = msg["by"]?.string
      } else if msg["v"]?.int != version {
        // not ours to keep: a new pitch, or one whose lobby was wiped
        version = msg["v"]?.int ?? 0
        document = .null
        by = msg["by"]?.string
      }
      guard acceptsDocument(document) else { return }
      for id in Array(sets.keys) {
        guard let w = sets[id], w.lost else { continue }
        // The write landed when the version is the next one and this member wrote it.
        if version == w.base + 1, by == you {
          finish(&sets, id, .success(true))
        } else {
          finish(&sets, id, .success(false))
        }
      }
      joined = true
      joinedOnce = true
      // revision 3: whether the pitch has a PIN (no field when it has none)
      if speaksCards { setPinOn(msg["pin"]?.bool == true, by: nil) }
      setStatus(.open)
      // revision 2: a full match's log follows in `log` pages, before any other frame;
      // the state is told once they are in (or at once when none come)
      let waitLog = expectLog(msg["match"])
      takeServed(msg["match"])
      if !waitLog { emit(.state) }
      emit(.members)
      if t == "joined" {
        if let c = cardStatus { onCard?(c.taken, c.why) }
        for i in outbox.indices { (outbox[i].sent, outbox[i].held) = (false, false) }
        flushActs()
        let waits = afterJoin
        afterJoin.removeAll()
        for wait in waits { wait.resume() }
      } else if rateTimer == nil {
        // whatever is still unanswered goes again, as after a join: its answer may be what was
        // lost, and the next one waits for it (told of the rate, the timer does it)
        for i in outbox.indices where !outbox[i].held { outbox[i].sent = false }
        flushActs()
      }
    case "member":
      if let host = msg["host"]?.string { self.host = host }
      guard let member = msg["member"], let key = member["id"]?.string else { return }
      members.removeAll { $0["id"]?.string == key }
      members.append(member)
      members.sort { ($0["joined"]?.int ?? 0) < ($1["joined"]?.int ?? 0) }
      emit(.members)
    case "left":
      host = msg["host"]?.string
      guard let key = msg["id"]?.string else { return }
      members.removeAll { $0["id"]?.string == key }
      emit(.left(key))
      emit(.members)
    case "host":
      host = msg["host"]?.string
      emit(.host)
    case "pin":
      // the pitch's PIN set or cleared (revision 3, unstamped): every one is told, with
      // who set it, a new PIN in place of an old one too
      guard speaksCards else { return }
      pinOn = msg["pin"]?.bool == true
      emit(.pin(on: pinOn, by: msg["by"]?.string))
      return
    case "act":
      // its own comes back too in a race, and when the throw to go is let go together
      if let id = msg["id"]?.string, served != nil { settled(id) }
    case "togo":
      guard served?.n == msg["n"]?.int else { return }
      served?.togo = ServedMatch.Togo(msg)
    case "doc":
      adopt(msg["v"]?.int ?? 0, msg["doc"]?.raw ?? .null, msg["by"]?.string)
    case "start":
      startsServed(msg, n: msg["n"]?.int)
      adopt(msg["v"]?.int ?? 0, msg["doc"]?.raw ?? .null, msg["by"]?.string)
    case "ok":
      if let id = msg["id"]?.string { settleOK(id, msg) }
    case "no":
      adopt(msg["v"]?.int ?? 0, msg["doc"]?.raw ?? .null, msg["by"]?.string)
      if let id = msg["id"]?.string {
        finish(&sets, id, .success(false))
        finish(&starts, id, .success(false))
      }
    case "log":
      takeLog(msg)
      return
    case "refused":
      // behind one that was dropped: they go again together, in order (`leave`)
      if leaving, msg["why"]?.string == "seq" { return }
      // this one and every later one of this member's: each follows the refused one
      if let id = msg["id"]?.string, let i = outbox.firstIndex(where: { $0.id == id }) {
        if outbox[i].race { outbox.remove(at: i) } else { outbox.removeSubrange(i...) }
        flushActs()
      }
    case "error":
      let error = PitchError(
        msg["code"]?.string ?? "bad-message", msg["message"]?.string ?? "", re: msg["re"]?.string,
        why: msg["why"]?.string)
      let id = msg["id"]?.string ?? msg["id"]?.int.map(String.init)
      if error.code == "elsewhere" {
        // one device in use (server 42): a joined watcher watches on without its card; a
        // joined player stops here for good, as a replaced one does, never reconnecting
        if joined && observing { return }
        elsewhere = true
        if joined {
          close(as: .replaced, error: error)
          return
        }
      }
      if error.code == "bad-key" && !joined && !renewed {
        // revision 2: the id this device kept is someone else's on this pitch now (the
        // pitch wiped and its code used again, or another took the id first): once, a
        // member id of its own, joined again on the same socket
        renewed = true
        identities?.forget(pitch: code, observing: observing)
        you = Self.randomID(16)
        key = nil
        enqueue(joinFrame())
        return
      }
      if error.code == "pin" && !joined {
        // a pitch with a PIN (revision 3, PROTOCOL.md 4c): no member made; the screen asks
        // for it and joins again on this socket (`joinWithPin`). Never final, never retried
        // on the backoff: the socket stays, waiting for the PIN.
        joinTimer?.cancel()
        attempt = 0
        let ask = PinAsk.of(msg)
        pinAsked = ask
        emit(.pinAsk(ask))
        return
      }
      if error.code == "variant", variant != nil, !joined, let renewCard,
        let why = error.why, why != "account", why != "other" {
        renewAndRejoin(error, renewCard)
        return
      }
      if error.code == "faded" && !joined {
        let pitch = msg["pitch"].flatMap { $0.kind == .object ? $0 : nil }
        faded = (pitch?["name"]?.string, pitch?["scene"]?.string)
      }
      if error.code == "replaced" {
        if msg["why"]?.string == "kicked" { kicked = true }
        close(as: .replaced, error: error)
      } else if error.code == "update" {
        // the pitch takes a newer revision than this build: final, joined or not
        needsUpdate = true
        close(as: .closed, error: error)
      } else if !joined && (Self.final.contains(error.code) || (variant != nil && error.code == "variant")) {
        // a join refused for good: no point trying again (the web's FINAL)
        close(as: .closed, error: error)
      } else if !joined && error.re == "join" {
        // refused for now (busy, too many): try again after the backoff
        disconnected(generation)
      } else if let id {
        if error.code == "rate", outbox.contains(where: { $0.id == id && $0.served }) {
          sendAgainSoon()
          return
        }
        finish(&sets, id, .failure(error))
        finish(&starts, id, .failure(error))
        finish(&moving, id, .failure(error))
        if error.re == "act" { outbox.removeAll { $0.id == id } }
      } else if error.code == "rate", error.re == nil {
        // the pitch dropped messages for their rate and says not which: what is unanswered goes
        // again (one it holds is answered `dup`), as the web's `rateLimited` does. It says so once
        // for all it drops in a row, so an action made after this word may be dropped unsaid.
        sendAgainSoon(all: true)
      }
    default: break
    }
    emit(.message(msg))
  }

  private func settleOK(_ id: String, _ msg: JSONNode) {
    switch msg["re"]?.string {
    case "set":
      if let w = sets[id] {
        adopt(msg["v"]?.int ?? 0, w.doc, you, mine: true)
        finish(&sets, id, .success(true))
      }
    case "start":
      if let w = starts[id] {
        startsServed(msg, n: w.n)
        adopt(msg["v"]?.int ?? 0, w.doc, you, mine: true)
        finish(&starts, id, .success(true))
      }
    case "act":
      if msg["held"]?.bool == true, let i = outbox.firstIndex(where: { $0.id == id }) {
        outbox[i].held = true
        flushActs()
      } else {
        settled(id)
      }
    default: break
    }
  }

  /// Any frame shows the socket is alive: the next `ping` waits from it.
  private func keepAlive() {
    guard !stopped else { return }
    pinger?.cancel()
    let gen = generation
    pinger = Task { [weak self, timing, clock] in
      do { try await clock.sleep(for: timing.ping) } catch { return }
      guard let self, self.generation == gen, !self.stopped else { return }
      self.enqueueText("ping")
      do { try await clock.sleep(for: timing.pong) } catch { return }
      self.disconnected(gen)
    }
  }

  private func finish(_ waits: inout [String: Wait], _ id: String, _ result: Result<Bool, Error>) {
    guard let wait = waits.removeValue(forKey: id) else { return }
    wait.timer.cancel()
    wait.answer.resume(with: result)
  }

  /// With a random tail, as the web's: the count starts again with the app, and everyone in a
  /// match counts from 1, while the pitch takes an action whose id it has for a repeat, says
  /// ok and leaves it out.
  private func nextID(_ prefix: String) -> String {
    sequence += 1
    return prefix + String(sequence) + UUID().uuidString.prefix(8).lowercased()
  }

  /// A lobby write (`set`): the reducer runs on the document this client holds, and
  /// again only after a `no` (someone else wrote first) or proof that a lost write did
  /// not land. Returns the written document, or nil when the reducer had nothing to do.
  @discardableResult public func update(retries: Int = 20, _ reduce: @escaping Reducer) async throws
    -> JSONText?
  {
    if observing { throw PitchError("observer") }
    let previous = updateTail
    let task = Task { [self] () throws -> JSONText? in
      await previous?.value
      for _ in 0...max(0, retries) {
        try await ready()
        guard let doc = try reduce(document) else { return nil }
        guard ASCIIJSON.asciify(doc.text).utf8.count <= (limits?["docBytes"]?.int ?? 65_536) else {
          throw PitchError("too-big")
        }
        let base = version
        let id = nextID("w")
        let landed: Bool = try await withCheckedThrowingContinuation { answer in
          sets[id] = Wait(base: base, doc: doc, answer: answer, timer: deadline(id))
          enqueue(.object([("t", .string("set")), ("id", .string(id)), ("base", .int(base)), ("doc", .raw(doc))]))
        }
        if landed { return doc }
      }
      throw PitchError("busy")
    }
    updateTail = Task { _ = try? await task.value }
    return try await task.value
  }

  private func deadline(_ id: String) -> Task<Void, Never> {
    let gen = generation
    return Task { [weak self, timing, clock] in
      do { try await clock.sleep(for: timing.answer) } catch { return }
      guard let self, self.sets[id] != nil || self.starts[id] != nil || self.moving[id] != nil else { return }
      self.disconnected(gen)
    }
  }

  /// No retry after a drop. The server may already have moved the others.
  public func moveEveryone(code to: String, plays next: PitchGame) async throws {
    guard OpenGames.isCode(to), to != code else { throw PitchError("bad-pitch") }
    guard moves, speaksCards, joined, joinedRevision >= Self.revisionCards, !observing, isHost,
          plays != next, moving.isEmpty
    else { throw PitchError("not-host") }
    let id = nextID("mv")
    let _: Bool = try await withCheckedThrowingContinuation { answer in
      moving[id] = Wait(base: 0, doc: .null, answer: answer, timer: deadline(id))
      send("move", fields: [("id", .string(id)), ("to", .string(to))] + next.moved)
    }
  }

  /// The members here who could not follow to a pitch that plays `next` (PROTOCOL.md
  /// "Ask first"). Nobody is told and nobody moves. An older pitch server refuses it.
  public func whoStays(plays next: PitchGame) async throws -> [String] {
    guard moves, speaksCards, joined, joinedRevision >= Self.revisionCards, !observing, isHost, moving.isEmpty
    else { throw PitchError("not-host") }
    let id = nextID("mv")
    defer { staying[id] = nil }
    let _: Bool = try await withCheckedThrowingContinuation { answer in
      // no answer is no reason to drop the pitch, as it is for a move
      let timer = Task { [weak self, timing, clock] in
        do { try await clock.sleep(for: timing.answer) } catch { return }
        guard let self else { return }
        self.finish(&self.moving, id, .failure(PitchError("timeout")))
      }
      moving[id] = Wait(base: 0, doc: .null, answer: answer, timer: timer)
      send("move", fields: [("id", .string(id))] + next.moved + [("ask", .bool(true))])
    }
    return staying[id] ?? []
  }

  /// A race's racers by their lanes, in order: up to twelve.
  package static func lanes(of players: JSONNode?) -> [(lane: String, racer: JSONNode)] {
    ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L"].compactMap { lane in
      players?[lane]?.items.first.map { (lane, $0) }
    }
  }

  /// START (host only): the lobby write that starts match `n`, with its first hash and
  /// snapshot and the start info a replay needs (`meta`). True on `ok`, false on `no`
  /// (the lobby moved); throws on an error, or `uncertain` when the socket went before
  /// the answer (the next join's match says what happened).
  public func start(base: Int, doc: JSONText, n: Int, h: String, snap: String, meta: JSONText)
    async throws -> Bool
  {
    if observing { throw PitchError("observer") }
    try await ready()
    let id = nextID("go")
    return try await withCheckedThrowingContinuation { answer in
      starts[id] = Wait(base: base, doc: doc, answer: answer, timer: deadline(id), n: n)
      var extra: [(String, JS)] = []
      if (try? JSONNode.parse(doc))?["variant"]?.string == "speed", let players = (try? JSONNode.parse(meta))?["players"] {
        // a computer's lane is nobody's: the host throws in it
        extra = [("lanes", .object(Self.lanes(of: players).map { lane, racer in
          (lane, .raw(racer["cpu"]?.bool == true ? .null : racer["id"]?.raw ?? .null))
        }))]
      }
      enqueue(
        .object([
          ("t", .string("start")), ("id", .string(id)), ("base", .int(base)), ("doc", .raw(doc)),
          ("n", .int(n)), ("h", .string(h)), ("snap", .string(snap)), ("meta", .raw(meta)),
        ] + extra))
    }
  }

  /// One action (`act`), sent now if joined and kept in the outbox until it is answered;
  /// never waited on. Every outbox action goes again, unchanged, after a reconnect.
  public func act(id: String, n: Int, seq: Int, a: JSONText, h: String, snap: String, over: Bool, claim: Bool = false) {
    guard !observing else { return }
    if let served, served.n == n {
      servedAct(id: id, n: n, seq: seq, a: a, h: h, over: over, claim: claim && over)
      return
    }
    var fields: [(String, JS)] = [
      ("t", .string("act")), ("id", .string(id)), ("n", .int(n)), ("seq", .int(seq)),
      ("a", .raw(a)), ("h", .string(h)), ("snap", .string(snap)),
    ]
    if over { fields.append(("over", .bool(true))) }
    if claim && over { fields.append(("claim", .bool(true))) }
    // the device (web f6aaa1c7, PROTOCOL.md `c`)
    fields.append(("c", .string(device.wire)))
    let frame = JS.object(fields)
    outbox.append(PendingAct(id: id, frame: frame))
    flushActs()
  }
  func laneAct(n: Int, lane: String, k: Int, action: JSONText) -> String {
    let id = nextID("a")
    let frame = JS.object([
      ("t", .string("act")), ("id", .string(id)), ("n", .int(n)), ("lane", .string(lane)),
      ("k", .int(k)), ("a", .raw(action)), ("c", .string(device.wire)),
    ])
    outbox.append(PendingAct(id: id, frame: frame))
    flushActs()
    return id
  }

  /// One action of a match the pitch plays: what was thrown and nothing of what came of it,
  /// which the pitch works out for itself. `unplayed` is one this app shows only once the
  /// pitch has taken it (a miss in the throw to go).
  func servedAct(
    id: String, n: Int, seq: Int, a: JSONText, h: String = "", over: Bool = false, claim: Bool = false, unplayed: Bool = false
  ) {
    guard !observing, let served, served.n == n else { return }
    var fields: [(String, JS)] = [("t", .string("act")), ("id", .string(id)), ("n", .int(n))]
    if !served.race { fields.append(("seq", .int(seq))) }
    fields.append(("a", .raw(a)))
    if claim { fields.append(("claim", .bool(true))) }
    fields.append(("c", .string(device.wire)))
    outbox.append(
      PendingAct(
        id: id, frame: .object(fields), n: n, seq: seq, h: h, over: over, served: true, race: served.race,
        anywhere: served.race || ServedMatch.takenAnywhere(a), unplayed: unplayed))
    flushActs()
  }
  func servedRaceAct(n: Int, action: JSONText) -> String {
    let id = nextID("a")
    servedAct(id: id, n: n, seq: 0, a: action)
    return id
  }

  /// Send what is waiting: all of it where the apps play the match between them, and one at
  /// a time where the pitch does, which answers each before the next can follow it.
  private func flushActs() {
    guard joined else { return }
    for i in outbox.indices where !outbox[i].sent {
      if outbox[i].served, !outbox[i].race,
        outbox.contains(where: { $0.served && !$0.race && $0.sent && !$0.held }) { break }
      outbox[i].sent = true
      enqueue(outbox[i].frame)
    }
  }
  /// These at once, in order, not waiting for the one before: for leaving, when there is no later turn.
  private func sendNow(_ which: (PendingAct) -> Bool) {
    guard joined else { return }
    for i in outbox.indices where which(outbox[i]) {
      outbox[i].sent = true
      enqueue(outbox[i].frame)
    }
  }
  private func settled(_ id: String) {
    outbox.removeAll { $0.id == id }
    flushActs()
  }
  private func sendAgainSoon(all: Bool = false) {
    guard rateTimer == nil else { return }
    let gen = generation
    rateTimer = Task { [weak self, timing, clock] in
      try? await clock.sleep(for: timing.rateRetry)
      guard let self else { return }
      self.rateTimer = nil
      guard self.generation == gen else { return }
      for i in self.outbox.indices where (all || self.outbox[i].served) && !self.outbox[i].held { self.outbox[i].sent = false }
      self.flushActs()
      if all, self.joined, self.resyncing { self.enqueue(.object([("t", .string("resync"))])) }
    }
  }
  /// A match begins, by this member's own start or the host's.
  private func startsServed(_ msg: JSONNode, n: Int?) {
    served = msg["served"]?.bool == true ? n.map { ServedMatch(n: $0, race: raceStarts(msg), togo: nil) } : nil
    outbox.removeAll { $0.served }
  }
  private func raceStarts(_ msg: JSONNode) -> Bool { msg["lanes"]?.kind == .object }
  /// The match a `joined` or `state` tells of. What of ours is still unanswered goes again.
  private func takeServed(_ match: JSONNode?) {
    served = ServedMatch(match: match)
    if served != nil { raceStart = match?["at"]?.int ?? raceStart }
    outbox.removeAll { $0.served && $0.n != served?.n }
  }

  /// Forget outbox actions the controller has given up (a conflict it lost).
  public func dropActs(_ ids: Set<String>? = nil) {
    if let ids { outbox.removeAll { ids.contains($0.id) } } else { outbox.removeAll() }
  }

  /// Of a match the pitch plays, forget turns that lost to another's. One taken wherever
  /// the match stands is still on its way.
  func dropTurns(_ ids: Set<String>) {
    outbox.removeAll { ids.contains($0.id) && !$0.anywhere }
    flushActs()
  }

  // MARK: - The log (revision 2, PROTOCOL.md section 7a)

  /// The match's start and its actions in order, each with its sender: what the engine's
  /// `rebuild` makes the match again from. `start` is the match's first snapshot, or nil
  /// for a match started before revision 2 (then `meta.setup`).
  public struct MatchLog: Sendable {
    public let n: Int
    public let start: String?
    public let h0: String?
    public let meta: JSONNode?
    public let hosts: [String]
    public let acts: [(seq: Int, m: String, a: JSONText, h: String)]
  }

  /// After a `joined` or `state`: true when a full match's `log` pages are to follow (the
  /// state is told when they are in). A full match whose log the pitch could not send now
  /// is asked for again shortly.
  private func expectLog(_ match: JSONNode?) -> Bool {
    logTimer?.cancel()
    logPages = nil
    logWaiting = false
    guard let match, match["full"]?.bool == true else {
      // a resume: this member keeps its own log; another match: none
      if let n = match?["n"]?.int, lastLog?.n != n { lastLog = nil }
      if match == nil || match!.isNull { lastLog = nil }
      return false
    }
    lastLog = nil
    guard let field = match["log"] else { return false }  // a pitch before revision 2
    if let of = field.int, of > 0, let n = match["n"]?.int {
      logPages = (n, of, [])
      return true
    }
    if field.isNull, match["over"]?.bool != true {
      logWaiting = true
      let gen = generation
      logTimer = Task { [weak self, timing, clock] in
        do { try await clock.sleep(for: timing.logRetry) } catch { return }
        guard let self, self.generation == gen, self.joined else { return }
        self.resync()
      }
    }
    return false
  }

  private func takeLog(_ msg: JSONNode) {
    guard var P = logPages, msg["n"]?.int == P.n, msg["i"]?.int == P.pages.count else { return }
    P.pages.append(msg)
    logPages = P
    guard P.pages.count >= P.of else { return }
    logPages = nil
    let first = P.pages[0]["start"]
    var acts: [(seq: Int, m: String, a: JSONText, h: String)] = []
    for page in P.pages {
      for e in page["acts"]?.items ?? [] {
        guard let seq = e["seq"]?.int, let m = e["m"]?.string, let a = e["a"] else { continue }
        acts.append((seq, m, a.raw, e["h"].map { $0.string ?? $0.raw.text } ?? ""))
      }
    }
    raceStart = first?["at"]?.int ?? lastJoin?["match"]?["at"]?.int
    lastLog = MatchLog(
      n: P.n, start: first?["snap"]?.string, h0: first?["h0"].map { $0.string ?? $0.raw.text },
      meta: first?["meta"], hosts: first?["hosts"]?.items.compactMap(\.string) ?? [], acts: acts)
    emit(.state)
  }

  /// The host takes `member` off the pitch (revision 2, `kick`): never itself. False
  /// when it is not this member's to do.
  @discardableResult public func kick(_ member: String) -> Bool {
    guard isHost, !observing, member != you, Self.validMember(member) else { return false }
    return send("kick", fields: [("member", .string(member))])
  }

  public func resync() {
    guard joined else { return }
    resyncing = true
    gaps += 1
    enqueue(.object([("t", .string("resync"))]))
  }

  public func setMe(_ fields: [(String, JS)]) {
    for (key, value) in fields {
      me.removeAll { $0.0 == key }
      if value != .null { me.append((key, value)) }
    }
    if joined { enqueue(.object([("t", .string("me")), ("me", .object(fields))])) }
  }
  @discardableResult public func send(_ type: String, fields: [(String, JS)] = []) -> Bool {
    guard joined else { return false }
    enqueue(.object([("t", .string(type))] + fields))
    return true
  }
  /// A cast (`d` opaque, at most 2 KB): a player's aim. `all` reaches observers past the
  /// thinning: the last aim before a release. An observer casts nothing (PROTOCOL.md
  /// section 5 "cast").
  @discardableResult public func cast(_ value: JSONText, all: Bool = false) -> Bool {
    guard !observing else { return false }
    return send("cast", fields: [("d", .raw(value))] + (all ? [("all", .bool(true))] : []))
  }
  /// One emote to everyone else on the pitch (3.0, PROTOCOL.md section 5 "emote"): on a
  /// revision 3 pitch, with emotes shown, an id of the pitch's shape. False when it was not
  /// sent. The pitch answers nothing but a refusal (`error`, `re: "emote"`), and sends no
  /// echo: the sender shows its own.
  @discardableResult public func sendEmote(_ id: String) -> Bool {
    guard speaksCards, joinedRevision >= Self.revisionCards, emotes?() == true, EmoteCatalog.isId(id) else {
      return false
    }
    return send("emote", fields: [("id", .string(id))])
  }
  /// The open listing (host only): `{ seats, state }`, or null to take it off.
  @discardableResult public func list(_ open: JSONText) -> Bool {
    send("open", fields: [("open", .raw(open))])
  }

  /// Off the pitch for good: `leave`, then the socket closed.
  public func leave() async {
    // Actions nobody answered yet: the pitch may have dropped them for their rate, and its word of
    // that may still be on its way. The line stays until each is answered, a moment at the most;
    // what is not by then goes once more, in order.
    // one waiting for the answer to the one before it has no later turn (told of the rate, all wait)
    leaving = true
    if rateTimer == nil { sendNow { !$0.sent } }
    for _ in 0..<50 where joined && outbox.contains(where: { !$0.held }) {
      try? await clock.sleep(for: timing.rateRetry / 50)
    }
    sendNow { !$0.held }
    _ = send("leave")
    await sendTail?.value
    close()
  }
  public func close() { close(as: .closed, error: PitchError("closed")) }
  private func close(as status: Status, error: PitchError) {
    if Self.endsForGood.contains(error.code) || (variant != nil && error.code == "variant") { finalError = error }
    stopped = true
    joined = false
    generation += 1
    reader?.cancel()
    retry?.cancel()
    pinger?.cancel()
    joinTimer?.cancel()
    logTimer?.cancel()
    rateTimer?.cancel()
    socket?.close()
    socket = nil
    for id in Array(sets.keys) { finish(&sets, id, .failure(error)) }
    for id in Array(moving.keys) { finish(&moving, id, .failure(error)) }
    for id in Array(starts.keys) { finish(&starts, id, .failure(error)) }
    let waits = afterJoin
    afterJoin.removeAll()
    for wait in waits { wait.resume(throwing: error) }
    setStatus(status)
  }
}

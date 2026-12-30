import Foundation
import KubbEngine

/// A headless pitch. Lobby, seat and engine rules are exclusively the engine's `pitch.*`;
/// this type owns the effects: socket writes, engine actions, the optimistic action
/// queue and its recovery, and the host's clock.
///
/// The pitch server keeps the lobby (`doc`, compare-and-set) and the match apart: a
/// match is its start info (`meta`), its first hash, and the actions after it, each
/// stored with the hash and snapshot after it. This member applies its own action at
/// once and sends it (`act`); it never waits for the answer before the next. Each
/// action not yet answered is `outstanding`, on top of the confirmed head. A peer's
/// action that arrives first wins: the outstanding ones are dropped (the pitch refuses
/// them too), the engine goes back to the head and plays the peer's action.
@MainActor public final class PitchController {
  /// `namesRefused`: the match on the pitch holds a name the game did not make (a forged
  /// start), so it is not shown or played here (NameWords.badMatch).
  /// `outOfStep` (engine 1.5.0): an action another member sent was refused, or a state
  /// the pitch offered could not be made again from the match's start (`outOfStep` says
  /// why); the match stays on the last good state and nothing more is sent for it.
  public enum State: String, Sendable {
    case lobby, match, versionMismatch, namesRefused, outOfStep, closed, failed
  }
  public let pitch: PitchClient
  /// The engines this pitch can run (one Lua state per major.minor, made lazily).
  public let engines: EngineShelf
  /// The engine the pitch runs on now: the match's own (`meta.engine`) once there is
  /// one this build carries, else the newest (kubb-engine docs/PITCH.md "Speaking down").
  public private(set) var engine: Engine
  /// The presence fields last announced (`pitch.announce`: `engine` and `engines`).
  public private(set) var announced: JSONText?
  public private(set) var state: State = .lobby
  public private(set) var mismatch: JSONText?
  public private(set) var lastError: String?
  /// The match on the pitch, its number, and the action number this member holds:
  /// the confirmed head plus its own outstanding actions.
  /// The race on the pitch, while it plays one, and the engine that draws it.
  package private(set) var lanes: LanePitch?
  package var raceEngine: Engine? { didSet { followGame() } }
  public var matchNumber: Int? { head?.n }
  /// The pitch plays this match itself (PROTOCOL.md section 5c): what this app plays ahead
  /// is held to the pitch's answer, and wherever the two differ the pitch's is taken.
  public var served: Bool { head != nil && pitch.served?.n == head?.n }
  /// This member's batons to go the pitch has not answered: shown once it has.
  private var togoSent: [(id: String, a: JSONText)] = []
  /// The pitch's count while it is for the throw to go this match is on now. When both miss,
  /// the next round's comes after the actions, or only once whoever is away is back: until
  /// then the last round's says nothing about this one (the web's `TogoCount.clock`).
  private var togoNow: ServedMatch.Togo? {
    pitch.served?.togo.flatMap { $0.round == togoRound ? $0 : nil }
  }
  private var togoRound: Int?
  /// The count both sides throw to, on this device's clock: `at` is nil while somebody is
  /// awaited. Nil when no throw to go is on.
  public var togoCount: (round: Int, at: Int?, now: Int, held: [String])? {
    guard served, let togo = togoNow else { return nil }
    return (togo.round, togo.at, pitch.serverMS, togo.held)
  }
  /// This member's baton to go is in, and waits for the other side's.
  public var togoIn: Bool {
    guard served, let side = playingSide else { return false }
    return !togoSent.isEmpty || togoNow?.held.contains(side) == true
  }
  public var sequence: Int { (head?.seq ?? 0) + outstanding.count }
  /// The confirmed head: the last action the pitch stored that this member has.
  public private(set) var head: (n: Int, seq: Int, h: String, over: Bool)?
  /// This member's actions sent and not yet answered, in order.
  public private(set) var outstanding: [Outstanding] = []
  /// This member's batons to go dropped by a rollback (two at once, the peer's first):
  /// each is taken again on top of the peer's (engine 1.4.0: a baton has no place in the
  /// order, and one already in is refused as "thrown", so a retry is harmless).
  private var droppedTogo: [JSONText] = []
  /// The match (`n`) the dropped batons were thrown in: only that match takes them again.
  private var droppedTogoMatch: Int?
  /// The pitch refused one of this member's actions for its sender (`why: "sender"`): no
  /// dropped baton is taken again until the members change, or a member the pitch does not
  /// let act for a side would send it again about once a second.
  /// The connected members (and host) when it was refused, and the match; nil when
  /// nothing is held. A later match is not held by it.
  private var togoSenderRefused: (members: [String], n: Int?)?
  public struct Outstanding: Sendable {
    public let id: String
    public let n, seq: Int
    public let a: JSONText
    public let h: String
    public let snap: String
    public let over: Bool
    var forMember: String? = nil
  }
  /// A START on its way.
  public private(set) var starting = false
  /// A START on its way or actions not yet answered.
  public var pending: Bool { starting || !outstanding.isEmpty }
  /// Peer actions played on this engine and matching their hash; whole matches taken from
  /// a join or resync; conflicts lost (own actions dropped for a peer's).
  public private(set) var applied = 0
  public private(set) var adoptions = 0
  public private(set) var conflicts = 0
  public private(set) var mayAct = false
  public private(set) var control = JSONText.null
  /// `control` was set for a match the pitch plays (`sameControl` does not compare that).
  private var controlServed = false
  public private(set) var need = JSONText.null
  public private(set) var lastCast: JSONText?

  // MARK: A match you do not have to trust (engine 1.5.0; docs/ONLINE.md)

  /// Why the match cannot go on here, while `state` is `.outOfStep`.
  public private(set) var outOfStep: OutOfStep?
  /// Watching a match joined part way on an engine that checks shared matches: no log from
  /// its start, so the head the pitch offered was taken through the strict door to be
  /// watched, never played on (kubb-engine docs/CLIENTS.md "1.5 on top", item 2).
  public private(set) var partWay = false
  /// Every action of this match from its start, in order, each with who sent it and the
  /// hash after it: what `rebuild` makes the match again from. Whole only from a start
  /// this member saw (`startSnap`).
  private var log: [(a: JSONText, from: String, h: String)] = []
  /// The match's first snapshot, as the host sent it and `rebuild` verified it; or, for a
  /// match the pitch sent no first snapshot of (started before its revision 2), its options
  /// (`meta.setup`), which `rebuild` makes it new from.
  private var startSnap: String?
  private var startSetup: JSONText?
  /// Every member who has been host during this match (`ctx.host` for a rebuild, and
  /// for actions replayed on a resume, whose host at the time this member did not hear).
  private var hosts: [String] = []
  /// Actions arriving with a resume (`joined`'s missed actions): the host each was sent
  /// under is any host of the match.
  private var replaying = false
  public enum Presentation {
    case restore(JSONNode)
    case apply(action: JSONText, match: JSONNode)
  }
  public var present: ((Presentation) throws -> Void)?
  /// The pitch's `ts` on the peer's action being presented (nil for a resumed one), so a
  /// watcher can let the aim before a throw play out first (`AimBuffer.holdFor`).
  public private(set) var remoteTs: Int?
  public var didReceive: ((PitchClient.Event) -> Void)?
  public var onClock: ((Int) -> Void)?
  /// This member's resignation was not taken and the match goes on (the web's `resignRefused`).
  public var resignRefused: (() -> Void)?
  /// The match as the engine's room calls take it: the start info (`meta`) with `n`,
  /// `seq`, `snap` (this member's state now), `hash`, `h0` and `over`. Nil in the lobby.
  public private(set) var match: JSONNode?
  /// The match's start info as the host sent it in `start`.
  public private(set) var meta: JSONNode?
  private var h0: String?
  /// The snapshot at the confirmed head (`head`), to go back to.
  private var headSnap: String?
  /// The last match number the pitch has had: the next START is this plus one.
  private var lastN = 0
  /// A `resync` was sent; nothing more is played until its `state`.
  public private(set) var awaitingState = false
  /// The engine's names door (the newest's words): every name this pitch shows, writes or
  /// starts a match with is checked through it (docs/ONLINE.md "Names").
  public private(set) lazy var names = Names(engine: engines.newest)
  private var observation: UUID?
  private var clock: Task<Void, Never>?
  private var lastAim: JSONText?
  private var lastAimAt = 0
  private var aimCount = 0
  /// An observer (`?observe=1`, the web's docs/OBSERVER.md): a member with no seat
  /// that never acts, never writes the document and is never host (the pitch decides).
  public let observing: Bool
  static let noSeat = JSONText(#"{"sides":[],"cpu":false}"#)
  /// Aim is cast at most this often while it changes (15 a second; the pitch takes 16).
  public static let aimEvery = 66

  // MARK: Sliced throws (engine 1.7.0; kubb-engine docs/CLIENTS.md "1.7.0: sliced throws")

  /// The engine computes another member's throw (`applyFrom` with the check), this member's
  /// own as the pitch takes it, and a `rebuild`, a slice at a time where it can (its
  /// `slices`): the owner pumps it every frame (`pump`; OnlinePitch). Off (the default for a
  /// headless controller), every call is computed whole, as before.
  public var slicing = false
  /// The engine's milliseconds a slice (`Engine.sliceBudgetMs`; a test may make it smaller).
  public var sliceBudgetMs = Engine.sliceBudgetMs
  /// The call in flight: the rest of what it does with its complete answer, and (a
  /// rebuild) what an engine error in one of its slices means, as it would at the call.
  private struct Job {
    /// The pitch's own, or a race's, which runs on the screen's.
    let engine: Engine
    let then: (JSONNode) throws -> Void
    let failed: ((Error) throws -> Void)?
  }
  private var job: Job?
  /// Pitch events that came while a job was in flight, handled in order once it is complete
  /// (the match cannot change under it; kubb-engine docs/SESSION.md "While it is in flight").
  private var heldEvents: [PitchClient.Event] = []
  /// The rest of a call that started the job (`later`), run as soon as it is complete.
  private var afterJob: [() throws -> Void] = []
  /// `refreshSeat` waits in `afterJob` for the job in flight.
  private var seatWaiting = false
  /// This member's own actions waiting for the engine (`submit`): taken in order once no
  /// job is in flight and the events held meanwhile are handled.
  private var ownWaiting: [() -> Void] = []
  /// A job is in flight on the pitch's engine.
  public var inFlight: Bool { job != nil }
  /// A job ended (complete or failed) and everything that waited for it has run: what it
  /// made is the owner's to show now (OnlinePitch puts the rebuilt match on the screen).
  /// Called once a job, whoever ran its last slice: a frame's `pump`, the presence clock's
  /// (`tick`, which a slow frame leaves to finish it) or `finishFlight`.
  public var jobEnded: (() -> Void)?
  /// The engine's figures for the last job that completed: its longest slice (ms) and its
  /// slices.
  public private(set) var lastFlight: JSONText?

  /// `method` with `args`, sliced when this controller slices and the engine can, then
  /// `then` with its complete answer: at once when the call completed in its first slice
  /// (or is not sliced), else when `pump` or `finishFlight` completes it. `failed` takes an
  /// engine error from a later slice as the caller would take it from the call (without
  /// it, the pitch fails).
  private func sliced(
    _ method: String, _ args: JS, on other: Engine? = nil, failed: ((Error) throws -> Void)? = nil,
    then: @escaping (JSONNode) throws -> Void
  ) throws {
    let engine = other ?? engine
    if slicing {
      let out = try JSONNode.parse(engine.call(method, json: Engine.slicing(args.ascii, ms: sliceBudgetMs)))
      if out["inFlight"]?.bool == true {
        job = Job(engine: engine, then: then, failed: failed)
        return
      }
      return try then(out)
    }
    try then(JSONNode.parse(engine.call(method, json: args.ascii)))
  }

  /// `f` now, or once the job in flight is complete.
  private func later(_ f: @escaping () throws -> Void) throws {
    if job != nil { afterJob.append(f) } else { try f() }
  }

  /// One slice of the job in flight, of `budgetMs` on the host's clock (`Engine.sliceBudgetMs`):
  /// the milliseconds it took (0 with none in flight), so the frame's other work can take the
  /// rest of the frame's budget.
  @discardableResult public func pump(budgetMs: Double? = nil) -> Double {
    guard let engine = job?.engine else { return 0 }
    let budgetMs = budgetMs ?? sliceBudgetMs
    let t0 = DispatchTime.now().uptimeNanoseconds
    do {
      let out = try JSONNode.parse(engine.call("advance", json: Engine.budget(budgetMs)))
      if out["inFlight"]?.bool != true { settle(.success(out)) }
    } catch {
      settle(.failure(error))
    }
    return Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000
  }

  /// Every job in flight completed now, with no budget (the app leaving the screen, the
  /// pitch closing), and everything that waited for it, this member's own actions among
  /// them: what they send is in the pitch client's outbox when this returns.
  public func finishFlight() {
    while let engine = job?.engine {
      do { settle(.success(try JSONNode.parse(engine.call("finish")))) } catch { settle(.failure(error)) }
    }
  }

  /// The job's end: its answer (or the error from its last slice), what waited for it, the
  /// events held meanwhile and this member's own actions, in that order.
  private func settle(_ result: Result<JSONNode, Error>) {
    guard let j = job else { return }
    job = nil
    // after the job's answer, what waited for it and the events held meanwhile (or its
    // failure): the last piece of what it changes is in place
    defer { jobEnded?() }
    do {
      switch result {
      case .success(let out):
        lastFlight = out["flight"]?.raw
        // the job went with its session (a restore): nothing to complete
        if out["idle"]?.bool != true { try j.then(out) }
      case .failure(let error):
        guard let failed = j.failed else { throw error }
        try failed(error)
      }
      while job == nil, !afterJob.isEmpty { try afterJob.removeFirst()() }
    } catch {
      failJob(error)
      return
    }
    drainWaiting()
  }

  /// With no job in flight: the events held meanwhile, then this member's own actions, each
  /// stopping where one starts a job of its own.
  private func drainWaiting() {
    while job == nil, !heldEvents.isEmpty { receive(heldEvents.removeFirst()) }
    while job == nil, !ownWaiting.isEmpty { ownWaiting.removeFirst()() }
  }

  private func failJob(_ error: Error) {
    job = nil
    afterJob = []
    seatWaiting = false
    lastError = String(describing: error)
    state = .failed
    mayAct = false
    heldEvents = []
    // this member's actions waiting are answered (not taken)
    let waiting = ownWaiting
    ownWaiting = []
    for w in waiting { w() }
  }

  public init(pitch: PitchClient, engines: EngineShelf) throws {
    self.pitch = pitch
    self.engines = engines
    observing = pitch.observing
    engine = engines.newest
    observation = pitch.observe { [weak self] in self?.receive($0) }
    pitch.cursor = { [weak self] in
      guard let self, let head = self.head, self.state == .match || self.state == .versionMismatch
      else { return nil }
      return (head.n, head.seq)
    }
    try announce()
  }

  /// A pitch on one engine only.
  public convenience init(pitch: PitchClient, engine: Engine) throws {
    try self.init(pitch: pitch, engines: EngineShelf(engine: engine))
  }

  /// Starts the wire and a 200 ms presence clock. Call close when the owner ends.
  public func connect() {
    pitch.connect()
    guard clock == nil else { return }
    clock = Task { [weak self, time = pitch.clock] in
      while !Task.isCancelled {
        do { try await time.sleep(for: .milliseconds(200)) } catch { return }
        self?.tick()
      }
    }
  }
  public func close() {
    clock?.cancel()
    clock = nil
    // a job in flight completes (its Lua state takes calls again), and what this member
    // made goes into the outbox first; no pitch event is handled now
    heldEvents = []
    finishFlight()
    if let observation {
      pitch.removeObserver(observation)
      self.observation = nil
    }
    pitch.close()
    state = .closed
    mayAct = false
  }

  /// One of the engine's pitch calls (`pitch.<name>`, kubb-engine docs/PITCH.md) on the
  /// match's engine. Engine 0.13 renamed the module; `room.` was the spelling only the
  /// engines before it needed, and none is carried (docs/ENGINES.md).
  public func pitchCall(_ name: String, _ args: [(String, JS)] = []) throws -> JSONNode {
    try Self.pitchCall(engine, name, args)
  }
  /// A pitch call of the newest engine: the calls for several engines in one room
  /// (`engineFor`, `carried`, `announce`, `speakAs`, `compareEngines`) are only there.
  public func newestCall(_ name: String, _ args: [(String, JS)] = []) throws -> JSONNode {
    try Self.pitchCall(engines.newest, name, args)
  }
  private static func pitchCall(_ engine: Engine, _ name: String, _ args: [(String, JS)]) throws
    -> JSONNode
  {
    let result = try JSONNode.parse(engine.call("pitch." + name, json: JS.object(args).ascii))
    guard let value = result["value"] else { throw PitchError("engine-result") }
    return value
  }

  private var carriesJS: JS { .array(engines.carried.map(JS.string)) }

  /// The engine the lobby's options are read and set on: the room's engine counting
  /// this member, when this build carries it, else the newest. A room whose next match
  /// is on 0.8 offers 0.8's options, so nothing is offered that its match would not take.
  public func lobbyEngine() -> Engine {
    guard let mm = try? roomEngine(counting: true)["engine"]?.string, engines.carries(mm),
      let e = try? engines.engine(mm)
    else { return engines.newest }
    return e
  }

  /// Every match option the room holds, defaults filled in, on the lobby's engine:
  /// `pitch.optionsOf` (since 0.9: `options`' five and the engine's own from the
  /// document's `settings`, kubb-engine docs/PITCH.md difference 9), or on an older
  /// engine, which has no such call, `lobbyOf`'s `options`.
  public func roomOptions(_ doc: JSONText) throws -> [String: String] {
    let on = lobbyEngine()
    let all =
      try (try? Self.pitchCall(on, "optionsOf", [("doc", .raw(doc))]))
      ?? Self.pitchCall(on, "lobbyOf", [("doc", .raw(doc))])["options"]
    return Dictionary(
      uniqueKeysWithValues: (all?.members ?? []).compactMap { k, v in v.string.map { (k, $0) } })
  }

  /// The options the host may set (`MATCH_OPTIONS` of the lobby's engine) as raw JSON
  /// rows `[id, label, [[value, label]]]`.
  public func optionRows() throws -> JSONNode {
    let rows = try Self.pitchCall(lobbyEngine(), "constants", [])["MATCH_OPTIONS"]
    return try rows ?? JSONNode.parse("[]")
  }

  /// The lobby's card for `scene` (the lobby engine's `optionRows`, since 0.14): the Scene
  /// row first, a Surface row only where the scene leaves one, no Kubbs row while no scene
  /// allows two sets, `{ scene, rows, defaults }`. An engine before 0.14 has no such call:
  /// nil, and the caller walks `optionRows()`. Since 1.13.1 it is asked for a shared
  /// pitch's card (`pitch: true`), which ends with the Games row (one game, best of 3, 5
  /// or 7); an older engine ignores the field.
  public func optionRows(scene: String) -> JSONNode? {
    guard
      let card = try? Self.pitchCall(
        lobbyEngine(), "optionRows", [("scene", .string(scene)), ("pitch", .bool(true))]),
      card["rows"] != nil
    else { return nil }
    return card
  }

  /// A setting the newest engine offers and the lobby's engine does not (the web's
  /// `newerRows`, docs/ENGINES.md "Engines 3.2 and 3.3 together"): a pitch plays on the
  /// newest engine every seated player carries, so one player with only an older Throwing
  /// Wood makes it an older pitch, and a newer setting (Kubb Stacking, engine 3.3) cannot
  /// be played there. Shown as not on this pitch, never left out without a word.
  public struct NewerRow: Equatable, Sendable {
    public let id, label: String
    /// The document holds it set away from its default (read by the newest engine, which
    /// knows where it is kept): the lobby says it is off for this game.
    public let on: Bool
    public init(id: String, label: String, on: Bool) {
      self.id = id
      self.label = label
      self.on = on
    }
  }

  /// The rows of `newest` (the newest engine's card, `[id, label, choices]`) that `room`
  /// (the lobby engine's) lacks, the scene and `hidden` left out; `held` the options the
  /// newest reads from the document, `defaults` its OPTION_DEFAULTS. Pure, for the tests.
  nonisolated public static func newerRows(
    newest: [[JSONNode]], room: [[JSONNode]], held: [String: String], defaults: [String: String],
    hidden: Set<String>
  ) -> [NewerRow] {
    let have = Set(room.compactMap { $0.first?.string })
    return newest.compactMap { row in
      guard let id = row.first?.string, id != "scene", !have.contains(id), !hidden.contains(id) else { return nil }
      let label = row.count > 1 ? (row[1].string ?? id) : id
      let on = held[id].map { v in defaults[id].map { $0 != v } ?? false } ?? false
      return NewerRow(id: id, label: label, on: on)
    }
  }

  /// The newer rows for this pitch's next game on `scene` (empty on a pitch that plays the
  /// newest), `hidden` the rows the lobby never shows.
  public func newerRows(_ doc: JSONText, scene: String, hidden: Set<String>) -> [NewerRow] {
    let room = lobbyEngine()
    let newest = engines.newest
    guard room !== newest else { return [] }
    func rows(_ e: Engine) -> [[JSONNode]] {
      let card = try? Self.pitchCall(e, "optionRows", [("scene", .string(scene)), ("pitch", .bool(true))])
      return (card?["rows"]?.items ?? []).map(\.items)
    }
    let all = rows(newest)
    guard !all.isEmpty else { return [] }
    let held = (try? Self.pitchCall(newest, "optionsOf", [("doc", .raw(doc))]))?.members ?? []
    let defaults = (try? Self.pitchCall(newest, "constants", []))?["OPTION_DEFAULTS"]?.members ?? []
    func strings(_ m: [(String, JSONNode)]) -> [String: String] {
      Dictionary(m.compactMap { k, v in v.string.map { (k, $0) } }, uniquingKeysWith: { a, _ in a })
    }
    return Self.newerRows(
      newest: all, room: rows(room), held: strings(held), defaults: strings(defaults), hidden: hidden)
  }

  /// The newest engine's major.minor (the version a newer setting needs).
  public var newestMinor: String { engines.carried.first ?? "" }

  /// The lobby's engine takes a scene (`scene` in its OPTION_DEFAULTS, since 0.9): the
  /// host may pick one, written to the room's `settings.scene`. On 0.8 or 0.7 none is
  /// offered and the pitch is drawn as the day.
  /// From engine 3.0 the scene is the pitch's, written once by `setPitch` when it is made
  /// (`lobbyPitchFixed`), and the host's `setOptions` takes none: false there.
  public func lobbyTakesScene() -> Bool {
    guard !lobbyPitchFixed() else { return false }
    return (try? Self.pitchCall(lobbyEngine(), "constants", [])["OPTION_DEFAULTS"]?["scene"]) != nil
  }
  /// Whether the lobby's engine holds the pitch's own fields (scene, who can join, name)
  /// apart from the game's options (engine 3.0, `pitchFixed`; the web's lobby.js): such a
  /// pitch is made with `setPitch` and they never change after.
  public func lobbyPitchFixed() -> Bool { Self.fixesPitch(lobbyEngine()) }
  /// The engine fixes a pitch's own fields when it is made (3.0, `pitchFixed`): START A
  /// PITCH then makes it through the api first (the pitch record).
  public static func fixesPitch(_ engine: Engine) -> Bool {
    (try? pitchCall(engine, "features", [])["pitchFixed"]?.bool) == true
  }
  /// Whether the lobby's engine gives a person a throw of their own (engine 1.3's
  /// `THROW_LEVELS`): the lobby shows each player's beside the name only then.
  public func lobbyTakesThrow() -> Bool {
    (try? Self.pitchCall(lobbyEngine(), "constants", [])["THROW_LEVELS"]) != nil
  }

  /// A new pitch this member hosts (version 0, no document yet): its lobby, and in it
  /// the options the host last picked in a lobby (the web's `pitchOptions`, set on a new
  /// pitch in its pitch.js `onReady`). Only what the lobby's engine takes goes in
  /// (`takenOptions`): a key in its `MATCH_OPTIONS` with one of its values, and `scene`
  /// where it takes a scene. Never a pitch someone else hosts or one that already has a
  /// document. False when it was not this member's to make.
  /// `name`: a pitch's own name on an engine before 3.0 (`PitchNaming.with`); nothing
  /// passes one since 3.0 spins none (web #408).
  /// `made`: a pitch made through the api (3.0, the pitch record): the pitch server wrote
  /// its lobby from the record, so this writes the game's options and `setPitch` with the
  /// record's own fields (they match, so nothing is refused `fixed`), into the document it
  /// finds (the web's pitch.js `made`).
  @discardableResult public func prepareLobby(
    options kept: [String: String], name: String? = nil, made: PitchMade? = nil
  ) async throws -> Bool {
    guard !observing else { return false }
    return try await pitch.update { [self] doc in
      guard doc == .null || made != nil, pitch.isHost else { return nil }
      let lobby = try pitchCall("lobbyOf", [("doc", .raw(doc))])
      // the throw to go is on by default (the product's call, 2026-11-26): the engine's
      // absent is off, so a new pitch says on unless the host last turned it off
      var kept = kept
      if kept["togo"] == nil { kept["togo"] = "on" }
      var taken = try takenOptions(kept)
      // engine 3.0: the scene is the pitch's, written below with setPitch, not an option
      let fixed = lobbyPitchFixed()
      let scene = fixed ? (made?.scene ?? taken.removeValue(forKey: "scene")) : nil
      if fixed { taken["scene"] = nil }
      var out = lobby.raw
      if !taken.isEmpty {
        let set = try Self.pitchCall(
          lobbyEngine(), "setOptions",
          [
            ("doc", .raw(lobby.raw)),
            ("options", .object(taken.sorted { $0.key < $1.key }.map { ($0.key, JS.string($0.value)) })),
          ])
        if !set.isNull { out = set.raw }
      }
      if fixed {
        // the pitch's own fields on the document's first write (the web's pitch.js
        // `made`): its scene settles the surface, set and wind; each field only when valid
        var fields = [(String, JS)]()
        if let scene { fields.append(("scene", .string(scene))) }
        if let open = made?.open { fields.append(("open", .bool(open))) }
        // only the record's typed name: nothing is spun (web #408)
        if let name = made?.name { fields.append(("name", .string(name))) }
        if let tag = made?.tag { fields.append(("tag", .string(tag))) }
        if !fields.isEmpty {
          let set = try Self.pitchCall(
            lobbyEngine(), "setPitch", [("doc", .raw(out)), ("pitch", .object(fields))])
          if !set.isNull { out = set.raw }
        }
      } else if let name, let named = PitchNaming.with(engines.newest, lobby: try JSONNode.parse(out), name: name) {
        out = named
      }
      return out
    } != nil
  }

  /// The kept options the lobby's engine takes: each `MATCH_OPTIONS` key with one of
  /// its own values (Computer only from 0.9), and `scene` only where the engine takes
  /// a scene (the client checks the id is one it offers). Anything else is dropped.
  public func takenOptions(_ kept: [String: String]) throws -> [String: String] {
    var taken = [String: String]()
    let rows = try optionRows().items
    for row in rows {
      let fields = row.items
      guard fields.count >= 3, let key = fields[0].string, let v = kept[key],
        fields[2].items.contains(where: { $0.items.first?.string == v })
      else { continue }
      taken[key] = v
    }
    // best of (engine 1.13.1): the Games row is the pitch's own, not a MATCH_OPTIONS row;
    // the length the host last picked (the web's pitch.js), which an older engine ignores
    if let games = kept["games"], ["3", "5", "7"].contains(games) { taken["games"] = games }
    // Older engines accepted a scene before they listed it in MATCH_OPTIONS.
    if let scene = kept["scene"], !rows.contains(where: { $0.items.first?.string == "scene" }),
      lobbyTakesScene() || lobbyPitchFixed()
    {
      taken["scene"] = scene
    }
    return taken
  }

  /// The room's engine (`pitch.engineFor`): the newest major.minor the host and every
  /// player carry, `{ engine | null, missing, unknown }`. With `counting` this member
  /// is counted too, carrying what this build carries.
  public func roomEngine(counting: Bool = false) throws -> JSONNode {
    var args: [(String, JS)] = [
      ("doc", .raw(pitch.document)), ("members", pitch.membersJSON),
      ("host", pitch.host.map(JS.string) ?? .null),
    ]
    if counting { args += [("me", .string(pitch.you)), ("carries", carriesJS)] }
    return try newestCall("engineFor", args)
  }

  /// What a member carries, from its presence (`pitch.carried`), newest first.
  public func carried(by id: String?) throws -> [String] {
    let me = pitch.members.first { $0["id"]?.string == id }?["me"]?.raw ?? .null
    return try newestCall("carried", [("me", .raw(me))]).items.compactMap(\.string)
  }

  /// Speak down (kubb-engine docs/PITCH.md "Speaking down"): announce every engine this
  /// build carries, with `engine` the room's engine counting this member, marked
  /// `+engines`, so a client that carries one sees a match. Sent again only when it
  /// changes; before the room is known it is the newest.
  public func announce() throws {
    sayName()
    let mm = try roomEngine(counting: true)["engine"]
    let fields = try newestCall("announce", [("carries", carriesJS), ("engine", .raw(mm?.raw ?? .null))])
    guard fields.kind == .object, fields.raw != announced else { return }
    announced = fields.raw
    pitch.setMe(fields.members.map { ($0.key, JS.raw($0.value.raw)) })
  }
  private func call(_ name: String, _ args: JS? = nil) throws -> JSONNode {
    try JSONNode.parse(engine.call(name, json: args?.ascii ?? ""))
  }
  /// This member's presence: its name, a generated one (the device's), sent as it is;
  /// anything else is never sent (the pitch server would drop it), and its throw (engine
  /// 1.3, `me.throw`: easy, standard or hard, which the lineup gives its player entry;
  /// pitch/lobby.lua). An engine before 1.3 reads no `throw` and changes nothing with it.
  public func setMe(name: String, throw level: String? = nil) throws {
    rename(name)
    if let level, ["easy", "standard", "hard"].contains(level) {
      pitch.setMe([("throw", .string(level))])
    }
    try announce()
  }

  // MARK: - Names and the 1.13 engine (the web's src/net/pitch-names.js)

  /// The device's name (a generated one), as this member last chose it; and what was last
  /// sent for it, which may be its classic words (`wireName`).
  private var deviceName: String?
  private var sentName: String?

  /// The device's name changed (Settings, the name row): sent as `wireName` has it.
  public func rename(_ name: String) {
    guard names.valid(.player, name).ok else { return }
    deviceName = name
    sayName()
  }

  /// May a name with a themed word (engine 2.1) go on this pitch now: the next match's
  /// engine has them and so does every other member (the newest each carries). False
  /// until the pitch is open. The web's themesSafe.
  public func themesSafe() -> Bool {
    guard pitch.status == .open, let mm = try? roomEngine()["engine"]?.string,
      Names.themedEngine(mm)
    else { return false }
    return pitch.members.allSatisfy { m in
      let id = m["id"]?.string
      return id == pitch.you || Names.themedEngine((try? carried(by: id))?.first)
    }
  }

  /// (3.0) May a typed name go on this pitch now: the next match's engine takes typed
  /// names and so does every other member's newest. The web's typedSafe.
  public func typedSafe() -> Bool {
    guard pitch.status == .open, let mm = try? roomEngine()["engine"]?.string,
      Names.typedEngine(mm)
    else { return false }
    return pitch.members.allSatisfy { m in
      let id = m["id"]?.string
      return id == pitch.you || Names.typedEngine((try? carried(by: id))?.first)
    }
  }

  /// A name as this member sends it onto the pitch: in classic words (`names.fallback`)
  /// unless `themesSafe`, so a 2.0 app on engine 1.13.10 never meets a themed word; a
  /// typed name (3.0, the signed card's) as it is only when `typedSafe`, else the engine's
  /// generated stand-in for it. The web's pitchSafeName.
  public func wireName(_ text: String, _ kind: NameKind = .player) -> String {
    if !names.passes(kind, text) { return typedSafe() ? text : names.classic(kind, text) }
    return themesSafe() ? text : names.classic(kind, text)
  }

  /// (3.0) The signed-in card's name when it is a typed one: this member's name on the
  /// pitch in place of the device's (PROTOCOL.md 6b; the pitch keeps it only from the
  /// card). Nil for a guest or a generated card name (that is the device's name too).
  public var cardName: String? {
    didSet { if cardName != oldValue { sayName() } }
  }

  /// Send the name again when what the pitch may take changed (a member on 1.13 came or
  /// went, the next match's engine moved): only when it differs from what was last sent.
  /// The web's sayName. A watcher's too: it is shown by name in the watchers' row, as the
  /// web's watcher's is.
  private func sayName() {
    guard let own = cardName ?? deviceName else { return }
    let w = wireName(own)
    guard w != sentName else { return }
    sentName = w
    pitch.setMe([("name", .string(w))])
  }
  /// The member's throw as its presence says (absent: Standard), for the lobby's line.
  public func throwOf(_ id: String?) -> String? {
    pitch.members.first { $0["id"]?.string == id }?["me"]?["throw"]?.string
  }

  @discardableResult public func reduce(_ name: String, fields: [(String, JS)] = []) async throws
    -> Bool
  {
    // An observer writes nothing to the document.
    if observing { throw PitchError("observer") }
    // Only these host reducers are exposed; seat and sync decisions remain in Lua. The
    // computer seats' four (engine 0.17, docs/PITCH.md "Computer seats") are the host's.
    // `backToLobby` is any player's since engine 1.13.1 (PLAY AGAIN, NEXT GAME and LOBBY on
    // the winner card): the pitch server takes a player's lobby write once the match is over.
    let hostOnly = Self.seatReducers + ["setOptions", "setAccess", "pruneTeams"]
    if hostOnly.contains(name), !pitch.isHost { throw PitchError("not-host") }
    guard (hostOnly + ["joinTeam", "backToLobby"]).contains(name) else {
      throw PitchError("bad-reducer")
    }
    return try await pitch.update { [self] doc in
      if hostOnly.contains(name), !pitch.isHost { return nil }
      var args = fields.filter { $0.0 != "doc" && $0.0 != "id" }
      if name == "joinTeam" { args.append(("id", .string(pitch.you))) }
      // a seat reducer's `id` is the seat's, never a member's (engine 0.17)
      if Self.seatReducers.contains(name) { args = args.map { $0.0 == "seat" ? ("id", $0.1) : $0 } }
      // options are set on the engine they are offered from (`lobbyEngine`)
      let on = name == "setOptions" ? lobbyEngine() : engine
      let value = try Self.pitchCall(on, name, [("doc", .raw(doc))] + args)
      return value.isNull ? nil : value.raw
    } != nil
  }
  /// The host's pick of what is played here next, between matches: everyone keeps their
  /// seat. A match that just ended is left for the lobby in the same write (the web's
  /// `playNext`, src/net/pitch.ts). False when nothing changed.
  /// `scene` is the host's own for Kubb: a mode's place is dropped with the mode.
  public func playNext(_ game: PitchGame, scene: String? = nil, win: String?) async throws -> Bool {
    // within a mode the engine reads no game as the one played now: the first is named
    var pick: [(String, JS)] = [("variant", .string(game.variant ?? "kubb"))]
    if game.variant == "speed" { pick.append(("game", .string(game.game ?? PitchGame.first))) }
    if game.variant == nil, let scene { pick.append(("scene", .string(scene))) }
    return try await next(pick, win: win)
  }
  /// The host's other scene for what is played here, between matches.
  public func playScene(_ id: String) async throws -> Bool { try await next([("scene", .string(id))], win: nil) }
  private func next(_ pick: [(String, JS)], win: String?) async throws -> Bool {
    guard !observing, pitch.isHost else { throw PitchError("not-host") }
    return try await pitch.update { [self] doc in
      guard pitch.isHost else { return nil }
      var lobby = doc
      if try Self.started(doc) {
        guard let n = try JSONNode.parse(doc)["n"]?.int else { return nil }
        var args: [(String, JS)] = [("doc", .raw(doc)), ("n", .int(n))]
        if let win { args.append(("win", .string(win))) }
        let left = try Self.pitchCall(engines.newest, "backToLobby", args)
        guard !left.isNull else { return nil }
        lobby = left.raw
      }
      let next = try Self.pitchCall(engines.newest, "setGame", [("doc", .raw(lobby)), ("game", .object(pick))])
      return next.isNull ? nil : next.raw
    } != nil
  }
  /// The host takes a member off the pitch (the pitch protocol's revision 2, `kick`): it
  /// is closed and refused for the pitch's life. Never itself, never as an observer.
  @discardableResult public func kick(_ member: String) -> Bool {
    guard !observing else { return false }
    return pitch.kick(member)
  }
  public func joinTeam(_ side: String?) async throws {
    _ = try await reduce("joinTeam", fields: [("side", side.map(JS.string) ?? .null)])
  }
  /// The games begun on this pitch, by its document.
  public var gamesBegun: Int { (try? JSONNode.parse(pitch.document))?["n"]?.int ?? 0 }
  /// A place for this player on the side with fewer, `most` a side; false when they have one,
  /// both are full or a match runs. The side is read from the document each try is written on
  /// (two may come at once; the web's `freeSide`).
  @discardableResult public func takePlace(most: Int) async throws -> Bool {
    guard !observing else { return false }
    return try await pitch.update { [self] doc in
      let node = try JSONNode.parse(doc)
      func people(_ side: String) -> [String] { (node["teams"]?[side]?.items ?? []).compactMap(\.string) }
      let a = people("A"), b = people("B")
      guard node["started"]?.bool != true, !(a + b).contains(pitch.you) else { return nil }
      let side = b.count < a.count ? "B" : "A"
      guard min(a.count, b.count) < most else { return nil }
      let value = try Self.pitchCall(
        engine, "joinTeam", [("doc", .raw(doc)), ("id", .string(pitch.you)), ("side", .string(side))])
      return value.isNull ? nil : value.raw
    } != nil
  }
  /// The host's MOVE TO TEAM on a player's sheet (the 3.0 polish's LobbySheets board; the
  /// web's pitch.js `moveMember`): that member to `side`, as their own JOIN would, through
  /// the engine's `joinTeam`, which decides every rule (six a side, no match running).
  /// Never yourself (that is JOIN), never as an observer or a member who is not the host.
  @discardableResult public func moveMember(_ id: String, to side: String) async throws -> Bool {
    guard !observing, pitch.isHost, id != pitch.you, side == "A" || side == "B" else { return false }
    return try await pitch.update { [self] doc in
      guard pitch.isHost else { return nil }
      let value = try Self.pitchCall(
        engine, "joinTeam", [("doc", .raw(doc)), ("id", .string(id)), ("side", .string(side))])
      return value.isNull ? nil : value.raw
    } != nil
  }

  // MARK: - Computer seats (engine 0.17, docs/PITCH.md "Computer seats"; the web's pitch.js)

  /// The host's seat reducers: a seat added, re-levelled, moved or removed is a document
  /// write like a team change, through the engine's own reducer, which decides every rule
  /// (the host's only, while no match runs, six a team, a level a seat may have).
  static let seatReducers = ["addComputer", "setComputerLevel", "moveComputer", "removeComputer"]

  /// Is `id` a computer seat's id (`pitch.isSeat`)? Never a member's.
  public func isSeat(_ id: String?) -> Bool {
    guard let id else { return false }
    if let v = seatIds[id] { return v }
    let v = (try? pitchCall("isSeat", [("id", .string(id))]))?.bool == true
    seatIds[id] = v
    return v
  }
  private var seatIds: [String: Bool] = [:]

  /// The host adds a computer player last in `side`'s throwing order at `level`, with no
  /// name (engine 3.0.3: the lineup names it, "Club Bot" when every member takes bot
  /// names; kubb-engine docs/CLIENTS.md "3.0.3"). The new seat's id, or nil when the
  /// engine refused it (a full side, a match running, not the host).
  @discardableResult public func addComputer(side: String, level: String = "club") async throws -> String? {
    guard !observing, pitch.isHost else { return nil }
    var added: String?
    let landed =
      try await pitch.update { [self] doc in
        added = nil
        guard pitch.isHost else { return nil }
        var args: [(String, JS)] = [("doc", .raw(doc)), ("side", .string(side)), ("level", .string(level))]
        // the carried 1.13 engine names a new seat only from a seed (it refuses one with
        // neither seed nor name): a host back in the lobby after a 1.13 match (Codex on #251)
        if Engine.majorMinor(engine.engineVersion) != Engine.majorMinor(Engine.newest) {
          args.append(("seed", .int(Int.random(in: 0..<2_147_483_648))))
        }
        let before = Set(Self.computers(of: try pitchCall("lobbyOf", [("doc", .raw(doc))])).keys)
        let value = try pitchCall("addComputer", args)
        if value.isNull { return nil }
        added = Self.computers(of: try pitchCall("lobbyOf", [("doc", .raw(value.raw))])).keys.first {
          !before.contains($0)
        }
        return value.raw
      } != nil
    return landed ? added : nil
  }
  /// A seat's level (`setComputerLevel`). False when nothing changed.
  @discardableResult public func setComputerLevel(_ id: String, _ level: String) async throws -> Bool {
    try await reduce("setComputerLevel", fields: [("seat", .string(id)), ("level", .string(level))])
  }
  /// A seat to `side` at place `index` in its order (nil: last), the same side reorders
  /// (`moveComputer`). False when it did not move.
  @discardableResult public func moveComputer(_ id: String, side: String, index: Int?) async throws -> Bool {
    try await reduce(
      "moveComputer", fields: [("seat", .string(id)), ("side", .string(side)), ("index", index.map(JS.int) ?? .null)])
  }
  /// A seat off its team (`removeComputer`).
  @discardableResult public func removeComputer(_ id: String) async throws -> Bool {
    try await reduce("removeComputer", fields: [("seat", .string(id))])
  }

  /// The host's Shuffle teams (3.1, the pitch menu; the web's pitch.js `shuffleTeams`):
  /// the same people and bots dealt to the two sides at random, each side keeping its
  /// size, through the engine's own reducers (`joinTeam`, `moveComputer`), which decide
  /// every rule. Everyone off, the bots to their places in passes (a bot goes only to a
  /// side with room), then the people. True when the teams were dealt again; false when
  /// the deal could not be seated as dealt, and then nothing changes; nil when there was
  /// nothing to write (not the host, an observer, a deal the same as before).
  @discardableResult public func shuffleTeams(
    deal: @escaping ([String: [String]]) -> [String: [String]] = { LobbyPlan.shuffled($0) }
  ) async throws -> Bool? {
    guard !observing, pitch.isHost else { return nil }
    var stuck = false
    let written = try await pitch.update { [self] doc in
      stuck = false
      guard pitch.isHost else { return nil }
      @MainActor func teams(_ d: JSONText) throws -> [String: [String]] {
        let l = try pitchCall("lobbyOf", [("doc", .raw(d))])
        return [
          "A": l["teams"]?["A"]?.items.compactMap(\.string) ?? [],
          "B": l["teams"]?["B"]?.items.compactMap(\.string) ?? [],
        ]
      }
      var d = doc
      @MainActor func run(_ name: String, _ args: [(String, JS)]) throws -> Bool {
        let value = try pitchCall(name, [("doc", .raw(d))] + args)
        if value.isNull { return false }
        d = value.raw
        return true
      }
      let now = try teams(doc)
      // a deal with the same people and bots on each side changes nothing a player sees,
      // yet rejoining the people would start a new series: deal again (one person a side
      // draws the same half the time), and write nothing if it never differs
      func same(_ a: [String: [String]]) -> Bool {
        ["A", "B"].allSatisfy { Set(a[$0] ?? []) == Set(now[$0] ?? []) }
      }
      var to = deal(now)
      for _ in 0..<8 where same(to) { to = deal(now) }
      if same(to) { return nil }
      for id in (now["A"] ?? []) + (now["B"] ?? []) where !isSeat(id) {
        _ = try run("joinTeam", [("id", .string(id)), ("side", .null)])
      }
      @MainActor func sideNow(_ id: String) throws -> String? {
        let t = try teams(d)
        return t["A"]?.contains(id) == true ? "A" : t["B"]?.contains(id) == true ? "B" : nil
      }
      var moved = true
      while moved {
        moved = false
        for side in ["A", "B"] {
          for id in to[side] ?? [] where isSeat(id) {
            if try sideNow(id) == side { continue }
            if try run("moveComputer", [("id", .string(id)), ("side", .string(side)), ("index", .null)]) {
              moved = true
            }
          }
        }
      }
      for side in ["A", "B"] {
        for (i, id) in (to[side] ?? []).enumerated() where isSeat(id) {
          _ = try run("moveComputer", [("id", .string(id)), ("side", .string(side)), ("index", .int(i))])
        }
      }
      for side in ["A", "B"] {
        for id in to[side] ?? [] where !isSeat(id) {
          _ = try run("joinTeam", [("id", .string(id)), ("side", .string(side))])
        }
      }
      // every player and bot seated where the deal put them, or nothing changes
      let got = try teams(d)
      for side in ["A", "B"] where Set(got[side] ?? []) != Set(to[side] ?? []) || got[side]?.count != to[side]?.count {
        stuck = true
        return nil
      }
      return d == doc ? nil : d
    }
    if written != nil { return true }
    return stuck ? false : nil
  }

  /// A lobby's `computers` (`lobbyOf`'s: only seats with a good record on one team), by
  /// seat id: its level and its name as kept.
  public static func computers(of lobby: JSONNode) -> [String: (level: String, name: String?)] {
    var out: [String: (level: String, name: String?)] = [:]
    for (id, r) in lobby["computers"]?.members ?? [] {
      out[id] = (r["level"]?.string ?? "club", r["name"]?.string)
    }
    return out
  }

  /// A seat's name as the pitch shows it: in a match, the match's own name for it; a
  /// name the document kept from before 3.0.3 when the engine passes it; else the
  /// lineup's (engine 3.0.3: "Club Bot" when every member takes bot names, a generated
  /// name rolled from its seat number otherwise, "Computer" on an older pitch engine).
  public func seatName(_ id: String) -> String {
    if let ps = match?["players"] {
      for side in ["A", "B"] {
        if let p = ps[side]?.items.first(where: { $0["id"]?.string == id }), let n = p["name"]?.string,
          !n.isEmpty, names.passes(.player, n) || names.valid(.player, n).bot
        {
          return n
        }
      }
    }
    let n = (try? JSONNode.parse(pitch.document))?["computers"]?[id]?["name"]?.string
    if let n, !n.isEmpty, !lobbyCheck().refusedFrom.contains("computers.\(id).name") { return n }
    return lobbyLineup()[id] ?? Names.computer
  }

  /// The lineup's names by id as START would build it (`pitch.lineup` with every member,
  /// watchers too, and the pitch's engine), kept while the document and members are the
  /// same: where the lobby shows a seat with no kept name.
  private func lobbyLineup() -> [String: String] {
    let members = pitch.membersJSON.json
    if let c = lineupKept, c.doc == pitch.document, c.members == members { return c.names }
    var out: [String: String] = [:]
    let mm = try? roomEngine()["engine"]
    let lu = try? pitchCall(
      "lineup", [("doc", .raw(pitch.document)), ("members", pitch.membersJSON), ("engine", .raw(mm?.raw ?? .null))])
    for side in ["A", "B"] {
      for p in lu?["players"]?[side]?.items ?? [] {
        if let id = p["id"]?.string, let n = p["name"]?.string { out[id] = n }
      }
    }
    lineupKept = (pitch.document, members, out)
    return out
  }
  private var lineupKept: (doc: JSONText, members: JSONText, names: [String: String])?

  /// Why START was refused for the lineup itself (`startCheck`'s `text`, engine 0.17: no
  /// person plays, a team over six, a seat's level), the engine's own sentence; nil when
  /// it was not, or the refusal was the engines'.
  public private(set) var startRefusal: String?

  /// START: a fresh match built on the lobby as this member holds it, sent as one
  /// `start` (the lobby write and the match's first snapshot together). Tried again on
  /// the newer lobby when someone wrote first. Strict version checks: no unknown or
  /// different player engine starts.
  @discardableResult public func start(seed: Int, at: JSONText) async throws -> Bool {
    guard !observing, pitch.isHost, state == .lobby || (state == .versionMismatch && head == nil),
      !starting
    else { return false }
    startRefusal = nil
    starting = true
    defer { starting = false }
    for _ in 0...3 {  // the web's start: the first try and at most three more
      try await pitch.ready()
      guard pitch.isHost else { return false }
      let base = pitch.version
      guard let built = try build(doc: pitch.document, seed: seed, at: at) else { return false }
      let landed: Bool
      do {
        landed = try await pitch.start(
          base: base, doc: built.doc, n: built.n, h: built.hash, snap: built.snap, meta: built.meta)
      } catch let error as PitchError where error.code == "uncertain" {
        // the next join's match says whether it started; it is adopted either way
        return false
      }
      if landed {
        try begin(
          n: built.n, seq: 0, h: built.hash, over: false, meta: JSONNode.parse(built.meta),
          h0: built.hash, snap: built.snap, show: true)
        return true
      }
    }
    return false
  }

  private struct Built {
    let doc: JSONText
    let n: Int
    let hash: String
    let snap: String
    let meta: JSONText
  }
  /// The START for this lobby: the lobby document after it (without the match), the
  /// match number, and the engine's first hash, snapshot and start info. Nil when the
  /// lineup cannot start (then `mismatch` says why, when it is the engines).
  private func build(doc: JSONText, seed: Int, at: JSONText) throws -> Built? {
    // every name the match takes passes the check first, so an honest host never starts
    // a match the pitch server would refuse `bad-name` (docs/ONLINE.md "Names")
    // The pitch's engine now, from this document and presence: the newest that the host
    // and every player carry.
    let chosen = try newestCall(
      "engineFor",
      [
        ("doc", .raw(doc)), ("members", pitch.membersJSON), ("host", .string(pitch.you)),
        ("me", .string(pitch.you)), ("carries", carriesJS),
      ])
    guard let mm = chosen["engine"]?.string, engines.carries(mm) else {
      let unknown = chosen["unknown"]?.items ?? []
      let differ = (chosen["missing"]?.items ?? []).filter { id in
        !unknown.contains { $0.raw == id.raw }
      }
      mismatch = JS.object([
        ("ok", .bool(false)), ("engine", .null),
        ("differ", .array(differ.map { .raw($0.raw) })),
        ("unknown", .array(unknown.map { .raw($0.raw) })),
      ]).json
      state = .versionMismatch
      return nil
    }
    // who plays, on that engine (3.0.3: with every member, watchers too, so a seat with
    // no kept name is "Club Bot" only when everyone takes bot names)
    let raw = try pitchCall(
      "lineup", [("doc", .raw(doc)), ("members", pitch.membersJSON), ("engine", .string(mm))])
    if raw.isNull { return nil }
    var lineup = try JSONNode.parse(checkedLineup(raw).ascii)
    // a match on an engine without the themed words (1.13) takes every name in classic
    // words, whatever a member last sent (the web's classicLineup)
    let themed = Names.themedEngine(mm)
    if !themed {
      lineup = try JSONNode.parse(classicLineup(lineup).ascii)
    } else {
      // an engine before 3.0 takes no typed name: its stand-in (the web's lineupFor)
      lineup = try JSONNode.parse(lineupFor(lineup, mm).ascii)
    }
    let players = lineup["players"]!.raw
    // START on that engine's own calls, with every member that carries it speaking as
    // it (a new announcement may still be on its way).
    let on = try engines.engine(mm)
    if on !== engine {
      engine = on
      control = .null
    }
    let members = try newestCall("speakAs", [("members", pitch.membersJSON), ("engine", .string(mm))]).raw
    let check = try pitchCall(
      "startCheck", [("doc", .raw(doc)), ("players", .raw(players)), ("members", .raw(members)), ("host", .string(pitch.you))])
    // the lineup itself refused (engine 0.17: `why` and `text`): the engine's sentence,
    // and the lobby stays as it is
    if check["ok"]?.bool != true, check["why"] != nil, let text = check["text"]?.string {
      startRefusal = text
      return nil
    }
    guard check["ok"]?.bool == true else {
      mismatch = check.raw
      state = .versionMismatch
      return nil
    }
    var opts = try JSONNode.parse(
      teamNamed(
        pitchCall(
          "matchOptions",
          [("doc", .raw(doc)), ("lineup", .raw(lineup.raw)), ("seed", .int(seed)), ("start", .raw(at))]),
        lineup: lineup, doc: doc, classic: !themed
      ).ascii)
    if let variant = pitch.variant {
      guard opts["variant"]?.string == variant, Engine.playsModes(mm) else { return nil }
    }
    if pitch.variant == "speed" { opts = try JSONNode.parse(Self.with(opts, [("scene", .string("speedway"))]).json) }
    // engine 4.2: both sides throw it at once, on one count (`togoTogether`)
    if Engine.playsServed(mm) {
      opts = try JSONNode.parse(Self.with(opts, [("togoTogether", .bool(true))]).json)
    }
    let args = JS.object(opts.members.map { ($0.key, JS.raw($0.value.raw)) } + [("mode", .string("match"))])
    _ = try call("new", args)
    let (snap, hash) = try engine.snapshotWithHash()
    // The match number is the pitch's next, whatever the lobby counted.
    let lobby = try pitchCall("lobbyOf", [("doc", .raw(doc))])
    let counted = max(lobby["n"]?.int ?? 0, lastN)
    let value = try pitchCall(
      "startMatch",
      [
        ("doc", .raw(Self.with(lobby, [("n", .int(counted))]).json)), ("snap", .string(snap)),
        ("hash", .string(hash)), ("players", .raw(players)),
        ("cpu", .raw(lineup["cpu"]?.raw ?? .null)), ("host", .string(pitch.you)),
        ("setup", .raw(opts.raw)), ("members", .raw(members)),
      ])
    guard !value.isNull, let m = value["match"], let n = m["n"]?.int else { return nil }
    return Built(
      doc: Self.with(value, [("match", Self.header(of: m))]).json, n: n, hash: hash, snap: snap,
      meta: Self.meta(of: m, version: engine.engineVersion).json)
  }

  // MARK: - Names (docs/ONLINE.md "Names"; the web's pitch.js)

  /// The lineup with every name checked: a player's presence name that is not a
  /// generated name or a default becomes "Player n" (n their place on the side, as the
  /// engine's lineup numbers a player with no name). The web's checkedLineup.
  ///
  /// (3.0, the web's #396 and #401) A signed-in player plays under their card's name
  /// (`cardNameOf`, "All account holders use their username"), whatever their `me.name`
  /// says, and a member's typed name stays when the engine's `names.check` passed it on
  /// that member (the pitch server lets one through only from a signed card). A computer
  /// seat never takes a member's name.
  func checkedLineup(_ lu: JSONNode) -> JS {
    let cards = cardNames()
    var typed = cards
    let refused = lobbyCheck().refusedFrom
    for (i, m) in pitch.members.enumerated() {
      guard let id = m["id"]?.string, typed[id] == nil, let n = m["me"]?["name"]?.string, !n.isEmpty,
        !refused.contains("members[\(i)].me.name")
      else { continue }
      typed[id] = n
    }
    var sides: [(String, JS)] = []
    for side in Self.lanes(lu) {
      let list = (lu["players"]?[side]?.items ?? []).enumerated().map { k, p -> JS in
        let person = p["cpu"]?.bool != true
        let id = p["id"]?.string
        // a signed-in player by their card's name
        if person, let id, let card = cards[id], card != p["name"]?.string {
          return Self.with(p, [("name", .string(card))])
        }
        let name = p["name"]?.string
        // a bot name (3.0.3) only on a computer seat, as the lineup gave it
        if !person, names.valid(.player, name).bot { return .raw(p.raw) }
        if names.passes(.player, name) || (person && id != nil && name != nil && typed[id!] == name) {
          return .raw(p.raw)
        }
        return Self.with(p, [("name", .string(Names.playerDefault(k + 1)))])
      }
      sides.append((side, .array(list)))
    }
    return Self.replacing(lu, [("players", .object(sides))])
  }

  /// A member's card name (PROTOCOL.md 3b), when they have a signed card and this
  /// device's engine takes the name: one the game makes, or (3.0) a typed name in the
  /// engine's shape. The pitch server let it through from a signed card; the api judged
  /// it. Else nil. The web's cardNameOf.
  public func cardNameOf(_ member: JSONNode?) -> String? {
    guard pitch.speaksCards, let n = MemberCard.of(member)?.name, !n.isEmpty else { return nil }
    if names.passes(.player, n) { return n }
    return names.typed(.player, n).ok ? n : nil
  }

  /// The members' card names (`cardNameOf`), by member id. The web's cardNames.
  func cardNames() -> [String: String] {
    var out: [String: String] = [:]
    for m in pitch.members {
      if let id = m["id"]?.string, let n = cardNameOf(m) { out[id] = n }
    }
    return out
  }

  /// The lineup for a match on `mm`: an engine before 3.0 takes no typed name, so each
  /// becomes its stand-in in the engine's words (`names.classic`). The web's lineupFor.
  func lineupFor(_ lu: JSONNode, _ mm: String) -> JS {
    if Names.typedEngine(mm) { return .raw(lu.raw) }
    var sides: [(String, JS)] = []
    for side in Self.lanes(lu) {
      let list = (lu["players"]?[side]?.items ?? []).map { p -> JS in
        guard let name = p["name"]?.string, !names.passes(.player, name) else { return .raw(p.raw) }
        return Self.with(p, [("name", .string(names.classic(.player, name)))])
      }
      sides.append((side, .array(list)))
    }
    return Self.replacing(lu, [("players", .object(sides))])
  }

  /// The lineup with every player's name in classic words (`names.fallback`): for a
  /// match on an engine before 2.1. A classic name, a default and a seat's name stay as
  /// they are. The web's classicLineup.
  func classicLineup(_ lu: JSONNode) -> JS {
    var sides: [(String, JS)] = []
    for side in Self.lanes(lu) {
      let list = (lu["players"]?[side]?.items ?? []).map { p -> JS in
        guard let name = p["name"]?.string else { return .raw(p.raw) }
        let c = names.classic(.player, name)
        return c == name ? .raw(p.raw) : Self.with(p, [("name", .string(c))])
      }
      sides.append((side, .array(list)))
    }
    return Self.replacing(lu, [("players", .object(sides))])
  }

  /// A match's options with its team names: a side of several plays under the team name
  /// the host picked in the lobby (the document's `teamNames`), or one rolled now; a side
  /// of one under its player's name (the engine's matchOptions); the computer's as it is.
  /// With `classic` (a match on 1.13) a picked or rolled team name goes in classic words.
  func teamNamed(_ opts: JSONNode, lineup: JSONNode, doc: JSONText, classic: Bool = false) throws -> JS {
    guard let teams = opts["teams"], teams.kind == .object else { return .raw(opts.raw) }
    let picked = try? JSONNode.parse(doc)["teamNames"]
    var out: [(String, JS)] = []
    for (side, t) in teams.members {
      let several = (lineup["players"]?[side]?.items.count ?? 0) > 1
      guard several, lineup["cpu"]?.string != side else {
        out.append((side, .raw(t.raw)))
        continue
      }
      let p = picked?[side]?.string
      let chosen = names.valid(.team, p).ok ? p! : (try names.roll(.team))?.text ?? Names.teamDefault(side)
      let name = classic ? names.classic(.team, chosen) : chosen
      out.append((side, Self.replacing(t, [("name", .string(name))])))
    }
    return Self.replacing(opts, [("teams", .object(out))])
  }

  /// The engine's judgement of the lobby (`names.check` of the document and members:
  /// the host's `teamNames`, the match header's players, every member's name), kept
  /// while both are the same.
  private func lobbyCheck() -> Names.MatchCheck {
    let members = pitch.membersJSON.json
    if let c = checked, c.doc == pitch.document, c.members == members { return c.check }
    let check = names.check(document: pitch.document, members: members)
    checked = (pitch.document, members, check)
    return check
  }
  private var checked: (doc: JSONText, members: JSONText, check: Names.MatchCheck)?

  /// The sides of a line-up or a match, or its lanes: Kubb 99 has up to eight.
  static func lanes(_ of: JSONNode?) -> [String] { of?["players"]?.members.map(\.key) ?? [] }

  /// Every member's name as shown, by id: its presence name unless the engine refuses it
  /// (`names.check` of the lobby), else "Player n" (n its place on its side; a watcher,
  /// its place on the pitch); a player of the match who has left, the match's own name for
  /// them, checked. `apart` adds "II" to the second of two members with one name, for
  /// the lobby.
  public func shownNames() -> (plain: [String: String], apart: [String: String]) {
    let lobby = try? pitchCall("lobbyOf", [("doc", .raw(pitch.document))])
    let refused = lobbyCheck().refusedFrom
    func place(_ id: String, _ i: Int) -> Int {
      for side in ["A", "B"] {
        if let k = lobby?["teams"]?[side]?.items.firstIndex(where: { $0.string == id }) { return k + 1 }
      }
      return i + 1
    }
    var order: [(id: String, name: String)] = []
    for (i, m) in pitch.members.enumerated() {
      guard let id = m["id"]?.string else { continue }
      // a signed-in member is their card's name (Jamie, 2026-12-10: "All account holders
      // use their username"), never the classic stand-in their me.name may carry
      if let own = cardNameOf(m) {
        order.append((id, own))
        continue
      }
      let n = m["me"]?["name"]?.string
      let shown = n?.isEmpty == false && !refused.contains("members[\(i)].me.name")
      order.append((id, shown ? n! : Names.playerDefault(place(id, i))))
    }
    for side in Self.lanes(match) {
      for (k, p) in (match?["players"]?[side]?.items ?? []).enumerated() {
        guard let id = p["id"]?.string, !order.contains(where: { $0.id == id }) else { continue }
        order.append((id, names.shown(.player, p["name"]?.string, fallback: Names.playerDefault(k + 1))))
      }
    }
    // a race of lanes tells its people apart in the lanes' order, as the race itself does
    // (RaceScore.toldApart): nobody is "II" in the one and not in the other
    var apart = order
    if pitch.variant == "speed" {
      var lanes: [String] = []
      if let match {
        for lane in Self.lanes(match).sorted() {
          for player in match["players"]?[lane]?.items ?? [] { if let id = player["id"]?.string { lanes.append(id) } }
        }
      } else {
        let a: [JSONNode] = lobby?["teams"]?["A"]?.items ?? [], b: [JSONNode] = lobby?["teams"]?["B"]?.items ?? []
        for i in 0..<max(a.count, b.count) {
          for side in [a, b] where i < side.count { if let id = side[i].string { lanes.append(id) } }
        }
      }
      let first = lanes.compactMap { id in order.first { $0.id == id } }
      apart = first + order.filter { one in !lanes.contains(one.id) }
    }
    return (Dictionary(order.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }), Names.apart(apart))
  }

  /// A member's name as shown (never the text that failed).
  public func nameOf(_ id: String?) -> String {
    guard let id else { return "" }
    return shownNames().plain[id] ?? gameText("Someone")
  }

  /// A side's team name as the lobby shows it: the document's unless the engine refuses
  /// it, else "Team A" / "Team B".
  public func teamNameOf(_ side: String) -> String {
    let t = (try? JSONNode.parse(pitch.document))?["teamNames"]?[side]?.string
    guard let t, !t.isEmpty, !lobbyCheck().refusedFrom.contains("teamNames.\(side)") else {
      return Names.teamDefault(side)
    }
    return t
  }

  /// The host picks a side's team name (a generated team name only), written into the
  /// document's own top-level `teamNames` (`{ A?, B? }`, the web's setTeamName: the
  /// engine's reducers keep a key they do not know).
  @discardableResult public func setTeamName(_ side: String, _ text: String) async throws -> Bool {
    guard !observing, pitch.isHost, side == "A" || side == "B", names.valid(.team, text).ok else { return false }
    return try await pitch.update { doc in
      guard let d = try? JSONNode.parse(doc), d.kind == .object else { return nil }
      if d["teamNames"]?[side]?.string == text { return nil }
      var fields = (d["teamNames"]?.members ?? []).filter { $0.key != side }.map { ($0.key, JS.raw($0.value.raw)) }
      fields.append((side, .string(text)))
      return Self.replacing(d, [("teamNames", .object(fields))]).json
    } != nil
  }

  /// The host's Sides (the web's setSides, its 3.1.3 LOptions board): how many seats each
  /// side shows in the lobby, 1, 2, 3 or 6, in the document's own top-level `sides`, which
  /// the engine's reducers keep as they keep `teamNames`. Only the lobby reads it: a match
  /// plays whoever sits. False when nothing changes.
  @discardableResult public func setSides(_ n: Int) async throws -> Bool {
    guard !observing, pitch.isHost, state == .lobby || state == .versionMismatch, LobbyPlan.sides.contains(n)
    else { return false }
    return try await pitch.update { doc in
      guard let d = try? JSONNode.parse(doc), d.kind == .object, d["started"]?.bool != true else { return nil }
      if (d["sides"]?.int ?? 1) == n { return nil }
      return Self.replacing(d, [("sides", .int(n))]).json
    } != nil
  }
  /// The Sides the lobby shows: the document's, else one.
  public var sides: Int { LobbyPlan.sidesOf((try? JSONNode.parse(pitch.document))?["sides"]?.int) }

  /// The host, in the lobby: a side of several with no team name gets one rolled, once,
  /// so everyone sees what it will play as (the web's rollTeamNames). The side's name
  /// when one was written.
  @discardableResult public func rollTeamNames() async throws -> String? {
    guard !observing, pitch.isHost, state == .lobby || state == .versionMismatch, pitch.status == .open,
      !rollingTeam, teamRolls < 3
    else { return nil }
    let lobby = try pitchCall("lobbyOf", [("doc", .raw(pitch.document))])
    let ids = Set(pitch.members.compactMap { $0["id"]?.string })
    guard !pitch.plays.isMany else { return nil }
    let picked = (try? JSONNode.parse(pitch.document))?["teamNames"]
    for side in ["A", "B"] {
      // people and computer seats together (the web's rollTeamNames)
      let several = (lobby["teams"]?[side]?.items ?? []).filter {
        ids.contains($0.string ?? "") || isSeat($0.string)
      }.count > 1
      guard several, !names.valid(.team, picked?[side]?.string).ok, let text = try names.roll(.team)?.text else { continue }
      rollingTeam = true
      teamRolls += 1
      defer { rollingTeam = false }
      if try await setTeamName(side, text) {
        teamRolls = 0
        return text
      }
      return nil
    }
    return nil
  }
  private var rollingTeam = false

  /// The host keeps the throw to go's setting in the document (engine 1.4, the web's
  /// keepTogo): the engine's own default is off and the game's on, and a write by an
  /// engine before 1.4 (an App Store 1.0.0 host) drops it. Written once a document while
  /// the next match's engine has it, nobody has started, and it is missing; `kept` is
  /// the host's last lobby options (off only where the host turned it off).
  @discardableResult public func keepTogo(kept: [String: String]) async throws -> Bool {
    guard !observing, pitch.isHost, state == .lobby || state == .versionMismatch, pitch.status == .open,
      togoKeptAt != pitch.version
    else { return false }
    func lacks(_ doc: JSONText) throws -> Bool {
      guard doc != .null else { return false }
      let l = try pitchCall("lobbyOf", [("doc", .raw(doc))])
      return l["started"]?.bool != true && l["settings"]?["togo"] == nil
    }
    guard try lacks(pitch.document) else { return false }
    let togo = kept["togo"] == "off" ? "off" : "on"
    // an engine without the throw to go (1.0) takes no `togo`: nothing is written
    guard try takenOptions(["togo": togo])["togo"] != nil else { return false }
    togoKeptAt = pitch.version
    return try await pitch.update { [self] doc in
      guard pitch.isHost, try lacks(doc) else { return nil }
      let set = try Self.pitchCall(
        lobbyEngine(), "setOptions", [("doc", .raw(doc)), ("options", .object([("togo", JS.string(togo))]))])
      return set.isNull ? nil : set.raw
    } != nil
  }
  private var togoKeptAt: Int?
  private var teamRolls = 0

  /// `node` (an object) with `fields` set: a key it has keeps its place, a new one goes
  /// last (as JavaScript's `{ ...node, key }` writes it).
  static func replacing(_ node: JSONNode, _ fields: [(String, JS)]) -> JS {
    var out: [(String, JS)] = node.members.map { m in
      (m.key, fields.first { $0.0 == m.key }?.1 ?? .raw(m.value.raw))
    }
    for f in fields where !node.members.contains(where: { $0.key == f.0 }) { out.append(f) }
    return .object(out)
  }

  /// The match's header, all the document keeps of it (the web's pitch.js `start`):
  /// `{ n, players, cpu, host, engine }`, engine as major.minor. The snapshot, the hash
  /// and `meta` go beside it in the `start` (PROTOCOL.md), never in the document.
  public static func header(of match: JSONNode) -> JS {
    .object([
      ("n", match["n"].map { .raw($0.raw) } ?? .null),
      ("players", match["players"].map { .raw($0.raw) } ?? .null),
      ("cpu", match["cpu"].map { .raw($0.raw) } ?? .null),
      ("host", match["host"].map { .raw($0.raw) } ?? .null),
      ("engine", Engine.majorMinor(match["engine"]?.string).map(JS.string) ?? .null),
    ])
  }

  /// The start info a replay needs besides the log, sent once as `start`'s `meta`, as the
  /// web's pitch.js writes it: `{ v: 1, setup, engine, version, players, cpu }`, `engine`
  /// the match's major.minor (what picks the engine to replay it on) and `version` the
  /// full engine version it was started on; the computer's level is inside `setup`. No
  /// host: the pitch decides that. The pitch server's kept replay is this with `n`, `h0`,
  /// the log, the final `hash` and `snap`.
  public static func meta(of match: JSONNode, version: String) -> JS {
    .object([
      ("v", .int(1)),
      ("setup", match["setup"].map { .raw($0.raw) } ?? .null),
      ("engine", Engine.majorMinor(match["engine"]?.string).map(JS.string) ?? .null),
      ("version", .string(version)),
      ("players", match["players"].map { .raw($0.raw) } ?? .null),
      ("cpu", match["cpu"].map { .raw($0.raw) } ?? .null),
    ])
  }
  static func with(_ node: JSONNode, _ fields: [(String, JS)]) -> JS {
    let keys = Set(fields.map(\.0))
    return .object(node.members.filter { !keys.contains($0.key) }.map { ($0.key, JS.raw($0.value.raw)) } + fields)
  }
  static func without(_ node: JSONNode, _ keys: Set<String>) -> JS {
    .object(node.members.filter { !keys.contains($0.key) }.map { ($0.key, JS.raw($0.value.raw)) })
  }

  /// The match for the engine's room calls at this member's state now.
  private func composite(snap: String?, seq: Int, hash: String, over: Bool) -> JSONNode? {
    guard let meta, let head else { return nil }
    var fields: [(String, JS)] = meta.members.filter { !["v", "version", "host"].contains($0.key) }
      .map { ($0.key, JS.raw($0.value.raw)) }
    // the host from the document's header (who started it), else the pitch's host now
    let docHost = (try? JSONNode.parse(pitch.document))?["match"]?["host"]?.string
    fields.append(("host", .string(docHost ?? meta["host"]?.string ?? pitch.host ?? pitch.you)))
    fields += [
      ("n", .int(head.n)), ("seq", .int(seq)), ("snap", snap.map(JS.string) ?? .null),
      ("hash", .string(hash)), ("h0", h0.map(JS.string) ?? .null),
    ]
    if over { fields.append(("over", .bool(true))) }
    return try? JSONNode.parse(JS.object(fields).json)
  }
  /// `match` again, from the engine now (or the head's snapshot when this build cannot
  /// play the match).
  private func remake() throws {
    guard let head else {
      match = nil
      return
    }
    if state == .versionMismatch {
      match = composite(snap: headSnap, seq: head.seq, hash: head.h, over: head.over)
      return
    }
    let last = outstanding.last
    match = composite(
      snap: try engine.call("snapshot"), seq: sequence, hash: last?.h ?? head.h,
      over: last?.over ?? head.over)
  }

  /// The connected members and the host, sorted: what decides who acts.
  private func connectedNow() -> [String] {
    pitch.members.filter { $0["connected"]?.bool == true }.compactMap { $0["id"]?.string }.sorted()
      + ["host:" + (pitch.host ?? "")]
  }
  /// The members changed: a baton a sender refusal held may be this member's again.
  private func membersChanged() throws {
    guard let then = togoSenderRefused, then.members != connectedNow() else { return }
    togoSenderRefused = nil
    try retakeTogo()
  }

  private func context() -> JS {
    var connected = pitch.members.filter { $0["connected"]?.bool == true }.compactMap { $0["id"]?.string }
    // The web mode pitch keeps both seats occupied in the engine while a
    // player is away. Presence still tells the UI who disconnected. The pitch that plays
    // the match itself gives the turn to whoever is here, so there presence counts.
    if pitch.variant != nil, !served {
      for side in Self.lanes(match) {
        for player in match?["players"]?[side]?.items ?? [] {
          if let id = player["id"]?.string, !connected.contains(id) { connected.append(id) }
        }
      }
    }
    return .object([
      ("players", .raw(match?["players"]?.raw ?? JSONText(#"{"A":[],"B":[]}"#))),
      ("cpu", .raw(match?["cpu"]?.raw ?? .null)),
      ("host", pitch.host.map(JS.string) ?? .null),
      ("connected", .array(connected.map(JS.string))),
    ])
  }
  public var playingSide: String? {
    try? pitchCall("playingSide", [("ctx", context()), ("me", .string(pitch.you))]).string
  }
  /// Another member's side in the match, "A" or "B", or nil (sitting out, a watcher): where
  /// their emote plays (the web's `emotePlace`).
  public func playingSide(of member: String) -> String? {
    try? pitchCall("playingSide", [("ctx", context()), ("me", .string(member))]).string
  }
  /// Who the face beside the whose-turn words is (3.0, the web's `Pitch.actorFace`): a
  /// member's id (with the thrower's level for a seat), a bot by its level (`bot`, nil for
  /// the pitch's own), or nil for none (the match over, the throw to go, a side of several
  /// that acts together). `owner`: the throw's owner even when someone throws for them,
  /// as the header names the owner.
  public enum ActorFace: Equatable, Sendable {
    case member(String, level: String?)
    case bot(String?)
  }
  public func actorFace(owner: Bool = false) -> ActorFace? {
    guard let n = try? JSONNode.parse(need), let kind = n["kind"]?.string, kind != "over", kind != "togo" else {
      return nil
    }
    let ctx = context()
    let side = n["side"]?.string
    let th = kind == "throw" ? n["setup"]?["thrower"] : nil
    if th?["cpu"]?.bool == true || n["cpu"]?.bool == true || (side != nil && match?["cpu"]?.string == side) {
      return .bot(th?["level"]?.string)
    }
    let shown = { () -> String? in
      try? self.pitchCall("shownActor", [("need", .raw(self.need)), ("ctx", ctx)]).string
    }
    if let key = th?["key"]?.string {
      // this device acts, its words "Your throw" (the web's say "YOUR THROW FOR <them>"
      // with their face): its own face, even standing in for someone (Codex on #255)
      if !owner, mayAct, key != pitch.you { return .member(pitch.you, level: nil) }
      let mine = owner || mayAct
      let actor = mine ? nil : shown()
      if let actor, actor != "cpu", actor != key { return .member(actor, level: nil) }
      return .member(key, level: th?["level"]?.string)
    }
    guard let actor = shown() else { return nil }
    if actor == "cpu" { return .bot(nil) }
    if kind != "throw", let side, (match?["players"]?[side]?.items.count ?? 0) > 1 { return nil }
    return .member(actor, level: nil)
  }

  /// The words for the others when the member whose turn it is has gone (the web's
  /// pitch.js `awayLine`, QA 2026-11-22: a dropped player's turn just waited, with nobody
  /// told). The engine's seats say who may act (`pitch.shownActor`): a throw goes to its
  /// owner, else the first connected teammate, else the host; a raise or punishment kubb
  /// to any connected member of the side, else the host. So the line says who acts now,
  /// or that everyone waits. Empty outside a match, for a computer's turn, when nobody
  /// is away, and for the one who is.
  public var awayLine: String {
    guard state == .match, let n = try? JSONNode.parse(need), let kind = n["kind"]?.string,
      kind != "over", n["cpu"]?.bool != true
    else { return "" }
    let ctx = context()
    let connected = Set(pitch.members.filter { $0["connected"]?.bool == true }.compactMap { $0["id"]?.string })
    let owner = kind == "throw" ? n["setup"]?["thrower"]?["key"]?.string : nil
    guard let actor = try? pitchCall("shownActor", [("need", .raw(need)), ("ctx", ctx)]).string, actor != "cpu"
    else { return "" }
    let gone: String? =
      if let owner, !connected.contains(owner) { owner } else if !connected.contains(actor) { actor } else { nil }
    guard let gone, gone != pitch.you else { return "" }
    let away = AwayWords.away(nameOf(gone).uppercased())
    if !connected.contains(actor) { return "\(away) \(AwayWords.waiting)" }
    if actor == pitch.you { return "\(away) \(AwayWords.you(kind))" }
    return "\(away) \(AwayWords.other(nameOf(actor).uppercased(), kind))"
  }

  /// The player whose turn it is and who is not here, in a match where a seat is kept for its
  /// player (a mode's; the web's modes/pitch.js `awayLine`); nil when they are, for a
  /// computer's turn and for this player's own.
  public var awayPlayer: String? {
    guard state == .match, let n = try? JSONNode.parse(need), n["kind"]?.string != "over", n["cpu"]?.bool != true,
      let actor = try? pitchCall("shownActor", [("need", .raw(need)), ("ctx", context())]).string,
      actor != "cpu", actor != pitch.you,
      !pitch.members.contains(where: { $0["id"]?.string == actor && $0["connected"]?.bool == true })
    else { return nil }
    return nameOf(actor)
  }

  /// What everyone on the pitch reads once a side has resigned and the match waits for that
  /// side's turn (the web's pitch.js `resignLine`); empty otherwise. `asked`: this device's
  /// own, still behind the others' actions here.
  public func resignLine(asked: String? = nil) -> String {
    guard state == .match, let n = try? JSONNode.parse(need), n["kind"]?.string != "over",
      let side = n["resignPending"]?.string ?? asked else { return "" }
    if playingSide == side, (match?["players"]?[side]?.items.count ?? 0) <= 1 { return AwayWords.resigned }
    return AwayWords.resigned((n["teams"]?[side]?.string ?? gameText("Team \(side)")).uppercased())
  }

  public var actorDescription: String {
    guard let n = try? JSONNode.parse(need),
      let actor = try? pitchCall("shownActor", [("need", .raw(need)), ("ctx", context())]).string
    else { return "" }
    if actor == "cpu" {
      // a computer player in a team (engine 0.17): its name, generated by the match
      let th = n["setup"]?["thrower"]
      if th?["cpu"]?.bool == true, let name = th?["name"]?.string, !name.isEmpty { return gameText("\(name) throws") }
      return gameText("Bot throws")  // the web's BOT_WORDS (2.1: "bot" for "computer")
    }
    // a kubb a mode asks for is put down as a punishment kubb is
    let kind = n["kind"]?.string == "variant" && n["variant"]?["place"]?["kubb"] != nil ? "punish" : n["kind"]?.string
    if mayAct {
      switch kind {
      case "raise": return gameText("Your raise")
      case "punish": return gameText("Place your kubb")
      default: return gameText("Your throw")
      }
    }
    let verb =
      kind == "raise"
      ? gameText("raises") : kind == "punish" ? gameText("places a kubb") : gameText("throws")
    return "\(nameOf(actor)) \(verb)"
  }

  private func refreshSeat() throws {
    // a job in flight (a sliced resume or rebuild) takes no `setControl`: the seat is made
    // again once it is complete, from the members and host as they are then (a host back
    // after its grace, Apple TV QA 2026-12-02: "setControl: a applyFrom is in flight")
    if job != nil {
      if !seatWaiting {
        seatWaiting = true
        afterJob.append { [weak self] in
          guard let self else { return }
          self.seatWaiting = false
          try self.refreshSeat()
        }
      }
      return
    }
    if let lanes, lanes.n != nil {
      mayAct = lanes.mayThrow
      return
    }
    guard state == .match else {
      mayAct = false
      return
    }
    let ctx = context()
    // an observer's seat has no side and no computer, whatever the room says. With a
    // `togo` need (engine 1.4.0) the control names the batons this member throws, so a
    // host who may stand in for both sets up only its own (docs/PITCH.md "The throw to go")
    let now = try engine.call("need").asJSON
    var next =
      observing || partWay
      ? try JSONNode.parse(Self.noSeat)
      : try pitchCall("controlFor", [("ctx", ctx), ("me", .string(pitch.you)), ("need", .raw(now))])
    // the pitch throws for the computers, and no app does
    if served { next = try JSONNode.parse(Self.with(next, [("cpu", .bool(false)), ("served", .bool(true)), ("me", .string(pitch.you))]).json) }
    let same = try pitchCall("sameControl", [("a", .raw(control)), ("b", .raw(next.raw))])
    if same.bool != true || controlServed != served {
      controlServed = served
      let gainedCPU =
        next["cpu"]?.bool == true && (try? JSONNode.parse(control)["cpu"]?.bool) != true
      control = next.raw
      if gainedCPU, !pending, (try call("need"))["cpu"]?.bool == true {
        _ = try engine.call("restore", json: engine.call("snapshot"))
      }
      _ = try engine.call("setControl", json: control.text)
    }
    need = try engine.call("need").asJSON
    let asked = served ? try? JSONNode.parse(need) : nil
    togoRound = asked?["kind"]?.string == "togo" ? asked?["round"]?.int ?? 1 : nil
    mayAct =
      try !observing && !partWay
      && pitchCall("mayAct", [("need", .raw(need)), ("ctx", ctx), ("me", .string(pitch.you))]).bool
        == true && !(togoRound != nil && togoIn)
  }

  /// The last race this pitch played, kept through games of turns.
  private var races = 0
  /// A race has lanes, and any other game has turns: whichever the pitch plays now.
  private func followGame() {
    if pitch.variant == "speed", let raceEngine {
      if lanes == nil { lanes = LanePitch(pitch: pitch, engine: raceEngine, after: races) }
    } else if let race = lanes {
      race.reset()
      races = race.generation
      lanes = nil
    }
  }

  private func receive(_ event: PitchClient.Event) {
    if job != nil {
      // the engine is computing a throw: the match cannot change under it
      heldEvents.append(event)
      return
    }
    defer { didReceive?(event) }
    do {
      followGame()
      if let lanes {
        switch event {
        case .document(_, let doc, _) where try !Self.started(doc): lanes.reset()
        case .state where try Self.started(pitch.document):
          guard let now = pitch.lastJoin?["match"], let n = now["n"]?.int, let seq = now["seq"]?.int,
            let h = Self.hashOf(now["h"]), let snap = now["snap"]?.string, let meta = now["meta"]
          else { throw PitchError("race-state") }
          try begin(n: n, seq: seq, h: h, over: now["over"]?.bool == true, meta: meta, h0: nil, snap: snap, show: true)
          try announce()
          return
        case .state: lanes.reset()
        case .message(let msg) where msg["t"]?.string != "start":
          try lanes.receive(msg)
          head?.seq = lanes.sequence
          head?.over = lanes.ended
          return
        default: break
        }
      }
      switch event {
      case .document(_, let doc, _):
        if try !Self.started(doc) { toLobby() }
        try announce()
      case .state:
        try adoptJoin()
        try refreshSeat()
        try announce()
      case .members, .host:
        if head != nil { noteHost(pitch.host) }
        try announce()
        try refreshSeat()
        try membersChanged()
        if state == .versionMismatch, head == nil, try !Self.started(pitch.document) {
          state = .lobby
          mismatch = nil
        }
      case .left:
        if head != nil { noteHost(pitch.host) }
        try membersChanged()
        if pitch.isHost, !observing, state == .lobby {
          let present = JS.array(pitch.members.compactMap { $0["id"]?.string }.map(JS.string))
          Task { [weak self] in
            do { _ = try await self?.reduce("pruneTeams", fields: [("present", present)]) } catch {
              self?.lastError = String(describing: error)
            }
          }
        }
      case .message(let msg):
        switch msg["t"]?.string {
        case "start": try started(msg)
        case "act": try remote(msg)
        case "ok": if msg["re"]?.string == "act", let id = msg["id"]?.string { try acknowledged(id, msg) }
        case "togo": try refreshSeat()
        case "refused": if let id = msg["id"]?.string { try refused(id, why: msg["why"]?.string) }
        case "error":
          // an action the pitch would not take (too big): put this member back to the head
          if msg["re"]?.string == "act", let id = msg["id"]?.string { try refused(id, why: msg["code"]?.string) }
        case "cast":
          lastCast = msg.raw
          if present == nil, !mayAct, msg["d"]?["t"]?.string == "aim", state == .match,
            let aim = msg["d"]?["s"]
          {
            _ = try engine.call("showAim", json: aim.raw.text)
          }
        default: break
        }
      case .status(let status):
        if status == .closed || status == .replaced { mayAct = false }
      case .pin, .pinAsk:
        // the PIN (PROTOCOL.md 4c): the screen's (OnlinePitch); no match changes
        break
      }
    } catch {
      lastError = String(describing: error)
      state = .failed
      mayAct = false
    }
  }

  static func started(_ doc: JSONText) throws -> Bool {
    try JSONNode.parse(doc)["started"]?.bool == true
  }

  private func toLobby() {
    guard state != .lobby || head != nil else { return }
    state = .lobby
    match = nil
    meta = nil
    head = nil
    headSnap = nil
    h0 = nil
    outstanding.removeAll()
    pitch.dropActs()
    mayAct = false
    control = .null
    mismatch = nil
    awaitingState = false
    resetTrust()
  }

  private func resetTrust() {
    outOfStep = nil
    partWay = false
    log = []
    startSnap = nil
    startSetup = nil
    hosts = []
  }
  private func noteHost(_ id: String?) {
    guard let id, !id.isEmpty, !hosts.contains(id) else { return }
    hosts.append(id)
  }

  /// A match from its start (`start`, a whole `match` in a join): this member's engine
  /// put on it, its own outstanding actions dropped.
  private func begin(
    n: Int, seq: Int, h: String, over: Bool, meta m: JSONNode, h0 first: String?, snap: String,
    show: Bool, log matchLog: PitchClient.MatchLog? = nil
  ) throws {
    if let lanes {
      lastN = max(lastN, n)
      meta = m
      h0 = first
      head = (n, seq, h, over)
      try lanes.open(n: n, seq: seq, snap: snap, over: over, meta: m)
      state = .match
      match = composite(snap: snap, seq: seq, hash: h, over: over)
      try refreshSeat()
      return
    }
    lastN = max(lastN, n)
    meta = m
    h0 = first
    head = (n, seq, h, over)
    headSnap = snap
    outstanding.removeAll()
    // what a pitch that plays the match has not answered goes again by itself
    if !served { pitch.dropActs() }
    togoSent = []
    awaitingState = false
    control = .null
    lastAim = nil
    resetTrust()
    noteHost((try? JSONNode.parse(pitch.document))?["match"]?["host"]?.string)
    noteHost(pitch.host)
    // A match plays only on its own engine (kubb-engine docs/PITCH.md "Engines in one
    // match"): this build's engine of that major.minor when it carries one, checked by
    // that engine's own mayPlay; else the engine it has, which refuses it.
    let theirs = m["engine"]?.string
    let on = engines.carries(theirs) ? try engines.engine(Engine.majorMinor(theirs)!) : engine
    let probe = composite(snap: snap, seq: seq, hash: h, over: over)
    let check = try Self.pitchCall(
      on, "mayPlay", [("engine", .string(on.engineVersion)), ("match", .raw(probe?.raw ?? .null))])
    guard check["ok"]?.bool == true else {
      state = .versionMismatch
      mismatch = check.raw
      mayAct = false
      match = probe
      if show, let probe { try present?(.restore(probe)) }
      return
    }
    // A match holding a name or a line the game did not make (a forged start: the pitch
    // server cannot see inside the snapshot) is not shown or played. The engine judges
    // the whole snapshot (`names.check`), and it is adopted only through `restore`'s
    // strict door, which refuses it before anything changes. Its snapshot is hashed, so
    // its names cannot be put right here.
    func refuse() {
      state = .namesRefused
      mismatch = nil
      mayAct = false
      match = probe
    }
    if let scene = SceneUnavailable.inSnapshot(snap, on: on) {
      return try goOutOfStep(OutOfStep(kind: .scene, why: scene.message))
    }
    // names.check also validates scene and equipment IDs in the snapshot. A typed name
    // passes it on its shape alone, so one in the snapshot must also be a name of the
    // header's players, which the pitch server checked (`typedFrom`).
    let names = Names(engine: on).check(snap: snap)
    guard names.allowed, names.typedFrom(players: m["players"]) else { return refuse() }
    // engine 1.5.0: the start is made again from its own options (`rebuild`'s start,
    // `checkStart`: never a match part way or finished, whatever its hash) and its hash
    // must be the pitch's; a match joined part way is watched from the strict door
    engine = on
    mismatch = nil
    match = probe
    if served {
      // the pitch's own match, wherever it stands: taken as it comes
      do {
        _ = try on.call("restore", json: Names.checkedRestore(snap, strict: true))
      } catch EngineError.call {
        return refuse()
      }
      startSnap = seq == 0 ? snap : nil
      state = .match
    } else if seq == 0 || matchLog != nil {
      // the start, and (revision 2) the pitch's log of the match: made again from the
      // start and every action in order under the same checks, and the head taken only
      // when it is the rebuilt one
      let start = matchLog.map { $0.start } ?? snap
      let setup = start == nil ? m["setup"]?.raw : nil
      let entries = (matchLog?.acts ?? []).map { (a: $0.a, from: $0.m, h: $0.h) }
      for host in matchLog?.hosts ?? [] { noteHost(host) }
      // (engine 1.7.0) the rebuild computed a slice a frame: the rest once it is complete
      let rebuilt: (JSONNode) throws -> Void = { [weak self] r in
        guard let self else { return }
        guard r["verified"]?.bool == true, r["outOfStep"]?.bool != true else {
          return try self.goOutOfStep(
            OutOfStep(
              kind: entries.isEmpty ? .start : .unverified, why: r["why"]?.string, refused: r["refused"]?.string,
              seq: r["refusedAt"]?.int.map { $0 + 1 }))
        }
        self.startSnap = start
        self.startSetup = setup
        self.log = entries
        self.state = .match
        try self.refreshSeat()
        if show, let probe { try self.present?(.restore(probe)) }
      }
      // not a match's first snapshot (a forged match handed as its start): the engine's
      // refusal, from the call or from any later slice of it alike
      let forged: (Error) throws -> Void = { [weak self] error in
        guard case EngineError.call(_, let message) = error else { throw error }
        try self?.goOutOfStep(OutOfStep(kind: .start, why: message))
      }
      do {
        try rebuild(
          start: start, setup: setup, h0: matchLog?.h0 ?? first ?? h, log: entries, head: (h, snap), failed: forged,
          then: rebuilt)
      } catch {
        return try forged(error)
      }
      return
    } else {
      do {
        _ = try on.call("restore", json: Names.checkedRestore(snap, strict: true))
      } catch EngineError.call {
        return refuse()
      }
      state = .match
      partWay = true
      // a player of the match cannot play it unchecked: out of step until the next
      // match, which it sees from its start; a watcher watches
      if playingSide != nil, !observing { return try goOutOfStep(OutOfStep(kind: .partWay)) }
    }
    try refreshSeat()
    if show, let probe { try present?(.restore(probe)) }
  }

  /// The match made again from its start and `log` (engine 1.5.0, the session's `rebuild`,
  /// kubb-engine docs/SESSION.md "Rebuilding a match"), under the same checks as a live
  /// apply, with `head` the state the pitch offers; the rebuilt match becomes this
  /// engine's session whatever it says (`use`). `ctx.host` is every member who has been
  /// host during the match.
  private func rebuild(
    start: String?, setup: JSONText? = nil, h0: String, log entries: [(a: JSONText, from: String, h: String)],
    head: (h: String, snap: String?), failed: ((Error) throws -> Void)? = nil,
    then: @escaping (JSONNode) throws -> Void
  ) throws {
    var headFields: [(String, JS)] = [("h", .string(head.h))]
    if let snap = head.snap { headFields.append(("snap", .string(snap))) }
    // the match's first snapshot, or (a match started before the pitch kept it) its options
    let from: (String, JS) = start.map { ("start", .string($0)) } ?? ("setup", .raw(setup ?? JSONText("{}")))
    let args = JS.object([
      from, ("h0", .string(h0)),
      ("log", .array(entries.map { JS.object([("a", .raw($0.a)), ("from", .string($0.from)), ("h", .string($0.h))]) })),
      ("ctx", .object([("host", .array(hosts.map(JS.string)))])),
      ("check", .bool(true)), ("head", .object(headFields)), ("use", .bool(true)),
    ])
    // (engine 1.7.0) a slice a frame where this controller slices: with `use`, the rebuilt
    // match becomes the session only once it is complete. An engine error in a later slice
    // is the call's error, as the caller takes it from the call itself (`failed`)
    try sliced("rebuild", args, failed: failed, then: then)
  }

  /// The match cannot go on here (engine 1.5.0, kubb-engine docs/CLIENTS.md "1.5 on top",
  /// item 4): it stays on the last good state (the engine as it was before the action, or
  /// as the rebuild left it), nothing more is sent for it, and the screen says why.
  private func goOutOfStep(_ why: OutOfStep) throws {
    state = .outOfStep
    outOfStep = why
    lastError = why.diagnostic
    mayAct = false
    awaitingState = false
    outstanding.removeAll()
    pitch.dropActs()
    droppedTogo = []
    togoSenderRefused = nil
    if head != nil { match = composite(snap: try? engine.call("snapshot"), seq: head!.seq, hash: head!.h, over: head!.over) }
  }

  /// `start` from the host: the next match, from its first snapshot.
  private func started(_ msg: JSONNode) throws {
    guard let n = msg["n"]?.int, let h = Self.hashOf(msg["h"]), let snap = msg["snap"]?.string,
      let m = msg["meta"], m.kind == .object
    else { return }
    try begin(n: n, seq: 0, h: h, over: false, meta: m, h0: h, snap: snap, show: true)
  }

  static func hashOf(_ node: JSONNode?) -> String? {
    guard let node, !node.isNull else { return nil }
    return node.string ?? node.raw.text
  }

  /// A peer's action (or one of this member's own in a resume, by its id).
  private func remote(_ f: JSONNode) throws {
    guard let n = f["n"]?.int, let seq = f["seq"]?.int, let a = f["a"], let h = Self.hashOf(f["h"])
    else { return }
    remoteTs = f["ts"]?.int
    guard !awaitingState, state != .outOfStep else { return }
    guard let current = head, n == current.n else {
      resync()
      return
    }
    if seq <= current.seq { return }
    guard seq == current.seq + 1 else {
      resync()
      return
    }
    let over = f["over"]?.bool == true
    if let i = togoSent.firstIndex(where: { $0.id == f["id"]?.string }) { togoSent.remove(at: i) }
    if let first = outstanding.first {
      if first.id == f["id"]?.string {
        guard !served || first.h == h else { return resync() }
        try confirm()
        return
      }
      // Two at once and the peer was first: this member's actions are dropped (the pitch
      // refuses them), the engine goes back to the head, and the peer's action is played.
      conflicts += 1
      try rollback()
    }
    if state == .versionMismatch {
      // A spectator that cannot play the match: the board tries it on the newest.
      head = (n, seq, h, over)
      try remake()
      if let match { try present?(.apply(action: a.raw, match: match)) }
      return
    }
    let from = f["m"]?.string ?? ""
    // engine 1.5.0: who sent it, and the throw itself, checked before anything changes
    // (`applyFrom`, kubb-engine docs/SESSION.md "The checked apply"); a refusal is not a
    // resync but the match out of step, and so is a hash that differs after it. Engine
    // 1.7.0: computed a slice a frame, the rest once it is complete (a resume's actions
    // too, one after another)
    // A pitch that plays the match has checked a member's action, and says who may throw for
    // whom. One it made itself (`srv`: a bot's throw, a baton missed, a side given up) is
    // from no member, so it is taken as it is. Both are held to the pitch's hash.
    let own = served && (f["srv"]?.bool == true || from.isEmpty)
    let args: JS =
      own
      ? (slicing ? .object([("a", .raw(a.raw))]) : .raw(a.raw))
      : served
        ? .object([("a", .raw(a.raw)), ("from", .string(from)), ("ctx", .object([("host", .string(from))])), ("check", .bool(false))])
        : checkedApply(a.raw, from: from)
    let checked: (JSONNode) throws -> Void = { [weak self] out in
      guard let self else { return }
      if self.served, try out["ok"]?.bool == false || self.engine.hash() != h {
        // the pitch's match is the match: asked for whole
        return self.resync()
      }
      guard out["ok"]?.bool != false else {
        return try self.goOutOfStep(
          OutOfStep(kind: .refused, from: from, why: out["why"]?.string, refused: out["refused"]?.string, seq: seq))
      }
      guard try self.engine.hash() == h else {
        if let headSnap = self.headSnap { _ = try self.engine.call("restore", json: headSnap) }
        return try self.goOutOfStep(OutOfStep(kind: .differs, from: from, seq: seq))
      }
      self.log.append((a.raw, from, h))
      try self.played(a.raw, n: n, seq: seq, h: h, over: over)
    }
    return try sliced(own ? "apply" : "applyFrom", args, then: checked)
  }

  /// A peer's action played here and in step with the pitch: the head moves to it and the
  /// board is shown it.
  private func played(_ a: JSONText, n: Int, seq: Int, h: String, over: Bool) throws {
    applied += 1
    head = (n, seq, h, over)
    headSnap = try engine.call("snapshot")
    control = .null
    lastAim = nil
    try remake()
    try refreshSeat()
    if let match { try present?(.apply(action: a, match: match)) }
    try retakeTogo()
  }

  /// `applyFrom`'s argument for action `a` from member `from`: the host as of the action
  /// (the last `host` this member heard; for actions replayed on a resume, or with no host
  /// now, every member who has been host during the match), and the live check. Another
  /// member's action just after the host changed is judged by every host of the match too:
  /// a throw made for a player who was away can reach the pitch after they came back, and
  /// the pitch keeps it (the web's `hostsNow`).
  private func checkedApply(_ a: JSONText, from: String, check: Bool = true) -> JS {
    let any = replaying || pitch.host == nil || (from != pitch.you && pitch.hostIsNew)
    let host: JS = any ? .array(hosts.map(JS.string)) : .string(pitch.host!)
    return .object([("a", .raw(a)), ("from", .string(from)), ("ctx", .object([("host", host)])), ("check", .bool(check))])
  }

  /// This member's own action applied here: through `applyFrom` with its own id (which
  /// also stops it sending what every other member's engine would refuse).
  private func applyOwn(_ a: JSONText) throws -> JSONNode {
    try JSONNode.parse(engine.call("applyFrom", json: checkedApply(a, from: pitch.you, check: false).ascii))
  }

  /// A baton to go, or its miss: it has no place in the order, so a rollback keeps it to
  /// take again.
  public static func isTogo(_ a: JSONText) -> Bool {
    ["togo", "togoMiss"].contains((try? JSONNode.parse(a))?["type"]?.string ?? "")
  }

  /// The batons to go a rollback dropped, taken again while the match still waits for
  /// them, each applied, sent and shown on the board as this member's own.
  private func retakeTogo() throws {
    guard !droppedTogo.isEmpty, !awaitingState, state == .match,
      togoSenderRefused == nil || togoSenderRefused?.n != head?.n
    else { return }
    let batons = droppedTogo
    droppedTogo = []
    // a baton of another match (the pitch moved on while this member was away) is gone
    guard let n = head?.n, n == droppedTogoMatch else { return }
    for a in batons {
      let need = try call("need")
      guard need["kind"]?.string == "togo" else { return }
      // only a baton this member may throw now, by the rule it acts by everywhere
      // (`pitch.mayAct`, and the side among the batons `controlFor` gives it): another
      // member throws the rest
      guard !observing, !partWay, try mayThrowTogo(a, need: need) else { continue }
      let out = try applyOwn(a)
      guard out["ok"]?.bool != false else { continue }
      try commit(a)
      if let match { try present?(.apply(action: a, match: match)) }
    }
  }

  /// May this member throw baton to go `a` for `need` now: `pitch.mayAct`, and the baton's
  /// side one `controlFor` names as this member's (a host stands in only for a side with
  /// nobody of its own connected).
  private func mayThrowTogo(_ a: JSONText, need: JSONNode) throws -> Bool {
    guard let side = (try? JSONNode.parse(a))?["side"]?.string else { return false }
    let ctx = context()
    guard
      try pitchCall("mayAct", [("need", .raw(need.raw)), ("ctx", ctx), ("me", .string(pitch.you))]).bool == true
    else { return false }
    let mine = try pitchCall("controlFor", [("ctx", ctx), ("me", .string(pitch.you)), ("need", .raw(need.raw))])
    return mine["togo"]?.items.contains { $0.string == side } == true
  }

  /// The pitch stored this member's oldest outstanding action: it is the head now.
  private func confirm() throws {
    let p = outstanding.removeFirst()
    head = (p.n, p.seq, p.h, p.over)
    headSnap = p.snap
    log.append((p.a, p.forMember ?? pitch.you, p.h))
  }
  private func acknowledged(_ id: String, _ msg: JSONNode) throws {
    if served { return try answered(id, msg) }
    guard outstanding.first?.id == id else { return }
    try confirm()
  }
  /// The pitch's answer in a match it plays: where it stands after the action, by its own
  /// play. Anything but what this app made of it is no quarrel: the pitch's is taken.
  private func answered(_ id: String, _ msg: JSONNode) throws {
    guard msg["held"]?.bool != true else { return try refreshSeat() }
    let seq = msg["seq"]?.int, h = Self.hashOf(msg["h"])
    if let i = togoSent.firstIndex(where: { $0.id == id }) {
      let a = togoSent[i].a
      guard msg["dup"]?.bool != true, let seq, let h, let n = head?.n else {
        togoSent.remove(at: i)
        return resync()
      }
      // the last baton in: everybody else's came just before it
      return try remote(
        JSONNode.parse(
          JS.object([
            ("t", .string("act")), ("id", .string(id)), ("n", .int(n)), ("seq", .int(seq)), ("a", .raw(a)),
            ("h", .string(h)), ("m", .string(pitch.you)), ("ts", msg["ts"].map { .raw($0.raw) } ?? .null),
            ("over", .bool(msg["over"]?.bool == true)),
          ]).ascii))
    }
    if let first = outstanding.first, first.id == id, seq == nil || (seq == first.seq && h == first.h) {
      return try confirm()
    }
    if let seq, seq > (head?.seq ?? 0) { resync() }
  }
  /// One baton to go in a match the pitch plays: sent, and played here when it comes back
  /// with the other side's.
  private func sendTogo(_ action: JSONText) throws {
    guard let n = matchNumber, togoSent.isEmpty else { return }
    let seq = sequence + 1
    let id = PitchClient.randomID(12) + "-" + String(seq)
    togoSent.append((id, action))
    pitch.servedAct(id: id, n: n, seq: seq, a: action, unplayed: true)
    lastAim = nil
    try refreshSeat()
  }
  /// A refusal of one of this member's actions it has not already given up: back to
  /// the head, and the whole pitch asked for (the head it was refused with may be
  /// newer than any action this member has seen).
  private func refused(_ id: String, why: String?) throws {
    if let i = togoSent.firstIndex(where: { $0.id == id }) {
      togoSent.remove(at: i)
      return resync()
    }
    guard let sent = outstanding.first(where: { $0.id == id }) else { return }
    if why == "sender" { togoSenderRefused = (connectedNow(), head?.n) }
    try rollback()
    resync()
    // a match already over, or another one by now, has nothing to say
    if !["over", "match", "no-match"].contains(why), (try? JSONNode.parse(sent.a))?["type"]?.string == "resign" {
      resignRefused?()
    }
  }
  /// Back to the confirmed head: outstanding actions dropped, the board told.
  private func rollback() throws {
    let given = Set(outstanding.map(\.id))
    let dropped = outstanding.map(\.a).filter(Self.isTogo)
    if !dropped.isEmpty {
      if droppedTogoMatch != head?.n { droppedTogo = [] }
      droppedTogo += dropped
      droppedTogoMatch = head?.n
    }
    outstanding.removeAll()
    if served { pitch.dropTurns(given) } else { pitch.dropActs() }
    guard let headSnap, state == .match else { return }
    _ = try engine.call("restore", json: headSnap)
    control = .null
    try remake()
    try refreshSeat()
    if let match { try present?(.restore(match)) }
  }
  private func resync() {
    awaitingState = true
    mayAct = false
    pitch.resync()
  }

  /// The whole pitch (`joined` after each connect, `state` after a resync): the lobby,
  /// then the match, resumed from the actions missed or taken whole.
  private func adoptJoin() throws {
    guard let join = pitch.lastJoin else { return }
    awaitingState = false
    let m = join["match"]
    if let n = m?["n"]?.int { lastN = max(lastN, n) }
    guard try Self.started(pitch.document), let m, !m.isNull, let n = m["n"]?.int,
      let seq = m["seq"]?.int, let h = Self.hashOf(m["h"])
    else {
      toLobby()
      return
    }
    let over = m["over"]?.bool == true
    if state == .outOfStep, head?.n == n { return }  // nothing more for this match
    if m["full"]?.bool == false {
      // Resuming: exactly the actions missed (this member's own among them, by id), each
      // under any host of the match (this member did not hear who was host when)
      // revision 2: every host of the match, as the pitch says (one may have changed while
      // this member was away, and `host` frames are not replayed)
      for host in m["hosts"]?.items ?? [] { noteHost(host.string) }
      // (engine 1.7.0) one at a time, each throw computed a slice a frame: the next once the
      // last is complete, the pitch's events held meanwhile
      return try resume(ArraySlice(m["acts"]?.items ?? []), n: n, seq: seq, h: h)
    }
    guard let meta = m["meta"], let snap = m["snap"]?.string else { return }
    // revision 2: the pitch could not send the log now; the client asks again shortly, and
    // a match on an engine that checks is never taken without it
    if pitch.logWaiting, let mm = Engine.majorMinor(meta["engine"]?.string), engines.carries(mm) {
      awaitingState = true
      return
    }
    let pitchLog = pitch.lastLog?.n == n ? pitch.lastLog : nil
    if let current = head, current.n == n, self.meta != nil, state == .match {
      if let k = outstanding.firstIndex(where: { $0.seq == seq && $0.h == h }) {
        // the pitch has this member's actions up to k: they are the head now
        for _ in 0...k { try confirm() }
        try retakeTogo()
        return
      }
      if current.seq == seq && current.h == h {
        head?.over = over
        try retakeTogo()
        return
      }
      if !partWay, !served {
        // engine 1.5.0: a head this member did not make is never taken as it comes. Made
        // again from the start and the actions this member holds, it is taken only when
        // its hash (and snapshot) are the rebuilt ones; one past the actions held (missed
        // while away, past what the pitch resumes) cannot be checked until the pitch sends
        // the log with it (kubb-engine docs/CLIENTS.md "1.5 on top", item 2)
        if let pitchLog {
          // the pitch's own log (revision 2): the match made again whole from it
          try begin(n: n, seq: seq, h: h, over: over, meta: meta, h0: Self.hashOf(m["h0"]), snap: snap, show: true, log: pitchLog)
          try later { [weak self] in
            guard let self else { return }
            if self.state == .match { self.adoptions += 1 }
            try self.retakeTogo()
          }
          return
        }
        guard startSnap != nil || startSetup != nil, let first = h0, seq <= log.count else {
          return try goOutOfStep(OutOfStep(kind: .unverified, seq: seq))
        }
        let held = Array(log.prefix(seq))
        try rebuild(start: startSnap, setup: startSetup, h0: first, log: held, head: (h, snap)) { [weak self] r in
          guard let self else { return }
          guard r["verified"]?.bool == true, r["outOfStep"]?.bool != true else {
            return try self.goOutOfStep(
              OutOfStep(
                kind: .unverified, why: r["why"]?.string, refused: r["refused"]?.string, seq: r["refusedAt"]?.int))
          }
          self.log = held
          self.outstanding.removeAll()
          self.pitch.dropActs()
          self.head = (n, seq, h, over)
          self.headSnap = snap
          self.control = .null
          self.adoptions += 1
          try self.remake()
          try self.refreshSeat()
          if let match = self.match { try self.present?(.restore(match)) }
          try self.retakeTogo()
        }
        return
      }
    }
    try begin(n: n, seq: seq, h: h, over: over, meta: meta, h0: Self.hashOf(m["h0"]), snap: snap, show: true, log: pitchLog)
    try later { [weak self] in
      guard let self else { return }
      if self.state != .outOfStep { self.adoptions += 1 }
      // a full resync (`state`) as well as a resume takes back a baton a refusal dropped
      try self.retakeTogo()
    }
  }

  /// The actions missed while away, from the first of `acts`, each applied as it arrives
  /// would be (`remote`, under any host of the match), then the head checked against the
  /// pitch's (`n`, `seq`, `h`).
  private func resume(_ acts: ArraySlice<JSONNode>, n: Int, seq: Int, h: String) throws {
    guard let act = acts.first else {
      if let current = head, current.n == n, current.seq == seq, current.h != h {
        return try goOutOfStep(OutOfStep(kind: .differs, seq: seq))
      }
      try retakeTogo()
      return
    }
    // the host as of the action is any host of the match: read when the call is made
    replaying = true
    do {
      try remote(act)
    } catch {
      replaying = false
      throw error
    }
    replaying = false
    try later { [weak self] in
      guard let self, !self.awaitingState, self.state != .outOfStep else { return }
      try self.resume(acts.dropFirst(), n: n, seq: seq, h: h)
    }
  }

  /// Whether the match on the pitch is over and has start info a replay is made from:
  /// the pitch server keeps its replay (the web's winner card offers WATCH REPLAY, EMBED
  /// and the match's link only then).
  public var finishedWithReplay: Bool { finishedReplay != nil }

  /// The finished match's identity (`n`, and its final hash): the link card stays open
  /// while the pitch is still on this match. Nil when there is none.
  public var finishedReplay: FinishedMatch? {
    guard let head, head.over, outstanding.isEmpty, meta?["setup"].map({ $0.kind == .object }) == true
    else { return nil }
    return FinishedMatch(n: head.n, hash: head.h)
  }

  /// The finished match as the badge moment works it out (`Badges.moment`, Throwing Wood
  /// 2.1): its first snapshot (or the options it was made from), the hash before the first
  /// action and every action with the hash after it. Nil until the match is over here with
  /// nothing outstanding, and when this member does not hold it from its start.
  public var finishedInputs: MomentInputs? {
    guard let head, head.over, outstanding.isEmpty, let h0, startSnap != nil || startSetup != nil else { return nil }
    return MomentInputs(
      start: startSnap, setup: startSnap == nil ? startSetup : nil, h0: h0, log: log.map { ($0.a, Optional($0.h)) })
  }

  /// Take a user action only in this member's seat. The engine validates the action.
  /// True once it is applied and sent; the pitch's answer is never waited for.
  @discardableResult public func take(_ action: JSONText, computer: Bool = false) async throws -> Bool {
    try await withCheckedThrowingContinuation { (c: CheckedContinuation<Bool, Error>) in
      submit(action, computer: computer) { c.resume(with: $0) }
    }
  }

  /// `take` without waiting: the action is in this controller's hands at once (applied now,
  /// or after the job in flight), and `done` says whether it was taken and sent. It is
  /// applied and sent before any `finishFlight` returns, so a pitch closed right after it
  /// (the app going to the background) still has it in its outbox, sent on the reconnect.
  public func submit(
    _ action: JSONText, computer: Bool = false,
    done: @escaping (Result<Bool, Error>) -> Void
  ) {
    // (engine 1.7.0) after any job in flight and the events it held: the match this action
    // follows is the one the pitch has once those are handled
    guard job == nil, ownWaiting.isEmpty, heldEvents.isEmpty else {
      ownWaiting.append { [weak self] in
        guard let self else { return done(.success(false)) }
        self.submitNow(action, computer: computer, done: done)
      }
      return
    }
    submitNow(action, computer: computer, done: done)
  }

  /// `submit` with nothing ahead of it.
  private func submitNow(
    _ action: JSONText, computer: Bool, done: @escaping (Result<Bool, Error>) -> Void
  ) {
    do {
      // a throw released before the line dropped is taken: it waits in the outbox for the join
      let connected = pitch.status == .open || pitch.status == .reconnecting && !computer
      guard !observing, state == .match, !partWay, connected, !starting, !awaitingState else {
        return done(.success(false))
      }
      try refreshSeat()
      let cpuThrow =
        try computer && (JSONNode.parse(need))["cpu"]?.bool == true
        && (JSONNode.parse(control))["cpu"]?.bool == true
        && (JSONNode.parse(action))["type"]?.string == "throw"
      guard mayAct || cpuThrow else { return done(.success(false)) }
      if served, Self.isTogo(action) {
        try sendTogo(action)
        return done(.success(true))
      }
      // this member's own throw computed again here, a slice a frame (engine 1.7.0); taken
      // and sent the moment it is complete, inside `pump` or `finishFlight`
      let took: (JSONNode) throws -> Void = { [weak self] out in
        guard let self else { return done(.success(false)) }
        do { done(.success(try self.took(action, out))) } catch { done(.failure(error)) }
      }
      // an engine error in a later slice is the caller's, as from the whole call
      try sliced(
        "applyFrom", checkedApply(action, from: pitch.you, check: false), failed: { done(.failure($0)) }, then: took)
    } catch {
      done(.failure(error))
    }
  }

  /// This member's own action, applied (`out`): kept, sent and shown.
  private func took(_ action: JSONText, _ out: JSONNode) throws -> Bool {
    guard state == .match else { return false }
    if out["ok"]?.bool == false { return false }
    // the connection may have dropped while the throw was computed: it waits in the pitch
    // client's outbox for the reconnect, as one sent just before the drop does. On a pitch
    // that has closed the engine, which has played it, goes back to the match: left a throw
    // ahead, it refuses every throw after it
    guard pitch.status == .open || pitch.status == .reconnecting else {
      if let snap = match?["snap"]?.string {
        _ = try engine.call("restore", json: snap)
        control = .null
        try refreshSeat()
      }
      return false
    }
    try commit(action)
    // a baton to go is shown on the board only once it is in the controller's order
    // (OnlinePitch.submit put the board back to the head), so the board plays the two
    // batons in the order every member does and its hashes agree
    if Self.isTogo(action), let match { try present?(.apply(action: action, match: match)) }
    return true
  }

  /// A frame can release a host-owned computer throw or this member's dial throw.
  /// No room bridge calls run per frame: `mayAct` and `control` are cached.
  public func frame(_ input: JSONText) async throws -> JSONText? {
    guard job == nil, !observing, state == .match, !partWay, pitch.status == .open, !starting, !awaitingState else {
      return nil
    }
    let n = try JSONNode.parse(need)
    let cpuControl = try JSONNode.parse(control)["cpu"]?.bool == true
    let cpu = n["cpu"]?.bool == true && cpuControl
    guard mayAct || cpu else { return nil }
    let aim = try engine.call("aimState").asJSON
    let out = try call("frame", .raw(input))
    if let action = out["action"] {
      // the throw's last aim reaches every watcher, past the thinning
      if mayAct { try castAim(aim, final: true) }
      if served, Self.isTogo(action.raw) {
        try sendTogo(action.raw)
        return out.raw
      }
      try commit(action.raw)
    }
    return out.raw
  }

  /// Keep the engine's canonical snapshot for rollback and presentation. The server
  /// stores the optional smaller representation and compatible engines restore it.
  static func transferHead(_ snap: String, on engine: Engine, limit: Int) -> String {
    guard snap.utf8.count > limit, 
      let reply = try? JSONNode.parse(engine.call("snapshotTransfer", json: JS.object([("snap", .string(snap))]).ascii)),
      let transfer = reply["snap"]?.string, transfer.utf8.count < snap.utf8.count
    else { return snap }
    return transfer
  }

  /// PROTOCOL §4e. A server deadline belongs to just one match and sequence.
  package enum Recovery: Equatable {
    case overdue(n: Int, seq: Int, side: String)

    static func due(_ grant: JSONNode?, n: Int, seq: Int, now: Int, own: String?,
                        watching: Bool, kind: String?, turn: String?, attacker: String?) -> Recovery? {
      guard !watching, let own, own == "A" || own == "B", let turn, turn == (own == "A" ? "B" : "A"),
        kind == "togo" || (kind == "throw" || kind == "variant") && attacker == turn, grant?["n"]?.int == n,
        grant?["seq"]?.int == seq, let at = grant?["claim"]?.int, at > 0, now >= at else { return nil }
      return .overdue(n: n, seq: seq, side: turn)
    }
  }

  package var recovery: Recovery? {
    guard pitch.variant == "baseball" || pitch.variant == "power", !observing, !pending, !partWay,
      !awaitingState, state == .match, pitch.status == .open, job == nil, heldEvents.isEmpty,
      let n = matchNumber, let current = try? JSONNode.parse(need) else { return nil }
    let kind = current["kind"]?.string
    if kind == "togo" {
      guard let side = playingSide, current["resignPending"]?.string == nil else { return nil }
      // the throw for first is waited for like any other: the pitch gives a time only to the
      // side that waits, and the one waited for has not thrown (the web's `longSide`)
      let other = side == "A" ? "B" : "A"
      guard current["thrown"]?[other]?.bool != true else { return nil }
      return .due(pitch.lastJoin?["match"], n: n, seq: sequence, now: pitch.serverMS, own: side,
                  watching: observing, kind: kind, turn: other, attacker: nil)
    }
    guard let grant = pitch.lastJoin?["match"], let at = grant["claim"]?.int, pitch.serverMS >= at,
      grant["n"]?.int == n, grant["seq"]?.int == sequence, let snap = match?["snap"]?.string,
      let attacker = (try? JSONNode.parse(snap))?["save"]?["game"]?["attacker"]?.string else { return nil }
    return .due(grant, n: n, seq: sequence, now: pitch.serverMS, own: playingSide, watching: observing,
                    kind: kind, turn: current["side"]?.string, attacker: attacker)
  }

  /// A claim is relayed by the server as a resignation by the absent member.
  /// Apply on that same seat and keep it tentative until the normal act ack.
  package func recover(_ prompt: Recovery, at: JS?) throws {
    guard recovery == prompt else { throw PitchError("not-acting") }
    let side: String, other: String
    switch prompt {
    case .overdue(_, _, let s):
      guard let id = match?["players"]?[s]?.items.first?["id"]?.string, id != pitch.you else {
        throw PitchError("not-acting")
      }
      side = s
      other = id
    }
    var fields: [(String, JS)] = [("type", .string("resign")), ("side", .string(side))]
    // before the throw for first is decided only `now` ends the match at once (PROTOCOL §4e)
    if try call("need")["kind"]?.string == "togo" { fields.append(("now", .bool(true))) }
    if let at { fields.append(("at", at)) }
    let action = JS.object(fields).json
    let result = try call("applyFrom", checkedApply(action, from: other, check: false))
    guard result["ok"]?.bool == true, try call("need")["kind"]?.string == "over" else {
      try rollback()
      throw PitchError("not-acting")
    }
    try commit(action, forMember: other)
    if let match { try present?(.restore(match)) }
  }

  /// Whether this member may give the match up now, whoever's turn it is.
  package var mayResign: Bool {
    guard !observing, !pending, !partWay, !awaitingState, state == .match, pitch.status == .open,
      job == nil, heldEvents.isEmpty, playingSide != nil, let n = try? JSONNode.parse(need) else { return false }
    return n["kind"]?.string != "over" && n["resignPending"]?.string == nil
  }

  /// A game mode's match ends where it stands (engine 4.0.15's `now`): before the throw to go
  /// is decided, while kubbs are raised, on the other side's turn. In Kubb a resignation made
  /// off the side's own turn waits for it, as the rules have it.
  package func resign(at: JS?) throws {
    guard mayResign, let side = playingSide else { throw PitchError("not-acting") }
    var fields: [(String, JS)] = [("type", .string("resign")), ("side", .string(side))]
    if pitch.variant != nil { fields.append(("now", .bool(true))) }
    if let at { fields.append(("at", at)) }
    let action = JS.object(fields).json
    guard try call("applyFrom", checkedApply(action, from: pitch.you, check: false))["ok"]?.bool == true else {
      try rollback()
      throw PitchError("not-acting")
    }
    try commit(action)
    if let match { try present?(.restore(match)) }
  }

  /// One action this member made, already applied: kept outstanding and sent.
  private func commit(_ action: JSONText, forMember: String? = nil) throws {
    guard !observing, let n = matchNumber else { return }
    let seq = sequence + 1
    let (snap, hash) = try engine.snapshotWithHash()
    let over = try call("need")["kind"]?.string == "over"
    let id = PitchClient.randomID(12) + "-" + String(seq)
    outstanding.append(Outstanding(id: id, n: n, seq: seq, a: action, h: hash, snap: snap, over: over, forMember: forMember))
    let wireSnap = served ? "" : Self.transferHead(snap, on: engine, limit: pitch.limits?["snapBytes"]?.int ?? 65_536)
    pitch.act(id: id, n: n, seq: seq, a: action, h: hash, snap: wireSnap, over: over, claim: forMember != nil)
    lastAim = nil
    try remake()
    try refreshSeat()
  }

  /// The clock: the seat kept fresh while nothing is on its way. The pitch decides the
  /// host itself (PROTOCOL.md section 4): there is no claim.
  public func tick(now: Int? = nil) {
    let now = now ?? pitch.clock.ms
    // a job in flight with no frames to pump it (a headless controller): a slice now
    if job != nil { pump() }
    guard pitch.status == .open else { return }
    do {
      if !starting, job == nil { try refreshSeat() }
      onClock?(now)
    } catch { lastError = String(describing: error) }
  }

  /// This member's aim, cast while it changes, at most 15 a second (the web's aim.js
  /// AimSender): `{ t: "aim", s: <aimState>, k: <a count of this member's samples>,
  /// c: <this device's clock, ms> }`. `final`, the aim just before a release, goes at
  /// once and reaches every watcher past the thinning (`all`).
  public func castAim(
    _ displayAim: JSONText? = nil, final: Bool = false, now: Int? = nil
  ) throws {
    let now = now ?? pitch.clock.ms
    guard !observing, state == .match, mayAct, !starting else { return }
    guard final || now - lastAimAt >= Self.aimEvery - 1 else { return }
    let aim = try displayAim ?? engine.call("aimState").asJSON
    guard final || aim != lastAim else { return }
    aimCount += 1
    let d = JS.object([("t", .string("aim")), ("s", .raw(aim)), ("k", .int(aimCount)), ("c", .int(now))]).json
    if pitch.cast(d, all: final) {
      lastAim = aim
      lastAimAt = now
    }
  }
}

extension String { fileprivate var asJSON: JSONText { JSONText(self) } }

import Foundation
import KubbEngine
import KubbPitch

/// A finished match played again on this device (the web's src/replay/player.js): one
/// against the bots that this device kept, or a pitch's as the api keeps it
/// (`OnlineReplay`). Not a video: the match is set out again on its own engine
/// (`replayLoad`) and every action goes through that engine in order (`replayStep`), the
/// same throws with the same physics. It plays on a board of its own, which nobody acts
/// on, in the watcher's wide view: PLAY and PAUSE, NEXT THROW, BACK (the start of the
/// previous turn) and the speeds 1, 2 and 4x. Nothing it does is kept: no save, no trail,
/// no record.
@MainActor @Observable
public final class SoloReplay {
  /// The web's `replayTune` (src/replay/player.js), in seconds of the match.
  public enum Tune {
    /// A person stands this long before their throw is played.
    public static let throwAfter = 1.2
    /// At most this long for the computer's swing to reach its release.
    public static let cpuMost = 6.0
    /// Before a raise or a punishment kubb.
    public static let otherAfter = 0.8
    /// After the last action, before the end.
    public static let overAfter = 0.6
    /// The longest frame the board takes in one tick (`PitchSession.tick` clamps to it).
    public static let boardStep = 0.05
    public static let speeds: [Double] = [1, 2, 4]
  }

  /// Where the replay stands (the engine's `replay` info).
  public struct Info: Equatable, Sendable {
    public var i = 0, total = 0, turn = 0, thrown = 0, throwCount = 0
    public var done = false, differs = false
    /// The web's count line (src/replay/player.js `render`): "TURN 3  ·  THROW 5 OF 41".
    public var count: String {
      let shown = max(1, min(throwCount, thrown))
      return gameText("TURN \(turn)  ·  THROW \(throwCount > 0 ? shown : 0) OF \(throwCount)")
    }
  }
  /// The web's words (src/replay/player.js `DIFFERS`).
  public static var differs: String { gameText("This replay may differ from the match as played.") }

  public let board: PitchSession
  /// A pitch's match, as the api kept it; nil for one this device played alone.
  public let kept: KeptReplay?
  private let actions: [JSONText]
  /// The engine's `replayLoad` argument.
  private let game: JSONText
  /// The match's last snapshot: the result shown where the replay went another way.
  private let last: (snap: String, engine: String?)?
  public private(set) var info = Info()
  public private(set) var playing = true
  /// The last action has played and the wait after it is over: the app shows the end.
  public private(set) var ended = false
  public private(set) var speed = Tune.speeds[0]
  /// The level of a side the game played whole, "Computer" in the match (the web's
  /// `botLevelOf`).
  public let botLevel: String?
  /// Changes whenever the controls' state does.
  public private(set) var revision = 0

  @ObservationIgnored private(set) var wait = Tune.throwAfter
  @ObservationIgnored private(set) var waitCpu = false
  /// NEXT THROW pressed while paused: the throw plays, then the replay holds.
  @ObservationIgnored private var single = false
  /// A step is out: a throw being computed in slices, or a raise being watched.
  @ObservationIgnored private(set) var stepping = false
  /// NEXT THROW was pressed while a throw was computed: it goes on once that one is there.
  @ObservationIgnored private var nextWanted = false
  /// A step has been taken: the wait before the next is read once the board is free.
  @ObservationIgnored private var settle = false
  /// The end shown is the match's own last snapshot, so BACK starts the replay over.
  @ObservationIgnored private var restored = false

  /// Where the match's emotes play again (the app gives it while emotes are shown).
  @ObservationIgnored public var emotes: PitchEmotes? { didSet { emotesFrom(info.i) } }
  @ObservationIgnored private var emoteNext = 0
  @ObservationIgnored private var emotesWaiting: [(emote: KeptEmote, left: Double)] = []

  /// Sets the kept match out on a board of its own, on the match's engine. Throws
  /// `OldMatch` for an engine this build does not carry (VersionWords.oldMatch), changing
  /// nothing.
  public convenience init(match: FinishedSoloMatch, appVersion: String, catalog: EngineCatalog = .bundled) throws {
    guard match.complete else { throw PitchError("incomplete") }
    try self.init(
      game: match.replay, actions: match.actions, engine: match.engine, last: match.final, kept: nil,
      appVersion: appVersion, catalog: catalog)
  }

  /// The same for a pitch's match, which came from other people: a match that names no
  /// engine is an old one, and `BadNamesMatch` when the engine does not allow every name
  /// in it.
  public convenience init(kept: KeptReplay, appVersion: String, catalog: EngineCatalog = .bundled) throws {
    guard let raw = kept.raw, let node = try? JSONNode.parse(raw.text), let log = node["log"]?.items,
      node["setup"]?.kind == .object || node["start"]?.string != nil
    else { throw PitchError("no-replay") }
    guard let engine = kept.engine, Engine.majorMinor(engine) != nil else { throw OldMatch(engine: "") }
    let game = JS.object(node.members.filter { $0.key != "names" }.map { ($0.key, JS.raw($0.value.raw)) } + [("names", .string("check"))])
    try self.init(
      game: game.json, actions: log.compactMap { $0["a"]?.raw }, engine: engine, last: kept.snap, kept: kept,
      appVersion: appVersion, catalog: catalog)
  }

  private init(
    game: JSONText, actions: [JSONText], engine: String, last: String?, kept: KeptReplay?, appVersion: String,
    catalog: EngineCatalog
  ) throws {
    let mm = Engine.majorMinor(engine)
    if let mm, !catalog.carried.contains(mm) { throw OldMatch(engine: mm) }
    self.game = game
    self.actions = actions
    self.last = last.map { ($0, engine) }
    self.kept = kept
    botLevel = Self.botLevel(in: game)
    board = try PitchSession(appVersion: appVersion, catalog: catalog)
    try board.useEngine(minor: mm)
    if let raw = kept?.raw, !board.matchNames.check(replay: raw).allowed { throw BadNamesMatch() }
    board.acceptsInput = false
    board.runsComputer = false
    board.swingsReplay = true
    board.watching = true
    do {
      try load()
    } catch EngineError.call(_, let message) where message.contains("names not allowed") {
      throw BadNamesMatch()
    }
  }

  private static func botLevel(in game: JSONText) -> String? {
    let g = try? JSONNode.parse(game.text)
    let start = g?["start"]?.string.flatMap { try? JSONNode.parse($0) } ?? g?["setup"]
    let o = start?["opts"]?.kind == .object ? start?["opts"] : start
    for side in ["A", "B"] where o?["teams"]?[side]?["name"]?.string == "Computer" {
      // the bot a pitch lets in for an empty side has no level of its own there: Club, as the web's
      return o?["teams"]?[side]?["players"]?.items.first?["level"]?.string ?? o?["computer"]?.string ?? "club"
    }
    return o?["computer"]?.string
  }

  /// From the start, playing (REPLAY AGAIN).
  public func load() throws {
    board.dropFlight()
    (stepping, nextWanted) = (false, false)
    let text = try board.engine.call("replayLoad", json: game.text)
    try show(text)
    ended = false
    restored = false
    emotesFrom(0)
    single = false
    settle = false
    playing = true
    queueWait()
  }

  public func setPlaying(_ on: Bool) {
    guard !ended else { return }
    playing = on
    single = false
    revision += 1
  }

  /// PLAY and PAUSE; once it has ended, from the start.
  public func toggle() throws {
    if ended { try load() } else { setPlaying(!playing) }
  }

  public func setSpeed(_ x: Double) {
    guard Tune.speeds.contains(x) else { return }
    speed = x
    revision += 1
  }

  /// 1x, 2x, 4x and round again.
  public func nextSpeed() {
    let i = Tune.speeds.firstIndex(of: speed) ?? 0
    setSpeed(Tune.speeds[(i + 1) % Tune.speeds.count])
  }

  /// One frame (`dt` real seconds): the board at the replay's speed, nothing while paused
  /// and nothing moving; the next action once the board is free and the wait is over.
  /// While it plays it always asks for the next frame, so a wait between actions runs out
  /// with nothing else (Reduce Motion's still scenery) keeping frames coming.
  @discardableResult public func tick(_ dt: Double) throws -> Bool {
    let moving = playing || single
    // paused, the board is not ticked at all: its clock and any playback stand still
    let drew = moving ? (try boardTick(dt * speed) || !ended) : !emotesWaiting.isEmpty && ended
    if nextWanted, !stepping {
      nextWanted = false
      try nextThrow()
    }
    if moving || ended { emoteTick(dt) }
    guard !ended, !stepping, !board.playing, !board.raiseShowing else { return drew }
    if settle {
      // the board has taken the step's need: the wait before the next action from it
      settle = false
      queueWait()
      if single {
        // NEXT THROW while paused: the throw has played; hold here
        single = false
        revision += 1
        if info.done { finish() }
      }
    }
    guard playing else { return drew }
    wait -= dt * speed
    if info.done {
      if wait <= 0 { finish() }
      return drew
    }
    // the computer's swing runs in the engine until it holds at its release
    if waitCpu, wait > 0, (try? JSONNode.parse(board.engine.call("replayInfo")))?["held"]?.bool == true {
      wait = 0
    }
    if wait <= 0 { try step(rushing: false) }
    return drew
  }

  /// The board's frame, scaled: the board takes at most 50 ms a tick, so a longer scaled
  /// frame (4x at 60 Hz, 2x at 30 Hz) goes in pieces and the speed is what it says.
  private func boardTick(_ scaled: Double) throws -> Bool {
    var left = scaled
    var drew = try board.tick(min(left, Tune.boardStep))
    left -= Tune.boardStep
    while left > 0.0001 {
      if try board.tick(min(left, Tune.boardStep)) { drew = true }
      left -= Tune.boardStep
    }
    return drew
  }

  /// NEXT THROW: the throw playing now to its end, then the next throw (with any raise or
  /// punishment kubb before it); while paused it plays and holds after.
  public func nextThrow() throws {
    guard !ended else { return }
    // a throw still being computed is played past once its recording is there (also when it
    // was paused then)
    if stepping {
      nextWanted = true
      if !playing { single = true }
      revision += 1
      return
    }
    // the throw playing now to its end
    if board.playing { try board.skipPlayback() }
    // a raise being watched, or one the skipped throw started, ends before the next step
    try board.finishRaiseShows()
    while !info.done {
      // a baton to go plays back with the other side's, so the first of the two goes past
      let isThrow = kind(at: info.i) == "throw"
      try step(rushing: !isThrow)
      if isThrow || board.playing || stepping { break }
      try board.finishRaiseShows()
    }
    // the emotes of what this went past do not play
    if let sent = kept?.emotes {
      while emoteNext < sent.count, sent[emoteNext].s < info.i { emoteNext += 1 }
      emotesWaiting.removeAll { $0.emote.s < info.i }
    }
    if !playing { single = board.playing || stepping }
    // the log ran out on something that does not play back (a resignation): the end
    if info.done, !board.playing, !stepping {
      settle = false
      wait = 0
      if !playing { finish() }
    }
    revision += 1
  }

  /// BACK: the start of the previous turn (the start of the match from the first).
  public func back() throws {
    board.dropFlight()
    (stepping, nextWanted) = (false, false)
    single = false
    if ended {
      ended = false
      playing = false
      if restored { return try load() }
    }
    try show(board.engine.call("replayBack"))
    emotesFrom(info.i)
    settle = false
    queueWait()
  }

  /// The replay put away: the board's engine leaves replay mode.
  public func close() {
    board.dropFlight()
    emotes?.clear()
    _ = try? board.engine.call("replayEnd")
  }

  // MARK: - playing

  private func kind(at i: Int) -> String? {
    guard actions.indices.contains(i) else { return nil }
    return (try? JSONNode.parse(actions[i].text))?["type"]?.string
  }

  /// A view the engine gave (load, back): the board as it stands, nothing moving.
  private func show(_ text: String) throws {
    board.resetPresentation()
    let view = try JSONDecoder().decode(ViewOutput.self, from: Data(text.utf8))
    board.need = view.need
    try board.adopt(view)
    board.dismissHandoff()
    readInfo(try JSONNode.parse(text)["replay"])
  }

  private func readInfo(_ node: JSONNode?) {
    guard let node else { return }
    info = Info(
      i: node["i"]?.int ?? info.i, total: node["total"]?.int ?? info.total, turn: node["turn"]?.int ?? info.turn,
      thrown: node["thrown"]?.int ?? info.thrown, throwCount: node["throws"]?.int ?? info.throwCount,
      done: node["done"]?.bool ?? false, differs: node["differs"]?.bool ?? false)
    revision += 1
  }

  /// How long before the next action: a throw stands, the rest come sooner.
  private func queueWait() {
    waitCpu = false
    guard !info.done, let k = kind(at: info.i) else {
      wait = Tune.overAfter
      return
    }
    if k == "throw" || k == "togo" {
      waitCpu = board.need?.cpu == true
      wait = waitCpu ? Tune.cpuMost : Tune.throwAfter
    } else {
      wait = Tune.otherAfter
    }
  }

  /// The next action in the log, sliced where the engine slices (the throw plays from its
  /// release while it is computed). `rushing`: NEXT THROW on its way, so no raise is watched.
  private func step(rushing: Bool) throws {
    let action = actions.indices.contains(info.i) ? actions[info.i] : JSONText("{}")
    let watched = !rushing && board.need?.kind == "raise" && kind(of: action) == "raise"
    let raised = watched ? board.raiseEnd(of: action) : nil
    settle = true
    board.replayLane = (try? JSONNode.parse(action.text))?["lane"]?.string
    if board.slices {
      let text = try board.engine.call("replayStep", json: Engine.slicing("{}", ms: board.sliceBudgetMs))
      if (try? JSONNode.parse(text))?["inFlight"]?.bool == true {
        stepping = true
        board.dismissHandoff()
        try board.startFlight(
          .apply(done: { [weak self] text in
            guard let self, self.stepping else { return }
            self.stepping = false
            try self.stepped(text, action: action, raised: raised, watched: watched)
          }), shows: true)
        return
      }
      return try stepped(text, action: action, raised: raised, watched: watched)
    }
    try stepped(board.engine.call("replayStep"), action: action, raised: raised, watched: watched)
  }

  private func stepped(_ text: String, action: JSONText, raised: Int?, watched: Bool) throws {
    struct Stepped: Decodable { let recording: Recording? }
    readInfo(try JSONNode.parse(text)["replay"])
    let out = try JSONDecoder().decode(Stepped.self, from: Data(text.utf8))
    board.dismissHandoff()
    if let recording = out.recording {
      try board.beginPlayback(recording)
    } else if watched {
      // a raise is watched being made, as it was in the match
      let a = try? JSONNode.parse(action.text)
      try board.watchRaise(end: raised, choice: a?["choice"]?.int, which: a?["which"]?.int)
    } else {
      let view: ViewOutput = try board.read("view")
      board.need = view.need
      try board.adopt(view)
    }
  }

  private func kind(of action: JSONText) -> String? {
    (try? JSONNode.parse(action.text))?["type"]?.string
  }

  /// The last action has played: the end card. This engine may have gone another way
  /// than the match did, and then the result is the match's own.
  private func finish() {
    ended = true
    single = false
    playing = false
    if info.differs || board.need?.kind != "over", let last {
      restored = true
      _ = try? board.engine.call("replayEnd")
      try? board.restoreFromOutside(last.snap, replay: kept?.raw, engine: last.engine)
      board.dismissHandoff()
      board.acceptsInput = false
      board.runsComputer = false
    }
    revision += 1
  }

  // MARK: - the match's emotes

  /// From action `i` on, the emotes after it wait again.
  private func emotesFrom(_ i: Int) {
    emotes?.clear()
    emotesWaiting = []
    emoteNext = kept?.emotes.firstIndex { $0.s >= i } ?? kept?.emotes.count ?? 0
  }

  /// `dt` real seconds. An emote waits once its action has played, then plays at its place.
  private func emoteTick(_ dt: Double) {
    guard let emotes, emotes.on, let sent = kept?.emotes else { return }
    let busy = board.playing || board.raiseShowing || stepping
    while emoteNext < sent.count {
      let e = sent[emoteNext]
      if e.s > info.i || (e.s > 0 && e.s == info.i && busy) { break }
      emoteNext += 1
      emotesWaiting.append((e, e.wait(at: speed)))
    }
    guard !emotesWaiting.isEmpty else { return }
    let near = !board.wideOn && board.need?.side == "B" ? "B" : "A"
    for i in emotesWaiting.indices { emotesWaiting[i].left -= dt }
    for due in emotesWaiting where due.left <= 0 { emotes.replayed(due.emote, near: near) }
    emotesWaiting.removeAll { $0.left <= 0 }
  }
}

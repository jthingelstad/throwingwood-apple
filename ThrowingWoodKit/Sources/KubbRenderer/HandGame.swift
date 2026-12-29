import Foundation
import KubbEngine
import KubbPitch

struct ModeView: Decodable {
  let id: String
  let baseball: BaseballScore?
  let power: PowerScore?
  let race: RaceScore?
  enum Keys: String, CodingKey { case id }
  init(from decoder: Decoder) throws {
    id = try decoder.container(keyedBy: Keys.self).decode(String.self, forKey: .id)
    baseball = id == "baseball" ? try BaseballScore(from: decoder) : nil
    power = id == "power" ? try PowerScore(from: decoder) : nil
    race = id == "speed" ? try RaceScore(from: decoder).toldApart() : nil
  }
}

struct PowerScore: Decodable {
  struct Move: Decodable, Identifiable {
    struct Target: Decodable { let kubb: String; let x, y: Double }
    let id, name, words, kind: String
    let ok: Bool
    let aim, why: String?
    let cost: Int
    struct Area: Decodable {
      struct Keep: Decodable { let x, y, r: Double }
      let x0, x1, y0, y1, r: Double
      let keep: [Keep]
      func spot(column: Int, row: Int) -> CGPoint? {
        let x = x0 + (x1 - x0) * (Double(column) + 0.5) / 5
        let y = y1 + (y0 - y1) * (Double(row) + 0.5) / 3
        if keep.contains(where: { hypot($0.x - x, $0.y - y) < r + $0.r }) { return nil }
        return CGPoint(x: x, y: y)
      }
    }
    enum Targets: Decodable {
      case pieces([Target]), area(Area)
      init(from decoder: Decoder) throws {
        if let list = try? [Target](from: decoder) { self = .pieces(list) } else { self = .area(try Area(from: decoder)) }
      }
    }
    let targets: Targets?
  }
  let moves: [Move]
  let power: [String: Int]
  let cap: Int
  let armed: String?
  let frame: String
  struct Side: Decodable { let earned, spent: Int }
  /// The move that took the most, `felled` kubbs; empty until one has been used.
  struct Best: Decodable { let move, side: String?, felled: Int? }
  struct Totals: Decodable {
    let A, B: Side?
    let best: Best?
    subscript(side: String) -> Side? { side == "B" ? B : A }
    private enum Key: String, CodingKey { case A, B, best }
    init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: Key.self)
      A = try c.decodeIfPresent(Side.self, forKey: .A)
      B = try c.decodeIfPresent(Side.self, forKey: .B)
      best = try? c.decodeIfPresent(Best.self, forKey: .best)
    }
  }
  var totals: Totals?
  /// What stands on the pitch, what the last action caused, and the boulder's size (PowerMarks.swift).
  var effects: PowerList<PowerEffect>?
  var events: PowerList<PowerEvent>?
  var boulder: PowerBoulder?
}

/// Read from need().variant, never reconstructed from hits in the client.
struct BaseballScore: Decodable, Equatable {
  struct Line: Decodable, Equatable {
    let R, K, LS: Int
    /// Runs by inning, nil for one not played.
    var innings: [Int?]?
    func runs(_ inning: Int) -> Int? {
      guard let innings, innings.indices.contains(inning - 1) else { return nil }
      return innings[inning - 1]
    }
  }
  struct Box: Decodable, Equatable { let batons, hits, runs, kings, strikeouts, left: Int }
  struct ThrowOff: Decodable, Equatable {
    let round: Int
    var A, B: String?
    func said(_ side: String) -> String? { side == "A" ? A : B }
  }
  let id, phase, half, away: String
  let rev, inning, innings, batonsLeft, strikes: Int
  let unlimited: Bool?
  let line: [String: Line]
  var box: [String: Box]?
  /// Who won the lag, while they choose; how the game ended.
  var chooser, how: String?
  var throwoff: ThrowOff?
  /// What the last throw or choice caused (BaseballMoments).
  var events: Events?
  /// A kubb left standing that the defender puts on its baseline by hand (phase "place").
  var place: ModePlace?
  /// The field kubbs on the baseline at bat, which must fall first: painted red.
  struct First: Decodable, Equatable { let id: String }
  var first: [First]?
  /// The frame a place's x is in.
  var frame: String?
}

/// Solo 4.x play. The same session used by the normal pitch owns the scene,
/// playback, bot and save. Playback of a finished game uses a separate board.
@MainActor final class HandGame {
  enum Mode: String, CaseIterable {
    case kubb, baseball, power, kingrace, many, practice
    var racing: Bool { self == .kingrace || self == .many }
    var darkVenue: Bool { self == .power }
    var variant: String? { self == .kubb || self == .practice ? nil : racing ? "speed" : rawValue }
  }
  enum Lesson { case guided, repeatField }
  /// What is kept of a game under way (the web's modes/solo.js).
  enum Kept: Equatable {
    case none, resumable
    /// Begun by an older engine or an older revision of the mode's rules: it cannot go on.
    case changed
    case unread
  }
  enum Failure: Error { case unsupported, noSave, refused }
  struct Setup {
    var mode: Mode
    var name: String = "Brave Birch"
    var level = "easy"
    var computer = "beginner"
    var innings = 6
    var seed: Int?
    var start: JS?
    /// The same game again: a new seed, and a start of its own.
    var again: Setup {
      var next = self
      (next.seed, next.start) = (nil, nil)
      return next
    }
  }

  let board: PitchSession
  let online: OnlinePitch?
  let replay: SoloReplay?
  let defaults: UserDefaults
  let directory: URL
  private(set) var current: Setup?
  /// The game its pitch plays: of Speed's two, known once the pitch has said.
  func followPitch() {
    guard let online else { return }
    let plays = online.pitch.plays
    current = Setup(mode: plays.isMany ? .many : plays.variant == "speed" ? .kingrace : Mode(rawValue: plays.id) ?? .kubb)
  }
  private(set) var lesson: Lesson?
  private var awaitingLanding = false
  private(set) var fumbles = 0
  /// What to change after a lesson throw that knocked nothing down, a `timedHand` word:
  /// the web's `correction` (src/game/hand.js), nil where no one thing would put it right.
  private(set) var correction: String?
  nonisolated static func correction(_ result: ThrowResult) -> String? {
    guard (result.down ?? 0) == 0, result.legal != false, result.hit == nil,
      let v = result.verdicts, let power = v.powerV, let release = v.releaseV else { return nil }
    if power != 0 { return release != 0 ? nil : power < 0 ? "short" : "long" }
    let side = v.sideV ?? 0
    if release < 0, side > 0 { return "right" }
    if release > 0, side < 0 { return "left" }
    return release == 0 ? "aimAgain" : nil
  }
  private var contact: UInt64?
  private var held: Set<HandThrow.Button> = []
  private(set) var hand: HandThrow?
  /// The last release: the arm it stopped at, and when. The empty hand shows a moment more.
  private(set) var flown: (stop: Double, at: TimeInterval)?
  /// The last swing was let down (the web's timedLast.letDown).
  private var letDown = false
  private var miss: (reason: HandThrow.Miss, at: TimeInterval)?
  private let lag: TimeInterval
  static let learned = "pitch.handTaught"
  nonisolated static let levelKey = "pitch.handLevel"
  var active: Bool { current != nil || replay != nil }
  var swinging: Bool { hand?.aimLocked == true }
  var score: BaseballScore? { board.need?.variant?.baseball }
  var power: PowerScore? { board.need?.variant?.power }
  private var playable: Bool {
    guard let online else { return replay == nil }
    return online.stage == .match && online.controller.state == .match && online.pitch.status == .open
      && !online.observing && board.need?.variant?.id == online.pitch.variant
  }
  let clock: RaceClock
  /// Baseball's words over the pitch and its card between halves: the game waits for them.
  let moments = BaseballMoments()
  private var saying: Bool {
    if !board.playing { moments.see(score, need: board.need) }
    return moments.holding
  }
  var race: RaceScore? { board.need?.variant?.race }
  /// The race's time on the screen: a replay's is that of the last throw it has played.
  var raceMs: Int { race.map { clock.raced($0, replaying: replay != nil) } ?? clock.ms }

  func venue(selected: Mode) -> Mode {
    lesson == nil ? current?.mode ?? selected : .practice
  }

  /// Nothing of this place moves on its own: the race's hall has no sky, and no race is on.
  func still(selected: Mode) -> Bool {
    guard venue(selected: selected).racing else { return false }
    return race == nil || race?.phase == "over"
  }

  /// Setup and invitations have no live score. Draw the selected venue,
  /// then follow the actual room or solo game through the result. Never
  /// change the engine's board or carry a previous game's decoration.
  func picture(selected: Mode, aiming: Bool) -> PitchScene {
    var scene = board.scene
    let mode = venue(selected: selected)
    let live = active && (online == nil || online?.stage == .match)
    let status = live ? board.need?.variant : nil
    scene.park = mode == .baseball ? status?.baseball.map { ParkBoard($0) } ?? ParkBoard() : nil
    scene.cheered = moments.cheerAge
    scene.forge = mode == .power ? PitchScene.Furnace(status?.power) : nil
    scene.speedLane = mode.racing ? status?.race?.lane ?? "A" : nil
    scene.speedBoard = mode.racing ? status?.race.map { clock.board($0, replaying: replay != nil) } : nil
    scene.sidePitches = mode.racing ? (status?.race == nil ? [:] : clock.beside) : nil
    if mode.racing, status?.race != nil, let watched = clock.watched { scene.items = watched }
    if mode == .many, let race = status?.race { clock.dress(&scene, race, reduced: board.reduceMotion, replaying: replay != nil) }
    if !aiming || !live || board.need?.kind == "over" {
      scene.arc = nil
      scene.marker = nil
      scene.thrower = nil
    }
    return board.aimed(scene, device: lesson == nil ? level : "easy", swinging: swinging)
  }

  /// Power's tray is out, or a bought move is being put on the pitch (PowerPick): no throw
  /// starts meanwhile.
  var spotting = false
  /// Power may be spent: this player's throw, not yet swung.
  var canSpend: Bool { ready && !swinging && board.need?.kind == "throw" }
  /// Why the engine refused the last action, in its own word (Power's `why`).
  private(set) var refusal: String?
  var canThrow: Bool { ready && !spotting }
  private var ready: Bool { open && clock.canThrow(race) }
  private var open: Bool { active && playable && board.canAim && !awaitingLanding }
  /// The aim, ARC and TILT may be set: before a race's GO too, when nothing can be thrown.
  var mayAim: Bool {
    #if os(tvOS)
    canThrow
    #else
    open && clock.canAim(race) && !spotting
    #endif
  }
  var choosing: Bool {
    playable && board.acceptsInput && !board.playing && !board.saying && board.need?.kind == "variant" && board.need?.cpu == false && score?.place == nil
  }

  init(
    appVersion: String, defaults: UserDefaults, directory: URL, lag: TimeInterval = 0,
    catalog: EngineCatalog? = nil, online: OnlinePitch? = nil, replay: SoloReplay? = nil
  ) throws {
    self.online = online
    self.replay = replay
    board = try replay?.board ?? online?.board ?? PitchSession(appVersion: appVersion, catalog: catalog ?? .bundled)
    // (a shared pitch's engine is known to have it, and its dial has none while others throw)
    guard replay != nil || online != nil || board.dial.timing != nil else { throw Failure.unsupported }
    board.handoffCues = true
    board.cpuSpeed = CpuSpeed.load(defaults)
    clock = RaceClock(defaults: defaults)
    self.defaults = defaults
    self.directory = directory
    self.lag = lag
    if replay == nil { board.holds = { [weak self] in self?.saying == true } }
    followPitch()
  }

  /// Where the kept game stands, in a few words (the web's `brief`), beside its save.
  private func briefFile(_ mode: Mode) -> URL { directory.appending(path: mode.rawValue + ".brief") }
  func brief(_ mode: Mode) -> String? {
    guard let words = try? String(contentsOf: briefFile(mode), encoding: .utf8), !words.isEmpty else { return nil }
    return words
  }
  private var briefed: String?
  func keepBrief() {
    guard online == nil, replay == nil, lesson == nil, let mode = current?.mode, mode != .practice else { return }
    let words = briefNow ?? ""
    if board.need?.kind == "over" { listFinished(mode, words) }
    guard words != briefed, (try? words.write(to: briefFile(mode), atomically: true, encoding: .utf8)) != nil else { return }
    briefed = words
  }
  /// The finished game goes on this device's list for Games, once.
  private var listed = false
  private func listFinished(_ mode: Mode, _ words: String) {
    guard !listed, let variant = mode.variant, let now = try? board.engine.hash(),
      save(mode).finishedMatch()?.finalHash == now else { return }
    listed = true
    let rivals = race?.many == nil ? nil : race.map { $0.lanes.count - 1 }
    let game = FinishedModeGame(id: now, at: Date(), brief: words, level: current?.computer, rivals: rivals)
    ModeGamesStore.add(game, to: variant, in: directory)
  }
  private var briefNow: String? {
    if let score {
      let words = BaseballWords(score: score) { _ in "" }.brief
      return score.innings == 6 ? words : words + " · " + ScreenWords.shared.label("\(score.innings) innings")
    }
    if power != nil, board.need?.kind == "over" {
      guard let won = board.need?.winner?.winner else { return nil }
      return won == "A" ? GamesWords.youWon : GamesWords.youLost
    }
    if let power { return gameText("Power \(power.power["A"] ?? 0) to \(power.power["B"] ?? 0)") }
    return race?.brief
  }

  func save(_ mode: Mode) -> MatchSave {
    MatchSave(file: directory.appending(path: mode.rawValue + ".json"))
  }

  var level: String {
    for key in [Self.levelKey, ThrowChoice.key] {
      if let v = defaults.string(forKey: key), ThrowChoice.choices.contains(where: { $0.id == v }) { return v }
    }
    return "easy"
  }

  func kept(_ mode: Mode) -> Kept {
    guard mode != .practice, (try? save(mode).holdsUnfinished()) == true else { return .none }
    guard let text = try? save(mode).read(), let snap = try? JSONNode.parse(text), snap.kind == .object else { return .unread }
    guard PitchSession.engineOf(text) == board.catalog.newest else { return .changed }
    guard let id = mode.variant else { return .resumable }
    guard let modes = try? JSONNode.parse(board.engine.call("modes")),
      let now = modes["modes"]?.items.first(where: { $0["id"]?.string == id }) else { return .resumable }
    let opts = snap["opts"]
    // a race keeps its game's rules number in its options
    let made = mode.racing ? opts?["variantOptions"] : snap["save"]?["game"]?["variant"]
    guard opts?["variantRev"]?.int == now["rev"]?.int else { return .changed }
    let rules = now["games"]?.items.first { $0["id"]?.string == opts?["game"]?.string }?["rules"]?.int
    return made?["rules"]?.int == rules ? .resumable : .changed
  }

  /// A Baseball game kept from before a kubb left standing was placed by hand (rules 4): the
  /// card says what changed in its own words (the web's `changed` in modes/baseball/index.js).
  func beganBeforePlacing(_ mode: Mode) -> Bool {
    guard mode == .baseball, let text = try? save(mode).read(),
      let rev = (try? JSONNode.parse(text))?["opts"]?["variantRev"]?.int else { return false }
    return rev < 4
  }

  /// `replacing`: a kept game that turned out not to open gives way too.
  func begin(_ setup: Setup, guide: Bool = false, replacing: Bool = false) throws {
    guard !active, ThrowChoice.choices.contains(where: { $0.id == setup.level }),
      board.options.levels.contains(setup.computer), (6...9).contains(setup.innings)
    else { throw Failure.refused }
    if !replacing, kept(setup.mode) == .resumable { throw Failure.refused }
    try board.useEngine(minor: nil)
    if guide || HandMilestones.newPlayer(defaults) {
      try field(.guided)
    } else {
      try launch(setup)
    }
    current = setup
  }

  private func field(_ step: Lesson) throws {
    board.clearBlasts()
    try interrupt()
    try board.practice(throw: "easy")
    let v: ViewOutput = try board.read("new", #"{"mode":"practice","throw":"easy","scene":"day","lesson":"field","seed":7}"#)
    try board.adopt(v)
    lesson = step
    fumbles = 0
    correction = nil
    awaitingLanding = false
  }

  func guideAgain() throws {
    guard lesson == .repeatField, !board.playing else { return }
    try field(.guided)
  }

  func finishLesson(skipped: Bool = true) throws {
    guard lesson != nil, let current else { return }
    try interrupt()
    try board.skipPlayback()
    try launch(current)
    board.handCounts?.lesson(skipped: skipped)
    defaults.set(true, forKey: Self.learned)
  }

  private func launch(_ setup: Setup) throws {
    board.clearBlasts()
    moments.reset()
    listed = false
    switch setup.mode {
    case .practice:
      try board.practice(throw: setup.level)
    case .kubb:
      try board.startSolo(
        name: setup.name, selections: ["computer": setup.computer, "togo": "on"], throw: setup.level,
        save: save(.kubb), seed: setup.seed)
    case .baseball, .power, .kingrace, .many:
      let bot = setup.computer.capitalized + " Bot"
      var person: [(String, JS)] = [("name", .string(setup.name))]
      if !setup.mode.racing, let level = ThrowChoice.sent(setup.level) { person.append(("throw", .string(level))) }
      var options: [(String, JS)] = [
        ("mode", .string("match")), ("variant", .string(setup.mode.variant ?? "")),
        ("seed", .int(setup.seed ?? Self.testThrow?.seed ?? Int.random(in: 0..<2_147_483_648))),
        ("first", .string("B")), ("cpu", .string("B")), ("computer", .string(setup.computer)),
        ("start", setup.start ?? MatchClock.start()),
        ("teams", .object([
          ("A", .object([("name", .string(setup.name)), ("players", .array([.object(person)]))])),
          ("B", .object([("name", .string(bot)), ("players", .array([
            .object([("name", .string(bot)), ("level", .string(setup.computer))])
          ]))])),
        ])),
      ]
      if setup.mode.racing {
        options.append(("scene", .string("speedway")))
        options.append(("game", .string(setup.mode.rawValue)))
        options.append(("variantOptions", try RaceClock.options(for: setup, engine: board.engine)))
        clock.reset()
      }
      if setup.mode == .power { options.append(("scene", .string("forge"))) }
      // (a mode that opens with a throw to go: both throw at once, on a count)
      if !setup.mode.racing { options.append(("togoTogether", .bool(true))) }
      if setup.mode == .baseball && setup.innings != 6 { options.append(("variantOptions", .object([("innings", .int(setup.innings))]))) }
      try board.openMatch("new", json: JS.object(options).ascii, save: save(setup.mode))
      try board.checkpoint()
      // one game waits in a mode, the newest: a new Kubb 99 takes the place of a King Race
      if setup.mode.racing {
        for other in Mode.allCases where other.racing && other != setup.mode && kept(other) != .none { try? save(other).clear() }
      }
    }
    lesson = nil
    awaitingLanding = false
  }

  func resume(_ mode: Mode) throws {
    guard !active, mode != .practice, let text = try save(mode).read() else { throw Failure.noSave }
    let snap = try JSONNode.parse(text)
    guard PitchSession.engineOf(text) == board.catalog.newest,
      snap["opts"]?["variant"]?.string == mode.variant,
      !mode.racing || (snap["race"]?["game"]?.string == mode.rawValue)
    else { throw Failure.unsupported }
    moments.reset()
    listed = false
    try board.restore(text, save: save(mode))
    clock.reset()
    current = Setup(mode: mode, saved: snap["opts"])
    lesson = nil
    awaitingLanding = false
  }

  func bat(first: Bool) throws {
    guard choosing else { return }
    let action = JS.object([("type", .string("variant")), ("act", .string("choose")),
                            ("bat", .string(first ? "first" : "last"))]).json
    try apply(action)
  }

  /// PLACE IT: a punishment kubb, or the kubb Baseball asks for.
  func place() throws {
    guard placing else { return }
    guard let place = board.placeAsked else { return try board.placePunishment() }
    guard let c = board.cursor else { return }
    try apply(JS.object([("type", .string("variant")), ("act", .string("place")), ("x", .number(c.x)),
                         ("kubb", .string(place.kubb)), ("frame", .string(score?.frame ?? "A"))]).json)
  }

  func buy(_ id: String, kubb: String? = nil, at point: CGPoint? = nil) throws {
    refusal = nil
    guard playable, ready, !swinging, power?.moves.contains(where: { $0.id == id && $0.ok }) == true
    else { throw Failure.refused }
    var fields: [(String, JS)] = [("type", .string("variant")), ("act", .string("buy")), ("move", .string(id))]
    if let kubb { fields.append(("kubb", .string(kubb))) }
    if let point, let frame = power?.frame {
      fields += [("x", .number(point.x)), ("y", .number(point.y)), ("frame", .string(frame))]
    }
    try apply(JS.object(fields).json)
  }

  private func apply(_ action: JSONText) throws {
    if let online {
      // an online game's board refuses as a solo one does: its reason is kept the same way
      do { return try online.act(JSONText(board.stamped(action.text))) } catch {
        refusal = online.refusedWhy
        throw error
      }
    }
    let out = try JSONNode.parse(board.engine.call("apply", json: action.text))
    guard out["ok"]?.bool == true else {
      refusal = out["why"]?.string
      throw Failure.refused
    }
    try board.committed(action)
    try board.adopt(board.read("view"))
  }

  func tick(dt: Double, at now: TimeInterval) throws {
    if let replay {
      try replay.tick(dt)
      clock.look(board, race: race, flying: false, now: now)
      return
    }
    guard active else { return }
    moments.tick(dt)
    if race != nil {
      // Lanes use their own frame pump instead of OnlinePitch.tick.
      if let online { online.emotes.frame(now: online.clock.ms) }
      // the race made again, after a line that dropped: nothing in it moves until it stands
      if let online, online.controller.inFlight {
        try interrupt()
        try online.tick(dt)
        return
      }
      if let event = hand?.expire(through: now) { try handle(event, at: now) }
      if let online, online.stage != .match || online.pitch.status != .open { try interrupt(); return }
      try clock.advance(game: self, dt: dt, now: now)
      clock.many.quiet = swinging
      clock.many.shared = online != nil
      clock.many.away = { [weak online] in online?.awayLanes ?? [] }
      clock.look(board, race: race, now: now)
      if swinging && !canThrow { try interrupt() }
      return
    }
    if let online {
      if let contact, !board.isMeterContact(contact) || !canThrow { try interrupt() }
      if let event = hand?.expire(through: now) { try handle(event, at: now) }
      try countToGo(now)
      try online.tick(dt)
      return
    }
    if let event = hand?.expire(through: now) { try handle(event, at: now) }
    try countToGo(now)
    if !board.playing, !board.saying, board.need?.kind == "variant", board.need?.cpu == true {
      let result = try JSONNode.parse(board.engine.call("frame", json: board.stamped("{}")))
      guard let action = result["action"], action["type"]?.string == "variant" else { throw Failure.refused }
      try board.committed(action.raw)
      try board.adopt(board.read("view"))
    }
    try board.tick(dt)
    if awaitingLanding && !board.playing {
      if lesson == .guided { try field(.repeatField) }
      else if (board.result?.down ?? 0) > 0 { try finishLesson(skipped: false) }
      else {
        awaitingLanding = false
        fumbles += 1
        correction = board.result.flatMap(Self.correction)
      }
    }
  }

  /// The throw to go's count, which starts the swing itself (TogoCount.swift).
  private func countToGo(_ now: TimeInterval) throws {
    try board.togoStep(now: now, swinging: swinging, letDown: miss?.at) { at in
      guard canThrow, held.isEmpty else { return false }
      hand = nil
      try press(.primaryClick, at: at, onButton: true)
      up(.primaryClick)
      return swinging
    }
  }

  /// The words that teach the throw, when the web has them (game/hand.js handCue and its
  /// caller): the two taps as they come and why a swing was let down. None on Hard, nor in a
  /// race until a swing was let down, nor while the king's own warning stands there. "Pick a
  /// target" is Practice's.
  func cue(at now: TimeInterval, words: HandWords) -> String? {
    guard canThrow else { return nil }
    if lesson == nil {
      if board.kingWarning || (race != nil && !letDown) { return nil }
      if hand?.aimLocked == true, (current?.level ?? level) == "hard" { return nil }
    }
    if let frame = hand?.frame(at: now) { return words.cue(frame) }
    if let miss, now < miss.at + 3 { return words.cue(miss.reason) }
    if lesson == .guided { return words.message("timedHand.ready") }
    if lesson == .repeatField { return words.message("timedHand." + (correction ?? "moving")) }
    return nil
  }

  func down(_ button: HandThrow.Button, at time: TimeInterval, onButton: Bool = false) throws {
    // the count starts the swing of a throw to go, not a press
    guard !board.togoCounts || swinging else { return }
    try press(button, at: time, onButton: onButton)
  }
  private func press(_ button: HandThrow.Button, at time: TimeInterval, onButton: Bool) throws {
    guard canThrow, held.insert(button).inserted, held.count == 1 else { return }
    // A new aim gets a new dial, but does not skip the let-down pause.
    if let miss, time < miss.at + TimedThrow.tune.rearm { return }
    if hand == nil {
      // the last throw's words go as the next one starts, as in Kubb (BoardView.throwPress)
      if board.result != nil { board.verdictAway() }
      // an open ARC or TILT closes, and its last place counts
      if board.openPlate != nil { try board.tapPlate(nil) }
      // a UI test's swing waits at each mark, as the lesson's does: its presses come late
      hand = HandThrow(dial: board.dial, guided: lesson == .guided || Self.testThrow != nil, lag: lag)
    }
    if let event = hand?.press(button, at: time, onThrowButton: onButton) { try handle(event, at: time) }
  }
  func up(_ button: HandThrow.Button) {
    held.remove(button)
    hand?.lift(button)
  }
  /// A UI test says how a throw goes, however it was timed (`TW_TEST_THROW`, a Debug build
  /// only): `won` or `lost`, the opening throw of a new game; `best` or `short`, every throw.
  /// `pull` is the part of the meter's best pull the baton gets.
  struct TestThrow {
    let pull: Double, every: Bool
    var seed: Int { 7 }
    func hand(_ best: HandTiming) -> HandThrow.Hand { .init(back: best.back * pull, stop: best.stop) }
  }
  static func testThrow(_ name: String?) -> TestThrow? {
    switch name {
    case "won": .init(pull: 1, every: false)
    case "lost": .init(pull: 0.6, every: false)
    case "best": .init(pull: 1, every: true)
    case "short": .init(pull: 0.6, every: true)
    default: nil
    }
  }
  /// The finger that aims, and the lens it leaves for a moment (HandControls.swift).
  var aimTouch: AimTouch?
  /// The batons this device threw that the engine took, for a UI test to read ("hand.thrown").
  private(set) var thrown = 0
  static var tested: Bool { testThrow != nil }
  #if DEBUG
  private static let testThrow = testThrow(ProcessInfo.processInfo.environment["TW_TEST_THROW"])
  /// To look at a whole game in the simulator (`TW_TEST_PLAYS`, a Debug build only): the
  /// throw button presses itself this often, in seconds. With `TW_TEST_THROW`.
  static let plays = tested ? ProcessInfo.processInfo.environment["TW_TEST_PLAYS"].flatMap(Double.init) : nil
  #else
  private static let testThrow: TestThrow? = nil
  static let plays: Double? = nil
  #endif

  private func handle(_ event: HandThrow.Event, at time: TimeInterval) throws {
    switch event {
    case .started:
      miss = nil
      contact = board.beginMeterInput()
      if contact == nil { try interrupt() }
    case .swinging: break
    case .letDown(let why):
      fumbles += 1
      letDown = true
      if board.handCounts != nil && lesson == nil && race == nil && board.need?.kid != true { AppCounter.shared.count(.action(.handLetDown)) }
      miss = (why, time)
      contact = nil
      try board.cancelInput()
    case .release(let measured):
      let test = Self.testThrow.flatMap { $0.every || board.togoToThrow ? $0 : nil }
      let value = test.flatMap { t in board.dial.timing.map(t.hand) } ?? measured
      hand = nil
      flown = (value.stop, time)
      letDown = false
      defer { contact = nil }
      guard let contact else { throw Failure.refused }
      if race != nil {
        guard board.isMeterContact(contact) else { throw Failure.refused }
        board.resetContact()
        try clock.advance(game: self, dt: 1.0 / 60, now: time, hand: value)
        thrown += 1
        return
      }
      let accepted = try online?.applyHand(value, contact: contact) ?? board.applyHand(value, contact: contact, lesson: lesson != nil)
      guard accepted else { throw Failure.refused }
      thrown += 1
      awaitingLanding = lesson != nil
    }
  }

  /// One D-pad crossing out of neutral is a press. During a swing every
  /// direction measures the arm. Rolling into a diagonal never presses twice.
  func direction(_ delta: Int, at time: TimeInterval, size: CGSize) throws {
    guard delta != 0 else { up(.remoteDirection); return }
    guard mayAim else { return }
    if swinging {
      try down(.remoteDirection, at: time)
    } else if held.insert(.remoteDirection).inserted, held.count == 1 {
      try step(delta, size: size)
    }
  }

  func step(_ delta: Int, size: CGSize) throws {
    guard mayAim, !swinging, lesson == nil else { return }
    hand = nil
    try board.stepTarget(delta, size: size)
  }

  /// The arrow keys and the left stick (INPUTS.md): the target a little that way, in points.
  func nudge(_ by: CGVector) throws {
    guard mayAim, !swinging, lesson == nil else { return }
    hand = nil
    try board.nudgeAim(by: by)
  }

  /// W A S D and the right stick: where the player stands, in metres (up is towards the pitch).
  func stand(dx: Double, dy: Double) throws {
    guard mayAim, !swinging, lesson == nil else { return }
    hand = nil
    try board.standStep(dx: dx, dy: dy)
  }

  /// A hand let down stays drawn until the next aim.
  func putHandAway() { hand = nil }

  func aim(_ point: CGPoint, size: CGSize) throws {
    guard mayAim, !swinging, lesson == nil else { return }
    hand = nil
    try board.tapAim(at: point, size: size)
  }

  func interrupt() throws {
    aimTouch = nil
    held.removeAll()
    hand = nil
    miss = nil
    if contact != nil { contact = nil; try board.cancelInput() }
  }

  func pause() throws {
    if let replay { replay.setPlaying(false); return }
    try interrupt()
    clock.pause()
    if let online { online.finishFlights(); return }
    try board.finishFlight()
    try board.checkpoint()
  }

  func close() throws {
    try pause()
    online?.close()
    replay?.close()
    moments.reset()
    listed = false
    lesson = nil
    current = nil
    awaitingLanding = false
  }
}

extension HandGame.Setup {
  /// The setup a saved match was made with, from its options, so that a rematch plays the
  /// game resumed (the web's src/modes/solo.js). The engine leaves out what is its own
  /// default: a Club computer, the Standard throw. A race has no throw level.
  init(mode: HandGame.Mode, saved opts: JSONNode?) {
    self.init(mode: mode)
    let me = opts?["teams"]?["A"]?["players"]?.items.first
    if let kept = me?["name"]?.string { name = kept }
    level = me?["throw"]?.string ?? ThrowChoice.standard
    computer = opts?["computer"]?.string ?? "club"
    innings = opts?["variantOptions"]?["innings"]?.int ?? innings
  }
}

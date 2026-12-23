import Foundation
import KubbEngine
import KubbPitch

/// Read from need().variant, never reconstructed from hits in the client.
struct BaseballScore: Decodable {
  struct Line: Decodable { let R, K, LS: Int }
  let id, phase, half, away: String
  let rev, inning, innings, batonsLeft, strikes: Int
  let unlimited: Bool?
  let line: [String: Line]
}

/// Solo 4.x play. The same session used by the normal pitch owns the scene,
/// playback, bot and save. No 4.x game is offered to a live service.
@MainActor final class HandGame {
  enum Mode: String, CaseIterable { case kubb, baseball, practice }
  enum Lesson { case guided, repeatField }
  enum Failure: Error { case unsupported, noSave, refused }
  struct Setup {
    var mode: Mode
    var name: String = "Brave Birch"
    var level = "easy"
    var computer = "beginner"
    var innings = 6
    var seed: Int?
    var start: JS?
  }

  let board: PitchSession
  let online: OnlinePitch?
  let defaults: UserDefaults
  let directory: URL
  private(set) var current: Setup?
  private(set) var lesson: Lesson?
  private var awaitingLanding = false
  private(set) var fumbles = 0
  private var contact: UInt64?
  private var held: Set<HandThrow.Button> = []
  private(set) var hand: HandThrow?
  private var miss: (reason: HandThrow.Miss, at: TimeInterval)?
  private let lag: TimeInterval
  static let learned = "pitch.handTaught"
  static let levelKey = "pitch.handLevel"
  var active: Bool { current != nil }
  var swinging: Bool { hand?.aimLocked == true }
  var score: BaseballScore? { board.need?.variant }
  private var playable: Bool {
    guard let online else { return true }
    return online.stage == .match && online.controller.state == .match && online.pitch.status == .open
      && !online.observing && score?.id == "baseball"
  }
  var canThrow: Bool { active && playable && board.canAim && !awaitingLanding }
  var choosing: Bool {
    playable && board.acceptsInput && !board.playing && board.need?.kind == "variant" && board.need?.cpu == false
  }

  init(
    appVersion: String, defaults: UserDefaults, directory: URL, lag: TimeInterval = 0,
    catalog: EngineCatalog? = nil, online: OnlinePitch? = nil
  ) throws {
    self.online = online
    board = try online?.board ?? PitchSession(appVersion: appVersion, catalog: catalog ?? .development())
    guard board.dial.timing != nil else { throw Failure.unsupported }
    if online != nil { current = Setup(mode: .baseball) }
    board.handoffCues = true
    board.cpuSpeed = CpuSpeed.load(defaults)
    self.defaults = defaults
    self.directory = directory
    self.lag = lag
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

  func begin(_ setup: Setup, guide: Bool = false) throws {
    guard !active, ThrowChoice.choices.contains(where: { $0.id == setup.level }),
      board.options.levels.contains(setup.computer), (6...9).contains(setup.innings)
    else { throw Failure.refused }
    if setup.mode != .practice, try save(setup.mode).holdsUnfinished() { throw Failure.refused }
    try board.useEngine(minor: nil)
    if guide || !defaults.bool(forKey: Self.learned) {
      try field(.guided)
    } else {
      try launch(setup)
    }
    current = setup
  }

  private func field(_ step: Lesson) throws {
    try interrupt()
    try board.practice(throw: "easy")
    let v: ViewOutput = try board.read("new", #"{"mode":"practice","throw":"easy","scene":"day","lesson":"field","seed":7}"#)
    try board.adopt(v)
    lesson = step
    fumbles = 0
    awaitingLanding = false
  }

  func guideAgain() throws {
    guard lesson == .repeatField, !board.playing else { return }
    try field(.guided)
  }

  func finishLesson() throws {
    guard lesson != nil, let current else { return }
    try interrupt()
    try board.skipPlayback()
    try launch(current)
    defaults.set(true, forKey: Self.learned)
  }

  private func launch(_ setup: Setup) throws {
    switch setup.mode {
    case .practice:
      try board.practice(throw: setup.level)
    case .kubb:
      try board.startSolo(
        name: setup.name, selections: ["computer": setup.computer, "togo": "on"], throw: setup.level,
        save: save(.kubb), seed: setup.seed)
    case .baseball:
      let bot = setup.computer.capitalized + " Bot"
      var person: [(String, JS)] = [("name", .string(setup.name))]
      if let level = ThrowChoice.sent(setup.level) { person.append(("throw", .string(level))) }
      var options: [(String, JS)] = [
        ("mode", .string("match")), ("variant", .string("baseball")),
        ("seed", .int(setup.seed ?? Int.random(in: 0..<2_147_483_648))),
        ("first", .string("B")), ("cpu", .string("B")), ("computer", .string(setup.computer)),
        ("start", setup.start ?? MatchClock.start()),
        ("teams", .object([
          ("A", .object([("name", .string(setup.name)), ("players", .array([.object(person)]))])),
          ("B", .object([("name", .string(bot)), ("players", .array([
            .object([("name", .string(bot)), ("level", .string(setup.computer))])
          ]))])),
        ])),
      ]
      if setup.innings != 6 { options.append(("variantOptions", .object([("innings", .int(setup.innings))]))) }
      try board.openMatch("new", json: JS.object(options).ascii, save: save(.baseball))
      try board.checkpoint()
    }
    lesson = nil
    awaitingLanding = false
  }

  func resume(_ mode: Mode) throws {
    guard !active, mode != .practice, let text = try save(mode).read() else { throw Failure.noSave }
    let snap = try JSONNode.parse(text)
    guard PitchSession.engineOf(text) == board.catalog.newest,
      (snap["opts"]?["variant"]?.string == (mode == .baseball ? "baseball" : nil))
    else { throw Failure.unsupported }
    try board.restore(text, save: save(mode))
    current = Setup(mode: mode)
    lesson = nil
    awaitingLanding = false
  }

  func bat(first: Bool) throws {
    guard choosing else { return }
    let action = JS.object([("type", .string("variant")), ("act", .string("choose")),
                            ("bat", .string(first ? "first" : "last"))]).json
    if let online { return try online.act(JSONText(board.stamped(action.text))) }
    let out = try JSONNode.parse(board.engine.call("apply", json: action.text))
    guard out["ok"]?.bool == true else { throw Failure.refused }
    try board.committed(action)
    try board.adopt(board.read("view"))
  }

  func tick(dt: Double, at now: TimeInterval) throws {
    guard active else { return }
    if let online {
      if let contact, !board.isMeterContact(contact) || !canThrow { try interrupt() }
      if let event = hand?.expire(through: now) { try handle(event, at: now) }
      try online.tick(dt)
      return
    }
    if let event = hand?.expire(through: now) { try handle(event, at: now) }
    if !board.playing, board.need?.kind == "variant", board.need?.cpu == true {
      let result = try JSONNode.parse(board.engine.call("frame", json: board.stamped("{}")))
      guard let action = result["action"], action["type"]?.string == "variant" else { throw Failure.refused }
      try board.committed(action.raw)
      try board.adopt(board.read("view"))
    }
    try board.tick(dt)
    if awaitingLanding && !board.playing {
      if lesson == .guided { try field(.repeatField) }
      else if (board.result?.down ?? 0) > 0 { try finishLesson() }
      else {
        awaitingLanding = false
        fumbles += 1
      }
    }
  }

  func cue(at now: TimeInterval, words: HandWords) -> String? {
    guard canThrow else { return nil }
    if let frame = hand?.frame(at: now) { return words.cue(frame) }
    if let miss, now < miss.at + 3 { return words.cue(miss.reason) }
    if lesson == .guided { return words.message("timedHand.ready") }
    if lesson == .repeatField { return words.message("timedHand.moving") }
    return words.message("timedHand.aim")
  }

  func down(_ button: HandThrow.Button, at time: TimeInterval, onButton: Bool = false) throws {
    guard canThrow, held.insert(button).inserted, held.count == 1 else { return }
    // A new aim gets a new dial, but does not skip the let-down pause.
    if let miss, time < miss.at + TimedThrow.tune.rearm { return }
    if hand == nil {
      hand = HandThrow(dial: board.dial, guided: lesson == .guided, lag: lag)
    }
    if let event = hand?.press(button, at: time, onThrowButton: onButton) { try handle(event, at: time) }
  }
  func up(_ button: HandThrow.Button) {
    held.remove(button)
    hand?.lift(button)
  }
  private func handle(_ event: HandThrow.Event, at time: TimeInterval) throws {
    switch event {
    case .started:
      miss = nil
      contact = board.beginMeterInput()
      if contact == nil { try interrupt() }
    case .swinging: break
    case .letDown(let why):
      fumbles += 1
      miss = (why, time)
      contact = nil
      try board.cancelInput()
    case .release(let value):
      hand = nil
      defer { contact = nil }
      guard let contact else { throw Failure.refused }
      let thrown = try online?.applyHand(value, contact: contact) ?? board.applyHand(value, contact: contact)
      guard thrown else { throw Failure.refused }
      awaitingLanding = lesson != nil
    }
  }

  /// One D-pad crossing out of neutral is a press. During a swing every
  /// direction measures the arm. Rolling into a diagonal never presses twice.
  func direction(_ delta: Int, at time: TimeInterval, size: CGSize) throws {
    guard delta != 0 else { up(.remoteDirection); return }
    guard canThrow else { return }
    if swinging {
      try down(.remoteDirection, at: time)
    } else if held.insert(.remoteDirection).inserted, held.count == 1 {
      try step(delta, size: size)
    }
  }

  func step(_ delta: Int, size: CGSize) throws {
    guard canThrow, !swinging, lesson == nil else { return }
    hand = nil
    try board.stepTarget(delta, size: size)
  }

  func aim(_ point: CGPoint, size: CGSize) throws {
    guard canThrow, !swinging, lesson == nil else { return }
    hand = nil
    try board.target(point, size: size, snap: true, tap: true)
  }

  func interrupt() throws {
    held.removeAll()
    hand = nil
    miss = nil
    if contact != nil { contact = nil; try board.cancelInput() }
  }

  func pause() throws {
    try interrupt()
    if let online { online.finishFlights(); return }
    try board.finishFlight()
    try board.checkpoint()
  }

  func close() throws {
    try pause()
    online?.close()
    lesson = nil
    current = nil
    awaitingLanding = false
  }
}

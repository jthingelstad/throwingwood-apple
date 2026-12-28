import Foundation
import KubbEngine
import KubbPitch

/// A race ends with a lane instead of a match's result object. Keep the
/// original object decoding strict for ordinary Kubb, Power and Baseball.
extension MatchNeed.Winner {
  private enum Key: String, CodingKey { case winner, winnerName, turns, hits, thrown, minutes, players }
  public init(from decoder: Decoder) throws {
    if let lane = try? decoder.singleValueContainer().decode(String.self) {
      self.init(winner: lane, winnerName: lane, turns: 0, hits: nil, thrown: nil, minutes: nil)
      return
    }
    let v = try decoder.container(keyedBy: Key.self)
    self.init(winner: try v.decode(String.self, forKey: .winner), winnerName: try v.decode(String.self, forKey: .winnerName),
              turns: try v.decode(Int.self, forKey: .turns), hits: try v.decodeIfPresent(Int.self, forKey: .hits),
              thrown: try v.decodeIfPresent(Int.self, forKey: .thrown), minutes: try v.decodeIfPresent(Int.self, forKey: .minutes),
              // an empty Lua table comes as an object
              players: try? v.decodeIfPresent([Player].self, forKey: .players))
  }
}

struct RaceScore: Decodable, Equatable {
  /// The engine's list: an empty Lua table can come as an object.
  struct List<Item: Decodable & Equatable>: Decodable, Equatable {
    let items: [Item]
    init(from decoder: Decoder) { items = (try? [Item](from: decoder)) ?? [] }
  }
  /// A kubb standing in a lane's field, and who sent it.
  struct Sent: Decodable, Equatable {
    let from: String?
    var id: String?
    /// When it landed (ms since GO), and where.
    var at: Int?, x, y: Double?
    /// In a field over full: one of those that cracked it.
    var new: Bool?
  }
  /// The next kubbs to land on a lane if it knocks none down, each at `at` ms since GO.
  struct Coming: Decodable, Equatable {
    let at: Int, from: String?
    /// The field is full by then: this one cracks it. `out`: and that puts the lane out.
    var cracks, out: Bool?
  }
  /// A lane's last kubb to land: where it stands (`id`), or the full field it cracked.
  struct Landing: Decodable, Equatable {
    let t: Int, from: String?
    var id: String?, cracked: Bool?, swept: Int?, full: List<Sent>?
  }
  struct Attack: Decodable, Equatable {
    let from, to: String, at: Int
    var n: Int?
    var key: String { "\(from)>\(to)@\(at)" }
  }
  /// A lane's last throw: when it was released, ms since GO, and in Kubb 99 what it did.
  struct Thrown: Decodable, Equatable {
    let t: Int
    var took, blocked: Int?
    /// The base kubbs stood up again, struck with the field still up.
    var early: List<String>?
  }
  struct Lane: Decodable, Equatable {
    var name: String
    let left, batons, clock, known: Int
    let cpu, kingOpen: Bool
    let out: String?
    /// Who put it out.
    var by: String?
    let time, cracks, clears, sent, standing: Int?
    /// Kubb 99's place now, the lanes it put out, when it went out, and the kubbs on their way.
    var place, ko, outAt, incoming: Int?
    /// When each baseline kubb fell, ms since GO.
    var splits: List<Int>?
    var field: List<Sent>?
    var next: List<Coming>?
    var landing: Landing?
    var last: Thrown?
    /// Who cracked it, or put it out.
    var cracker: String? { by ?? landing?.from }
    var done: Bool { time != nil || out != nil }
    /// The name a screen shows.
    var shownName: String { cpu ? SeatWords.seatLabel(name) : name }
  }
  struct Many: Decodable, Equatable {
    let cracksOut, pressure: Int
    /// `landGap`: ms from one kubb landing on a lane to its next.
    var pressureNext, fieldMax, landGap, graceUntil: Int?
    var attacks: List<Attack>?
  }
  let game, phase: String
  let lane, leader, winner, how: String?
  let countdown, limit, kubbs: Int
  var lanes: [String: Lane]
  let order: [String]?
  let computersOnly: Bool?
  let many: Many?
}

/// A race between people that the connection alone decided has no winner. The engine here still
/// names one; only the game's row says otherwise, some seconds later (the web's
/// src/modes/speed/verdict.js). Where it could be so, the end card holds its headline.
enum RaceVerdict: Equatable {
  case held, stands, close(paid: Bool)
  /// The longest the headline is held.
  static let hold = Duration.seconds(22)

  static func mayBeClose(_ race: RaceScore) -> Bool {
    let lanes = Array(race.lanes.values)
    guard lanes.filter({ !$0.cpu }).count > 1 else { return false }
    if race.many != nil || race.how == "out" { return lanes.allSatisfy { $0.out != nil } }
    // of more than two, those who left or are out decide nothing
    if race.how == "time" { return lanes.filter { !$0.cpu && $0.out == nil }.count > 1 }
    return lanes.filter { !$0.cpu && $0.time != nil }.count > 1
  }

  /// The card's words in place of the winner; nil where the engine's result stands.
  /// `race` and `me` (your lane) for a race of more than two.
  func words(_ race: RaceScore? = nil, me: String? = nil) -> (title: String, detail: String)? {
    switch self {
    case .stands: return nil
    case .held: return (gameText("Checking the finish"), gameText("It was close."))
    case .close(let paid):
      let why = gameText("Closer than the connection can tell apart, so nobody wins.")
      guard let race, race.led else {
        return (gameText("Too close to call"), paid ? why + " " + gameText("You are both paid for playing.") : why)
      }
      let place = me.flatMap(race.place).flatMap { $0 > 2 ? $0 : nil }
      return (gameText("Too close to call"), [
        why, place.map { gameText("You came \(RaceWords.finishPlace($0)) of \(race.lanes.count)") + "." },
        paid ? gameText("Everyone is paid for playing.") : nil,
      ].compactMap { $0 }.joined(separator: " "))
    }
  }
}

extension RaceScore {
  /// The end card's words for a race nobody won (the web's speed/pages.js `headline`).
  func deadHeat(winner: String?) -> (title: String, detail: String?)? {
    guard winner == nil else { return nil }
    return (gameText("Dead heat"), how == "dead heat" ? gameText("Level to the last thousandth") : nil)
  }
}

/// Seconds on the local monotonic clock become integer milliseconds since
/// GO. Shared games anchor GO to the server stamp; suspending one screen
/// never stops the other player's clock. Home games resume at the last mark.
@MainActor final class RaceClock {
  static func shown(_ ms: Int) -> String {
    String(format: "%d:%02d", ms / 60_000, ms / 1_000 % 60)
  }
  private var anchor: TimeInterval?
  private var saved: Int?
  private var previous: Int?
  /// `LanePitch.changes` as last drawn.
  private var seenChanges = 0
  private(set) var ms = 0
  /// The count's last step heard, and whether any of it was: someone who comes in later
  /// hears no GO (the web's src/modes/speed/countdown.js).
  private var step: Int?
  private var counted = false

  /// The other lanes' throws, and their pieces by where the pitch stands (Rivals.swift).
  let rivals = Rivals()
  let many: ManyPlay
  init(defaults: UserDefaults) { many = ManyPlay(defaults: defaults) }
  var beside: [Int: [Piece]] = [:]
  /// The pieces on the screen's own pitch while it is somebody else's lane; nil on your own.
  var watched: [Piece]?
  /// A large screen shows every lane at once (`RaceWall`): each one's pieces.
  var everyLane = false
  var wall: [String: [Piece]] = [:]
  /// The camera of the wall's tiles and the tile it is for (RaceWall).
  var wallEye: (size: CGSize, camera: Camera)?
  /// The race after the last frame, which the board takes only once your baton has landed.
  private(set) var latest: RaceScore?

  func reset() {
    anchor = nil; saved = nil; previous = nil; ms = 0; step = nil; counted = false
    rivals.reset(); many.reset(); beside = [:]; wall = [:]; watched = nil; latest = nil
  }

  /// What the count to GO gives now, once a step: 3, 2 and 1, then GO.
  func beat(_ score: RaceScore) -> PitchFeedback? {
    guard score.phase != "over" else { counted = false; return nil }
    let now = ms >= 0 ? 4 : min(3, max(1, (ms + score.countdown) * 3 / max(1, score.countdown) + 1))
    guard now != step else { return nil }
    step = now
    if now < 4 { counted = true; return PitchFeedback(sound: .count(gain: 0.5)) }
    defer { counted = false }
    return counted ? PitchFeedback(sound: .go, haptic: .go) : nil
  }
  func pause() { if anchor != nil { saved = ms; anchor = nil } }

  /// The race's own time: it stands still where the race ended, though this clock runs on. A
  /// replay never runs this clock, so its time is that of the last throw it has played.
  func raced(_ score: RaceScore, replaying: Bool = false) -> Int {
    guard replaying || score.phase == "over" else { return ms }
    let shown = previous ?? max(0, score.lanes.values.map(\.clock).max() ?? 0)
    if replaying { return shown }
    // (a pitch ends a race only bots are left in at once: later than this screen's clock had come)
    return max(shown, score.lanes.values.compactMap { $0.outAt ?? $0.time }.max() ?? 0)
  }

  func canThrow(_ score: RaceScore?) -> Bool {
    guard let score else { return true }
    guard let lane = score.lane, let me = score.lanes[lane] else { return false }
    return !me.done && score.phase == "race" && ms >= max(0, me.known) && ms < score.limit
  }

  /// Your aim may be set while the race counts to GO, as on the web: only the throw waits.
  func canAim(_ score: RaceScore?) -> Bool {
    guard let score, score.phase == "countdown" else { return canThrow(score) }
    guard let lane = score.lane, let me = score.lanes[lane] else { return false }
    return !me.done
  }

  static func options(for setup: HandGame.Setup, engine: Engine) throws -> JS {
    var fields: [(String, JS)] = [("game", .string(setup.mode.rawValue))]
    if setup.mode == .many {
      var players: [JS] = [.object([("name", .string(setup.name))])]
      for n in 1...7 {
        let args = JS.object([("level", .string(setup.computer)), ("n", .int(n))])
        guard let name = try JSONNode.parse(engine.call("names.botName", json: args.ascii))["name"]?.string
        else { throw HandGame.Failure.refused }
        players.append(.object([("name", .string(name)), ("cpu", .bool(true)), ("level", .string(setup.computer))]))
      }
      fields.append(("players", .array(players)))
    }
    return .object(fields)
  }

  func resign(game: HandGame, side: String) throws {
    let action = JS.object([("type", .string("resign")), ("side", .string(side))])
    let board = game.board
    try game.interrupt()
    guard try JSONNode.parse(board.engine.call("apply", json: action.ascii))["ok"]?.bool == true
    else { throw PitchError("not-acting") }
    if let lanes = game.online?.controller.lanes { try lanes.commit(action.json) }
    else { try board.committed(action.json) }
    try board.adopt(board.read("view"))
  }

  private struct Frame: Decodable {
    let need: MatchNeed
    let recording: Recording?
    let hashes: [String]
    /// A kubb came to stand in this lane.
    let landed: Bool?
  }

  func advance(game: HandGame, dt: Double, now: TimeInterval, hand: HandThrow.Hand? = nil) throws {
    let board = game.board
    guard let score = game.race else { return }
    let lanes = game.online?.controller.lanes
    if let lanes {
      guard lanes.n != nil else { return }
      ms = lanes.elapsed - score.countdown
    } else {
      if anchor == nil {
        let last = score.lanes.values.map(\.clock).max() ?? -1
        let origin = saved ?? (last >= 0 ? last : -score.countdown)
        anchor = now - Double(origin) / 1000
      }
      ms = max(previous ?? Int.min, Int(((now - (anchor ?? now)) * 1000).rounded()))
      // Fast-forward the remaining bots after the player is out. Keep each
      // frame bounded so an eight-player final remains navigable.
      if score.computersOnly == true { ms = max(ms, (previous ?? ms) + 300) }
    }
    if let beat = beat(score) { board.onFeedback?(beat) }
    if board.playing { _ = try board.tick(dt) } else { try board.tickRace(dt) }
    guard hand != nil || previous == nil || abs(ms - (previous ?? ms)) >= 16 || score.phase == "over" else { return }
    if score.phase == "over" {
      if let lanes, lanes.changes != seenChanges {
        seenChanges = lanes.changes
        try board.adopt(board.read("view"), keep: true)
      }
      return
    }
    previous = ms
    var args: [(String, JS)] = [("now", .int(ms)), ("dt", .number(dt))]
    if let hand {
      args.append(("hand", .object([("back", .number(hand.back)), ("stop", .number(hand.stop))])))
    }
    let raw = try board.engine.call("frame", json: JS.object(args).ascii)
    let frame = try JSONDecoder().decode(Frame.self, from: Data(raw.utf8))
    latest = frame.need.variant?.race
    if !frame.hashes.isEmpty {
      let actions = try JSONNode.parse(raw)["actions"]?.items ?? []
      guard actions.count == frame.hashes.count else { throw HandGame.Failure.refused }
      if let lanes {
        for action in actions { try lanes.commit(action.raw) }
      } else {
        try board.committedSteps(zip(actions, frame.hashes).map { ($0.raw, $1) })
      }
    }
    if let recording = frame.recording {
      try board.beginPlayback(recording, local: true)
    } else if !board.playing {
      // The pitch's word on the other lanes, and on this one, comes outside the local
      // frame. Redraw the field even when no action was emitted here.
      let told = lanes.map { $0.changes != seenChanges } == true
      if let lanes { seenChanges = lanes.changes }
      let changed = told || frame.landed == true || lanes != nil && frame.need.variant?.race?.lanes.contains { id, lane in
        let was = score.lanes[id]
        return was?.batons != lane.batons || was?.left != lane.left || was?.landing != lane.landing
      } == true
      if changed || frame.need.kind != board.need?.kind || frame.need.variant?.race?.lane != score.lane || !frame.hashes.isEmpty {
        try board.adopt(board.read("view"), keep: true)
      } else { board.need = frame.need }
    }
  }
}

import Foundation
import KubbEngine
import KubbPitch
import simd

/// The other lanes' pieces on the pitches beside yours, after the web's
/// src/modes/speed/rivals.js. A rival's throw is drawn as it was made: the engine keeps every
/// lane's last throw and says where its wood was at any moment of it (`showAt` with a lane),
/// and the race's clock says which moment it is now. A throw heard of too late to fly (a
/// connection that was away) slides to where its wood lies.
@MainActor final class Rivals {
  /// The web's `tune`, in seconds (`same`: m, a baton lying nearer than this is that one).
  enum Tune {
    static let ease = 0.35, late = 0.1, catchUp = 1.6, tooLate = 2.0, skip = 0.3, same = 0.5
    /// A lane drawn longer ago than this has nothing to ease from.
    static let gone = 0.25
  }

  /// A lane's last throw as the engine shows it at one moment.
  struct Moment: Decodable {
    var items: [Piece]?
    var done: Bool?
    var view: String?
  }

  private struct Flight {
    /// When it was released (ms since GO), how late it was heard of (s), and how much of it
    /// has been shown (s).
    let thrown: Int, late: Double
    var shown = 0.0
    var before: [Piece]
  }
  private struct Known {
    var lane: RaceScore.Lane
    var frame: String
    var lies: [Piece]
    /// The pieces to ease from, and since when.
    var from: [Piece]?, since: TimeInterval
    var flight: Flight?
    /// The lane before the throw in the air.
    var told: RaceScore.Lane?
    var shown: [Piece]?, drawn: TimeInterval
  }

  private var lanes: [String: Known] = [:]
  /// A lane's last throw, s after its release.
  var ask: ((String, Double) -> Moment?)?
  var reduced = false

  func reset() { lanes = [:] }

  /// Whether the engine has to be asked for this lane's pieces again.
  func stale(_ id: String, _ lane: RaceScore.Lane, frame: String) -> Bool {
    guard let was = lanes[id] else { return true }
    let a = was.lane, b = lane
    return was.frame != frame || a.last != b.last || a.batons != b.batons || a.left != b.left || a.out != b.out
      || a.time != b.time || a.standing != b.standing || a.clears != b.clears || a.cracks != b.cracks || a.landing != b.landing
  }

  /// A lane and its pieces as they stand after its last throw, given from `frame`'s end.
  /// `clock`: ms since GO. `now`: seconds of any steady clock.
  func take(_ id: String, _ lane: RaceScore.Lane, _ items: [Piece], frame: String, clock: Int, now: TimeInterval) {
    guard let was = lanes[id] else {
      lanes[id] = Known(lane: lane, frame: frame, lies: items, from: nil, since: now, shown: nil, drawn: -.infinity)
      return
    }
    let swung = was.frame != frame, thrown = lane.last?.t, fresh = thrown != was.lane.last?.t
    var p = was
    (p.lane, p.frame, p.lies) = (lane, frame, items)
    if swung {
      (p.from, p.shown) = (nil, nil)
      if reduced { (p.flight, p.told) = (nil, nil) } else { p.flight?.before = items }
    }
    defer { lanes[id] = p }
    if !fresh, p.flight != nil || swung || Self.alike(was.lies, items) { return }
    p.from = reduced || now - p.drawn > Tune.gone ? nil : p.shown
    p.since = now
    (p.flight, p.told) = (nil, nil)
    guard fresh, let thrown, ask != nil else { return }
    let late = max(0, Double(clock - thrown) / 1000)
    guard late <= Tune.tooLate else { return }
    p.told = was.lane
    p.flight = Flight(thrown: thrown, late: late > Tune.late ? late : 0, before: swung ? items : was.lies)
  }

  /// The lane as the screen may tell it: a throw in the air has changed nothing yet.
  func told(_ id: String, clock: Int) -> RaceScore.Lane? {
    guard let p = lanes[id] else { return nil }
    return p.told != nil && unseen(id, clock: clock) > 0 ? p.told : p.lane
  }

  /// ms until what the lane's throw in the air does may be told, 0 when none is.
  func unseen(_ id: String, clock: Int) -> Int {
    guard let p = lanes[id], p.told != nil else { return 0 }
    var at = p.lane.known
    // one that is catching up shows it later than the race's clock has it
    if let f = p.flight, f.late > 0 {
      at = max(at, f.thrown + Int(f.late * 1000 + Double(at - f.thrown) / Tune.catchUp))
    }
    return max(0, at - clock)
  }

  /// The lane's pieces now, or nil for a lane never taken.
  func pieces(_ id: String, clock: Int, now: TimeInterval) -> [Piece]? {
    guard var p = lanes[id] else { return nil }
    let flown = p.flight.map { fly(id, &p, $0, clock: clock, now: now) } ?? nil
    let e = min(1, max(0, (now - p.since) / Tune.ease))
    let shown = Self.eased(p.from, flown ?? p.lies, e * e * (3 - 2 * e))
    (p.shown, p.drawn) = (shown, now)
    lanes[id] = p
    return shown
  }

  /// The throw in the air at the moment shown, or nil once it is over.
  private func fly(_ id: String, _ p: inout Known, _ f: Flight, clock: Int, now: TimeInterval) -> [Piece]? {
    func over() -> [Piece]? {
      p.flight = nil
      p.from = reduced ? nil : p.shown
      p.since = now
      return nil
    }
    // with Reduce Motion nothing flies: the wood lies there once the throw is known
    if reduced { return unseen(id, clock: clock) > 0 ? f.before : over() }
    let c = Double(clock - f.thrown) / 1000
    let s = max(f.shown, f.late > 0 ? min(c, (c - f.late) * Tune.catchUp) : c)
    guard let moment = ask?(id, s), let items = moment.items, moment.done != true else { return over() }
    // (the picture has swung round and the race's view is not told yet)
    guard (moment.view == "B" ? "B" : "A") == p.frame else { return p.shown ?? p.lies }
    if s - f.shown > Tune.skip { (p.from, p.since) = (p.shown, now) }
    p.flight?.shown = s
    return items
  }

  // MARK: - Easing

  private static func alike(_ a: [Piece], _ b: [Piece]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { p, q in
      p.id == q.id && simd_length(p.center - q.center) < 1e-6 && simd_length(p.rotation.vector - q.rotation.vector) < 1e-6
    }
  }

  /// `b` on its way from where `a` was, `e` (0 to 1) of it done.
  private static func between(_ a: Piece, _ b: Piece, _ e: Double) -> Piece {
    var r = b
    let at = a.center * (1 - e) + b.center * e
    let turn = a.rotation.vector * (dot(a.rotation.vector, b.rotation.vector) < 0 ? -1 : 1) * (1 - e) + b.rotation.vector * e
    let n = simd_length(turn), q = n > 0 ? turn / n : b.rotation.vector
    (r.x, r.y, r.z) = (at.x, at.y, at.z)
    (r.qx, r.qy, r.qz, r.qw) = (q.x, q.y, q.z, q.w)
    return r
  }

  /// Each of `to` eased from its own place in `from`; a piece not there before is where it
  /// is. Every baton a lane has thrown has the one id, so a baton is told by where it lies.
  static func eased(_ from: [Piece]?, _ to: [Piece], _ e: Double) -> [Piece] {
    guard let from, e < 1 else { return to }
    let kept = Dictionary(from.filter { $0.kind != "baton" }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    var batons = from.filter { $0.kind == "baton" }
    return to.map { b in
      if b.kind != "baton" { return kept[b.id].map { between($0, b, e) } ?? b }
      guard let i = batons.firstIndex(where: { simd_length($0.center - b.center) < Tune.same }) else { return b }
      return between(batons.remove(at: i), b, e)
    }
  }
}

// MARK: - The race's part

extension RaceClock {
  private struct Others: Decodable {
    struct Lane: Decodable { let items: [Piece] }
    let lanes: [String: Lane]
    let items: [Piece]?
    let view: String?
  }

  /// Once a frame, after the race has moved on: the other lanes' new throws are taken from
  /// the engine and the pitches beside yours set out. `flying` is off for a replay, whose
  /// engine runs ahead of its picture. It is only a picture: a failure here leaves the
  /// pitch as it was and never stops a race.
  func look(_ board: PitchSession, race: RaceScore?, flying: Bool = true, now: TimeInterval) {
    // your own baton in the air holds the board's need back, not the rivals
    guard let race = race?.phase == "over" ? race : latest ?? race else { (beside, watched) = ([:], nil); return }
    let frame = board.scene.neighboursTurned ? "B" : "A"
    let engine = board.engine
    rivals.reduced = board.reduceMotion
    rivals.ask = !flying ? nil : { lane, s in
      let args = JS.object([("t", .number(s)), ("lane", .string(lane))])
      return (try? engine.call("showAt", json: args.ascii)).flatMap {
        try? JSONDecoder().decode(Rivals.Moment.self, from: Data($0.utf8))
      }
    }
    // Kubb 99 draws the two who stand beside you
    let time = raced(race, replaying: !flying)
    if race.led { many.look(race, ms: time, now: now, playing: flying && board.playing, replaying: !flying) }
    // the lane on the screen's own pitch; one that is somebody else's is flown as theirs are
    let me = race.led ? many.side : race.lane ?? "A", watching = flying && me != race.lane
    let pair = many.pair.compactMap { $0 }
    let drawn = race.lanes.filter { everyLane || $0.key == me ? watching : race.many == nil || pair.contains($0.key) }
    // (the engine's own pitch: your lane's, or for somebody with none the first)
    let first = race.lane ?? race.lanes.keys.sorted().first
    if drawn.contains(where: { rivals.stale($0, $1, frame: frame) }),
      let text = try? engine.call("view"),
      let others = try? JSONDecoder().decode(Others.self, from: Data(text.utf8)) {
      for (id, lane) in drawn {
        guard let items = others.lanes[id]?.items ?? (id == first ? others.items : nil) else { continue }
        rivals.take(id, lane, items, frame: others.view == "B" ? "B" : "A", clock: ms, now: now)
      }
    }
    if everyLane {
      wall = Dictionary(uniqueKeysWithValues: race.lanes.keys.compactMap { id in
        rivals.pieces(id, clock: ms, now: now).map {
          (id, race.many == nil ? $0 : race.painted($0, on: id, me: nil, turned: frame == "B", ms: time, reduced: rivals.reduced))
        }
      })
      (beside, watched) = ([:], nil)
      return
    }
    watched = watching ? rivals.pieces(me, clock: ms, now: now) : nil
    if race.many != nil {
      if let items = watched {
        watched = race.painted(items, on: me, me: race.lane, turned: frame == "B", ms: time, reduced: rivals.reduced, tagged: true)
      }
      beside = Dictionary(uniqueKeysWithValues: SpeedwayHall.lanes.map { ($0, []) })
      for (n, id) in zip([-1, 1], many.pair) {
        guard let id, let items = rivals.pieces(id, clock: ms, now: now) else { continue }
        beside[n] = race.painted(items, on: id, me: race.lane ?? (watching ? nil : me), turned: frame == "B", ms: time, reduced: rivals.reduced)
      }
    } else {
      beside = Dictionary(uniqueKeysWithValues: SpeedwayHall.lanes.compactMap { n in
        race.neighbour(n, of: me).flatMap { rivals.pieces($0, clock: ms, now: now) }.map { (n, $0) }
      })
    }
  }

  /// The race as the screen tells it: a rival's throw in the air has done nothing yet.
  func told(_ race: RaceScore) -> RaceScore {
    guard race.many == nil, race.phase != "over" else { return race }
    var shown = race
    for id in race.lanes.keys where id != (race.lane ?? "A") {
      if let lane = rivals.told(id, clock: ms) { shown.lanes[id] = lane }
    }
    return shown
  }
}

extension RaceClock {
  func board(_ race: RaceScore, replaying: Bool) -> SpeedBoard {
    var board = SpeedBoard(told(race), at: raced(race, replaying: replaying))
    if race.led { board.sides = many.sides(race) }
    return board
  }

  /// Your own pitch in Kubb 99: the sent kubbs in their colours, and the ground under them.
  func dress(_ scene: inout PitchScene, _ race: RaceScore, reduced: Bool, replaying: Bool) {
    if watched == nil {
      scene.items = many.dress(scene.items, race, turned: scene.neighboursTurned, reduced: reduced,
                               ms: raced(race, replaying: replaying), landed: replaying ? nil : latest)
    }
    scene.speedField = many.field(race, reduced: reduced)
  }
}

// MARK: - Drawing

extension SpeedwayHall {
  /// A pitch set out, for a lane nobody plays on.
  static func still(turned: Bool) -> [Piece] {
    func up(_ id: String, _ kind: String, _ team: String?, _ x: Double, _ y: Double, _ z: Double) -> Piece {
      Piece(id: id, kind: kind, team: team, x: x, y: y, z: z, qw: 1, qx: 0, qy: 0, qz: 0)
    }
    let (near, far) = turned ? ("B", "A") : ("A", "B")
    let field = PitchField.plain
    let kubbs = (1...5).flatMap { i in
      [up("far\(i)", "kubb", far, Double(i - 3), field.length, 0.075), up("near\(i)", "kubb", near, Double(i - 3), 0, 0.075)]
    }
    return kubbs + [up("king", "king", nil, 0, field.center, 0.15)]
  }
  static let stakes = PitchField.plain.stakes.map {
    Piece(id: "stake", kind: "stake", team: nil, x: $0.x, y: $0.y, z: PitchField.plain.stakeHeight / 2, qw: 1, qx: 0, qy: 0, qz: 0)
  }
}

extension Painter {
  /// The pieces on the pitches beside yours, the farthest first.
  func sidePitches(_ scene: PitchScene) {
    let S = SpeedwayHall.self, turned = scene.neighboursTurned
    let eye = projection.c.eye, forward = projection.c.forward
    let screen = projection.viewport.insetBy(dx: -24, dy: -24)
    let placed = S.lanes.filter { $0 != 0 }.map { (n: $0, x: Double(turned != scene.rivalAcross ? -$0 : $0) * S.spacing) }
    func depth(_ x: Double) -> Double { dot(V3(x, 4, 0) - eye, forward) }
    for (n, x) in placed.sorted(by: { depth($0.x) > depth($1.x) }) {
      let items = scene.sidePitches.map { $0[n] ?? S.still(turned: turned) } ?? []
      guard !items.isEmpty else { continue }
      let box = projection.polygon([V3(x - 3, -2, 0), V3(x + 3, -2, 0), V3(x + 3, 10, 0), V3(x + 3, 10, 2), V3(x - 3, 10, 2), V3(x - 3, 10, 0)])
      guard box.count > 2, path(box).boundingBoxOfPath.intersects(screen) else { continue }
      var side = PitchScene(surface: scene.surface, set: scene.set, items: (items.filter { $0.kind != "stake" } + S.stakes).map { p in
        var q = p
        q.x += x
        return q
      })
      (side.kubbChamfer, side.geometry) = (scene.kubbChamfer, scene.geometry)
      pieces(side, shadows: abs(n) == 1)
    }
  }
}

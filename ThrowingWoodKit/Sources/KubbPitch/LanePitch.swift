import Foundation
import KubbEngine

/// A shared race, which the pitch plays (the web's `src/modes/served.ts`; PROTOCOL.md
/// section 5c; the engine's docs/SESSION.md "A race on a server"). The pitch's engine has
/// the whole race: the bots, the kubbs that land, the marks and the close. This device makes
/// its own player's throws and nothing else:
/// - a throw goes out at its release, and is seen here at once;
/// - the pitch's `act`s come in one order, each with its lane as it is after it. The one for
///   a throw made here is most often what is here already, and then nothing changes;
/// - a refused one is taken back, by the lane the refusal comes with;
/// - a device that comes back takes the pitch's snapshot, and plays its own throws the pitch
///   has not answered on it.
@MainActor package final class LanePitch {
  private let pitch: PitchClient
  let engine: Engine
  private var unanswered: [(id: String, action: JSONText)] = []
  private var started = 0
  /// The pitch's state is asked for: nothing is thrown or taken until it is here.
  private var waiting = false
  package private(set) var n: Int?
  /// One more each time the race here is another one, or was taken whole again.
  package private(set) var generation: Int
  /// One more each time the pitch's word changed what this device had.
  package private(set) var changes = 0
  package private(set) var sequence = 0
  package private(set) var side: String?
  package private(set) var ended = false
  package var elapsed: Int { pitch.serverMS - started }
  package var mayThrow: Bool { n != nil && side != nil && !ended && !waiting }

  /// `after`: the count the last one here came to, which this one goes on from.
  package init(pitch: PitchClient, engine: Engine, after: Int = 0) {
    generation = after
    self.pitch = pitch
    self.engine = engine
  }

  func reset() {
    if n != nil { generation += 1 }
    n = nil
    sequence = 0
    ended = false
    waiting = false
    side = nil
    unanswered = []
    pitch.dropActs()
  }

  static func lane(_ action: JSONNode) -> String? {
    action["type"]?.string == "resign" ? action["side"]?.string : action["lane"]?.string
  }

  /// The race as the pitch has it now, at its start or part way.
  func open(n: Int, seq: Int, snap: String, over: Bool, meta: JSONNode) throws {
    guard Engine.playsServed(meta["engine"]?.string), let table = meta["players"], let stamp = pitch.raceStart,
      case let racers = PitchClient.lanes(of: table), racers.count >= 2,
      racers.allSatisfy({ $0.racer["id"]?.string != nil })
    else { throw PitchError("race-start") }
    let names = Names(engine: engine).check(snap: snap)
    guard names.allowed, names.typedFrom(players: table) else { throw PitchError("race-names") }
    if self.n != n { reset() }
    _ = try engine.call("restore", json: Names.checkedRestore(snap, strict: true))
    guard try JSONNode.parse(engine.call("need"))["variant"]?["game"]?.string == pitch.plays.game ?? PitchGame.first
    else { throw PitchError("race-game") }
    started = stamp
    self.n = n
    sequence = seq
    ended = over
    waiting = false
    side = pitch.observing ? nil : racers.first { $0.racer["id"]?.string == pitch.you }?.lane
    let seat = JS.object([
      ("sides", .array(side.map { [.string($0)] } ?? [])), ("me", .string(pitch.you)),
      ("cpu", .bool(false)), ("served", .bool(true)),
    ])
    _ = try engine.call("setControl", json: seat.ascii)
    // they go to the pitch again by themselves (PitchClient): the lane has them meanwhile. One
    // the pitch's state has already is refused, being before what it has
    if !over { for own in unanswered { _ = try engine.call("apply", json: own.action.text) } }
    generation += 1
  }

  /// This player's own throw or leaving, already seen here.
  package func commit(_ action: JSONText) throws {
    guard let n, mayThrow, let side else { throw PitchError("not-acting") }
    guard try Self.lane(JSONNode.parse(action)) == side else { throw PitchError("lane") }
    unanswered.append((pitch.servedRaceAct(n: n, action: action), action))
  }

  private func takeAgain() {
    waiting = true
    pitch.resync()
  }

  /// Whether the engine took it, and whether a throw still being worked out has it wait.
  private func take(_ fields: [(String, JS)]) throws -> (ok: Bool, held: Bool) {
    let out = try JSONNode.parse(engine.call("take", json: JS.object(fields).ascii))
    if out["changed"]?.bool == true { changes += 1 }
    return (out["ok"]?.bool != false, out["held"]?.bool == true)
  }

  func receive(_ msg: JSONNode) throws {
    guard let n, !waiting, msg["n"]?.int == nil || msg["n"]?.int == n else { return }
    let id = msg["id"]?.string
    switch msg["t"]?.string {
    case "act":
      guard let action = msg["a"], let seq = msg["seq"]?.int else { return }
      unanswered.removeAll { $0.id == id }
      guard seq > sequence else { return }
      guard seq == sequence + 1 else { return takeAgain() }
      var fields: [(String, JS)] = [("a", .raw(action.raw))]
      for key in ["lane", "state", "last", "landing", "nextAt", "events"] {
        if let value = msg[key] { fields.append((key, .raw(value.raw))) }
      }
      guard let taken = try? take(fields), taken.ok else { return takeAgain() }
      sequence = seq
      guard msg["over"]?.bool == true else { return }
      // the end is one for all: a device that has another takes the pitch's
      if taken.held { _ = try engine.call("finish") }
      if let hash = msg["h"]?.string, try engine.hash() != hash { return takeAgain() }
      ended = true
      changes += 1
    case "ok":
      unanswered.removeAll { $0.id == id }
    case "refused", "error":
      guard let id, unanswered.contains(where: { $0.id == id }) else { return }
      unanswered.removeAll { $0.id == id }
      if let lane = msg["lane"]?.string, let state = msg["state"], state.string != nil,
        (try? take([("lane", .string(lane)), ("state", .raw(state.raw)), ("reset", .bool(true))]))?.ok == true {
        changes += 1
        return
      }
      takeAgain()
    default: break
    }
  }
}

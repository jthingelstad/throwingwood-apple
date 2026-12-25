import Foundation
import KubbEngine

/// A shared race is not a queue of alternating turns. A player commits to
/// their own lane immediately. The pitch orders those actions for replay;
/// only the end (or a host close) has a hash shared with every other screen.
@MainActor package final class LanePitch {
  private let pitch: PitchClient
  let engine: Engine
  private var players = JSONText.null
  private var hosts = Set<String>()
  private var counts: [String: Int] = [:]
  /// What this device sent and has no answer to yet, in the order it was made.
  private struct Sent { let order: Int, lane: String, k: Int, action: JSONText }
  private var pending: [String: Sent] = [:]
  private var made = 0
  /// What it made of a computer's lane, by lane and count: another host may have made the
  /// same one, and theirs is held to it as it comes.
  private var computed: [String: JSONText] = [:]
  /// The lanes nobody plays: the host's to throw for.
  private var computers = Set<String>()
  private var sentEnd: String?
  private var close: JSONText?
  private var started = 0
  package private(set) var n: Int?
  package private(set) var generation = 0
  package private(set) var sequence = 0
  package private(set) var side: String?
  package private(set) var ended = false
  package var elapsed: Int { pitch.serverMS - started }
  package var settled: Bool { pending.isEmpty && sentEnd == nil }

  package init(pitch: PitchClient, engine: Engine) {
    self.pitch = pitch
    self.engine = engine
  }

  func reset() {
    if n != nil { generation += 1 }
    n = nil
    sequence = 0
    ended = false
    side = nil
    sentEnd = nil
    close = nil
    counts = [:]
    hosts = []
    pending = [:]
    computed = [:]
    computers = []
    pitch.dropActs()
  }

  private var context: JS {
    .object([("host", .array(hosts.map(JS.string))), ("players", .raw(players))])
  }

  /// The host throws for the computers: one with a lane of their own, or in Kubb 99 one who
  /// only watches (the race began before they came, and the host before them has gone).
  private var throwsForComputers: Bool {
    pitch.isHost && !pitch.observing && (side != nil || pitch.plays.isMany)
  }

  func control() throws {
    if let host = pitch.host { hosts.insert(host) }
    let args = JS.object([
      ("sides", .array(side.map { [.string($0)] } ?? [])), ("me", .string(pitch.you)),
      ("cpu", .bool(throwsForComputers)),
    ])
    _ = try engine.call("setControl", json: args.ascii)
  }

  static func lane(_ action: JSONNode) -> String? {
    action["type"]?.string == "resign" ? action["side"]?.string : action["lane"]?.string
  }

  /// Rebuild through the same sender, name and action checks as the web.
  /// Reapply only our not-yet-counted lane actions after a lost connection. `rebuild` makes
  /// the race again and hands on its answer, now or some frames later (a race a few minutes
  /// old takes seconds); `then` runs once it stands.
  func open(
    n: Int, snap: String, h: String, meta: JSONNode, log: PitchClient.MatchLog?,
    rebuild: @escaping (JS, @escaping (JSONNode) throws -> Void) throws -> Void, then: @escaping () throws -> Void
  ) throws {
    guard meta["engine"]?.string == "4.1", let table = meta["players"], let stamp = pitch.raceStart,
      case let racers = PitchClient.lanes(of: table), racers.count >= 2,
      racers.allSatisfy({ $0.racer["id"]?.string != nil })
    else { throw PitchError("race-start") }
    if self.n != n { reset() }
    started = stamp
    self.n = n
    side = pitch.observing ? nil : racers.first { $0.racer["id"]?.string == pitch.you }?.lane
    players = table.raw
    computers = Set(racers.filter { $0.racer["cpu"]?.bool == true }.map(\.lane))
    hosts.formUnion(log?.hosts ?? [])
    if let host = pitch.host { hosts.insert(host) }
    var entries: [(lane: String?, value: JS)] = []
    counts = [:]
    for a in log?.acts ?? [] {
      guard entries.count + 1 == a.seq else { throw PitchError("race-log") }
      let lane = try Self.lane(JSONNode.parse(a.a))
      if let lane { counts[lane, default: 0] += 1 }
      entries.append((lane, .object([("a", .raw(a.a)), ("from", .string(a.m))])))
    }
    sequence = entries.count
    var answered = Set<String>()
    for (id, item) in pending.sorted(by: { $0.value.order < $1.value.order }) {
      let next = (counts[item.lane] ?? 0) + 1
      // in the log already; or a computer's, whose lane another host has gone on with
      guard item.k >= next, item.k == next || item.lane == side else { answered.insert(id); continue }
      guard item.k == next else { throw PitchError("race-log") }
      counts[item.lane] = item.k
      entries.append((item.lane, .object([("a", .raw(item.action)), ("from", .string(pitch.you))])))
    }
    pitch.dropActs(answered)
    for key in answered { pending[key] = nil }
    computed = [:]
    sentEnd = nil
    close = nil
    let over = log != nil && pitch.lastJoin?["match"]?["over"]?.bool == true
    let last = over ? pitch.lastJoin?["match"]?["h"]?.string : nil
    try make(entries, snap: snap, h: h, rebuild: rebuild) { [self] result in
      try made(result)
      ended = over
      if let last, try engine.hash() != last { throw PitchError("race-result") }
      generation += 1
      try then()
    }
  }

  private func make(
    _ entries: [(lane: String?, value: JS)], snap: String, h: String,
    rebuild: @escaping (JS, @escaping (JSONNode) throws -> Void) throws -> Void,
    then: @escaping (JSONNode) throws -> Void
  ) throws {
    let args = JS.object([
      ("start", .string(snap)), ("h0", .string(h)), ("log", .array(entries.map(\.value))),
      ("ctx", context), ("check", .bool(true)), ("use", .bool(true)),
    ])
    try rebuild(args) { [self] result in
      // one the engine refuses is passed over, as it was by every device that had it live
      guard result["ok"]?.bool != true, result["h0ok"]?.bool != false, let at = result["refusedAt"]?.int,
        entries.indices.contains(at), entries[at].lane != nil else { return try then(result) }
      var rest = entries
      rest.remove(at: at)
      try make(rest, snap: snap, h: h, rebuild: rebuild, then: then)
    }
  }

  private func made(_ result: JSONNode) throws {
    guard result["ok"]?.bool == true, result["h0ok"]?.bool != false,
      try JSONNode.parse(engine.call("need"))["variant"]?["game"]?.string == pitch.plays.game ?? PitchGame.first
    else { throw PitchError("race-rebuild", result["why"]?.string ?? "") }
    try control()
  }

  package func commit(_ action: JSONText) throws {
    guard n != nil, side != nil || throwsForComputers, !ended else { throw PitchError("not-acting") }
    guard let lane = try Self.lane(JSONNode.parse(action)) else { close = action; return }
    let computer = computers.contains(lane)
    guard lane == side || computer && throwsForComputers else { throw PitchError("lane") }
    send(action, lane: lane)
    if computer { computed["\(lane):\(counts[lane] ?? 0)"] = action }
  }

  private func send(_ action: JSONText, lane: String) {
    guard let n else { return }
    let k = (counts[lane] ?? 0) + 1
    counts[lane] = k
    made += 1
    pending[pitch.laneAct(n: n, lane: lane, k: k, action: action)] = Sent(order: made, lane: lane, k: k, action: action)
  }

  /// Kubb 99's host puts out somebody who has been away too long, as of when they last
  /// threw. The pitch judges how long that is (`not-away`). False where the engine does not
  /// take it: they are out, or were the last one in.
  package func putOut(_ lane: String) throws -> Bool {
    guard n != nil, !ended, pitch.isHost, pitch.plays.isMany, lane != side, !computers.contains(lane),
      let was = try JSONNode.parse(engine.call("need"))["variant"]?["lanes"]?[lane],
      was["out"]?.string == nil, was["time"]?.int == nil else { return false }
    let action = JS.object([
      ("type", .string("variant")), ("act", .string("leave")), ("lane", .string(lane)), ("t", .int(max(0, was["clock"]?.int ?? 0))),
    ]).json
    guard try apply(action, from: pitch.you)["ok"]?.bool == true else { return false }
    send(action, lane: lane)
    return true
  }

  private func apply(_ action: JSONText, from sender: String) throws -> JSONNode {
    let args = JS.object([("a", .raw(action)), ("from", .string(sender)), ("ctx", context), ("check", .bool(true))])
    return try JSONNode.parse(engine.call("applyFrom", json: args.ascii))
  }

  /// Two actions, one of which has been through the wire: its keys and numbers may be
  /// written another way.
  static func same(_ a: JSONText, _ b: JSONText) -> Bool {
    func value(_ text: JSONText) -> NSObject? {
      (try? JSONSerialization.jsonObject(with: Data(text.text.utf8), options: .fragmentsAllowed)) as? NSObject
    }
    return a == b || value(a).map { $0 == value(b) } == true
  }

  package func finishIfSettled() throws {
    // a racer's to say, or a watching host's once the racers have gone
    guard let n, side != nil || throwsForComputers || close != nil, !ended, settled, pitch.status == .open else { return }
    let (snap, hash) = try engine.snapshotWithHash()
    let id = "e" + UUID().uuidString.prefix(12)
    sentEnd = id
    if let close {
      pitch.act(id: id, n: n, seq: sequence + 1, a: close, h: hash, snap: snap, over: true)
    } else {
      pitch.send("end", fields: [
        ("id", .string(id)), ("n", .int(n)), ("seq", .int(sequence)), ("h", .string(hash)), ("snap", .string(snap)),
      ])
    }
  }

  func receive(_ msg: JSONNode) throws {
    guard let n, msg["n"]?.int == nil || msg["n"]?.int == n else { return }
    let id = msg["id"]?.string
    switch msg["t"]?.string {
    case "act":
      guard let a = msg["a"], let sender = msg["from"]?.string ?? msg["m"]?.string,
        let seq = msg["seq"]?.int, seq > sequence else { return }
      guard seq == sequence + 1 else { pitch.resync(); return }
      let lane = Self.lane(a)
      if let lane, let k = msg["k"]?.int, let own = computed["\(lane):\(k)"], k <= counts[lane] ?? 0 {
        // a computer's, which this device also threw while the host changed
        guard Self.same(own, a.raw) else { pitch.resync(); return }
        sequence = seq
        return
      }
      if let lane {
        guard msg["k"]?.int == (counts[lane] ?? 0) + 1 else { pitch.resync(); return }
        counts[lane, default: 0] += 1
      }
      let result = try apply(a.raw, from: sender)
      // one lane's own: every device passes over the same ones, and the race goes on
      guard result["ok"]?.bool == true || lane != nil else { throw PitchError("race-action", result["why"]?.string ?? "") }
      sequence = seq
      if lane == nil { ended = true }
    case "ok":
      if let id, pending.removeValue(forKey: id) != nil { sequence = msg["seq"]?.int ?? sequence + 1 }
      if let id, id == sentEnd {
        if close != nil { sequence = msg["seq"]?.int ?? sequence + 1 }
        sentEnd = nil
        ended = true
      }
    case "end":
      if let hash = msg["h"]?.string, try engine.hash() != hash { pitch.resync(); return }
      sentEnd = nil
      ended = true
    case "refused", "error":
      guard let id, id == sentEnd || pending[id] != nil else { return }
      let item = pending.removeValue(forKey: id)
      // a computer's, which another host sent first: theirs is held to ours as it comes
      if let item, computers.contains(item.lane), msg["why"]?.string == "lane" { return }
      sentEnd = nil
      pitch.resync()
    default: break
    }
  }
}

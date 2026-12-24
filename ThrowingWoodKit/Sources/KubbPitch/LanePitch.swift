import Foundation
import KubbEngine

/// A shared race is not a queue of alternating turns. A player commits to
/// their own lane immediately. The pitch orders those actions for replay;
/// only the end (or a host close) has a hash shared with every other screen.
@MainActor package final class LanePitch {
  private let pitch: PitchClient
  private let engine: Engine
  private var players = JSONText.null
  private var hosts = Set<String>()
  private var counts: [String: Int] = [:]
  private var pending: [String: (k: Int, action: JSONText)] = [:]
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
    pitch.dropActs()
  }

  private var context: JS {
    .object([("host", .array(hosts.map(JS.string))), ("players", .raw(players))])
  }

  func control() throws {
    if let host = pitch.host { hosts.insert(host) }
    let args = JS.object([
      ("sides", .array(side.map { [.string($0)] } ?? [])), ("me", .string(pitch.you)),
      ("cpu", .bool(pitch.isHost && side != nil)),
    ])
    _ = try engine.call("setControl", json: args.ascii)
  }

  static func lane(_ action: JSONNode) -> String? {
    action["type"]?.string == "resign" ? action["side"]?.string : action["lane"]?.string
  }

  /// Rebuild through the same sender, name and action checks as the web.
  /// Reapply only our not-yet-counted lane actions after a lost connection.
  func open(n: Int, snap: String, h: String, meta: JSONNode, log: PitchClient.MatchLog?) throws {
    guard meta["engine"]?.string == "4.1", let table = meta["players"], let stamp = pitch.raceStart,
      ["A", "B"].allSatisfy({ table[$0]?.items.first?["id"]?.string != nil })
    else { throw PitchError("race-start") }
    if self.n != n { reset() }
    started = stamp
    self.n = n
    side = pitch.observing ? nil : ["A", "B"].first { table[$0]?.items.first?["id"]?.string == pitch.you }
    players = table.raw
    hosts.formUnion(log?.hosts ?? [])
    if let host = pitch.host { hosts.insert(host) }
    var entries: [JS] = []
    counts = [:]
    for a in log?.acts ?? [] {
      guard entries.count + 1 == a.seq else { throw PitchError("race-log") }
      if let lane = try Self.lane(JSONNode.parse(a.a)) { counts[lane, default: 0] += 1 }
      entries.append(.object([("a", .raw(a.a)), ("from", .string(a.m))]))
    }
    sequence = entries.count
    let confirmed = counts[side ?? ""] ?? 0
    let answered = Set(pending.compactMap { $0.value.k <= confirmed ? $0.key : nil })
    pitch.dropActs(answered)
    for key in answered { pending[key] = nil }
    for item in pending.values.sorted(by: { $0.k < $1.k }) {
      guard let side, item.k == (counts[side] ?? 0) + 1 else { throw PitchError("race-log") }
      counts[side] = item.k
      entries.append(.object([("a", .raw(item.action)), ("from", .string(pitch.you))]))
    }
    let args = JS.object([
      ("start", .string(snap)), ("h0", .string(h)), ("log", .array(entries)),
      ("ctx", context), ("check", .bool(true)), ("use", .bool(true)),
    ])
    let result = try JSONNode.parse(engine.call("rebuild", json: args.ascii))
    guard result["ok"]?.bool == true, result["h0ok"]?.bool != false,
      try JSONNode.parse(engine.call("need"))["variant"]?["game"]?.string == "kingrace"
    else { throw PitchError("race-rebuild", result["why"]?.string ?? "") }
    try control()
    sentEnd = nil
    close = nil
    ended = log != nil && pitch.lastJoin?["match"]?["over"]?.bool == true
    if ended, let hash = pitch.lastJoin?["match"]?["h"]?.string, try engine.hash() != hash {
      throw PitchError("race-result")
    }
    generation += 1
  }

  package func commit(_ action: JSONText) throws {
    guard let n, let side, !ended else { throw PitchError("not-acting") }
    guard let lane = try Self.lane(JSONNode.parse(action)) else { close = action; return }
    guard lane == side else { throw PitchError("lane") }
    let k = (counts[lane] ?? 0) + 1
    counts[lane] = k
    let id = pitch.laneAct(n: n, lane: lane, k: k, action: action)
    pending[id] = (k, action)
  }

  package func finishIfSettled() throws {
    guard let n, side != nil, !ended, settled, pitch.status == .open else { return }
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
      if let lane = Self.lane(a) {
        guard msg["k"]?.int == (counts[lane] ?? 0) + 1 else { pitch.resync(); return }
        counts[lane, default: 0] += 1
      }
      let args = JS.object([("a", .raw(a.raw)), ("from", .string(sender)), ("ctx", context), ("check", .bool(true))])
      let result = try JSONNode.parse(engine.call("applyFrom", json: args.ascii))
      guard result["ok"]?.bool == true else { throw PitchError("race-action", result["why"]?.string ?? "") }
      sequence = seq
      if Self.lane(a) == nil { ended = true }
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
      pending[id] = nil
      sentEnd = nil
      pitch.resync()
    default: break
    }
  }
}

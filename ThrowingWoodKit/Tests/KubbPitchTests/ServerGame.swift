import Foundation
import KubbEngine

@testable import KubbPitch

/// The match a pitch plays itself (the web's backend/pitch-server/game.ts): the real engine,
/// which checks and plays every person's action, and throws for the bots. `FakePitch` says
/// who may send what and tells everyone; `now` is passed in.
@MainActor final class ServerGame {
  struct Played {
    let a: JSONText
    /// A race's: the lane it is in, and what the apps are told of that lane after it.
    var lane: String? = nil
    var told: [(String, JS)] = []
  }
  struct Answer {
    var ok: Bool
    var refused: String? = nil
    var why: String? = nil
    var acts: [Played] = []
    /// A refusal in a race: the lane as it stands, for its sender alone.
    var lane: String? = nil
    var state: JSONText? = nil
  }

  let engine: Engine
  let race: Bool
  private(set) var over = false
  /// When the pitch next has something to do by itself.
  private(set) var due: Int?
  private let go: Int

  /// `first`: only what the engine itself makes of a match's options starts one.
  init(snap: String, at: Int, now: Int, first: Bool) throws {
    engine = try Engine(appVersion: "pitch")
    let node = try JSONNode.parse(snap)
    race = node["opts"]?["variant"]?.string == "speed"
    go = at + (race ? 3000 : 0)
    if first {
      let start = try call("checkStart", [("start", .string(snap))])
      guard start["ok"]?.bool == true else { throw PitchError("not a match's start") }
    }
    _ = try call("restore", [("snap", .string(snap))])
    over = try need()["kind"]?.string == "over"
    if race {
      _ = try call("setControl", [("server", .bool(true))])
      due = over ? nil : now
    } else {
      try seat()
      due = try bots() ? now : nil
    }
  }

  private func seat() throws { _ = try call("setControl", [("sides", .array([])), ("cpu", .bool(true))]) }
  private func call(_ method: String, _ fields: [(String, JS)] = []) throws -> JSONNode {
    try JSONNode.parse(engine.call(method, json: fields.isEmpty ? "" : JS.object(fields).ascii))
  }
  func need() throws -> JSONNode { try call("need") }
  private func bots() throws -> Bool {
    let need = try need(), kind = need["kind"]?.string
    return need["cpu"]?.bool == true && kind != "over" && kind != "togo"
  }

  /// The throw to go both sides swing at once, while it is on.
  func togo() throws -> (round: Int, owe: [String], count: Int)? {
    let need = try need()
    guard need["kind"]?.string == "togo", let count = need["together"]?["count"]?.int, let round = need["round"]?.int
    else { return nil }
    return (round, need["owe"]?.items.compactMap(\.string) ?? [], count)
  }

  func again(_ a: JSONText) throws {
    guard try JSONNode.parse(engine.call("apply", json: a.text))["ok"]?.bool != false else { throw PitchError("not taken again") }
  }
  func rewind(_ snap: String, _ acts: [JSONText]) throws {
    _ = try call("restore", [("snap", .string(snap))])
    try seat()
    for a in acts { try again(a) }
  }

  /// The pitch gives a side up itself: nobody has been there for a week.
  func giveUp(_ side: String, _ now: Int) throws -> [Played] {
    let a = JSONText(#"{"type":"resign","side":"\#(side)"}"#)
    try again(a)
    try moved(now)
    return [Played(a: a)]
  }

  private func moved(_ now: Int) throws {
    over = try need()["kind"]?.string == "over"
    due = try !over && bots() ? now : nil
  }

  private func raced(_ out: JSONNode) -> Answer {
    over = out["over"]?.bool == true
    due = over ? nil : out["next"]?.double.map { go + Int($0.rounded(.up)) }
    let acts = (out["acts"]?.items ?? []).compactMap { x -> Played? in
      guard let a = x["a"] else { return nil }
      return Played(
        a: a.raw, lane: x["lane"]?.string,
        told: x.members.filter { $0.key != "a" && $0.key != "lane" }.map { ($0.key, .raw($0.value.raw)) })
    }
    return Answer(
      ok: out["ok"]?.bool != false, refused: out["refused"]?.string, why: out["why"]?.string, acts: acts,
      lane: out["lane"]?.string, state: out["state"]?.raw)
  }

  /// A person's action. `host`: who may throw for somebody who has gone.
  func act(_ a: JSONNode, from: String, host: String?, players: JSONNode?, now: Int) throws -> Answer {
    let type = a["type"]?.string
    if race {
      let at = type == "resign" ? max(0, now - go) : now - go
      return raced(try call("serveAct", [
        ("a", .raw(a.raw)), ("from", .string(from)), ("ctx", .object([("host", .string("-"))])), ("now", .int(at)),
      ]))
    }
    if type != "resign", try bots() { return Answer(ok: false, refused: "computer") }
    var ctx: [(String, JS)] = [("host", .string(host ?? "-"))]
    if let players { ctx.append(("players", .raw(players.raw))) }
    let out = try call("applyFrom", [
      ("a", .raw(a.raw)), ("from", .string(from)), ("ctx", .object(ctx)), ("check", .bool(true)), ("recording", .bool(false)),
    ])
    guard out["ok"]?.bool != false else {
      return Answer(ok: false, refused: out["refused"]?.string, why: out["why"]?.string)
    }
    try moved(now)
    return Answer(ok: true, acts: [Played(a: a.raw)])
  }

  /// What is due by itself: the bot's next throw, or all a race has had happen in it.
  func serve(_ now: Int) throws -> [Played] {
    guard !over, let due, now >= due else { return [] }
    if race { return raced(try call("serve", [("now", .int(now - go))])).acts }
    let steps = try call("cpuPlay", [("most", .int(1)), ("recordings", .bool(false))])["steps"]?.items ?? []
    try moved(now)
    return steps.compactMap { $0["a"].map { Played(a: $0.raw) } }
  }

  /// The person of a race's lane has been away too long: they are out.
  func gone(_ lane: String, now: Int) throws -> [Played] {
    raced(try call("serveGone", [("lane", .string(lane)), ("now", .int(now - go))])).acts
  }
}

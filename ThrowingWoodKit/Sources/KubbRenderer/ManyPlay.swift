import CoreGraphics
import CoreText
import Foundation
import KubbPitch
import SwiftUI
import simd

/// Kubb 99 as it is told while it is played, after the web's many-view.js, many-tips.js,
/// field.js and race.js: one callout at a time, a tip the first time each thing matters, who
/// stands on the pitches beside yours, and the kubbs sent to you on your own. The engine
/// counts all of it; nothing here decides a thing.
@MainActor final class ManyPlay {
  /// Seconds, but for the heights (m).
  enum Tune {
    /// Your field cracking: the kubbs land, then it cracks over full, then they are gone.
    static let cracks = 0.45, swept = 0.85
    /// A rival who goes out stays on the pitch beside yours this long.
    static let outStays = 3.0
    static let drop = 0.42, from = 2.4, ring = 0.65, flash = 0.7
    /// ms: a kubb that landed longer ago than this is simply there.
    static let old = 3000
  }
  struct Cracking {
    let kubbs: [RaceScore.Sent], before: Int, stage: Int, age: Double
  }

  /// The race as the page may tell it: your own baton in the air has done nothing yet.
  private(set) var seen: RaceScore?
  /// The lane on the screen's own pitch: yours, or for somebody watching where something
  /// happens (`ManyWatch`).
  private(set) var side = "A"
  private(set) var watch: ManyWatch?
  /// The lanes of people who are not connected now (a shared game's).
  var away: () -> Set<String> = { [] }
  /// On a shared pitch the race is everybody's to the end: a player who is out watches it.
  var shared = false
  private(set) var call: ManyCall?
  private(set) var tip: String?
  /// Your hand moves: only the throw's own cues are spoken.
  var quiet = false
  /// The rivals beside yours: to your left, to your right.
  private(set) var pair: [String?] = []
  private var pairOut: TimeInterval?
  private var calls = ManyCalls()
  private var tips: ManyTips
  private var crack: (at: TimeInterval, before: Int, kubbs: [RaceScore.Sent])?
  private var crackedAt = -TimeInterval.infinity
  private var landed: [String: TimeInterval] = [:]
  private var senders: [String: String] = [:]
  private var lastMs: Int?
  /// When the race was last looked at, seconds.
  private var now: TimeInterval = 0

  init(defaults: UserDefaults) { tips = ManyTips(defaults: defaults) }

  func reset() {
    (seen, call, tip, lastMs, side, watch) = (nil, nil, nil, nil, "A", nil)
    calls = ManyCalls()
    leavePitch()
    tips.restart()
  }
  /// Another lane stands on the pitch: nothing of the last one's does.
  private func leavePitch() {
    (pair, pairOut, crack) = ([], nil, nil)
    (landed, senders, crackedAt) = ([:], [:], -.infinity)
  }
  private func turn(_ race: RaceScore, ms: Int, now: TimeInterval, replaying: Bool) {
    let own = race.lane, out = own.flatMap { race.lanes[$0]?.out } != nil
    if replaying || own != nil && !(shared && out) { watch = nil }
    // your own pitch a moment more, as you go out
    else if watch == nil { watch = ManyWatch(lane: own, at: now) }
    let next = watch?.at(race, ms: ms, now: now, away: away()) ?? own ?? "A"
    guard next != side else { return }
    side = next
    leavePitch()
  }

  /// Once a frame. `ms`: since GO. `now`: seconds of any steady clock. `playing`: your own
  /// throw is still on the screen. A replay's race is the board's, which has it only once the
  /// throw has landed, and its clock stops at a release: nothing is held back by `known` there.
  func look(_ race: RaceScore, ms: Int, now: TimeInterval, playing: Bool = false, replaying: Bool = false) {
    self.now = now
    guard race.led else { return }
    turn(race, ms: ms, now: now, replaying: replaying)
    // King Race with a crowd has only the lane to choose
    guard race.many != nil else { return }
    let me = side, own = race.lane ?? (replaying ? "A" : nil)
    guard let mine = race.lanes[me] else { return }
    // BACK in a replay: what it goes back to is simply there, and tells itself again as it plays on
    if replaying, let was = seen, mine.batons < was.lanes[me]?.batons ?? 0 || ms < lastMs ?? ms {
      reset()
      for k in mine.field?.items ?? [] { if let id = k.id, let at = k.at, at <= ms { landed["\(id)@\(at)"] = -.infinity } }
    }
    for k in mine.field?.items ?? [] { if let id = k.id, let from = k.from { senders[id] = from } }
    let old = seen?.lanes[me]
    let held = watch == nil && old != nil && race.phase != "over" && mine.out == nil && mine.batons > old!.batons && (playing || !replaying && mine.known > ms)
    if !held, race != seen {
      if let was = seen {
        if watch == nil, let landing = mine.landing, landing.t != old?.landing?.t, landing.cracked == true, mine.out == nil {
          crack = (now, old?.cracks ?? 0, landing.full?.items ?? [])
          crackedAt = now + Tune.cracks
        }
        calls.push(race.callouts(since: was, me: own), at: now, crackAfter: crack == nil ? 0 : Tune.cracks)
      }
      seen = race
    }
    if let c = crack, now - c.at >= Tune.swept { crack = nil }
    #if os(iOS) || os(tvOS)
    let before = call
    #endif
    call = calls.shown(at: now)
    #if os(iOS) || os(tvOS)
    if let call, call != before, !quiet { HandSpeech.post(.init(text: call.text, now: false)) }
    #endif
    // never over the count, GO, a callout or a held race; a watcher needs none
    let free = ms > 1200 && ms != lastMs && call == nil
    lastMs = ms
    tip = race.lane == nil || watch != nil ? nil : seen.flatMap { tips.shown($0, me: me, now: now, free: free) }
    stand(race, me: me, now: now)
  }

  func cracking(at now: TimeInterval) -> Cracking? {
    guard let c = crack, now - c.at < Tune.swept else { return nil }
    return Cracking(kubbs: c.kubbs, before: c.before, stage: now - c.at < Tune.cracks ? 0 : 1, age: now - c.at)
  }

  /// One who goes out stays a moment, then the next one in takes the pitch.
  private func stand(_ race: RaceScore, me: String, now: TimeInterval) {
    if !pair.isEmpty {
      if pair.allSatisfy({ $0 == nil || race.lanes[$0!]?.done == false }) { pairOut = nil; return }
      if pairOut == nil { pairOut = now }
      if now - pairOut! < Tune.outStays { return }
    }
    pair = race.besides(me, was: pair)
    pairOut = nil
  }

  // MARK: - Your own pitch

  /// Your pieces as this game shows them: a sent kubb in its sender's colour under their
  /// number, falling in as it lands, and a field over full standing until it is swept.
  /// `landed`: the race now, where your own throw still holds the picture back: what has
  /// landed since stands in it all the same.
  func dress(_ items: [Piece], _ race: RaceScore, turned: Bool, reduced: Bool, ms: Int, landed latest: RaceScore? = nil) -> [Piece] {
    let me = race.lane ?? (watch == nil ? "A" : nil), show = cracking(at: now)
    let there = Set(items.map(\.id)), told = race.lanes[side]?.field?.items ?? []
    let since = (latest?.lanes[side]?.field?.items ?? []).filter { k in !told.contains(k) && k.id.map { !there.contains($0) } == true }
    let field = told + since
    func at(_ k: RaceScore.Sent) -> V2? {
      guard let x = k.x, let y = k.y else { return nil }
      return turned ? V2(-x, 8 - y) : V2(x, y)
    }
    let new = since.compactMap { k in at(k).map { Piece(id: k.id ?? "", kind: "kubb", team: "A", x: $0.x, y: $0.y, z: 0.075, qw: 1, qx: 0, qy: 0, qz: 0) } }
    var out: [Piece] = (items + new).compactMap { item in
      guard item.kind == "kubb", let from = senders[item.id] else { return item }
      if item.toppled != true, show?.kubbs.contains(where: { $0.id == item.id }) == true { return nil }
      var piece = item
      piece.sent = .init(from: from, colour: race.tone(from, me: me))
      guard item.toppled != true, let k = field.first(where: { k in
        k.id == item.id && at(k).map { hypot($0.x - item.x, $0.y - item.y) < 0.02 } == true
      }), let e = fall(k, held: show != nil, ms: ms, now: now) else { return piece }
      if e <= 0 { return nil }
      if !reduced { piece.z += Tune.from * (1 - e * e) }
      piece.sent?.tag = race.tag(from)
      return piece
    }
    for k in show?.kubbs ?? [] {
      guard let p = at(k), let from = k.from else { continue }
      let e = k.new == true ? min(1, show!.age / Tune.drop) : 1
      var piece = Piece(id: "cracked-\(k.id ?? "")", kind: "kubb", team: "A", x: p.x, y: p.y,
                        z: 0.075 + (reduced ? 0 : Tune.from * (1 - e * e)), qw: 1, qx: 0, qy: 0, qz: 0)
      piece.sent = .init(from: from, colour: race.tone(from, me: me), tag: race.tag(from))
      out.append(piece)
    }
    return out
  }

  /// 0: not here yet; 1: down; between: falling.
  private func fall(_ k: RaceScore.Sent, held: Bool, ms: Int, now: TimeInterval) -> Double? {
    guard let id = k.id, let at = k.at else { return nil }
    let key = "\(id)@\(at)"
    if landed[key] == nil {
      // nor one that lands after a crack, until the crack has been seen
      if ms < at || held { return 0 }
      landed[key] = ms - at > Tune.old ? -.infinity : now
    }
    return min(1, max(1e-3, (now - landed[key]!) / Tune.drop))
  }

  /// How full your field is, the cracks in it, and a ring where a kubb lands.
  func field(_ race: RaceScore, reduced: Bool) -> SpeedField? {
    let me = race.lane ?? (watch == nil ? "A" : nil)
    guard let many = race.many, let mine = race.lanes[side], let told = seen?.lanes[side] else { return nil }
    let show = cracking(at: now), n = show?.kubbs.count ?? told.field?.items.count ?? 0
    let left = (many.fieldMax ?? 5) - n
    let since = now - crackedAt
    let rings = (mine.field?.items ?? []).compactMap { k -> SpeedField.Ring? in
      guard let id = k.id, let at = k.at, let x = k.x, let y = k.y, let from = k.from, let began = landed["\(id)@\(at)"] else { return nil }
      let p = (now - began - Tune.drop) / Tune.ring
      return p < 0 || p > 1 ? nil : .init(x: x, y: y, radius: reduced ? 0.35 : 0.12 + 0.5 * p, alpha: 1 - p, colour: race.tone(from, me: me))
    }
    return SpeedField(
      left: left, flash: since < 0 ? 0 : max(0, 1 - since / Tune.flash),
      cracks: show?.stage == 0 ? show!.before : told.cracks ?? 0, rings: rings)
  }

  /// The rivals' boards: who plays beside you, and their cracks.
  func sides(_ race: RaceScore) -> [Int: SpeedBoard.Side] {
    let me = race.lane ?? (watch == nil ? "A" : nil)
    if race.crowd {
      return Dictionary(uniqueKeysWithValues: SpeedwayHall.lanes.compactMap { n in
        guard let id = n == 0 ? (watch == nil ? nil : side) : race.neighbour(n, of: side), let lane = race.lanes[id] else { return nil }
        let name = race.manyName(id, me: me)
        return (n, .init(name: lane.out != nil ? gameText("\(name) out") : name, out: lane.out != nil, cracks: 0, colour: race.tone(id, me: me)))
      })
    }
    // (the lane somebody watches has its name over it too)
    return [-1: pair.first ?? nil, 0: watch == nil ? nil : side, 1: pair.last ?? nil].compactMapValues { id in
      guard let id, let lane = race.lanes[id] else { return nil }
      let name = race.manyName(id, me: me)
      return .init(name: lane.done ? gameText("\(name) out") : name, out: lane.done, cracks: lane.cracks ?? 0, colour: race.tone(id, me: me))
    }
  }
}

// MARK: - What the race says

extension RaceScore {
  /// The rivals' colours in lane order; each always stands with the rival's number.
  static let tones = ManyPaint.web?.rivals.map(\.rgb) ?? Array(SpeedwayColors.lanes.dropFirst())
  /// `me` nil: somebody watching has no lane, and the last one takes yours.
  func tone(_ id: String, me: String?) -> Int {
    if id == me { return ManyPaint.web?.mine.rgb ?? SpeedwayColors.lanes[0] }
    let others = lanes.keys.filter { $0 != me }.sorted()
    let i = others.firstIndex(of: id) ?? 0
    return Self.tones.indices.contains(i) ? Self.tones[i] : ManyPaint.web?.mine.rgb ?? SpeedwayColors.lanes[0]
  }

  /// The two rivals beside yours, left and right: the nearest lanes still in, counting
  /// round. One keeps its place while it is in, and the last one there stays when no other is.
  func besides(_ me: String, was: [String?] = []) -> [String?] {
    let all = lanes.keys.sorted()
    guard let at = all.firstIndex(of: me) else { return [nil, nil] }
    func live(_ id: String) -> Bool { lanes[id]?.done == false }
    let before = was.count == 2 ? was : [nil, nil]
    var pair = before.map { id in id.flatMap { live($0) ? $0 : nil } }
    for (i, step) in [(1, 1), (0, -1)] where pair[i] == nil {
      pair[i] = (1..<max(1, all.count)).map { all[((at + step * $0) % all.count + all.count) % all.count] }
        .first { live($0) && !pair.contains($0) }
    }
    return zip(pair, before).map { $0 ?? $1 }
  }

  /// A rival's pieces with the kubbs sent to them in their senders' colours, falling in.
  /// `tagged`: with their senders' numbers, on the pitch somebody watches.
  func painted(_ items: [Piece], on id: String, me: String?, turned: Bool, ms: Int, reduced: Bool, tagged: Bool = false) -> [Piece] {
    let field = lanes[id]?.field?.items ?? []
    return items.compactMap { item in
      guard item.kind == "kubb", let k = field.first(where: { $0.id == item.id }), let from = k.from else { return item }
      var piece = item
      piece.sent = .init(from: from, colour: tone(from, me: me), tag: tagged && item.toppled != true ? tag(from) : nil)
      guard item.toppled != true, let at = k.at, let x = k.x, let y = k.y,
        hypot((turned ? -x : x) - item.x, (turned ? 8 - y : y) - item.y) < 0.02 else { return piece }
      let u = min(1, Double(ms - at) / 1000 / ManyPlay.Tune.drop)
      if u <= 0 { return nil }
      if !reduced { piece.z += ManyPlay.Tune.from * (1 - u * u) }
      return piece
    }
  }

  /// What happened between two views, what matters most first.
  func callouts(since was: RaceScore, me: String?) -> [ManyCall] {
    guard let many, was.many != nil else { return [] }
    var out: [ManyCall] = []
    func add(_ rank: Double, _ kind: ManyCall.Kind, _ text: String, crack: Bool = false) {
      out.append(.init(text: text, kind: kind, rank: rank, crack: crack))
    }
    func who(_ id: String) -> String { manyName(id, me: me) }
    func upper(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    func multi(_ n: Int) -> String {
      n == 2 ? gameText("Double!") : n == 3 ? gameText("Triple!") : gameText("\(n) with one baton!")
    }
    let mine = me.flatMap { lanes[$0] }, last = mine?.last, fresh = last != nil && last?.t != me.flatMap { was.lanes[$0] }?.last?.t
    let took = fresh ? last?.took ?? 0 : 0, blocked = fresh ? last?.blocked ?? 0 : 0
    var early = false
    for id in lanes.keys.sorted() {
      guard let a = was.lanes[id], let b = lanes[id] else { continue }
      let cracked = (b.cracks ?? 0) > (a.cracks ?? 0)
      if id == me {
        // (the end says it; your own early king is called over the pitch)
        if b.out != nil, a.out == nil { continue }
        // one line for all your baton did, in the order it happened
        let clear = (b.clears ?? 0) > (a.clears ?? 0)
        var did: [String] = []
        if clear { did.append(gameText("Cleared")) }
        if clear, (a.cracks ?? 0) > (b.cracks ?? 0) { did.append(gameText("crack healed")) }
        if took >= 2, !clear, !cracked { did.append(multi(took)) }
        if blocked > 0 { did.append(gameText("blocked \(blocked)")) }
        let said = upper(did.joined(separator: ", "))
        if cracked {
          let what = did.isEmpty ? gameText("Field full: cracked") : gameText("\(said), then cracked")
          add(4, .bad, gameText("\(what) · \(many.cracksOut - (b.cracks ?? 0)) left"), crack: true)
        } else if blocked > 0 {
          add(3.5, .mine, took >= 2 && !clear ? gameText("\(did[0]) Blocked \(blocked)") : gameText("\(said)!"))
        } else if clear {
          add(3, .mine, said)
        }
        // a base kubb struck with the field still up was stood up again: say why
        early = fresh && !(last?.early?.items.isEmpty ?? true)
      } else if b.out != nil, a.out == nil {
        if b.out == "cracked", me != nil, b.cracker == me { add(3, .good, gameText("You put \(who(id)) out")) }
        else { add(2, .out, gameText("\(who(id)) is out")) }
      } else if cracked, me != nil, b.cracker == me {
        add(2, .good, gameText("You cracked \(who(id))"))
      } else if cracked, let by = b.cracker, mine?.done != false {
        // (for somebody watching: a player hears of their own alone)
        add(2, .out, gameText("\(who(by)) cracked \(who(id))"))
      }
    }
    // two or more with one baton, unless what it did to a rival or your pitch is the news
    if blocked == 0, took >= 2, !out.contains(where: { $0.rank >= 3 || $0.kind == .good }) { add(2.5, .mine, multi(took)) }
    else if early, blocked == 0, took < 2 { add(2, .bad, gameText("Field kubbs first")) }
    let old = Set((was.many?.attacks?.items ?? []).map(\.key))
    for a in many.attacks?.items ?? [] where !old.contains(a.key) {
      if me != nil, a.from == me, took < 2 { add(1, .good, gameText("Sent \(a.n ?? 1) to \(who(a.to))")) }
      else if a.to == me, mine?.done == false { add(2, .bad, gameText("\(who(a.from)) sent you \(a.n ?? 1)")) }
    }
    func still(_ race: RaceScore) -> [String] { race.lanes.filter { !$0.value.done }.keys.sorted() }
    if still(self).count == 2, still(was).count > 2, mine?.done == false, let last = still(self).first(where: { $0 != me }) {
      add(3, .mine, gameText("Only \(who(last)) left"))
    }
    return out.enumerated().sorted { ($1.element.rank, $0.offset) < ($0.element.rank, $1.offset) }.map(\.element)
  }
}

struct ManyCall: Equatable {
  enum Kind { case good, bad, out, mine }
  let text: String, kind: Kind, rank: Double
  /// Said as the field is seen to crack.
  var crack = false
}

/// The callouts one at a time: each stays a while, the next by rank, and one of yours to know
/// at once waits only a moment for a lesser one. What is not worth the wait is dropped.
struct ManyCalls {
  static let hold = 1.3, stay = 2.6, cut = 0.4, stale = 2.5, staleMine = 4.0, most = 3
  private var queue: [(call: ManyCall, t: TimeInterval)] = []
  private var current: (call: ManyCall, t: TimeInterval)?

  mutating func push(_ list: [ManyCall], at t: TimeInterval, crackAfter: TimeInterval = 0) {
    queue += list.map { ($0, t + ($0.crack ? crackAfter : 0)) }
    queue = Array(queue.enumerated().sorted { a, b in
      if a.element.call.rank != b.element.call.rank { return a.element.call.rank > b.element.call.rank }
      return (a.element.t, a.offset) < (b.element.t, b.offset)
    }.map(\.element).prefix(Self.most))
  }

  mutating func shown(at t: TimeInterval) -> ManyCall? {
    let age = current.map { t - $0.t } ?? .infinity
    queue.removeAll { t - $0.t > ($0.call.rank >= 3 ? Self.staleMine : Self.stale) }
    if let i = queue.firstIndex(where: { $0.t <= t }) {
      let next = queue[i].call
      if age >= (next.rank >= 3 && next.rank > current?.call.rank ?? 0 ? Self.cut : Self.hold) {
        queue.remove(at: i)
        current = (next, t)
        return next
      }
    }
    if age >= Self.stay { current = nil }
    return current?.call
  }
}

/// A few words the first time each thing matters, once each on this device.
struct ManyTips {
  static let key = "tw.speed.tips.many", up = 5.0, read = 2.0
  /// What matters most first.
  enum Tip: String, CaseIterable {
    case crack, coming, send, aim

    func matters(_ race: RaceScore, me: String) -> Bool {
      guard let lane = race.lanes[me] else { return false }
      switch self {
      case .crack:
        // while there is a throw to stop the first one with
        return (lane.cracks ?? 0) > 0 || (lane.field?.items.count ?? 0) >= (race.many?.fieldMax ?? 5) - 1 || race.next(me).crack
      case .coming: return (lane.incoming ?? 0) > 0
      case .send: return race.many?.attacks?.items.contains { $0.from == me } == true
      case .aim: return true
      }
    }
    func words(_ race: RaceScore) -> String {
      switch self {
      case .crack: gameText("One kubb too many cracks your pitch. \(race.many?.cracksOut ?? 3) cracks and you are out.")
      case .coming: gameText("Kubbs are coming to you. Each kubb you hit stops one.")
      case .send: gameText("Each kubb you knock down goes to a rival.")
      case .aim: gameText("Last one standing wins.")
      }
    }
  }

  private let defaults: UserDefaults
  private var known: Set<String>
  private var tip: Tip?, shownFor = 0.0, last: TimeInterval?

  init(defaults: UserDefaults) {
    self.defaults = defaults
    known = Set(defaults.stringArray(forKey: Self.key) ?? [])
  }
  mutating func restart() { (tip, shownFor, last) = (nil, 0, nil) }

  /// The words to show now. `free`: nothing else stands there and the race runs; a tip's
  /// time runs only then.
  mutating func shown(_ race: RaceScore, me: String, now: TimeInterval, free: Bool) -> String? {
    let dt = last.map { min(0.1, max(0, now - $0)) } ?? 0
    last = now
    guard free, race.lanes[me]?.done == false else { return nil }
    shownFor += dt
    if let tip, shownFor >= Self.read, known.insert(tip.rawValue).inserted {
      defaults.set(known.sorted(), forKey: Self.key)
    }
    if tip != nil, shownFor >= Self.up { tip = nil }
    // one that matters more takes the place of one that has been read
    if tip == nil || known.contains(tip!.rawValue),
      let next = Tip.allCases.first(where: { !known.contains($0.rawValue) && $0.matters(race, me: me) }) {
      (tip, shownFor) = (next, 0)
    }
    return tip?.words(race)
  }
}

// MARK: - Drawing

/// Kubb 99's own colours, the web's (Places.json, "kubb99").
struct ManyPaint: Decodable {
  let mine, full, nearly: Places.Hex, rivals: [Places.Hex]
  /// Read once. Without it the lanes take the hall's colours and the field has no tint.
  static let web: ManyPaint? = (try? Places.read("kubb99")).flatMap { $0.rivals.isEmpty ? nil : $0 }
}

/// Your own field in Kubb 99, in the pitch's own frame (Team A's).
struct SpeedField: Decodable, Sendable {
  struct Ring: Decodable, Sendable { let x, y, radius, alpha: Double, colour: Int }
  /// How many kubbs it still has room for, and how much of a crack's flash is left.
  let left: Int, flash: Double, cracks: Int, rings: [Ring]

  /// The cracks across it, one for each taken (field.js CRACKS).
  static let lines: [[[(Double, Double)]]] = [
    [[(-2.5, 5.2), (-1.9, 5.5), (-1.5, 5.1), (-0.8, 5.6), (-0.3, 5.3), (0.3, 5.9)], [(-0.8, 5.6), (-0.9, 6.1), (-0.5, 6.4)]],
    [[(2.5, 6.9), (1.9, 6.5), (1.4, 6.9), (0.8, 6.3), (0.2, 6.7), (-0.6, 6.3)], [(1.4, 6.9), (1.2, 7.4), (1.6, 7.8)]],
    [[(-2.5, 7.4), (-1.7, 7), (-1.1, 7.5), (-0.2, 7.1), (0.6, 7.6)], [(2.5, 4.9), (1.7, 5.3), (1.1, 4.8), (0.5, 5.2)]],
  ]
}

extension Tones {
  /// A whole kubb painted in a colour.
  static func painted(_ colour: Int) -> Tones {
    func mix(_ to: Int, _ t: Double) -> Int {
      [16, 8, 0].reduce(0) { sum, shift in
        let a = Double(colour >> shift & 255), b = Double(to >> shift & 255)
        return sum | Int((a + (b - a) * t).rounded()) << shift
      }
    }
    let deep = mix(ink, 0.35), pale = mix(white, 0.35)
    return Tones(top: pale, light: colour, shade: deep, end: pale, endShade: deep, grain: mix(ink, 0.2),
                 grainShade: mix(ink, 0.5), ring: deep, bevel: mix(white, 0.5))
  }
}

extension Painter {
  /// Under the pieces: how full the field is, its cracks, and a ring where a kubb lands.
  func speedField(_ field: SpeedField, turned: Bool) {
    func p(_ x: Double, _ y: Double) -> V3 { turned ? V3(-x, 8 - y, 0) : V3(x, y, 0) }
    let paint = ManyPaint.web, full = field.left <= 0
    let alpha = field.flash > 0 ? 0.55 * field.flash : full ? 0.42 : field.left == 1 ? 0.2 : 0
    let half = turned ? quad(-2.5, 0, 2.5, 4) : quad(-2.5, 4, 2.5, 8)
    if alpha > 0, let paint { fill(half, (field.flash > 0 || full ? paint.full : paint.nearly).rgb, alpha: alpha) }
    // full: ruled off too, so it is not told by a tint alone
    if full { stroke(half, paint?.full.rgb ?? ink, 5) }
    for crack in SpeedField.lines.prefix(field.cracks) {
      for line in crack { stroke(groundPath(line.map { p($0.0, $0.1) }, closed: false), ink, 3) }
    }
    for ring in field.rings {
      let points = (0..<20).map { i in
        let a = Double(i) * .pi / 10
        return p(ring.x + ring.radius * cos(a), ring.y + ring.radius * sin(a))
      }
      stroke(groundPath(points), ring.colour, 4, alpha: ring.alpha)
    }
  }

  /// Over the pieces: the sender's number above each kubb sent to you, clear of the kubbs
  /// and of each other: one with no room over its own kubb goes higher, on a stem.
  func sentTags(_ items: [Piece]) {
    struct Tag { let piece: Piece, x: Double, top: Double, size: Double, width: Double, line: CanvasLine }
    var bodies: [(id: String, box: CGRect)] = [], tags: [Tag] = []
    for item in items where item.kind == "kubb" && item.toppled != true {
      guard let top = projection.project(V3(item.x, item.y, item.z + 0.08)), let foot = projection.project(V3(item.x, item.y, item.z - 0.075)),
        let side = projection.project(V3(item.x, item.y, item.z + 0.08) + projection.c.right) else { continue }
      let metre = abs(side.x - top.x)
      bodies.append((item.id, CGRect(x: top.x - 0.035 * metre, y: top.y, width: 0.07 * metre, height: max(1, foot.y - top.y))))
      guard let sent = item.sent, let word = sent.tag else { continue }
      let size = min(22, max(12, 0.12 * metre)), line = CanvasLine(word, size: 20, color(white))
      tags.append(Tag(piece: item, x: top.x, top: top.y, size: size,
                      width: max(size * 1.15, line.width * size / 20 + 6) + 4, line: line))
    }
    guard !tags.isEmpty else { return }
    let forward = projection.c.forward
    tags.sort { dot($0.piece.center, forward) > dot($1.piece.center, forward) }
    let laid = Self.laid(tags.map { ($0.piece.id, $0.x, $0.top, $0.width, $0.size * 1.12 + 4) }, over: bodies)
    for (tag, box) in zip(tags, laid) where tag.top - box.maxY >= 6 {
      let stem = CGMutablePath()
      stem.addLines(between: [CGPoint(x: tag.x, y: tag.top), CGPoint(x: tag.x, y: box.midY)])
      stroke(stem, ink, 4)
      stroke(stem, tag.piece.sent?.colour ?? white, 2)
    }
    for (tag, box) in zip(tags, laid) {
      fill(CGPath(rect: box, transform: nil), ink)
      fill(CGPath(rect: box.insetBy(dx: 2, dy: 2), transform: nil), tag.piece.sent?.colour ?? white)
      ctx.saveGState()
      ctx.translateBy(x: box.midX, y: box.midY)
      ctx.scaleBy(x: tag.size / 20, y: -tag.size / 20)
      tag.line.draw(in: ctx, at: CGPoint(x: -tag.line.width / 2, y: -20 * 0.34))
      ctx.restoreGState()
    }
  }

  /// Where each number goes: over its kubb, moved up past any other kubb and any number
  /// already laid. The farthest first: it is highest, so the nearer ones go over it.
  static func laid(_ tags: [(id: String, x: Double, top: Double, width: Double, height: Double)],
                   over bodies: [(id: String, box: CGRect)], gap: Double = 2) -> [CGRect] {
    var laid: [CGRect] = []
    for tag in tags {
      let near = (bodies.filter { $0.id != tag.id }.map(\.box) + laid)
        .filter { $0.minX < tag.x + tag.width / 2 + gap && $0.maxX > tag.x - tag.width / 2 - gap }
      var bottom = tag.top - gap, again = true
      while again {
        again = false
        for box in near where box.minY < bottom + gap && box.maxY > bottom - tag.height - gap {
          bottom = box.minY - gap - 1e-6
          again = true
        }
      }
      laid.append(CGRect(x: tag.x - tag.width / 2, y: bottom - tag.height, width: tag.width, height: tag.height))
    }
    return laid
  }
}

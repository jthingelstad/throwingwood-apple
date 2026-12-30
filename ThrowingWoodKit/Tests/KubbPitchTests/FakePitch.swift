import Foundation
import KubbEngine

@testable import KubbPitch

/// One pitch on an in-process stand-in for the pitch server: the parts of the web's
/// backend/pitch-server/PROTOCOL.md the client and controller lean on (join and resume,
/// compare-and-set writes, START, actions with idempotent retries and refusals, resync,
/// casts, the literal keep-alive), on transports that can lose answers or drop. The real
/// server (`wrangler dev`) is `LivePitchTests`'; this one lets a test lose exactly one
/// answer.
@MainActor final class FakePitch {
  /// One socket to this pitch, as the client sees it.
  final class Link: PitchTransport {
    weak var pitch: FakePitch?
    let request: URLRequest
    var member: String?
    var closed = false
    /// The revision its join spoke (2 or 3).
    var rev = 2
    /// (server 36) Its join said `emotes: 1`: it is sent `emote` frames. When its last
    /// emote went (ms), for `emoteMs`.
    var emotes = false
    /// Its join said `moves: 1`.
    var moves = false
    var lastEmote: Int?
    /// What the client sent on this socket (parsed; the literal keep-alive as `{t:"ping"}`).
    var sent: [JSONNode] = []
    /// What the pitch sent to it.
    var got: [JSONNode] = []
    /// The pitch handles what comes, but its answers on this socket are lost.
    var deaf = false
    /// What comes is lost on the way: the pitch never sees it.
    var swallow = false
    /// The runtime's literal `pong` is not sent.
    var noPong = false
    private var inbox: [Result<String, Error>] = []
    private var waiting: CheckedContinuation<String, Error>?

    init(_ pitch: FakePitch, _ request: URLRequest) {
      self.pitch = pitch
      self.request = request
    }
    func send(_ text: String) async throws {
      if closed { throw PitchError("closed") }
      if text == "ping" {
        sent.append(try JSONNode.parse(#"{"t":"ping"}"#))
        if !noPong && !swallow { deliver(.success("pong")) }
        return
      }
      sent.append(try JSONNode.parse(text))
      if !swallow { pitch?.handle(self, text) }
    }
    func receive() async throws -> String {
      if !inbox.isEmpty { return try inbox.removeFirst().get() }
      if closed { throw PitchError("closed") }
      return try await withCheckedThrowingContinuation { waiting = $0 }
    }
    private func deliver(_ value: Result<String, Error>) {
      if let w = waiting {
        waiting = nil
        w.resume(with: value)
      } else {
        inbox.append(value)
      }
    }
    /// A frame from the pitch (unless this socket is deaf).
    func push(_ text: String) {
      guard !closed, !deaf else { return }
      if let node = try? JSONNode.parse(text) { got.append(node) }
      deliver(.success(text))
    }
    func push(_ value: JS) { push(value.ascii) }
    /// The client closes it.
    func close() {
      guard !closed else { return }
      closed = true
      deliver(.failure(PitchError("closed")))
      pitch?.gone(self)
    }
    /// The network goes: the client's next read fails.
    func drop() { close() }
    /// The pitch closes this socket with code 4003, reason `update` (PROTOCOL.md section
    /// 3a): the client's read fails as URLSessionTransport reports it.
    func closeForUpdate() {
      guard !closed else { return }
      closed = true
      deliver(.failure(PitchError("update")))
      pitch?.gone(self)
    }
    func sent(_ t: String) -> [JSONNode] { sent.filter { $0["t"]?.string == t } }
    func got(_ t: String) -> [JSONNode] { got.filter { $0["t"]?.string == t } }
  }

  struct Member {
    var role: String
    var me: [(String, JS)]
    var joined: Int
    var since: Int
    var link: Link?
    /// The key minted on its first join (every member has one: revision 2 only).
    var key: String? = nil
    /// Revision 3 (PROTOCOL.md section 3b): the card its last join showed and the pitch
    /// took, as others see it; nil for a guest.
    var card: JS? = nil
    /// The card token it was taken from (for the emotes it owns).
    var cardToken: String? = nil
    /// Its app plays every game (`variant: "any"` on the join, PROTOCOL.md 4f).
    var any = false
  }
  struct Act {
    let id: String
    let m: String
    let seq: Int
    let a: JSONText
    let h: String
    let s: Int
    let ts: Int
    let over: Bool
    let c: String?
    /// A race's: which one of its lane's it is.
    var k: Int? = nil
    /// A match the pitch plays: the lane it is in and what everyone is told of that, and
    /// whether the pitch did it by itself. A race's has a hash only when it is the last.
    var lane: String? = nil
    var told: [(String, JS)] = []
    var srv = false
    var hashed = true
  }
  /// The throw to go both sides swing at once (PROTOCOL.md section 5c).
  struct Togo {
    var round: Int
    var sides: [String]
    var count: Int
    var ready: Int
    var at: Int? = nil
    var held: [(id: String, m: String, a: JSONText, side: String, h: String, srv: Bool)] = []
  }
  struct Match {
    var n: Int
    var meta: JSONText
    var h0: String
    var at: Int
    var seq = 0
    var h: String
    var snap: String
    var over = false
    var acts: [Act] = []
    /// The first snapshot the host sent (revision 2 keeps it for the log).
    var start: String? = nil
    /// Every member who has been host during the match, in order.
    var hosts: [String] = []
    /// The pitch's own engine with the match in it, when the pitch plays it.
    var game: ServerGame? = nil
    /// Who throws for each side, or has each lane.
    var seats: [String: [String]] = [:]
    var lanes: JSONText? = nil
    var togo: Togo? = nil
  }

  let code: String
  var links: [Link] = []
  /// The next start is refused with this code (PROTOCOL.md section 4e).
  var refuseStart: String?
  var members: [String: Member] = [:]
  var s = 0
  var host: String?
  var v = 0
  var by: String?
  var sid: String?
  var doc = JSONText.null
  var match: Match?
  var open: JSONText?
  var fresh = true
  /// The api made it as a Quick Pitch.
  var quick = false
  var now = 1_795_280_000_000
  /// Time passes only as a test says (`now`), so a busy Mac never runs a count out.
  var still = false
  /// The pitch plays the matches of an engine that can be (4.2 on), as the live one does.
  /// False: the apps play them between them, as a pitch before server 77 has it.
  var plays = true
  /// The bots throw as soon as it is their turn. False: each waits for `botThrows()`, for a
  /// test that looks at a bot's turn, which the live pitch gives a second or two.
  var botsThrow = true
  /// Somebody away this long is out of a race, and waited for no longer.
  var awayMs = 30_000
  private var wall: TimeInterval?
  private var playing: Task<Void, Never>?
  var resumeMax = 64
  /// The next `act` is refused with this reason whatever it is.
  var refuseNext: String?
  /// This many more actions are dropped for their rate, which the pitch says without saying which.
  var ratesActs = 0
  /// The next actions dropped with nothing said, as in a row the pitch has said its one word for.
  var dropsActs = 0
  /// From when the side that waits may end the match for the other (section 4e), given with a whole match.
  var claimAt: Int?
  /// This many more document writes are lost on the way (a line that drops as they go).
  var losesWrites = 0
  /// Revision 2 (PROTOCOL.md section 3a): ids bound to a key after their member went, and
  /// the members the host took off.
  var retired: [String: String] = [:]
  var kicked: Set<String> = []
  /// A full join's log cannot be sent now (`match.log: null`) this many more times.
  var logBusy = 0
  /// The pitch speaks revision 2 only (2026-12-01, PROTOCOL.md section 3a "Revision 1 is
  /// gone"): a join that does not say `rev: 2` is refused `update`. `refusesUpdate`: every
  /// join is refused `update`, as a pitch on a revision newer than this build's would.
  var refusesUpdate = false
  /// The whole match goes with no log and no hosts: the controller's fallback when it
  /// holds no log from the match's start (which revision 2 never needs, kept tested).
  var withholdsLog = false
  /// Every join is refused `bad-key` (a test of the second refusal being final).
  var refuseKeys = false
  /// Server 42 (PROTOCOL.md section 5 "release"): a player's join is refused
  /// `elsewhere`, as one with a card from before the account moved to another device is.
  var refusesElsewhere = false
  /// Revision 3 (section 3b): how the pitch reads a card token. The fake's tokens are
  /// `tw1.<name>.<king>.<country>` (`tw1.expired...` is out of date); a real pitch checks
  /// a mac. Nil: taken; else the refusal's `why`.
  var cardRefusal: (String) -> String? = { $0.hasPrefix("tw1.expired") ? "expired" : nil }
  /// A game mode's pitch as a server before 71 has it (section 4e): a join with no card, or
  /// one `cardRefusal` names, is refused `variant` with `why`, and no member is made. Since
  /// then a mode's pitch takes everybody, as Kubb's does.
  var wantsCards = false
  /// The PIN (PROTOCOL.md section 4c; the Worker's `PITCH_PIN` switch, on here): the
  /// pitch's PIN (a real pitch keeps only a salted hash), wrong tries from this one place,
  /// and when a place that tried five times may try again.
  /// 3.0 (PROTOCOL.md 4d): a faded pitch refuses every revision 3 join `faded`, with its
  /// name and scene.
  var faded: (name: String, scene: String)?
  var pinSwitch = true
  var pin: String?
  var pinTries = 0
  var pinWaitUntil = 0
  static let pinWaitMs = 600_000
  /// (server 36, section 5 "emote") The pitch's copy of the catalog's ids, the free eight,
  /// and what a card token owns besides them (a real pitch reads the card's `e`).
  var emoteIds: Set<String> = Set(EmoteFixture.free + EmoteFixture.paid)
  static let freeEight = EmoteFixture.free
  var emoteOwns: (String, String) -> Bool = { _, _ in false }
  /// The clock the emote gap reads (ms): the wall clock unless a test pins it, so a full
  /// suite's load cannot stretch two quick sends past the gap.
  var emoteClock: () -> Int = { Int(Date().timeIntervalSince1970 * 1000) }
  static let emoteMs = 2000

  init(code: String = "abcdefghjk") { self.code = code }

  /// The next socket's answers are lost, from its first.
  var nextDeaf = false
  var factory: PitchClient.Factory {
    { [weak self] request in
      let link = Link(self!, request)
      (link.deaf, self!.nextDeaf) = (self!.nextDeaf, false)
      self!.links.append(link)
      return link
    }
  }
  var live: [Link] { links.filter { !$0.closed } }
  /// Every socket this member has had, oldest first.
  func links(of member: String) -> [Link] { links.filter { $0.member == member } }
  /// Every socket goes at once (a server restart, the network gone).
  func dropAll() { for l in live { l.drop() } }

  private func tick() -> Int {
    run()
    now += 5
    return now
  }
  private func stamp() -> (Int, Int) {
    s += 1
    return (s, tick())
  }
  private func view(_ id: String, _ m: Member) -> JS {
    var f: [(String, JS)] = [
      ("id", .string(id)), ("role", .string(m.role)), ("connected", .bool(m.link != nil)),
      ("joined", .int(m.joined)), ("since", .int(m.since)), ("me", .object(m.me)),
    ]
    // the fake sends a card to every link; a real pitch sends none to a revision 2 one
    if let card = m.card { f.append(("card", card)) }
    if m.any { f.append(("any", .bool(true))) }
    return .object(f)
  }
  var membersJS: JS {
    .array(members.sorted { $0.value.joined < $1.value.joined }.map { view($0.key, $0.value) })
  }
  private func joinedLinks(except: Link? = nil, role: String? = nil) -> [Link] {
    members.values.compactMap(\.link).filter { l in
      l !== except && !l.closed && (role == nil || members[l.member ?? ""]?.role == role)
    }
  }
  private func broadcast(_ frame: JS, except: Link? = nil, role: String? = nil) {
    for l in joinedLinks(except: except, role: role) { l.push(frame) }
  }
  private func error(_ link: Link, _ code: String, re: String?, id: JSONNode?) {
    var f: [(String, JS)] = [("t", .string("error")), ("code", .string(code)), ("message", .string(code))]
    if let re { f.append(("re", .string(re))) }
    if let id, !id.isNull { f.append(("id", .raw(id.raw))) }
    link.push(.object(f))
  }

  func relay(_ n: Int, _ r: Act) -> JS {
    var f: [(String, JS)] = [
      ("t", .string("act")), ("m", .string(r.m)), ("s", .int(r.s)), ("ts", .int(r.ts)),
      ("id", .string(r.id)), ("n", .int(n)), ("seq", .int(r.seq)), ("a", .raw(r.a)), ("h", .string(r.h)),
    ]
    if !r.hashed { f.removeAll { $0.0 == "h" } }
    if r.over { f.append(("over", .bool(true))) }
    if let k = r.k { f.append(("k", .int(k))) }
    if let lane = r.lane { f.append(("lane", .string(lane))) }
    if r.srv { f.append(("srv", .bool(true))) }
    return .object(f + r.told)
  }
  func matchView(n: Int?, seq: Int?, full force: Bool = false) -> JS {
    guard let M = match else { return .null }
    var f: [(String, JS)] = [("n", .int(M.n)), ("seq", .int(M.seq)), ("h", .string(M.h)), ("over", .bool(M.over))]
    if M.game != nil { f.append(("served", .bool(true))) }
    if let togo = M.togo { f.append(("togo", .object(view(togo)))) }
    if let lanes = M.lanes { f.append(("lanes", .raw(lanes))) }
    if !force, M.lanes == nil, n == M.n, let seq, seq >= 0, seq <= M.seq, M.seq - seq <= resumeMax {
      f += [("full", .bool(false)), ("acts", .array(M.acts.filter { $0.seq > seq }.map { relay(M.n, $0) }))]
      if !withholdsLog, M.game == nil { f.append(("hosts", .array(M.hosts.map(JS.string)))) }
    } else {
      f += [
        ("full", .bool(true)), ("at", .int(M.at)), ("h0", .string(M.h0)), ("meta", .raw(M.meta)),
        ("snap", .string(M.snap)),
      ]
      if let claimAt { f.append(("claim", .int(claimAt))) }
      if !withholdsLog, M.game == nil {
        if logBusy > 0 {
          logBusy -= 1
          f.append(("log", .null))
        } else {
          f.append(("log", .int(1)))
        }
      }
    }
    return .object(f)
  }
  /// The match's log as one page (PROTOCOL.md section 7a), after a full join or state.
  func logPage() -> JS? {
    guard let M = match else { return nil }
    let acts = M.acts.map { r -> JS in
      var e: [(String, JS)] = [
        ("seq", .int(r.seq)), ("id", .string(r.id)), ("m", .string(r.m)), ("a", .raw(r.a)), ("h", .string(r.h)),
        ("ts", .int(r.ts)),
      ]
      if r.over { e.append(("over", .bool(true))) }
      return .object(e)
    }
    let start = JS.object([
      ("snap", M.start.map(JS.string) ?? .null), ("h0", .string(M.h0)), ("meta", .raw(M.meta)), ("at", .int(M.at)),
      ("hosts", .array(M.hosts.map(JS.string))),
    ])
    return .object([
      ("t", .string("log")), ("n", .int(M.n)), ("i", .int(0)), ("of", .int(1)), ("start", start), ("acts", .array(acts)),
    ])
  }
  /// The whole match's frame, and its log after it.
  func pushWhole(_ link: Link, _ frame: JS) {
    link.push(frame)
    let node = try? JSONNode.parse(frame.ascii)
    if !withholdsLog, node?["match"]?["full"]?.bool == true, node?["match"]?["log"]?.int == 1, let page = logPage() {
      link.push(page)
    }
  }
  func stateFrame(rev: Int = 2) -> JS {
    var f: [(String, JS)] = [
      ("t", .string("state")), ("s", .int(s)), ("ts", .int(tick())), ("host", host.map(JS.string) ?? .null),
      ("members", membersJS), ("v", .int(v)), ("by", by.map(JS.string) ?? .null), ("doc", .raw(doc)),
      ("match", matchView(n: nil, seq: nil, full: true)),
    ]
    // revision 3 (section 4c): `pin: true` while the pitch has a PIN, no field otherwise
    if rev >= 3, pin != nil { f.append(("pin", .bool(true))) }
    return .object(f)
  }

  func handle(_ link: Link, _ text: String) {
    guard let msg = try? JSONNode.parse(text), let t = msg["t"]?.string else {
      return error(link, "bad-message", re: nil, id: nil)
    }
    if t == "ping" { return link.push(.object([("t", .string("pong")), ("ts", .int(tick()))])) }
    if t == "join" { return join(link, msg) }
    guard let id = link.member, members[id]?.link === link else {
      return error(link, "not-joined", re: t, id: msg["id"])
    }
    let role = members[id]!.role
    if t == "emote" { return emote(link, id, msg) }
    if role == "observer", ["set", "start", "act", "cast"].contains(t) {
      return error(link, "observer", re: t, id: msg["id"])
    }
    switch t {
    case "me":
      merge(id, msg["me"])
      let (s, ts) = stamp()
      broadcast(.object([("t", .string("member")), ("member", view(id, members[id]!)), ("host", host.map(JS.string) ?? .null), ("s", .int(s)), ("ts", .int(ts))]))
    case "set":
      if losesWrites > 0 {
        losesWrites -= 1
        return
      }
      // every client (section 3a): while a match runs only the host writes the lobby
      if let M = match, !M.over, id != host, (try? JSONNode.parse(doc))?["started"]?.bool == true {
        return error(link, "not-host", re: "set", id: msg["id"])
      }
      guard msg["base"]?.int == v else { return no(link, msg) }
      write(id, msg)
      let (s, ts) = stamp()
      broadcast(.object([("t", .string("doc")), ("v", .int(v)), ("by", .string(id)), ("doc", .raw(doc)), ("s", .int(s)), ("ts", .int(ts))]), except: link)
      link.push(.object([("t", .string("ok")), ("re", .string("set")), ("id", .raw(msg["id"]!.raw)), ("v", .int(v)), ("s", .int(s)), ("ts", .int(ts))]))
    case "start":
      guard id == host else { return error(link, "not-host", re: "start", id: msg["id"]) }
      if let code = refuseStart { return error(link, code, re: "start", id: msg["id"]) }
      let n = (match?.n ?? 0) + 1
      guard msg["n"]?.int == n else { return error(link, "bad-match", re: "start", id: msg["id"]) }
      guard msg["base"]?.int == v else { return no(link, msg) }
      write(id, msg)
      let h = msg["h"]!.string!
      let snap = msg["snap"]!.string!
      match = Match(n: n, meta: msg["meta"]?.raw ?? JSONText("{}"), h0: h, at: now, h: h, snap: snap, start: snap, hosts: [id])
      wall = nil
      if plays, Engine.playsServed(msg["meta"]?["engine"]?.string) {
        // (the match is counted from the stamp its `start` goes out with)
        match!.at = now + 5
        guard begin(msg) else {
          match = nil
          return error(link, "bad-message", re: "start", id: msg["id"])
        }
      }
      var more: [(String, JS)] = match?.game == nil ? [] : [("served", .bool(true))]
      if let lanes = match?.lanes { more.append(("lanes", .raw(lanes))) }
      let (s, ts) = stamp()
      broadcast(
        .object([
          ("t", .string("start")), ("m", .string(id)), ("v", .int(v)), ("by", .string(id)), ("doc", .raw(doc)),
          ("n", .int(n)), ("h", .string(h)), ("snap", .string(snap)), ("meta", .raw(match!.meta)),
          ("s", .int(s)), ("ts", .int(ts)),
        ] + more), except: link)
      link.push(.object([("t", .string("ok")), ("re", .string("start")), ("id", .raw(msg["id"]!.raw)), ("v", .int(v)), ("n", .int(n)), ("s", .int(s)), ("ts", .int(ts))] + more))
    case "act":
      if ratesActs > 0 {
        ratesActs -= 1
        return error(link, "rate", re: nil, id: nil)
      }
      if dropsActs > 0 {
        dropsActs -= 1
        return
      }
      act(link, id, msg)
    case "end": laneEnd(link, id, msg)
    case "cast":
      let frame = JS.object([("t", .string("cast")), ("m", .string(id)), ("s", .int(s)), ("ts", .int(tick())), ("d", .raw(msg["d"]?.raw ?? .null))])
      broadcast(frame, except: link, role: "player")
      broadcast(frame, role: "observer")
    case "open":
      guard id == host else { return error(link, "not-host", re: "open", id: nil) }
      open = msg["open"]?.raw
    case "resync": pushWhole(link, stateFrame(rev: link.rev))
    case "pin" where pinSwitch && link.rev >= 3:
      // the host sets or clears the PIN (section 4c); every revision 3 connection is told
      if role == "observer" { return error(link, "observer", re: t, id: nil) }
      guard id == host else { return error(link, "not-host", re: t, id: nil) }
      guard let value = msg["pin"], value.isNull || PinWords.isPin(value.string ?? "") else {
        return error(link, "bad-message", re: t, id: nil)
      }
      pin = value.string
      pinTries = 0
      for l in joinedLinks() where l.rev >= 3 {
        l.push(.object([("t", .string("pin")), ("pin", .bool(pin != nil)), ("by", .string(id)), ("ts", .int(tick()))]))
      }
    case "kick":
      // revision 2: the host takes a member off, for the pitch's life
      guard id == host else { return error(link, "not-host", re: "kick", id: nil) }
      guard let who = msg["member"]?.string, who != id, let gone = members[who] else {
        return error(link, "bad-member", re: "kick", id: nil)
      }
      kicked.insert(who)
      if let key = gone.key { retired[who] = key }
      members[who] = nil
      let (s, ts) = stamp()
      broadcast(.object([("t", .string("left")), ("id", .string(who)), ("host", host.map(JS.string) ?? .null), ("kicked", .bool(true)), ("s", .int(s)), ("ts", .int(ts))]))
      if let l = gone.link {
        l.member = nil
        l.push(.object([("t", .string("error")), ("code", .string("replaced")), ("message", .string("replaced")), ("why", .string("kicked"))]))
        l.close()
      }
    case "move":
      // section 5 "move": the host takes everybody who can come to another pitch
      guard id == host else { return error(link, "not-host", re: "move", id: msg["id"]) }
      guard match?.over != false else { return error(link, "playing", re: "move", id: msg["id"]) }
      let others = joinedLinks(except: link), staying = others.filter { !$0.moves }.compactMap(\.member)
      var answer: [(String, JS)] = [("t", .string("ok")), ("re", .string("move")), ("id", .string(msg["id"]?.string ?? "")),
                                    ("moved", .int(others.count - staying.count)), ("stayed", .int(staying.count))]
      if msg["ask"]?.bool == true { answer.append(("who", .array(staying.map(JS.string)))) }
      else {
        for l in others where l.moves {
          l.push(.object([("t", .string("move")), ("m", .string(id)), ("to", .string(msg["to"]?.string ?? "")),
                          ("variant", msg["variant"]?.string.map(JS.string) ?? .null)]))
        }
      }
      link.push(.object(answer))
    case "leave":
      if let key = members[id]?.key { retired[id] = key }
      members[id] = nil
      link.member = nil
      if host == id { host = nil; succeed() }
      let (s, ts) = stamp()
      broadcast(.object([("t", .string("left")), ("id", .string(id)), ("host", host.map(JS.string) ?? .null), ("s", .int(s)), ("ts", .int(ts))]))
      link.push(.object([("t", .string("bye")), ("ts", .int(tick()))]))
    default: error(link, "bad-message", re: t, id: nil)
    }
  }

  private func merge(_ id: String, _ fields: JSONNode?) {
    for (k, value) in fields?.members ?? [] {
      members[id]!.me.removeAll { $0.0 == k }
      if !value.isNull { members[id]!.me.append((k, .raw(value.raw))) }
    }
  }
  private func write(_ id: String, _ msg: JSONNode) {
    v = msg["base"]!.int! + 1
    by = id
    sid = msg["id"]?.string ?? msg["id"]?.int.map(String.init)
    doc = msg["doc"]!.raw
  }
  private func no(_ link: Link, _ msg: JSONNode) {
    link.push(
      .object([
        ("t", .string("no")), ("re", .string(msg["t"]!.string!)), ("id", .raw(msg["id"]?.raw ?? .null)),
        ("v", .int(v)), ("by", by.map(JS.string) ?? .null), ("sid", sid.map(JS.string) ?? .null), ("doc", .raw(doc)),
      ]))
  }
  /// The earliest-joined connected player when there is no host.
  private func succeed() {
    guard host == nil else { return }
    host = members.filter { $0.value.link != nil && $0.value.role == "player" }.min { $0.value.joined < $1.value.joined }?.key
  }
  /// The host passes to `to` (the pitch decides; PROTOCOL.md section 4).
  func passHost(to id: String) {
    host = id
    if match != nil, !match!.hosts.contains(id) { match!.hosts.append(id) }
    let (s, ts) = stamp()
    broadcast(.object([("t", .string("host")), ("host", .string(id)), ("s", .int(s)), ("ts", .int(ts))]))
  }

  private func join(_ link: Link, _ msg: JSONNode) {
    let role = msg["role"]?.string ?? "player"
    guard let id = msg["member"]?.string else { return error(link, "bad-member", re: "join", id: nil) }
    // revision 2 only: a join from a build before it (no `rev: 2`) is told to update
    let rev = msg["rev"]?.int ?? 0
    if refusesUpdate || !(rev == 2 || rev == 3) {
      return link.push(
        .object([
          ("t", .string("error")), ("code", .string("update")), ("message", .string("update")),
          ("re", .string("join")), ("rev", .int(2)),
        ]))
    }
    if refuseKeys { return error(link, "bad-key", re: "join", id: nil) }
    if refusesElsewhere, role == "player" { return error(link, "elsewhere", re: "join", id: nil) }
    if let faded, rev >= 3 {
      return link.push(
        .object([
          ("t", .string("error")), ("code", .string("faded")), ("message", .string("This pitch is closed.")),
          ("re", .string("join")),
          ("pitch", .object([("name", .string(faded.name)), ("scene", .string(faded.scene))])),
        ]))
    }
    if wantsCards, let why = msg["card"]?.string.map(cardRefusal) ?? "card" {
      return link.push(.object([
        ("t", .string("error")), ("code", .string("variant")), ("why", .string(why)), ("message", .string(why)), ("re", .string("join")),
      ]))
    }
    if kicked.contains(id) {
      return link.push(.object([("t", .string("error")), ("code", .string("replaced")), ("message", .string("replaced")), ("re", .string("join")), ("why", .string("kicked"))]))
    }
    // (server 71) the display that made a Quick Pitch opens it, with nobody on it
    let opens = quick && msg["create"]?.bool == true
    if fresh && role == "observer" && !opens { return error(link, "no-pitch", re: "join", id: nil) }
    // revision 2 (section 3a): a member with a key is joined only with it
    if let want = members[id]?.key ?? retired[id], msg["key"]?.string != want {
      return error(link, "bad-key", re: "join", id: nil)
    }
    if let m = members[id], m.role != role { return error(link, "bad-role", re: "join", id: nil) }
    // the PIN (section 4c): a join that would make a new member carries it; a member
    // already on the pitch is never asked
    if members[id] == nil, pinSwitch, let want = pin {
      if rev < 3 {
        return link.push(
          .object([
            ("t", .string("error")), ("code", .string("update")), ("message", .string("update")),
            ("re", .string("join")), ("rev", .int(3)),
          ]))
      }
      let hostName = host.flatMap { h in members[h]?.me.first { $0.0 == "name" }.map { $0.1 } } ?? .null
      let shown = (try? JSONNode.parse(doc))
      let pitchView = JS.object([
        ("name", shown?["pitchName"]?.string.map(JS.string) ?? .null),
        ("scene", .string(shown?["settings"]?["scene"]?.string ?? "day")), ("host", hostName),
      ])
      func refuse(_ why: String, retry: Int? = nil) {
        var f: [(String, JS)] = [
          ("t", .string("error")), ("code", .string("pin")), ("why", .string(why)), ("message", .string("pin")),
        ]
        if let retry { f.append(("retry", .int(retry))) }
        f.append(("pitch", pitchView))
        link.push(.object(f))
      }
      if now < pinWaitUntil { return refuse("wait", retry: pinWaitUntil - now) }
      guard let given = msg["pin"]?.string else { return refuse("needed") }
      guard given == want else {
        pinTries += 1
        if pinTries >= 5 {
          pinTries = 0
          pinWaitUntil = now + Self.pinWaitMs
          return refuse("wait", retry: Self.pinWaitMs)
        }
        return refuse("wrong")
      }
      pinTries = 0
    }
    if members[id] == nil {
      let last = members.values.map(\.joined).max() ?? 0
      members[id] = Member(role: role, me: [], joined: max(now, last + 1), since: now, link: nil)
      members[id]!.key = PitchClient.randomID(32)
    }
    merge(id, msg["me"])
    // every join sets the card again; a revision 2 join's `card` is never read
    var cardAnswer: JS?
    members[id]!.card = nil
    members[id]!.cardToken = nil
    if rev == 3, let token = msg["card"]?.string {
      if let why = cardRefusal(token) {
        cardAnswer = .object([("taken", .bool(false)), ("why", .string(why)), ("message", .string(why))])
      } else {
        let parts = token.split(separator: ".").map(String.init)
        members[id]!.card = .object([
          ("name", .string(parts.count > 1 ? parts[1] : "")), ("king", .string(parts.count > 2 ? parts[2] : "day")),
          ("country", .string(parts.count > 3 ? parts[3] : "")), ("signedIn", .bool(true)),
        ])
        members[id]!.cardToken = token
        cardAnswer = .object([("taken", .bool(true))])
      }
    }
    members[id]!.any = rev == 3 && msg["variant"]?.string == "any"
    link.rev = rev
    link.emotes = rev == 3 && msg["emotes"]?.int == 1
    link.moves = rev == 3 && msg["moves"]?.int == 1
    let old = members[id]!.link
    members[id]!.link = link
    members[id]!.since = now
    link.member = id
    fresh = false
    succeed()
    let (s, ts) = stamp()
    broadcast(.object([("t", .string("member")), ("member", view(id, members[id]!)), ("host", host.map(JS.string) ?? .null), ("s", .int(s)), ("ts", .int(ts))]), except: link)
    if let old, old !== link {
      old.member = nil
      old.push(.object([("t", .string("error")), ("code", .string("replaced")), ("message", .string("replaced"))]))
      old.close()
    }
    var f: [(String, JS)] = [
      ("t", .string("joined")), ("pitch", .string(code)), ("you", .string(id)), ("role", .string(role)),
      ("host", host.map(JS.string) ?? .null), ("s", .int(s)), ("ts", .int(ts)), ("members", membersJS),
      ("limits", .object([("docBytes", .int(65_536)), ("resumeMax", .int(resumeMax))])),
      ("v", .int(v)), ("by", by.map(JS.string) ?? .null),
    ]
    if !(msg["v"]?.int == v && v > 0) { f.append(("doc", .raw(doc))) }
    f.append(("match", matchView(n: msg["n"]?.int, seq: msg["seq"]?.int)))
    f += [("rev", .int(rev)), ("key", .string(members[id]!.key!))]
    if rev >= 3, pin != nil { f.append(("pin", .bool(true))) }
    if let cardAnswer { f.append(("card", cardAnswer)) }
    pushWhole(link, .object(f))
  }

  /// An emote (section 5): refused in the protocol's order, else relayed, unstamped, to
  /// every other connection that asked for them; the sender gets no echo.
  private func emote(_ link: Link, _ who: String, _ msg: JSONNode) {
    guard link.rev == 3, let id = msg["id"]?.string, EmoteCatalog.isId(id) else {
      return error(link, "bad-message", re: "emote", id: nil)
    }
    guard emoteIds.contains(id) else { return error(link, "unknown-emote", re: "emote", id: nil) }
    guard let token = members[who]?.cardToken else { return error(link, "no-card", re: "emote", id: nil) }
    guard Self.freeEight.contains(id) || emoteOwns(token, id) else {
      return error(link, "not-owned", re: "emote", id: nil)
    }
    let at = emoteClock()
    if let last = link.lastEmote, at - last < Self.emoteMs { return error(link, "rate", re: "emote", id: nil) }
    link.lastEmote = at
    let frame = JS.object([("t", .string("emote")), ("m", .string(who)), ("id", .string(id))])
    for l in joinedLinks(except: link) where l.emotes { l.push(frame) }
  }

  /// One lane's action of a race (section 5b): in its own order, from whoever has the lane,
  /// or from the host for a computer's and for somebody who has gone.
  private func laneAct(_ link: Link, _ who: String, _ msg: JSONNode) {
    guard let id = msg["id"]?.string, let lane = msg["lane"]?.string, let k = msg["k"]?.int, let a = msg["a"], var M = match
    else { return error(link, "bad-message", re: "act", id: msg["id"]) }
    // stored already: said to be so again, whoever sends it
    if let r = M.acts.first(where: { $0.id == id }) {
      return link.push(.object([
        ("t", .string("ok")), ("re", .string("act")), ("id", .string(id)), ("n", .int(M.n)), ("seq", .int(r.seq)),
        ("s", .int(r.s)), ("ts", .int(r.ts)), ("dup", .bool(true)),
      ]))
    }
    let racer = (try? JSONNode.parse(M.meta))?["players"]?[lane]?.items.first
    let mine = racer?["id"]?.string == who
    let hosts = who == host && (racer?["cpu"]?.bool == true || a["act"]?.string == "leave")
    let last = M.acts.filter { (try? JSONNode.parse($0.a))?["lane"]?.string == lane }.count
    guard mine || hosts, k == last + 1, !M.over else {
      return link.push(.object([
        ("t", .string("refused")), ("id", .string(id)), ("n", .int(M.n)), ("why", .string(k == last + 1 ? "sender" : "lane")),
      ]))
    }
    let (s, ts) = stamp()
    let r = Act(id: id, m: who, seq: M.seq + 1, a: a.raw, h: "", s: s, ts: ts, over: false, c: nil, k: k)
    M.acts.append(r)
    M.seq += 1
    match = M
    broadcast(relay(M.n, r), except: link)
    link.push(.object([("t", .string("ok")), ("re", .string("act")), ("id", .string(id)), ("n", .int(M.n)), ("seq", .int(r.seq)), ("s", .int(s)), ("ts", .int(ts))]))
  }

  /// The end of a race every lane is done in (section 5b): a racer's to say, or the host's.
  private func laneEnd(_ link: Link, _ who: String, _ msg: JSONNode) {
    guard let id = msg["id"]?.string, let n = msg["n"]?.int, let seq = msg["seq"]?.int, let h = msg["h"]?.string,
      let snap = msg["snap"]?.string, var M = match else { return error(link, "bad-message", re: "end", id: msg["id"]) }
    let again = M.over && n == M.n && seq == M.seq && h == M.h
    let races = (try? JSONNode.parse(M.meta))?["players"].map { players in
      "ABCDEFGH".contains { players[String($0)]?.items.contains { $0["id"]?.string == who } == true }
    } == true
    let why = again ? nil : n != M.n ? "match" : M.over ? "over" : !races && who != host ? "sender" : seq != M.seq ? "seq" : nil
    var answer: [(String, JS)] = [("t", .string(why == nil ? "ok" : "refused")), ("re", .string("end")), ("id", .string(id)), ("n", .int(n)), ("seq", .int(seq))]
    if let why { return link.push(.object(answer + [("why", .string(why))])) }
    if again { return link.push(.object(answer + [("dup", .bool(true))])) }
    M.h = h
    M.snap = snap
    M.over = true
    match = M
    let (s, ts) = stamp()
    answer += [("s", .int(s)), ("ts", .int(ts))]
    broadcast(
      .object([("t", .string("end")), ("m", .string(who)), ("n", .int(n)), ("seq", .int(seq)), ("h", .string(h)), ("s", .int(s)), ("ts", .int(ts))]),
      except: link)
    link.push(.object(answer))
  }

  private func act(_ link: Link, _ who: String, _ msg: JSONNode) {
    if match?.game != nil, msg["n"]?.int == match?.n { return servedAct(link, who, msg) }
    if msg["lane"] != nil { return laneAct(link, who, msg) }
    guard let id = msg["id"]?.string, let n = msg["n"]?.int, let seq = msg["seq"]?.int, let a = msg["a"],
      let h = msg["h"]?.string, let snap = msg["snap"]?.string
    else { return error(link, "bad-message", re: "act", id: msg["id"]) }
    if let M = match, n == M.n, let r = M.acts.first(where: { $0.id == id }) {
      return link.push(
        .object([
          ("t", .string("ok")), ("re", .string("act")), ("id", .string(id)), ("n", .int(M.n)), ("seq", .int(r.seq)),
          ("s", .int(r.s)), ("ts", .int(r.ts)), ("dup", .bool(true)),
        ]))
    }
    // every client (section 3a): only the match's players and the host act, when the
    // document's header names the players
    let players = (try? JSONNode.parse(doc))?["match"]?["players"]
    let plays = ["A", "B"].contains { players?[$0]?.items.contains { $0["id"]?.string == who } == true }
    let sender = players?.kind == .object && !plays && who != host
    let why: String? =
      refuseNext ?? (match == nil ? "no-match" : n != match!.n ? "match" : match!.over ? "over" : sender ? "sender" : seq != match!.seq + 1 ? "seq" : nil)
    refuseNext = nil
    if let why {
      let head: JS = match.map { .object([("n", .int($0.n)), ("seq", .int($0.seq)), ("h", .string($0.h)), ("over", .bool($0.over))]) } ?? .null
      return link.push(
        .object([("t", .string("refused")), ("id", .string(id)), ("n", .int(n)), ("seq", .int(seq)), ("why", .string(why)), ("head", head)]))
    }
    // a claim goes to everybody as the absent player's own
    let absent = msg["claim"]?.bool == true
      ? ["A", "B"].compactMap { players?[$0]?.items.first?["id"]?.string }.first { $0 != who } : nil
    let r = store(from: absent ?? who, id: id, seq: seq, a: a.raw, h: h, snap: snap, over: msg["over"]?.bool == true, c: msg["c"]?.string, except: link)
    link.push(.object([("t", .string("ok")), ("re", .string("act")), ("id", .string(id)), ("n", .int(match!.n)), ("seq", .int(seq)), ("s", .int(r.s)), ("ts", .int(r.ts))]))
  }

  /// An action stored and relayed to everyone but `except` (nil: a peer the test plays).
  @discardableResult func store(
    from who: String, id: String, seq: Int, a: JSONText, h: String, snap: String, over: Bool, c: String? = nil,
    except: Link? = nil
  ) -> Act {
    let (s, ts) = stamp()
    let r = Act(id: id, m: who, seq: seq, a: a, h: h, s: s, ts: ts, over: over, c: c)
    match!.acts.append(r)
    match!.seq = seq
    match!.h = h
    match!.snap = snap
    if over { match!.over = true }
    broadcast(relay(match!.n, r), except: except)
    return r
  }

  /// Another member STARTs the next match (as host): everyone gets `start`.
  func startAs(_ who: String, meta: JSONText, h: String, snap: String) {
    let n = (match?.n ?? 0) + 1
    v += 1
    by = who
    match = Match(n: n, meta: meta, h0: h, at: now, h: h, snap: snap, start: snap, hosts: [who])
    let (s, ts) = stamp()
    broadcast(
      .object([
        ("t", .string("start")), ("m", .string(who)), ("v", .int(v)), ("by", .string(who)), ("doc", .raw(doc)),
        ("n", .int(n)), ("h", .string(h)), ("snap", .string(snap)), ("meta", .raw(meta)), ("s", .int(s)), ("ts", .int(ts)),
      ]))
  }

  /// The client closed this socket, or it dropped: the member is kept, marked away.
  func gone(_ link: Link) {
    guard let id = link.member, members[id]?.link === link else { return }
    members[id]!.link = nil
    members[id]!.since = now
    let (s, ts) = stamp()
    broadcast(.object([("t", .string("member")), ("member", view(id, members[id]!)), ("host", host.map(JS.string) ?? .null), ("s", .int(s)), ("ts", .int(ts))]))
  }

  // MARK: A match the pitch plays (the web's core.ts, section 5c)

  /// Real time passes on a pitch that plays a match: races and counts are by its clock.
  private func run() {
    guard !still, match?.game != nil, match?.over == false else { return wall = nil }
    let at = ProcessInfo.processInfo.systemUptime
    if let wall { now += Int(((at - wall) * 1000).rounded()) }
    wall = at
  }

  private func begin(_ msg: JSONNode) -> Bool {
    guard let M = match, let game = try? ServerGame(snap: M.snap, at: M.at, now: now, first: true) else { return false }
    match!.game = game
    for (side, list) in msg["meta"]?["players"]?.members ?? [] {
      match!.seats[side] = list.items.filter { $0["cpu"]?.bool != true }.compactMap { $0["id"]?.string }
    }
    if game.race { match!.lanes = msg["lanes"]?.raw ?? JSONText("{}") }
    match!.togo = togo(game, ready: now)
    playing?.cancel()
    playing = Task { [weak self] in
      while !Task.isCancelled, let self, self.match?.game === game, !game.over {
        self.serveDue()
        try? await Task.sleep(for: .milliseconds(4))
      }
    }
    return true
  }

  private func togo(_ game: ServerGame, ready: Int) -> Togo? {
    guard let t = try? game.togo() else { return nil }
    return Togo(round: t.round, sides: t.owe, count: t.count, ready: ready)
  }
  private func view(_ togo: Togo) -> [(String, JS)] {
    [("round", .int(togo.round)), ("at", togo.at.map(JS.int) ?? .null), ("held", .array(togo.held.map { .string($0.side) }))]
  }
  private func tellTogo() {
    guard let M = match, let togo = M.togo else { return }
    let (s, ts) = stamp()
    broadcast(.object([("t", .string("togo")), ("n", .int(M.n))] + view(togo) + [("s", .int(s)), ("ts", .int(ts))]))
  }
  /// When the last of these went, or nil while one of them is here.
  private func away(_ ids: [String]) -> Int? {
    guard !ids.contains(where: { members[$0]?.link != nil }) else { return nil }
    return ids.compactMap { members[$0]?.since }.max() ?? match?.at
  }

  /// All that is due by itself.
  func serveDue() {
    run()
    guard let M = match, let game = M.game, !M.over else { return }
    if let togo = M.togo { return count(M, game, togo) }
    if game.race {
      for (lane, ids) in M.seats where !ids.isEmpty {
        guard let since = away(ids), now >= max(M.at, since) + awayMs else { continue }
        match!.seats[lane] = []
        if let out = try? game.gone(lane, now: now) { commit(game, out) }
      }
    }
    if !botsThrow, !game.race { return }
    if let out = try? game.serve(now) { commit(game, out) }
  }

  /// The bot whose turn it is throws.
  func botThrows() {
    guard let game = match?.game else { return }
    now += 10_000
    if let out = try? game.serve(now) { commit(game, out) }
  }

  func givesUp(_ side: String) {
    guard let game = match?.game else { return }
    if let out = try? game.giveUp(side, now) { commit(game, out) }
  }

  /// The count of a throw to go: once every side is here, and not for longer than
  /// `awayMs` for one that is not. Whoever sends nothing misses.
  private func count(_ M: Match, _ game: ServerGame, _ togo: Togo) {
    func has(_ side: String) -> Bool { match?.togo?.held.contains { $0.side == side } == true }
    let last = togo.sides.filter { !has($0) }.compactMap { away(M.seats[$0] ?? []) }.max()
    let waits = last.map { now < $0 + awayMs } == true
    if let at = togo.at {
      if now < at, waits {
        match!.togo!.at = nil
        tellTogo()
      } else if now >= at + 8000 {
        for side in togo.sides where !has(side) {
          let m = M.hosts.last!
          let a = JS.object([("type", .string("togoMiss")), ("side", .string(side)), ("round", .int(togo.round))])
          guard let node = try? JSONNode.parse(a.ascii),
            (try? game.act(node, from: m, host: m, players: nil, now: now))?.ok == true else { continue }
          hold(game, id: "srv-\(M.n)-togo-\(togo.round)-\(side)", m: m, a: node.raw, side: side, srv: true)
        }
      }
    } else if !waits {
      match!.togo!.at = max(now, togo.ready) + togo.count
      tellTogo()
    }
  }

  private func hold(_ game: ServerGame, id: String, m: String, a: JSONText, side: String, srv: Bool = false) {
    match!.togo!.held.append((id, m, a, side, (try? game.engine.hash()) ?? "", srv))
    if match!.togo!.held.count < match!.togo!.sides.count { tellTogo() } else { commit(game, []) }
  }

  /// What was just played, into the log and out to everyone, held batons first.
  @discardableResult private func commit(
    _ game: ServerGame, _ more: [ServerGame.Played], by: (id: String, m: String, link: Link)? = nil,
    c: String? = nil
  ) -> Act? {
    guard let M = match else { return nil }
    let on = M.togo != nil && (try? game.togo())?.round == M.togo?.round
    let held = on ? [] : M.togo?.held ?? []
    let played = held.map { ServerGame.Played(a: $0.a) } + more
    guard !played.isEmpty else { return nil }
    if on, !M.togo!.held.isEmpty { try? game.rewind(M.snap, more.map(\.a)) }
    guard let head = try? game.engine.snapshotWithHash() else { return nil }
    var last: Act?
    for (i, p) in played.enumerated() {
      let end = i == played.count - 1
      let kept = i < held.count ? held[i] : nil
      let mine = kept == nil && end ? by : nil
      let seq = match!.seq + 1
      let (s, ts) = stamp()
      var r = Act(
        id: kept?.id ?? mine?.id ?? "srv-\(M.n)-\(seq)", m: kept?.m ?? mine?.m ?? M.hosts.last!, seq: seq, a: p.a,
        h: kept?.h ?? head.hash, s: s, ts: ts, over: end && game.over, c: mine == nil ? nil : c)
      if let lane = p.lane {
        r.lane = lane
        r.k = match!.acts.filter { $0.lane == lane }.count + 1
        r.told = p.told
        r.hashed = r.over
      }
      r.srv = kept?.srv ?? (mine == nil)
      match!.acts.append(r)
      match!.seq = seq
      broadcast(relay(M.n, r), except: game.race ? nil : mine?.link)
      last = r
    }
    match!.h = head.hash
    match!.snap = head.snap
    match!.over = game.over
    if on {
      for i in match!.togo!.held.indices {
        try? game.again(match!.togo!.held[i].a)
        match!.togo!.held[i].h = (try? game.engine.hash()) ?? ""
      }
    } else {
      match!.togo = game.over ? nil : togo(game, ready: now)
    }
    return last
  }

  private func servedAct(_ link: Link, _ who: String, _ msg: JSONNode) {
    run()
    guard let M = match, let game = M.game, let id = msg["id"]?.string, let a = msg["a"], !id.hasPrefix("srv-")
    else { return error(link, "bad-message", re: "act", id: msg["id"]) }
    func done(_ r: Act, _ more: [(String, JS)]) {
      var f: [(String, JS)] = [
        ("t", .string("ok")), ("re", .string("act")), ("id", .string(id)), ("n", .int(M.n)), ("seq", .int(r.seq)),
      ]
      if r.hashed { f.append(("h", .string(r.h))) }
      if let lane = r.lane, let k = r.k { f += [("lane", .string(lane)), ("k", .int(k))] }
      link.push(.object(f + more))
    }
    let holds: [(String, JS)] = [
      ("t", .string("ok")), ("re", .string("act")), ("id", .string(id)), ("n", .int(M.n)), ("held", .bool(true)),
    ]
    if let r = M.acts.first(where: { $0.id == id }) {
      return done(r, [("s", .int(r.s)), ("ts", .int(r.ts)), ("dup", .bool(true))])
    }
    if M.togo?.held.contains(where: { $0.id == id }) == true {
      return link.push(.object(holds + [("dup", .bool(true))]))
    }
    func refuse(_ why: String, _ more: [(String, JS)] = []) {
      var f: [(String, JS)] = [("t", .string("refused")), ("id", .string(id)), ("n", .int(M.n))]
      if let seq = msg["seq"]?.int { f.append(("seq", .int(seq))) }
      let head = JS.object([("n", .int(M.n)), ("seq", .int(M.seq)), ("h", .string(M.h)), ("over", .bool(M.over))])
      link.push(.object(f + [("why", .string(why)), ("head", head)] + more))
    }
    let type = a["type"]?.string ?? ""
    let toGo = type.hasPrefix("togo")
    let anywhere = game.race || toGo || type == "resign"
    let plays = M.seats.values.contains { $0.contains(who) }
    let why = refuseNext ?? (M.over ? "over" : !plays && who != host ? "sender"
      : !anywhere && msg["seq"]?.int != M.seq + 1 ? "seq" : nil)
    refuseNext = nil
    if let why { return refuse(why) }
    var from = who
    if msg["claim"]?.bool == true, let gone = M.seats.first(where: { !$0.value.contains(who) })?.value.first { from = gone }
    let side = toGo ? a["side"]?.string : (try? game.need())?["side"]?.string
    let stands = who == host && side.map { away(M.seats[$0] ?? []) != nil } == true
    let players = (try? JSONNode.parse(doc))?["match"]?["players"]
    guard let answer = try? game.act(a, from: from, host: stands ? who : nil, players: players, now: now)
    else { return refuse("engine") }
    if answer.ok, toGo, M.togo != nil {
      hold(game, id: id, m: from, a: a.raw, side: side ?? "")
      if let r = match!.acts.first(where: { $0.id == id }) { return done(r, [("s", .int(r.s)), ("ts", .int(r.ts))]) }
      return link.push(.object(holds))
    }
    let r = commit(game, answer.acts, by: answer.ok ? (id, from, link) : nil, c: msg["c"]?.string)
    guard answer.ok, let r else {
      var more: [(String, JS)] = answer.why.map { [("because", .string($0))] } ?? []
      if let lane = answer.lane, let state = answer.state { more += [("lane", .string(lane)), ("state", .raw(state))] }
      return refuse(answer.refused ?? "engine", more)
    }
    done(r, game.race ? [] : [("s", .int(r.s)), ("ts", .int(r.ts))])
  }
}

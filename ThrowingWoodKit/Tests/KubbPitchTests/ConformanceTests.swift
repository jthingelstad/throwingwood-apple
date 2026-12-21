import Foundation
import Testing

@testable import KubbPitch

/// The pitch protocol's conformance fixtures (the web's backend/pitch-server/conformance/,
/// vendored by scripts/vendor-pitch-conformance.sh): wire exchanges recorded from the real
/// pitch server. Each scenario is replayed through `PitchClient` as the client it names
/// (`you`): the pitch's frames are fed to it in order, every frame it sends is held to the
/// recorded one on the fields the fixture lists, and its state at the end to `expect`.
/// The test stands in for what the fixtures mark `app` (the player: start, act, a lobby
/// write) and `game` (`PitchController`: the resync after a refusal, the cursor a join
/// resumes from); what they mark `client` the client must send on its own.
@Suite(.tags(.everyChange)) @MainActor struct ConformanceTests {
  nonisolated static let folder = Bundle.module.url(forResource: "Fixtures/conformance", withExtension: nil)!
  nonisolated static let names: [String] = {
    let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    return files.filter { $0.hasSuffix(".json") && $0 != "pin.json" }.map { String($0.dropLast(5)) }.sorted()
  }()

  /// Scenarios this client does not pass yet, each a parity finding with its reason. A
  /// known gap fails the test once it passes, so the list stays true.
  nonisolated static let knownGaps: [String: String] = [:]

  @Test func everyScenarioIsVendored() {
    #expect(Self.names.count >= 14)
    let pin = try? JSONNode.parse(String(contentsOf: Self.folder.appendingPathComponent("pin.json"), encoding: .utf8))
    for name in Self.names { #expect(pin?["files"]?["\(name).json"]?.string != nil, "\(name) is not pinned") }
  }

  @Test(arguments: names) func replays(_ name: String) async throws {
    let text = try String(contentsOf: Self.folder.appendingPathComponent("\(name).json"), encoding: .utf8)
    let replay = try Replay(try JSONNode.parse(text))
    let problems = await replay.run()
    if let gap = Self.knownGaps[name] {
      withKnownIssue(Comment(rawValue: gap)) { #expect(problems.isEmpty, "\(problems)") }
    } else {
      #expect(problems.isEmpty, "\(name): \(problems.joined(separator: "; "))")
    }
  }
}

/// One socket of the replay: frames the script delivers in, frames the client sends out.
@MainActor final class ScriptLink: PitchTransport {
  weak var replay: Replay?
  var pending: CheckedContinuation<String, Error>?
  var buffer: [Result<String, Error>] = []
  var closed = false
  /// The client has taken every frame delivered so far and waits for the next, or has
  /// closed this socket (what comes after is never read).
  var drained: Bool { closed || (buffer.isEmpty && pending != nil) }

  func send(_ text: String) async throws {
    if closed { throw PitchError("closed") }
    replay?.clientSent(text, on: self)
  }
  func receive() async throws -> String {
    if !buffer.isEmpty { return try buffer.removeFirst().get() }
    if closed { throw PitchError("closed") }
    return try await withCheckedThrowingContinuation { pending = $0 }
  }
  func deliver(_ value: Result<String, Error>) {
    if let p = pending {
      pending = nil
      p.resume(with: value)
    } else {
      buffer.append(value)
    }
  }
  func close() {
    closed = true
    if pending != nil { deliver(.failure(PitchError("closed"))) }
  }
}

@MainActor final class Replay {
  let name: String
  let expect: JSONNode
  /// `you`'s frames, in order: the only ones this client sees or sends.
  let frames: [JSONNode]
  let pitch: PitchClient
  let firstMember: String
  var i = 0
  var links: [ScriptLink] = []
  var problems: [String] = []
  /// Fixture strings mapped to this client's own: a write's `id`, a member id it chose.
  var own: [String: String] = [:]
  var driving = false
  var resyncs = 0
  var cursor: (n: Int, seq: Int)?
  var head: (n: Int, seq: Int, h: String)?
  var refused: (id: String, why: String)?
  var write: (landed: Bool, error: String?)?
  var readyError: PitchError?
  var actHashes: [String: String] = [:]
  /// The player's calls still waiting for their answer (a start, a lobby write).
  var driven = 0
  /// The client's time: the replay moves it on a few ms each look, so a reconnect's
  /// backoff fires when the script expects one, and nothing waits on the host's load.
  let clock = ManualClock()

  init(_ scenario: JSONNode) throws {
    name = scenario["name"]?.string ?? "?"
    let none = try JSONNode.parse("{}")
    expect = scenario["expect"] ?? none
    let you = scenario["you"]?.string ?? ""
    frames = (scenario["frames"]?.items ?? []).filter { $0["conn"]?.string == you }
    let join = frames.first { $0["frame"]?["t"]?.string == "join" }?["frame"]
    firstMember = join?["member"]?.string ?? ""
    let observing = join?["role"]?.string == "observer"
    // the member this device kept for the pitch, and its key when it holds one
    let kept = ObserverPitchIdentities()
    kept.save(
      pitch: scenario["pitch"]?.string ?? "", observing: observing,
      PitchIdentity(member: firstMember, key: join?["key"]?.string))
    weak var weakSelf: Replay?
    let factory: PitchClient.Factory = { _ in weakSelf?.newLink() ?? ScriptLink() }
    pitch = try PitchClient(
      url: URL(string: "ws://127.0.0.1:1")!, pitch: scenario["pitch"]?.string ?? "", appVersion: "0.0-test",
      store: MemoryID(nil), observing: observing, timing: fastTiming(), identities: kept, clock: clock,
      factory: factory)
    weakSelf = self
    pitch.speaksCards = join?["rev"]?.int == 3
    pitch.cursor = { [weak self] in self?.cursor }
    pitch.observe { [weak self] event in self?.saw(event) }
  }

  func newLink() -> ScriptLink {
    let link = ScriptLink()
    link.replay = self
    links.append(link)
    return link
  }
  var current: ScriptLink? { links.last }

  /// Plays the scenario; what did not match, in words.
  func run() async -> [String] {
    pump()
    pitch.connect()
    Task { [pitch] in
      do { try await pitch.ready() } catch { self.readyError = error as? PitchError }
    }
    // Beside the other suites the main actor can be held for many seconds, so the
    // replay fails only when it stops moving: no frame in 60 seconds.
    var at = (i, Date())
    while !(i >= frames.count && (current?.drained ?? true) && !driving && driven == 0) {
      if i != at.0 { at = (i, Date()) }
      if Date().timeIntervalSince(at.1) > 60 { break }
      await clock.run(.milliseconds(5), step: .milliseconds(5))
    }
    if !(i >= frames.count && (current?.drained ?? true) && !driving && driven == 0) {
      let next = i < frames.count ? frames[i].raw.text : "the end"
      problems.append("stopped at frame \(i) of \(frames.count): waiting for \(next.prefix(160))")
    }
    // a client that ended must stay ended; one that should reconnect may (a second on,
    // well past every retry wait, retryMax)
    await clock.run(.seconds(1), step: .milliseconds(50))
    check()
    pitch.close()
    return problems
  }

  private func waitFor(_ test: () -> Bool, seconds: Double = 5) async -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
      if test() { return true }
      await clock.run(.milliseconds(5), step: .milliseconds(5))
    }
    return test()
  }

  /// Delivers the pitch's frames up to the next one the client sends.
  func pump() {
    while i < frames.count {
      let f = frames[i]
      if f["event"]?.string == "drop" {
        i += 1
        lookAhead()
        current?.deliver(.failure(PitchError("dropped")))
        return
      }
      if f["dir"]?.string == "server->client" {
        i += 1
        if f["lost"]?.bool == true { continue }
        if let close = f["close"] {
          let ended = WebSocketTransport.closeError(code: close["code"]?.int ?? 1000, reason: close["reason"]?.string)
          current?.deliver(.failure(ended ?? PitchError("closed")))
          continue
        }
        if let frame = f["frame"] { current?.deliver(.success(mine(frame.raw.text))) }
        continue
      }
      lookAhead()
      // the client's own frame: wait for it, or stand in for the player or the game layer
      if f["cause"]?.string != "client", !driving, let frame = f["frame"] {
        driving = true
        Task { [weak self] in
          guard let self else { return }
          // the client takes in what it was sent before the player acts on it
          _ = await self.waitFor({ self.current?.drained ?? true }, seconds: 60)
          self.drive(frame)
        }
      }
      return
    }
  }

  /// The cursor the game layer would hold for the next join (PROTOCOL.md section 7).
  private func lookAhead() {
    guard let next = frames[i...].first(where: { $0["dir"]?.string == "client->server" })?["frame"],
      next["t"]?.string == "join"
    else { return }
    if let n = next["n"]?.int, let seq = next["seq"]?.int { cursor = (n, seq) } else { cursor = nil }
  }

  private func mine(_ text: String) -> String {
    var text = text
    for (theirs, ours) in own { text = text.replacingOccurrences(of: "\"\(theirs)\"", with: "\"\(ours)\"") }
    return text
  }

  /// The player's or the game layer's frame, made through the client's own calls.
  private func drive(_ f: JSONNode) {
    let s = { (k: String) in f[k]?.string ?? f[k].map { $0.raw.text } ?? "" }
    switch f["t"]?.string {
    case "start":
      driven += 1
      Task {
        defer { driven -= 1 }
        _ = try? await pitch.start(
          base: f["base"]?.int ?? 0, doc: f["doc"]!.raw, n: f["n"]?.int ?? 0, h: s("h"), snap: s("snap"),
          meta: f["meta"]!.raw)
      }
    case "act":
      actHashes[s("id")] = s("h")
      pitch.act(
        id: s("id"), n: f["n"]?.int ?? 0, seq: f["seq"]?.int ?? 0, a: f["a"]!.raw, h: s("h"), snap: s("snap"),
        over: f["over"]?.bool == true)
    case "set":
      let doc = f["doc"]!.raw
      driven += 1
      Task {
        defer { driven -= 1 }
        do {
          _ = try await pitch.update(retries: 0) { _ in doc }
          write = (true, nil)
        } catch let e as PitchError {
          write = (false, e.code)
        } catch {
          write = (false, "\(error)")
        }
      }
    case "me": pitch.setMe((f["me"]?.members ?? []).map { ($0.key, .raw($0.value.raw)) })
    case "kick": pitch.kick(s("member"))
    case "resync": pitch.resync()
    default: problems.append("no way to make a \(s("t")) frame")
    }
  }

  func clientSent(_ text: String, on link: ScriptLink) {
    guard text != "ping" else { return }
    guard link === current, let got = try? JSONNode.parse(text) else {
      problems.append("sent on an old socket: \(text.prefix(120))")
      return
    }
    if got["t"]?.string == "resync" { resyncs += 1 }
    guard i < frames.count, frames[i]["dir"]?.string == "client->server", let want = frames[i]["frame"] else {
      problems.append("sent a frame the pitch never got: \(text.prefix(160))")
      return
    }
    for field in frames[i]["check"]?.items.compactMap(\.string) ?? [] {
      let w = want[field]
      let g = got[field]
      if let w, let g, same(w, g) { continue }
      if w == nil && g == nil { continue }
      problems.append(
        "frame \(i) (\(want["t"]?.string ?? "?")): `\(field)` is \(g?.raw.text ?? "missing"), the pitch got \(w?.raw.text ?? "missing")")
    }
    // the client's own names for what the fixture's client named otherwise
    for field in ["id", "member"] {
      if let w = want[field]?.string, let g = got[field]?.string, w != g { own[w] = g }
    }
    i += 1
    driving = false
    pump()
  }

  func saw(_ event: PitchClient.Event) {
    switch event {
    case .state:
      if let m = pitch.lastJoin?["match"], let n = m["n"]?.int, let seq = m["seq"]?.int {
        head = (n, seq, m["h"]?.string ?? "")
      }
    case .message(let msg):
      switch msg["t"]?.string {
      case "start": head = (msg["n"]?.int ?? 0, 0, msg["h"]?.string ?? "")
      case "act": head = (msg["n"]?.int ?? 0, msg["seq"]?.int ?? 0, msg["h"]?.string ?? "")
      case "ok" where msg["re"]?.string == "act" && msg["dup"]?.bool != true:
        let id = msg["id"]?.string ?? ""
        head = (msg["n"]?.int ?? 0, msg["seq"]?.int ?? 0, actHashes[id] ?? "")
      case "refused": refused = (msg["id"]?.string ?? "", msg["why"]?.string ?? "")
      default: break
      }
    default: break
    }
  }

  private func check() {
    func miss(_ field: String, _ got: Any, _ want: String) { problems.append("\(field): \(got), expected \(want)") }
    let e = expect
    if let joined = e["joined"]?.bool, pitch.isJoined != joined { miss("joined", pitch.isJoined, "\(joined)") }
    if let member = e["member"]?.string {
      let kept = pitch.you == firstMember
      if (member == "kept") != kept { miss("member", pitch.you, member) }
    }
    if e["keyKept"]?.bool == true, pitch.memberKey == nil { miss("keyKept", "no key", "the joined key") }
    if let host = e["host"]?.string, pitch.host != (own[host] ?? host) { miss("host", pitch.host ?? "nil", host) }
    if let s = e["s"]?.int, pitch.s != s { miss("s", pitch.s, "\(s)") }
    if let h = e["head"] {
      let want = (h["n"]?.int ?? -1, h["seq"]?.int ?? -1, h["h"]?.string ?? "")
      if head == nil || head! != want { miss("head", head.map { "\($0)" } ?? "none", "\(want)") }
    }
    if let outbox = e["outbox"] {
      let want = outbox.items.compactMap(\.string)
      if pitch.outbox.map(\.id) != want { miss("outbox", pitch.outbox.map(\.id), "\(want)") }
    }
    if let r = e["refused"] {
      let want = (r["id"]?.string ?? "", r["why"]?.string ?? "")
      if refused == nil || refused! != want { miss("refused", refused.map { "\($0)" } ?? "none", "\(want)") }
    }
    if let n = e["resyncs"]?.int, resyncs != n { miss("resyncs", resyncs, "\(n)") }
    // the throw level the pitch kept for this member (server 40: locked while its match runs)
    if let kept = e["throw"]?["kept"]?.string {
      let mine = pitch.members.first { $0["id"]?.string == pitch.you }?["me"]?["throw"]?.string
      if mine != kept { miss("throw", mine ?? "none", kept) }
    }
    if let l = e["log"] {
      let log = pitch.lastLog
      let hosts = l["hosts"]?.items.compactMap(\.string) ?? []
      if log?.n != l["n"]?.int || log?.acts.count != l["acts"]?.int || log?.hosts != hosts {
        miss("log", log.map { "n \($0.n), \($0.acts.count) acts, hosts \($0.hosts)" } ?? "none", l.raw.text)
      }
    }
    if let w = e["write"] {
      let landed = w["landed"]?.bool ?? false
      if write == nil || write!.landed != landed || write!.error != w["error"]?.string {
        miss("write", write.map { "\($0)" } ?? "no answer", w.raw.text)
      }
    }
    if let final = e["final"]?.string {
      let code: String? =
        pitch.needsUpdate ? "update" : pitch.status == .replaced ? "replaced" : pitch.finalError?.code ?? readyError?.code
      if code != final { miss("final", code ?? "none", final) }
      if e["why"]?.string == "kicked", !pitch.kicked { miss("why", "not kicked", "kicked") }
    }
    if e["reconnects"]?.bool == false {
      if links.count != frames.filter({ $0["event"]?.string == "drop" }).count + 1 || pitch.status == .reconnecting
        || pitch.status == .connecting
      {
        miss("reconnects", "\(links.count) sockets, \(pitch.status)", "false")
      }
    }
  }
}

/// The same JSON value, whatever the order of an object's keys.
func same(_ a: JSONNode, _ b: JSONNode) -> Bool {
  switch (a.kind, b.kind) {
  case (.object, .object):
    let am = Dictionary(a.members.map { ($0.key, $0.value) }, uniquingKeysWith: { x, _ in x })
    let bm = Dictionary(b.members.map { ($0.key, $0.value) }, uniquingKeysWith: { x, _ in x })
    return am.count == bm.count && am.allSatisfy { k, v in bm[k].map { same(v, $0) } ?? false }
  case (.array, .array):
    return a.items.count == b.items.count && zip(a.items, b.items).allSatisfy { same($0, $1) }
  case (.number, .number): return a.double == b.double
  case (.string, .string): return a.string == b.string
  case (.bool, .bool): return a.bool == b.bool
  case (.null, .null): return true
  default: return false
  }
}

import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbPitch
@testable import KubbRenderer

@MainActor private final class EndsID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

@MainActor private func soon(_ test: () -> Bool, line: Int = #line) async throws {
  for _ in 0..<5000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout at line \(line)")
}

/// How a shared game of a mode ends: given up at any moment, or a race nobody can call.
@Suite(.tags(.fullMatch)) @MainActor struct ModeEndsTests {
  private func player(_ fake: FakePitch, _ id: String, _ variant: String?) throws -> PitchController {
    let catalog = try EngineCatalog.development()
    let client = try PitchClient(
      url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
      store: EndsID(id), variant: variant, factory: fake.factory)
    if variant != nil { client.speaksCards = true; client.card = { "tw1.\(id == "Host_Member_0001" ? "Brave" : "Lucky").day." } }
    return try PitchController(pitch: client, engines: EngineShelf(appVersion: "0.0-test", catalog: catalog))
  }

  private func match(_ variant: String?, togo: Bool = true) async throws -> (PitchController, PitchController, FakePitch) {
    let fake = FakePitch()
    // the pitch server writes a mode's lobby when the pitch is made
    if let variant {
      fake.doc = JSONText(#"{"variant":"\#(variant)","settings":{"scene":"\#(PitchClient.modeScenes[variant]!)"}}"#)
      fake.v = 1
    }
    let a = try player(fake, "Host_Member_0001", variant), b = try player(fake, "Guest_Member_002", variant)
    a.connect()
    try await a.pitch.ready()
    try await a.joinTeam("A")
    if !togo { _ = try await a.reduce("setOptions", fields: [("options", .object([("togo", .string("off"))]))]) }
    b.connect()
    try await b.pitch.ready()
    try await b.joinTeam("B")
    #expect(try await a.start(seed: 4242, at: JSONText(#"{"year":2026,"month":12,"day":23,"hour":12,"min":0,"utcOffset":-360}"#)))
    try await soon { a.state == .match && b.state == .match }
    return (a, b, fake)
  }

  private func need(_ c: PitchController) throws -> JSONNode { try JSONNode.parse(c.need) }

  /// Before the throw to go is decided (Baseball), or on the other side's turn (Power).
  @Test(arguments: ["power", "baseball"]) func aModeCanBeGivenUpBeforeItsFirstTurn(_ variant: String) async throws {
    let (a, b, fake) = try await match(variant)
    defer { a.close(); b.close(); withExtendedLifetime(fake) {} }
    #expect(try need(b)["kind"]?.string == (variant == "power" ? "throw" : "togo"))
    if variant == "power" { #expect(!b.mayAct) }
    try #require(b.mayResign)
    try b.resign(at: nil)
    try await soon { a.tick(); b.tick(); return a.sequence == b.sequence && b.outstanding.isEmpty && a.sequence > 0 }
    for c in [a, b] {
      let n = try need(c)
      #expect(n["kind"]?.string == "over")
      #expect(n["winner"]?["winner"]?.string == "A")
      #expect(!c.mayResign)
    }
    #expect(throws: PitchError.self) { try b.resign(at: nil) }
  }

  /// The other player never makes their throw for first: after a week the one who waits may end it.
  @Test func aWeekWithoutTheThrowForFirst() async throws {
    let (a, b, fake) = try await match("baseball")
    defer { a.close(); b.close(); withExtendedLifetime(fake) {} }
    #expect(try need(a)["kind"]?.string == "togo")
    // A throws, sealed until B has thrown too
    let e = try EngineShelf(appVersion: "0.0-test", catalog: .development()).engine(a.engine.minor)
    _ = try e.call("restore", json: a.engine.call("snapshot"))
    _ = try e.call("setControl", json: a.control.text)
    _ = try swing(e, whole: true)
    let sealed = try JSONNode.parse(e.call("togoSeal", json: JS.object([("salt", .string(TogoSalt.fresh()))]).ascii))
    let (commit, reveal) = (try #require(sealed["action"]).raw, try #require(sealed["reveal"]).raw)
    #expect(try await a.take(commit, reveal: reveal))
    try await soon { a.tick(); b.tick(); return a.sequence == 1 && b.sequence == 1 && a.outstanding.isEmpty }
    #expect(a.recovery == nil)
    fake.claimAt = fake.now - 1
    a.pitch.resync()
    try await soon { a.tick(); return a.recovery != nil }
    let prompt = try #require(a.recovery)
    #expect(prompt == .overdue(n: 1, seq: 1, side: "B"))
    #expect(b.recovery == nil, "the pitch told only the side that waits")
    try a.recover(prompt, at: nil)
    try await soon { a.tick(); b.tick(); return a.sequence == 2 && b.sequence == 2 && a.outstanding.isEmpty }
    let sent = try #require(fake.links.flatMap { $0.sent("act") }.last)
    #expect(sent["claim"]?.bool == true)
    #expect(sent["a"]?["side"]?.string == "B" && sent["a"]?["now"]?.bool == true)
    for c in [a, b] {
      #expect(try need(c)["kind"]?.string == "over")
      #expect(try need(c)["winner"]?["winner"]?.string == "A")
    }
  }

  /// In Kubb a player may say so on the other's turn, and it waits for their own.
  @Test func inKubbItWaitsForTheTurn() async throws {
    let (a, b, fake) = try await match(nil, togo: false)
    defer { a.close(); b.close(); withExtendedLifetime(fake) {} }
    let (off, on) = a.mayAct ? (b, a) : (a, b)
    try #require(!off.mayAct && off.mayResign)
    try off.resign(at: nil)
    try await soon { on.tick(); off.tick(); return on.sequence == off.sequence && off.outstanding.isEmpty && on.sequence > 0 }
    #expect(try need(on)["kind"]?.string == "throw")
    #expect(try need(on)["resignPending"]?.string != nil)
    #expect(!off.mayResign, "asked for once")
  }

  private func race(_ json: String) throws -> RaceScore {
    try JSONDecoder().decode(RaceScore.self, from: Data(json.utf8))
  }

  private func lanes(_ a: String, _ b: String, cpu: Bool = false, how: String = "king", many: Bool = false) throws -> RaceScore {
    func lane(_ extra: String, _ cpu: Bool) -> String {
      #"{"name":"X","left":0,"batons":1,"clock":0,"known":0,"cpu":\#(cpu),"kingOpen":true\#(extra)}"#
    }
    return try race(#"{"game":"\#(many ? "many" : "kingrace")","phase":"over","how":"\#(how)","countdown":3000,"limit":300000,"kubbs":5,"lanes":{"A":\#(lane(a, false)),"B":\#(lane(b, cpu))}\#(many ? #","many":{"cracksOut":5,"pressure":0}"# : "")}"#)
  }

  @Test func onlyACloseRaceBetweenPeopleHoldsItsHeadline() throws {
    let time = #","time":41000"#, out = #","out":"king""#
    #expect(try RaceVerdict.mayBeClose(lanes(time, time)))
    #expect(try !RaceVerdict.mayBeClose(lanes(time, time, cpu: true)))
    #expect(try !RaceVerdict.mayBeClose(lanes(time, "")))
    #expect(try RaceVerdict.mayBeClose(lanes(out, out, how: "out")))
    #expect(try !RaceVerdict.mayBeClose(lanes("", out, how: "out")))
    #expect(try RaceVerdict.mayBeClose(lanes("", "", how: "time")))
    #expect(try RaceVerdict.mayBeClose(lanes(out, out, many: true)))
    #expect(RaceVerdict.stands.words() == nil)
    #expect(RaceVerdict.held.words()?.title == gameText("Checking the finish"))
    #expect(RaceVerdict.close(paid: true).words()?.detail.contains(gameText("You are both paid for playing.")) == true)
    #expect(RaceVerdict.close(paid: false).words()?.detail.contains(gameText("You are both paid for playing.")) == false)
  }

  /// The history has it as nobody's, never as a plain "Played".
  @Test func aRaceTooCloseToCallIsNobodysInTheHistory() throws {
    let row = try #require(ModeEntry(JSONNode.parse(
      #"{"variant":"speed","over":true,"at":1234,"won":null,"how":"too-close","chips":20,"checked":true}"#), variant: "speed"))
    #expect(row.tooClose && row.result == gameText("Too close to call"))
  }
}

import Foundation
import Testing

@testable import KubbPitch

/// The PIN (2.1.2, PROTOCOL.md section 4c; the web's pitch-client.js `pin-ask`,
/// `joinWithPin`, `setPin` and its finding-client test) on the in-process pitch server.
@Suite @MainActor struct PinTests {
  /// A revision 3 player named `name` (the host's name is what the refusal shows).
  private func player(_ fake: FakePitch, _ id: String, name: String) throws -> PitchClient {
    let c = try makeClient(fake.factory, store: MemoryID(id))
    c.speaksCards = true
    c.setMe([("name", .string(name))])
    return c
  }
  private func host(_ fake: FakePitch, pin: String = "4071") async throws -> PitchClient {
    let h = try player(fake, "Member_Host1", name: "Mighty Maple")
    h.connect()
    try await h.ready()
    #expect(h.setPin(pin))
    try await eventually { h.pinOn }
    return h
  }

  @Test func theHostSetsAPinAndThePitchSaysItHasOne() async throws {
    let fake = FakePitch()
    let h = try player(fake, "Member_Host1", name: "Mighty Maple")
    defer { h.close() }
    var told: [(Bool, String?)] = []
    h.observe { if case .pin(let on, let by) = $0 { told.append((on, by)) } }
    h.connect()
    try await h.ready()
    #expect(!h.pinOn)
    #expect(!h.setPin("40a1") && !h.setPin("407"), "four digits only")
    #expect(h.setPin("4071"))
    try await eventually { h.pinOn }
    let frame = try #require(fake.links.first?.sent("pin").first)
    #expect(frame["pin"]?.string == "4071")
    #expect(told.count == 1 && told[0].0 && told[0].1 == "Member_Host1")
    #expect(fake.pin == "4071")
  }

  @Test func someoneNewIsAskedNamingTheHostAndAWrongPinSaysSo() async throws {
    let fake = FakePitch()
    let h = try await host(fake)
    defer { h.close() }
    let g = try player(fake, "Member_Guest1", name: "Bold Birch")
    defer { g.close() }
    var asks: [PinAsk] = []
    g.observe { if case .pinAsk(let a) = $0 { asks.append(a) } }
    g.connect()
    try await eventually { asks.count == 1 }
    #expect(asks[0] == PinAsk(why: .needed, name: nil, scene: "day", host: "Mighty Maple"))
    #expect(!g.isJoined && g.status == .connecting, "no member made, nothing closed")
    #expect(fake.members["Member_Guest1"] == nil)
    // 1111: wrong, on the same socket
    g.joinWithPin("1111")
    try await eventually { asks.count == 2 }
    #expect(asks[1].why == .wrong && asks[1].host == "Mighty Maple")
    #expect(fake.links(of: "Member_Guest1").isEmpty && g.pinAsked?.why == .wrong)
    // 4071: in, and the pitch says it has a PIN
    g.joinWithPin("4071")
    try await g.ready()
    #expect(g.pinOn && g.pinAsked == nil)
    let joins = try #require(fake.links(of: "Member_Guest1").first).sent("join")
    #expect(joins.map { $0["pin"]?.string } == [nil, "1111", "4071"], "one socket, three joins")
    #expect(fake.links.count == 2)
  }

  @Test func aMemberAlreadyOnThePitchIsNeverAsked() async throws {
    let fake = FakePitch()
    let h = try player(fake, "Member_Host1", name: "Mighty Maple")
    defer { h.close() }
    h.connect()
    try await h.ready()
    let g = try player(fake, "Member_Guest1", name: "Bold Birch")
    defer { g.close() }
    var asked = false
    g.observe { if case .pinAsk = $0 { asked = true } }
    g.connect()
    try await g.ready()
    #expect(h.setPin("4071"))
    try await eventually { g.pinOn }
    // a drop: back in with its key, no PIN asked
    fake.links(of: "Member_Guest1").last?.drop()
    try await eventually { fake.links(of: "Member_Guest1").count == 2 && g.isJoined }
    #expect(!asked && g.pinOn)
    #expect(fake.links(of: "Member_Guest1").last?.sent("join").first?["pin"] == nil)
  }

  @Test func clearTakesThePinOffForEveryone() async throws {
    let fake = FakePitch()
    let h = try await host(fake)
    defer { h.close() }
    let g = try player(fake, "Member_Guest1", name: "Bold Birch")
    defer { g.close() }
    g.observe { if case .pinAsk = $0 { g.joinWithPin("4071") } }
    g.connect()
    try await g.ready()
    #expect(g.pinOn)
    g.setPin(nil)  // not the host: the pitch refuses it (not-host)
    try await Task.sleep(for: .milliseconds(20))
    #expect(fake.pin == "4071" && g.pinOn && g.isJoined)
    #expect(h.setPin(nil))
    try await eventually { !h.pinOn && !g.pinOn }
    #expect(fake.pin == nil)
    let cleared = try #require(fake.links.first?.sent("pin").last)
    #expect(cleared["pin"]?.isNull == true)
  }

  @Test func pastThreeJoinsOnOneSocketANewSocket() async throws {
    let fake = FakePitch()
    let h = try await host(fake)
    defer { h.close() }
    let g = try player(fake, "Member_Guest1", name: "Bold Birch")
    defer { g.close() }
    var asks = 0
    g.observe { if case .pinAsk = $0 { asks += 1 } }
    g.connect()
    try await eventually { asks == 1 }
    for (i, wrong) in ["1111", "2222", "3333"].enumerated() {
      g.joinWithPin(wrong)
      try await eventually { asks == i + 2 }
    }
    #expect(fake.links.count == 2, "three joins with a PIN on the first socket")
    g.joinWithPin("4071")
    try await g.ready()
    #expect(fake.links.count == 3, "the fourth on a new socket")
    #expect(fake.links.last?.sent("join").first?["pin"]?.string == "4071")
  }

  @Test func fiveWrongTriesWait() async throws {
    let fake = FakePitch()
    let h = try await host(fake)
    defer { h.close() }
    let g = try player(fake, "Member_Guest1", name: "Bold Birch")
    defer { g.close() }
    var asks: [PinAsk] = []
    g.observe { if case .pinAsk(let a) = $0 { asks.append(a) } }
    g.connect()
    try await eventually { asks.count == 1 }
    for n in 0..<5 {
      g.joinWithPin("9999")
      try await eventually { asks.count == n + 2 }
    }
    #expect(asks.last?.why == .wait && asks.last?.retry == FakePitch.pinWaitMs)
    #expect(!g.isJoined && g.status != .closed && g.finalError == nil, "a PIN refusal is never final")
    #expect(PinWords.wait(PinWords.waitMinutes(asks.last?.retry)) == "Too many tries. Try again in 10 minutes.")
  }

  @Test func revisionTwoSendsNoPin() async throws {
    let fake = FakePitch()
    let h = try await host(fake)
    defer { h.close() }
    // a 2.0 app: revision 2, never asked, told to update (the pitch's answer)
    let old = try makeClient(fake.factory, store: MemoryID("Member_Old1"))
    defer { old.close() }
    var asked = false
    old.observe { if case .pinAsk = $0 { asked = true } }
    old.joinWithPin("4071")  // nothing on revision 2
    old.connect()
    try await eventually { old.status == .closed }
    #expect(old.needsUpdate && !asked && !old.pinOn)
    let join = try #require(fake.links.last?.sent("join").first)
    #expect(join["rev"]?.int == 2 && join["pin"] == nil)
    // a revision 2 member already on the pitch: no `pin` sent, no pin read
    let fake2 = FakePitch()
    let two = try makeClient(fake2.factory, store: MemoryID("Member_Two1"))
    defer { two.close() }
    two.connect()
    try await two.ready()
    #expect(!two.setPin("4071"))
    #expect(fake2.links[0].sent("pin").isEmpty)
    fake2.links[0].push(#"{"t":"pin","pin":true,"by":"Someone_1"}"#)
    try await Task.sleep(for: .milliseconds(20))
    #expect(!two.pinOn)
  }

  @Test func theRefusalIsReadAsTheProtocolSays() throws {
    let wait = PinAsk.of(
      try JSONNode.parse(
        #"{"t":"error","code":"pin","why":"wait","retry":61000,"pitch":{"name":"Frosty Lantern","scene":"snow","host":"Brave Birch"}}"#))
    #expect(wait == PinAsk(why: .wait, retry: 61000, name: "Frosty Lantern", scene: "snow", host: "Brave Birch"))
    #expect(PinWords.waitMinutes(wait.retry) == 2 && PinWords.waitMinutes(1) == 1)
    let odd = PinAsk.of(try JSONNode.parse(#"{"t":"error","code":"pin","why":"what","pitch":"x"}"#))
    #expect(odd == PinAsk(why: .needed))
  }

  /// `GET /open`: a pitch with a PIN carries `pin: true`; anything else is false (the
  /// web's finding.test.mjs).
  @Test func theOpenListKeepsPinOnlyForTrue() throws {
    let reply = #"""
      {"now":1,"games":[],"join":[
        {"pitch":"k7mpq2rstwxy","players":3,"seats":11,"free":8,"level":"club","pin":true},
        {"pitch":"k7mpq2rstwx3","players":1,"seats":4,"free":3,"pin":"true"},
        {"pitch":"k7mpq2rstwx4","players":1,"seats":4,"free":3,"pin":1},
        {"pitch":"k7mpq2rstwx5","players":1,"seats":4,"free":3}],
       "watch":[{"pitch":"m3nbv8cxzqrt","players":2,"seats":2,"free":0,"pin":true,"score":{"A":3,"B":1}}]}
      """#
    let out = try #require(PlayingNow.read(JSONNode.parse(reply), fallback: 0))
    #expect(out.join?.map(\.pin) == [true, false, false, false])
    #expect(out.watch?.map(\.pin) == [true])
  }

  /// The web's PIN_WORDS, word for word, and the row's note as pinRow.update() picks it.
  @Test func theWordsAreTheWebs() {
    #expect(PinWords.line("Beach", host: "Mighty Maple") == "Beach · PIN · Mighty Maple playing")
    #expect(PinWords.line("Beach", host: nil) == "Beach · PIN")
    #expect(PinWords.back == "BACK" && PinWords.label == "PIN")
    #expect(PinWords.title == "A pitch with a PIN")
    #expect(PinWords.has("Mighty Maple") == "Ask Mighty Maple for it.")
    #expect(PinWords.has(nil) == "Ask the host for it.")
    #expect(PinWords.wrong("Mighty Maple") == "Wrong PIN.")
    #expect(PinWords.wrong(nil) == "Wrong PIN.")
    #expect(PinWords.wait(10) == "Too many tries. Try again in 10 minutes.")
    #expect(PinWords.wait(1) == "Too many tries. Try again in 1 minute.")
    #expect(PinWords.join == "JOIN" && PinWords.watch == "JUST WATCH" && PinWords.cancel == "CANCEL")
    #expect(PinWords.boxes == "PIN, four numbers" && PinWords.delete == "Delete")
    #expect(PinWords.rowTitle == "PIN to get in" && PinWords.optional == "(optional)")
    #expect(PinWords.none == "None" && PinWords.save == "SAVE" && PinWords.clear == "CLEAR")
    #expect(
      PinWords.rowNoteOff
        == "Leave it empty and anyone with the link gets in. With four numbers here, anyone new needs the link and the PIN. People already here stay."
    )
    #expect(PinWords.rowNoteOn == "Anyone new needs the link and this PIN. People already here stay.")
    #expect(PinWords.rowHas == "This pitch has a PIN. Ask the host.")
    #expect(PinWords.rowHasHost == "This pitch has a PIN. Type four numbers to change it, or CLEAR.")
    #expect(PinWords.playingNow == "PIN")
    #expect(PinWords.rowNote(host: false, on: false, mine: nil) == nil)
    #expect(PinWords.rowNote(host: false, on: true, mine: nil) == PinWords.rowHas)
    #expect(PinWords.rowNote(host: true, on: false, mine: nil) == PinWords.rowNoteOff)
    #expect(PinWords.rowNote(host: true, on: true, mine: nil) == PinWords.rowHasHost)
    #expect(PinWords.rowNote(host: true, on: true, mine: "4071") == PinWords.rowNoteOn)
    #expect(PinWords.isPin("0071") && !PinWords.isPin("٤٠٧١") && !PinWords.isPin("40711"))
  }
}

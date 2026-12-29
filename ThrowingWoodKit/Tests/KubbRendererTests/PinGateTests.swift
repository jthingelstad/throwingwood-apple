import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

// The PIN on a phone (2.1.2, the Pin board; the web's src/ui/pin.js and its
// finding-client test): the host's row, the arriving gate and what each member is shown,
// on the in-process pitch server (Pitch/FakePitch.swift).

@MainActor private final class PinID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

@MainActor private func soon(_ test: () -> Bool) async throws {
  for _ in 0..<3000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout")
}

private func quick() -> PitchClient.Timing {
  var t = PitchClient.Timing()
  t.firstRetry = .milliseconds(2)
  t.retry = .milliseconds(2)
  t.retryMax = .milliseconds(5)
  t.answer = .seconds(600)
  t.ping = .seconds(600)
  return t
}

/// A 2.1 phone: revision 3 (a guest's, no card).
@MainActor private func phone(
  _ fake: FakePitch, _ id: String, name: String, create: Bool, observe: Bool = false, madePin: String? = nil,
  linkPin: String? = nil
)
  throws -> OnlinePitch
{
  try OnlinePitch(
    url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)).observing(observe), create: create,
    name: name, appVersion: "0.0-test", store: PinID(id), observerStore: PinID(id), timing: quick(),
    defaults: UserDefaults(suiteName: "pin-\(UUID().uuidString)")!, factory: fake.factory,
    cards: PitchCards(current: { nil }, renew: { nil }),
    made: madePin.map { _ in PitchMade(scene: "day", open: false, name: "Tuesday Lawn Crew") }, madePin: madePin,
    linkPin: linkPin)
}

/// 3.0: a pitch made through the api with a PIN (the pitch record): the pitch server holds
/// it from the start, and its maker carries it.
@MainActor private func maker(_ fake: FakePitch, _ id: String, name: String, pin: String = "4071") throws -> OnlinePitch {
  fake.pin = pin
  return try phone(fake, id, name: name, create: true, madePin: pin)
}

@MainActor private func type(_ gate: PinGate, _ digits: String) {
  for c in digits { gate.press(.digit(Int(String(c))!)) }
}

@Suite @MainActor struct PinGateTests {
  /// The web's finding-client test, on two phones: the pitch is made with 4071, someone
  /// new is asked naming the host, 1111 is wrong with the digits kept, 4071 joins, the
  /// joiner is told without the digits, and nobody changes it in the lobby (3.0: the PIN
  /// is the record's).
  @Test func theHostSetsOneAndSomeoneNewIsAsked() async throws {
    let fake = FakePitch(code: "k7mpq2rstwxy")
    let host = try maker(fake, "Member_Host1", name: "Mighty Maple")
    defer { host.close() }
    host.connect()
    try await soon { host.stage == .lobby && host.isHost && host.pinOn && host.pitchName == "Tuesday Lawn Crew" }
    // the maker's row: its digits, behind SHOW
    #expect(host.shownPinDigits == "4071" && host.pinRowNote == PinWords.fixedNoteOn)

    let guest = try phone(fake, "Member_Guest1", name: "Bold Birch", create: false)
    defer { guest.close() }
    guest.connect()
    try await soon { guest.pinGate != nil }
    let gate = try #require(guest.pinGate)
    #expect(gate.line == "Park · PIN · Mighty Maple playing")
    // the pitch's name as its lobby shows it (the record's), from the refusal
    #expect(host.pitchName != nil && gate.title == host.pitchName)
    #expect(gate.has == "Ask Mighty Maple for it.")
    #expect(!gate.canJoin() && gate.said == nil)
    #expect(guest.stage == .connecting && fake.members[guest.pitch.you] == nil)
    // 1111: wrong, the digits kept
    type(gate, "11")
    #expect(gate.spokenValue == "2 numbers typed" && !gate.canJoin())
    type(gate, "119")  // at most four
    #expect(gate.digits == "1111" && gate.canJoin())
    gate.join()
    #expect(!gate.canJoin(), "JOIN off while the pitch answers")
    try await soon { gate.said != nil }
    #expect(gate.said == "Wrong PIN." && gate.digits == "1111")
    #expect(guest.pinGate === gate, "the same card")
    // 4071: in, and the gate goes
    for _ in 0..<4 { gate.press(.delete) }
    gate.press(.delete)
    #expect(gate.digits.isEmpty && gate.spokenValue == "Empty")
    type(gate, "1111")
    // a number typed over a PIN that was wrong starts it over
    type(gate, "4071")
    #expect(gate.digits == "4071")
    gate.join()
    try await soon { guest.stage == .lobby }
    #expect(guest.pinGate == nil && guest.pinOn)
    // the joiner is told, never shown the digits
    #expect(guest.pinRowNote == PinWords.rowHas && guest.shownPinDigits == nil)
    #expect(!guest.setPin("1234"), "not the host's")
    // nobody clears or changes it here
    #expect(!host.setPin(nil) && !host.setPin("1234") && fake.pin == "4071")
  }

  /// The read-only row's notes (3.0, the web's pin.js `update`).
  @Test func theFixedRowsWords() {
    #expect(PinWords.fixedRowNote(host: true, on: false, mine: nil) == nil)
    #expect(PinWords.fixedRowNote(host: true, on: true, mine: "4071") == "Needed to play or watch.")
    #expect(
      PinWords.fixedRowNote(host: true, on: true, mine: nil)
        == "This pitch has a PIN. Only the device that set it can show it.")
    #expect(PinWords.fixedRowNote(host: false, on: true, mine: nil) == PinWords.rowHas)
  }

  /// A key pressed while the pitch answers never turns JOIN back on (Codex on #229).
  @Test func joinStaysOffUntilTheAnswer() {
    let gate = PinGate(PinAsk(why: .needed, name: nil, scene: "snow", host: nil))
    var sent: [String] = []
    gate.onJoin = { sent.append($0) }
    for d in [1, 1, 1, 1] { gate.press(.digit(d)) }
    gate.join()
    gate.press(.digit(2))
    gate.press(.delete)
    for d in [1] { gate.press(.digit(d)) }
    #expect(!gate.canJoin())
    gate.join()
    #expect(sent == ["1111"])
    gate.ask(PinAsk(why: .wrong))
    #expect(gate.canJoin())
  }

  /// "Wait": JOIN stays off for the pitch's retry, then comes back with the digits typed,
  /// on its own, without a key (here ten minutes on a test clock, at once).
  @Test func aWaitTurnsJoinOffUntilTheRetryHasPassed() async {
    let clock = ManualClock()
    let gate = PinGate(PinAsk(why: .needed, name: nil, scene: "snow", host: nil), clock: clock)
    type(gate, "1234")
    #expect(gate.canJoin())
    gate.ask(PinAsk(why: .wait, retry: 600_000))
    #expect(gate.said != nil && gate.waitUntil != nil && !gate.canJoin())
    await clock.sleepers()
    await clock.advance(by: .seconds(599))
    #expect(!gate.canJoin() && gate.waitUntil != nil)
    await clock.advance(by: .seconds(2))
    #expect(gate.waitUntil == nil && gate.canJoin() && gate.digits == "1234")
    gate.close()
  }

  /// The refusal's names are someone else's words: a name the engine does not take is
  /// never shown on the gate, which says "the host" instead (Codex on #229).
  @Test func aNameTheEngineDoesNotTakeIsNotShown() async throws {
    let fake = FakePitch(code: "k7mpq2rstwxz")
    let host = try maker(fake, "Member_Host2", name: "Mighty Maple")
    defer { host.close() }
    host.connect()
    try await soon { host.stage == .lobby && host.isHost && host.pinOn }
    // as a build that sent any name would leave it on the pitch
    let id = host.pitch.you
    let me = (fake.members[id]?.me ?? []).map { $0.0 == "name" ? ("name", JS.string("visit example dot com")) : $0 }
    fake.members[id]?.me = me
    let guest = try phone(fake, "Member_Guest2", name: "Bold Birch", create: false)
    defer { guest.close() }
    guest.connect()
    try await soon { guest.pinGate != nil }
    let gate = try #require(guest.pinGate)
    #expect(gate.has == "Ask the host for it.")
    #expect(PinWords.wrong(gate.host) == "Wrong PIN.")
  }

  /// The maker's digits stay through a reconnect (the record's PIN does not change), and
  /// go if the pitch ever says someone else set one; the row then says the pitch has one.
  @Test func theHostsDigitsAreForgottenWhenNotKnownToBeThePitchs() async throws {
    let fake = FakePitch(code: "k7mpq2rstwxz")
    let host = try maker(fake, "Member_Host1", name: "Mighty Maple")
    defer { host.close() }
    host.connect()
    try await soon { host.stage == .lobby && host.isHost && host.shownPinDigits == "4071" }
    try await soon { fake.doc != .null }
    fake.dropAll()
    try await soon { fake.live.count == 1 && host.stage == .lobby && host.pitch.status == .open }
    #expect(host.shownPinDigits == "4071" && host.pinRowNote == PinWords.fixedNoteOn)
    #expect(fake.links.last?.sent("join").first?["pin"]?.string == "4071", "carried again")
    // the pitch says another member set a new PIN
    fake.live.first?.push(#"{"t":"pin","pin":true,"by":"Someone_Else1","ts":1}"#)
    try await soon { host.shownPinDigits == nil }
    #expect(host.pinOn && host.pinRowNote == PinWords.fixedHasHost)
  }

  /// A member already on the pitch is never asked; a watcher is asked as a player is.
  @Test func aMemberAlreadyOnIsNeverAskedAndWatchingAsksToo() async throws {
    let fake = FakePitch(code: "k7mpq2rstwx2")
    let host = try phone(fake, "Member_Host1", name: "Mighty Maple", create: true)
    defer { host.close() }
    host.connect()
    try await soon { host.stage == .lobby && host.isHost }
    let guest = try phone(fake, "Member_Guest1", name: "Bold Birch", create: false)
    defer { guest.close() }
    guest.connect()
    try await soon { guest.stage == .lobby }
    // set on the pitch while both are on it (the pitch server's PIN; the lobby has no row
    // that sets one since 3.0)
    #expect(host.pitch.setPin("4071"))
    try await soon { guest.pinOn }
    let you = guest.pitch.you
    fake.links(of: you).last?.drop()
    try await soon { fake.links(of: you).count == 2 && guest.pitch.isJoined }
    #expect(guest.pinGate == nil)

    let watcher = try phone(fake, "Watcher_One1", name: "Gentle Ginkgo", create: false, observe: true)
    defer { watcher.close() }
    watcher.connect()
    try await soon { watcher.pinGate != nil }
    let gate = try #require(watcher.pinGate)
    type(gate, "4071")
    gate.join()
    try await soon { watcher.pinGate == nil && watcher.pitch.isJoined }
    #expect(watcher.observing && watcher.pinRowNote == nil)
  }

  /// A TV brings the PIN it kept: right, nothing is asked; changed since, its card comes up.
  @Test func aKeptPinIsTriedOnceThenAsked() async throws {
    let fake = FakePitch(code: "k7mpq2rstwx4")
    let host = try maker(fake, "Member_Host4", name: "Mighty Maple")
    defer { host.close() }
    host.connect()
    try await soon { host.stage == .lobby && host.pinOn }
    let tv = try phone(fake, "Watcher_Two1", name: "Gentle Ginkgo", create: false, observe: true, linkPin: "4071")
    tv.connect()
    try await soon { tv.stage == .lobby }
    #expect(tv.pinGate == nil && tv.observing)
    tv.close()

    let late = try phone(fake, "Watcher_Two2", name: "Gentle Ginkgo", create: false, observe: true, linkPin: "1111")
    defer { late.close() }
    late.connect()
    try await soon { late.pinGate != nil }
    let gate = try #require(late.pinGate)
    #expect(late.stage == .connecting)
    type(gate, "4071")
    gate.join()
    try await soon { late.stage == .lobby }
    #expect(late.pinGate == nil)
  }

  /// A join refused for good after the PIN (full): its card, not the gate.
  @Test func aLaterRefusalClosesTheGate() async throws {
    let fake = FakePitch(code: "k7mpq2rstwx3")
    fake.pin = "4071"
    fake.fresh = false
    let guest = try phone(fake, "Member_Guest1", name: "Bold Birch", create: false)
    defer { guest.close() }
    guest.connect()
    try await soon { guest.pinGate != nil }
    #expect(guest.pinGate?.line == "Park · PIN" && guest.pinGate?.has == PinWords.has(nil))
    fake.live.first?.push(#"{"t":"error","code":"full","message":"full","re":"join"}"#)
    try await soon { guest.stage == .full }
    #expect(guest.pinGate == nil)
  }

  /// Digits edited while the answer is on its way are a correction, not the PIN refused
  /// (Codex on throwingwood-web#996).
  @Test func aCorrectionBeforeTheAnswerIsKept() {
    let gate = PinGate(PinAsk(why: .needed))
    type(gate, "1111")
    gate.join()
    gate.press(.delete)
    gate.ask(PinAsk(why: .wrong))
    type(gate, "2")
    #expect(gate.digits == "1112")
    // sent and refused in its turn, it is started over
    gate.join()
    gate.ask(PinAsk(why: .wrong))
    type(gate, "4")
    #expect(gate.digits == "4")
  }

  /// The gate's own rules: the scene's name in the line, the pitch's name, wait keeps
  /// JOIN off until the retry passes, and a digit after a wrong answer brings JOIN back.
  @Test func theGateWaitsAndKeepsItsDigits() async throws {
    let now = Date()
    let gate = PinGate(PinAsk(why: .needed, name: "Frosty Lantern", scene: "snow", host: "Brave Birch"), now: now)
    #expect(gate.line == "Snow · PIN · Brave Birch playing" && gate.title == "Frosty Lantern")
    #expect(PinGate(PinAsk(why: .needed, scene: "nowhere")).line == "Park · PIN")
    var sent: [String] = []
    gate.onJoin = { sent.append($0) }
    type(gate, "4872")
    gate.join(now: now)
    gate.join(now: now)
    #expect(sent == ["4872"], "once while the pitch answers")
    gate.ask(PinAsk(why: .wait, retry: 120_000), now: now)
    #expect(gate.said == "Too many tries. Try again in 2 minutes." && gate.digits == "4872")
    #expect(!gate.canJoin(now: now.addingTimeInterval(119)))
    #expect(gate.canJoin(now: now.addingTimeInterval(121)))
    let short = PinGate(PinAsk(why: .wait, retry: 30), now: Date())
    type(short, "1234")
    #expect(short.said == "Too many tries. Try again in 1 minute.")
    try await soon { short.waitUntil == nil }
    #expect(short.canJoin())
  }
}

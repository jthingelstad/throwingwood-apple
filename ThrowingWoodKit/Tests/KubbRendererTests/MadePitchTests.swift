import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

@MainActor private final class TestID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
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

/// A pitch made through the api (3.0, the pitch record; the web's pitch.js `madeWith`):
/// its maker writes the record's scene, who can join and name with the game's options,
/// and the lobby then changes none of them, nor the PIN. A faded pitch is its own card.
@Suite @MainActor struct MadePitchTests {
  /// Each test's own time (a fresh suite per test): the client's retries and the
  /// controller's tick run on it, and every wait moves it on. In one parallel run beside
  /// the whole target, a wait of 3,000 real-time looks ran out before the pitch's turn on
  /// the main actor came (aFadedPitchSaysSo, twice in three runs).
  let clock = ManualClock()

  /// Moves this test's time on until `test` holds (two minutes of it at most).
  private func soon(_ test: @MainActor () -> Bool) async throws {
    guard await clock.run(.seconds(120), step: .milliseconds(50), until: test) else {
      throw PitchError("test-timeout")
    }
  }

  private func maker(_ fake: FakePitch, made: PitchMade?, pin: String? = nil, clock: (any KitClock)? = nil) throws -> OnlinePitch {
    try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: true,
      name: "Brave Birch", appVersion: "0.0-test", store: TestID("Host_Member"), timing: quick(),
      defaults: UserDefaults(suiteName: "made-\(UUID().uuidString)")!, factory: fake.factory,
      cards: PitchCards(current: { nil }, renew: { nil }), made: made, madePin: pin, clock: clock ?? self.clock)
  }

  /// The timer that says "cannot reach the pitch", over at the moment the pitch answers: its
  /// task was cancelled too late to stop it.
  private struct LateClock: KitClock {
    let base: ManualClock
    var ms: Int { base.ms }
    func sleep(for duration: Duration) async throws {
      if duration == OnlinePitch.reconnectingFor { try? await base.sleep(for: duration) } else { try await base.sleep(for: duration) }
    }
  }

  @Test func anAnswerBeatsTheUnreachableTimer() async throws {
    let fake = FakePitch()
    let online = try maker(fake, made: nil, clock: LateClock(base: clock))
    defer { online.close() }
    var said = false
    online.changed = { if online.stage == .unreachable { said = true } }
    online.connect()
    try await soon { online.stage == .lobby }
    #expect(!said && fake.live.count == 1)
  }

  @Test func theMakerWritesTheRecordsFields() async throws {
    let fake = FakePitch()
    fake.pin = "4071"  // the record's, as the pitch server writes it
    let online = try maker(fake, made: PitchMade(scene: "beach", open: true, name: "Tuesday Lawn Crew"), pin: "4071")
    defer { online.close() }
    online.connect()
    try await soon { online.stage == .lobby && online.options["scene"] == "beach" }
    #expect(online.pitchFixed && online.isOpen && online.pitchName == "Tuesday Lawn Crew")
    #expect(fake.links.first?.sent("join").first?["pin"]?.string == "4071", "the maker carries its PIN")
    // the PIN is the record's: shown to its maker, never changed here
    #expect(online.pinOn && online.shownPinDigits == "4071")
    #expect(online.pinRowNote == "Anyone new needs the link and this PIN.")
    #expect(!online.setPin("1234") && fake.pin == "4071")
    #expect(online.isHost && !online.canSetPin, "no screen offers a PIN it cannot set")
    // who can join and the scene stay; the game's options change
    try await online.access(open: false)
    try await online.option("scene", "night")
    try await online.option("wind", "light")
    try await soon { online.options["wind"] == "light" }
    #expect(online.isOpen && online.options["scene"] == "beach")
  }

  /// The pitch a display made for the room (docs/TVOS.md): it opens it and only watches. No
  /// host and no lobby until the first phone comes, whose pitch it then is.
  @Test func aDisplayOpensItsPitchAndTheFirstPhoneHostsIt() async throws {
    let fake = FakePitch()
    fake.quick = true
    let made = PitchMade(scene: "beach", open: false, name: nil, quick: true)
    let display = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)).observing(true), create: true,
      name: "Calm Cedar", appVersion: "0.0-test", store: TestID("Display_Member"), timing: quick(),
      defaults: UserDefaults(suiteName: "made-\(UUID().uuidString)")!, factory: fake.factory,
      cards: PitchCards(current: { nil }, renew: { nil }), made: made, clock: clock)
    defer { display.close() }
    display.isScreen()
    display.connect()
    try await soon { display.stage == .lobby }
    #expect(display.pitch.status == .open && !display.isHost && display.pitch.host == nil)
    #expect(display.pitch.document == .null, "it writes nothing")

    let phone = try maker(fake, made: made)
    defer { phone.close() }
    phone.connect()
    try await soon { phone.isHost && display.options["scene"] == "beach" }
    #expect(display.pitch.host == "Host_Member" && !display.isHost && display.stage == .lobby)
    #expect(phone.members.map(\.id) == ["Host_Member"] && phone.watchers.isEmpty, "a screen is no watcher")

    // the phone goes: the display is still there, for the next
    await phone.leave()
    try await soon { display.pitch.host == nil }
    #expect(display.stage == .lobby)
  }

  /// A pitch made with no record (the Apple TV's own, and a phone's where the api makes
  /// none) that joins again before its first lobby landed, a drop or the emotes coming on:
  /// it is still this device's to lay out, never "This pitch is gone."
  @Test func aNewPitchJoinedAgainBeforeItsLobbyLandedIsNotGone() async throws {
    let fake = FakePitch()
    fake.losesWrites = 1
    let online = try maker(fake, made: nil)
    defer { online.close() }
    online.connect()
    try await soon { fake.losesWrites == 0 }
    online.pitch.rejoin()
    try await soon { online.stage == .lobby || online.stage == .notFound }
    #expect(online.stage == .lobby)
    #expect(fake.v > 0 && fake.links.count == 2)
  }

  /// A lobby that was here and is not any more is a pitch that is gone, its maker's too.
  @Test func aMadePitchWhoseLobbyWentIsGone() async throws {
    let fake = FakePitch()
    let online = try maker(fake, made: nil)
    defer { online.close() }
    online.connect()
    try await soon { online.stage == .lobby }
    fake.doc = JSONText.null
    fake.v = 0
    online.pitch.rejoin()
    try await soon { online.stage == .notFound }
    #expect(online.stage == .notFound)
  }

  /// (web #408) The maker writes the record's tag with its fields, so the lobby shows it at
  /// once; a pitch with no name goes by it.
  /// A Quick Pitch stays one in what the maker keeps (the Apple TV's pill says "today only").
  @Test func aQuickPitchIsKeptQuick() throws {
    let record = try #require(
      PitchRecord.read(try JSONNode.parse(##"{"code":"k7m2q4rstwx3","scene":"snow","quick":true,"tag":"#K7QM3RXT"}"##)))
    #expect(PitchMade(record: record, making: PitchMaking(name: nil, scene: "snow", quick: true)).quick)
    #expect(!PitchMade(scene: "beach", open: true, name: nil).quick)
  }

  @Test func theMakerWritesTheRecordsTag() async throws {
    let fake = FakePitch()
    let online = try maker(fake, made: PitchMade(scene: "beach", open: false, name: nil, tag: "#K7QM3RXT"))
    defer { online.close() }
    online.connect()
    try await soon { online.stage == .lobby && online.pitchTag != nil }
    #expect(online.pitchName == nil && online.pitchTitle == "#K7QM3RXT")
    #expect(fake.doc.text.contains("#K7QM3RXT") && !fake.doc.text.contains("pitchName"), "no name is spun")
  }

  /// (3.0) A pitch's tag, which the pitch server writes into the document from the
  /// record, shows under its typed name in the lobby, or as its title with no name; a
  /// spun name is never shown (web #408), and a tag of the wrong shape is no tag.
  @Test func theLobbyShowsAPitchsTag() async throws {
    func lobby(_ doc: String) async throws -> OnlinePitch {
      let fake = FakePitch()
      fake.doc = JSONText(doc)
      let online = try maker(fake, made: nil)
      online.connect()
      try await soon { online.stage == .lobby }
      return online
    }
    let tagged = try await lobby(
      ##"{"settings":{"scene":"beach"},"pitchName":"Tuesday Lawn Crew","pitchTag":"#K7QM3RXT"}"##)
    #expect(tagged.pitchName == "Tuesday Lawn Crew" && tagged.pitchTag == "#K7QM3RXT")
    #expect(tagged.pitchTitle == "Tuesday Lawn Crew")
    tagged.close()
    // a name the game spun (a 2.1 to 3.0 maker's) is never shown: the pitch goes by its tag
    let spun = try await lobby(##"{"settings":{"scene":"beach"},"pitchName":"Kelp Cove","pitchTag":"#K7QM3RXT"}"##)
    #expect(spun.pitchName == nil && spun.pitchTitle == "#K7QM3RXT")
    spun.close()
    let untagged = try await lobby(#"{"settings":{"scene":"beach"},"pitchName":"Tuesday Lawn Crew"}"#)
    #expect(untagged.pitchName == "Tuesday Lawn Crew" && untagged.pitchTag == nil)
    untagged.close()
    let bad = try await lobby(##"{"settings":{"scene":"beach"},"pitchName":"Kelp Cove","pitchTag":"#K7QM3RX0"}"##)
    #expect(bad.pitchTag == nil, "a tag of the wrong shape is no tag")
    bad.close()
  }

  /// (3.0) A typed card name follows the card each join carries, a card saved or renewed
  /// while the pitch is open included (Codex on PR #242).
  @Test func aTypedCardNameFollowsTheCardEachJoinCarries() async throws {
    func token(_ name: String) -> String {
      let payload = Data(#"{"v":1,"acct":"AAAAAAAAAAAAAAAA","name":"\#(name)","king":"day-king","iat":1,"exp":2}"#.utf8)
        .base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
      return "tw1.\(payload).mac"
    }
    let fake = FakePitch()
    @MainActor final class Held { var card: String?; init(_ card: String) { self.card = card } }
    let held = Held(token("Sunny Sam"))
    let online = try OnlinePitch(
      url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: true,
      name: "Brave Birch", appVersion: "0.0-test", store: TestID("Host_Member"), timing: quick(),
      defaults: UserDefaults(suiteName: "typed-\(UUID().uuidString)")!, factory: fake.factory,
      cards: PitchCards(current: { held.card }, renew: { nil }), clock: clock)
    defer { online.close() }
    online.connect()
    // the last name this member sent, in its join or a `me` frame: a join goes in the
    // engine's generated stand-in until the lobby shows everyone takes typed names
    func lastName() -> String? { fake.links.flatMap { $0.sent }.compactMap { $0["me"]?["name"]?.string }.last }
    // the lobby written (a rejoin to a pitch with none would be a pitch that is gone)
    try await soon { lastName() == "Sunny Sam" && fake.v > 0 }
    held.card = token("Happy Hal")
    fake.dropAll()
    try await soon { fake.links.count > 1 && lastName() == "Happy Hal" }
    // a generated card name is the device's own: the device's name goes
    held.card = token("Brave Birch")
    fake.dropAll()
    try await soon { fake.links.count > 2 && lastName() == "Brave Birch" }
  }

  @Test func aFadedPitchSaysSo() async throws {
    let fake = FakePitch()
    fake.faded = ("Tuesday Lawn Crew", "beach")
    let online = try maker(fake, made: nil)
    defer { online.close() }
    online.connect()
    try await soon { if case .faded = online.stage { true } else { false } }
    #expect(online.stage == .faded(name: "Tuesday Lawn Crew", scene: "beach"))
    // a spun name is never said (web #408)
    let spunFake = FakePitch()
    spunFake.faded = ("Kelp Cove", "beach")
    let spun = try maker(spunFake, made: nil)
    defer { spun.close() }
    spun.connect()
    try await soon { if case .faded = spun.stage { true } else { false } }
    #expect(spun.stage == .faded(name: nil, scene: "beach"))
  }
}

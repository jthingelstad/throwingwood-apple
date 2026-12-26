import Foundation
import Testing

@testable import KubbPitch

/// The pitch record (3.0; the web's backend/api/API.md "The pitch record", src/net/finding.js
/// and pitch.js `pitchBody` / `makeError`, PROTOCOL.md 4d): the api makes a pitch before
/// anyone joins it, the maker carries its PIN, and a faded pitch is refused for good.
@Suite @MainActor struct PitchRecordTests {
  let base = URL(string: "http://127.0.0.1:8798/api/")!
  static let record =
    #"{"code":"abcdefghjkmnpq","name":"Kelp Cove","scene":"beach","mode":"nearby","open":true,"quick":false,"listed":true,"pin":true,"pinCode":"4071","point":{"lat":44.99,"lon":-93.27},"made":1765400000000,"last":null,"games":3,"regulars":2,"faded":null,"mine":true}"#

  /// (web #408) A pitch goes by its typed name or its tag, never a spun one: the maker
  /// writes only the record's name, and its tag; a Quick Pitch goes by its tag.
  @Test func aMadePitchTakesOnlyTheRecordsNameAndItsTag() throws {
    let making = PitchMaking(name: "Kelp Cove", scene: "beach", mode: .open)
    let none = try #require(
      PitchRecord.read(try JSONNode.parse(##"{"code":"abcdefghjkmnpq","name":null,"tag":"#K7QM3RXT","quick":true}"##)))
    let made = PitchMade(record: none, making: making)
    #expect(made.name == nil && made.tag == "#K7QM3RXT")
    #expect(none.title == "#K7QM3RXT")
    let typed = try #require(
      PitchRecord.read(try JSONNode.parse(##"{"code":"abcdefghjkmnpq","name":"Tuesday Lawn Crew","tag":"#K7QM3RXT"}"##)))
    #expect(PitchMade(record: typed, making: making).name == "Tuesday Lawn Crew" && typed.title == "Tuesday Lawn Crew")
    // a place whose name the api answers as none is still a place, by its tag
    let place = try #require(PitchPlace.read(try JSONNode.parse(##"{"name":null,"tag":"#K7QM3RXT","listed":true}"##)))
    #expect(place.name == nil && place.tag == "#K7QM3RXT" && place.listed)
    let near = try #require(NearPitch.read(try JSONNode.parse(##"{"code":"abcdefghjkmnpq","name":null,"tag":"#K7QM3RXT"}"##)))
    #expect(near.title == "#K7QM3RXT")
  }

  @Test func aRecordIsRead() throws {
    let r = try #require(PitchRecord.read(try JSONNode.parse(Self.record)))
    #expect(r.code == "abcdefghjkmnpq" && r.name == "Kelp Cove" && r.scene == "beach")
    #expect(r.mode == .nearby && r.open == true && r.listed && r.pin && r.mine && !r.quick)
    #expect(r.pinCode == "4071" && r.point == PitchPoint(lat: 44.99, lon: -93.27))
    #expect(r.made == 1_765_400_000_000 && r.last == nil && r.faded == nil && r.games == 3 && r.regulars == 2)
    #expect(PitchRecord.read(try JSONNode.parse(#"{"code":"BAD"}"#)) == nil, "not a pitch code")
    let thin = try #require(PitchRecord.read(try JSONNode.parse(#"{"code":"abcdefghjkmn","pinCode":"40a1","mode":"x"}"#)))
    #expect(thin.pinCode == nil && thin.mode == nil && thin.open == nil && thin.name == nil)
  }

  /// The web's `pitchBody`: a Quick Pitch is its name and scene; a lasting one its mode, a
  /// point only when nearby, a PIN only when given.
  @Test func theBodyIsTheWebs() throws {
    let point = try #require(PitchPoint(lat: 44.99, lon: -93.27))
    #expect(
      PitchMaking(name: "Kelp Cove", scene: "beach", mode: .nearby, pin: "4071", point: point, quick: true).body.json.text
        == #"{"name":"Kelp Cove","scene":"beach","quick":true}"#)
    #expect(
      PitchMaking(name: "Kelp Cove", scene: "beach", mode: .open, pin: nil, point: point).body.json.text
        == #"{"name":"Kelp Cove","scene":"beach","mode":"open"}"#)
    #expect(
      PitchMaking(name: nil, scene: "night", mode: .nearby, pin: "4071", point: point).body.json.text
        == #"{"name":null,"scene":"night","mode":"nearby","point":{"lat":44.99,"lon":-93.27},"pin":"4071"}"#)
  }

  /// The card's words are the web's `MAKE_WORDS` (src/ui/make-pitch.js).
  @Test func theCardsWordsAreTheWebs() {
    #expect(MakeWords.title == "Make your pitch")
    #expect(MakeWords.lead == "Who can find it and the PIN are set for good. The scene can change later.")
    #expect(MakeWords.skip == "(you can skip it)" && MakeWords.namePlaceholder == "Like Lakeside Lawn")
    #expect(MakeWords.nameNote == "Leave it empty and the pitch goes by its tag. We check every name is kind.")
    #expect(PitchVisibility.allCases.map(MakeWords.modeWords) == ["Invite", "Open", "Nearby"])
    #expect(MakeWords.modeNote(.invite) == "Only people with the link can join.")
    #expect(MakeWords.modeNote(.open) == "Listed for everyone. Anyone can find it and join.")
    #expect(MakeWords.modeNote(.nearby) == "Open, and listed near its place. Anyone close by can find it and join.")
    #expect(MakeWords.pinOff == "Off" && MakeWords.pinOn == "On")
    #expect(MakeWords.pinNote == "Anyone new needs the link and the PIN to play or watch, like a lock on the gate.")
    #expect(MakeWords.badPin == "A PIN is four numbers. Or turn it off.")
    #expect(MakeWords.said(PitchError("bad-pin")) == MakeWords.badPin)
    #expect(MakeWords.make == "MAKE THE PITCH" && MakeWords.quickGo == "START A QUICK PITCH")
  }

  /// The PIN's bar: Off sends none whatever was typed; On needs all four numbers.
  @Test func thePinIsOffOrFourNumbers() {
    #expect(MakeWords.pin(on: false, typed: "") == .none)
    #expect(MakeWords.pin(on: false, typed: "4071") == .none, "Off sends no PIN, whatever the boxes hold")
    #expect(MakeWords.pin(on: true, typed: "4071") == .pin("4071"))
    #expect(MakeWords.pin(on: true, typed: "") == .bad && MakeWords.pin(on: true, typed: "407") == .bad)
    #expect(MakeWords.pin(on: true, typed: "40a1") == .bad)
    #expect(PinWords.typed(0) == "Empty" && PinWords.typed(1) == "1 number typed" && PinWords.typed(3) == "3 numbers typed")
  }

  /// The web's `makeError`, and what the card says.
  @Test func refusalsAreTheCardsWords() {
    let code = { (c: String) in MakeWords.error(PitchError(c)).code }
    #expect(code("bad-name") == "bad-name" && code("bad-point") == "bad-point" && code("slow-down") == "slow-down")
    #expect(code("bad-pin") == "bad-pin" && code("signed-out") == "make-signed-out")
    #expect(code("bad-scene") == "make-failed" && code("unexpected-reply") == "make-failed")
    #expect(MakeWords.said(PitchError("make-signed-out")) == "You were signed out. Sign in again to make this pitch.")
    #expect(MakeWords.said(PitchError("slow-down")) == "Lots of new pitches from here just now. Wait a while and try again.")
    #expect(MakeWords.said(PitchError("make-failed")) == "Couldn't make the pitch. Try again.")
    #expect(MakeWords.said(URLError(.notConnectedToInternet)) == MakeWords.failed)
    #expect(GoneWords.title == "This pitch is gone.")
    #expect(
      GoneWords.line(.closed, mine: false)
        == "Nobody played on it for 30 days, so its stakes came up. Here are pitches with a game on.")
    #expect(GoneWords.line(.faded, mine: true) == "No games here for 90 days, so its stakes came up.")
    #expect(GoneWords.why(.quick) == "A Quick Pitch lasts a day, so its stakes came up.")
  }

  @Test func theApiMakesReadsListsAndPullsUp() async throws {
    let fake = FakeAccountAPI()
    fake.answers["POST /api/pitches"] = .init(status: 201, body: #"{"pitch":"# + Self.record + "}")
    fake.answers["GET /api/pitch/abcdefghjkmnpq"] = .init(
      body: #"{"pitch":"# + Self.record + #","players":[]}"#)
    // a code with no record: CloudFront's HTML, read by its status alone
    fake.answers["GET /api/pitch/zzzzzzzzzzzz"] = .init(status: 404, body: "<html>Not here</html>")
    fake.answers["GET /api/account/pitches"] = .init(
      body: #"{"pitches":[{"code":"abcdefghjkmnpq","name":"Kelp Cove","played":true,"followed":false,"mine":true,"plays":4},{"code":"BAD"}]}"#)
    fake.answers["DELETE /api/pitch/abcdefghjkmnpq"] = .init(status: 204, body: "")
    let api = AccountAPI(base: base, appVersion: "3.0.0", session: MemoryAccountSession(), fetch: fake.fetch)
    let made = try await api.makePitch(PitchMaking(name: "Kelp Cove", scene: "beach", mode: .open))
    #expect(made.code == "abcdefghjkmnpq" && fake.requests[0].httpMethod == "POST")
    #expect(try fake.body(0)["mode"]?.string == "open")
    #expect(try await api.pitchRecord(code: "abcdefghjkmnpq")?.name == "Kelp Cove")
    #expect(try await api.pitchRecord(code: "zzzzzzzzzzzz") == nil)
    let mine = try await api.accountPitches()
    #expect(mine.map(\.code) == ["abcdefghjkmnpq"] && mine[0].played && mine[0].plays == 4)
    try await api.pullUpStakes(code: "abcdefghjkmnpq")
    #expect(fake.requests.last?.httpMethod == "DELETE")
  }

  @Test func aMadePitchsPinIsCarriedFromTheFirstJoin() async throws {
    let fake = FakePitch()
    fake.pin = "4071"  // the record's PIN, written by the pitch server
    let maker = try makeClient(fake.factory, store: MemoryID("Member_Maker1"))
    defer { maker.close() }
    maker.speaksCards = true
    maker.carryPin("4071")
    var asked = false
    maker.observe { if case .pinAsk = $0 { asked = true } }
    maker.connect()
    try await maker.ready()
    #expect(!asked && maker.pinOn)
    #expect(fake.links.first?.sent("join").first?["pin"]?.string == "4071")
  }

  @Test func aFadedPitchIsRefusedForGood() async throws {
    let fake = FakePitch()
    fake.faded = ("Kelp Cove", "beach")
    let c = try makeClient(fake.factory, store: MemoryID("Member_Late1"))
    defer { c.close() }
    c.speaksCards = true
    c.connect()
    try await eventually { c.status == .closed }
    #expect(c.faded?.name == "Kelp Cove" && c.faded?.scene == "beach")
    #expect(fake.links.count == 1, "never tried again")
  }
}

import Foundation
import Testing

@testable import KubbPitch

/// Chips (3.0): `account/chips` read as the web's src/ui/chips.js reads it, the words of
/// its CHIPS_TEXT, the switch, and the time zone on every signed-in call.
@Suite(.tags(.everyChange)) @MainActor struct ChipsTests {
  let base = URL(string: "http://127.0.0.1:8798/api/")!

  nonisolated static let answer = #"""
    {"balance":1240,"today":{"paid":2,"of":5,"until":1765778400000},"streak":3,"zone":"America/Chicago",
     "recent":[
      {"at":3,"kind":"match","amount":36,"parts":{"played":10,"won":10,"standing":6,"streak":10},"opponent":"club","won":true,"standing":3},
      {"at":2,"kind":"emote","amount":-250,"emote":"wave"},
      {"at":1,"kind":"badge","amount":50,"badge":"double","level":"club"},
      {"at":0,"kind":"match","amount":10,"parts":{"played":10,"won":0,"standing":0,"streak":0},"opponent":null,"won":false,"standing":null}
     ],"preview":false}
    """#

  /// A gift of only an emote reads as the api sends it, with its words and no amount; every
  /// other row keeps its amount, a zero one too.
  @Test func aGiftOfOnlyAnEmoteShowsNoAmount() throws {
    let node = try JSONNode.parse(
      #"{"balance":1,"today":{"paid":0,"of":5},"recent":[{"at":2,"kind":"gift","amount":0,"gift":"a","emote":"popcorn-kubb"},{"at":1,"kind":"gift","amount":100,"gift":"b","emote":"popcorn-kubb"}]}"#)
    let recent = try #require(MyChips.read(node)).recent
    #expect(recent.map { ChipsWords.amount($0) } == [nil, "+100"])
    #expect(ChipsWords.row(recent[0], emoteName: { _ in "Popcorn Kubb" }) { _ in nil } == ("A gift", "With Popcorn Kubb"))
    #expect(ChipsWords.amount(ChipsPayment(at: 0, amount: 0, kind: .badge(id: "double", level: "club"))) == "+0")
    #expect(ChipsWords.amount(ChipsPayment(at: 0, amount: -250, kind: .emote(id: "wave"))) == "\u{2212}250")
  }

  @Test func theAnswerIsReadAsTheWebReadsIt() throws {
    let chips = try #require(MyChips.read(try JSONNode.parse(Self.answer)))
    #expect(chips.balance == 1240 && chips.paid == 2 && chips.of == 5 && chips.left == 3 && chips.streak == 3)
    #expect(!chips.preview)
    // a spend (an emote bought) is listed too (web #482)
    #expect(chips.recent.count == 4)
    #expect(
      chips.recent[0]
        == ChipsPayment(
          at: 3, amount: 36, kind: .match(opponent: "club", won: true, parts: .init(played: 10, won: 10, standing: 6, streak: 10))))
    #expect(chips.recent[1] == ChipsPayment(at: 2, amount: -250, kind: .emote(id: "wave")))
    #expect(chips.recent[2].kind == .badge(id: "double", level: "club"))
    // paid is held within the day's matches
    #expect(MyChips(balance: 0, paid: 9).paid == 5 && MyChips(balance: 0, paid: -1).paid == 0)
  }

  @Test func theWordsAreTheWebs() throws {
    #expect(ChipsWords.balance(1240) == "1,240 chips" && ChipsWords.balance(1) == "1 chip")
    #expect(ChipsWords.today(MyChips(balance: 0, paid: 0)) == "5 matches today earn chips.")
    #expect(ChipsWords.today(MyChips(balance: 0, paid: 2)) == "3 more matches earn chips today.")
    #expect(ChipsWords.today(MyChips(balance: 0, paid: 4)) == "1 more match earns chips today.")
    #expect(ChipsWords.today(MyChips(balance: 0, paid: 5)) == "All five down. More at midnight.")
    #expect(ChipsWords.today(MyChips(balance: 0, paid: 3, of: 3)) == "All down. More at midnight.")
    #expect(ChipsWords.streakLine(MyChips(balance: 0, paid: 0, streak: 1)) == nil)
    #expect(ChipsWords.streakLine(MyChips(balance: 0, paid: 0, streak: 3)) == "3 wins in a row")
    #expect(ChipsWords.kubbs(3, 5) == "3 of 5 kubbs standing")
    #expect(ChipsWords.plus(1000) == "+1,000")
    #expect(ChipsWords.parts(.init(played: 10, won: 10, standing: 6, streak: 5)) == "10 played + 10 win + 6 standing + 5 streak")
    #expect(ChipsWords.parts(.init(played: 10)) == "10 played")

    let chips = try #require(MyChips.read(try JSONNode.parse(Self.answer)))
    let names = ["double": "Double"]
    #expect(ChipsWords.row(chips.recent[0]) { names[$0] } == ("Won against Club Bot", "10 played + 10 win + 6 standing + 10 streak"))
    #expect(ChipsWords.row(chips.recent[1], emoteName: { $0 == "wave" ? "Wave" : nil }) { names[$0] } == ("Bought Wave", ""))
    #expect(ChipsWords.row(chips.recent[1]) { names[$0] }.name == "Bought an emote")
    #expect(ChipsWords.amount(-250) == "\u{2212}250" && ChipsWords.amount(36) == "+36")
    #expect(ChipsWords.row(chips.recent[2]) { names[$0] } == ("Double badge, Club", ""))
    // no opponent named reads as a Beginner Bot, as on the web
    #expect(ChipsWords.row(chips.recent[3]) { names[$0] }.name == "Played Beginner Bot")
    // a TestFlight build's match (web #476)
    #expect(ChipsWords.parts(.init(played: 10, won: 10, beta: 7)) == "10 played + 10 win + 7 beta bonus")
    let beta = try #require(
      MyChips.read(
        try JSONNode.parse(#"{"balance":1,"recent":[{"at":1,"kind":"match","amount":27,"parts":{"played":10,"won":10,"beta":7}}]}"#)))
    #expect(beta.recent[0].kind == .match(opponent: nil, won: false, parts: .init(played: 10, won: 10, beta: 7)))
    let person = ChipsPayment(at: 0, amount: 10, kind: .match(opponent: "person", won: false, parts: .init(played: 10)))
    #expect(ChipsWords.row(person) { _ in nil }.name == "Played a player")
    let one = ChipsPayment(at: 0, amount: 50, kind: .badge(id: "firstHundred", level: "one"))
    #expect(ChipsWords.row(one) { _ in "First 100" }.name == "First 100 badge, Got it")
  }

  @Test func onlyTheRecordingReceiptCanSupplyThePayment() throws {
    let answer = try JSONNode.parse(#"{"reward":{"amount":40,"balance":1240,"preview":true}}"#)
    let paid = try #require(MatchReceipt.read(answer))
    #expect(paid.amount == 40 && paid.balance == 1240 && paid.preview)
    for text in [#"{"recent":[{"amount":40}]}"#, #"{"reward":{"amount":0,"balance":30}}"#, #"{"reward":{"amount":1}}"#] {
      let node = try JSONNode.parse(text)
      #expect(MatchReceipt.read(node) == nil)
    }
    #expect(ChipsWords.paid(40) == "+40 chips" && ChipsWords.number(1240) == "1,240")
  }

  @Test func shownWhileTheSwitchIsOnOrForAPreviewAccount() throws {
    let plain = MyChips(balance: 10, paid: 1)
    let preview = MyChips(balance: 10, paid: 1, preview: true)
    #expect(!plain.shown(switchOn: false) && plain.shown(switchOn: true))
    #expect(preview.shown(switchOn: false))
    let file = #"{"schema":1,"social":{"accounts":true,"badges":true,"chips":false}}"#
    let off = try #require(RemoteSettings.parse(Data(file.utf8)))
    #expect(!off.socialOn(.chips))
    let on = try #require(RemoteSettings.parse(Data(#"{"schema":1,"social":{"chips":true}}"#.utf8)))
    #expect(on.socialOn(.chips))
  }

  @Test func signedOutOrBadgesOffIsNoChips() async throws {
    for answer in [#"{"error":"signed-out"}"#, #"{"error":"badges-off"}"#] {
      let calls = ChipsCalls { _, _, _ in throw PitchError((try JSONNode.parse(answer))["error"]!.string!) }
      #expect(try await calls.mine() == nil)
    }
    let calls = ChipsCalls { path, method, _ in
      #expect(path == "account/chips" && method == "GET")
      return try JSONNode.parse(Self.answer)
    }
    #expect(try await calls.mine()?.balance == 1240)
  }

  @Test func everySignedInCallCarriesTheTimeZone() async throws {
    #expect(ChipsZone.name(TimeZone(identifier: "America/Chicago")!) == "America/Chicago")
    let fake = FakeAccountAPI()
    let session = MemoryAccountSession()
    let api = AccountAPI(base: base, appVersion: "3.0.0", session: session, fetch: fake.fetch)
    fake.answers["GET /api/account/chips"] = .init(body: Self.answer)
    // signed out: no zone
    _ = try? await api.send("account/chips")
    #expect(fake.requests[0].value(forHTTPHeaderField: ChipsZone.header) == nil)
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.token")
    _ = try await api.send("account/chips")
    #expect(fake.requests[1].value(forHTTPHeaderField: ChipsZone.header) == ChipsZone.name())
    fake.answers["POST /api/game"] = .init(body: #"{"ok":true}"#)
    _ = try await api.send("game", method: "POST", body: .object([("g", .object([]))]))
    #expect(fake.requests[2].value(forHTTPHeaderField: ChipsZone.header) == ChipsZone.name())
  }

  @Test func aSignedInShareCarriesTheTimeZoneAndAGuestsDoesNot() async throws {
    let fake = FakeAPI(#"{"code":"abcdefgh23"}"#)
    let message = #"{"g":{"v":1}}"#
    _ = try? await fake.api.share(JSONText(message), cookie: "tw_session=AAAAAAAAAAAAAAAA.token")
    _ = try? await fake.api.share(JSONText(message))
    #expect(fake.requests[0].value(forHTTPHeaderField: ChipsZone.header) == ChipsZone.name())
    #expect(fake.requests[1].value(forHTTPHeaderField: ChipsZone.header) == nil)
  }

  // Today's kubbs fall as they are shown (web 3.1.29, src/ui/chips.js and
  // tests/ui/chips.test.mjs): each match paid since the device last showed the five, once,
  // in the order they were paid
  @Test func theDaysEndIsRead() throws {
    let chips = try #require(MyChips.read(try JSONNode.parse(Self.answer)))
    #expect(chips.until == 1_765_778_400_000)
    #expect(MyChips(balance: 0, paid: 0).until == nil)
  }

  @Test func theKubbsAMatchPaidFallOnceAsTheFiveAreNextShown() {
    let day = 1_765_900_000_000.0
    func today(_ paid: Int) -> MyChips { MyChips(balance: 0, paid: paid, until: day) }
    typealias Seen = KubbsFall.Seen
    // nothing kept: every match paid today falls, the first paid first
    #expect(KubbsFall.toFall(today(2), seen: nil) == [4, 3])
    #expect(KubbsFall.toFall(today(0), seen: nil) == [])
    // one more paid since the device showed 2
    #expect(KubbsFall.toFall(today(3), seen: Seen(until: day, paid: 2)) == [2])
    // already shown: nothing falls again
    #expect(KubbsFall.toFall(today(3), seen: Seen(until: day, paid: 3)) == [])
    // a new day counts from none
    #expect(KubbsFall.toFall(today(1), seen: Seen(until: day - 86_400_000, paid: 5)) == [4])
    // all five down
    #expect(KubbsFall.toFall(today(5), seen: Seen(until: day, paid: 4)) == [0])
    // an answer without the day's end: nothing falls
    #expect(KubbsFall.toFall(MyChips(balance: 0, paid: 2), seen: nil) == [])
    #expect(KubbsFall.toFall(nil, seen: nil) == [])
  }

  @Test func theCountShownIsKeptOnTheDevice() throws {
    let store = try #require(UserDefaults(suiteName: "kubbs-fall-\(UUID().uuidString)"))
    #expect(KubbsFall.seen(store) == nil)
    let shown = MyChips(balance: 0, paid: 2, until: 77)
    KubbsFall.see(shown, store)
    #expect(KubbsFall.seen(store) == KubbsFall.Seen(until: 77, paid: 2))
    #expect(KubbsFall.toFall(shown, seen: KubbsFall.seen(store)) == [])
    // nothing kept from an answer without the day's end
    KubbsFall.see(MyChips(balance: 0, paid: 4), store)
    #expect(KubbsFall.seen(store) == KubbsFall.Seen(until: 77, paid: 2))
  }

  @Test func theFallsTimingsAreTheWebs() {
    #expect(KubbsFall.key == "chipsKubbsSeen")
    #expect(KubbsFall.waitMs == 400 && KubbsFall.eachMs == 250 && KubbsFall.fallMs == 650)
    #expect(KubbsFall.delayMs(0) == 400 && KubbsFall.delayMs(1) == 650)
    #expect(KubbsFall.totalMs(2) == 400 + 250 + 650 && KubbsFall.totalMs(0) == 0)
  }

  @Test func aKubbStandsRocksBackTipsRightBouncesAndLiesDown() {
    // the web's @keyframes kubb-fall, pivoting on the down kubb's bottom left corner
    func pose(_ p: Double) -> KubbsFall.Pose { KubbsFall.pose(atMs: p * KubbsFall.fallMs) }
    #expect(pose(0) == .init(degrees: -90, x: 10, down: 0))
    #expect(KubbsFall.pose(atMs: -100) == pose(0), "before its turn it stands")
    #expect(pose(0.12) == .init(degrees: -97, x: 10, down: 0))
    #expect(pose(0.70) == .init(degrees: 0, x: 2, down: 0))
    #expect(abs(pose(0.82).degrees + 9) < 1e-9 && abs(pose(0.82).x) < 1e-9)
    #expect(pose(1) == .init(degrees: 0, x: 0, down: 1))
    #expect(KubbsFall.pose(atMs: 5_000) == pose(1), "after it, it lies down")
    // tipping over speeds up (ease-in): less than half way at half the time
    #expect(pose(0.41).degrees < -97 + 97 / 2)
    // the colours go to the down kubb's only from 70%
    #expect(pose(0.6).down == 0 && pose(0.85).down > 0 && pose(0.85).down < 1)
  }

  @Test func theCssTimingFunctionsAreSolved() {
    #expect(CubicBezier.linear(0.3) == 0.3)
    #expect(abs(CubicBezier.easeIn(0.5) - 0.3153) < 0.001)
    #expect(abs(CubicBezier.easeOut(0.5) - 0.6847) < 0.001)
    #expect(CubicBezier(0.3, 1.6, 0.5, 1)(0.6) > 1, "an overshoot runs past the end")
    #expect(CubicBezier.easeIn(0) == 0 && CubicBezier.easeIn(1) == 1)
  }

  /// A pitch match's payment names its pitch and match (web 3.2.23): the end card takes
  /// only that one, never the newest match payment, which may be a match before it
  /// verified late (Codex on throwingwood-web #552).
  @Test func aPitchMatchsPaymentIsFoundByItsPitchAndNumber() async throws {
    let answer = #"""
      {"balance":1300,"today":{"paid":3,"of":5},"recent":[
        {"at":9,"kind":"match","amount":20,"pitch":"nkuduy7c26yy","n":1,"opponent":"person","won":true},
        {"at":8,"kind":"match","amount":10,"opponent":"club","won":false},
        {"at":7,"kind":"match","amount":30,"pitch":"nkuduy7c26yy","n":2,"opponent":"person","won":true},
        {"at":6,"kind":"match","amount":0,"pitch":"other1234567","n":1}
      ]}
      """#
    let chips = try #require(MyChips.read(try JSONNode.parse(answer)))
    #expect(chips.recent[0].pitch == "nkuduy7c26yy" && chips.recent[0].n == 1)
    #expect(chips.recent[1].pitch == nil && chips.recent[1].n == nil)
    #expect(PitchChips.payment(in: chips, pitch: "nkuduy7c26yy", n: 2)! == (30, 1300))
    #expect(PitchChips.payment(in: chips, pitch: "nkuduy7c26yy", n: 1)! == (20, 1300))
    // nothing paid (the sixth match of the day), another pitch, or not there yet
    #expect(PitchChips.payment(in: chips, pitch: "other1234567", n: 1) == nil)
    #expect(PitchChips.payment(in: chips, pitch: "nkuduy7c26yy", n: 3) == nil)

    // asked until the payment is there: a refused call, then not yet, then paid
    var asked = 0
    let unpaid = MyChips(balance: 1270, paid: 2)
    let paid = await PitchChips.paid(pitch: "nkuduy7c26yy", n: 2, sleep: { _ in }) {
      asked += 1
      if asked == 1 { throw PitchError("closed") }
      return asked == 2 ? unpaid : chips
    }
    #expect(asked == 3)
    #expect(paid?.amount == 30 && paid?.balance == 1300)

    // never paid: every wait asked, then nil; signed out: nil at once
    asked = 0
    #expect(await PitchChips.paid(pitch: "nkuduy7c26yy", n: 3, sleep: { _ in }) { asked += 1; return chips } == nil)
    #expect(asked == PitchChips.waits.count)
    asked = 0
    #expect(await PitchChips.paid(pitch: "nkuduy7c26yy", n: 2, sleep: { _ in }) { asked += 1; return nil } == nil)
    #expect(asked == 1)
    // the card no longer this match's: nothing more is asked
    asked = 0
    #expect(
      await PitchChips.paid(pitch: "nkuduy7c26yy", n: 2, sleep: { _ in }, still: { false }) { asked += 1; return chips } == nil)
    #expect(asked == 0)
  }
}

extension ChipsTests {
  @Test func exactPitchReceiptChecksTheOwnerAndStopsAtTheFirstFinalReply() async {
    for status in ["unpaid", "paid"] {
      var checks = 0
      let calls = ChipsCalls { path, method, body in
        #expect(path == "account/chips/match" && method == "POST")
        #expect(body == .object([
          ("forAccount", .string("self")), ("pitch", .string("nkuduy7c26yy")), ("made", .int(42)), ("n", .int(2)),
        ]))
        return try JSONNode.parse(#"{"status":"\#(status)","amount":14,"balance":42,"preview":true}"#)
      }
      let answer = await PitchChips.receipt(
        calls: calls, owner: "self", pitch: "nkuduy7c26yy", made: 42, n: 2, waits: [0, 0],
        still: { checks += 1; return true })
      #expect(checks == 2)
      #expect(answer?.amount == (status == "paid" ? 14 : nil))
      checks = 0
      let stale = await PitchChips.receipt(
        calls: calls, owner: "self", pitch: "nkuduy7c26yy", made: 42, n: 2, waits: [0, 0],
        still: { checks += 1; return checks == 1 })
      #expect(stale == nil && checks == 2)
    }
  }
}

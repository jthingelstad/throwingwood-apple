import Foundation
import Testing

@testable import KubbPitch

/// Chips (3.0): `account/chips` read as the web's src/ui/chips.js reads it, the words of
/// its CHIPS_TEXT, the switch, and the time zone on every signed-in call.
@Suite @MainActor struct ChipsTests {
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

  @Test func theAnswerIsReadAsTheWebReadsIt() throws {
    let chips = try #require(MyChips.read(try JSONNode.parse(Self.answer)))
    #expect(chips.balance == 1240 && chips.paid == 2 && chips.of == 5 && chips.left == 3 && chips.streak == 3)
    #expect(!chips.preview)
    // a spend (an emote) is not a kind this build lists
    #expect(chips.recent.count == 3)
    #expect(
      chips.recent[0]
        == ChipsPayment(
          at: 3, amount: 36, kind: .match(opponent: "club", won: true, parts: .init(played: 10, won: 10, standing: 6, streak: 10))))
    #expect(chips.recent[1].kind == .badge(id: "double", level: "club"))
    // paid is held within the day's matches
    #expect(MyChips(balance: 0, paid: 9).paid == 5 && MyChips(balance: 0, paid: -1).paid == 0)
  }

  @Test func theWordsAreTheWebs() throws {
    #expect(ChipsWords.balance(1240) == "1,240 chips" && ChipsWords.balance(1) == "1 chip")
    #expect(ChipsWords.today(MyChips(balance: 0, paid: 0)) == "Your next 5 matches today earn chips.")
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
    #expect(ChipsWords.row(chips.recent[1]) { names[$0] } == ("Double badge, Club", ""))
    // no opponent named reads as a Beginner Bot, as on the web
    #expect(ChipsWords.row(chips.recent[2]) { names[$0] }.name == "Played Beginner Bot")
    let person = ChipsPayment(at: 0, amount: 10, kind: .match(opponent: "person", won: false, parts: .init(played: 10)))
    #expect(ChipsWords.row(person) { _ in nil }.name == "Played a player")
    let one = ChipsPayment(at: 0, amount: 50, kind: .badge(id: "firstHundred", level: "one"))
    #expect(ChipsWords.row(one) { _ in "First 100" }.name == "First 100 badge, Got it")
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
}

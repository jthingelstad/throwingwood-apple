import Foundation
import Testing

@testable import KubbPitch

/// Home's one call (HomeCall.swift): what it answers is asked for by nothing else.
@MainActor @Suite struct HomeCallTests {
  let base = URL(string: "http://127.0.0.1:8798/api/")!
  static let answer = #"""
    {"account":{"id":"AAAAAAAAAAAAAAAA","email":"player@example.com","newsletter":false,
      "card":{"name":"Mighty Maple","king":"snow","city":null},"created":1},"here":true,
     "modes":{"engine":"4.1","public":["baseball","power","speed"],"disabled":["speed"],"beta":[]},
     "backyard":{"code":"g7dxyju4dx63","tag":"#QK6WAMEG","hidden":false,"backyard":true},
     "chips":{"balance":941,"today":{"paid":0,"of":5,"until":null},"streak":2,"recent":[],"news":[]},
     "badges":{"badges":[],"levels":0},"modeBadges":{"badges":[]},"pitches":[],
     "games":{"kubb":{"games":[],"next":null},"power":{"games":[],"next":null},
       "baseball":null,"speed":{"games":[],"next":null}}}
    """#

  private func made(_ fake: FakeAccountAPI, fetch: AccountAPI.Fetch? = nil) -> AccountAPI {
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "kept")
    // a clock that stands still: a busy machine once took minutes over one of these
    let clock = Date(timeIntervalSince1970: 1_800_000_000)
    return AccountAPI(base: base, appVersion: "4.0.1", session: session, kept: KeptAnswers(now: { clock }),
                      fetch: fetch ?? fake.fetch)
  }

  @Test func oneCallAnswersEverythingHomeReads() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account/home"] = .init(body: Self.answer)
    fake.answers["GET /api/account/games"] = .init(body: #"{"games":[],"next":null}"#)
    let api = made(fake)
    var modes: JSONNode?
    api.homeModes = { modes = $0 }
    #expect(try await api.home()?.card?.name == "Mighty Maple")
    #expect(modes?["disabled"]?.items.first?.string == "speed")
    #expect(try await ChipsCalls(send: api.keptSend()).mine(every: true)?.balance == 941)
    #expect(try await BadgeCalls(send: api.keptSend()).mine() != nil)
    _ = try await api.modeBadges()
    #expect(try await api.accountPitches().isEmpty)
    #expect(try await api.games().games.isEmpty)
    #expect(try await api.backyard() == OwnBackyard(code: "g7dxyju4dx63", tag: "#QK6WAMEG", hidden: false))
    _ = try await api.keptRead(AccountAPI.gamesKey("power"), young: true)
    #expect(api.takeNews()?.gifts.isEmpty == true && api.takeNews() == nil, "the gifts are taken once")
    #expect(fake.requests.count == 1, "nothing but the Home call")
    // a part the api could not read is asked for by itself
    _ = try await api.keptRead(AccountAPI.gamesKey("baseball"), young: true)
    #expect(fake.requests.count == 2 && fake.requests[1].url?.query == "variant=baseball")
  }

  @Test func thePitchsCardLeavesTheAnswersKept() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account/home"] = .init(body: Self.answer)
    fake.answers["POST /api/account/card-token"] = .init(body: #"{"card":"tw1.x","expires":4102444800000}"#)
    let api = made(fake)
    _ = try await api.home()
    _ = try await api.cardToken()
    _ = try await ChipsCalls(send: api.keptSend()).mine(every: true)
    #expect(fake.requests.count == 2)
  }

  @Test func anApiWithNoHomeCallIsAskedForTheAccount() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account"] = .init(body: accountJSON)
    #expect(try await made(fake).home()?.id == "AAAAAAAAAAAAAAAA")
    #expect(fake.requests.map { $0.url!.lastPathComponent } == ["home", "account"])
  }

  @Test func hidingTheBackyardIsKept() async throws {
    let fake = FakeAccountAPI()
    fake.answers["PUT /api/account/backyard"] = .init(body: ##"{"backyard":{"code":"g7dxyju4dx63","tag":"#QK6WAMEG","hidden":true}}"##)
    let api = made(fake)
    #expect(try await api.hideBackyard(true)?.hidden == true)
    #expect(try await api.backyard()?.hidden == true)
    #expect(fake.requests.count == 1)
  }

  /// The language is sent right after Home's answer, and leaves it; a write that does
  /// change something forgets it, and the Backyard is Home's to name again.
  @Test func theBackyardIsHomesAnswerAlone() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account/home"] = .init(body: Self.answer)
    let api = made(fake)
    _ = try await api.home()
    api.kept.afterWrite(call: "account/language", method: "PUT", answer: nil)
    #expect(try await api.backyard()?.code == "g7dxyju4dx63")
    #expect(fake.requests.count == 1)
    api.kept.afterWrite(call: "account/card", method: "PUT", answer: nil)
    #expect(try await api.backyard()?.code == "g7dxyju4dx63")
    #expect(fake.requests.map { $0.url!.lastPathComponent } == ["home", "home"])
  }

  /// A purchase answered while Home was on its way: Home's older balance is not kept over it.
  @Test func aHomeAnswerAWriteOvertookIsAskedAgain() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account/home"] = .init(body: Self.answer)
    final class Purchase { var api: AccountAPI? }
    let purchase = Purchase()
    let api = made(fake) { @MainActor request in
      let answer = try await fake.fetch(request)
      purchase.api?.kept.afterWrite(call: "account/emotes", method: "POST", answer: nil)
      purchase.api = nil
      fake.answers["GET /api/account/home"] = .init(body: Self.answer.replacingOccurrences(of: "941", with: "691"))
      return answer
    }
    purchase.api = api
    _ = try await api.home()
    #expect(api.kept.peek(ChipsCalls.every)?["balance"]?.int == 691)
    #expect(fake.requests.count == 2)
  }
}

import Foundation
import Testing

@testable import KubbPitch

/// Gifts (3.2): `account/news` read as the web's src/net/news.js reads it, the card's
/// choice of what to show (gift.jsx giftView), its words, and the two calls.
@Suite @MainActor struct GiftsTests {
  let base = URL(string: "http://127.0.0.1:8798/api/")!

  nonisolated static let answer = #"""
    {"news":[
      {"id":"christmas-2026","kind":"gift","chips":1000,"emote":null,"title":"Merry Christmas","message":"A thousand chips from us.","at":1766642400000},
      {"id":"popcorn-day","kind":"gift","chips":0,"emote":"popcorn-kubb","title":"Popcorn","message":"Enjoy the show.","at":1766642500000},
      {"id":"Bad Id","kind":"gift","chips":5,"title":"x","message":"y","at":1},
      {"id":"empty-gift","kind":"gift","chips":0,"emote":null,"title":"x","message":"y","at":1},
      {"id":"later-news","kind":"badge","chips":5,"title":"x","message":"y","at":1}
    ],"balance":1240}
    """#

  @Test func theAnswerIsReadAsTheWebReadsIt() throws {
    let news = try #require(GiftNews.read(try JSONNode.parse(Self.answer)))
    // a bad id, a gift of nothing and a kind this build does not know are left out
    #expect(news.gifts.map(\.id) == ["christmas-2026", "popcorn-day"])
    #expect(news.balance == 1240)
    #expect(
      news.gifts[0]
        == Gift(
          id: "christmas-2026", chips: 1000, emote: nil, title: "Merry Christmas", message: "A thousand chips from us.",
          at: 1_766_642_400_000))
    #expect(news.gifts[1].emote == "popcorn-kubb" && news.gifts[1].chips == 0)
    #expect(GiftNews.read(try JSONNode.parse(#"{"news":[],"balance":3}"#)) == GiftNews(gifts: [], balance: 3))
    #expect(GiftNews.read(try JSONNode.parse(#"{}"#))?.gifts == [])
  }

  @Test func idsAreTheApisSlugs() {
    #expect(Gift.isId("christmas-2026") && Gift.isId("a") && Gift.isId(String(repeating: "a", count: 24)))
    #expect(!Gift.isId("") && !Gift.isId("-x") && !Gift.isId("Xmas") && !Gift.isId("a b"))
    #expect(!Gift.isId(String(repeating: "a", count: 25)) && !Gift.isId("café"))
  }

  @Test func theCardShowsChipsAnEmoteOrAList() {
    let chips = Gift(id: "c", chips: 1000, title: "Merry Christmas", message: "A thousand chips.")
    let emote = Gift(id: "e", chips: 0, emote: "popcorn-kubb", message: "Enjoy.")
    let both = Gift(id: "b", chips: 50, emote: "popcorn-kubb")
    let unknown = Gift(id: "u", chips: 0, emote: "not-in-catalog")
    let known: (String) -> Bool = { $0 == "popcorn-kubb" }

    #expect(GiftView.of([], known: known, locker: true) == nil)

    let one = GiftView.of([chips], known: known, locker: true)
    #expect(one?.kind == .chips && one?.go == .shop && one?.chips == true && one?.many == false)
    #expect(one?.ids == ["c"])

    // an emote gift sends the player to the Locker, where it shows
    let e = GiftView.of([emote], known: known, locker: true)
    #expect(e?.kind == .emote && e?.go == .locker && e?.chips == false)
    #expect(GiftView.of([both], known: known, locker: true)?.chips == true)
    // an emote the catalog does not know, with chips, reads as a chips gift; with none it waits
    let u = GiftView.of([Gift(id: "u", chips: 50, emote: "not-in-catalog")], known: known, locker: true)
    #expect(u?.kind == .chips && u?.items.first?.emote == nil)
    #expect(GiftView.of([unknown], known: known, locker: true) == nil)
    #expect(GiftView.of([chips, unknown], known: known, locker: true)?.ids == ["c"])
    // no catalog: every gift with an emote waits, and is not among those marked seen
    #expect(GiftView.of([emote], known: nil, locker: true) == nil)
    #expect(GiftView.of([both], known: nil, locker: true) == nil)
    let held = GiftView.of([chips, emote, both], known: nil, locker: true)
    #expect(held?.kind == .chips && held?.ids == ["c"])

    let many = GiftView.of([chips, emote], known: known, locker: true)
    #expect(many?.kind == .several && many?.go == .shop && many?.many == true && many?.ids == ["c", "e"])

    // no Locker (emotes off): GOT IT, whatever it is
    #expect(GiftView.of([chips], known: known, locker: false)?.go == .ok)
    #expect(GiftView.of([emote], known: known, locker: false)?.go == .ok)
    #expect(GiftView.of([chips, emote], known: known, locker: false)?.go == .ok)
  }

  @Test func theHomeAsksAgainOnAReturnAtMostEveryFiveMinutes() {
    let t = Date(timeIntervalSince1970: 1_766_642_400)
    var asks = GiftAsks()
    // #expect cannot call a mutating method itself
    func start(_ id: String, _ now: Date) -> Bool { asks.start(id, now: now) }
    #expect(start("a", t))
    // out, or its card waits or shows: not asked, however long
    #expect(!start("a", t + 900))
    asks.done("a")
    #expect(!start("a", t + 299))
    #expect(start("a", t + 300))
    // a failed ask: the next return asks at once
    asks.done("a", retry: true)
    #expect(start("a", t + 301))
    // an emote held back while the card shows the other gifts: asked once it closes
    asks.retry("a")
    #expect(!start("a", t + 302))
    asks.done("a")
    #expect(start("a", t + 303))
    // another account asks at once, and the first one's late answer does not free it
    #expect(start("b", t + 304))
    asks.done("a", retry: true)
    #expect(!start("b", t + 900))
    asks.done("b")
    #expect(!start("b", t + 305))
    // a clock set back does not hold it
    #expect(start("b", t))
  }

  @Test func theWordsAreTheWebs() {
    #expect(GiftWords.band == "A GIFT FROM THROWING WOOD" && GiftWords.bandMany == "GIFTS FROM THROWING WOOD")
    #expect(GiftWords.chips(1000) == "+1,000 chips" && GiftWords.chips(1) == "+1 chip")
    #expect(GiftWords.go(.shop) == "OPEN THE SHOP" && GiftWords.go(.locker) == "SEE IT IN THE LOCKER")
    #expect(GiftWords.go(.ok) == "GOT IT" && GiftWords.later == "LATER")
    #expect(GiftWords.newEmote == "A new emote" && GiftWords.several == "While you were away")
    let item = GiftView.Item(id: "c", chips: 5, emote: nil, title: "Merry Christmas", message: "From us.")
    #expect(GiftWords.note(item) == "Merry Christmas. From us.")
    #expect(GiftWords.note(GiftView.Item(id: "c", chips: 5, emote: nil, title: "", message: "From us.")) == "From us.")
    // one emote's headline: the gift's title, else A new emote
    #expect(GiftWords.headline(item) == "Merry Christmas")
    #expect(GiftWords.headline(GiftView.Item(id: "c", chips: 0, emote: "e", title: "", message: "")) == "A new emote")
    #expect(GiftWords.balanceSpoken(1240) == "Your chips, 1,240")
  }

  @Test func aGiftIsAChipsRow() throws {
    let node = try JSONNode.parse(
      #"{"balance":1,"today":{"paid":0,"of":5},"recent":[{"at":2,"kind":"gift","amount":1000,"gift":"christmas-2026","emote":"popcorn-kubb"},{"at":1,"kind":"gift","amount":500,"gift":"b","emote":null}]}"#
    )
    let chips = try #require(MyChips.read(node))
    #expect(chips.recent.map(\.kind) == [.gift(id: "christmas-2026", emote: "popcorn-kubb"), .gift(id: "b", emote: nil)])
    #expect(ChipsWords.row(chips.recent[0], emoteName: { $0 == "popcorn-kubb" ? "Popcorn" : nil }) { _ in nil } == ("A gift", "With Popcorn"))
    #expect(ChipsWords.row(chips.recent[1]) { _ in nil } == ("A gift", ""))
  }

  @Test func theCallsAskAndMarkSeen() async throws {
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account/news"] = .init(body: Self.answer)
    fake.answers["POST /api/account/news/seen"] = .init(body: #"{"news":[],"balance":1240}"#)
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    let kept = KeptAnswers(now: { stopped })
    let api = AccountAPI(base: base, appVersion: "3.2.0", session: session, kept: kept, fetch: fake.fetch)
    let calls = NewsCalls(send: { path, method, body in try await api.send(path, method: method, body: body) })

    #expect(try await calls.mine()?.gifts.count == 2)
    let after = try await calls.seen(["christmas-2026", "Bad Id", "popcorn-day"])
    #expect(after == GiftNews(gifts: [], balance: 1240))
    let sent = try #require(fake.requests.last)
    #expect(sent.httpMethod == "POST" && sent.url?.path == "/api/account/news/seen")
    let body = try JSONNode.parse(String(decoding: try #require(sent.httpBody), as: UTF8.self))
    // only ids the api could have given are sent
    #expect(body["ids"]?.items.compactMap(\.string) == ["christmas-2026", "popcorn-day"])
    // nothing to mark: nothing sent
    let count = fake.requests.count
    #expect(try await calls.seen([]) == nil)
    #expect(fake.requests.count == count)
  }

  @Test func signedOutOrBadgesOffIsNoNews() async throws {
    for (status, code) in [(401, "signed-out"), (503, "badges-off")] {
      let fake = FakeAccountAPI()
      fake.answers["GET /api/account/news"] = .init(status: status, body: #"{"error":"\#(code)","message":"no"}"#)
      let session = MemoryAccountSession()
      session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
      let api = AccountAPI(base: base, appVersion: "3.2.0", session: session, kept: KeptAnswers(now: { stopped }), fetch: fake.fetch)
      let calls = NewsCalls(send: { path, method, body in try await api.send(path, method: method, body: body) })
      #expect(try await calls.mine() == nil)
    }
    // any other failure is thrown, for the home to show nothing
    let fake = FakeAccountAPI()
    fake.answers["GET /api/account/news"] = .init(status: 500, body: #"{"error":"failed","message":"no"}"#)
    let session = MemoryAccountSession()
    session.save(name: "tw_session", value: "AAAAAAAAAAAAAAAA.tokentokentoken")
    let api = AccountAPI(base: base, appVersion: "3.2.0", session: session, kept: KeptAnswers(now: { stopped }), fetch: fake.fetch)
    let calls = NewsCalls(send: { path, method, body in try await api.send(path, method: method, body: body) })
    await #expect(throws: PitchError.self) { try await calls.mine() }
  }
}

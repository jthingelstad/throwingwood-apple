import CryptoKit
import Foundation
import Testing

@testable import KubbPitch

/// Emotes (3.0), the parts with no drawing: the served catalog read as the web's
/// `readCatalog` reads it, the account's calls, the rules the picker, the shop and the
/// pitch share (the web's src/net/emotes.js), the words, the catalog and art kept on the
/// device (`EmoteStore`), and the wire (PROTOCOL.md section 5 "emote").
@Suite(.tags(.everyChange)) @MainActor struct EmotesTests {
  nonisolated static let site = URL(string: "http://127.0.0.1:4322/art/emotes/catalog.json")!

  // MARK: The catalog

  @Test func theServedCatalogIsReadWhole() throws {
    let url = try #require(Bundle.module.url(forResource: "emotes-catalog", withExtension: "json", subdirectory: "Fixtures"))
    let cat = try #require(EmoteCatalog.read(try Data(contentsOf: url), url: Self.site))
    #expect(cat.list.count == 72)
    #expect(cat.free == EmoteFixture.free, "the free eight, in catalog order")
    #expect(cat.revision == "ce296637abed")
    let crying = try #require(cat.emote("crying-baton"))
    #expect(crying.anim.absoluteString == "http://127.0.0.1:4322/art/emotes/animations/crying-baton.bbb679553be6.png")
    #expect(crying.still.absoluteString == "http://127.0.0.1:4322/art/emotes/stills/crying-baton.4cec54e92cae.png")
    #expect(crying.sha256?.count == 64 && crying.bytes == 762_902 && crying.ms == 2500)
    #expect(crying.tier == "beginner" && !crying.flag && crying.free)
    let flag = try #require(cat.emote("flag-se"))
    #expect(flag.flag && flag.tier == nil && !flag.free)
    #expect(cat.shells[.far]?.lastPathComponent == "bubble-opponent.png")
    #expect(cat.shells[.near]?.lastPathComponent == "bubble-you.png")
    #expect(cat.shells[.crowd]?.lastPathComponent == "bubble-spectator.png")
    // this catalog is older than the tail-free bubble: a list draws on the crowd's
    #expect(cat.listShell(for: crying)?.lastPathComponent == "bubble-spectator.png")
    #expect(cat.tierShells.isEmpty && cat.shell(.far, for: crying) == cat.shells[.far])
    #expect(cat.button.name == "Emotes" && cat.button.width == 40 && cat.button.height == 36)
    #expect(cat.button.url?.absoluteString == "http://127.0.0.1:4322/art/emotes/button.png")
    #expect(cat.chipIcon?.absoluteString == "http://127.0.0.1:4322/art/emotes/chips/inline.png")
    #expect(cat.board.width == 164 && cat.board.height == 124 && cat.playMs == 2500)
    // every tier the shop filters on is there
    for t in ["beginner", "club", "pro"] { #expect(cat.list.contains { $0.tier == t }) }
  }

  @Test func everyListDrawsTheTailFreeBubbleInItsTiersOutline() throws {
    let club = EmoteFixture.row("still-standing", n: 20, tier: "club")
    let cat = try #require(EmoteCatalog.read(EmoteFixture.json(extra: [club], tiered: true), url: Self.site))
    let base = "http://127.0.0.1:4322/art/emotes/bubbles/"
    let ready = try #require(cat.emote("ready")), pro = try #require(cat.emote("on-fire"))
    let flag = try #require(cat.emote("flag-se")), standing = try #require(cat.emote("still-standing"))
    // a list: Beginner and the flags the plain tail-free bubble, Pro its own
    #expect(cat.listShell(for: ready)?.absoluteString == base + "bubble-collection.png")
    #expect(cat.listShell(for: flag)?.absoluteString == base + "bubble-collection.png")
    #expect(cat.listShell(for: nil)?.absoluteString == base + "bubble-collection.png", "an empty favorite's place")
    #expect(cat.listShell(for: pro)?.absoluteString == base + "bubble-collection-pro.png")
    // a tier the map gives no collection bubble takes the plain one
    #expect(cat.listShell(for: standing)?.absoluteString == base + "bubble-collection.png")
    // the places: the tier's outline, each missing one from the plain set
    #expect(cat.shell(.far, for: standing)?.lastPathComponent == "bubble-opponent-club.png")
    #expect(cat.shell(.crowd, for: pro)?.lastPathComponent == "bubble-spectator-pro.png")
    #expect(cat.shell(.near, for: pro)?.lastPathComponent == "bubble-you.png", "Pro names no near bubble")
    #expect(cat.shell(.near, for: flag)?.lastPathComponent == "bubble-you.png")
    #expect(cat.shell(.far, for: ready)?.lastPathComponent == "bubble-opponent.png")
    // the device's cache keeps every bubble named
    let kept = Set(cat.allShells.map(\.lastPathComponent))
    for name in ["bubble-collection.png", "bubble-collection-pro.png", "bubble-you-club.png", "bubble-spectator-pro.png"] {
      #expect(kept.contains(name), "\(name)")
    }
    // a catalog with no bubble at all: the one served beside it, never none
    let bare = EmoteFixture.json().replacingOccurrences(
      of: #""bubbleShells":{"opponent":"bubbles/bubble-opponent.png","you":"bubbles/bubble-you.png","spectator":"bubbles/bubble-spectator.png"}"#,
      with: #""bubbleShells":{}"#)
    let none = try #require(EmoteCatalog.read(bare, url: Self.site))
    #expect(none.shells.isEmpty && none.listShell(for: none.emote("ready"))?.absoluteString == base + "bubble-collection.png")
  }

  @Test func aCatalogThisBuildCannotReadIsNone() throws {
    let good = EmoteFixture.json()
    #expect(EmoteCatalog.read(good, url: Self.site) != nil)
    #expect(EmoteCatalog.read(good.replacingOccurrences(of: #""schemaVersion":1"#, with: #""schemaVersion":2"#), url: Self.site) == nil)
    #expect(EmoteCatalog.read("not json", url: Self.site) == nil)
    #expect(EmoteCatalog.read(#"{"schemaVersion":1,"emotes":[]}"#, url: Self.site) == nil, "no emote left")
    #expect(EmoteCatalog.read(Data(count: EmoteCatalog.maxBytes + 1), url: Self.site) == nil)
  }

  @Test func anEmoteWhoseIdNumberOrArtIsWrongIsLeftOut() throws {
    let bad = [
      EmoteFixture.row("Upper", n: 30, tier: "club"),
      EmoteFixture.row("with space", n: 31, tier: "club"),
      EmoteFixture.row(String(repeating: "a", count: 41), n: 32, tier: "club"),
      EmoteFixture.row("ready", n: 33, tier: "club"),  // a second "ready"
      EmoteFixture.row("zero", n: 0, tier: "club"),
      #"{"id":"dots","n":34,"asset":"../x.png","still":"stills/dots.png"}"#,
      #"{"id":"slashes","n":35,"asset":"//evil.example/x.png","still":"stills/s.png"}"#,
      #"{"id":"scheme","n":36,"asset":"https://evil.example/x.png","still":"stills/s.png"}"#,
      #"{"id":"nostill","n":37,"asset":"animations/n.png"}"#,
      #"{"id":"oddtier","n":38,"tier":"legend","asset":"animations/o.png","still":"stills/o.png","durationMs":99999}"#,
    ]
    let cat = try #require(EmoteCatalog.read(EmoteFixture.json(extra: bad), url: Self.site))
    #expect(cat.list.count == 12, "\(cat.list.map(\.id))")
    #expect(cat.emote("ready")?.n == 14, "the first of an id is kept")
    let odd = try #require(cat.emote("oddtier"))
    #expect(odd.tier == nil && odd.ms == 10_000, "a tier it does not know is none; a long one is held at 10 s")
    #expect(odd.name == "oddtier" && odd.sha256 == nil && odd.bytes == nil)
    #expect(!cat.knows("dots") && !cat.knows("slashes") && !cat.knows("scheme"))
    #expect(EmoteCatalog.isId("flag-se") && !EmoteCatalog.isId("") && !EmoteCatalog.isId("a_b"))
  }

  // MARK: The rules

  @Test func whatIsMineIsReadAgainstTheCatalog() {
    let cat = EmoteFixture.catalog()
    let answer = MyEmotes(
      owned: ["side-eye-king", "gone-now"], fav: ["side-eye-king", "on-fire", "ready", "ready"],
      used: ["ready": 4, "gone-now": 9, "my-bad": 0])
    let m = EmoteRules.mine(cat, answer)
    #expect(m.owned == Set(EmoteFixture.free + ["side-eye-king"]), "the free eight always; an id it does not know never")
    #expect(m.fav == ["side-eye-king", "ready"], "only owned, once each")
    #expect(m.used == ["ready": 4])
    // nine favorites keep eight
    let many = MyEmotes(owned: ["side-eye-king"], fav: ["side-eye-king"] + EmoteFixture.free)
    #expect(EmoteRules.mine(cat, many).fav.count == 8)
  }

  /// The picker opens on the favorites, then pages of eight with every other emote owned,
  /// in the catalog's order (the web's `pickerPages`, web 3.2.22).
  @Test func thePickerPagesAreTheFavoritesThenEveryOtherOwnedEmote() {
    let cat = EmoteFixture.catalog()
    // nothing bought: the free eight on one page
    #expect(EmoteRules.pickerPages(cat, nil) == [EmoteFixture.free])
    let answer = MyEmotes(owned: ["side-eye-king", "on-fire", "flag-se"], fav: ["on-fire", "ready"])
    #expect(
      EmoteRules.pickerPages(cat, answer) == [
        ["on-fire", "ready"],
        ["crying-baton", "laughing-kubb", "my-bad", "crown-tip", "pitch-wave", "close-one", "heartwood", "side-eye-king"],
        ["flag-se"],
      ])
  }

  /// A watcher's emotes come in from the same side of the screen on every screen: the
  /// web's `crowdSide`, value for value (the expected sides are the web function's own).
  @Test func aWatchersSideIsTheWebs() {
    let sides: [(String, CrowdSide)] = [
      ("alice-member-0001", .left), ("bob-member-0001", .right), ("Watch_Member", .right),
      ("3f2b8c1e-9d4a-4e7b-8c2d-1a2b3c4d5e6f", .left), ("Ünïcode-🙂", .right), ("", .right),
    ]
    for (id, side) in sides { #expect(CrowdSide.of(id) == side, "\(id)") }
  }

  @Test func theCollectionIsTheFavoritesThenTheRestInCatalogOrder() {
    let cat = EmoteFixture.catalog()
    // no favorites: the free eight, the picker's and the Collection's top
    #expect(EmoteRules.quickEight(cat, nil) == EmoteFixture.free)
    #expect(EmoteRules.collectionOrder(cat, nil) == (EmoteFixture.free, []))
    let answer = MyEmotes(
      owned: ["side-eye-king", "on-fire", "flag-se"], fav: ["on-fire", "ready"],
      used: ["flag-se": 3, "my-bad": 3, "crying-baton": 7])
    let c = EmoteRules.collectionOrder(cat, answer)
    #expect(c.fav == ["on-fire", "ready"])
    // everything else owned in the catalog's order, whatever was used most
    #expect(
      c.rest == [
        "crying-baton", "laughing-kubb", "my-bad", "crown-tip", "pitch-wave", "close-one", "heartwood", "side-eye-king",
        "flag-se",
      ])
    #expect(EmoteRules.collectionOrder(nil, answer) == ([], []))
  }

  @Test func theShopIsWhatIsNotOwnedByTierThenFlags() throws {
    let extra = [
      EmoteFixture.row("still-standing", n: 20, tier: "club"), EmoteFixture.row("flag-no", n: 66, tier: nil, flag: true),
      EmoteFixture.row("big-stretch", n: 9, tier: "beginner"),
    ]
    let cat = try #require(EmoteCatalog.read(EmoteFixture.json(extra: extra), url: Self.site))
    let groups = EmoteRules.marketOrder(cat, MyEmotes(owned: ["flag-se"]))
    #expect(groups.map(\.tier) == ["beginner", "club", "pro", "flags"])
    #expect(groups.map(\.ids) == [["side-eye-king", "big-stretch"], ["still-standing"], ["on-fire"], ["flag-no"]])
    // a group with nothing left goes; all owned, none
    let most = EmoteRules.marketOrder(cat, MyEmotes(owned: ["side-eye-king", "big-stretch", "still-standing"]))
    #expect(most.map(\.tier) == ["pro", "flags"] && most.last?.ids == ["flag-se", "flag-no"])
    let all = MyEmotes(owned: cat.list.map(\.id))
    #expect(EmoteRules.marketOrder(cat, all).isEmpty && EmoteRules.marketOrder(nil, nil).isEmpty)
    let prices = EmotePrices(beginner: 250, club: 1000, pro: 2500, flags: 250)
    #expect(prices.of(cat.emote("flag-se")!) == 250 && prices.of(cat.emote("on-fire")!) == 2500)
  }

  @Test func aTapInTheCollectionTogglesAFavorite() {
    let owned = Set(EmoteFixture.free + ["on-fire"])
    #expect(EmoteRules.toggleFav([], "ready", owned: owned) == (["ready"], false))
    #expect(EmoteRules.toggleFav(["ready", "my-bad"], "ready", owned: owned) == (["my-bad"], false))
    #expect(EmoteRules.toggleFav(["ready"], "flag-se", owned: owned) == (["ready"], false), "not owned")
    let eight = EmoteFixture.free
    #expect(EmoteRules.toggleFav(eight, "on-fire", owned: owned) == (eight, true))
    #expect(EmoteRules.toggleFav(eight, "ready", owned: owned).fav.count == 7)

    let cat = EmoteFixture.catalog()
    // none chosen yet: the first tap starts from the free eight the picker shows
    let fresh = MyEmotes(owned: ["on-fire"])
    #expect(EmoteRules.tapFav(cat, fresh, "ready") == .save(EmoteFixture.free.filter { $0 != "ready" }))
    #expect(EmoteRules.tapFav(cat, fresh, "on-fire") == .full, "eight already")
    // one more goes at the end
    let three = MyEmotes(owned: ["on-fire"], fav: ["ready", "my-bad"])
    #expect(EmoteRules.tapFav(cat, three, "on-fire") == .save(["ready", "my-bad", "on-fire"]))
    // the last one stays: none would mean the free eight again
    let one = MyEmotes(owned: ["on-fire"], fav: ["on-fire"])
    #expect(EmoteRules.tapFav(cat, one, "on-fire") == .last)
    #expect(EmoteRules.tapFav(cat, one, "ready") == .save(["on-fire", "ready"]))
  }

  @Test func mostUsedIsTheTopThreeKnown() {
    let cat = EmoteFixture.catalog()
    let list = [
      EmoteCount(id: "ready", count: 2), EmoteCount(id: "gone-now", count: 50), EmoteCount(id: "my-bad", count: 5),
      EmoteCount(id: "heartwood", count: 2), EmoteCount(id: "on-fire", count: 0), EmoteCount(id: "close-one", count: 1),
    ]
    #expect(EmoteRules.topUsed(list, cat).map(\.id) == ["my-bad", "ready", "heartwood"], "equal counts keep the api's order")
    #expect(EmoteRules.topUsed(list, nil).map(\.id) == ["gone-now", "my-bad", "ready"], "no catalog: any well-made id")
    #expect(EmoteRules.topUsed([], cat).isEmpty)
  }

  @Test func aPlaceIsNearFarOrTheCrowd() {
    #expect(EmotePlace.of("A", near: "A") == .near)
    #expect(EmotePlace.of("B", near: "A") == .far)
    #expect(EmotePlace.of(nil, near: "B") == .crowd)
    #expect(EmotePlace.of("observer", near: "A") == .crowd)
  }

  @Test func theWordsAreTheWebs() throws {
    #expect(EmoteWords.collection == "Collection" && EmoteWords.market == "Shop")
    #expect(EmoteWords.favorites == "Favorites" && EmoteWords.favCount(5) == "5 of 8")
    #expect(EmoteWords.favHelp == "You send these in a match. Tap one to take it off.")
    #expect(EmoteWords.more == "More of yours" && EmoteWords.moreHelp == "Tap one to make it a favorite.")
    #expect(EmoteWords.noMore == "Get more in the Shop.")
    #expect(EmoteWords.favFull == "You have eight favorites. Take one off first.")
    #expect(EmoteWords.favLast == "Keep at least one favorite.")
    #expect(EmoteWords.owned == "Owned" && EmoteWords.short(1660) == "Need 1,660 more")
    #expect(EmoteWords.replay == "Replay")
    #expect(EmoteWords.card("Timber", 1000) == "Timber, 1,000 chips")
    #expect(EmoteWords.allBought == "You have every emote. Nice!")
    #expect(EmoteWords.price(2500) == "2,500" && EmoteWords.buy == "BUY")
    #expect(EmoteRules.marketTiers.map { EmoteWords.tiers[$0] } == ["Beginner", "Club", "Pro", "Flags"])
    #expect(EmoteWords.buyRefused("chips") == "Need more chips")
    #expect(EmoteWords.buyRefused("chips-off") == "Shop closed")
    #expect(EmoteWords.buyRefused("bad-emote") == "That did not work. Try again.")
    #expect(EmoteWords.balance(1) == "1 chip" && EmoteWords.balance(2500) == "2,500 chips")
    #expect(EmoteWords.times(1) == "1 time" && EmoteWords.times(1200) == "1,200 times")
    #expect(EmoteWords.tag("Happy Hazel", place: .far) == "HAPPY HAZEL")
    #expect(EmoteWords.tag("Lively Linden", place: .crowd) == "CROWD · LIVELY LINDEN")
    #expect(EmoteWords.tag(nil, place: .near) == nil)
  }

  /// The Locker's words, the web's locker.jsx LOCKER_TEXT.
  @Test func theLockersWordsAreTheWebs() {
    #expect(LockerWords.title == "Locker" && LockerWords.shop == "SHOP" && LockerWords.shopTitle == "Shop")
    #expect(LockerWords.back == "Back to the Locker")
    #expect(LockerWords.chips(1) == "chip" && LockerWords.chips(0) == "chips")
    #expect(LockerWords.today(left: 5, of: 5, paid: 0) == "5 chip games today")
    #expect(LockerWords.today(left: 3, of: 5, paid: 2) == "3 more chip games today")
    #expect(LockerWords.today(left: 1, of: 5, paid: 4) == "1 more chip game today")
    #expect(LockerWords.today(left: 0, of: 5, paid: 5) == "More at midnight")
    #expect(LockerWords.cardLine(1340, MyChips(balance: 1340, paid: 2)) == "chips · 3 more chip games today")
    #expect(LockerWords.cardLine(1, nil) == "chip")
    #expect(LockerWords.yours == "Your emotes" && LockerWords.yoursNote(14, of: 72) == "14 of 72")
    #expect(LockerWords.favCount(3) == "3 of 8 favorites")
    #expect(LockerWords.newIn == "New in the shop" && LockerWords.newInShop == 3)
  }

  // MARK: The account

  nonisolated static let mineAnswer = #"""
    {"catalogRevision":"ce296637abed","owned":["side-eye-king","BAD ID"],"fav":["side-eye-king","ready"],
     "prices":{"beginner":250,"club":1000,"pro":2500,"flags":250},"balance":1240,"used":{"ready":3,"my-bad":1}}
    """#

  @Test func theAccountsEmotesAreReadAndCalled() async throws {
    let mine = try #require(MyEmotes.read(try JSONNode.parse(Self.mineAnswer)))
    #expect(mine.owned == ["side-eye-king"] && mine.fav == ["side-eye-king", "ready"])
    #expect(mine.prices == EmotePrices(beginner: 250, club: 1000, pro: 2500, flags: 250))
    #expect(mine.balance == 1240 && mine.used == ["ready": 3, "my-bad": 1] && mine.bought == nil)

    for code in ["signed-out", "badges-off"] {
      #expect(try await EmotesCalls { _, _, _ in throw PitchError(code) }.mine() == nil)
    }
    let seen = Seen()
    let calls = EmotesCalls { path, method, body in
      await seen.add("\(method) \(path) \(body?.json.text ?? "")")
      if path == "account/emotes/buy" {
        return try JSONNode.parse(Self.mineAnswer.replacingOccurrences(of: #""balance":1240"#, with: #""balance":240,"bought":true"#))
      }
      return try JSONNode.parse(Self.mineAnswer)
    }
    #expect(try await calls.mine()?.balance == 1240)
    let bought = try await calls.buy("popcorn-kubb")
    #expect(bought.bought == true && bought.balance == 240)
    _ = try await calls.setFav(["ready", "my-bad"])
    #expect(
      await seen.all == [
        "GET account/emotes ", #"POST account/emotes/buy {"id":"popcorn-kubb"}"#,
        #"PUT account/emotes/fav {"fav":["ready","my-bad"]}"#,
      ])
    await #expect(throws: PitchError.self) { try await calls.buy("Not An Id") }
    let refusing = EmotesCalls { _, _, _ in throw PitchError("chips") }
    do {
      _ = try await refusing.buy("on-fire")
      Issue.record("a refusal throws")
    } catch let e as PitchError {
      #expect(e.code == "chips")
    }
  }

  @Test func countsAreReadOnTheAccountAPlayerAndAPitch() throws {
    let list = #"[{"id":"ready","count":12},{"id":"BAD","count":3},{"id":"my-bad"},{"id":"heartwood","count":2}]"#
    #expect(EmoteCount.list(try JSONNode.parse(list)).map(\.id) == ["ready", "heartwood"])
    let account = try #require(
      Account.read(try JSONNode.parse(#"{"id":"a1","email":"x","newsletter":false,"emotes":\#(list)}"#)))
    #expect(account.emotes.count == 2)
    let tag = try #require(
      TagAnswer.read(try JSONNode.parse(#"{"kind":"player","player":{"name":"Happy Hazel","emotes":\#(list)}}"#)))
    guard case .player(let card) = tag else { Issue.record("a player"); return }
    #expect(card.emotes == [EmoteCount(id: "ready", count: 12), EmoteCount(id: "heartwood", count: 2)])
    let pitch = try #require(PitchRecord.read(try JSONNode.parse(#"{"code":"abcdefghjk","emotes":\#(list)}"#)))
    #expect(pitch.emotes.count == 2)
    #expect(pitch.fadedNow().emotes == pitch.emotes && pitch.withScene("night").emotes == pitch.emotes)
  }

  @Test func thePreviewIsRememberedAndForgottenOnSigningOut() {
    let store = UserDefaults(suiteName: "emotes-preview-\(UUID().uuidString)")!
    #expect(!EmotePreview.on(store))
    #expect(!EmotePreview.note(MyChips(balance: 0, paid: 0), store))
    #expect(EmotePreview.note(MyChips(balance: 0, paid: 0, preview: true), store) && EmotePreview.on(store))
    #expect(!EmotePreview.note(MyChips(balance: 0, paid: 0, preview: true), store))
    #expect(EmotePreview.note(nil, store) && !EmotePreview.on(store))
    let on = RemoteSettings.parse(Data(#"{"schema":1,"social":{"emotes":true}}"#.utf8))
    #expect(on?.socialOn(.emotes) == true)
    #expect(RemoteSettings.parse(Data(#"{"schema":1,"social":{"emotes":1}}"#.utf8))?.socialOn(.emotes) == false)
    #expect(PitchEndpoints.emotes.path == "/art/emotes/catalog.json")
  }

  // MARK: The store

  /// A site that answers from a dictionary, counting the asks.
  final class Site: @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [String: Data] = [:]
    private var asks: [String: Int] = [:]
    func set(_ url: URL, _ data: Data?) { lock.withLock { answers[url.absoluteString] = data } }
    func asked(_ url: URL) -> Int { lock.withLock { asks[url.absoluteString] ?? 0 } }
    var fetch: EmoteStore.Fetch {
      { [self] url, max in
        try lock.withLock {
          asks[url.absoluteString, default: 0] += 1
          guard let d = answers[url.absoluteString], d.count <= max else { throw PitchError("network") }
          return d
        }
      }
    }
  }

  final class Clock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
  }

  private func temp() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "emotes-test-\(UUID().uuidString)", directoryHint: .isDirectory)
  }

  @Test func theCatalogIsAskedOnceInFiveMinutesAndKept() async throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let site = Site()
    let clock = Clock()
    let kept = dir.appending(path: "kept.json")
    site.set(Self.site, Data(EmoteFixture.json(revision: "aaaaaaaaaaaa").utf8))
    let store = EmoteStore(url: Self.site, folder: dir.appending(path: "art"), kept: kept, fetch: site.fetch, now: { clock.now })
    #expect(store.catalog == nil)
    #expect(await store.load()?.revision == "aaaaaaaaaaaa")
    #expect(FileManager.default.fileExists(atPath: kept.path), "kept for the next launch")
    _ = await store.load()
    #expect(site.asked(Self.site) == 1, "fresh for five minutes")
    clock.now += 301
    site.set(Self.site, Data("{ broken".utf8))
    #expect(await store.load()?.revision == "aaaaaaaaaaaa", "a text it cannot read keeps the last good one")
    #expect(site.asked(Self.site) == 2)
    site.set(Self.site, Data(EmoteFixture.json(revision: "bbbbbbbbbbbb").utf8))
    #expect(await store.load(again: true)?.revision == "bbbbbbbbbbbb")

    // the next launch holds the kept one before any ask, and with no network keeps it
    let offline = Site()
    let next = EmoteStore(url: Self.site, folder: dir.appending(path: "art"), kept: kept, fetch: offline.fetch)
    next.giveKept()
    #expect(next.catalog?.revision == "bbbbbbbbbbbb")
    #expect(await next.load()?.revision == "bbbbbbbbbbbb")
  }

  /// A new emote needs no App Store build (Jamie, 2026-12-14 and 12-15): a build holding
  /// last week's catalog takes the site's newer one within five minutes, and the new
  /// emote (the next number, past the first 72) is in the shop at its tier's price, its
  /// art at the catalog's addresses, and known to the pitch.
  @Test func aNewEmoteReachesTheShopWithNoBuild() async throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let site = Site()
    let clock = Clock()
    site.set(Self.site, Data(EmoteFixture.json(revision: "aaaaaaaaaaaa").utf8))
    let store = EmoteStore(
      url: Self.site, folder: dir.appending(path: "art"), kept: dir.appending(path: "kept.json"), fetch: site.fetch,
      now: { clock.now })
    let old = try #require(await store.load())
    #expect(!old.knows("new-wave"))

    let added = EmoteFixture.row("new-wave", n: 73, tier: "club")
    site.set(Self.site, Data(EmoteFixture.json(revision: "cccccccccccc", extra: [added], tiered: true).utf8))
    clock.now += 301
    let cat = try #require(await store.load())
    let e = try #require(cat.emote("new-wave"))
    #expect(cat.revision == "cccccccccccc" && e.n == 73 && e.tier == "club" && !e.free)
    #expect(e.anim.absoluteString == "http://127.0.0.1:4322/art/emotes/animations/new-wave.333333333333.png")
    #expect(cat.listShell(for: e) != nil)
    let club = EmoteRules.marketOrder(cat, MyEmotes(owned: [])).first { $0.tier == "club" }
    #expect(club?.ids == ["new-wave"])
    #expect(EmotePrices(beginner: 250, club: 1000, pro: 2500, flags: 250).of(e) == 1000)
  }

  @Test func everyCallerWaitingOnOneAskFindsTheCatalog() async throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let json = Data(EmoteFixture.json().utf8)
    let gate = AsyncStream<Void>.makeStream()
    let store = EmoteStore(
      url: Self.site, folder: dir.appending(path: "art"), kept: dir.appending(path: "kept.json"),
      fetch: { url, _ in
        // the catalog waits on the gate; the sound index beside it is not there
        guard url == Self.site else { throw PitchError("network") }
        for await _ in gate.stream { break }
        return json
      })
    let first = Task { await store.load() }
    try await Task.sleep(for: .milliseconds(20))
    // a second ask while the first is out waits on it, and the catalog is in when it resumes
    let second = Task { () -> Bool in
      _ = await store.load()
      return store.catalog != nil
    }
    try await Task.sleep(for: .milliseconds(20))
    gate.continuation.yield()
    #expect(await second.value)
    #expect(await first.value != nil)
  }

  @Test func artIsCheckedKeptAndPruned() async throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let art = dir.appending(path: "art")
    let anim = EmoteFixture.apng()
    let sha = SHA256.hash(data: anim).map { String(format: "%02x", $0) }.joined()
    let row = #"{"id":"checked","n":40,"tier":"club","asset":"animations/checked.111111111111.png","still":"stills/checked.222222222222.png","sha256":"\#(sha)","byteLength":\#(anim.count)}"#
    let site = Site()
    site.set(Self.site, Data(EmoteFixture.json(extra: [row]).utf8))
    let store = EmoteStore(url: Self.site, folder: art, kept: dir.appending(path: "kept.json"), fetch: site.fetch)
    let cat = try #require(await store.load())
    let e = try #require(cat.emote("checked"))

    // a wrong animation is not kept
    site.set(e.anim, Data("not it".utf8))
    #expect(await store.animation(e) == nil)
    site.set(e.anim, anim)
    #expect(await store.animation(e) == anim)
    #expect(store.held(e.anim) == anim)
    #expect(FileManager.default.fileExists(atPath: art.appending(path: "animations_checked.111111111111.png").path))
    // a still, the shells: kept too, the shells under the catalog's revision
    site.set(e.still, Data("still".utf8))
    #expect(await store.still(e) == Data("still".utf8))
    let shell = try #require(cat.shells[.near])
    site.set(shell, Data("shell".utf8))
    #expect(await store.art(shell) == Data("shell".utf8))
    #expect(FileManager.default.fileExists(atPath: art.appending(path: "raaaaaaaaaaaa_bubbles_bubble-you.png").path))

    // another store on the same folder reads the disk, never the site
    let asked = site.asked(e.anim)
    let again = EmoteStore(url: Self.site, folder: art, kept: dir.appending(path: "kept.json"), fetch: site.fetch)
    again.giveKept()
    #expect(await again.animation(e) == anim)
    #expect(site.asked(e.anim) == asked)

    // a catalog without it removes its files, and the old revision's shell
    site.set(Self.site, Data(EmoteFixture.json(revision: "cccccccccccc").utf8))
    _ = await store.load(again: true)
    let left = try FileManager.default.contentsOfDirectory(atPath: art.path)
    #expect(!left.contains("animations_checked.111111111111.png") && !left.contains("stills_checked.222222222222.png"))
    #expect(!left.contains("raaaaaaaaaaaa_bubbles_bubble-you.png"))
  }

  // MARK: The wire

  @Test func aJoinAsksForEmotesOnlyWhileShownAndASendIsGated() async throws {
    let fake = FakePitch()
    var shown = false
    let c = try makeClient(fake.factory, store: MemoryID("Member_Emote1"))
    defer { c.close() }
    c.speaksCards = true
    c.card = { "tw1.Happy Hazel.day.SE" }
    c.emotes = { shown }
    c.setMe([("name", .string("Happy Hazel"))])
    c.connect()
    try await c.ready()
    let first = try #require(fake.links.last?.sent("join").last)
    #expect(first["emotes"] == nil && first["rev"]?.int == 3)
    #expect(!c.sendEmote("ready"), "not while emotes are off")
    shown = true
    c.rejoin()
    try await eventually { fake.links.count == 2 && c.isJoined }
    #expect(fake.links.last?.sent("join").last?["emotes"]?.int == 1)
    #expect(!c.sendEmote("Not An Id"))
    #expect(c.sendEmote("ready"))
    try await eventually { fake.links.last?.sent("emote").count == 1 }
    #expect(fake.links.last?.sent("emote").first?["id"]?.string == "ready")

    // a revision 2 join never asks
    let old = try makeClient(fake.factory, store: MemoryID("Member_Emote2"))
    defer { old.close() }
    old.emotes = { true }
    old.connect()
    try await old.ready()
    #expect(fake.links.last?.sent("join").last?["emotes"] == nil)
    #expect(!old.sendEmote("ready"))
  }

  @Test func anEmoteAndItsRefusalReachTheClient() async throws {
    let fake = FakePitch()
    fake.emoteClock = { 1_000 }  // every send at one moment: the third is "rate" however slow the run
    let a = try makeClient(fake.factory, store: MemoryID("Member_EmoteA"))
    let b = try makeClient(fake.factory, store: MemoryID("Member_EmoteB"))
    defer {
      a.close()
      b.close()
    }
    var heard: [JSONNode] = []
    b.observe { if case .message(let m) = $0, m["t"]?.string == "emote" { heard.append(m) } }
    var refused: [JSONNode] = []
    a.observe { if case .message(let m) = $0, m["t"]?.string == "error", m["re"]?.string == "emote" { refused.append(m) } }
    for (c, name) in [(a, "Happy Hazel"), (b, "Lively Linden")] {
      c.speaksCards = true
      c.card = { "tw1.\(name).day.SE" }
      c.emotes = { true }
      c.setMe([("name", .string(name))])
      c.connect()
      try await c.ready()
    }
    #expect(a.sendEmote("ready"))
    try await eventually { heard.count == 1 }
    #expect(heard[0]["m"]?.string == "Member_EmoteA" && heard[0]["id"]?.string == "ready")
    // not owned, then too soon: each refused by name
    #expect(a.sendEmote("on-fire"))
    try await eventually { refused.count == 1 }
    #expect(refused[0]["code"]?.string == "not-owned")
    fake.emoteOwns = { _, _ in true }
    #expect(a.sendEmote("on-fire"))
    try await eventually { refused.count == 2 }
    #expect(refused[1]["code"]?.string == "rate")
    #expect(heard.count == 1, "no echo, and nothing refused is relayed")
  }
}

/// What a stubbed send was asked, in order.
private actor Seen {
  var all: [String] = []
  func add(_ s: String) { all.append(s) }
}

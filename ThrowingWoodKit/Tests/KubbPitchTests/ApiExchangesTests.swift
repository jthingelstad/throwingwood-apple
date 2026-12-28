import Foundation
import Testing

@testable import KubbPitch

/// The api's recorded exchanges (the web's contract/api-exchanges.json, vendored by
/// scripts/vendor-words.sh): one or more requests and answers for every route the api
/// answers, recorded by running its own handlers over a made-up world. For every exchange
/// whose route the app calls, the recorded answer (status, headers, body) is handed to the
/// app's own call for that route, through its real client (`AccountAPI` or `PitchAPI`)
/// with a stubbed fetch: the request must be the route's, an answer that succeeds must
/// decode with the app's model, and a refusal must come out as the app's handling says.
/// Routes the app does not call are listed with the reason, so a new route fails here
/// until it is handled or listed.
@MainActor @Suite(.tags(.everyChange)) struct ApiExchangesTests {
  struct Exchange: Sendable {
    let id: String
    let route: String
    let method: String
    let path: String
    let status: Int
    let headers: [String: String]
    let body: Data
    let node: JSONNode?
  }

  static let player = "TAWReTBLC7J_w6H8"

  static func contract() throws -> (routes: [String], exchanges: [Exchange]) {
    let url = try #require(
      Bundle.module.url(forResource: "api-exchanges", withExtension: "json", subdirectory: "Fixtures"))
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    #expect(object["schema"] as? Int == 1)
    let routes = try #require(object["routes"] as? [String])
    let list = try #require(object["exchanges"] as? [[String: Any]])
    let exchanges = try list.map { e -> Exchange in
      let request = try #require(e["request"] as? [String: Any])
      let response = try #require(e["response"] as? [String: Any])
      let raw = response["body"]
      let body: Data =
        if let raw, !(raw is NSNull) {
          try JSONSerialization.data(withJSONObject: raw, options: [.fragmentsAllowed])
        } else { Data() }
      return Exchange(
        id: try #require(e["id"] as? String), route: try #require(e["route"] as? String),
        method: try #require(request["method"] as? String), path: try #require(request["path"] as? String),
        status: try #require(response["status"] as? Int), headers: response["headers"] as? [String: String] ?? [:],
        body: body, node: body.isEmpty ? nil : try? JSONNode.parse(String(decoding: body, as: UTF8.self)))
    }
    return (routes, exchanges)
  }

  /// What one call made of an answer: `decoded`, `nil` (the app's model says there is
  /// none), or the refusal's code as the app throws it.
  typealias Call = @MainActor (Env) async throws -> String

  /// One exchange's world: a signed-in account on a stubbed api that answers every
  /// request with the exchange's recorded answer.
  @MainActor final class Env {
    let exchange: Exchange
    let session = MemoryAccountSession()
    let seen = Seen()
    let api: AccountAPI
    let pitch: PitchAPI
    var send: WatchCalls.Send { api.keptSend() }
    var answer: JSONNode { exchange.node ?? (try! JSONNode.parse("{}")) }
    /// The pitch code or tag the recorded request names (its path's last part).
    var last: String { String(exchange.path.split(separator: "/").last ?? "") }
    /// The code of the pitch the route's path names.
    var code: String { String(exchange.path.split(separator: "/").dropFirst(2).first ?? "") }

    final class Seen: @unchecked Sendable {
      private let lock = NSLock()
      private var list: [URLRequest] = []
      func add(_ r: URLRequest) { lock.withLock { list.append(r) } }
      var requests: [URLRequest] { lock.withLock { list } }
    }

    init(_ exchange: Exchange) {
      self.exchange = exchange
      session.save(name: "__Host-tw_session", value: "\(ApiExchangesTests.player).recorded", appleUser: "apple-user")
      let seen = seen
      let fetch: AccountAPI.Fetch = { request in
        seen.add(request)
        let url = request.url ?? URL(string: "http://127.0.0.1:8798/api/")!
        let http = HTTPURLResponse(url: url, statusCode: exchange.status, httpVersion: "HTTP/1.1", headerFields: exchange.headers)!
        return (exchange.body, http)
      }
      api = AccountAPI(base: URL(string: "http://127.0.0.1:8798/api")!, appVersion: "test", session: session, fetch: fetch)
      pitch = PitchAPI(base: URL(string: "http://127.0.0.1:8798/api/")!, appVersion: "test", fetch: fetch)
    }

    /// A store signed in as `player`, for the calls that go through it.
    func store(_ player: String = ApiExchangesTests.player) -> AccountStore {
      let store = AccountStore(api: api)
      store.update(Account(id: player, email: "", newsletter: false, card: nil, tag: "#GP7A7ES4"))
      return store
    }
  }

  static func count(_ node: JSONNode?, _ key: String) -> Int { node?[key]?.items.count ?? -1 }
  static func decoded(_ ok: Bool) -> String { ok ? "decoded" : "dropped" }

  /// Every route the app calls, through the app's own call for it.
  static let calls: [String: Call] = [
    "DELETE /account": { e in try await e.api.remove(); return "decoded" },
    "GET /modes": { e in
      let list = try await e.api.send("modes")
      return ModeAccess.PublicList.validated(Data(list.raw.text.utf8)) == nil ? "nil" : "decoded"
    },
    "PUT /account/language": { e in
      let id = e.exchange.id
      let update: AccountAPI.LanguageUpdate = id == "account-language-device" ? .deviceOnly
        : .selection(id == "account-language-automatic" ? nil : .sv)
      _ = try await e.api.saveLanguage(for: ApiExchangesTests.player, update, device: id == "account-language-device" ? .en : .de)
      return "decoded"
    },
    "DELETE /account/device": { e in try await WatchCalls(send: e.send).forget(token: "abcd"); return "decoded" },
    "DELETE /account/watch/{code}": { e in try await WatchCalls(send: e.send).unwatch(e.last); return "decoded" },
    "DELETE /pitch/{code}": { e in try await e.api.pullUpStakes(code: e.code); return "decoded" },
    "GET /account": { e in try await e.api.me() == nil ? "nil" : "decoded" },
    "GET /account/badges": { e in try await BadgeCalls(send: e.send).mine() == nil ? "nil" : "decoded" },
    "GET /account/chips": { e in try await ChipsCalls(send: e.send).mine() == nil ? "nil" : "decoded" },
    "GET /account/emotes": { e in try await EmotesCalls(send: e.send).mine() == nil ? "nil" : "decoded" },
    "GET /account/export": { e in decoded(try await e.api.exportData().text.isEmpty == false) },
    "GET /account/games": { e in
      decoded(try await e.api.games(cursor: nil).games.count == count(e.answer, "games"))
    },
    "GET /account/home": { e in
      var modes = false
      e.api.homeModes = { modes = ModeAccess.PublicList.validated(Data($0.raw.text.utf8)) != nil }
      let account = try await e.api.home()
      guard modes else { return "no modes" }
      guard account != nil else { return "nil" }
      let backyard = try await e.api.backyard()
      let chips = try await ChipsCalls(send: e.api.keptSend()).mine(every: true)
      let games = try await e.api.games().games
      return decoded(
        backyard?.code == e.answer["backyard"]?["code"]?.string
          && chips?.balance == e.answer["chips"]?["balance"]?.int
          && games.count == count(e.answer["games"]?["kubb"], "games"))
    },
    "POST /account/games/match": { e in
      try await e.api.matchGame("baseball", [("pitch", .string("aaaaaaaa")), ("n", .int(1))]) == nil ? "nil" : "decoded"
    },
    "PUT /account/backyard": { e in decoded(try await e.api.hideBackyard(true)?.hidden == true) },
    "GET /account/news": { e in
      guard let news = try await NewsCalls(send: e.send).mine() else { return "nil" }
      return decoded(news.gifts.count == count(e.answer, "news"))
    },
    "GET /account/pitches": { e in
      decoded(try await e.api.accountPitches(wait: true).count == count(e.answer, "pitches"))
    },
    "GET /account/watch": { e in
      decoded(try await WatchCalls(send: e.send).watching().count == count(e.answer, "watching"))
    },
    "GET /pitch/{code}": { e in try await e.api.pitchRecord(code: e.code) == nil ? "nil" : "decoded" },
    "GET /pitch/{code}/place": { e in try await e.api.place(code: e.code) == nil ? "nil" : "decoded" },
    "GET /pitch/{code}/players": { e in
      decoded(try await e.api.pitchPlayers(code: e.code).players.count == count(e.answer, "players"))
    },
    "GET /pitches/list": { e in
      decoded(try await e.api.pitchList(PitchListQuery()).pitches.count == count(e.answer, "pitches"))
    },
    "GET /pitches/near": { e in decoded(try await e.api.near(nil).count == count(e.answer, "pitches")) },
    "GET /places": { e in decoded(try await e.api.places("Minne").count == min(8, count(e.answer, "places"))) },
    "GET /replay": { e in
      let code = e.answer["pitch"]?.string ?? "zz9mpq2rst23"
      guard let kept = try await e.pitch.replay(pitch: code) else { return "nil" }
      let games = try await e.pitch.games(pitch: code)
      return decoded(kept.v > 0 && games.count == count(e.answer, "games"))
    },
    "GET /tag/{tag}": { e in
      switch await e.api.lookUpTag("#\(e.last)") {
      case .found(let answer):
        switch answer {
        case .player(let card):
          // each badge `id: [count, level]`, read by position (Kotlin read the array as the
          // level, 2026-12-21)
          decoded(
            e.answer["kind"]?.string == "player"
              && (e.answer["player"]?["badges"]?.members ?? []).allSatisfy { id, v in
                card.badges?[id] == BadgeCount(v.items[0].int ?? -1, v.items[1].int ?? -1)
              })
        case .pitch: decoded(e.answer["kind"]?.string == "pitch")
        case .game: decoded(e.answer["kind"]?.string == "game")
        }
      case .none: "no-tag"
      case .slow: "slow"
      case .off: "off"
      case .failed: "failed"
      }
    },
    "POST /account/card-token": { e in decoded(try await e.api.cardToken().card.hasPrefix("tw1.")) },
    "POST /account/chips/match": { e in
      let receipt = await PitchChips.receipt(
        calls: ChipsCalls(send: e.send), owner: player, pitch: "xwbj934egw2g", made: 1, n: 1, waits: [0], still: { true })
      return receipt == nil ? "nil" : decoded(receipt?.amount == e.answer["amount"]?.int)
    },
    "POST /account/claim": { e in
      let answer = try await BadgeCalls(send: e.send).claim(pitch: "xwbj934egw2g", n: 1, key: "key", pause: { _ in })
      return decoded(answer.pending == (e.answer["pending"]?.bool == true))
    },
    "POST /account/create": { e in
      decoded(try await e.api.create(email: "dora@example.test", choice: EmailChoice(proof: "proof")).id.isEmpty == false)
    },
    "POST /account/disconnect": { e in
      let player = e.answer["account"]?["id"]?.string ?? player
      try await e.store(player).disconnect(player: player, method: "apple")
      return "decoded"
    },
    "POST /account/disconnect/check": { e in
      try await e.store().checkDisconnect(player: player, method: "apple")
      return "decoded"
    },
    "POST /account/emotes/buy": { e in _ = try await EmotesCalls(send: e.send).buy("wave"); return "decoded" },
    "POST /account/news/seen": { e in
      try await NewsCalls(send: e.send).seen(["g1"]) == nil ? "nil" : "decoded"
    },
    "POST /account/recovery/start": { e in
      try await e.store().recovery(player: player, email: "anna@example.test")
      return "decoded"
    },
    "POST /account/recovery/verify": { e in
      let player = e.answer["account"]?["id"]?.string ?? player
      try await e.store(player).recovery(player: player, email: "anna@example.test", code: "123456")
      return "decoded"
    },
    "POST /account/signout": { e in try await e.api.signOut(); return "decoded" },
    "POST /account/start": { e in try await e.api.start(email: "anna@example.test", newsletter: false); return "decoded" },
    "POST /account/steam/pair/approve": { e in
      _ = try await e.store().approveSteam(player: player, code: SteamPairCode("STEAM-K7QM-3RXT")!)
      return "decoded"
    },
    "POST /account/steam/pair/cancel": { e in
      try await e.store().cancelSteam(player: player, code: SteamPairCode("STEAM-K7QM-3RXT")!)
      return "decoded"
    },
    "POST /account/use-here": { e in try await e.api.useHere(); return "decoded" },
    "POST /account/verify": { e in
      if e.exchange.id.hasSuffix("-link") { return decoded(try await e.api.verify(token: "token").id.isEmpty == false) }
      return decoded(try await e.api.verified(email: "anna@example.test", code: "123456", existing: true).account.id.isEmpty == false)
    },
    "POST /game": { e in try await e.pitch.recordGame(JSONText(#"{"mode":"solo"}"#), engine: "3.3.0"); return "decoded" },
    "POST /pitch/{code}/open-again": { e in try await e.api.openAgain(code: e.code) == nil ? "nil" : "decoded" },
    "POST /pitches": { e in
      decoded(try await e.api.makePitch(PitchMaking(name: nil)).code.isEmpty == false)
    },
    "POST /report": { e in try await e.pitch.report(JSONText(#"{"kind":"feedback"}"#)); return "decoded" },
    "POST /share": { e in
      let reply = try await e.pitch.share(JSONText(#"{"g":{"start":"{}"}}"#))
      return decoded(reply.code == e.answer["code"]?.string && reply.why == e.answer["why"]?.string)
    },
    "PUT /account/card": { e in
      decoded(try await e.api.saveCard(name: "Brave Birch", king: "day", city: nil).id.isEmpty == false)
    },
    "PUT /account/device": { e in try await WatchCalls(send: e.send).register(token: "abcd", sandbox: false); return "decoded" },
    "PUT /account/emotes/fav": { e in _ = try await EmotesCalls(send: e.send).setFav([]); return "decoded" },
    "PUT /account/turn-notices": { e in decoded(try await e.api.setTurnNotices(false).turnNotices == false) },
    "PUT /account/newsletter": { e in decoded(try await e.api.setNewsletter(true).id.isEmpty == false) },
    "PUT /account/watch/{code}": { e in try await WatchCalls(send: e.send).watch(e.last); return "decoded" },
    "PUT /pitch/{code}/place": { e in
      let place = try await e.api.setPlace(
        code: e.code, name: "Lake", scene: "beach", point: PitchPoint(lat: 45, lon: -93.3)!, listed: true, proof: "proof")
      return place == nil ? "nil" : "decoded"
    },
  ]

  /// Routes the app calls whose flow keeps state the recorded world cannot give (an Apple
  /// sign-in's challenge runs out at the recording's clock): each answer is decoded by
  /// the model the flow reads it with, and the flow itself is AppleAccountTests'.
  static let models: [String: @Sendable (JSONNode) -> Bool] = [
    "POST /account/apple/challenge": {
      $0["state"]?.string?.isEmpty == false && $0["nonce"]?.string?.isEmpty == false
        && $0["verifier"]?.string?.isEmpty == false && $0["expires"]?.double != nil && $0["audience"]?.string != nil
    },
    "POST /account/apple/cancel": { $0["cancelled"]?.bool == true },
    "POST /account/apple/create": { Account.read($0["account"]) != nil && $0["made"]?.bool == true },
    "POST /account/apple/link": { $0["linked"]?.bool == true },
    "POST /account/apple/verify": {
      Account.read($0["account"]) != nil || $0["unlinked"]?.bool == true
        || ($0["confirm"]?.bool == true && $0["account"]?.string != nil)
    },
  ]

  /// Routes the app never calls, each with why.
  static let notCalled: [String: String] = [
    "GET /account/device/web-key": "a browser's Web Push key; the apps register APNs tokens",
    "GET /account/link": "the web's sign-in link page; the apps take a link's token to POST account/verify",
    "GET /account/sheet": "the web's score sheet page",
    "GET /health": "the api's own health check",
    "POST /account/apple/notify": "Apple's server-to-server notices",
    "POST /account/steam": "the Steam desktop's sign-in",
    "POST /account/steam/link": "the Steam desktop's",
    "POST /account/steam/pair/finish": "the Steam desktop's; the phone only approves and cancels",
    "POST /account/steam/pair/poll": "the Steam desktop's",
    "POST /account/steam/pair/start": "the Steam desktop's",
    "POST /account/tv": "no display signs in since 4.0; the Apple TV apps before it do",
    "POST /account/tv/poll": "the same",
    "PUT /pitch/{code}/scene": "a scene goes with the game its host picks, on the pitch; the apps before 4.0.1 call it",
    "POST /account/tv/confirm": "a phone confirms a TV's code on the web's /tv page; the app has no confirm screen",
    "POST /push": "the pitch server's call to the api",
    "POST /reel": "retired: the apps make no reels since 3.0",
  ]

  /// The outcome an exchange should have where it is not simply `decoded` for a 2xx and
  /// the answer's `error` otherwise, each with why.
  static let expected: [String: String] = [
    // me() reads signed out as no account
    "account-signed-out": "nil", "account-signed-out-after": "nil", "account-home-signed-out": "nil",
    // a match the api has not kept yet
    "account-games-match-none": "nil",
    // the make card says a refusal in its own words (MakeWords.error)
    "pitches-make-signed-out": "make-signed-out", "pitches-make-bad-scene": "make-failed",
    // a code that is not one asks nothing, and a pitch with no record is none
    "pitch-bad-pitch": "nil", "pitch-no-pitch": "nil",
    // the TV's poll while no phone has confirmed its code
    "account-tv-poll-waiting": "nil",
    // a pitch's place before it has one
    "pitch-place-none": "nil",
    // a pitch that keeps no replay yet
    "replay-none": "nil",
    // a code with no player: the app offers to make one (EmailChoice)
    "account-verify-no-player": "email-choice",
    // a receipt that cannot be the signed-in player's is no receipt
    "account-chips-match-changed": "nil",
    // a disconnect check the api answers as not ready names its reason
    "account-disconnect-check-not-ready": "email-required",
    // the share card reads a refused share as a reply with no code
    "share-does-not-replay": "decoded", "share-engine": "decoded",
  ]

  static func outcome(_ call: Call, _ env: Env) async -> String {
    do { return try await call(env) } catch let e as PitchError {
      return e.code
    } catch is EmailChoice {
      return "email-choice"
    } catch is CancellationError {
      return "cancelled"
    } catch {
      return "\(type(of: error))"
    }
  }

  @Test func everyRouteIsCalledOrListed() throws {
    let (routes, exchanges) = try Self.contract()
    let known = Set(Self.calls.keys).union(Self.models.keys).union(Self.notCalled.keys)
    let unknown = Set(routes).subtracting(known).sorted()
    #expect(unknown.isEmpty, "api routes the app neither calls nor lists: \(unknown)")
    let gone = known.subtracting(routes).sorted()
    #expect(gone.isEmpty, "routes listed here that the api no longer answers: \(gone)")
    #expect(Set(exchanges.map(\.route)) == Set(routes), "every route has an exchange")
    #expect(Set(Self.expected.keys).isSubset(of: exchanges.map(\.id)), "an expected outcome for no exchange")
  }

  /// A tag lookup's player badges on their page as the web's tag page shows them: level 0
  /// left out, newest first by `earned` (the recording: pitchHopper is [1, 0]; played was
  /// earned a minute after the rest).
  @Test func aPlayersBadgesAreShownNewestFirstWithoutLevelZero() async throws {
    let (_, exchanges) = try Self.contract()
    let x = try #require(exchanges.first { $0.id == "tag-player" })
    guard case .found(.player(let card)) = await Env(x).api.lookUpTag("#\(x.path.split(separator: "/").last!)") else {
      Issue.record("tag-player is not a player")
      return
    }
    #expect(card.badges?["pitchHopper"] == BadgeCount(1, 0) && card.badges?["pitchMaker"] == BadgeCount(2, 1))
    // the served list (`/badges.json`) holds the api's badges; the engine's list does not.
    // Each first level as the api judged it: pitchHopper's count of 1 is short of its first
    // (the board takes the higher of the api's level and the count's, as the web's does)
    let ids = ["firstHundred": 1, "firstMakers": 1, "pitchHopper": 2, "pitchMaker": 1, "played": 1]
    let served = ids.sorted { $0.key < $1.key }.map {
      #"{"id":"\#($0.key)","name":"\#($0.key)","family":"play","levels":{"one":\#($0.value)}}"#
    }
    let list = try #require(BadgeList(json: #"{"v":1,"badges":[\#(served.joined(separator: ","))]}"#))
    let shelf = BadgeBoard(card: card, list: list).newest(10).map(\.id)
    #expect(!shelf.contains("pitchHopper"))
    #expect(shelf.first == "played")
    #expect(Set(shelf) == ["played", "firstHundred", "firstMakers", "pitchMaker"])
  }

  @Test func everyAnswerIsReadAsTheAppReadsIt() async throws {
    let (_, exchanges) = try Self.contract()
    var checked = 0
    for x in exchanges {
      if let read = Self.models[x.route] {
        guard (200..<300).contains(x.status) else { continue }
        #expect(read(try #require(x.node, "\(x.id) has no body")), "\(x.id): the app's model does not read it")
        checked += 1
        continue
      }
      guard let call = Self.calls[x.route] else { continue }
      let env = Env(x)
      let got = await Self.outcome(call, env)
      let want =
        Self.expected[x.id] ?? ((200..<300).contains(x.status) ? "decoded" : x.node?["error"]?.string ?? "status \(x.status)")
      #expect(got == want, "\(x.id) (\(x.route), \(x.status)): app \(got), expected \(want)")
      // the request the app made is the route's (an app that refuses before asking, such
      // as a code that is not one, asks nothing)
      for r in env.seen.requests {
        #expect(r.httpMethod == x.method, "\(x.id): asked with \(r.httpMethod ?? "?")")
        #expect(r.url?.path == x.path, "\(x.id): asked \(r.url?.path ?? "?") for \(x.path)")
      }
      checked += 1
    }
    #expect(checked > 100)
  }
}

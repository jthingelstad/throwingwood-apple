import Foundation
import KubbEngine
import Testing

@testable import KubbPitch

/// Watch a pitch and badges (Throwing Wood 2.1; the web's backend/api/API.md "Watch a
/// pitch" and "Badges", src/net/badges.js): the calls as the api takes them, the seat
/// proof, and the badge moment worked out on the engine.
@Suite(.tags(.everyChange)) struct WatchBadgesTests {
  /// A fake account door: what was sent, and a canned answer (or refusal) by path.
  final class Door: @unchecked Sendable {
    var sent: [(path: String, method: String, body: String?)] = []
    var answers: [String: Result<String, PitchError>] = [:]
    var refusals: [PitchError] = []
    var send: WatchCalls.Send {
      { [self] path, method, body in
        sent.append((path, method, body?.ascii))
        if !refusals.isEmpty { throw refusals.removeFirst() }
        switch answers[path] ?? .success("{}") {
        case .success(let text): return try JSONNode.parse(text)
        case .failure(let e): throw e
        }
      }
    }
  }

  // ---------- Watch a pitch ----------

  /// FOLLOW in the lobby's head is the web's (src/net/pitch.js `lobbyView` following):
  /// offered signed in on someone else's lasting pitch, never your own, a Quick Pitch, a
  /// faded one, a house pitch or to a watcher; the line after a tap says what came of it.
  @Test func theLobbysFollowIsOfferedAndSaysAsTheWebs() throws {
    func record(_ extra: String) throws -> PitchRecord? {
      PitchRecord.read(
        try JSONNode.parse(
          ##"{"code":"k7m2q4rstwx3","name":"Kelp Cove","scene":"beach","mode":"open","open":true,"pin":false,"listed":true,"made":1765400000000,"##
            + extra + "}"))
    }
    let theirs = try record(##""mine":false,"quick":false"##)
    #expect(theirs != nil)
    #expect(LobbyFollow.offered(signedIn: true, record: theirs, house: false, observing: false))
    #expect(!LobbyFollow.offered(signedIn: false, record: theirs, house: false, observing: false))
    #expect(!LobbyFollow.offered(signedIn: true, record: theirs, house: true, observing: false))
    #expect(!LobbyFollow.offered(signedIn: true, record: theirs, house: false, observing: true))
    #expect(!LobbyFollow.offered(signedIn: true, record: nil, house: false, observing: false))
    #expect(!LobbyFollow.offered(signedIn: true, record: try record(##""mine":true,"quick":false"##), house: false, observing: false))
    #expect(!LobbyFollow.offered(signedIn: true, record: try record(##""mine":false,"quick":true"##), house: false, observing: false))
    #expect(
      !LobbyFollow.offered(
        signedIn: true, record: try record(##""mine":false,"quick":false,"faded":1765500000000"##), house: false,
        observing: false))

    #expect(LobbyFollow.said(on: false, alerts: nil, device: "iPhone") == "Not following this pitch.")
    #expect(LobbyFollow.said(on: true, alerts: .on, device: "iPhone") == "Following. You'll get a notification when a player comes.")
    #expect(
      LobbyFollow.said(on: true, alerts: .denied, device: "iPad")
        == "Following. Notifications are off for Throwing Wood in the iPad's Settings.")
    #expect(LobbyFollow.said(on: true, alerts: .quiet, device: "iPhone") == "Following. Find it under Following on Pick a pitch.")
    #expect(LobbyFollow.refused("too-many") == "You follow 50 pitches, the most there can be. Unfollow one first.")
    #expect(LobbyFollow.refused("closed") == "Couldn't do that. Try again.")
  }

  @Test func watchCallsAreTheApis() async throws {
    let door = Door()
    door.answers["account/watch"] = .success(
      #"{"watching":[{"code":"23456789ab","name":"Driftwood Cove","scene":"beach","at":5,"auto":true},{"code":"BAD"},{"code":"3456789abc","name":null,"scene":null,"at":6}]}"#
    )
    let calls = WatchCalls(send: door.send)
    let list = try await calls.watching()
    #expect(list == [
      WatchedPitch(code: "23456789ab", name: "Driftwood Cove", scene: "beach", at: 5, auto: true),
      WatchedPitch(code: "3456789abc", name: nil, scene: nil, at: 6),
    ])
    try await calls.watch("23456789ab")
    try await calls.unwatch("23456789ab")
    try await calls.register(token: "ab01", sandbox: true)
    try await calls.register(token: "ab01", sandbox: false)
    try await calls.forget(token: "ab01")
    #expect(door.sent.map(\.path) == [
      "account/watch", "account/watch/23456789ab", "account/watch/23456789ab", "account/device",
      "account/device", "account/device",
    ])
    #expect(door.sent.map(\.method) == ["GET", "PUT", "DELETE", "PUT", "PUT", "DELETE"])
    #expect(door.sent[3].body == #"{"token":"ab01","platform":"ios","sandbox":true}"#)
    #expect(door.sent[4].body == #"{"token":"ab01","platform":"ios"}"#)
    #expect(door.sent[5].body == #"{"token":"ab01"}"#)
    await #expect(throws: PitchError("bad-pitch")) { try await calls.watch("../account") }
  }

  /// iOS hands the token over each time it is asked, and more than one thing asks after a
  /// sign-in: one `PUT account/device` a sign-in, and one more after signing out and in.
  @Test @MainActor func theDeviceIsRegisteredOncePerSignIn() async throws {
    let name = "device-registration-\(UUID().uuidString)"
    let store = try #require(UserDefaults(suiteName: name))
    defer { store.removePersistentDomain(forName: name) }
    let door = Door()
    // slow enough that the second token comes while the first is on its way
    let calls = WatchCalls { path, method, body in
      let reply = try await door.send(path, method, body)
      try await Task.sleep(for: .milliseconds(50))
      return reply
    }
    let device = DeviceRegistration(store: store)
    func signIn(_ player: String = "p1") async {
      async let hook: Void = device.give(player: player, token: "ab01", sandbox: false, calls: calls) { true }
      async let change: Void = device.give(player: player, token: "ab01", sandbox: false, calls: calls) { true }
      _ = await (hook, change)
    }
    await signIn()
    #expect(door.sent.map(\.method) == ["PUT"])
    // the next launch asks again: the account has it
    await DeviceRegistration(store: store).give(player: "p1", token: "ab01", sandbox: false, calls: calls) { true }
    #expect(door.sent.map(\.method) == ["PUT"])

    await device.takeOff(token: "ab01", calls: calls)
    await signIn()
    #expect(door.sent.map(\.method) == ["PUT", "DELETE", "PUT"], "registered again after signing back in")
    #expect(door.sent.allSatisfy { $0.path == "account/device" })
    // another account on this device, and a changed token, are registrations of their own
    await signIn("p2")
    await device.give(player: "p2", token: "cd02", sandbox: false, calls: calls) { true }
    #expect(door.sent.count == 5)
  }

  /// A refused registration is not kept: it is sent the next time. Nor is one answered
  /// after the player signed out.
  @Test @MainActor func aRefusedOrLateRegistrationIsSentAgain() async throws {
    let name = "device-registration-\(UUID().uuidString)"
    let store = try #require(UserDefaults(suiteName: name))
    defer { store.removePersistentDomain(forName: name) }
    let door = Door()
    door.refusals = [PitchError("server")]
    let device = DeviceRegistration(store: store)
    let calls = WatchCalls(send: door.send)
    await device.give(player: "p1", token: "ab01", sandbox: false, calls: calls) { true }
    await device.give(player: "p1", token: "ab01", sandbox: false, calls: calls) { true }
    #expect(door.sent.count == 2)

    let late = DeviceRegistration(store: store)
    var here = true
    let slow = WatchCalls { path, method, body in
      let reply = try await door.send(path, method, body)
      await MainActor.run { here = false }
      return reply
    }
    await late.give(player: "p2", token: "ab01", sandbox: false, calls: slow) { here }
    await late.give(player: "p2", token: "ab01", sandbox: false, calls: calls) { true }
    #expect(door.sent.count == 4)
  }

  @Test func pushTokensAndPayloads() {
    #expect(PushToken.hex(Data([0x00, 0xab, 0x10, 0xff])) == "00ab10ff")
    // the api's push: { aps: {...}, pitch } (backend/api/accounts-services.mjs apnsRequest)
    #expect(PushToken.pitch(["aps": ["alert": ["body": "2 players"]], "pitch": "23456789ab"]) == "23456789ab")
    #expect(PushToken.pitch(["pitch": "nope"]) == nil)
    #expect(PushToken.pitch([:]) == nil)
    let profile = { (env: String) in
      Data("junk<plist><dict><key>Entitlements</key><dict><key>aps-environment</key>\n\t<string>\(env)</string></dict></dict></plist>junk".utf8)
    }
    #expect(PushToken.sandbox(profile: profile("development")))
    #expect(!PushToken.sandbox(profile: profile("production")))
    #expect(!PushToken.sandbox(profile: nil))
    #expect(!PushToken.sandbox(profile: Data("<key>get-task-allow</key><true/>".utf8)))
  }

  @Test func watchWordsAreTheWebs() {
    // Follow a pitch (2.1.2's Words board): the web's FIND_WORDS
    #expect(WatchWords.watchPitch == "FOLLOW")
    #expect(WatchWords.watchingPitch == "FOLLOWING")
    #expect(WatchWords.unwatch == "UNFOLLOW")
    #expect(WatchWords.watchingTitle == "Pitches you follow")
    #expect(WatchWords.followSignedOut == "Sign in to follow this pitch.")
    #expect(
      WatchWords.note(device: "iPhone")
        == "Pitches you play on are followed for you. Your iPhone tells you when this one is playing; tap FOLLOWING to unfollow.")
    // the alerts ask (the MatchEnd board's third panel)
    #expect(WatchWords.askTitle(pitch: "Quiet Fjord") == "Want a ping when Quiet Fjord plays?")
    #expect(WatchWords.askTitle(pitch: nil) == "Want a ping when this pitch plays?")
    #expect(
      WatchWords.askBody(device: "iPhone")
        == "Follow this pitch and your iPhone tells you when a match starts on it. You can stop any time from the pitch or from home.")
    #expect(WatchWords.notNow == "NOT NOW")
    #expect(WatchWords.refusal("too-many").contains("50"))
    #expect(WatchWords.refusal("anything") == WatchWords.offline)
  }

  // ---------- badges ----------

  @Test func seatProofIsTheApis() {
    // sha256 hex of "throwing-wood seat <code> <n> <key>" (backend/api/API.md "Claiming a match")
    #expect(
      Badges.seatProof(code: "23456789ab", n: 3, key: "k3y")
        == "c27dfb3a59323feee86727f58ca168181691c3127a818ecac782b1e02cfaeef0")
  }

  @Test func engineAndDay() {
    #expect(Badges.engineHas("2.1.0"))
    #expect(Badges.engineHas("2.1"))
    #expect(Badges.engineHas("3.0.0"))
    #expect(!Badges.engineHas("1.13.13"))
    #expect(!Badges.engineHas("2.0.4"))
    #expect(!Badges.engineHas(nil))
    #expect(Badges.today(Date(timeIntervalSince1970: 1_796_774_399)) == "2026-12-08")
    #expect(Badges.today(Date(timeIntervalSince1970: 1_796_774_400)) == "2026-12-09")
  }

  @Test func seriesForTheFacts() throws {
    let doc = try JSONNode.parse(#"{"of":5,"games":[{"n":1,"win":"A"},{"n":2,"win":"B"},{"n":3,"win":"A"}]}"#)
    #expect(
      Badges.momentSeries(doc, n: 3, win: "B")?.text
        == #"{"of":5,"games":[{"n":1,"win":"A"},{"n":2,"win":"B"},{"n":3,"win":"B"}]}"#)
    #expect(
      Badges.momentSeries(doc, n: 4, win: "A")?.text
        == #"{"of":5,"games":[{"n":1,"win":"A"},{"n":2,"win":"B"},{"n":3,"win":"A"},{"n":4,"win":"A"}]}"#)
    #expect(Badges.momentSeries(try JSONNode.parse(#"{"games":[]}"#), n: 1, win: "A") == nil)
    #expect(Badges.momentSeries(nil, n: 1, win: "A") == nil)
    let long = try JSONNode.parse(
      #"{"of":7,"games":[{"n":1,"win":"A"},{"n":2,"win":"A"},{"n":3,"win":"A"},{"n":4,"win":"B"},{"n":5,"win":"B"},{"n":6,"win":"B"},{"n":7,"win":"B"}]}"#)
    #expect(Badges.momentSeries(long, n: 8, win: "A")?.text.hasPrefix(#"{"of":7,"games":[{"n":2,"#) == true)
  }

  @Test func knownFromTheListAndACard() throws {
    let list = try JSONNode.parse(
      #"{"badges":[{"id":"played","count":12,"level":"club","earned":{}},{"id":"triple","count":0,"level":null}],"levels":2,"adornment":0}"#
    )
    #expect(Badges.known(list) == ["played": BadgeCount(12, 2), "triple": BadgeCount(0, 0)])
    #expect(Badges.known(try JSONNode.parse(#"{"played":[3,1],"odd":[1]}"#)) == ["played": BadgeCount(3, 1)])
    #expect(Badges.known(nil).isEmpty)
  }

  @Test func mineAndClaim() async throws {
    let door = Door()
    door.answers["account/badges"] = .success(#"{"badges":[{"id":"played","count":1,"level":"beginner"}],"levels":1,"adornment":0}"#)
    let calls = BadgeCalls(send: door.send)
    #expect(try await calls.mine() == MyBadges(known: ["played": BadgeCount(1, 1)], levels: 1, adornment: 0))
    door.answers["account/badges"] = .failure(PitchError("signed-out"))
    #expect(try await calls.mine() == nil)

    // not-yet is asked again; the proof goes, the key never
    door.refusals = [PitchError("not-yet"), PitchError("not-yet")]
    door.answers["account/claim"] = .success(#"{"claimed":true,"pending":false,"badges":[],"levels":0,"adornment":0}"#)
    let answer = try await calls.claim(pitch: "23456789ab", n: 3, key: "k3y", pause: { _ in })
    #expect(answer.pending == false)
    let claims = door.sent.filter { $0.path == "account/claim" }
    #expect(claims.count == 3)
    #expect(claims[0].method == "POST")
    #expect(
      claims[0].body
        == #"{"pitch":"23456789ab","n":3,"proof":"c27dfb3a59323feee86727f58ca168181691c3127a818ecac782b1e02cfaeef0"}"#)
    #expect(claims.allSatisfy { $0.body?.contains("k3y") == false })

    door.refusals = [PitchError("claimed")]
    await #expect(throws: PitchError("claimed")) {
      try await calls.claim(pitch: "23456789ab", n: 3, key: "k3y", forAccount: "A")
    }
    #expect(door.sent.last?.body?.contains(#""forAccount":"A""#) == true)
    door.refusals = [PitchError("claimed")]
    #expect(try await calls.claim(pitch: "23456789ab", n: 3, key: "k3y", pause: { _ in }).pending == false)
    door.refusals = [PitchError("not-yours")]
    await #expect(throws: PitchError("not-yours")) {
      try await calls.claim(pitch: "23456789ab", n: 3, key: "k3y", pause: { _ in })
    }
  }

  /// The profile's BADGES row asks again after a failure (3.0.0 build 696 showed no row):
  /// a failure is tried again, three in all; signed out or badges off is an answer at once,
  /// and an account with no badges yet is a list (the row shows "none yet").
  @Test func mineIsAskedAgainForTheRow() async throws {
    let door = Door()
    door.answers["account/badges"] = .success(#"{"badges":[],"levels":0,"adornment":0}"#)
    let calls = BadgeCalls(send: door.send)
    let pause: @Sendable (Int) async -> Void = { _ in }

    door.refusals = [PitchError("network"), PitchError("server")]
    #expect(try await calls.mine(tries: 3, pause: pause) == MyBadges(known: [:], levels: 0, adornment: 0))
    #expect(door.sent.filter { $0.path == "account/badges" }.count == 3)

    door.sent = []
    door.refusals = [PitchError("network"), PitchError("network"), PitchError("network")]
    await #expect(throws: PitchError("network")) { try await calls.mine(tries: 3, pause: pause) }
    #expect(door.sent.count == 3)

    for off in ["signed-out", "badges-off"] {
      door.sent = []
      door.refusals = [PitchError(off)]
      #expect(try await calls.mine(tries: 3, pause: pause) == nil)
      #expect(door.sent.count == 1)
    }
  }

  /// A match of bots, played on this release's engine as a pitch keeps it (the engine's
  /// tests/node/badges.test.mjs `record`).
  static func botMatch(_ engine: Engine) throws -> MomentInputs {
    let setup = #"{"seed":12,"cpu":"both","computer":"pro","raising":"auto","mode":"match","start":{"year":2027,"month":1,"day":5,"hour":19,"min":0},"teams":{"A":{"name":"North","players":[{"name":"Alex"}]},"B":{"name":"South","players":[{"name":"Sam"}]}}}"#
    _ = try engine.call("new", json: setup)
    let h0 = try engine.hash()
    let start = try engine.call("snapshot")
    var log: [(a: JSONText, h: String?)] = []
    for _ in 0..<60 {
      let r = try JSONNode.parse(try engine.call("cpuPlay", json: "{}"))
      for st in r["steps"]?.items ?? [] { log.append((st["a"]!.raw, st["h"]?.string)) }
      if r["need"]?["kind"]?.string == "over" { return MomentInputs(start: start, h0: h0, log: log) }
    }
    throw PitchError("the match did not end")
  }

  @Test func theMomentOnTheEngine() throws {
    let played = try Self.botMatch(Engine(appVersion: "0.0-test"))
    let fresh = try Engine(appVersion: "0.0-test")
    // bots sit out
    #expect(try Badges.moment(engine: fresh, inputs: played, where: "pitch", date: "2027-01-05", players: []).isEmpty)
    // the same seats as people's: a first match is Played, Beginner; yours first
    let seats = [
      MomentSeat(side: "A", seat: 1, name: "Alex", me: false, guest: true),
      MomentSeat(side: "B", seat: 1, name: "Sam", me: true, guest: false),
    ]
    let cards = try Badges.moment(
      engine: fresh, inputs: played, where: "pitch", date: "2027-01-05", players: seats, botsAsPeople: true)
    #expect(cards.map(\.name) == ["Sam", "Alex"])
    #expect(cards.allSatisfy { $0.changes.contains { $0.id == "played" && $0.to == "beginner" } })
    #expect(cards.allSatisfy { $0.hasNews })
    // known already at Beginner: nothing new for Played
    let known = seats.map { s -> MomentSeat in
      var s = s
      s.known = ["played": BadgeCount(1, 1)]
      return s
    }
    let again = try Badges.moment(
      engine: fresh, inputs: played, where: "pitch", date: "2027-01-05", players: known, botsAsPeople: true)
    #expect(again.allSatisfy { !$0.changes.contains { $0.id == "played" } })
    #expect(Badges.changeWords(cards[0].changes.first { $0.id == "played" }!).hasSuffix(", Beginner"))
    // Win streak is a best run, not a sum: two wins known, one more win announces nothing
    // (the last two might not have been in a row; Codex on #211)
    let streaky = seats.map { s -> MomentSeat in
      var s = s
      s.known = ["winStreak": BadgeCount(2, 0), "winner": BadgeCount(2, 0)]
      return s
    }
    let won = try Badges.moment(
      engine: fresh, inputs: played, where: "pitch", date: "2027-01-05", players: streaky, botsAsPeople: true)
    #expect(won.allSatisfy { !$0.changes.contains { $0.id == "winStreak" } })
    // a log the engine cannot rebuild: no moment, no error
    var broken = played
    broken.log.removeLast()
    #expect(try Badges.moment(engine: fresh, inputs: broken, where: "pitch", date: "2027-01-05", players: seats).isEmpty)
  }
}

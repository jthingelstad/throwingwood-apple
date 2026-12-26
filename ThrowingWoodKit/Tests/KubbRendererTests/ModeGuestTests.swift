import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

@MainActor private final class Seats: PitchIdentityStore {
  var kept: [String: PitchIdentity] = [:]
  func load(pitch: String, observing: Bool) -> PitchIdentity? { kept[pitch] }
  func save(pitch: String, observing: Bool, _ identity: PitchIdentity) { kept[pitch] = identity }
  func forget(pitch: String, observing: Bool) { kept[pitch] = nil }
}

@MainActor private func soon(_ test: () -> Bool, line: Int = #line) async throws {
  for _ in 0..<5000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout at line \(line)")
}

/// A mode's shared pitches for a player with no account, or with one and no profile yet: made,
/// joined, watched, moved from and found again as an account's are (Jamie, 2026-12-25: "Once
/// live everyone should engage with them the same.").
@Suite(.tags(.everyChange)) @MainActor struct ModeGuestTests {
  /// What the api was asked, and its pitches.
  private final class Asked: @unchecked Sendable {
    let lock = NSLock()
    private var all: [(path: String, body: JSONNode?)] = []
    func add(_ request: URLRequest) {
      let body = request.httpBody.flatMap { try? JSONNode.parse(String(decoding: $0, as: UTF8.self)) }
      lock.withLock { all.append((request.httpMethod! + " " + request.url!.lastPathComponent, body)) }
    }
    var paths: [String] { lock.withLock { all.map(\.path) } }
    var made: JSONNode? { lock.withLock { all.last { $0.path == "POST pitches" }?.body } }
  }

  private let defaults = UserDefaults(suiteName: UUID().uuidString)!
  private let host = "abcdefghjk", next = "kjk4t4fuewp2"

  private func api(_ code: String, _ variant: String?, asked: Asked = Asked(), session: Bool = false, status: Int = 200,
                   faded: Bool = false) -> AccountAPI {
    let kept = MemoryAccountSession()
    if session { kept.save(name: "tw_session", value: "anna.token") }
    let scene = variant.flatMap { PitchClient.modeScenes[$0] } ?? "day"
    let mode = variant.map { #","variant":"\#($0)""# + ($0 == "speed" ? #","game":"kingrace""# : "") } ?? ""
    let pitch = #"{"pitch":{"code":"\#(code)","mode":"invite","quick":\#(!session),"scene":"\#(scene)"\#(mode)\#(faded ? #","faded":5"# : "")}}"#
    return AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0", session: kept) { request in
      asked.add(request)
      let body = request.url!.lastPathComponent == "account" ? #"{"account":{"id":"anna","email":"","card":null}}"# : pitch
      return (Data((status == 200 ? body : #"{"error":{"code":"no-pitch"}}"#).utf8),
              HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
    }
  }

  private func pitch(_ variant: String?, code: String = "abcdefghjk") -> FakePitch {
    let fake = FakePitch(code: code)
    if let variant { fake.doc = JSONText(#"{"variant":"\#(variant)","settings":{"scene":"\#(PitchClient.modeScenes[variant]!)"}}"#) }
    fake.v = variant == nil ? 0 : 1
    return fake
  }

  private func open(_ fake: FakePitch, _ variant: String, _ api: AccountAPI?, as player: BaseballPitch.Player = .guest(name: "Brave Birch"),
                    _ role: BaseballPitch.Role = .join, seats: Seats = Seats(), welcomes: Bool = false, late: Bool = false, configure: (@MainActor (OnlinePitch) -> Void)? = nil) async throws -> BaseballPitch {
    // CI runs many suites on this one actor: an answer can wait for minutes there
    var timing = PitchClient.Timing()
    timing.answer = .seconds(900)
    return try await BaseballPitch.open(
      socket: URL(string: "ws://127.0.0.1:1")!, api: api, version: "0.0-test", player: player, role: role,
      link: role == .host ? nil : PitchLink(fake.code), welcomes: welcomes, late: late, innings: 6, variant: variant, level: "easy", lag: 0, defaults: defaults,
      identities: seats, reveals: MemoryPitchReveals(), factory: fake.factory, timing: timing, joinWait: .seconds(900), configure: configure)
  }

  @Test(arguments: ["baseball", "power", "speed"]) func aGuestMakesJoinsAndWatches(_ mode: String) async throws {
    let fake = pitch(mode), asked = Asked(), guest = api(host, mode, asked: asked)
    let a = try await open(fake, mode, guest, .host)
    defer { a.close() }
    #expect(asked.paths == ["POST pitches"], "nobody is asked who they are")
    let sent = try #require(asked.made)
    #expect(sent["quick"]?.bool == true && sent["variant"]?.string == mode && sent["scene"]?.string == PitchClient.modeScenes[mode])
    #expect(sent["game"]?.string == (mode == "speed" ? "kingrace" : nil))
    let b = try await open(fake, mode, guest, as: .guest(name: "Lucky Larch"))
    defer { b.close() }
    // a display watches with no account, and with no api to ask
    let c = try await open(fake, mode, nil, as: .guest(name: "TV"), .watch)
    defer { c.close() }
    try await soon { [a, b, c].allSatisfy { $0.online.stage == .match } }
    #expect(a.side == "A" && b.side == "B" && c.side == nil && c.online.observing)
    #expect(a.accountID == nil && a.guest && a.online.sideName("B") == "Lucky Larch")
    #expect(!fake.links.contains { $0.sent("join").contains { $0["card"] != nil } })
  }

  @Test func signedInWithNoProfileIsTheSame() async throws {
    let fake = pitch("power"), asked = Asked()
    let a = try await open(fake, "power", api(host, "power", asked: asked, session: true), as: .account("anna", name: "Brave Birch"), .host)
    defer { a.close() }
    #expect(asked.made?["mode"]?.string == "invite" && asked.made?["quick"] == nil, "a lasting pitch, the account's own")
    #expect(!asked.paths.contains { $0.hasSuffix("card-token") })
    #expect(a.accountID == "anna" && a.guest)
    #expect(ModeLobbyState(a)?.places.first??.name == "Brave Birch")
  }

  /// "Unreachable" is said while the connection is still tried: a join waits its whole time.
  @Test func aSlowConnectionIsWaitedFor() async throws {
    let fake = pitch("power")
    var slow: OnlinePitch?, came: BaseballPitch?
    fake.nextDeaf = true
    let opening = Task { came = try await open(fake, "power", api(host, "power"), .host) { slow = $0 } }
    try await soon { fake.links.first?.sent("join").isEmpty == false }
    slow?.stage = .unreachable
    try await Task.sleep(for: .milliseconds(100))
    #expect(came == nil)
    fake.links[0].drop()
    try await opening.value
    defer { came?.close() }
    #expect(came?.side == "A")
  }

  /// A device that has never thrown sees who plays before it takes a side.
  @Test func aVisitorIsWelcomedFirst() async throws {
    let fake = pitch("power"), guest = api(host, "power"), seats = Seats()
    let a = try await open(fake, "power", guest, .host, welcomes: true)
    defer { a.close() }
    #expect(!a.welcoming && a.side == "A", "whoever made it is no visitor")
    let b = try await open(fake, "power", guest, as: .guest(name: "Lucky Larch"), seats: seats, welcomes: true)
    try await soon { ModeLobbyState(b)?.places.first??.name == "Brave Birch" }
    #expect(ModeLobbyState(a)?.line == "The game starts when they open it. The link ends a day after everyone leaves.")
    let state = try #require(ModeLobbyState(b))
    #expect(state.visitor && state.hostName == "Brave Birch" && state.places[1] == nil)
    #expect(b.side == nil && a.online.stage == .lobby)
    try await b.welcomed()
    #expect(!b.welcoming && b.side == "B")
    try await soon { a.online.stage == .match && b.online.stage == .match }
    b.close()
    let back = try await open(fake, "power", guest, as: .guest(name: "Lucky Larch"), seats: seats, welcomes: true)
    defer { back.close() }
    #expect(back.side == "B")
  }

  /// The host takes everyone to another mode, or to Kubb, and a guest goes along.
  @Test(arguments: [("baseball", "power"), ("power", "speed"), ("speed", nil)] as [(String, String?)])
  func aGuestMovesTheGroupAndFollows(_ from: String, _ to: String?) async throws {
    let fake = pitch(from), asked = Asked(), there = api(next, to, asked: asked)
    fake.refuseStart = "away"  // between games
    var sent: PitchMove??
    let a = try await open(fake, from, api(host, from), .host) { $0.onMove = { _ in } }
    let b = try await open(fake, from, api(host, from), as: .guest(name: "Lucky Larch")) { $0.onMove = { sent = $0 } }
    defer { a.close(); b.close() }
    #expect(a.online.mayMove && !b.online.mayMove)
    #expect(await a.online.stayers(to: to).isEmpty)
    let move = try await a.online.move(to: to, api: there)
    #expect(asked.made?["quick"]?.bool == true && asked.made?["variant"]?.string == to)
    #expect(asked.made?["scene"]?.string == (to.flatMap { PitchClient.modeScenes[$0] } ?? "day"))
    try await soon { sent != nil }
    #expect(sent == move)
    #expect(await PitchMove.follows(move, offers: { _ in true }, api: there))
    #expect(try await !PitchMove.follows(PitchMove(code: next, plays: PitchGame("power")!, from: b.online.link, current: PitchGame("speed")!), offers: { _ in false }, api: there))
    let other = pitch(to, code: next)
    let c = try await open(other, to ?? "kubb", there, as: .guest(name: "Lucky Larch"))
    defer { c.close() }
    #expect(c.online.stage == .lobby && c.accountID == nil)
  }

  /// Whoever played goes to the next pitch before those with no place here, a display at once:
  /// the first to come there take its places.
  @Test func thePlayersFollowBeforeTheWatchers() async throws {
    let fake = pitch("power"), there = api(next, "baseball")
    fake.refuseStart = "away"  // between games
    var went: [String] = []
    func follower(_ name: String) -> @MainActor (OnlinePitch) -> Void {
      { $0.moveWait = .init(played: .milliseconds(80), others: .milliseconds(500)); $0.onMove = { _ in went.append(name) } }
    }
    let a = try await open(fake, "power", api(host, "power"), .host) { $0.onMove = { _ in } }
    let b = try await open(fake, "power", api(host, "power"), as: .guest(name: "Lucky Larch"), configure: follower("played"))
    let c = try await open(fake, "power", api(host, "power"), as: .guest(name: "Merry Maple"), configure: follower("no place"))
    let tv = try await open(fake, "power", api(host, "power"), as: .guest(name: "Tidy Thistle"), .watch, configure: follower("display"))
    defer { a.close(); b.close(); c.close(); tv.close() }
    #expect(b.side == "B" && c.side == nil && tv.online.observing)
    _ = try await a.online.move(to: "baseball", api: there)
    try await soon { went.count == 3 }
    #expect(went == ["display", "played", "no place"])
  }

  /// A host who only watched goes first, to stay the host, and sits last: in a place still free.
  @Test(arguments: [false, true]) func aHostWithNoPlaceLetsThePlayersSit(_ full: Bool) async throws {
    let old = pitch("power"), there = api(next, "baseball")
    old.refuseStart = "away"  // between games
    let a = try await open(old, "power", api(host, "power"), .host) { $0.onMove = { _ in } }
    defer { a.close() }
    #expect(a.side == "A")
    #expect(try await !a.online.move(to: "baseball", api: there).late)
    try await a.online.team(nil)
    try await soon { a.side == nil }
    #expect(try await a.online.move(to: "baseball", api: there).late)

    let new = pitch("baseball", code: next)
    new.refuseStart = "away"
    // the wait ends when the test says so: how long two players take to arrive is not measured
    let (over, end) = AsyncStream.makeStream(of: Void.self)
    var asked: Duration?
    let b = try await open(new, "baseball", there, late: true) {
      $0.moveWait.pause = { wait in
        asked = wait
        for await _ in over {}
      }
    }
    defer { b.close() }
    try await soon { asked != nil }
    #expect(b.side == nil && b.late && asked == .seconds(4))
    if full {
      let c = try await open(new, "baseball", there, as: .guest(name: "Lucky Larch"))
      let d = try await open(new, "baseball", there, as: .guest(name: "Merry Maple"))
      defer { c.close(); d.close() }
      #expect([c.side, d.side] == ["A", "B"])
      end.finish()
      try await soon { !b.late }
      try await Task.sleep(for: .milliseconds(50))
      #expect(b.side == nil && [c.side, d.side] == ["A", "B"])
    } else {
      end.finish()
      try await soon { b.side == "A" }
    }
  }

  @Test func theSeatIsTheDevicesAndStaysThroughASignIn() async throws {
    let own = Seats(), before = Seats()
    before.kept["abcdefghjk"] = PitchIdentity(member: "Guest_Member_002", key: "k1")
    let seats = SeatIdentities(own, guest: before)
    #expect(seats.load(pitch: "abcdefghjk", observing: false)?.member == "Guest_Member_002")
    seats.save(pitch: "abcdefghjk", observing: false, PitchIdentity(member: "Anna_Member_0001", key: "k2"))
    #expect(seats.load(pitch: "abcdefghjk", observing: false)?.member == "Anna_Member_0001")
    #expect(before.kept["abcdefghjk"]?.member == "Guest_Member_002", "a guest's own is left as it was")
    seats.forget(pitch: "abcdefghjk", observing: false)
    #expect(own.kept.isEmpty && before.kept.count == 1)
    seats.forget(pitch: "abcdefghjk", observing: false)
    #expect(before.kept.isEmpty, "the one that was shown and refused")
  }

  @Test func whoMayOpenASharedPitch() {
    let access = ModeAccess(api: api(host, "power"), defaults: defaults)
    func launch(_ variant: String, _ store: AccountStore?, _ link: PitchLink? = nil) -> ModeLaunch {
      ModeLaunch(variant: variant, name: "Brave Birch", access: access, account: store, socket: URL(string: "ws://127.0.0.1:1")!, link: link) { _, _ in }
    }
    let out = AccountStore(api: api(host, "power"), defaults: defaults), watching = PitchLink(host)?.observing(true)
    #expect(launch("power", out).player == nil && launch("power", out).sharesPitches)
    #expect(!launch("lesson", out).sharesPitches)
    #expect(!launch("power", nil).sharesPitches, "an app that has to update first")
    // a TV: nobody is signed in there, and it may have no way to ask
    #expect(launch("power", nil, watching).sharesPitches)
    var display = launch("power", nil)
    display.display(api: api(host, "power"), language: LanguageSettings(api: api(host, "power"), defaults: defaults)) { nil }
    #expect(display.sharesPitches && display.player == nil)
  }

  // MARK: A guest's Games

  private let names = try? Names(engine: Engine(appVersion: "4.0.0"))
  private func played(_ code: String, _ n: Int, ended: String? = nil, variant: String? = "power", guest: Bool? = true) {
    OnlineGames.started(code: code, n: n, side: "A", names: ["A": "Brave Birch", "B": "Lucky Larch"], variant: variant, guest: guest,
                        now: 1000 * n, in: defaults)
    if let ended { OnlineGames.ended(code: code, n: n, winner: ended, now: 1000 * n + 500, in: defaults) }
  }

  @Test func itWaitsInGames() async throws {
    defaults.set("aaaaaaaa2222", forKey: "com.throwingwood.modes.power.guest")
    played("bbbbbbbb2222", 1, ended: "B")
    played("bbbbbbbb2222", 2)
    played("cccccccc2222", 3, ended: "A")
    played("dddddddd2222", 4, variant: nil, guest: nil)
    played("eeeeeeee2222", 5, variant: "baseball")
    played("ffffffff2222", 6, guest: false)
    let games = ModeGames(defaults: defaults)
    games.refresh(["power"], player: nil, names: names)
    let rows = games.rows("power").filter { $0.id.contains("2222") }
    #expect(rows.map(\.place) == [
      .pitch("aaaaaaaa2222"), .game("cccccccc2222", 3), .pitch("bbbbbbbb2222"), .game("bbbbbbbb2222", 1),
    ])
    #expect(rows.map(\.line) == ["Send the link again, or play when they come.", "You won", "Under way", "You lost"])
    #expect(rows[1].name == "You vs Lucky Larch" && rows.map(\.open) == [true, false, true, false])
    // with a profile an account's own list has theirs: only what a guest left to finish stays
    games.refresh(["power"], player: Account(id: UUID().uuidString, email: "", newsletter: false, card: AccountCard(name: "Anna", king: "day", city: nil)))
    #expect(games.rows("power").map(\.place) == [.pitch("bbbbbbbb2222")])
  }

  @Test func whatHasGoneWaitsNoLonger() async throws {
    defaults.set("aaaaaaaa2222", forKey: "com.throwingwood.modes.power.guest")
    played("bbbbbbbb2222", 1, ended: "A")
    played("bbbbbbbb2222", 2)
    let games = ModeGames(defaults: defaults)
    games.refresh(["power"], player: nil, names: names)
    await games.load("power", api: api(host, "power", status: 503), player: nil)
    #expect(games.rows("power").filter(\.open).count >= 2, "no answer takes nothing away")
    await games.load("power", api: api("bbbbbbbb2222", "power", faded: true), player: nil)
    #expect(!games.rows("power").contains { $0.id.contains("2222") && $0.open })
    #expect(games.rows("power").contains { $0.place == .game("bbbbbbbb2222", 1) }, "its finished game is still there to see")
    #expect(BaseballPlayer.recent("power", owner: nil, defaults: defaults) == nil)
  }
}

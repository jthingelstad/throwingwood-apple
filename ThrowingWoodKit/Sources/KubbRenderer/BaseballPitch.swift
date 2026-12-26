import Foundation
import KubbEngine
import KubbPitch
import Observation

/// The local 4.x entry and the loopback cross-client tests share this route.
/// A seat, a replay and the actor are always the real pitch controller's.
@Observable @MainActor final class BaseballPitch {
  enum Role { case host, join, watch }
  /// Who comes to it: a signed-in player (nil: whoever the session is, a local test's), or a
  /// guest. `name` is this device's: a player goes by their profile's where they have one.
  enum Player {
    case account(String?, name: String), guest(name: String)
  }
  let online: OnlinePitch
  let hand: HandGame
  /// Who was signed in as it was opened, nil for a guest.
  let accountID: String?
  /// A guest to the pitch: its games are on no account's list.
  let guest: Bool
  /// A Quick Pitch, a guest's: it ends a day after everyone leaves.
  private(set) var quick = false
  private var begunFor: Int?
  /// A visitor looking at the pitch before they come on it (`ModeWelcome`): no side is taken.
  private(set) var welcoming = false
  private var starting = false
  private var closed = false
  private(set) var refused = false
  /// Why the last start was refused, when there are words for it.
  private(set) var refusal: String?

  struct Server {
    let socket: URL
    let api: URL

    init(pitch: URL, api: URL) throws {
      guard let port = pitch.port, (1...65535).contains(port),
        let apiPort = api.port, (1...65535).contains(apiPort),
        pitch.absoluteString == "ws://127.0.0.1:\(port)",
        api.absoluteString == "http://127.0.0.1:\(apiPort)/api"
      else { throw PitchError("local-only") }
      socket = pitch
      self.api = api
    }

    @MainActor func account(cookie: String, version: String) throws -> AccountAPI {
      let parts = cookie.split(separator: "=", maxSplits: 1)
      guard parts.count == 2, parts[0] == "tw_session", parts[1].allSatisfy({ $0.isASCII && !$0.isWhitespace && $0 != ";" })
      else { throw PitchError("signed-out") }
      let session = MemoryAccountSession()
      session.save(name: String(parts[0]), value: String(parts[1]), appleUser: nil)
      return AccountAPI(base: api, appVersion: version, session: session)
    }
  }

  init(
    online: OnlinePitch, accountID: String?, lag: TimeInterval, defaults: UserDefaults
  ) throws {
    self.online = online
    self.accountID = accountID
    guest = online.emotes.cards?.current() == nil
    hand = try HandGame(appVersion: online.appVersion, defaults: defaults,
                        directory: .temporaryDirectory, lag: lag, online: online)
  }

  static func open(
    server: Server, cookie: String, version: String, role: Role, link: PitchLink? = nil,
    innings: Int = 6, variant id: String = "baseball", level: String = "easy", lag: TimeInterval = 0,
    defaults: UserDefaults, identities: any PitchIdentityStore, reveals: any PitchRevealStore,
    configure: (@MainActor (OnlinePitch) -> Void)? = nil
  ) async throws -> BaseballPitch {
    guard (6...9).contains(innings), link != nil || role == .host else { throw PitchError("bad-pitch") }
    let account = try server.account(cookie: cookie, version: version)
    account.inUse = role != .watch
    return try await open(socket: server.socket, api: account, version: version, player: .account(nil, name: ""), role: role,
                          link: link, innings: innings, variant: id, level: level, lag: lag, defaults: defaults,
                          identities: identities, reveals: reveals, configure: configure)
  }

  /// `api` nil: a display with no way to ask about the pitch, which its link opens.
  static func open(
    socket: URL, api: AccountAPI?, version: String, player: Player, role: Role, link: PitchLink?, welcomes: Bool = false, late: Bool = false, innings: Int, variant id: String,
    level: String, lag: TimeInterval, defaults: UserDefaults, identities: any PitchIdentityStore, reveals: any PitchRevealStore,
    factory: PitchClient.Factory? = nil, timing: PitchClient.Timing = .init(), joinWait: Duration = .seconds(12), configure: (@MainActor (OnlinePitch) -> Void)? = nil
  ) async throws -> BaseballPitch {
    guard (6...9).contains(innings), link != nil || role == .host else { throw PitchError("bad-pitch") }
    guard let plays = PitchGame(id) else { throw PitchError("variant") }
    let variant = plays.variant
    var name: String, accountID: String?, carded = false
    switch player {
    case .guest(let own): name = own
    case .account(let owner, let own):
      guard let node = try await api?.send("account")["account"], let found = node["id"]?.string else { throw PitchError("no-card") }
      guard owner == nil || owner == found else { throw PitchError("account-changed") }
      accountID = found
      // no profile yet: there is no card to show, so the pitch has a guest (as on Kubb's)
      carded = node["card"]?["name"]?.string != nil
      name = node["card"]?["name"]?.string ?? own
    }
    var code: PitchLink, quick = false, mine = false
    if let link, api == nil {
      code = link
    } else {
      let record = if let link {
        try await api?.send("pitch/\(link.code)", query: [.init(name: "variant", value: "any")])["pitch"]
      } else { try await api?.makeFriendPitch(plays, quick: accountID == nil) }
      // a link is its mode's: which of Speed's games it plays is the pitch's to say
      guard let record, let made = PitchGame(of: record), made.isPlayed(on: record),
        link == nil ? made == plays : made.variant == variant, let pitch = PitchRecord.read(record), pitch.faded == nil,
        let found = PitchLink(pitch.code), link == nil || link?.code == found.code
      else { throw PitchError("no-pitch") }
      code = found
      (quick, mine) = (record["quick"]?.bool == true, record["mine"]?.bool == true)
    }
    let watch = role == .watch
    var cards = PitchCards.guest
    if carded, let api {
      let keeper = CardKeeper(ask: { try await api.cardToken(pitch: $0, watch: $1) })
      keeper.use(pitch: code.code, watch: watch)
      guard await keeper.ensure() != nil else {
        throw PitchError(keeper.elsewhere ? "active-elsewhere" : "no-card")
      }
      cards = PitchCards(current: { keeper.current() }, renew: { await keeper.renew() },
                         elsewhere: { keeper.elsewhere }, none: { keeper.none })
    }
    let source = EngineCatalog.bundled
    let catalog = variant == nil ? source : EngineCatalog(newest: source.newestDirectory)
    guard catalog.newest == "4.1" else { throw PitchError("version") }
    let game = try OnlinePitch(
      url: socket, link: code.observing(watch), create: !watch,
      name: name, throw: variant == "speed" ? ThrowChoice.standard : level, appVersion: version, store: ObserverMemberIDStore(),
      observerStore: ObserverMemberIDStore(), timing: timing, defaults: defaults, identities: identities, reveals: reveals,
      factory: factory, catalog: catalog, variant: variant, cards: cards)
    game.facesOn = true
    let room = try BaseballPitch(online: game, accountID: accountID, lag: lag, defaults: defaults)
    room.joinWait = joinWait
    room.quick = quick
    room.welcoming = welcomes && role == .join && !mine
    room.late = late && role == .join
    do {
      configure?(game)
      try await room.enter(innings: role == .host && id == "baseball" ? innings : 6)
      return room
    } catch {
      game.close()
      throw error
    }
  }

  /// Onto the pitch: joined, seated, and the next game begun by itself.
  func enter(innings: Int = 6) async throws {
    online.connect()
    try await waitForJoin()
    hand.followPitch()
    if online.stage == .lobby, !online.observing {
      if innings != 6 { try await chooseInnings(innings) }
      // back where they have a place: no visitor
      if side != nil { welcoming = false }
      if late, side == nil { sitLater() } else if !welcoming { try await takeSeat() }
    }
    try Task.checkCancellation()
    online.changed = { [weak self] in self?.fill() }
    fill()
  }

  /// How long a join may take before the player is told; longer in tests on a busy machine.
  var joinWait: Duration = .seconds(12)

  func waitForJoin() async throws {
    let until = ContinuousClock.now + joinWait
    while ContinuousClock.now < until {
      switch online.stage {
      case .lobby, .match:
        if online.pitch.status == .open { return }
      case .connecting, .reconnecting: break
      // said while the client keeps trying (OnlinePitch.reconnectingFor): `joinWait` decides
      case .unreachable where online.pitch.finalError == nil && [.connecting, .reconnecting].contains(online.pitch.status): break
      case .update: throw PitchError("version")
      case .elsewhere: throw PitchError("active-elsewhere")
      default: throw online.pitch.finalError ?? PitchError("join")
      }
      try online.tick(1.0 / 60)
      try await Task.sleep(for: .milliseconds(16))
    }
    throw PitchError("timeout")
  }

  var document: JSONNode? { try? JSONNode.parse(online.pitch.document) }
  var innings: Int { document?["variantOptions"]?["innings"]?.int ?? 6 }
  var side: String? {
    guard !online.observing else { return nil }
    if online.stage == .match { return online.controller.playingSide }
    return online.members.first { $0.you }?.side
  }
  var ready: Bool {
    !closed && online.stage == .match && online.pitch.status == .open &&
      online.controller.state == .match && !online.controller.inFlight && !online.controller.pending && online.controller.lanes?.settled != false && !online.board.playing && !online.board.raiseShowing &&
      (online.controller.lanes != nil || online.displayedSeq == online.controller.sequence) && online.board.need?.variant?.id == online.pitch.variant
  }
  var mayAct: Bool {
    ready && side != nil && online.controller.mayAct && online.board.acceptsInput &&
      (hand.canThrow || hand.choosing || hand.placing || online.board.raiseIsOurs || online.board.need?.kind == "punish")
  }

  /// The host who only watched the pitch they brought everybody from came first, to stay the
  /// host: the players sit first, and they take a place after that, if one is still free (the
  /// web's `seatsLate`).
  private(set) var late = false
  private func sitLater() {
    let wait = online.moveWait
    Task { [weak self] in
      await wait.pause(wait.others)
      guard let self, !closed else { return }
      late = false
      try? await takeSeat()
    }
  }

  /// An invitation fills the first free side. Lua rechecks it if the other
  /// player has filled it concurrently. A full lobby leaves us watching.
  private func takeSeat() async throws {
    if many {
      // eight places in one list: whichever side has fewer
      for _ in 0..<3 where online.stage == .lobby && side == nil && racers.count < Self.places {
        try await online.team(online.players("B").count < online.players("A").count ? "B" : "A")
      }
      return
    }
    for team in ["A", "B"] where online.stage == .lobby && side == nil && online.players(team).isEmpty {
      try await online.team(team)
    }
  }

  /// Kubb 99: up to eight people, a lane each, and computers in the rest.
  nonisolated static let places = 8
  var many: Bool { online.pitch.plays.isMany }
  /// Its people in the order of their lanes: A1, B1, A2, B2, as the engine's line-up has them.
  var racers: [PitchMember] {
    let a = online.players("A").compactMap(\.member), b = online.players("B").compactMap(\.member)
    return (0..<max(a.count, b.count)).flatMap { i in [a, b].compactMap { i < $0.count ? $0[i] : nil } }
  }
  /// The computers that would take the lanes nobody has, by name.
  var computers: [String] {
    guard many, let line = try? online.controller.pitchCall(
      "lineup", [("doc", .raw(online.pitch.document)), ("members", online.pitch.membersJSON)]),
      let players = line["players"] else { return [] }
    return PitchClient.lanes(of: players).compactMap { $0.racer["cpu"]?.bool == true ? $0.racer["name"]?.string : nil }
  }
  /// The computers' level, Beginner unless the host picked.
  var level: String { document?["variantOptions"]?["level"]?.string ?? "beginner" }
  func chooseLevel(_ level: String) async throws {
    guard many, ["beginner", "club", "pro"].contains(level), online.stage == .lobby, online.isHost, !online.observing
    else { throw PitchError("options") }
    let options: JS = .object([("variantOptions", .object(level == "beginner" ? [] : [("level", .string(level))]))])
    _ = try await online.controller.reduce("setOptions", fields: [("options", options)])
    guard self.level == level else { throw PitchError("options") }
  }
  /// Somebody may start it: a Kubb 99 with one person in it, any other game with both sides.
  private var seated: Bool {
    many ? !racers.isEmpty : !online.players("A").isEmpty && !online.players("B").isEmpty
  }

  /// PLAY AS GUEST, or PLAY, on the welcome.
  func welcomed() async throws {
    guard welcoming else { return }
    // the welcome stays until the place is theirs: no "You are watching" in between
    defer { welcoming = false }
    try await takeSeat()
  }

  func chooseInnings(_ n: Int) async throws {
    guard (6...9).contains(n), online.stage == .lobby, online.isHost, !online.observing else {
      throw PitchError("options")
    }
    // six is what a game has that says nothing, so it is left out (the web's pickedOptions)
    let options: JS = .object([("variantOptions", .object(n == 6 ? [] : [("innings", .int(n))]))])
    _ = try await online.controller.reduce("setOptions", fields: [("options", options)])
    guard innings == n else { throw PitchError("options") }
  }

  /// Who a race waits for: a racer with a place who is not here (the web's `missing`). A
  /// mode that takes turns starts without them.
  var waitingFor: String? {
    guard online.pitch.variant == "speed", !many, online.stage == .lobby, online.pitch.status == .open else { return nil }
    let seated = ["A", "B"].map { online.players($0) }
    guard seated.allSatisfy({ !$0.isEmpty }) else { return nil }
    return seated.joined().lazy.compactMap(\.member).first { !$0.connected && !$0.you }?.name
  }

  /// Like src/modes/pitch.js fill(), start just once per lobby number, and again once a
  /// racer who was away is back.
  private func fill() {
    guard !closed, !starting, !many, !online.observing, online.isHost, online.stage == .lobby,
      online.pitch.status == .open, online.canStart, seated
    else { return }
    guard waitingFor == nil else {
      begunFor = nil
      refused = false
      return
    }
    let n = document?["n"]?.int ?? 0
    guard begunFor != n else { return }
    begunFor = n
    Task { [weak self] in
      guard let self, !self.closed, self.online.stage == .lobby else { return }
      do { try await self.start() } catch { self.refused = true }
      // a racer went as it started: it begins by itself once they are back
      self.fill()
    }
  }

  func start(seed: Int = Int.random(in: 1...0x7fffffff)) async throws {
    guard !closed, online.isHost, !online.observing else { throw PitchError("not-host") }
    if starting || online.stage == .match { return }
    starting = true
    defer { starting = false }
    refused = false
    refusal = nil
    if many {
      // a place somebody left goes to a computer: only the people here race
      for _ in 0..<3 where online.stage == .lobby && racers.contains(where: { !$0.connected }) {
        let here = online.members.filter(\.connected).map { JS.string($0.id) }
        _ = try await online.controller.reduce("pruneTeams", fields: [("present", .array(here))])
      }
    }
    // an error the pitch gives no words for is still said: START never does nothing
    var landed = false
    do {
      landed = try online.stage == .lobby && seated
        && (online.controller.roomEngine()["engine"]?.string == "4.1" || online.pitch.variant == nil)
      if landed { landed = try await online.start(seed: seed, at: MatchClock.start().json) }
    } catch {
      refused = true
      throw error
    }
    guard landed else {
      refused = true
      refusal = online.note.isEmpty ? nil : online.note
      throw PitchError("start-refused")
    }
  }

  private var refreshAfter = ProcessInfo.processInfo.systemUptime + 86_400
  private var stuckSince: TimeInterval?
  var recovery: PitchController.Recovery? { ready ? online.controller.recovery : nil }

  /// Said over the pitch while the player whose turn it is has gone. Theirs to take for a
  /// week, then this player may end the game.
  var awayLine: String? {
    guard online.stage == .match, online.pitch.status == .open, let name = online.controller.awayPlayer else { return nil }
    if case .overdue = recovery { return gameText("\(name) has not thrown for a week") }
    return gameText("\(name) is away. It is their turn: it keeps for a week.")
  }

  /// When each racer who is away was first seen gone, seconds of the system's uptime.
  private var gone: [String: TimeInterval] = [:]
  /// The lanes of people who are away now.
  var awayLanes: Set<String> {
    many && online.stage == .match ? online.awayLanes : []
  }
  /// Kubb 99's host puts out whoever has been away half a minute (the web's `putOutAway`);
  /// the pitch checks how long that is, and is asked again only 5 s later.
  func putOutAway(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
    if online.controller.inFlight { return }
    guard many, online.isHost, !online.observing, online.stage == .match, online.pitch.status == .open,
      online.board.need?.kind != "over", let lanes = online.controller.lanes else { gone = [:]; return }
    let away = awayLanes
    for (lane, id) in online.racing where id != online.pitch.you {
      guard away.contains(lane) else { gone[id] = nil; continue }
      let since = gone[id] ?? now
      gone[id] = since
      guard now - since >= Self.awaySeconds else { continue }
      gone[id] = now - Self.awaySeconds + 5
      _ = try? lanes.putOut(lane)
    }
  }
  nonisolated static let awaySeconds: TimeInterval = 31

  func checkWaiting() {
    let now = ProcessInfo.processInfo.systemUptime
    putOutAway(at: now)
    guard !online.observing, online.pitch.variant == "power" || online.pitch.variant == "baseball",
      ready, online.board.need?.kind != "over" else { stuckSince = nil; return }
    if now >= refreshAfter {
      refreshAfter = now + 86_400
      online.pitch.resync()
    }
    guard online.isHost, online.board.need?.kind == "togo", online.controller.stuckOpening,
      let n = online.controller.matchNumber else { stuckSince = nil; return }
    guard let start = stuckSince else { stuckSince = now; return }
    if now - start < 10 { return }
    stuckSince = now
    Task { [weak self] in
      guard let self, ready, online.isHost, online.controller.matchNumber == n, online.controller.stuckOpening else { return }
      try? await online.rematch()
    }
  }

  func recover(_ prompt: PitchController.Recovery) throws {
    guard ready, recovery == prompt else { throw PitchError("not-acting") }
    try online.controller.recover(prompt, at: online.board.stamp())
  }

  /// RESIGN is offered to a player for the whole match, not only on their own turn.
  var offersResign: Bool { side != nil && online.stage == .match && online.board.need?.kind != "over" }
  var mayResign: Bool {
    guard ready, let side, online.board.need?.kind != "over" else { return false }
    if let race = hand.race { return race.lanes[side]?.done == false }
    return online.controller.mayResign
  }

  func resign() throws {
    guard mayResign, let side else { throw PitchError("not-acting") }
    try hand.interrupt()
    if hand.race != nil { return try hand.clock.resign(game: hand, side: side) }
    try online.controller.resign(at: online.board.stamp())
  }

  func rematch(_ again: Bool = true) async throws {
    // whoever came by the link may ask, played or not, as on the web: only WATCH may not
    guard ready, !online.observing, online.board.need?.kind == "over" else { throw PitchError("not-over") }
    // a race of eight goes back to its lobby, where others may come in: its host starts it
    guard !many || online.isHost else { throw PitchError("not-host") }
    try await online.playAgain(again && !many)
  }

  func background() {
    try? hand.interrupt()
    online.background()
  }
  /// As Kubb's: the socket first, and it goes on trying by itself. A card gone old
  /// meanwhile is renewed when the pitch asks for one (`PitchClient.renewCard`).
  func foreground() {
    guard !closed else { return }
    online.foreground()
  }
  func close() {
    closed = true
    try? hand.interrupt()
    online.close()
  }
}

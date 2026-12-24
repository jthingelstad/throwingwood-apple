import Foundation
import KubbEngine
import KubbPitch
import Observation

/// The local 4.x entry and the loopback cross-client tests share this route.
/// A seat, a replay and the actor are always the real pitch controller's.
@Observable @MainActor final class BaseballPitch {
  enum Role { case host, join, watch }
  let online: OnlinePitch
  let hand: HandGame
  let accountID: String
  let enabled: Bool
  private let cards: CardKeeper
  private var begunFor: Int?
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

  private init(
    online: OnlinePitch, cards: CardKeeper, accountID: String, enabled: Bool, lag: TimeInterval, defaults: UserDefaults
  ) throws {
    self.online = online
    self.cards = cards
    self.accountID = accountID
    self.enabled = enabled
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
    return try await open(socket: server.socket, api: account, owner: nil, role: role, link: link, innings: innings,
                          variant: id, level: level, lag: lag, defaults: defaults, identities: identities, reveals: reveals,
                          configure: configure)
  }

  static func open(
    socket: URL, api account: AccountAPI, owner: String?, role: Role, link: PitchLink?, innings: Int, variant id: String,
    level: String, lag: TimeInterval, defaults: UserDefaults, identities: any PitchIdentityStore, reveals: any PitchRevealStore,
    configure: (@MainActor (OnlinePitch) -> Void)? = nil
  ) async throws -> BaseballPitch {
    guard (6...9).contains(innings), link != nil || role == .host else { throw PitchError("bad-pitch") }
    let version = account.appVersion
    let reply = try await account.send("account")
    guard let node = reply["account"], let accountID = node["id"]?.string,
      let name = node["card"]?["name"]?.string else { throw PitchError("no-card") }
    guard owner == nil || owner == accountID else { throw PitchError("account-changed") }
    let variant: String? = id == "kubb" ? nil : id
    guard variant == nil || PitchClient.modeScenes[id] != nil else { throw PitchError("variant") }
    let enabled = variant == nil || node["modes"]?.items.contains { $0.string == id } == true
    let ended = node["modesEnded"]?.items.contains { $0.string == id } == true
    guard enabled || (role == .join && ended) else { throw PitchError("variant") }
    let result: JSONNode
    if let link {
      result = try await account.send("pitch/\(link.code)", query: [.init(name: "variant", value: "any")])
    } else {
      result = try await account.send("pitches", method: "POST",
        body: .object([("mode", .string("invite"))] +
          (variant.map { [("variant", .string($0))] } ?? [("scene", .string("day"))]) +
          (variant == "speed" ? [("game", .string("kingrace"))] : [])))
    }
    guard let record = result["pitch"], record["variant"]?.string == variant,
      variant == nil || record["scene"]?.string == PitchClient.modeScenes[id],
      record["game"]?.string == nil || (id == "speed" && record["game"]?.string == "kingrace"), let pitch = PitchRecord.read(record), pitch.faded == nil,
      let code = PitchLink(pitch.code), link == nil || link?.code == code.code
    else { throw PitchError("no-pitch") }
    let watch = role == .watch
    let keeper = CardKeeper(ask: { try await account.cardToken(pitch: $0, watch: $1) })
    keeper.use(pitch: code.code, watch: watch)
    guard await keeper.ensure() != nil else {
      throw PitchError(keeper.elsewhere ? "active-elsewhere" : "no-card")
    }
    let source = try EngineCatalog.development()
    let catalog = variant == nil ? source : EngineCatalog(newest: source.newestDirectory)
    guard catalog.newest == "4.1" else { throw PitchError("version") }
    let game = try OnlinePitch(
      url: socket, link: code.observing(watch), create: !watch,
      name: name, throw: id == "speed" ? ThrowChoice.standard : level, appVersion: version, store: ObserverMemberIDStore(),
      observerStore: ObserverMemberIDStore(), defaults: defaults, identities: identities, reveals: reveals,
      catalog: catalog, variant: variant,
      cards: PitchCards(current: { keeper.current() }, renew: { await keeper.renew() }))
    let room = try BaseballPitch(online: game, cards: keeper, accountID: accountID,
                                 enabled: enabled, lag: lag, defaults: defaults)
    do {
      configure?(game)
      game.connect()
      try await room.waitForJoin()
      guard enabled || game.stage == .match else { throw PitchError("variant") }
      if enabled, game.stage == .lobby, !watch {
        if role == .host, id == "baseball", innings != 6 { try await room.chooseInnings(innings) }
        try await room.takeSeat()
      }
      try Task.checkCancellation()
      game.changed = { [weak room] in room?.fill() }
      room.fill()
      return room
    } catch {
      game.close()
      throw error
    }
  }

  private func waitForJoin() async throws {
    let until = ContinuousClock.now + .seconds(12)
    while ContinuousClock.now < until {
      switch online.stage {
      case .lobby, .match:
        if online.pitch.status == .open { return }
      case .connecting, .reconnecting: break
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
      online.controller.state == .match && !online.controller.pending && online.controller.lanes?.settled != false && !online.board.playing && !online.board.raiseShowing &&
      (online.controller.lanes != nil || online.displayedSeq == online.controller.sequence) && online.board.need?.variant?.id == online.pitch.variant
  }
  var mayAct: Bool {
    ready && side != nil && online.controller.mayAct && online.board.acceptsInput &&
      (hand.canThrow || hand.choosing || online.board.raiseIsOurs || online.board.need?.kind == "punish")
  }

  /// An invitation fills the first free side. Lua rechecks it if the other
  /// player has filled it concurrently. A full lobby leaves us watching.
  private func takeSeat() async throws {
    for team in ["A", "B"] where online.stage == .lobby && side == nil && online.players(team).isEmpty {
      try await online.team(team)
    }
  }

  func chooseInnings(_ n: Int) async throws {
    guard (6...9).contains(n), enabled, online.stage == .lobby, online.isHost, !online.observing else {
      throw PitchError("options")
    }
    let options: JS = .object([("variantOptions", .object([("innings", .int(n))]))])
    _ = try await online.controller.reduce("setOptions", fields: [("options", options)])
    guard innings == n else { throw PitchError("options") }
  }

  /// Like src/modes/pitch.js fill(), start just once per lobby number.
  private func fill() {
    guard !closed, !starting, !online.observing, enabled, online.isHost, online.stage == .lobby,
      online.pitch.status == .open, online.canStart, !online.players("A").isEmpty, !online.players("B").isEmpty
    else { return }
    let n = document?["n"]?.int ?? 0
    guard begunFor != n else { return }
    begunFor = n
    Task { [weak self] in
      guard let self, !self.closed, self.online.stage == .lobby else { return }
      do { try await self.start() } catch { self.refused = true }
    }
  }

  func start(seed: Int = Int.random(in: 1...0x7fffffff)) async throws {
    guard !closed, enabled, online.isHost, !online.observing else { throw PitchError("not-host") }
    if starting || online.stage == .match { return }
    starting = true
    defer { starting = false }
    refused = false
    refusal = nil
    guard online.stage == .lobby, !online.players("A").isEmpty, !online.players("B").isEmpty,
      try online.controller.roomEngine()["engine"]?.string == "4.1" || online.pitch.variant == nil,
      try await online.start(seed: seed, at: MatchClock.start().json) else {
      refused = true
      refusal = online.note.isEmpty ? nil : online.note
      throw PitchError("start-refused")
    }
  }

  private var refreshAfter = ProcessInfo.processInfo.systemUptime + 86_400
  private var stuckSince: TimeInterval?
  var recovery: PitchController.Recovery? { ready ? online.controller.recovery : nil }

  func checkWaiting() {
    let now = ProcessInfo.processInfo.systemUptime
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

  func resign() throws {
    guard ready, let side, online.board.acceptsInput, online.board.need?.kind != "over" else {
      throw PitchError("not-acting")
    }
    if hand.race != nil { return try hand.clock.resign(game: hand, side: side) }
    try online.act(JSONText(online.board.stamped(#"{"type":"resign","side":"\#(side)"}"#)))
  }

  func rematch(_ again: Bool = true) async throws {
    guard enabled, ready, side != nil, online.board.need?.kind == "over" else { throw PitchError("not-over") }
    try await online.playAgain(again)
  }

  func background() {
    try? hand.interrupt()
    online.background()
  }
  func foreground() async throws {
    guard !closed, await cards.ensure() != nil, !closed else { throw PitchError("no-card") }
    online.foreground()
    try await waitForJoin()
  }
  func close() {
    closed = true
    try? hand.interrupt()
    online.close()
  }
}

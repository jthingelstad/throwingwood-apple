import Foundation
import KubbEngine
import KubbPitch
import Testing
@testable import KubbRenderer

/// Optional loopback peer for a staged browser or Kotlin game. No device,
/// live account, release signing or client-specific test protocol on the wire.
@MainActor struct BaseballPeerTests {
  nonisolated private static let control = ProcessInfo.processInfo.environment["TW_SHARED_URL"]

  @Test(.enabled(if: control != nil, "needs a local browser or Kotlin game (TW_SHARED_URL)"))
  func playSharedPitch() async throws {
    let signal = try #require(Self.control.flatMap(URL.init(string:)))
    let port = try #require(signal.port)
    try #require(signal.absoluteString == "http://127.0.0.1:\(port)/apple")
    let config = URLSessionConfiguration.ephemeral
    config.httpCookieStorage = nil
    config.urlCache = nil
    let session = URLSession(configuration: config)
    let peer = Peer()
    defer { peer.close(); session.invalidateAndCancel() }
    while !Task.isCancelled {
      let (data, response) = try await session.data(from: signal)
      if (response as? HTTPURLResponse)?.statusCode == 204 {
        try await Task.sleep(for: .milliseconds(100))
        continue
      }
      try #require((response as? HTTPURLResponse)?.statusCode == 200)
      let command = try JSONNode.parse(String(decoding: data, as: UTF8.self))
      let answer: JS
      do {
        let state = try await peer.run(command)
        answer = .object([("ok", .bool(true))] + state)
      } catch {
        // Never print an incoming command, card, session or member key.
        answer = .object([("ok", .bool(false)), ("error", .string((error as? PitchError)?.code ?? "peer"))])
      }
      var req = URLRequest(url: signal)
      req.httpMethod = "POST"
      req.httpBody = Data(answer.ascii.utf8)
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      let (_, sent) = try await session.data(for: req)
      try #require((200...299).contains((sent as? HTTPURLResponse)?.statusCode ?? 0))
      if command["op"]?.string == "stop" { return }
    }
  }

  @MainActor private final class Peer {
    private var room: BaseballPitch?
    private var frames: Task<Void, Never>?
    private var failed = false
    private let id = UUID().uuidString
    private var configuration: (BaseballPitch.Server, String)?
    private var destination: PitchMove?
    private func configure(_ pitch: OnlinePitch) {
      pitch.onMove = { [weak self] move in self?.destination = move }
    }

    private func follow(_ move: PitchMove) async throws {
      guard let (server, cookie) = configuration, let defaults = UserDefaults(suiteName: id),
            let previous = room else { throw PitchError("config") }
      let api = try server.account(cookie: cookie, version: "4.0.0-dev")
      api.inUse = !move.link.observe
      try await move.verify(api: api)
      room = nil
      await previous.online.leave()
      previous.close()
      for attempt in 1...12 {
        do {
          room = try await BaseballPitch.open(
            server: server, cookie: cookie, version: "4.0.0-dev", role: move.link.observe ? .watch : .join,
            link: move.link, variant: move.variant ?? "kubb", defaults: defaults, identities: ObserverPitchIdentities(),
            reveals: MemoryPitchReveals(), configure: configure)
          return
        } catch let error as PitchError where move.link.observe && attempt < 12 && ["empty", "no-pitch", "join"].contains(error.code) {
          try await Task.sleep(for: .seconds(3))
        }
      }
    }

    func close() {
      frames?.cancel()
      frames = nil
      room?.close()
      room = nil
      configuration = nil
      destination = nil
      failed = false
      UserDefaults(suiteName: id)?.removePersistentDomain(forName: id)
    }

    func run(_ c: JSONNode) async throws -> [(String, JS)] {
      let op = c["op"]?.string ?? ""
      switch op {
      case "host", "join", "watch":
        close()
        guard let socket = c["pitchUrl"]?.string.flatMap(URL.init(string:)),
          let api = c["apiUrl"]?.string.flatMap(URL.init(string:)), let cookie = c["cookie"]?.string,
          let defaults = UserDefaults(suiteName: id)
        else { throw PitchError("config") }
        if let lang = c["locale"]?.string.flatMap(GameLanguage.init(rawValue:)) { ScreenWords.shared.use(lang) }
        let server = try BaseballPitch.Server(pitch: socket, api: api)
        configuration = (server, cookie)
        let room = try await BaseballPitch.open(
          server: server, cookie: cookie, version: "4.0.0-dev",
          role: op == "host" ? .host : op == "join" ? .join : .watch,
          link: c["code"]?.string.flatMap(PitchLink.init), innings: c["innings"]?.int ?? 6, variant: c["variant"]?.string ?? "baseball",
          defaults: defaults, identities: ObserverPitchIdentities(), reveals: MemoryPitchReveals(), configure: configure)
        self.room = room
        frames = Task { [weak self] in
          while !Task.isCancelled {
            do {
              try self?.advance()
              try await Task.sleep(for: .milliseconds(15))
            } catch {
              if !Task.isCancelled { self?.failed = true }
              break
            }
          }
        }
        return [("code", .string(room.online.link.code))]
      case "close", "stop": close(); return []
      default: break
      }
      if let destination { self.destination = nil; try await follow(destination) }
      guard let room, !failed else { throw PitchError("no-pitch") }
      let game = room.hand
      switch op {
      case "move":
        guard let (server, cookie) = configuration, let variant = c["variant"]?.string else { throw PitchError("config") }
        let api = try server.account(cookie: cookie, version: "4.0.0-dev")
        let move = try await room.online.move(to: variant == "kubb" ? nil : variant, api: api)
        try await follow(move)
        return [("code", .string(move.link.code))]
      case "state":
        let match = room.online.stage == .match
        let score = game.score
        func text(_ s: String?) -> JS { s.map(JS.string) ?? .null }
        let board = game.board
        let phase = game.race?.phase ?? score?.phase ?? (board.need?.kind == "togo" ? "lag" : board.need?.kind == "over" ? "over" : "play")
        let moves = (game.power?.moves ?? []).filter(\.ok).map { JS.string($0.id) }
        let lanes = (game.race?.lanes ?? [:]).map { id, value in
          (id, JS.object([("left", .int(value.left)), ("batons", .int(value.batons))]))
        }
        return [
          ("locale", .string(ScreenWords.shared.language.rawValue)),
          ("code", .string(room.online.link.code)), ("variant", .string(room.online.pitch.variant ?? "kubb")),
          ("observing", .bool(room.online.observing)),
          ("lanes", .object(lanes)),
          ("moves", .array(moves)),
          ("mode", .string(match ? "match" : room.online.stage == .lobby ? "lobby" : "waiting")),
          ("engine", .string(board.engine.engineVersion)),
          ("n", .int(room.online.controller.matchNumber ?? 0)),
          ("seq", .int(room.online.controller.lanes?.sequence ?? room.online.displayedSeq)), ("hash", .string(match ? room.online.displayedHash : "")),
          ("phase", text(phase)), ("kind", text(board.need?.kind)), ("mayAct", .bool(room.mayAct)),
          ("side", text(room.side)), ("turn", text(board.need?.side)), ("inning", .int(score?.inning ?? 0)),
          ("innings", .int(score?.innings ?? room.innings)), ("half", text(score?.half)),
          ("runsA", .int(score?.line["A"]?.R ?? 0)), ("runsB", .int(score?.line["B"]?.R ?? 0)),
          ("winner", text(game.race?.winner ?? board.need?.winner?.winner)), ("ready", .bool(room.ready)),
          ("stage", .string(String(describing: room.online.stage))),
        ]
      case "start": try await room.start(seed: c["seed"]?.int ?? 7)
      case "ready": break
      case "throw":
        guard room.mayAct, game.canThrow else { throw PitchError("not-acting") }
        guard let dial = game.board.dial.timing else {
          guard room.online.pitch.variant == nil, game.board.engine.minor.hasPrefix("3."),
            let plan = game.board.dial.plannedTimed, let contact = game.board.beginMeterInput()
          else { throw PitchError("not-acting") }
          let stop = c["miss"]?.bool == true ? 4.0 : plan.stop
          guard try room.online.applyTimedThrow(back: plan.back, stop: game.board.dial.timedSampleStop(stop),
                                                 contact: contact) else { throw PitchError("not-acting") }
          try advance()
          break
        }
        let now = ProcessInfo.processInfo.systemUptime
        let back = c["short"]?.bool == true ? 31 : dial.back
        let power = now + back / dial.descent
        let angle = c["miss"]?.bool == true ? 4.0 : dial.stop
        for time in [now, power, power + (back + angle) / dial.sweep] {
          if game.race != nil {
            let delay = time - ProcessInfo.processInfo.systemUptime
            if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
          }
          try game.down(.space, at: time)
          game.up(.space)
        }
        try advance()
      case "raise":
        guard room.mayAct, game.board.raiseIsOurs, try game.board.raise() else { throw PitchError("not-raising") }
      case "punish":
        guard room.mayAct, game.board.need?.kind == "punish", game.board.placement?.ok == true else {
          throw PitchError("not-placing")
        }
        try game.board.placePunishment()
      case "buy":
        guard room.mayAct else { throw PitchError("not-acting") }
        try game.buy(c["move"]?.string ?? "bonus")
      case "choose":
        guard room.mayAct, game.choosing else { throw PitchError("not-acting") }
        try game.bat(first: c["bat"]?.string != "last")
      case "place":
        guard room.mayAct, game.placing, game.score?.phase == "place" else { throw PitchError("not-placing") }
        try game.place()
      case "reconnect": room.background(); room.foreground(); try await room.waitForJoin()
      case "claim":
        guard let choice = room.recovery, case .overdue = choice else { throw PitchError("not-acting") }
        try room.recover(choice)
      case "resign": try room.resign()
      case "rematch": try await room.rematch(c["again"]?.bool != false)
      default: throw PitchError("operation")
      }
      return []
    }

    private func advance() throws {
      guard let room else { return }
      try room.hand.tick(dt: 1.0 / 60, at: ProcessInfo.processInfo.systemUptime)
      if room.online.board.playing {
        room.online.finishFlights()
        try room.online.board.skipPlayback()
      }
      if room.online.board.raiseShowing { try room.online.board.finishRaiseShows() }
      room.online.board.dismissHandoff()
    }
  }
}

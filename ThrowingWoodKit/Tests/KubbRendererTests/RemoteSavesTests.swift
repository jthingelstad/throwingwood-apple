import Foundation
import Testing
@testable import KubbPitch
@testable import KubbRenderer

/// The saved games the Apple TV's tests open (ThrowingWoodTVUITests/Saves): each is one
/// throw (`saves` says which) away from what it is named for. An engine that changes the
/// rules makes them old: write them again with TW_WRITE_REMOTE_SAVES=1 and this suite's name as the filter.
@Suite(.serialized) @MainActor struct RemoteSavesTests {
  enum Stop: String { case aim = "throw", end, raise, place, moves, choose, stuck }
  nonisolated static let saves: [(mode: HandGame.Mode, stop: Stop, by: String)] = [
    (.baseball, .end, "short"), (.power, .end, "best"), (.power, .raise, "short"), (.power, .moves, ""),
    (.power, .place, "AUTO ALL"),
  ]
  static let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(path: "ThrowingWoodTVUITests/Saves")
  static func file(_ mode: HandGame.Mode, _ stop: Stop) -> URL {
    folder.appending(path: "\(mode.rawValue)-\(stop.rawValue).json")
  }

  private func game(_ body: (HandGame) throws -> Void) throws {
    let id = UUID().uuidString, dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    try body(HandGame(appVersion: "test", defaults: defaults, directory: dir))
  }

  private func swing(_ game: HandGame, _ name: String) throws {
    let contact = try #require(game.board.beginMeterInput())
    let hand = try #require(HandGame.testThrow(name)).hand(#require(game.board.dial.timing))
    let thrown = try game.board.applyHand(hand, contact: contact)
    try #require(thrown)
  }

  /// Everything the computer and the pitch do by themselves, to the player's next say.
  private func next(_ game: HandGame, bot: (() -> Void)? = nil) throws -> Stop {
    for _ in 0..<2000 {
      try game.board.skipPlayback()
      if game.board.need?.kind == "over" { return .end }
      if game.raising { return .raise }
      if game.placing { return .place }
      if game.choosing { return .choose }
      if game.canThrow { return .aim }
      if game.board.computerTurn { bot?(); try game.board.skipComputer() } else { try game.tick(dt: 1 / 60, at: 0) }
    }
    return .stuck
  }

  /// Where one throw from a saved game leads, as the app itself plays it. An end counts only
  /// when that very throw brings it.
  private func after(_ text: String, _ mode: HandGame.Mode, _ how: String) throws -> Stop {
    var stop = Stop.stuck
    try game { g in
      try g.save(mode).write(text)
      try #require(g.kept(mode) == .resumable, "of an older engine: write it again")
      try g.resume(mode)
      try #require(try next(g) == .aim)
      try swing(g, how)
      var bot = false
      stop = try next(g) { bot = true }
      if bot && stop == .end { stop = .aim }
    }
    return stop
  }

  /// The turn's kubbs raised by AUTO ALL, as time passes.
  private func raiseAll(_ game: HandGame) throws {
    game.board.raiseRest()
    for _ in 0..<3000 where game.raising || !game.board.acceptsInput { try game.tick(dt: 1 / 60, at: 0) }
  }

  /// A game saved while its kubbs wait to be raised, with one of them out twice instead: a
  /// computer's kubb seldom is, and PLACE comes only then. nil with fewer than two to raise.
  private func outTwice(_ text: String) throws -> String? {
    guard var snap = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
      var save = snap["save"] as? [String: Any], var game = save["game"] as? [String: Any],
      var kubbs = game["kubbs"] as? [String: [String: Any]], game["phase"] as? String == "raise",
      let current = game["current"] as? String, let half = kubbs[current]?["inkBy"] else { return nil }
    let lying = kubbs.filter { id, k in
      id != current && k["where"] as? String == "pitch" && k["inkBy"] != nil
        && (k["pose"] as? [String: Any])?["standing"] as? Bool != true
    }
    guard let id = lying.keys.min() else { return nil }
    kubbs[id]?["where"] = "punish"
    kubbs[id]?["inkBy"] = half
    game["kubbs"] = kubbs
    game["punishQueue"] = [id]
    save["game"] = game
    snap["save"] = save
    return String(decoding: try JSONSerialization.data(withJSONObject: snap, options: .sortedKeys), as: UTF8.self)
  }

  /// AUTO ALL, then PLACE, then the throws.
  private func places(_ text: String) throws -> Bool {
    var ok = false
    try game { g in
      try g.save(.power).write(text)
      try #require(g.kept(.power) == .resumable, "of an older engine: write it again")
      try g.resume(.power)
      guard try next(g) == .raise else { return }
      try raiseAll(g)
      guard try next(g) == .place else { return }
      try g.board.placePunishment()
      ok = try next(g) != .place
    }
    return ok
  }

  private func moves(_ text: String) throws -> Bool {
    var ok = false
    try game { g in
      try g.save(.power).write(text)
      try #require(g.kept(.power) == .resumable, "of an older engine: write it again")
      try g.resume(.power)
      ok = g.canThrow && g.power?.moves.contains { $0.ok } == true
    }
    return ok
  }

  @Test(arguments: saves.indices) func eachSaveLeadsToItsCard(_ i: Int) throws {
    let (mode, stop, how) = Self.saves[i]
    let text = try String(contentsOf: Self.file(mode, stop), encoding: .utf8)
    if stop == .moves { #expect(try moves(text)) } else if stop == .place { #expect(try places(text)) } else { #expect(try after(text, mode, how) == stop) }
  }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["TW_WRITE_REMOTE_SAVES"] == "1", "writes the saves, on request"))
  func write() throws {
    try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
    for mode in [HandGame.Mode.baseball, .power] {
      var wanted = Set(Self.saves.filter { $0.mode == mode }.map(\.stop))
      for seed in 1...4 where !wanted.isEmpty {
        // a whole game first, then its throws from the last one back: the end is near there
        var texts: [String] = [], throwsMade = 0
        try game { g in
          try g.begin(.init(mode: mode, name: "Mighty Maple", seed: seed))
          for _ in 0..<150 {
            let stop = try next(g)
            switch stop {
            case .end, .stuck: return
            case .raise:
              if wanted.contains(.place) {
                try g.board.checkpoint()
                if let text = try outTwice(#require(try g.save(mode).read())), try places(text) {
                  try Data(text.utf8).write(to: Self.file(mode, .place), options: .atomic)
                  wanted.remove(.place)
                }
              }
              try raiseAll(g)
            case .place: try g.board.placePunishment()
            case .choose: try g.bat(first: false)
            case .moves: break
            case .aim:
              if !g.board.togoToThrow {
                try g.board.checkpoint()
                texts.append(try #require(try g.save(mode).read()))
              }
              // odd seeds lose their games slowly, even ones mix
              throwsMade += 1
              try swing(g, seed % 2 == 0 && throwsMade % 3 == 0 ? "short" : seed % 2 == 0 ? "best" : g.board.togoToThrow ? "best" : "short")
            }
          }
        }
        for text in texts.reversed() where !wanted.isEmpty {
          var found: [Stop] = wanted.contains(.moves) ? (try moves(text) ? [.moves] : []) : []
          for how in Set(Self.saves.filter { $0.mode == mode && wanted.contains($0.stop) && $0.by != "" && $0.stop != .place }.map(\.by)) {
            let stop = try after(text, mode, how)
            if Self.saves.contains(where: { $0.mode == mode && $0.stop == stop && $0.by == how }) { found.append(stop) }
          }
          for stop in found where wanted.remove(stop) != nil {
            try Data(text.utf8).write(to: Self.file(mode, stop), options: .atomic)
          }
        }
        print("\(mode.rawValue) seed \(seed): \(texts.count) throws, still wanted \(wanted.map(\.rawValue))")
        fflush(stdout)
      }
      #expect(wanted.isEmpty, "\(mode.rawValue) has none for \(wanted.map(\.rawValue))")
    }
  }
}

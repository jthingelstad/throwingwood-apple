import Foundation
import KubbEngine
import KubbPitch

/// Watch bots' numbers (the web's `watchTune`, src/main.js), in seconds. The pace is shown
/// only: nothing here touches the match.
public enum BotsTune {
  /// The end card stays up this long before the next match.
  public static let next = 20.0
  /// The thrower stands before every throw; longer when the other team steps up, and
  /// between the kubbs and the batons.
  public static let before = 1.5...4.0, turn = 4.0...7.0, change = 2.0...4.0
  /// The pitch rests after a throw (a match of your own: `Pacing.restAfterThrow`).
  public static let rest = 2.4
  /// A safety net: matches end in 5 to 30 turns.
  public static let maxTurns = 60
}

/// The bots play each other, North against South, one match after another: nobody touches it.
/// Each plays on a board of its own with the Backyard's options as last saved, and the other
/// team throws first in the next. A match's file is this board's alone, for its score sheet;
/// the player's kept match is never touched.
@MainActor @Observable public final class BotsMatch {
  public let board: PitchSession
  /// The finished match's card says the next one is coming, until STOP THE BOTS.
  public private(set) var waits = false
  /// Matches begun.
  public private(set) var begun = 0

  @ObservationIgnored private let selections: [String: String]
  @ObservationIgnored private let save: MatchSave
  @ObservationIgnored private let seed: () -> Int
  @ObservationIgnored private let pick: (ClosedRange<Double>) -> Double
  @ObservationIgnored private var first = "A"
  @ObservationIgnored private var left = 0.0
  @ObservationIgnored private var over = false
  /// Seconds the computer still stands before its throw, and the last one's side and piece.
  @ObservationIgnored private(set) var pause = 0.0
  @ObservationIgnored private var fresh = true
  @ObservationIgnored private var last: (side: String?, piece: String?)?

  public init(
    selections: [String: String], appVersion: String, catalog: EngineCatalog = .bundled,
    folder: URL = .temporaryDirectory.appending(path: "watch-bots-\(UUID().uuidString)"),
    seed: @escaping () -> Int = { Int.random(in: 0..<2_147_483_648) },
    pick: @escaping (ClosedRange<Double>) -> Double = { .random(in: $0) }
  ) throws {
    self.selections = selections
    self.seed = seed
    self.pick = pick
    save = MatchSave(file: folder.appending(path: "match.json"))
    board = try PitchSession(appVersion: appVersion, catalog: catalog)
  }

  /// The next match, now.
  public func play() throws {
    (waits, over, fresh, last, pause) = (false, false, true, nil, 0)
    try board.startBots(selections: selections, first: first, seed: seed(), save: save)
    first = first == "A" ? "B" : "A"
    begun += 1
  }

  /// STOP THE BOTS: the finished match stays.
  public func stop() { waits = false }

  #if targetEnvironment(simulator)
    /// This match given up by North after its first turns (the screen tests).
    public func reviewOver() throws {
      for _ in 0..<4_000 where (board.need?.turn ?? 1) < 3 || board.playing || board.raiseShowing {
        try tick(0.05)
        if board.playing { try board.skipPlayback() }
      }
      try board.resign()
    }
  #endif

  /// Left: its file goes with it.
  public func close() {
    waits = false
    board.dropFlight()
    try? FileManager.default.removeItem(at: save.file.deletingLastPathComponent())
  }

  /// One frame. True while anything moves or is waited for.
  @discardableResult public func tick(_ dt: Double) throws -> Bool {
    // nobody is here to read a turn's card
    if board.handoff != nil || board.cue != nil || board.passCue != nil || board.settleCue != nil { board.dismissHandoff() }
    let still = !board.playing && !board.raiseShowing
    if still, board.need?.kind == "over" {
      if !over { (over, waits, left) = (true, true, BotsTune.next) }
      let drew = try board.tick(dt)
      guard waits else { return drew }
      left -= dt
      if left <= 0 { try play() }
      return true
    }
    if still, fresh, board.need?.kind == "throw" {
      fresh = false
      pause = stand()
    } else if board.playing {
      fresh = true
    }
    // read before it runs down: the frame that ends the pause asks for the one that throws
    let standing = pause > 0
    board.runsComputer = !standing
    if still { pause = max(0, pause - dt) }
    return try board.tick(dt) || standing
  }

  /// How long the computer stands before this throw (the web's `zenPauseFor`), and the rest
  /// after the one before it.
  private func stand() -> Double {
    let now = (side: board.need?.side, piece: board.need?.setup?.projectile)
    defer { last = now }
    var t = pick(BotsTune.before)
    if last?.side != now.side { t += pick(BotsTune.turn) } else if last?.piece != now.piece { t += pick(BotsTune.change) }
    return last == nil ? t : t + BotsTune.rest - Pacing.restAfterThrow
  }
}

extension PitchSession {
  /// The computer against itself at the Backyard's saved level and options, raising
  /// automatic (the web's `startWatch`). The board watches it.
  func startBots(selections: [String: String], first: String, seed: Int, save: MatchSave) throws {
    try useEngine(minor: nil)
    let o = options.starting(selections), level = o["computer"] ?? options.defaults["computer"] ?? "club"
    let rows = Set(options.rows.map(\.id))
    var setup: [String: Any] = o.filter { rows.contains($0.key) && ["opening", "wind", "surface", "set", "scene"].contains($0.key) }
    func team(_ name: String) -> [String: Any] { ["name": name, "players": [["name": name, "level": level]]] }
    if options.takesComputer { setup["computer"] = level }
    setup.merge([
      "mode": "match", "seed": seed, "teams": ["A": team("North"), "B": team("South")], "cpu": "both", "first": first,
      "raising": "auto", "maxTurns": BotsTune.maxTurns,
      "start": try JSONSerialization.jsonObject(with: Data(MatchClock.start(clockNow()).ascii.utf8)),
    ]) { _, new in new }
    let data = try JSONSerialization.data(withJSONObject: setup)
    try openMatch("new", json: String(decoding: data, as: UTF8.self), save: save)
    // no side is this device's person: the computer throws for both
    _ = try engine.call("setControl", json: #"{"sides":[],"cpu":true}"#)
    (watching, acceptsInput) = (true, false)
    try adopt(read("view"))
    try checkpoint()
  }
}

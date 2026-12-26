import Foundation
import KubbEngine
import KubbPitch

// The Apple TV's attract mode match (docs/TVOS.md "Attract mode"; the owner, 2026-12-02:
// "if you just launch Throwing Wood and have it running with nobody playing, it just turns
// into like a kubb screensaver"): the computer against the computer, played by the engine
// on the TV itself with no pitch server, through the same board the TV shows a pitch's
// match on, so it has the broadcast's cameras, the TV's instant replays and the scene's
// sounds. When a match ends the next starts on the next scene, round all nine.
//
// It is the iPhone's home match (HomeMatch.swift) grown into a broadcast: that one is
// scenery behind a phone's menus (the Park only, no sound, its own queue); this one is the
// TV's whole picture, so it plays on a `PitchSession` as a solo match against the computer
// does, the computer's think, swing and throw sliced a frame at a time.

/// The attract match's numbers: change them here.
public enum AttractTune {
  /// Both sides' computer: Pro, whose throws hit, so a match moves and ends.
  public static let level = "pro"
  /// A match that has not ended by then is ended by the engine's turn limit (the side
  /// throwing resigns). Pro against Pro is often a long match (eight seeds measured on
  /// 2026-12-02 without a limit that bit: 1 to 24 minutes, 12 to 232 throws), and a
  /// screensaver wants each scene for a few minutes, so a match has eight turns at most.
  public static let maxTurns = 8
  /// s the pitch rests on a finished match before the next one is set out.
  public static let betweenMatches = 4.0
  /// s with nothing moving (no aim, no throw, no watched raise) before the match is
  /// given up and the next scene begins: never in an honest match, a guard only.
  public static let stuck = 20.0
  /// The scenes in the engine's catalogue order, the Park first.
  public static var scenes: [String] { SceneID.catalogue.map(\.id) }
  /// The scene after `id`, round the catalogue (an unknown id goes to the Park's next).
  public static func scene(after id: String) -> String {
    let all = scenes
    let i = all.firstIndex(of: id) ?? 0
    return all[(i + 1) % all.count]
  }
}

/// One attract match after another on `board`. Call `tick` once a frame while it shows;
/// stop calling it to hold the picture (a replay, the menus' screen gone).
@MainActor public final class AttractMatch {
  public let board: PitchSession
  /// The scene of the match on the board.
  public private(set) var scene: String
  /// Matches begun and matches played to their end (the probe and the tests).
  public private(set) var begun = 0, finished = 0
  /// Matches given up (an error or the stuck guard): never in an honest run.
  public private(set) var givenUp = 0
  private let seed: () -> Int
  private var overFor: Double?
  private var stillFor = 0.0

  public init(board: PitchSession, scene: String = "day", seed: @escaping () -> Int = { Int.random(in: 1..<2_147_483_648) }) {
    self.board = board
    self.scene = scene
    self.seed = seed
  }

  /// A match that could not start or go on, for the app's error report (the match itself
  /// moves to the next scene).
  public var onError: ((Error) -> Void)?

  /// A new match on `scene`.
  public func begin() throws {
    overFor = nil
    stillFor = 0
    try board.startAttract(scene: scene, seed: seed())
    begun += 1
  }

  /// The match put away for one on `id`: the scene somebody picked.
  public func show(_ id: String) {
    scene = id
    do { try begin() } catch {
      onError?(error)
      next()
    }
  }

  /// The next scene's match, after an end or a failure.
  private func next() {
    scene = AttractTune.scene(after: scene)
    do { try begin() } catch {
      // a scene that cannot start is skipped; the next frame tries the one after
      onError?(error)
      givenUp += 1
      scene = AttractTune.scene(after: scene)
    }
  }

  /// One frame: the board moves on, a hand-off card is put away (nobody presses it), and
  /// a finished match rests `AttractTune.betweenMatches` before the next scene's. True
  /// when the picture changed.
  @discardableResult public func tick(_ dt: Double) -> Bool {
    if begun == 0 || board.need == nil {
      // the first match, on the scene it was made with (the next scene's after a failure)
      do { try begin() } catch {
        onError?(error)
        givenUp += 1
        scene = AttractTune.scene(after: scene)
      }
      return true
    }
    // the turn's card is a watcher's banner on a pitch; here nobody reads it
    if board.handoff != nil { board.dismissHandoff() }
    var drew = false
    do {
      // the board takes at most 0.05 s a tick: a slow frame (up to the TV's 0.1) is two,
      // so the match keeps its pace whatever the frame rate
      var left = max(0, dt)
      repeat {
        let step = min(left, 0.05)
        if try board.tick(step) { drew = true }
        left -= step
      } while left > 0.0001
    } catch {
      onError?(error)
      givenUp += 1
      next()
      return true
    }
    if board.need?.kind == "over", !board.playing {
      let rested = (overFor ?? 0) + dt
      overFor = rested
      if rested >= AttractTune.betweenMatches {
        finished += 1
        next()
        return true
      }
      return drew
    }
    stillFor = drew || board.playing ? 0 : stillFor + dt
    if stillFor >= AttractTune.stuck {
      givenUp += 1
      next()
      return true
    }
    return drew
  }
}

extension PitchSession {
  /// A match of the computer against the computer on `scene` (its card's own options),
  /// at `level` both sides, raising automatic, no throw to go (nobody to throw a blind
  /// baton for), ended by the turn limit at the latest. Nothing is kept or sent: no save,
  /// no trail on disk. The board watches it (`watching`), as the TV watches a pitch.
  public func startAttract(
    scene: String, seed: Int, level: String = AttractTune.level, maxTurns: Int = AttractTune.maxTurns
  ) throws {
    let selections = options.starting(["scene": scene])
    var setup: [String: Any] = selections.filter { options.rows.map(\.id).contains($0.key) }
    let start = try JSONSerialization.jsonObject(with: Data(MatchClock.start(clockNow()).ascii.utf8))
    setup.merge([
      "mode": "match", "cpu": "both", "seed": seed, "first": seed % 2 == 0 ? "A" : "B",
      "raising": "auto", "maxTurns": maxTurns, "start": start,
    ]) { _, new in new }
    if options.rows.contains(where: { $0.id == "togo" }) { setup["togo"] = "off" }
    if options.takesComputer { setup["computer"] = level }
    let data = try JSONSerialization.data(withJSONObject: setup)
    try useEngine(minor: nil)
    try openMatch("new", json: String(decoding: data, as: UTF8.self), save: nil)
    // no side is this device's person: the computer throws for both
    _ = try engine.call("setControl", json: #"{"sides":[],"cpu":true}"#)
    try adopt(read("view"))
    watching = true
  }
}

#if os(iOS) || os(tvOS)
  extension PitchAudio {
    /// The whole mix's level, 0 to 1 (the main mixer's output): the TV's attract mode
    /// plays its knocks quietly, a pitch's match at full.
    public var level: Float {
      get { engine.mainMixerNode.outputVolume }
      set { engine.mainMixerNode.outputVolume = max(0, min(1, newValue)) }
    }
  }
#endif

import KubbPitch
import Foundation

/// The Apple TV's instant replay (docs/TVOS.md "The match"): a notable throw seen again,
/// slower, through the cameras it was first seen through.
///
/// Nothing is computed again. `ShotRecorder` watches a board's throw as it plays (the
/// engine's own frames: the flight while it is computed, then the recording's playback)
/// and keeps the shown time and the engine's camera of every frame, with the recording the
/// throw ends on. A replay walks those frames again at `speed` of their pace (the engine's
/// own slow motion stays in it) and poses the pieces from the recording at each frame's
/// time, so the picture is the throw that was shown, frame for frame. It never touches a
/// session, so it can never act or change a match.
@MainActor public final class ShotReplay {
  /// The pace of a replay against the throw as it was shown.
  public static let speed = 0.4
  /// The replay holds its last frame this long (s) before it ends.
  public static let hold = 1.2

  /// The flag the throw ended on ("3 DOWN", "KING DOWN").
  public let headline: String?
  public private(set) var scene: PitchScene
  public private(set) var camera: Camera
  public private(set) var done = false
  /// Each knock as the replay reaches it (the throw's own cues, at the replay's pace).
  public var onFeedback: ((PitchFeedback) -> Void)?

  private let playback: Playback
  private let frames: [ShotRecorder.Frame]
  /// The frames' real time on the original's clock (s).
  private let shown: Double
  /// Real time into the replay, on the original's clock (s), and the time held at the end.
  private var clock = 0.0, held = 0.0
  private var nextCue = 0
  private var lastShown: [String: Piece] = [:]

  init?(_ shot: ShotRecorder.Shot) {
    guard let first = shot.frames.first else { return nil }
    // the floor's own voice (the Court's foam, Techno's grid) in the replay too
    playback = Playback(shot.recording, rings: SceneID.entry(shot.scene.look).ring, floor: shot.scene.surface)
    frames = shot.frames
    shown = shot.frames.reduce(0) { $0 + $1.dt }
    headline = Self.headline(shot.recording.result)
    scene = shot.scene
    camera = first.camera
    scene.arc = nil
    scene.marker = nil
    scene.thrower = nil
    pose(at: first.t)
  }

  /// The length of the replay in seconds, its hold included.
  public var duration: Double { shown / Self.speed + Self.hold }

  /// Moves the replay on by `dt` seconds of real time. True while it is still showing.
  @discardableResult public func tick(_ dt: Double) -> Bool {
    guard !done else { return false }
    clock += dt * Self.speed
    // the frame shown at this point of the original's clock, and the time between it and
    // the next, so the pieces move smoothly however slow the replay
    var elapsed = 0.0
    var index = frames.count - 1
    var fraction = 0.0
    for (i, f) in frames.enumerated() {
      if clock < elapsed + f.dt {
        index = i
        fraction = f.dt > 0 ? (clock - elapsed) / f.dt : 0
        break
      }
      elapsed += f.dt
    }
    let at = frames[index]
    let next = index + 1 < frames.count ? frames[index + 1].t : at.t
    let t = at.t + (next - at.t) * max(0, min(1, fraction))
    camera = at.camera
    pose(at: t)
    while nextCue < playback.feedback.count && playback.feedback[nextCue].time <= t {
      onFeedback?(playback.feedback[nextCue].cue)
      nextCue += 1
    }
    if clock >= shown {
      held += dt
      if held >= Self.hold { done = true }
    }
    return !done
  }

  private func pose(at t: Double) {
    scene.items = playback.pieces(at: t)
    scene.projectileIds = playback.recording.projectileIds
    scene.spins = SpinTune.spins(from: lastShown, to: scene.items)
    lastShown = Dictionary(scene.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
  }

  /// The replay's flag: the throw's own (`headline`), but the king's fall named as the
  /// match's ruling names it ("KING DOWN", "KING TOO EARLY: GAME OVER"): a baton that
  /// fells the king and nothing else is "1 DOWN" by the recording's count.
  static func headline(_ r: ThrowResult) -> String? {
    let codes = r.ruling?.codes ?? []
    if !codes.contains("kingUp"), codes.contains("kingWin") || codes.contains("kingEarly"),
      let short = r.ruling?.short, short.hasPrefix("KING")
    {
      return ScreenWords.shared.label(short)
    }
    return r.headline
  }

  /// A throw worth seeing again: two kubbs or more down at once, or the king knocked over
  /// (a king shot that wins, or one too early). Never a throw to go, a miss, a single kubb,
  /// a king shot that missed ("KING STANDS", `kingMiss`), or a Kid match's king stood back
  /// up.
  public static func notable(_ r: ThrowResult) -> Bool {
    if r.togo == true { return false }
    let codes = r.ruling?.codes ?? []
    if !codes.contains("kingUp"), codes.contains("kingWin") || codes.contains("kingEarly") { return true }
    let words = [r.flag, r.shownFlag, r.ruling?.short].compactMap { $0 }
    for w in words {
      // the king felled: "KING DOWN" (a win) or "KING TOO EARLY: GAME OVER", never "KING
      // STANDS" (session.short's word for a king shot that missed) or "KING BACK UP"
      if w.hasPrefix("KING DOWN") || w.hasPrefix("KING TOO EARLY") { return true }
      let parts = w.split(separator: " ")
      if parts.count == 2, parts[1] == "DOWN", let n = Int(parts[0]), n >= 2 { return true }
    }
    return false
  }
}

/// Watches one board's throws as they are shown and keeps the last one complete
/// (`ShotReplay`). Call `before` ahead of each frame's tick and `after` once it is done.
@MainActor public final class ShotRecorder {
  struct Frame {
    /// The throw's time the frame showed (s from the release), the engine's camera for it,
    /// and how long the frame stayed on screen (s of real time).
    let t: Double, camera: Camera, dt: Double
  }
  struct Shot {
    let recording: Recording
    let frames: [Frame]
    let scene: PitchScene
  }

  private var frames: [Frame] = []
  private var scene: PitchScene?
  private var shownAt: Double?
  private var recorded = false
  /// The last throw shown complete and through the thrower's view, until the next begins.
  private(set) var shot: Shot?

  public init() {}

  /// The time the coming frame will show, read before the board moves it on.
  public func before(_ board: PitchSession) {
    if let p = board.playback {
      shownAt = p.finished ? nil : min(p.nextTime, p.recording.duration)
    } else if let f = board.flight, f.shows {
      shownAt = f.t
    } else {
      shownAt = nil
    }
  }

  /// The frame the board has just shown, `dt` seconds of it. A throw that has just come
  /// to rest is kept (`latest`); a new throw starts a new track. The wide view's frames
  /// are not the recording's (the engine gives them in the world frame), so a throw shown
  /// in it is never kept.
  public func after(_ board: PitchSession, dt: Double) {
    guard board.playing else {
      if !recorded { reset() }
      return
    }
    if recorded {
      // the kept throw resting before the next need, or the next throw begun
      if board.playback?.finished == true { return }
      reset()
    }
    if board.scene.wide {
      frames = []
      scene = nil
      shownAt = nil
      return
    }
    if let t = shownAt {
      if scene == nil { scene = board.scene }
      frames.append(Frame(t: t, camera: board.shownCamera, dt: dt))
    }
    if let p = board.playback, p.finished, let scene, !frames.isEmpty {
      shot = Shot(recording: p.recording, frames: frames, scene: scene)
      recorded = true
    }
  }

  private func reset() {
    frames = []
    scene = nil
    recorded = false
  }

  /// The last throw's result, once it has come to rest.
  public var latestResult: ThrowResult? { shot?.recording.result }

  /// The last throw again, when it was notable (`ShotReplay.notable`); nil otherwise.
  /// Each throw is handed out once.
  public func takeReplay() -> ShotReplay? {
    guard let shot, ShotReplay.notable(shot.recording.result) else { return nil }
    self.shot = nil
    return ShotReplay(shot)
  }

  /// Forgets the throw kept (a new match, the lobby, a restored pitch).
  public func clear() {
    shot = nil
    reset()
  }
}

extension ShotRecorder {
  /// The last throw again whatever it knocked down (anything but a miss), for the review
  /// pictures of a Debug build only (`TV_REPLAY_ANY`): the TV replays notable throws.
  public func takeAny() -> ShotReplay? {
    guard let shot, shot.recording.result.togo != true,
      (shot.recording.result.flag ?? "").hasSuffix("DOWN") || ShotReplay.notable(shot.recording.result)
    else { return nil }
    self.shot = nil
    return ShotReplay(shot)
  }
}

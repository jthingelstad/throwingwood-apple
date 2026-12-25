import CoreGraphics
import Foundation
import KubbEngine
import simd

// The timed throw from the sofa (the Apple TV, docs/TVOS.md "Playing on the TV"): the
// web's timed backswing (TimedThrow.swift, its numbers unchanged), from a Siri Remote or a
// game controller. Click to THROW and the ring drops on its own, click in the stripes for
// POWER, click on the solid mark to RELEASE (A or the right trigger on a controller).
//
// A TV shows each frame late (its picture processing), and a remote's click reaches the
// app a little late too, so every POWER and RELEASE click is judged at its own time less
// the TV's lag, measured once by `LatencyCheck` and kept on the device. Pure, with no UIKit
// or GameController, so the kit's tests hold every number.

/// The sofa throw's numbers: change them here.
public enum CouchTune {
  /// An inkast has no standing target: left and right move its ring this far across, m.
  public static let kubbStep = 0.5
}

/// The TV's lag, measured with the remote: the arm sweeps past a mark `passes` times at the
/// throw's own tempo, the player clicks as it crosses, and the lag is the median of the
/// last `counted` clicks' offsets, capped. Clicks that spread wide say the TV's picture is
/// processed unevenly (game mode helps). Required before the first throw on a TV, and
/// again from Settings; kept on the device.
public struct LatencyCheck: Equatable, Sendable {
  public struct Tune: Sendable {
    public var passes = 8
    /// The last this many clicks make the correction (the first two are for getting the feel).
    public var counted = 6
    /// The largest correction, s.
    public var cap = 0.25
    /// Clicks whose middle spread (the median distance from their median) is wider than this
    /// are uneven, s.
    public var wide = 0.015
    /// Where each pass's arm starts and ends, and the mark it crosses, in the meter's arm
    /// degrees (the mark where a throw's release band usually sits).
    public var from = -60.0
    public var to = 180.0
    public var mark = 60.0
    /// s before the first pass, and between the end of one pass and the next.
    public var lead = 1.0
    public var rest = 0.9
    /// A click this near a pass's mark counts for it, s (more than the cap: a late TV's
    /// clicks still land).
    public var window = 0.4
  }
  public static let tune = Tune()

  public struct Result: Equatable, Sendable {
    /// Seconds to take off every release's time on this TV.
    public let correction: Double
    /// The clicks' middle spread, s.
    public let spread: Double
    /// The clicks were uneven: the TV's game mode may help.
    public let wide: Bool
    /// The counted clicks' offsets from the mark, s (+ late).
    public let offsets: [Double]
  }

  public let start: TimeInterval
  public let sweep: Double
  public private(set) var offsets: [Double?]

  public init(start: TimeInterval) {
    self.start = start
    sweep = TimedThrow.tune.sweep
    offsets = Array(repeating: nil, count: Self.tune.passes)
  }

  private var travel: Double { (Self.tune.to - Self.tune.from) / sweep }
  private var period: Double { travel + Self.tune.rest }

  /// When pass `i` begins.
  public func passStart(_ i: Int) -> TimeInterval { start + Self.tune.lead + Double(i) * period }
  /// When pass `i`'s arm crosses the mark.
  public func markTime(_ i: Int) -> TimeInterval { passStart(i) + (Self.tune.mark - Self.tune.from) / sweep }

  /// The pass under way at `t` (counting the rest after it), or nil before the first and
  /// after the last.
  public func pass(at t: TimeInterval) -> Int? {
    let i = Int(floor((t - start - Self.tune.lead) / period))
    return i >= 0 && i < Self.tune.passes ? i : nil
  }

  /// The arm at `t`, the meter's degrees, while a pass sweeps; nil at rest.
  public func arm(at t: TimeInterval) -> Double? {
    guard let i = pass(at: t) else { return nil }
    let local = t - passStart(i)
    guard local <= travel else { return nil }
    return Self.tune.from + sweep * local
  }

  /// A click at `t`: it counts for the nearest pass whose mark is within the window and
  /// has no click yet. True when it counted.
  @discardableResult public mutating func click(at t: TimeInterval) -> Bool {
    let near = (0..<Self.tune.passes).filter { offsets[$0] == nil && abs(t - markTime($0)) <= Self.tune.window }
    guard let i = near.min(by: { abs(t - markTime($0)) < abs(t - markTime($1)) }) else { return false }
    offsets[i] = t - markTime(i)
    return true
  }

  /// Every pass has gone by (the last mark's window too).
  public func done(at t: TimeInterval) -> Bool { t > markTime(Self.tune.passes - 1) + Self.tune.window }

  /// The clicks counted so far.
  public var clicks: Int { offsets.compactMap { $0 }.count }

  /// The correction from the last `counted` clicks; nil while too few have been made.
  public var result: Result? { Self.result(offsets.compactMap { $0 }) }

  public static func result(_ all: [Double]) -> Result? {
    let t = tune
    guard all.count >= t.counted else { return nil }
    let used = Array(all.suffix(t.counted))
    let mid = median(used)
    let spread = median(used.map { abs($0 - mid) })
    return Result(correction: min(t.cap, max(0, mid)), spread: spread, wide: spread > t.wide, offsets: used)
  }

  /// The check's meter: no power band, the solid mark at `tune.mark` (a few degrees
  /// wide, as a throw's release band at its narrowest), the knob swinging at `arm`.
  public static func dial(arm: Double) -> DialState {
    let m = tune.mark
    return DialState(
      phase: "swinging", arm: arm, crank: arm, back: -tune.from, deadDeg: 0, overDeg: 180, powerLo: nil, powerHi: nil,
      releaseLo: m - 2, releaseHi: m + 2, lastBack: nil, lastStop: nil, crossings: nil, prompt: nil)
  }

  static func median(_ xs: [Double]) -> Double {
    let s = xs.sorted()
    guard !s.isEmpty else { return 0 }
    return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
  }
}

extension PitchSession {
  /// A match against the computer on the TV: the engine's own rules on `scene`'s card
  /// (as the headset's), the computer at `level`, and raising automatic, since the remote
  /// has no ends to pick or ground to place a kubb on. Signed-in play can keep a temporary trail for the result.
  public func startCouchSolo(name: String, scene: String, level: String, throw choice: String?, save: MatchSave? = nil) throws {
    var picks = options.choosing(scene: scene, options.defaults)
    picks["computer"] = level
    picks["raising"] = "auto"
    try startSolo(name: name, selections: picks, throw: choice, save: save)
  }

  /// The remote's left and right: the aim moves to the next standing target across the
  /// screen (`step` -1 left, +1 right, round the ends), snapped as a tap on it snaps. The
  /// field and base kubbs are the targets; the king only when it is the shot. An inkast has
  /// no standing target: its ring moves `CouchTune.kubbStep` across.
  public func stepTarget(_ step: Int, size: CGSize) throws {
    guard canAim, step != 0, size.width > 0 else { return }
    let p = scene.projection(size, shownCamera)
    if need?.setup?.projectile == "kubb" {
      guard let m = scene.marker,
        let here = p.project(V3(m.x, m.y, p.height(m.x, m.y))),
        let across = p.project(V3(m.x + 1, m.y, p.height(m.x + 1, m.y)))
      else { return }
      let right: Double = across.x >= here.x ? 1 : -1
      let x = m.x + right * Double(step.signum()) * CouchTune.kubbStep
      try replan("setTarget", #"{"x":\#(x),"y":\#(m.y),"snap":false}"#)
      return
    }
    let king = need?.setup?.kingShot == true
    func standing(_ kinds: Set<String>) -> [(x: Double, y: Double, screen: Double)] {
      scene.items.compactMap { piece in
        guard kinds.contains(piece.kind), piece.rotation.act(V3(0, 0, 1)).z > 0.9, piece.y > 0.5,
          let foot = p.project(V3(piece.x, piece.y, p.height(piece.x, piece.y)))
        else { return nil }
        return (piece.x, piece.y, Double(foot.x))
      }
    }
    var targets = standing(king ? ["king"] : ["kubb"])
    if targets.isEmpty { targets = standing(["kubb", "king"]) }
    guard !targets.isEmpty else { return }
    targets.sort { $0.screen < $1.screen }
    let n = targets.count
    var next: Int
    if let m = scene.marker,
      let i = targets.indices.min(by: {
        hypot(targets[$0].x - m.x, targets[$0].y - m.y) < hypot(targets[$1].x - m.x, targets[$1].y - m.y)
      }), hypot(targets[i].x - m.x, targets[i].y - m.y) < 0.3
    {
      next = ((i + step.signum()) % n + n) % n
    } else if let m = scene.marker, let here = p.project(V3(m.x, m.y, p.height(m.x, m.y))) {
      // aimed at the ground: the nearest target that way across the screen
      let x = Double(here.x)
      next = step > 0 ? (targets.firstIndex { $0.screen > x } ?? 0) : (targets.lastIndex { $0.screen < x } ?? n - 1)
    } else {
      next = step > 0 ? 0 : n - 1
    }
    let t = targets[next]
    try replan("setTarget", #"{"x":\#(t.x),"y":\#(t.y),"snap":true}"#)
  }
}

/// A TV can be shared. Only the account present at both ends of a complete
/// couch match may submit its recording. Nothing on this pitch is resumable.
@MainActor public final class CouchRecording {
  public let owner: String
  public let save: MatchSave
  private let folder: URL
  private var closed = false

  public init(owner: String) {
    self.owner = owner
    folder = FileManager.default.temporaryDirectory.appendingPathComponent("tv-solo-" + UUID().uuidString)
    save = MatchSave(file: folder.appendingPathComponent("match.json"))
  }

  public func finish(current: String?) -> String? {
    guard !closed else { return nil }
    defer { discard() }
    guard owner == current, let match = save.finishedMatch(), match.complete, match.finalHash != nil else { return nil }
    return match.game(client: "tvos").ascii
  }

  public func discard() {
    closed = true
    try? FileManager.default.removeItem(at: folder)
  }
}

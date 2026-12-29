import Foundation
import KubbEngine
import KubbPitch

/// The 3, 2, 1 both teams throw to go on (engine 4.3; kubb-engine docs/SESSION.md "The
/// throw to go together", the web's src/game/togo-count.ts): at zero every swing starts by
/// itself, and a thrower who lets it go by has missed. On a pitch the count is the pitch's
/// own; on one device it is made here. Aim, ARC and TILT may be set before and while it runs.
///
/// A value with no board, view or clock in it: it is told what is so each frame, and says
/// what to do. `PitchSession.togoStep` feeds it for every screen that throws.
public struct TogoCount: Equatable, Sendable {
  /// A pitch's count: `at` is GO on this device's clock (s), nil while somebody is awaited;
  /// `held` the sides whose baton is in.
  public struct Clock: Equatable, Sendable {
    public var round: Int?, at: TimeInterval?, held: [String]
    public init(round: Int? = nil, at: TimeInterval? = nil, held: [String] = []) {
      (self.round, self.at, self.held) = (round, at, held)
    }
  }
  public enum Step: Equatable, Sendable {
    /// The swing starts, as if THROW was pressed at this time.
    case start(TimeInterval)
    /// The swing went by: this side's baton is a miss.
    case miss
  }

  /// s before a count made here begins, that GO stays up, and that a swing may still start
  /// after GO.
  static let lead = 1.5, go = 0.7, latest = 2.5
  /// A frame this long after the last one: the screen was away or a menu was open, so a
  /// count made here is begun again, with a swing cut off by it too.
  static let gap = 0.5

  /// The number over the pitch: 3, 2, 1, then 0 for GO; nil shows nothing.
  public private(set) var shown: Int?
  private var key: String?
  private var at: TimeInterval?
  /// When this device's swing started on its own in this round.
  private var begun: TimeInterval?
  private var ticked: TimeInterval?

  public init() {}

  /// What shows `t` s after GO in a count of `count` ms.
  static func number(_ t: TimeInterval?, count: Int = 3000) -> Int? {
    let count = Double(count) / 1000
    guard let t, t >= -count, t < go else { return nil }
    return t >= 0 ? 0 : min(3, Int((-t / count * 3).rounded(.up)))
  }

  /// One frame of a throw to go. `clock`: the pitch's, nil on one device. `mine`: this
  /// device may throw its baton now. `busy`: a swing runs. `letDown`: when the last swing
  /// was let down.
  mutating func step(
    key: String, count: Int, clock: Clock?, mine: Bool, busy: Bool, letDown: TimeInterval?, now: TimeInterval
  ) -> Step? {
    if key != self.key { (self.key, at, begun) = (key, nil, nil) }
    let away = ticked.map { now - $0 > Self.gap } ?? false
    ticked = now
    if let clock {
      at = clock.at
    } else if !busy, away, !wentBy(letDown) {
      (at, begun) = (nil, nil)
    } else if !busy, !mine {
      at = nil
    } else if mine {
      at = at ?? now + Self.lead + Double(count) / 1000
    }
    let t = at.map { now - $0 }
    shown = Self.number(t, count: count)
    guard mine, !busy, let at, let t, t >= 0 else { return nil }
    if t > Self.latest || wentBy(letDown) { return .miss }
    // (from GO itself, so both swings are at the same place at the same moment)
    return .start(t < 0.2 ? at : now)
  }
  /// The swing started here was let down.
  private func wentBy(_ letDown: TimeInterval?) -> Bool {
    guard let begun, let letDown else { return false }
    return letDown >= begun
  }
  /// The swing `step` asked for runs.
  mutating func started(at now: TimeInterval) { begun = now }
}

extension PitchSession {
  /// The throw to go on now is one both sides throw together.
  var togoTogether: MatchNeed.Together? { need?.kind == "togo" ? need?.together : nil }
  /// This side's baton is in, and the pitch waits for the other's.
  public var togoIn: Bool {
    guard togoTogether != nil, let side = need?.side else { return false }
    return togoHeld.contains(side)
  }
  /// The sides whose baton is in and not shown yet.
  var togoHeld: [String] { (togoClock?.held ?? []) + (togoTogether?.held.map { [$0] } ?? []) }
  /// THROW does nothing: the swing starts by itself when the count ends.
  public var togoCounts: Bool { togoTogether != nil }

  /// One frame of the count, on the screen's own clock. `swinging`: the hand is in its
  /// swing; `letDown`: when it was last let down. `start` throws THROW at the time it is
  /// given and says whether the swing runs. True while the count needs frames.
  @discardableResult public func togoStep(
    now: TimeInterval, swinging: Bool, letDown: TimeInterval?, start: (TimeInterval) throws -> Bool
  ) throws -> Bool {
    guard let n = need, let together = togoTogether, !playing, !inFlight else {
      if togo != TogoCount() { togo = TogoCount(); revision += 1 }
      return false
    }
    // (a count for another round than the board's says nothing about this one)
    togoClock = togoShared?(now).map { $0.round == n.round ?? 1 ? $0 : TogoCount.Clock() }
    let before = togo.shown
    let step = togo.step(
      key: "\(n.round ?? 1):\(n.side ?? "")", count: together.count ?? 3000, clock: togoClock,
      mine: canAim && need?.side != nil, busy: swinging, letDown: letDown, now: now)
    if togo.shown != before {
      revision += 1
      if let shown = togo.shown {
        onFeedback?(shown > 0 ? PitchFeedback(sound: .count(gain: 0.5)) : PitchFeedback(sound: .go, haptic: .go))
      }
    }
    switch step {
    case .start(let at): if try start(at) { togo.started(at: now) }
    case .miss: try missTogo()
    case nil: break
    }
    return true
  }

  /// This side let its swing go by.
  private func missTogo() throws {
    guard let n = need, let side = n.side else { return }
    try togoMade(JS.object([("type", .string("togoMiss")), ("side", .string(side)), ("round", .int(n.round ?? 1))]).json)
  }

  /// This device's baton (or its miss): the pitch gets it to put in order, and with nobody to
  /// send it to it counts at once.
  func togoMade(_ action: JSONText) throws {
    resetContact()
    if let onlineAction {
      try onlineAction(action)
      return try adopt(read("view"))
    }
    let input = #"{"a":\#(action.text)}"#
    let text = try engine.call("apply", json: slices ? Engine.slicing(input, ms: sliceBudgetMs) : action.text)
    if slices, (try? JSONNode.parse(text))?["inFlight"]?.bool == true {
      return try startFlight(.apply(done: { [weak self] in try self?.togoLanded(action, $0) }), shows: false)
    }
    try togoLanded(action, text)
  }
  private func togoLanded(_ action: JSONText, _ text: String) throws {
    struct Applied: Decodable { let ok: Bool, why: String?, recording: Recording? }
    let out = try JSONDecoder().decode(Applied.self, from: Data(text.utf8))
    guard out.ok else { throw PitchError("refused", out.why ?? "") }
    if let recording = out.recording { try beginPlayback(recording, local: true) }
    try committed(action)
    if out.recording == nil { try adopt(read("view")) }
  }
}

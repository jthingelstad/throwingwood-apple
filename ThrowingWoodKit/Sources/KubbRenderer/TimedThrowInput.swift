import KubbPitch
import Foundation

/// The timed throw on a phone, iPad or Mac, as one button (the web's throwButton and
/// timedDial, 3.1): THROW starts the ring down on its own, POWER (a tap anywhere while it
/// drops) sets the backswing, RELEASE (a tap on the sweep) throws. The ring holds the
/// pitch's meter contact from THROW until the release throws or the throw is let down.
///
/// A value with no pitch, view or clock in it: every step is judged on the time it is
/// given, a touch's own timestamp for a tap and the display's time for what is drawn, so
/// a test plays it with numbers. BoardView feeds it touches and frames and makes the
/// pitch calls it asks for (begin the meter, let it go, throw).
public struct TimedThrowInput: Equatable, Sendable {
  /// The last tap's or let-down's words, the arm it stopped at (nil: let down), and when.
  public struct Last: Equatable, Sendable {
    public let words: String?
    public let back: Double
    public let stop: Double?
    public let at: TimeInterval
    /// Why the hand was let down. ThrowTeacher says it over the pitch, and the button
    /// stays THROW.
    public var miss: HandThrow.Miss?
  }
  /// What a tap while the ring runs did.
  public enum Tap: Equatable, Sendable {
    /// POWER held: the swing runs from this backswing.
    case swing
    /// Too early or too late: the throw is let down. The pitch's meter is let go if this
    /// contact is still its meter's.
    case letDown(contact: UInt64)
    /// RELEASE on the sweep: throw at this backswing and (sampled) stop, on this contact.
    case thrown(back: Double, stop: Double, contact: UInt64)
  }

  /// The running ring (nil: nothing runs) and its meter contact.
  // A 4.1 pitch supplies timing for this specific aim. A 3.x pitch
  // still runs its original stroke, even after a switch between games.
  public private(set) var hand: HandThrow?
  public private(set) var stroke: TimedThrow?
  public private(set) var contact: UInt64?
  public private(set) var last: Last?

  /// The last tap's words stay this long; its arm stays `armHold`.
  public static let armHold = 1.2

  public init() {}

  /// Under a UI test (`TW_TEST_THROW`, a Debug build only) the hand waits at each mark, in
  /// Kubb as in the modes, so a press that comes late throws too.
  @MainActor public static var tested: Bool { HandGame.tested }
  /// The throw button presses itself this often (HandGame.plays).
  @MainActor public static var plays: Double? { HandGame.plays }
  /// When it presses next on engine 3's stroke, whose ring waits for nobody: a full
  /// backswing, then the middle of the release. Nil when none runs.
  public func nextPlay(at time: TimeInterval, dial: DialState) -> Double? {
    guard let s = stroke else { return nil }
    if s.phase == .descent { return max(0, s.t0 + 90 / s.descent - time) }
    guard let from = s.swingAt else { return nil }
    let lo = dial.releaseLo ?? 40, hi = dial.releaseHi ?? 60, middle = (lo + hi) / 2
    return max(0, from + (s.back + middle) / s.sweep - time)
  }

  public var running: Bool { stroke != nil || hand?.aimLocked == true }
  /// The step for the emotes to dim (the web's look-swing): "power" while the ring drops,
  /// "release" while it sweeps, nil otherwise.
  public var step: String? { hand?.step?.rawValue ?? stroke.map { $0.phase == .descent ? "power" : "release" } }

  /// THROW may start a ring now: not within half a second of a let-down, so a fumbled
  /// swing's next tap starts nothing.
  public func mayStart(now: TimeInterval) -> Bool {
    let downAt = last.flatMap { $0.stop == nil ? $0.at : nil }
    return !running && TimedThrow.rearmed(letDownAt: downAt, now: now)
  }

  /// THROW, at the touch's `time`, on the meter contact the pitch gave: the ring starts
  /// down and the last words go.
  public mutating func start(at time: TimeInterval, level: String?, contact: UInt64, dial: DialState? = nil, guided: Bool = false) {
    hand = dial.flatMap { HandThrow(dial: $0, guided: guided) }
    if hand != nil {
      _ = hand?.press(.primaryClick, at: time)
      hand?.lift(.primaryClick)
    } else { stroke = TimedThrow(descentAt: time, level: level) }
    self.contact = contact
    last = nil
  }

  /// A tap while the ring runs, at the touch's `time` (POWER while it drops, RELEASE on
  /// the sweep), judged against the pitch's `dial`; `now` stamps the words it leaves.
  /// Nil when nothing runs.
  public mutating func tap(at time: TimeInterval, dial: DialState, now: TimeInterval) -> Tap? {
    if hand != nil, let contact {
      let event = hand?.press(.primaryClick, at: time)
      hand?.lift(.primaryClick)
      switch event {
      case .letDown(let why):
        end(Last(words: nil, back: 0, stop: nil, at: now, miss: why))
        return .letDown(contact: contact)
      case .release(let measured):
        end(Last(words: nil, back: measured.back, stop: measured.stop, at: now))
        return .thrown(back: measured.back, stop: measured.stop, contact: contact)
      case .swinging: return .swing
      default: return nil
      }
    }
    guard var s = stroke, let contact else { return nil }
    if s.phase == .descent {
      switch s.powerTap(at: time, dial: dial) {
      case .swing:
        stroke = s
        return .swing
      case .early, .pull:
        end(Last(words: nil, back: 0, stop: nil, at: now, miss: .start))
        return .letDown(contact: contact)
      }
    }
    let r = s.release(at: time)
    guard case .thrown(let back, let at) = r else {
      end(Last(words: nil, back: s.back, stop: nil, at: now, miss: r == .late ? .missedRelease : .soon))
      return .letDown(contact: contact)
    }
    end(Last(words: nil, back: s.back, stop: at, at: now))
    return .thrown(back: back, stop: dial.timedSampleStop(at), contact: contact)
  }

  /// A frame at `time` (the touch clock, for judging) and `now` (for the words): the
  /// swing past twelve o'clock or the ring at the bottom with no tap lets the throw down
  /// (TOO LATE). Returns the contact to let go.
  public mutating func late(at time: TimeInterval, now: TimeInterval) -> UInt64? {
    if let contact, case .letDown(let reason) = hand?.expire(through: time) {
      end(Last(words: nil, back: 0, stop: nil, at: now, miss: reason))
      return contact
    }
    guard let s = stroke, let contact, s.late(at: time) else { return nil }
    end(Last(words: nil, back: s.back, stop: nil, at: now, miss: s.phase == .descent ? .missedPower : .missedRelease))
    return contact
  }

  /// The throw let go for another reason (the turn moved on, a plate opened, two fingers):
  /// nothing is said. Returns the contact to let go.
  @discardableResult public mutating func drop() -> UInt64? {
    defer {
      hand = nil
      stroke = nil
      contact = nil
    }
    return running ? contact : nil
  }

  /// The last words gone at once (two fingers walk the stance).
  public mutating func forget() { last = nil }

  private mutating func end(_ l: Last) {
    hand = nil
    stroke = nil
    contact = nil
    last = l
  }

  // MARK: What is drawn

  /// The hand's swing now, on every engine: a 3.x stroke is drawn as the hand too, on that
  /// engine's own marks (Jamie, 2026-12-26: "make sure the new throwing hand visual is used
  /// always"; the web's Game.handLook).
  public func frame(at time: TimeInterval, dial: DialState) -> HandThrow.Frame? {
    if let hand { return hand.frame(at: time) }
    guard let s = stroke, let timing = HandTiming(dial, s) else { return nil }
    let down = s.phase == .descent
    return HandThrow.Frame(timing: timing, step: down ? .power : .release, arm: s.arm(at: time), back: down ? 0 : s.back,
                           guided: false, atMark: false)
  }

  /// The button's words while the ring runs or the last tap's words still show (POWER,
  /// RELEASE, TOO EARLY, the timing); nil: the button's own words.
  public func buttonWords(now: TimeInterval) -> String? {
    if let step = hand?.step { return HandWords.selected.button(step) }
    if let s = stroke { return HandWords.selected.button(s.phase == .descent ? .power : .release) }
    if let last, let words = last.words, now - last.at < ThrowHud.tune.words { return words }
    return nil
  }

  /// Drawn moving: the ring running, or the last words still up.
  public func live(now: TimeInterval) -> Bool {
    running || last.map { now - $0.at < ThrowHud.tune.words } == true
  }

  /// The heads-up bar's alpha: whole while the ring runs, fading after a tap's arm, nil
  /// when it is not shown.
  public func hudAlpha(now: TimeInterval) -> CGFloat? {
    if running { return 1 }
    guard let last, last.stop != nil else { return nil }
    let alpha = ThrowHud.fade(since: now - last.at)
    return alpha > 0 ? alpha : nil
  }

  /// The dial the meter draws and its prompt (the web's timedDial): the running ring's,
  /// the last tap's arm for a moment after it, else the pitch's own. A nil prompt is the
  /// caller's to word.
  public func dial(_ dial: DialState, now: TimeInterval) -> (dial: DialState, prompt: String?) {
    if let s = stroke {
      let d = dial.timed(s, arm: s.arm(at: now))
      return (d, d.prompt)
    }
    let since = last.map { now - $0.at } ?? .infinity
    var shown = dial
    if let last, let stop = last.stop, since < Self.armHold {
      shown = dial.drawn(phase: "swinging", arm: stop, back: last.back, prompt: dial.prompt)
    }
    if let words = last?.words, since < ThrowHud.tune.words { return (shown, words) }
    return (shown, nil)
  }
}

import GameController
import KubbPitch
import KubbRenderer
import Observation
import SwiftUI

// Playing on the TV itself (docs/TVOS.md "Playing on the TV"; the owner, 2026-12-03: "I
// still want to multiplayer pitch mode (kiosk) but we can also play on Apple TV"): practice
// and a match against the computer on the TV's own engine, through the same `PitchSession`
// a solo match on the iPhone and the headset plays on, thrown with the timed throw
// (TimedThrow.swift) from the Siri Remote or a game controller (CouchThrow.swift).
//
// - Siri Remote: the timed backswing, the web's (3.1): click to THROW and the ring drops on
//   its own, click in the stripes for POWER, click on the solid mark to RELEASE. Before
//   the throw the set-up list (AIM, ARC, TILT or SPIN, STAND) is worked with the ring: up
//   and down choose a row, left and right change it, Play/Pause goes to the next row. A
//   click moves on wherever nothing is being thrown.
// - A game controller: A (or the right trigger) is the click; the d-pad works the set-up
//   list as the ring does, the shoulders step through its rows.
//
// Every POWER and RELEASE click is judged at its own time less this TV's lag
// (`TVLatency`), measured with the remote before the first throw on the TV and again from
// the start menu.

/// The TV's lag, measured by the latency check and kept on this Apple TV only.
@MainActor enum TVLatency {
  static let key = "tv.latency"
  /// The correction in seconds, nil before the TV has been measured.
  static var stored: Double? {
    get { UserDefaults.standard.object(forKey: key) as? Double }
    set {
      if let newValue { UserDefaults.standard.set(newValue, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
    }
  }
}

@MainActor enum TVPlayWords {
  static var practice: String { gameText("PRACTICE") }
  static var playComputer: String { gameText("PLAY A BOT") }
  static var computer: String { gameText("BOT") }
  static var calibrate: String { gameText("CHECK THE REMOTE") }
  static func lagNow(_ s: Double) -> String { gameText("This TV: \(ms(s)) lag.") }
  static var lagNever: String { gameText("Not checked yet. It runs before the first throw.") }
  static var startLine: String { gameText("Or play here: throw with the Siri Remote or a game controller.") }

  static var checkTitle: String { gameText("Check the remote") }
  static var checkIntro: String {
    gameText("TVs show the picture a little late. Click when the knob crosses the solid mark, eight times, and the game will take this TV's lag off every throw.")
  }
  static var checkStart: String { gameText("Click to begin.") }
  static func checkPass(_ n: Int, of: Int) -> String { gameText("\(n) of \(of)") }
  static var checkClick: String { gameText("CLICK ON THE SOLID MARK") }
  static func checkDone(_ s: Double) -> String { gameText("This TV's lag: \(ms(s)).") }
  static var checkWide: String {
    gameText("Your clicks were uneven: the TV may be smoothing its picture. Turning on its game mode (in the TV's picture settings) helps.")
  }
  static var checkFailed: String { gameText("Not enough clicks landed near the mark. Click to try again.") }
  static var checkAgain: String { gameText("Click to play. Menu to check again.") }
  static var checkAgainBack: String { gameText("Click to finish. Menu to check again.") }

  static var menuAgain: String { gameText("Press Menu again to leave.") }
  static var aimHelp: String { gameText("Click to throw") }
  static var setupHelp: String { gameText("Up and down: choose · Left and right: change") }
  static var aim: String { gameText("AIM") }
  static var stand: String { gameText("STAND") }
  static var aimKubb: String { gameText("next kubb") }
  static var aimRing: String { gameText("the ring") }
  static var aimKing: String { gameText("the king") }
  static var selectSkip: String { gameText("Click to skip ahead") }
  static var selectAgain: String { gameText("Click to play again · Menu for the start") }

  static func ms(_ s: Double) -> String { "\(Int((s * 1000).rounded())) ms" }

  /// The bar's words on the TV: the web's own (THROW, POWER, RELEASE, TOO EARLY, TOO
  /// LATE, how many ms off). A remote's click is the tap, so nothing needs saying again.
  static func words(_ words: String?) -> String? { words.map(ScreenWords.shared.label) }
}

/// A press the play screen reads: the clickpad's centre (or A), its ring's edges (or the
/// d-pad), Play/Pause (or a shoulder: `.next` and `.previous`).
enum TVPress { case select, left, right, up, down, next, previous }

/// The throw's set-up, a row each on the TV's list: the ring's up and down choose a row,
/// left and right change it (docs/TVOS.md "Playing on the TV").
enum TVSetting: CaseIterable, Equatable {
  case aim, arc, side, stand
}

/// Who reported a press: one click can come from two of them (the remote itself through
/// GameController, UIKit's press on the window, SwiftUI's command on the focused picture),
/// and only a second report from another source is the same click.
enum TVPressSource { case controller, window, command }

/// The TV's own match or practice, and the latency check.
@MainActor @Observable final class TVPlay {
  enum Kind: Equatable {
    case practice(scene: String)
    case match(scene: String, level: String)

    /// A match against the computer (practice is not one).
    var isMatch: Bool {
      if case .practice = self { return false }
      return true
    }
  }
  enum Check: Equatable {
    case intro
    case running(LatencyCheck)
    case done(LatencyCheck.Result)
    case failed
  }

  /// What is played: nil while only the latency check runs (from the start menu).
  let kind: Kind?
  private(set) var session: PitchSession?
  /// The latency check on screen; nil while playing.
  private(set) var check: Check?
  /// Bumped when what the overlay shows changes.
  private(set) var revision = 0
  /// The last line under the score (a stroke's hint, the remote's help).
  private(set) var hint = ""
  /// The stroke: the ring dropping after THROW, or swinging after POWER.
  private(set) var timed: TimedThrow?
  private(set) var hand: HandThrow?
  /// The last release: the arm it stopped at, and when.
  private(set) var flown: (stop: Double, at: TimeInterval)?
  private var began: TimeInterval = 0
  #if DEBUG
    @ObservationIgnored private var pressedItself: TimeInterval = 0
  #endif
  @ObservationIgnored var finished: (() -> Void)?
  /// The last release or let-down: its words stay 3 s, its arm 1.2 s (ThrowHud.tune).
  private(set) var timedLast: (words: String?, back: Double, stop: Double?, at: TimeInterval)?
  /// Menu was pressed once in a match: a second press within 3 s leaves.
  private(set) var leaveAsked: TimeInterval?
  /// Something went wrong with the engine: said on the screen.
  private(set) var message: String?
  /// The set-up row the ring's left and right change.
  private(set) var setting: TVSetting = .aim
  /// Each set-up row's name and value as last shown (`bump` keeps them).
  private(set) var setupRows: [(name: String, value: String)] = []

  /// The last press used: UIKit's press and the remote's own (GameController) report the
  /// same click, so a second report this close is dropped, whatever it says it was.
  @ObservationIgnored private var lastPress: (at: TimeInterval, kind: TVPress, from: TVPressSource)?
  /// The time of the last press taken as the stroke's tap (POWER or RELEASE): another
  /// source's report of that click is the same click, whatever it names.
  @ObservationIgnored private var tappedAt: TimeInterval?
  @ObservationIgnored private var size = CGSize(width: 1920, height: 1080)
  /// The header's words as last shown (`frame` bumps `revision` when they change).
  @ObservationIgnored private var overlayShown = ""
  @ObservationIgnored private var countedOpen = false
  @ObservationIgnored var signedPlayer: () -> String? = { nil }
  @ObservationIgnored var submitResult: ((String, String, @escaping (Int) -> Void) -> Void)?
  @ObservationIgnored private var recording: CouchRecording?
  @ObservationIgnored private var matchNumber = 0
  private(set) var chipsEarned: Int?
  @ObservationIgnored private var controllers: [GCController] = []
  @ObservationIgnored private var connectObserver: NSObjectProtocol?
  @ObservationIgnored private let onLeave: () -> Void

  /// `kind` nil: the latency check alone, then `onLeave`.
  init(kind: Kind?, session: PitchSession?, onLeave: @escaping () -> Void) {
    self.kind = kind
    self.session = session
    self.onLeave = onLeave
    if kind == nil || TVLatency.stored == nil { check = .intro }
    watchControllers()
  }

  static func now() -> TimeInterval { DisplayModel.now() }
  /// Two reports of a click this close together are the same click, s.
  static let sameClick = 0.12

  #if DEBUG
    static let pressOnPlan = ProcessInfo.processInfo.environment["TV_PRESS_ON_PLAN"] == "1"
  #endif

  /// The TV's title-safe margins, pt (the pitch display's wide view keeps the same).
  static let safe = ScreenInsets(top: 60, left: 80, bottom: 60, right: 80)

  /// A caught error goes to the api's `report` (DisplayModel sets this to its
  /// `reportError`: release device builds, within its caps, while versions.json's
  /// `errorReports` is on).
  @ObservationIgnored var onError: ((Error, String, Int) -> Void)?

  /// An error said on the play screen's line and reported.
  private func failed(_ error: Error, fileID: String = #fileID, line: Int = #line) {
    message = String(describing: error)
    onError?(error, fileID, line)
  }

  // MARK: - Starting

  /// Sets out the pitch: a practice in `scene`, or a match against the computer.
  func begin(name: String) {
    guard let s = session, let kind else { return }
    s.handCounts = .shared
    do {
      switch kind {
      case .practice(let scene):
        try s.practice(scene: scene, throw: ThrowChoice.load(.standard))
        AppCounter.shared.count(.action(.practiceStarted))
      case .match:
        try startMatch(s, name: name)
      }
    } catch { failed(error) }
    clearStroke()
    bump()
  }

  /// A match on the TV's pitch: against the computer at its level, raising automatic as
  /// the couch match's.
  private func startMatch(_ s: PitchSession, name: String) throws {
    switch kind {
    case .match(let scene, let level):
      recording?.discard()
      recording = signedPlayer().map { CouchRecording(owner: $0) }
      chipsEarned = nil
      matchNumber += 1
      try s.startCouchSolo(name: name, scene: scene, level: level, throw: ThrowChoice.load(.standard), save: recording?.save)
      AppCounter.shared.count(.action(.matchStartedSolo))
    case .practice, nil:
      return
    }
    countedOpen = true
  }

  private func finishIfOver(_ s: PitchSession) {
    guard countedOpen, s.need?.kind == "over" else { return }
    countedOpen = false
    finished?()
    if s.engine.minor == "4.1" { HandMilestones.shared.finished() }
    AppCounter.shared.count(.action(.matchFinishedSolo))
    bump()
    guard let trail = recording else { return }
    recording = nil
    guard let message = trail.finish(current: signedPlayer()) else { return }
    let number = matchNumber
    submitResult?(trail.owner, message) { [weak self] amount in
      guard let self, self.matchNumber == number, self.signedPlayer() == trail.owner else { return }
      self.chipsEarned = amount
    }
  }

  /// Off the TV's pitch: a throw in the air lands, the controllers are let go.
  func end() {
    if let s = session {
      finishIfOver(s)
      do { try s.finishFlight() } catch { onError?(error, #fileID, #line) }
    }
    timed = nil
    recording?.discard()
    recording = nil
    for c in controllers {
      c.extendedGamepad?.rightTrigger.pressedChangedHandler = nil
      c.extendedGamepad?.rightShoulder.pressedChangedHandler = nil
      c.extendedGamepad?.leftShoulder.pressedChangedHandler = nil
      c.microGamepad?.buttonX.pressedChangedHandler = nil
      c.microGamepad?.reportsAbsoluteDpadValues = false
      c.microGamepad?.buttonA.pressedChangedHandler = nil
    }
    controllers = []
    if let connectObserver { NotificationCenter.default.removeObserver(connectObserver) }
    connectObserver = nil
  }

  /// The Apple TV slept: nothing stays held, a throw in the air lands.
  func background() {
    if let s = session {
      do { try s.finishFlight() } catch { onError?(error, #fileID, #line) }
    }
    clearStroke()
    if case .running = check { check = .intro }
    bump()
  }

  /// Something changed that the board shows (a target stepped, the arc, a card put away):
  /// the next frame draws even when the session itself did not move.
  @ObservationIgnored private var boardChanged = false

  private func bump() {
    revision &+= 1
    boardChanged = true
    let rows = TVSetting.allCases.map { row($0) }
    if rows.map({ $0.name + $0.value }) != setupRows.map({ $0.name + $0.value }) { setupRows = rows }
  }

  // MARK: - The remote and the controller

  /// A press, at its own time. True when the play screen used it.
  @discardableResult func press(_ p: TVPress, at t: TimeInterval, from source: TVPressSource = .command) -> Bool {
    // one click arrives twice where two sources report it: the second report is dropped,
    // unless the first took a click on the ring for the middle (a finger off the pad reads
    // as its middle) and this one names the direction. Presses from one source all count,
    // however quick.
    if let last = lastPress, last.from != source, abs(t - last.at) < Self.sameClick {
      if p == last.kind { return true }
      let direction: Set<TVPress> = [.left, .right, .up, .down]
      if direction.contains(last.kind), p == .select { return true }
      // the first report read a click on the ring as the middle and so started THROW: the
      // click was the direction, so that throw is taken back before the direction is used
      // (Codex on PR #292)
      if last.kind == .select, direction.contains(p), hand?.step == .power, began == last.at { hand = nil }
      if last.kind == .select, direction.contains(p), let s = timed, s.phase == .descent, s.t0 == last.at {
        timed = nil
      }
      // a POWER or RELEASE click seen again as a direction is not a second tap
      if tappedAt == last.at { return true }
    }
    lastPress = (t, p, source)
    leaveAsked = nil
    if let check { return checkPress(p, check, at: t) }
    // while the ring runs, any click is the tap: POWER while it drops, RELEASE as it swings
    if let h = hand, let session {
      tappedAt = t
      var at = t
      #if DEBUG
      if Self.pressOnPlan {
        let swing = began + h.timing.back / h.timing.descent
        at = (h.step == .power ? swing : swing + (h.timing.back + h.timing.stop) / h.timing.sweep) + h.lag
      }
      #endif
      let event = hand?.press(.remoteSelect, at: at)
      hand?.lift(.remoteSelect)
      switch event {
      case .release(let value):
        hand = nil
        flown = (value.stop, t)
        if canThrow, let contact = session.beginMeterInput() {
          do { _ = try session.applyHand(value, contact: contact) } catch { failed(error) }
        }
      case .letDown(let reason): letDown(reason)
      default: break
      }
      bump()
      return true
    }
    if let stroke = timed {
      tappedAt = t
      var t = t
      #if DEBUG
        // TV_PRESS_ON_PLAN=1 (UI tests only, as the headset's VISION_PRESS_ON_PLAN): the
        // remote's presses from XCUITest come too unevenly to time a stroke, so POWER lands
        // on the plan's backswing and RELEASE on the solid mark's middle, and a test can
        // play a match to its end (the kit's CouchSoloFirstThrowTests time the real thing)
        if Self.pressOnPlan, let plan = session?.dial.plannedTimed {
          let lag = TVLatency.stored ?? 0
          if stroke.phase == .swing, let at = stroke.swingAt {
            t = at + (stroke.back + plan.stop) / stroke.sweep + lag
          } else if stroke.phase == .descent {
            t = stroke.t0 + TimedThrow.descentAt(back: plan.back, descent: stroke.descent) + lag
          }
        }
      #endif
      if stroke.phase == .descent { power(at: t) } else { release(at: t) }
      return true
    }
    guard let s = session else { return false }
    do {
      switch p {
      case .left, .right:
        guard canThrow, timed == nil else { return false }
        try change(setting, by: p == .right ? 1 : -1, s)
      case .up, .down, .next, .previous:
        guard canThrow, timed == nil else { return false }
        let all = TVSetting.allCases
        let i = all.firstIndex(of: setting) ?? 0
        let step = (p == .down || p == .next) ? 1 : -1
        // up and down stop at the list's ends; Play/Pause goes round
        setting =
          (p == .next || p == .previous)
          ? all[(i + step + all.count) % all.count] : all[max(0, min(all.count - 1, i + step))]
        hint = ""
      case .select:
        try moveOn(s, at: t)
      }
    } catch { failed(error) }
    bump()
    return true
  }

  /// Left or right on a set-up row: the next target across the screen, the arc lower or
  /// higher, the tilt or spin left or right, the stance along the line.
  private func change(_ row: TVSetting, by step: Int, _ s: PitchSession) throws {
    switch row {
    case .aim: try s.stepTarget(step, size: size)
    case .arc: try s.adjustPlan(arc: true, step: step)
    case .side: try s.adjustPlan(arc: false, step: step)
    case .stand: try s.standStep(dx: Double(step) * StandPad.keyStep, dy: 0)
    }
  }

  /// A set-up row's name and value as the list shows them.
  func row(_ r: TVSetting) -> (name: String, value: String) {
    guard let s = session else { return ("", "") }
    switch r {
    case .aim:
      let king = s.need?.setup?.kingShot == true || s.need?.kind == "togo"
      return (
        TVPlayWords.aim,
        s.need?.setup?.projectile == "kubb" ? TVPlayWords.aimRing : (king ? TVPlayWords.aimKing : TVPlayWords.aimKubb)
      )
    case .arc:
      let words = s.arcTitle.split(separator: " ", maxSplits: 1).map(String.init)
      return (words.first ?? gameText("ARC"), words.count > 1 ? words[1] : "")
    case .side:
      let words = PlanScale.sideLabel(s.sideStep ?? 0, kubb: s.throwsKubb).split(separator: " ", maxSplits: 1)
        .map(String.init)
      return (words.first ?? gameText("TILT"), words.count > 1 ? words[1] : "0")
    case .stand:
      let p = s.standPoint
      return (TVPlayWords.stand, StandPad.text(x: p.x, y: p.y, aim: s.standAim))
    }
  }

  /// The set-up list shows: the person's turn with nothing being thrown.
  var showsSetup: Bool { check == nil && canThrow && timed == nil && hand == nil && session?.playing == false }

  /// SELECT where nothing is being thrown: a throw in the air comes down, the computer's
  /// turn is skipped, a finished match plays again. (The turn's hand-off is a cue that
  /// asks for nothing: `PitchSession.handoffCues`.)
  private func moveOn(_ s: PitchSession, at t: TimeInterval) throws {
    if s.playing {
      try s.skipPlayback()
    } else if s.need?.kind == "over", kind?.isMatch == true {
      finishIfOver(s)
      try startMatch(s, name: PlayerName.load(.standard, names: s.names))
      clearStroke()
    } else if s.computerTurn || s.need?.cpu == true {
      if s.raiseShowing { try s.skipRaise() }
      try s.skipComputer()
    } else if canThrow {
      throwClick(at: t)
    }
  }

  /// Menu: the check's way back, practice's way out, and in a match a second press within
  /// 3 s (a match is not kept: leaving ends it). True when the play screen should go.
  func menu() -> Bool {
    let now = Self.now()
    if let check {
      switch check {
      case .done:
        // Menu on the result: measure again
        self.check = .intro
        bump()
        return false
      default:
        // the check before a first throw is required: Menu leaves for the start
        return true
      }
    }
    guard kind?.isMatch == true, session?.need?.kind != "over" else { return true }
    if let asked = leaveAsked, now - asked < 3 { return true }
    leaveAsked = now
    bump()
    return false
  }

  // MARK: - The throw

  /// The person may throw now.
  var canThrow: Bool {
    guard let s = session, check == nil else { return false }
    return s.canAim && s.handoff == nil
  }

  /// THROW: the ring starts down on its own at the click's time (the web's beginDescent),
  /// at Standard's speed (the TV's match takes no throw choice).
  private func throwClick(at t: TimeInterval) {
    guard canThrow, timed == nil else { return }
    // a let-down's half second (the web's timedRearmed)
    let downAt = timedLast.flatMap { $0.stop == nil ? $0.at : nil }
    guard TimedThrow.rearmed(letDownAt: downAt, now: Self.now()) else { return }
    if let s = session, var next = HandThrow(dial: s.dial, guided: TimedThrowInput.tested, lag: TVLatency.stored ?? 0) {
      began = t
      _ = next.press(.remoteSelect, at: t)
      next.lift(.remoteSelect)
      hand = next
    } else { timed = TimedThrow(descentAt: t) }
    timedLast = nil
    hint = ""
    bump()
  }

  /// POWER: the click's depth, judged at its own time less this TV's lag, is the backswing
  /// and the swing starts from it; too soon lets the throw down.
  private func power(at t: TimeInterval) {
    guard var s = timed, s.phase == .descent else { return }
    switch s.powerTap(at: t - (TVLatency.stored ?? 0)) {
    case .swing:
      timed = s
    case .early, .pull:
      timed = nil
      timedLast = (TimedThrow.words(.early, offMs: nil), 0, nil, Self.now())
      hint = gameText("Too early: wait for the stripes.")
    }
    bump()
  }

  /// The click on the swing, judged at its own time less this TV's lag, before the throw's
  /// samples are made.
  private func release(at t: TimeInterval) {
    guard let s = timed, s.phase == .swing, let session else { return }
    timed = nil
    let judged = t - (TVLatency.stored ?? 0)
    let r = s.release(at: judged)
    var off: Double?, stop: Double?
    if case .thrown(_, let at) = r {
      stop = at
      off = s.offMs(stop: at, releaseLo: session.dial.releaseLo, releaseHi: session.dial.releaseHi)
    }
    timedLast = (TimedThrow.words(r, offMs: off), s.back, stop, Self.now())
    switch r {
    case .early: hint = gameText("Too early: wait for the solid mark.")
    case .late: hint = gameText("Too late: click sooner.")
    case .pull: hint = ""
    case .thrown(let back, let at):
      guard canThrow, let id = session.beginMeterInput() else { break }
      do {
        if try session.applyTimedThrow(back: back, stop: at, contact: id) { hint = "" }
      } catch { failed(error) }
    }
    bump()
  }

  private func letDown(_ reason: HandThrow.Miss) {
    hand = nil
    hint = HandWords.selected.cue(reason)
    timedLast = (hint, 0, nil, Self.now())
    if session?.need?.kid != true { AppCounter.shared.count(.action(.handLetDown)) }
  }

  private func clearStroke() {
    hand = nil
    timed = nil
    timedLast = nil
    hint = ""
  }

  /// Each frame: a swing past twelve o'clock with no click is let down, a stroke the match
  /// no longer waits for is dropped, the last words go.
  private func stepTimed(_ now: TimeInterval) {
    if hand != nil {
      if !canThrow { clearStroke(); bump() }
      else if case .letDown(let why) = hand?.expire(through: now) { letDown(why); bump() }
      return
    }
    guard let s = timed else {
      if let last = timedLast, now - last.at >= ThrowHud.tune.words {
        timedLast = nil
        bump()
      }
      return
    }
    if !canThrow {
      timed = nil
      bump()
    } else if s.late(at: now - (TVLatency.stored ?? 0)) {
      timed = nil
      timedLast = (TimedThrow.words(.late, offMs: nil), s.back, nil, now)
      hint = gameText("Too late: click sooner.")
      bump()
    }
  }

  // MARK: - Each frame

  /// One display frame: the match moves on (the computer plays its turn), a turn's card is
  /// put away after a moment, the stroke is watched, the check runs. True when the picture
  /// changed.
  func frame(_ dt: Double, size: CGSize) -> Bool {
    if size.width > 0 { self.size = size }
    let now = Self.now()
    if let check {
      if case .running(let c) = check, c.done(at: now) {
        if let r = c.result {
          TVLatency.stored = r.correction
          self.check = .done(r)
        } else {
          self.check = .failed
        }
        bump()
      }
      return true
    }
    if let asked = leaveAsked, now - asked >= 3 {
      leaveAsked = nil
      bump()
    }
    guard let s = session else { return false }
    #if DEBUG
      // a whole match played for a look at it (TimedThrowInput.plays), as the iPhone's board
      if let every = TimedThrowInput.plays, now > pressedItself + every, canThrow {
        pressedItself = now
        press(.select, at: now)
      }
    #endif
    // the player's own side's view (engine 1.4.0 `setView`, as the iPhone's board): the
    // computer's throws come from the TV camera (engine 1.13.2 `watch`, PitchSession's
    // `watchCamera`), or the end camera under Reduce Motion; sent again only on a change
    if kind?.isMatch == true, size.width > 0 {
      s.reduceMotion = UIAccessibility.isReduceMotionEnabled
      s.sideView(size: size, safe: Self.safe)
    }
    var drew = false
    do {
      var left = max(0, dt)
      repeat {
        let step = min(left, 0.05)
        if try s.tick(step) { drew = true }
        left -= step
      } while left > 0.0001
    } catch { failed(error) }
    stepTimed(now)
    finishIfOver(s)
    // the session is not observable: the overlay is told when what it shows has moved on
    // (the computer's throws, the score, the turn), not every frame
    let shown = ([title, counts ?? "", line, help] + TVSetting.allCases.map { "\(row($0))" }).joined(separator: "\n")
    if shown != overlayShown {
      overlayShown = shown
      bump()
    }
    defer { boardChanged = false }
    return drew || timed != nil || hand != nil || boardChanged
  }

  // MARK: - The latency check

  private func checkPress(_ p: TVPress, _ c: Check, at t: TimeInterval) -> Bool {
    guard p == .select else { return true }
    switch c {
    case .intro, .failed:
      check = .running(LatencyCheck(start: t))
    case .running(var lc):
      lc.click(at: t)
      check = .running(lc)
    case .done:
      check = nil
      if kind == nil { onLeave() }
    }
    bump()
    return true
  }

  /// The check's meter now: the arm sweeping past the mark, or nil between passes.
  func checkDial(at now: TimeInterval) -> DialState? {
    guard case .running(let c) = check else { return nil }
    return LatencyCheck.dial(arm: c.arm(at: now) ?? LatencyCheck.tune.from)
  }

  // MARK: - What the overlay shows

  /// The meter and its words now: while a stroke is live, the release's arm a moment after
  /// it, and faintly on the person's turn, THROW (NEXT BATON or NEXT KUBB between two
  /// throws of a turn), so the click has somewhere to go.
  /// The drawn hand: over the swing, and for a moment after it lets go.
  func pose(at now: TimeInterval) -> HandPose? {
    guard session != nil, check == nil else { return nil }
    return HandPose(hand?.frame(at: now), stop: flown?.stop, at: flown?.at ?? 0, now: now)
  }

  func hud(at now: TimeInterval) -> (dial: DialState, words: [String], alpha: Double)? {
    guard let s = session, check == nil else { return nil }
    let dial = s.dial
    let distance = MeterWords.distance(s.distance)
    if dial.timing != nil {
      guard canThrow else { return nil }
      return (dial, [HandWords.selected.button(hand?.step ?? .throw), distance].compactMap { $0 }, 1)
    }
    if let stroke = timed {
      let d = dial.timed(stroke, arm: stroke.arm(at: now))
      return (d, [TVPlayWords.words(d.prompt), distance].compactMap { $0 }, 1)
    }
    if let last = timedLast {
      let since = now - last.at
      let alpha = last.stop == nil ? (since < ThrowHud.tune.words ? 1 : 0) : Double(ThrowHud.fade(since: since))
      if alpha > 0 {
        var shown = dial
        if let stop = last.stop, since < ThrowHud.tune.hold {
          shown = dial.drawn(phase: "swinging", arm: stop, back: last.back, prompt: nil)
        }
        let words = since < ThrowHud.tune.words ? TVPlayWords.words(last.words) : nil
        return (shown, [words, distance].compactMap { $0 }, alpha)
      }
    }
    guard canThrow, !s.playing else { return nil }
    let idle = dial.drawn(phase: "winding", arm: 0, back: 0, prompt: nil)
    // NEXT BATON or NEXT KUBB while the last throw's flag shows between two of a turn, as
    // the iPhone's THROW button (the web's hintFor)
    let next = TimedThrow.nextWords(flag: s.result?.flag, railN: s.railN, projectile: s.projectile)
    return (idle, [TVPlayWords.words(next ?? ThrowHud.summonWords), distance].compactMap { $0 }, 0.6)
  }

  /// The bot's level in a match against it, for its name ("Club Bot").
  var botLevel: String? {
    if case .match(_, let level) = kind { return level }
    return nil
  }

  /// The words over the pitch: the title, the turn's line, the help.
  var title: String {
    guard let s = session, let kind else { return "" }
    if case .practice = kind { return gameText("Practice") }
    let n = s.need
    if let w = n?.winner { return gameText("\(SeatWords.shown(w.winnerName, level: botLevel)) wins") }
    guard let turn = n?.turn else { return "" }
    let setup = n?.setup
    return HeaderWords.line(
      turn: turn, n: setup?.n, of: setup?.of, projectile: setup?.projectile, watching: false, at: s.railAt,
      thrower: setup?.thrower)
  }

  var counts: String? {
    guard let s = session, kind?.isMatch == true, let n = s.need, let a = n.standing?["A"], let b = n.standing?["B"] else {
      return nil
    }
    let teams = SeatWords.shownTeams(n.teams, level: botLevel) ?? [:]
    return HeaderWords.counts(a: a, b: b, teamA: teams["A"] ?? gameText("You"), teamB: teams["B"] ?? SeatWords.botName(botLevel))
  }

  var line: String {
    guard let s = session else { return "" }
    if let m = message { return m }
    if let r = s.result?.headline { return r }
    if let h = s.handoff ?? s.cue { return HandoffWords.title(h, own: h.to == "A") }
    let n = s.need
    switch n?.kind {
    case "over":
      // the iPhone's end sentence, the sides as this screen names them: "Pro Bot toppled
      // the king on turn 9.", never the match's own "Computer"
      return EndWords.sentence(
        winner: n?.winner?.winner, turns: n?.winner?.turns, how: n?.how, standing: n?.standing,
        names: SeatWords.shownTeams(n?.teams, level: botLevel) ?? [:], me: nil)
    case "togo": return s.togoToThrow ? gameText("Your throw to go: at the king") : gameText("The bot's throw to go")
    case "raise": return n?.cpu == true ? gameText("The bot raises") : gameText("Raising the kubb")
    case "punish": return n?.cpu == true ? gameText("The bot places a kubb") : gameText("Placing the punishment kubb")
    case "throw":
      if n?.cpu == true { return gameText("The bot throws") }
      if n?.setup?.kingShot == true { return gameText("The king shot") }
      return s.need?.setup?.projectile == "kubb" ? gameText("Throw the kubb into their half") : gameText("Your throw")
    default: return ""
    }
  }

  /// The help under the line: what the remote does now.
  var help: String {
    guard let s = session else { return "" }
    if leaveAsked != nil { return TVPlayWords.menuAgain }
    if !hint.isEmpty { return hint }
    if s.need?.kind == "over" { return TVPlayWords.selectAgain }
    if canThrow, timed == nil { return "" }
    if s.computerTurn || s.need?.cpu == true || s.playing { return TVPlayWords.selectSkip }
    return ""
  }

  // MARK: - Game controllers

  /// Every game controller's right trigger, now and as they connect.
  private func watchControllers() {
    for c in GCController.controllers() { attach(c) }
    connectObserver = NotificationCenter.default.addObserver(
      forName: .GCControllerDidConnect, object: nil, queue: .main
    ) { [weak self] _ in
      // the one that connected is among them; those already watched are passed over
      MainActor.assumeIsolated {
        for c in GCController.controllers() { self?.attach(c) }
      }
    }
  }

  private func attach(_ c: GCController) {
    guard !controllers.contains(where: { $0 === c }) else { return }
    if let pad = c.extendedGamepad {
      controllers.append(c)
      pad.rightShoulder.pressedChangedHandler = { [weak self, weak c] _, _, pressed in
        MainActor.assumeIsolated {
          guard let self, pressed else { return }
          self.press(.next, at: Self.eventTime(c?.physicalInputProfile.lastEventTimestamp), from: .controller)
        }
      }
      pad.leftShoulder.pressedChangedHandler = { [weak self, weak c] _, _, pressed in
        MainActor.assumeIsolated {
          guard let self, pressed else { return }
          self.press(.previous, at: Self.eventTime(c?.physicalInputProfile.lastEventTimestamp), from: .controller)
        }
      }
      // the right trigger clicks as A does: THROW, POWER, RELEASE
      pad.rightTrigger.pressedChangedHandler = { [weak self, weak c] _, _, pressed in
        MainActor.assumeIsolated {
          guard let self, pressed else { return }
          self.press(.select, at: Self.eventTime(c?.physicalInputProfile.lastEventTimestamp), from: .controller)
        }
      }
    } else if let micro = c.microGamepad {
      // the Siri Remote: its clickpad as absolute positions (where a click lands), and its
      // click
      controllers.append(c)
      micro.reportsAbsoluteDpadValues = true
      micro.allowsRotation = false
      micro.buttonA.pressedChangedHandler = { [weak self, weak c, weak micro] _, _, pressed in
        MainActor.assumeIsolated {
          guard let self, pressed else { return }
          // the clickpad clicks as one button: where the finger is says which part of it
          let kind = Self.click(x: Double(micro?.dpad.xAxis.value ?? 0), y: Double(micro?.dpad.yAxis.value ?? 0))
          self.press(kind, at: Self.eventTime(c?.physicalInputProfile.lastEventTimestamp), from: .controller)
        }
      }
      micro.buttonX.pressedChangedHandler = { [weak self, weak c] _, _, pressed in
        MainActor.assumeIsolated {
          guard let self, pressed else { return }
          self.press(.next, at: Self.eventTime(c?.physicalInputProfile.lastEventTimestamp), from: .controller)
        }
      }
    }
  }

  /// A click on the Siri Remote's clickpad where the finger is (the pad's absolute dpad, -1
  /// to 1, up positive): its ring's edges are directions, its middle the select.
  nonisolated static func click(x: Double, y: Double) -> TVPress {
    guard max(abs(x), abs(y)) >= edge else { return .select }
    if abs(x) >= abs(y) { return x > 0 ? .right : .left }
    return y > 0 ? .up : .down
  }
  /// How far out on the pad a click is the ring's, not the middle's.
  nonisolated static let edge = 0.6

  /// A controller's event time on the system clock the swing runs on; the time it arrived
  /// where the controller's own stamp is not on that clock.
  static func eventTime(_ stamp: TimeInterval?) -> TimeInterval {
    let now = now()
    guard let stamp, abs(stamp - now) < 1 else { return now }
    return stamp
  }
}

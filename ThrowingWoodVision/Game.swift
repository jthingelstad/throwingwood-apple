import CryptoKit
import Foundation
import SwiftUI
import KubbEngine
import KubbPitch
import KubbRenderer
import Observation
import QuartzCore
import simd

/// One game for the whole app: the engine's session, played at life size or on the table.
/// Every rule, throw and verdict is the session's; this only drives its clock, keeps the
/// last throw for a replay and freezes a moment for the inspector.
@MainActor @Observable final class Game {
  enum Kind: Equatable { case match, practice }
  enum Place: Equatable { case table, life }

  static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"

  private(set) var session: PitchSession?

  /// What /versions.json's `visionos` block says (the web's docs/VERSIONS.md "What the
  /// Apple apps mirror"): a plain GET that carries nothing of the player's, at launch and
  /// on return, a few a day at most. Vision Pro has no online play, so only "a new version
  /// is out" shows, never a card that stops play.
  @ObservationIgnored let updates = UpdateCheck(url: PitchEndpoints.versions, app: Game.version)
  private(set) var update = UpdateState.current
  /// The file's announcement, unless this player closed that exact line.
  private(set) var announcement: String?

  func checkForUpdate() {
    Task { await NamesWordsCheck.shared.ask() }
    Task { await LookCheck.shared.ask() }
    show(updates)
    Task { [weak self] in
      guard let self else { return }
      await updates.ask()
      show(updates)
    }
  }
  private func show(_ check: UpdateCheck) {
    if update != check.state { update = check.state }
    let line = ClosedAnnouncements.shown(check.announcement)
    if announcement != line { announcement = line }
  }
  /// A caught error: said on Home, and to the api's `report` (ErrorReporter: release
  /// device builds, within its caps, while versions.json's `errorReports` is on).
  private func fail(_ error: Error, fileID: String = #fileID, line: Int = #line) {
    message = String(describing: error)
    ErrorReporter.shared.report(
      error, engine: session?.engine.engineVersion, mode: kind == .practice ? .practice : kind == .match ? .solo : .home,
      fileID: fileID, line: line)
  }

  func closeAnnouncement() {
    guard let announcement else { return }
    ClosedAnnouncements.close(announcement)
    self.announcement = nil
  }
  private(set) var kind: Kind?
  var place: Place = .table
  /// Bumped whenever something drawn may have changed.
  private(set) var revision = 0
  var message: String?

  /// The scene chosen on Home, kept on the device: Play the computer, Practice and Inspect a
  /// set act on it.
  var scene: String {
    didSet { UserDefaults.standard.set(scene, forKey: Self.sceneKey) }
  }
  static let sceneKey = "vision.scene"
  /// The hand the wood waits by.
  var leftHanded: Bool {
    didSet { UserDefaults.standard.set(leftHanded, forKey: "vision.leftHanded") }
  }

  /// Throws this device has made: the first few get a line of coaching by the wood.
  private(set) var throwsMade = UserDefaults.standard.integer(forKey: "vision.throwsMade")

  /// Whether the life-size throw by hand can see the hands (the headset's `HandTracker`
  /// sets it).
  var hands = HandAccess.asking
  /// The throw by hand cannot be used now (hand tracking denied, missing, stopped or not
  /// seeing a hand): the coach line and the board say so on every throw, and point to the
  /// board's THROW, the timed backswing. Only at life size, where the hand is tracked; the
  /// table takes the system's pinch and drag.
  var handsOff: Bool { place == .life && kind != nil && hands.swingOff }

  /// A few words by the wood: what went wrong with the last throw, why the hand cannot be
  /// seen, or for a new player how to throw. Empty when there is nothing to say.
  var coachLine: String {
    guard canThrow else { return "" }
    // the king between the stance and a field kubb (engine 1.13.0): first, with whatever
    // else the line says (a throw's hint, the hand not seen, how to throw) under it
    let rest = coachRest
    guard kingWarning else { return rest }
    return rest.isEmpty ? KingWords.inTheWay : KingWords.inTheWay + "\n" + rest
  }

  private var coachRest: String {
    if !hint.isEmpty { return hint }
    if handsOff, let line = hands.coachLine { return line }
    guard throwsMade < 3 else { return "" }
    let wood = throwsKubb ? "kubb" : "baton"
    // the timed throw: pull for distance, let go to swing, pinch on the solid mark
    return place == .life ? "Pinch the \(wood), pull back, open your fingers, pinch on the solid mark."
      : "Pinch the \(wood), pull it toward you, let go, pinch on the solid mark."
  }

  /// The last throw played, kept whole.
  private(set) var lastTrack: SpatialTrack?
  var replay: Replay?
  var inspection: Inspection?
  /// Where the pieces were the moment the last throw began (the inspector's "before").
  private var wasPlaying = false
  var hint = ""
  /// Sounds and rings are the presentation's: it sets these.
  var onCue: ((PitchFeedback, SIMD3<Float>?) -> Void)?

  init() {
    NamesWordsCheck.shared.giveKept()
    let defaults = UserDefaults.standard
    // Throw by holding is gone (the owner, 2026-12-04): its kept switch goes with it
    defaults.removeObject(forKey: "vision.holdToThrow")
    scene = defaults.string(forKey: Self.sceneKey) ?? "day"
    leftHanded = defaults.bool(forKey: "vision.leftHanded")
    #if DEBUG
    // a UI test's kept match (VISION_TEST_KEPT: a snapshot's text), for Resume to open
    if let kept = ProcessInfo.processInfo.environment["VISION_TEST_KEPT"] { try? save.write(kept) }
    #endif
    // versions.json's switch (the kept file until the next answer) holds from the first
    // report, the kept match's read on Home included
    ErrorReporter.shared.isOn = { [weak self] in self?.updates.isOn(.errorReports) ?? true }
    // version 2: a report carries the match's moment and the match, names as placeholders
    ErrorReporter.shared.detail = { [weak self] in self?.session?.errorDetail() ?? ErrorDetail() }
    CrashReports.start()
  }

  // MARK: Saving

  var save: MatchSave {
    var directory = URL.applicationSupportDirectory
    #if DEBUG
    if let value = ProcessInfo.processInfo.environment["VISION_TEST_SAVE"], let id = UUID(uuidString: value) {
      directory = URL.temporaryDirectory.appending(path: id.uuidString, directoryHint: .isDirectory)
    }
    #endif
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return MatchSave(file: directory.appending(path: "vision-match.json"))
  }

  /// A kept match that is not over (read at home).
  private(set) var canResume = false
  /// The kept match's scene name, for Resume.
  private(set) var resumeScene = ""
  /// The kept match last refused as too old, by its digest: it is said once, not every time
  /// Home appears (the file stays until a new match replaces it).
  private static let refusedKey = "vision.refusedSave"

  /// Look at the kept match without entering it.
  func checkSaved() {
    guard kind == nil else { return }
    var digest = "", kept = ""
    do {
      let s = try ensureSession()
      // a kept Kid match is never carried on (Kid mode is gone: `PitchSession.isKidMatch`)
      guard let text = try save.read(), !text.isEmpty, !PitchSession.isKidMatch(text) else {
        canResume = false
        return
      }
      kept = text
      digest = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
      try s.restore(text, save: save)
      canResume = s.need != nil && s.need?.kind != "over"
      resumeScene = SceneID.entry(s.spatialLook).name
    } catch is OldMatch {
      // a match on an engine this build no longer carries: say so once, never just hide it
      canResume = false
      if UserDefaults.standard.string(forKey: Self.refusedKey) != digest {
        UserDefaults.standard.set(digest, forKey: Self.refusedKey)
        // in progress "can no longer be continued", finished "replayed"
        message = VersionWords.oldKept(kept)
        count(.oldDataRefused)
      }
    } catch {
      // a kept match that cannot be read is not offered, and reported (never shown: Home
      // simply starts fresh)
      canResume = false
      ErrorReporter.shared.report(error, mode: .home)
    }
  }

  /// The app left the foreground: a throw still being computed lands and is kept (its
  /// action is saved when it lands), and nothing held stays held.
  func background() {
    timed = nil
    replay?.playing = false
    if let s = session, kind != nil {
      do { try s.finishFlight() } catch { fail(error) }
    }
    bump()
  }

  private func ensureSession() throws -> PitchSession {
    if let session { return session }
    let s = try PitchSession(appVersion: Self.version)
    // a turn's hand-off is a status cue, never a card to wait on (the web's, 1.33.0)
    s.handoffCues = true
    // the end camera, never the watch camera (the owner, 2026-12-04: "I think in there your
    // view is just where you are"; docs/VISIONOS.md)
    s.watchCamera = nil
    s.onFeedback = { [weak self] cue in self?.cue(cue) }
    session = s
    return s
  }

  // MARK: Starting

  /// The scenes the engine offers, its order.
  var scenes: [(id: String, name: String)] {
    (try? ensureSession())?.options.rows.first { $0.id == "scene" }?.choices.compactMap {
      $0.count >= 2 ? ($0[0], $0[1]) : nil
    } ?? SceneID.shownNames
  }

  /// The computer's levels from the engine's row: Beginner, Club and Pro (Kid mode is gone
  /// from the apps; a row that still lists Kid is read without it).
  var levels: [(id: String, name: String)] {
    let row = (try? ensureSession())?.options.rows.first { $0.id == "computer" }?.choices ?? []
    return SeatWords.withoutKid(row).compactMap { $0.count >= 2 ? ($0[0], $0[1]) : nil }
  }

  /// The last match's scene and opponent, for Play again.
  private(set) var lastStart: (scene: String, level: String)?

  /// The bot's level of the match in play ("Club Bot", the Words board), kept with the
  /// match so a resumed one still names it.
  var botLevel: String? {
    get { lastStart?.level ?? UserDefaults.standard.string(forKey: Self.botLevelKey) }
  }
  private static let botLevelKey = "vision.botLevel"

  func startMatch(scene: String, level: String) {
    lastStart = (scene, level)
    UserDefaults.standard.set(level, forKey: Self.botLevelKey)
    perform { s in
      // the engine's own rules (the opening throw to the king, raising by hand, its wind):
      // the headset asks only where and whom, so nothing kept from another card applies
      var picks = s.options.choosing(scene: scene, s.options.defaults)
      picks["computer"] = level
      let name = PlayerName.load(.standard, names: s.names)
      try s.startSolo(name: name, selections: picks, throw: ThrowChoice.load(.standard), save: save)
      kind = .match
      resetPresentation()
      countedOpen = true
      count(.matchStartedSolo)
      count(.scene(scene))
      count(.opponent(level))
    }
  }

  func resume() {
    perform { s in
      guard let text = try save.read() else { return }
      try s.restore(text, save: save)
      kind = .match
      resetPresentation()
      countedOpen = s.need?.kind != "over"
    }
  }

  func practice(scene: String) {
    perform { s in
      try s.practice(scene: scene, throw: ThrowChoice.load(.standard))
      kind = .practice
      resetPresentation()
      count(.practiceStarted)
      count(.scene(scene))
    }
  }

  func leave() {
    replay = nil
    inspection = nil
    timed = nil
    timedLast = nil
    if let s = session { try? s.finishFlight() }
    kind = nil
    bump()
  }

  private func resetPresentation() {
    cachedPieces = nil
    lastTrack = nil
    replay = nil
    inspection = nil
    timed = nil
    timedLast = nil
    hint = ""
    wasPlaying = false
    bump()
  }

  // MARK: The clock

  /// One display frame. The pitch stands still while it is inspected.
  func tick(_ dt: Double) {
    guard let s = session, kind != nil else { return }
    if inspection != nil { return }
    if let r = replay {
      if r.advance(dt, cue: { cue, at in onCue?(cue, at) }) { bump() }
      return
    }
    do {
      let moved = try s.tick(dt)
      if s.hasPlayback && !wasPlaying, let track = s.spatialTrack() { lastTrack = track }
      wasPlaying = s.hasPlayback
      stepTimed()
      if moved { bump() }
      if countedOpen, kind == .match, s.need?.kind == "over" {
        countedOpen = false
        AppCounter.shared.count(.action(.matchFinishedSolo))
      }
    } catch { fail(error) }
  }

  func bump() {
    revision &+= 1
    let king = canThrow && session?.kingWarning == true
    if king != kingWarning {
      kingWarning = king
      // said once as it comes, not again while it stays
      if king { AccessibilityNotification.Announcement(KingWords.inTheWay).post() }
    }
  }

  /// "The king is in the way" shows by the wood (PitchSession.kingWarning, engine 1.13.0):
  /// the aim marker's line from the stance meets the king on its way to a field kubb.
  private(set) var kingWarning = false

  @ObservationIgnored private var cachedPieces: (revision: Int, pieces: [SpatialPiece])?
  /// The live pitch's pieces, read again only when the session changed.
  func pieces(of s: PitchSession) -> [SpatialPiece] {
    if !s.playing, !s.raiseShowing, let c = cachedPieces, c.revision == s.revision { return c.pieces }
    let p = s.spatialPieces
    cachedPieces = (s.revision, p)
    return p
  }

  private func cue(_ cue: PitchFeedback) {
    onCue?(cue, nil)
  }

  private func perform(_ body: (PitchSession) throws -> Void) {
    do {
      let s = try ensureSession()
      try body(s)
      bump()
    } catch is OldMatch {
      // only Resume opens a kept match here, and Home offers it only for one in progress
      message = VersionWords.oldSave
      count(.oldDataRefused)
    } catch { fail(error) }
  }

  // MARK: Throwing

  /// The person may throw now.
  var canThrow: Bool {
    guard let s = session, kind != nil, replay == nil, inspection == nil else { return false }
    return s.canAim
  }

  /// The wood waiting is a kubb (an inkast) rather than a baton.
  var throwsKubb: Bool { session?.need?.setup?.projectile == "kubb" }

  private func madeOne() {
    throwsMade += 1
    UserDefaults.standard.set(throwsMade, forKey: "vision.throwsMade")
  }

  // MARK: The timed throw

  /// The one clock the timed throw is judged on: the system's, which a tracked hand's
  /// timestamps share. A gesture's time (a `Date`) is brought onto it by `uptime(of:)`.
  static var now: TimeInterval { CACurrentMediaTime() }
  static func uptime(of date: Date) -> TimeInterval { now - Date().timeIntervalSince(date) }

  /// The stroke being pulled, dropping or swung (TimedThrow.swift, the iPhone's and the
  /// web's): the pull is the hand's (`SpatialPull`); the board's THROW drops the ring on its
  /// own (the timed backswing); the swing and the release are the stroke's own.
  private(set) var timed: TimedThrow?
  /// The last release or let-down: its words stay 3 s, its arm 1.2 s (ThrowHud.tune), and
  /// how far the release was from the solid mark's middle (ms, + late) for the timing strip.
  private(set) var timedLast: (words: String?, back: Double, stop: Double?, at: TimeInterval, off: Double?)?
  /// The stroke was begun by the board's THROW (the timed backswing): the hand keeps off it,
  /// and the next presses are POWER and RELEASE.
  var pressing: Bool { timed != nil && strokeBy == .press }
  /// How the stroke in hand (or the last one) was taken, for the display's words.
  private(set) var strokeBy = StrokeBy.hand
  enum StrokeBy { case hand, press }
  /// The swing is sweeping: the next pinch anywhere is the release.
  var swinging: Bool { timed?.phase == .swing }
  /// When the last release came: a tracked hand and the system may both see that pinch.
  @ObservationIgnored private var releasedAt: TimeInterval?
  /// A pinch now is the release (or the one just made, seen again by the system's gesture),
  /// never an aim.
  var releasing: Bool { swinging || releasedAt.map { Self.now - $0 < 0.4 } == true }
  /// The heads-up display is drawn moving: a pull, a swing, or the last words still up.
  var timedLive: Bool {
    timed != nil || timedLast.map { Self.now - $0.at < ThrowHud.tune.words } == true
  }

  /// The wood taken at `time`: the pull begins.
  @discardableResult func beginPull(_ pull: SpatialPull, at time: TimeInterval) -> Bool {
    guard canThrow, timed == nil else { return false }
    // the device's throw sets the swing's speed, the hand's as the board's (Easy slower)
    timed = pull.stroke(at: time, level: ThrowChoice.load(.standard))
    strokeBy = .hand
    timedLast = nil
    hint = ""
    bump()
    return true
  }

  /// The hand's offset from where it took the wood, in the frame that faces the throw.
  func trackPull(_ pull: SpatialPull, _ offset: SIMD3<Float>) {
    guard var s = timed, s.phase == .pull else { return }
    pull.track(&s, offset)
    timed = s
  }

  /// The fingers opened at `time`: the swing starts, or a short pull is let down.
  func letGo(at time: TimeInterval) {
    guard var s = timed, s.phase == .pull else { return }
    if s.start(at: time) {
      timed = s
    } else {
      timed = nil
      timedLast = (TimedThrow.words(.pull, offMs: nil), s.back, nil, Self.now, nil)
      if s.back > 2 { hint = "Pull back further, then open your fingers." }
    }
    bump()
  }

  /// A pinch while the swing sweeps, judged on its own `time`: on the swing it throws at
  /// the arm the sweep had reached; too early or too late lets the throw down. True when
  /// the pinch was the release (whatever came of it), so it does nothing else.
  @discardableResult func tap(at time: TimeInterval) -> Bool {
    guard let s = timed, s.phase == .swing else { return false }
    timed = nil
    releasedAt = Self.now
    let r = s.release(at: time)
    var off: Double?, stop: Double?
    if case .thrown(_, let at) = r {
      stop = at
      off = s.offMs(stop: at, releaseLo: session?.dial.releaseLo, releaseHi: session?.dial.releaseHi)
    }
    timedLast = (TimedThrow.words(r, offMs: off), s.back, stop, Self.now, off)
    switch r {
    case .early: hint = "Too early: wait for the solid mark."
    case .late: hint = strokeBy == .press ? "Too late: press sooner." : "Too late: pinch sooner."
    case .pull: hint = ""
    case .thrown(let back, let at):
      guard canThrow, let session, let id = session.beginMeterInput() else { break }
      do {
        if try session.applyTimedThrow(back: back, stop: at, contact: id) {
          hint = ""
          madeOne()
        }
      } catch { fail(error) }
    }
    bump()
    return true
  }

  /// The board's THROW, the web's timed backswing (Jamie, 2026-12-14; VoiceOver's activate
  /// and Switch Control's select are presses too): the first press is THROW and the ring
  /// drops on its own, the next is POWER (in the stripes: the swing starts from there),
  /// the next RELEASE on the solid mark, each judged on `time`. A pinch anywhere still
  /// releases a swing it started, as it does a hand's. Speeds by the device's throw.
  func press(at time: TimeInterval) {
    var time = time
    #if DEBUG
    // VISION_PRESS_ON_PLAN=1 (UI tests only): XCUITest's taps come too unevenly to time a
    // stroke, so POWER lands on the plan's backswing and RELEASE on the solid mark's
    // middle (the kit's tests time the real thing)
    if Self.pressOnPlan, let plan = session?.dial.plannedTimed, let s = timed {
      if s.phase == .swing, let at = s.swingAt {
        time = at + (s.back + plan.stop) / s.sweep
      } else if s.phase == .descent {
        time = s.t0 + TimedThrow.descentAt(back: plan.back, descent: s.descent)
      }
    }
    #endif
    if swinging {
      tap(at: time)
      return
    }
    if var s = timed, s.phase == .descent {
      switch s.powerTap(at: time) {
      case .swing:
        timed = s
      case .early, .pull:
        timed = nil
        timedLast = (TimedThrow.words(.early, offMs: nil), 0, nil, Self.now, nil)
        hint = "Too early: wait for the stripes."
      }
      bump()
      return
    }
    guard canThrow, timed == nil else { return }
    // a let-down's half second (the web's timedRearmed)
    let downAt = timedLast.flatMap { $0.stop == nil ? $0.at : nil }
    guard TimedThrow.rearmed(letDownAt: downAt, now: Self.now) else { return }
    timed = TimedThrow(descentAt: time, level: ThrowChoice.load(.standard))
    strokeBy = .press
    timedLast = nil
    hint = ""
    bump()
  }

  #if DEBUG
  static let pressOnPlan = ProcessInfo.processInfo.environment["VISION_PRESS_ON_PLAN"] == "1"
  #else
  static let pressOnPlan = false
  #endif

  /// What the next press of THROW does, for its label and VoiceOver's value: the web's words.
  var pressNext: String {
    if swinging { return "RELEASE" }
    if pressing { return "POWER" }
    return "THROW"
  }

  /// The wood dropped with nothing thrown (a pinch the system took away, the turn moved on).
  func cancelTimed() {
    guard timed != nil else { return }
    timed = nil
    bump()
  }

  /// Each frame: a swing past twelve o'clock with no pinch, or a descent at its bottom with
  /// no POWER, is let down, and a stroke the
  /// match no longer waits for is dropped.
  private func stepTimed() {
    guard let s = timed else {
      // the last words gone: the display stops drawing
      if let last = timedLast, Self.now - last.at >= ThrowHud.tune.words {
        timedLast = nil
        bump()
      }
      return
    }
    if !canThrow {
      timed = nil
      bump()
    } else if s.late(at: Self.now), !Self.pressOnPlan || strokeBy == .hand {
      timed = nil
      timedLast = (TimedThrow.words(.late, offMs: nil), s.back, nil, Self.now, nil)
      hint = strokeBy == .press ? "Too late: press sooner." : "Too late: pinch sooner."
      bump()
    }
  }

  /// What the heads-up display draws now (`ThrowDisplay`): the dial from the stroke while
  /// one is live, the release's arm held a moment after it and fading, the step the throw
  /// is at, the words, and after a release how far it was from the solid mark (the
  /// iPhone's timedDial and hudShown, made fuller for the headset). While the throw waits
  /// for a hand it shows quietly: the bands, the three steps and the distance. Nil when
  /// nothing is shown.
  func hud(at now: TimeInterval) -> ThrowDisplay? {
    guard let s = session, kind != nil, replay == nil, inspection == nil else { return nil }
    let dial = s.dial
    // waiting without hand tracking at life size, the steps are THROW's presses
    let by = timed != nil || timedLast != nil ? strokeBy : (handsOff ? .press : .hand)
    var shown = ThrowDisplay(
      dial: dial, prompt: nil, step: 0, steps: ThrowDisplay.steps(by, life: place == .life),
      distance: MeterWords.distance(s.distance), wood: throwsKubb ? "KUBB" : "BATON", off: nil,
      halfBand: dial.releaseLo.flatMap { lo in dial.releaseHi.map { hi in (hi - lo) / 2 / (timed?.sweep ?? TimedThrow.tune.sweep) * 1000 } },
      alpha: 1, idle: false)
    let words: (String?) -> String? = { by == .press ? $0 : Self.spatialWords($0) }
    if let stroke = timed {
      let d = dial.timed(stroke, arm: stroke.arm(at: now))
      shown.dial = d
      shown.prompt = words(d.prompt)
      shown.step = ThrowDisplay.step(stroke, powerLo: dial.powerLo)
      return shown
    }
    if let last = timedLast {
      let since = now - last.at
      let alpha = last.stop == nil ? (since < ThrowHud.tune.words ? 1 : 0) : Double(ThrowHud.fade(since: since))
      if alpha > 0 {
        if let stop = last.stop, since < ThrowHud.tune.hold {
          shown.dial = dial.drawn(phase: "swinging", arm: stop, back: last.back, prompt: nil)
        }
        shown.prompt = since < ThrowHud.tune.words ? words(last.words) : nil
        shown.off = last.off
        shown.alpha = alpha
        return shown
      }
    }
    // waiting for the throw: the quiet display, the bands and how to begin
    guard canThrow else { return nil }
    shown.idle = true
    shown.alpha = 0.6
    shown.step = 1
    return shown
  }

  /// The phone's words for a hand in space: the pull is back, not down, and the tap a pinch.
  static func spatialWords(_ words: String?) -> String? {
    switch words {
    case "PULL DOWN ↓": "PULL BACK"
    case "EASE OFF ↑": "EASE OFF"
    case "TAP ON THE SOLID MARK!": "PINCH ON THE SOLID MARK!"
    default: words
    }
  }

  func aim(at point: SIMD3<Float>, stance: Bool = false) {
    guard let s = session, inspection == nil, replay == nil else { return }
    do {
      try s.aimSpatially(point, stance: stance)
      bump()
    } catch { fail(error) }
  }

  // MARK: Raising, punishment, the computer

  /// Nothing acts on the match while a replay or an inspected moment is showing.
  private var live: Bool { replay == nil && inspection == nil }

  func raise(end index: Int) {
    guard live else { return }
    perform { s in _ = try s.raiseTap(index) }
  }

  func pickLying(_ id: String) {
    guard live else { return }
    perform { s in try s.pickLying(id: id) }
  }

  func placePunishment() {
    guard live else { return }
    perform { s in try s.placePunishment() }
  }

  func skipComputer() {
    perform { s in
      if s.raiseShowing { try s.skipRaise() }
      try s.skipComputer()
    }
  }

  func resign() {
    perform { s in try s.resign() }
  }

  func sheet() -> ScoreSheet? { try? session?.sheet() }

  // MARK: Replay

  func startReplay() {
    guard let track = lastTrack else { return }
    inspection = nil
    replay = Replay(track: track)
    count(.replayOpened)
    bump()
  }

  func endReplay() {
    replay = nil
    bump()
  }

  // MARK: Inspecting a position

  func inspect() {
    let pieces = replay?.pieces ?? session.map { self.pieces(of: $0) } ?? []
    // a live throw frozen mid-flight is held at its own moment, as a replay is
    let live = session?.hasPlayback == true ? session?.spatialPlaybackTime : nil
    inspection = Inspection(pieces: pieces, track: replay?.track ?? lastTrack, at: replay?.time ?? live)
    replay?.playing = false
    count(.visionPositionInspector)
    bump()
  }

  // MARK: Counts (docs/ANALYTICS.md)

  /// A match started and not yet counted finished (in memory only).
  @ObservationIgnored private var countedOpen = false
  /// One screen from the fixed list.
  func count(_ screen: CountedScreen) {
    AppCounter.shared.count(.screen(screen))
  }
  /// One action from the fixed list.
  private func count(_ action: CountedAction?) {
    guard let action else { return }
    AppCounter.shared.count(.action(action))
  }

  func endInspection() {
    inspection = nil
    bump()
  }

  // MARK: What the board says

  var board: Board {
    guard let s = session, let kind else { return Board() }
    var b = Board()
    b.scene = SceneID.entry(s.spatialLook).name
    if kind == .practice {
      b.title = "Practice"
      b.line = s.result?.headline ?? (throwsKubb ? "Throw the kubb" : "Throw at a kubb")
      return b
    }
    let n = s.need
    let teams = n?.teams ?? [:]
    b.teamA = teams["A"] ?? "You"
    // the match's "Computer" is its level's bot: "Club Bot" (the Words board)
    b.teamA = SeatWords.shown(b.teamA, level: botLevel)
    b.teamB = SeatWords.shown(teams["B"] ?? "Computer", level: botLevel)
    b.baseA = n?.standing?["A"]
    b.baseB = n?.standing?["B"]
    if let r = replay {
      b.title = "Replay"
      b.line = r.track.headline ?? ""
      return b
    }
    if let w = n?.winner {
      b.title = "\(SeatWords.shown(w.winnerName, level: botLevel)) wins"
      b.line = "Turn \(w.turns)"
      b.over = true
      return b
    }
    if let turn = n?.turn {
      // the iPhone's header words: "Turn 4 · baton 2 of 6 · 2 field kubbs"
      let setup = n?.setup
      b.title = HeaderWords.line(turn: turn, n: setup?.n, of: setup?.of, projectile: setup?.projectile,
                                 watching: false, at: s.railAt, thrower: setup?.thrower)
    }
    if let a = b.baseA, let bb = b.baseB {
      b.countsLabel = HeaderWords.counts(a: a, b: bb, teamA: b.teamA, teamB: b.teamB)
    }
    b.computer = s.computerTurn || n?.cpu == true
    if let result = s.result?.headline {
      b.line = result
    } else if let h = s.handoff ?? s.cue {
      b.line = HandoffWords.title(h, own: h.to == "A")
    } else {
      switch n?.kind {
      case "togo": b.line = s.togoToThrow ? "Your throw to go: at the king" : "Waiting for the bot"
      case "raise": b.line = n?.cpu == true ? "The bot raises" : "Raise the kubb: pick an end"
      case "punish": b.line = n?.cpu == true ? "The bot places a kubb" : "Place the punishment kubb"
      case "throw":
        if n?.cpu == true { b.line = "The bot throws" }
        else if n?.setup?.kingShot == true { b.line = "The king shot" }
        else { b.line = throwsKubb ? "Throw the kubb into their half" : "Your throw" }
      default: b.line = ""
      }
    }
    return b
  }
}

struct Board: Equatable {
  var scene = ""
  var title = ""
  var line = ""
  var teamA = ""
  var teamB = ""
  var baseA: Int?
  var baseB: Int?
  var computer = false
  var over = false
  var countsLabel = ""
}

/// The last throw on its own clock: full speed or slow, paused or playing.
@MainActor @Observable final class Replay {
  enum Viewpoint: String, CaseIterable { case line = "From the line", target = "By the targets" }
  let track: SpatialTrack
  var time = 0.0
  var slow = true
  var playing = true
  var viewpoint: Viewpoint = .line
  private var nextCue = 0

  init(track: SpatialTrack) { self.track = track }

  var pieces: [SpatialPiece] { track.pieces(at: time) }

  func advance(_ dt: Double, cue: (PitchFeedback, SIMD3<Float>?) -> Void) -> Bool {
    guard playing else { return false }
    time = min(track.duration, time + dt * (slow ? 0.25 : 1))
    while nextCue < track.cues.count, track.cues[nextCue].time <= time {
      cue(track.cues[nextCue].cue, nil)
      nextCue += 1
    }
    if time >= track.duration { playing = false }
    return true
  }

  func restart() {
    time = 0
    nextCue = 0
    playing = true
  }

  /// The thrown piece's first and last points: where it was thrown from and where it went.
  var ends: (from: SIMD3<Float>, to: SIMD3<Float>)? {
    let p = track.path(step: 0.05)
    guard let a = p.first, let b = p.last else { return nil }
    return (a, b)
  }
}

/// A moment held still for looking at: its pieces, the throw it came from, and what to show.
@MainActor @Observable final class Inspection {
  let pieces: [SpatialPiece]
  let track: SpatialTrack?
  let at: Double?
  var shapes = true
  var contacts = false
  var path = true
  var selected: String?

  init(pieces: [SpatialPiece], track: SpatialTrack?, at: Double?) {
    self.pieces = pieces
    self.track = track
    self.at = at
  }
}

/// What the throw's heads-up display shows at one moment (Game.hud).
struct ThrowDisplay {
  var dial: DialState
  /// The big words: what to do now, or how the release went.
  var prompt: String?
  /// The step the throw is at, 1 to 3 (0: none, after a release).
  var step: Int
  /// The three steps' names, for how this stroke is taken.
  var steps: [String]
  var distance: String?
  /// What is thrown: BATON or KUBB.
  var wood: String
  /// After a release: how far from the solid mark's middle (ms, + late).
  var off: Double?
  /// Half the solid mark's width, in ms of the swing.
  var halfBand: Double?
  var alpha: Double
  /// Waiting for the throw to begin: drawn quietly.
  var idle: Bool

  /// The step a live stroke is at: the swing RELEASE's; the board's descent POWER's (THROW
  /// is done, Codex on PR #292); a hand's pull its second once it reaches the power band.
  static func step(_ stroke: TimedThrow, powerLo: Double?) -> Int {
    switch stroke.phase {
    case .swing: 3
    case .descent: 2
    case .pull: powerLo.map { stroke.back >= $0 } == true ? 2 : 1
    }
  }

  /// The three steps, as the hand (life size or on the table) or the board's THROW takes them.
  static func steps(_ by: Game.StrokeBy, life: Bool) -> [String] {
    switch by {
    case .press: ["THROW", "POWER", "RELEASE"]
    case .hand: life ? ["PINCH, PULL BACK", "OPEN YOUR FINGERS", "PINCH ON THE MARK"] : ["PINCH, PULL TOWARD YOU", "LET GO", "PINCH ON THE MARK"]
    }
  }
}

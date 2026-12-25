import KubbPitch
import KubbRenderer
import UIKit

@MainActor final class BoardView: UIView {
  let pitch: PitchSession
  private let model: GameModel
  private var display: CADisplayLink?, previous: CFTimeInterval?
  private var active = false
  /// `two`: two fingers walking the stance. A press on the pitch only aims: the throw
  /// starts on the THROW button (web 3.1.15).
  private enum Gesture { case aim, stance, raise, punishment, two }
  private var gesture: Gesture?
  private var tracking: UITouch?
  /// The timed throw (TimedThrowInput.swift; the web's 3.1): from the THROW press the ring
  /// drops on its own, waiting for the POWER tap, then sweeps forward, waiting for the
  /// RELEASE tap. It holds its meter contact until the release throws or the throw is let
  /// down. Taps are judged only on `UITouch.timestamp`, never a frame's time.
  private var input = TimedThrowInput()
  private var teacher = ThrowTeacher()
  private var growth = HandGrowth()
  /// Two fingers walking the stance: each finger's last place.
  private var twoAt: [ObjectIdentifier: CGPoint] = [:]
  /// Fingers on the watcher's free camera, at their last place (one turns and tilts,
  /// two pinch, twist and slide).
  private var freeTouches: [(touch: UITouch, at: CGPoint)] = []
  private var startPoint = CGPoint.zero, moved = false
  private var lastAimPoint = CGPoint.zero
  private var lastAimTime = 0.0
  private var lens: AimLens?
  private var lensUntil = 0.0
  /// The lying kubb as drawn when a press landed on it: the press may tip it up (RaiseTouch).
  private var raiseShape: RaiseTouch.Geometry?
  /// This press picked another lying kubb (engine 1.4.0): a tap only picks it.
  private var pickedOnPress = false
  private var meterChanged = false
  /// The nudge (ThrowNudge.swift): when the player is stuck on their own throw.
  private var nudge = NudgeTrigger(thrown: UserDefaults.standard.integer(forKey: "pitch.throwsMade"))
  private var nudgeClock: CFTimeInterval?
  private var nudgeShow = (show: false, t: 0.0, alpha: 0.0)
  private var nudgeAim = false, nudgeWasEligible = false
  private var nudgeWake: Timer?
  /// Toppling the king (KingMoment, web 3.1.29): the picture shakes and KING! stands over
  /// it for a second; the controls drawn over the pitch stay still.
  private var king = KingMoment.Clock()
  private let kingWord = KingWordView()
  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    private var reviewNudge: Double?
    /// The ring frozen at this time for the POWER and RELEASE stills.
    private var reviewNow: TimeInterval?
    /// A review still with the finger held on the meter (wind, drivemeterwound).
    private var reviewHeld = false
  #endif
  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    private var reviewReady = false, signalled = false
    private let reviewMode = ProcessInfo.processInfo.environment["PITCH_REVIEW"]
    private let matchReview = ProcessInfo.processInfo.environment["MATCH_REVIEW"]
    private var timing = FrameTiming()
    private var neighbourTiming = NeighbourTiming()
    /// The neighbours' timing run draws the frame again off the screen, with and without
    /// the live field.
    func drawForTiming(_ ctx: CGContext, look: String, reduced: Bool, live: Bool) {
      PitchRenderer.draw(
        in: ctx, size: bounds.size, camera: pitch.shownCamera, scene: pitch.scene, look: look,
        effects: pitch.effects, time: pitch.lookTime, reduced: reduced,
        neighbours: live ? model.neighbours.drawn(turned: pitch.scene.neighboursTurned) : nil, scenery: true)
    }
    var timingNeighbours: TournamentNeighbours { model.neighbours }
    var timingRate: Int { window?.windowScene?.screen.maximumFramesPerSecond ?? 60 }
  #endif

  static func practiceWords(hand: Bool) -> String {
    gameText("Practice pitch. ") + (hand ? MeterWords.spokenHand : MeterPlace.howTo)
  }

  /// What VoiceOver reads for the pitch: only where the pitch itself is the screen
  /// (practice). In a match its drawn controls are read through MatchScreen's readers, in
  /// order; behind home, a card or a lobby it is scenery, and no element at all.
  override var isAccessibilityElement: Bool {
    get { Self.spoken(model.screen, hand: pitch.throwsHand) != nil }
    set {}
  }
  override var accessibilityLabel: String? {
    get { Self.spoken(model.screen, hand: pitch.throwsHand) }
    set {}
  }
  static func spoken(_ screen: GameModel.Screen, hand: Bool) -> String? {
    switch screen {
    case .practice: practiceWords(hand: hand)
    default: nil
    }
  }

  init(pitch: PitchSession, model: GameModel) {
    self.pitch = pitch
    self.model = model
    super.init(frame: .zero)
    isOpaque = true
    backgroundColor = .systemBackground
    contentMode = .redraw
    addSubview(kingWord)
  }
  required init?(coder: NSCoder) { nil }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if let window {
      fitBacking()
      model.throwPress = { [weak self] t in self?.throwPress(at: t) }
      addScrollIfNeeded()
      #if targetEnvironment(macCatalyst)
      model.mac.board = self
      addInteractionIfNeeded()
      #endif
      startIfActive()
      #if DEBUG
      if let every = TimedThrowInput.plays { pressItself(every) }
      #endif
    } else {
      stop()
    }
  }
  func setActive(_ value: Bool) {
    guard active != value else { return }
    active = value
    if active { startIfActive() } else { stop() }
  }
  #if DEBUG
  /// A whole game played for a look at it (TimedThrowInput.plays).
  private func pressItself(_ every: Double) {
    DispatchQueue.main.asyncAfter(deadline: .now() + every) { [weak self] in
      guard let self, window != nil else { return }
      if active { throwPress(at: CACurrentMediaTime()) }
      pressItself(model.pitch.flatMap { self.input.nextPlay(at: CACurrentMediaTime(), dial: $0.dial) } ?? every)
    }
  }
  #endif
  private func startIfActive() {
    guard active, window != nil, display == nil else { return }
    #if targetEnvironment(macCatalyst)
      becomeFirstResponder()
    #endif
    let link = CADisplayLink(target: self, selector: #selector(frame(_:)))
    link.preferredFrameRateRange = fullRate
    calmed = false
    link.add(to: .main, forMode: .common)
    display = link
  }
  private var fullRate: CAFrameRateRange {
    let maxRate = Float(window?.windowScene?.screen.maximumFramesPerSecond ?? 60)
    return CAFrameRateRange(minimum: min(60, maxRate), maximum: maxRate, preferred: maxRate)
  }
  /// The frame rate while only the neighbours move (nothing of the player's): 30 a
  /// second, which their throws read well at, for a phone's battery.
  static let calmRate = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
  private var calmed = false
  private func calm(_ on: Bool) {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if matchReview == "neighbourstiming" { return }  // measured at the full rate
    #endif
    guard on != calmed, let display else { return }
    calmed = on
    display.preferredFrameRateRange = on ? Self.calmRate : fullRate
  }
  func wake() {
    nudgeWake?.invalidate()
    nudgeWake = nil
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if reviewReady && (matchReview != nil || (reviewMode != nil && reviewMode != "timing")) {
        return
      }
    #endif
    if display?.isPaused == true {
      previous = nil
      display?.isPaused = false
    }
  }
  func stop() {
    #if targetEnvironment(macCatalyst)
      heldKeys.removeAll()
      overThrow = false
      if isFirstResponder { resignFirstResponder() }
    #endif
    display?.invalidate()
    display = nil
    previous = nil
    // time away (the menu, the app in the background) is not time spent stuck
    nudgeWake?.invalidate()
    nudgeWake = nil
    nudgeClock = nil
    nudgeWasEligible = false
    cancel()
    pitch.cancelHeld()
  }
  private func cancel() {
    lens = nil
    dropTimed()
    if gesture == .raise {
      pitch.raiseCancel()
      setNeedsDisplay()
    }
    raiseShape = nil
    tracking = nil
    freeTouches = []
    twoAt = [:]
    gesture = nil
  }
  /// Let the running throw go, throwing nothing.
  private func dropTimed() {
    guard let c = input.drop() else { return }
    letGo(c)
  }
  /// The pitch's meter let go of, if `c` is still its contact: nothing is thrown.
  private func letGo(_ c: UInt64) {
    if pitch.isMeterContact(c) { run { try pitch.cancelInput() } }
    nudge.pressEnded(thrown: false)
    publishStep()
    setNeedsDisplay()
  }
  private func run(_ action: () throws -> Void) {
    do {
      try action()
      model.refresh()
      setNeedsDisplay()
    } catch {
      model.error = error.localizedDescription
      model.reportError(error)
      display?.invalidate()
      display = nil
    }
  }
  @objc private func frame(_ link: CADisplayLink) {
    let now = link.targetTimestamp
    let dt = previous.map { now - $0 } ?? (now - link.timestamp)
    previous = now
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if ProcessInfo.processInfo.environment["ONLINE_REVIEW"] == "flight", pitch.playing {
        if !reviewReady {
          reviewReady = true
          run { for _ in 0..<22 { try model.online?.tick(1.0 / 60) } }
        }
        link.isPaused = true
        return
      }
      if let mode = matchReview, !bounds.isEmpty {
        // a landscape review prepares nothing until the screen has turned
        if !ReviewOrientation.settled(bounds.size) { return }
        if !reviewReady {
          reviewReady = true
          run {
            // the player's side view for this screen before anything is prepared (a held
            // raise camera, a drag on its kubb, a throw that plays without a draw between)
            pitch.sideView(size: bounds.size, safe: insets)
            if mode == "flight" { try prepareReview("flight") }
            if mode == "ring" {
              // Techno's floor: the throw played on until a ring is part way grown
              try prepareReview("flight")
              for _ in 0..<600 where pitch.playing {
                if let age = pitch.ringAges.first, age > 0.28 { break }
                try pitch.tick(1.0 / 60)
              }
            }
            if mode == "spin" {
              // a kubb drilled at SPIN's most, frozen while it turns too fast to show
              try prepareReview("flight")
              for _ in 0..<300 where pitch.playing && !pitch.spinsFast { try pitch.tick(1.0 / 60) }
            }
            if mode == "verdict" { try prepareReview("rest") }
            if mode == "verdictaim" {
              // the verdict still up over the next aim, untouched: where it stands there
              try prepareReview("rest")
              for _ in 0..<2000 where pitch.playing { try pitch.tick(1.0 / 60) }
            }
            if mode == "plan" {
              try pitch.togglePlan()
              for _ in 0..<90 { try pitch.tick(1.0 / 60) }
            }
            if mode == "computer" { for _ in 0..<32 { try pitch.tick(1.0 / 60) } }
            if mode == "raisetip" {
              // a watched automatic raise frozen RAISE_AT s in (0.3: its first kubb half up)
              let at = Double(ProcessInfo.processInfo.environment["RAISE_AT"] ?? "") ?? 0.3
              for _ in 0..<Int((at * 60).rounded()) { try pitch.tick(1.0 / 60) }
            }
            if mode.hasPrefix("neighbours") {
              // the Tournament's field run on until a neighbour's throw is half way and in
              // view: the thrower's view, or the watcher's wide view (neighbourswide)
              // neighboursflight: the player's own baton in the air (the flight camera)
              if mode == "neighboursflight" { try prepareReview("flight") }
              if mode == "neighbourswide" {
                pitch.watching = true
                try pitch.watchWide(size: bounds.size, safe: insets)
                pitch.dismissHandoff()
              }
              model.syncNeighbours()
              for _ in 0..<(60 * 240) {
                model.neighbours.tick(1.0 / 60)
                model.neighbours.drain()
                if model.neighbours.throwInView(size: bounds.size, session: pitch) { break }
              }
            }
            // the nudge frozen a second in, the draw back, beside the plan's sliders
            if mode == "nudge" { reviewNudge = 1.0 }
            if mode == "raisedrag", let g = pitch.raiseGeometry(in: bounds.size) {
              // a finger tipping the kubb up toward end 2, past half way: that end lit
              let a = g.caps[0], b = g.caps[1]
              let l = max(1, hypot(b.x - a.x, b.y - a.y))
              let go = max(RaiseTouch.travelMin, l * RaiseTouch.travelK) * 0.7
              let from = CGPoint(x: a.x + (b.x - a.x) * 0.3, y: a.y + (b.y - a.y) * 0.3)
              try pitch.raiseDrag(
                g, from: from, to: CGPoint(x: from.x + (b.x - a.x) / l * go, y: from.y + (b.y - a.y) / l * go))
            }
            if mode == "punishwhy", let at = pitch.groundPoint(x: 2.4, y: 0.15, in: bounds.size) {
              // the kubb dragged beside the near right stake: refused, with the reason
              try pitch.movePunishment(to: at, size: bounds.size)
            }
            if mode == "raiserefused", let i = pitch.need?.ends?.firstIndex(where: { $0.ok == false }) {
              // a tap on the end the rules refuse: nothing sent, the allowed end lit
              try pitch.raiseTap(i)
            }
            if mode == "stand" {
              // STAND open, a finger held on it toward the right and back: the caption says where
              try pitch.tapPlate(.stand)
              // REVIEW_STAND "fx,fy;fx,fy...": the press and the moves after it, each sent as
              // a frame sends it (the king warning's pictures walk onto the king's line and off)
              let places = (ProcessInfo.processInfo.environment["REVIEW_STAND"] ?? "0.8,0.75")
                .split(separator: ";").compactMap { p -> (Double, Double)? in
                  let f = p.split(separator: ",").compactMap { Double($0) }
                  return f.count == 2 ? (f[0], f[1]) : nil
                }
              for (i, (fx, fy)) in places.enumerated() {
                pitch.stand(fx: fx, fy: fy, phase: i == 0 ? .down : .move)
                for _ in 0..<3 { try pitch.tick(1.0 / 60) }
              }
              model.refresh()
            }
            if mode.hasPrefix("drive") { try prepareDrive(mode) }
            if mode == "cpuwatch" || mode == "cpuraisehand" {
              // the computer's throw watched from the player's end (engine 1.4.1's eyes on
              // the baseline, turning with the throw), frozen CPU_AT of the way through the
              // recording; cpuraisehand: on to the player's own raise by hand after it
              pitch.dismissHandoff()
              for _ in 0..<3000 where !pitch.playing && pitch.need?.cpu == true {
                try pitch.tick(1.0 / 60)
                pitch.dismissHandoff()
              }
              if mode == "cpuwatch" {
                let at = Double(ProcessInfo.processInfo.environment["CPU_AT"] ?? "") ?? 0
                for _ in 0..<1200 where pitch.playing && (pitch.playbackProgress ?? 1) < at { try pitch.tick(1.0 / 60) }
              } else {
                for _ in 0..<12000 where !(pitch.need?.kind == "raise" && pitch.need?.cpu != true && !pitch.playing && !pitch.raiseShowing) {
                  try pitch.tick(1.0 / 60)
                  pitch.dismissHandoff()
                  // a throw of the player's own between: thrown for them
                  if pitch.canAim { try reviewSwing(back: nil) }
                }
              }
            }
            if mode == "cpuraise" {
              // engine 0.16's own raises watched: the inkast fixture's two kubbs thrown
              // in, the computer raising them (setup.settled), frozen STOOD_AT s into it
              for _ in 0..<12 where pitch.raiseWatch != .engine {
                for _ in 0..<2400 where !pitch.canAim && pitch.raiseWatch != .engine { try pitch.tick(1.0 / 60) }
                if pitch.raiseWatch == .engine { break }
                try reviewSwing(back: nil)
              }
              // STOOD_AT: how far through the whole show, 0 to 1
              let at = Double(ProcessInfo.processInfo.environment["STOOD_AT"] ?? "") ?? 0.5
              for _ in 0..<600 where (pitch.engineRaiseProgress ?? 1) < at { try pitch.tick(1.0 / 60) }
            }
            if mode == "arc" || mode == "tilt" {
              // The plate open, a finger held on its slider three quarters along: the
              // side view eases in.
              try pitch.tapPlate(mode == "arc" ? .arc : .tilt)
              pitch.slide(mode == "arc" ? .arc : .side, to: 0.75, phase: .down)
              for _ in 0..<90 { try pitch.tick(1.0 / 60) }
            }
          }
        }
        // the neighbours' cost (neighbourstiming): the match stays live, the frames run on
        if mode != "neighbourstiming" {
          link.isPaused = true
          return
        }
      }
      if let mode = reviewMode, !bounds.isEmpty {
        if !ReviewOrientation.settled(bounds.size) { return }
        if !reviewReady {
          reviewReady = true
          run { try prepareReview(mode) }
          if mode != "timing" { link.isPaused = true }
          return
        }
        if mode != "timing" { return }
      }
    #endif
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      let start = CACurrentMediaTime()
      if reviewMode == "timing", pitch.result != nil { timing.finish() }
    #endif
    do {
      let ticked =
        try model.replay.flatMap { $0.board === pitch ? try $0.tick(dt) : nil } ?? model.online?.tick(dt)
        ?? model.bots?.tick(dt) ?? pitch.tick(dt)
      // the Tournament's neighbours: the match clock moves on with this frame, and their own
      // queue is asked for the next beats (never waited on here)
      model.syncNeighbours()
      model.neighbours.tick(dt)
      // a bot's emote after a throw came to rest (engine 3.2.1 `banter`)
      model.botBanterFrame()
      // their sounds, quiet and far, as heard from this board's camera (under SOUND)
      model.feedback.neighbours(model.neighbours.sounds(session: pitch))
      // drawn again only for what changes on the screen
      let neighboursMoved = !bounds.isEmpty && model.neighbours.needsDraw(size: bounds.size, session: pitch)
      // the Tournament's neighbours, or scenery that moves on its own (FullerScenes.swift):
      // drawn on at the calm rate while nothing of the player's moves
      let sceneryMoving = !UIAccessibility.isReduceMotionEnabled && PitchRenderer.sceneryMoves(model.shownScene)
      let neighboursLive = model.neighbours.running || sceneryMoving
      // the turn moved on, the side view or a plate opened: the throw is let go
      if let c = input.contact, !pitch.isMeterContact(c) || pitch.openPlate != nil {
        cancel()
      }
      // the swing past twelve o'clock, or the ring at the bottom, with no tap: let down
      var judged = CACurrentMediaTime()
      #if targetEnvironment(macCatalyst)
      judged -= model.mac.correction
      #endif
      if let c = input.late(at: judged, now: CACurrentMediaTime()) {
        if pitch.dial.timing != nil { model.count(.handLetDown) }
        letGo(c)
      }
      teacher.look(pitch, level: model.timedThrowLevel)
      publishStep()
      stepNudge()
      let kingLive = stepKing()
      let fading = lens != nil && gesture != .aim
      if fading && (!lensUntil.isFinite || now >= lensUntil) { lens = nil }
      let busy = fading || ticked || nudgeShow.show || meterChanged || timedLive || kingLive
      meterChanged = false
      // only the neighbours moving: a calmer frame rate (Neighbours.swift)
      calm(!busy && gesture == nil && !pitch.playing && pitch.result == nil && !pitch.wantsFrames && neighboursLive)
      // moving scenery is drawn on whether or not the neighbours moved this frame (the
      // Tournament's flags wave while its pitches stand still)
      if (neighboursMoved || sceneryMoving) && !busy { setNeedsDisplay() }
      if busy {
        if pitch.playing { gesture = nil }
        model.refresh()
        setNeedsDisplay()
        #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
          if reviewMode == "timing", pitch.playing, pitch.result == nil { timing.tick(start) }
        #endif
      } else if gesture == nil && !pitch.playing && pitch.result == nil && !pitch.wantsFrames && !neighboursLive {
        link.isPaused = true
        previous = nil
        // sleep until the nudge would start
        if nudgeEligible {
          nudgeWake = Timer.scheduledTimer(withTimeInterval: max(0.05, nudge.untilWanted), repeats: false) {
            [weak self] _ in MainActor.assumeIsolated { self?.wake() }
          }
        }
      }
    } catch {
      model.error = error.localizedDescription
      model.reportError(error)
      stop()
    }
  }

  /// A king toppled in this frame's playback starts its moment where the pitch is the
  /// screen (a match, a replay or practice); KING! follows its pose. True while it runs.
  private func stepKing() -> Bool {
    let now = CACurrentMediaTime()
    let shown = model.screen == .match || model.screen == .practice
    king.sync(count: pitch.kingMoments, now: now, visible: shown && active)
    let reduced = UIAccessibility.isReduceMotionEnabled
    kingWord.show(
      shown ? king.word(now: now, reduced: reduced) : nil, in: bounds.size, skin: SceneSkin.of(model.shownScene))
    return shown && king.live(now: now)
  }

  /// The timed throw is drawn moving: the ring running, or the last words still up.
  private var timedLive: Bool {
    input.live(now: CACurrentMediaTime())
  }

  /// Is the player's own throw waiting, with nothing between them and the meter?
  private var nudgeAimWanted: Bool {
    (model.screen == .practice || model.screen == .match) && pitch.canAim && pitch.handoff == nil
  }
  /// The idle hint's trigger (NudgeTrigger: a new device after 8 s, any after 30 s idle,
  /// or two fumbles) shows the ghost of the one throw (ThrowGhost.swift, the web's
  /// drawGhostOn since PR 240 at bd93041) while the player's throw waits untouched.
  private var nudgeEligible: Bool {
    !input.running && nudgeAimWanted && !pitch.showsSide && tracking == nil
      && pitch.held == nil && !pitch.standHeld && pitch.dial.phase == "idle"
  }
  /// Time passing for the nudge, on the wall clock (the display link sleeps).
  private func stepNudge() {
    let now = CACurrentMediaTime()
    let eligible = nudgeEligible
    // The trigger counts time only while eligible, and fades the ghost out on
    // the time it is given while it is not. The link may have slept through an
    // interval the nudge had no business in (the side view open): the first
    // eligible step after it would otherwise count all of that as time stuck.
    let dt = eligible && !nudgeWasEligible ? 0 : nudgeClock.map { now - $0 } ?? 0
    nudgeClock = now
    nudgeWasEligible = eligible
    // a held slider or STAND is input too: the wait starts again after it
    if pitch.held != nil || pitch.standHeld { nudge.input() }
    let aim = nudgeAimWanted
    if aim && !nudgeAim { nudge.aimBegan() }
    nudgeAim = aim
    let was = nudgeShow
    nudgeShow = nudge.step(dt, eligible: eligible)
    if nudgeShow.show || was.show { setNeedsDisplay() }
  }

  /// The minimap's frame (the 3.1 look): under the strip's right end upright, under
  /// the strip as measured; on its side at the pitch's top left beside the rail
  /// (MatchLook.wide).
  static func minimapFrame(model: GameModel, size: CGSize, safe: ScreenInsets) -> CGRect? {
    if WideLayout.isWide(size) { return model.wideLook(size: size, safe: safe).minimap }
    return WideLayout.uprightMinimap(size: size, safe: safe, headerBottom: model.headerBottom)
  }

  /// The tray's plates on the screen (TrayView's frames): the coach line keeps out of
  /// any level with it.
  private var trayFrames: [CGRect] {
    let f = TrayView.frames(
      size: bounds.size, safe: insets, side: model.meter.side, headerBottom: model.headerBottom,
      stripHeight: model.stripHeight)
    return Array(f.plates(open: pitch.openPlate).values)
  }

  /// The meter on the screen: the player's choice where it has its room.
  var meter: MeterLayout { model.meter.layout(bounds: bounds, safe: safeAreaInsets) }
  var insets: ScreenInsets {
    let i = safeAreaInsets
    return ScreenInsets(top: i.top, left: i.left, bottom: i.bottom, right: i.right)
  }

  /// The screen turned (or was resized) under a finger: drawing and hit testing
  /// both follow the new size at once, so a held gesture would map its next move
  /// to another place. Let go of it cleanly instead, sending nothing more.
  private var laidOut = CGSize.zero

  /// The backing the board is drawn at (BoardBacking): on a Mac or an iPad, kept to the
  /// pixel budget for the display's rate and rasterized off the main thread, so a large
  /// window at 120 Hz plays a throw without missed frames; the phone at 2x as before.
  /// Black & White takes whole pixels, and on a phone the screen's own (its dots are pixels).
  private func fitBacking() {
    guard let window else { return }
    let large = traitCollection.userInterfaceIdiom != .phone
    if layer.drawsAsynchronously != large { layer.drawsAsynchronously = large }
    let scale = BoardBacking.scale(
      screen: window.traitCollection.displayScale, size: bounds.size,
      fps: window.windowScene?.screen.maximumFramesPerSecond ?? 60, budgeted: large,
      integral: SceneID.shown(model.shownScene) == "bw")
    if contentScaleFactor != scale { contentScaleFactor = scale }
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    fitBacking()
    guard bounds.size != laidOut else { return }
    let first = laidOut == .zero
    laidOut = bounds.size
    if !first {
      cancel()
      pitch.cancelHeld()
      model.refresh()
    }
    setNeedsDisplay()
  }

  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    private var lastReviewLayout = ""
    /// The review's layout on a phone on its side, for the review tools: the safe
    /// area iOS gives, the meter, the plan block's place and the minimap, in
    /// points. Written only when it changes.
    private func writeReviewLayout() {
      guard WideLayout.isWide(bounds.size), model.screen == .match else { return }
      let s = insets
      let w = wideLook
      func r(_ f: CGRect) -> [Double] {
        f.isNull ? [] : [f.minX, f.minY, f.width, f.height].map { (Double($0) * 10).rounded() / 10 }
      }
      var json: [String: Any] = [
        "size": [Double(bounds.width), Double(bounds.height)],
        "safe": ["top": Double(s.top), "left": Double(s.left), "bottom": Double(s.bottom), "right": Double(s.right)],
        "side": model.meter.side.rawValue, "rail": r(w.rail), "dial": r(w.dial), "hint": r(w.hint),
        "emote": r(w.emote), "plates": r(w.plates.column), "header": r(w.header), "minimap": r(w.minimap),
      ]
      if let steps = w.steps { json["steps"] = r(steps) }
      if let floor = pitch.stillFloor {
        // the raise and punishment bar's top and the scene's lowest working point
        json["bar"] = r(WideLayout.bar(height: floor - s.bottom - WideLayout.barLift, size: bounds.size, safe: s))
        json["lowest"] = pitch.stillLowestY(in: bounds.size).map { ($0 * 10).rounded() / 10 }
      }
      guard let data = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]),
        let text = String(data: data, encoding: .utf8), text != lastReviewLayout
      else { return }
      lastReviewLayout = text
      try? data.write(to: URL.temporaryDirectory.appending(path: "review-layout.json"), options: .atomic)
    }
  #endif

  /// The watcher's wide view follows the screen: on while this board watches a match
  /// (the engine frames the whole pitch inside the safe area), off for a player.
  /// On a wide screen while the rail is drawn, the frame is fitted in the room beside it
  /// (the web's railFit), so nothing aimed at or picked sits under the rail.
  private func syncRail() {
    guard !model.underCard else { return }
    let room =
      WideLayout.isWide(bounds.size) && lookBand != nil
      ? MatchLook.fitRoom(size: bounds.size, safe: insets, side: model.meter.side) : nil
    if pitch.railRoom != room { pitch.railRoom = room }
  }

  private func syncWide() {
    guard !bounds.isEmpty, !model.underCard else { return }
    let was = pitch.wideOn
    do {
      if pitch.watching && model.watchWide && model.screen == .match {
        try pitch.watchWide(size: bounds.size, safe: insets)
      } else if pitch.wideOn {
        try pitch.endWide()
      }
    } catch {
      model.error = error.localizedDescription
      model.reportError(error)
    }
    // the player's own side's view (engine 1.4.0): off for a watcher and in practice
    pitch.sideView(size: bounds.size, safe: insets)
    // a second finger: the free camera's pinch, or the stance walked by two fingers
    isMultipleTouchEnabled = true
    if !pitch.freeOn { freeTouches = [] }
    if was != pitch.wideOn { DispatchQueue.main.async { [weak self] in self?.model.refresh() } }
  }

  /// The free camera takes the pitch's touches: watching in the wide view, nothing
  /// over the pitch (the hand-off or winner card).
  private var freeWanted: Bool {
    pitch.freeOn && model.screen == .match && pitch.handoff == nil && pitch.need?.winner == nil
  }

  override func draw(_ rect: CGRect) {
    guard let ctx = UIGraphicsGetCurrentContext() else { return }
    syncWide()
    syncRail()
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      let start = CACurrentMediaTime()
      defer { if reviewMode == "timing" { timing.draw(start) } }
    #endif
    let backdrop = model.screen == .home || model.screen == .options
    // the screen's scene (GameModel.shownScene): its look, and its effects for
    // the throws it shows, calmed by Reduce Motion
    let look = model.shownScene
    // Black & White is one bit: the backing (at most 2x) is scaled up to a 3x screen
    // pixel for pixel, never blended into greys
    let filter: CALayerContentsFilter = SceneID.shown(look) == "bw" ? .nearest : .linear
    if layer.magnificationFilter != filter {
      layer.magnificationFilter = filter
      setNeedsLayout()  // the backing's scale too (fitBacking)
    }
    let reduced = UIAccessibility.isReduceMotionEnabled
    pitch.useLook(look, reduced: reduced)
    let shownCamera = pitch.shownCamera
    // nobody throws while a pitch's lobby stands over the ground (the web's `covered`)
    // nor under a match's menu, which clears the aim too
    let shownScene = model.underCard || model.screen == .pitch && model.online?.stage == .lobby
      ? pitch.scene.scenery
      : pitch.aimed(pitch.scene, device: model.timedThrowLevel, swinging: input.running)
    let now = CACurrentMediaTime()
    king.shaken(ctx, size: bounds.size, now: now, reduced: reduced || backdrop) {
      PitchRenderer.draw(
        in: ctx, size: bounds.size,
        // the set-up card after a game keeps the picture its end card stood over
        camera: backdrop && !(model.screen == .options && pitch.need?.winner != nil) ? pitch.camera : shownCamera,
        // behind the options card the pitch is dressed as a match in the chosen scene
        // would be (its ground and set)
        scene: backdrop
          ? (model.screen == .options
            ? pitch.scene.scenery.dressed(look)
            : pitch.scene.scenery)
          : shownScene, look: look,
        effects: backdrop ? nil : pitch.effects, time: pitch.lookTime, reduced: reduced,
        neighbours: backdrop ? nil : model.neighbours.drawn(turned: pitch.scene.neighboursTurned),
        scenery: true)
    }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if matchReview == "neighbourstiming" { neighbourTiming.frame(board: self, look: look, reduced: reduced) }
      if reviewMode != nil || matchReview != nil { writeReviewLayout() }
      if let mode = reviewMode, matchReview == nil, reviewReady, !signalled, model.error == nil,
        ReviewOrientation.settled(bounds.size)
      {
        signalled = true
        try? Data(mode.utf8).write(
          to: URL.temporaryDirectory.appending(path: "review-ready"), options: .atomic)
      }
      if let mode = matchReview, !signalled, model.error == nil, ReviewOrientation.settled(bounds.size) {
        let ready =
          switch mode {
          // the match behind home signals its own picture (HomeBackdropView)
          case "home": model.screen == .home
          case "options": model.screen == .options
          case "settings", "matchsettings": model.screen == .settings
          case "practicemenu": model.screen == .practiceMenu
          case "practice": model.screen == .practice && pitch.canAim
          case "aim", "nudge", "coach", "coachslow": model.screen == .match && pitch.canAim
          case "drivearc", "drivemeter": reviewReady && pitch.canAim
          case "drivearcopen": reviewReady && pitch.plan
          case "drivecaption": reviewReady && pitch.held == .arc
          case "drivemeterwound": reviewReady && pitch.dial.phase == "winding"
          case "driveflight": reviewReady && pitch.playing
          case "driveverdict", "driveshort": reviewReady && pitch.result != nil
          case "driveshortcoach": reviewReady && pitch.canAim && pitch.coachShort
          case "cpuraise": reviewReady && pitch.raiseWatch == .engine
          case "cpuwatch": reviewReady
          case "cpuraisehand": reviewReady && pitch.need?.kind == "raise"
          case "menu": model.screen == .menu
          case "report", "feedback", "painted": model.screen == .report
          case "verdict": pitch.result != nil
          case "verdictaim": reviewReady && pitch.result != nil && pitch.canAim
          case "plan": pitch.plan
          case "arc": pitch.held == .arc
          case "tilt": pitch.held == .side
          case "stand": pitch.standHeld
          case "raisemany", "raiseauto", "raiserest", "raisedrag", "raiserefused": pitch.need?.kind == "raise"
          case "raisetip": reviewReady && (pitch.need?.kind == "raise" || pitch.raiseShowing)
          case "flight": pitch.playing
          case "handoff": pitch.handoff != nil || pitch.cue != nil
          case "ring": reviewReady && !pitch.ringAges.isEmpty
          case "spin": reviewReady && pitch.spinsFast
          case "raise", "punish": pitch.need?.kind == mode
          case "punishwhy": pitch.need?.kind == "punish" && pitch.placement?.ok == false
          case "computer": reviewReady && pitch.need?.cpu == true
          case "winner", "moment": pitch.need?.winner != nil && model.screen == .match
          case "replay", "replayend": model.replay?.board === pitch
          case "neighbours", "neighbourswide", "neighboursflight": reviewReady && model.neighbours.live
          case "sheet": model.sheet?.done == true && model.screen == .sheet
          default: false
          }
        if ready {
          signalled = true
          try? Data(mode.utf8).write(
            to: URL.temporaryDirectory.appending(path: "review-ready"), options: .atomic)
        }
      }
    #endif
    let hud = PracticeHUD(context: ctx, size: bounds.size)
    // the practice pitch's minimap upright, as the web's (a match draws its own below)
    if model.screen == .practice, !pitch.raiseShowing,
      let map = Self.minimapFrame(model: model, size: bounds.size, safe: insets)
    {
      pitch.scene.drawMap(in: ctx, rect: map, look: look)
    }
    if model.screen == .match, pitch.handoff == nil {
      if pitch.need?.aims == true, !pitch.wideOn, !pitch.raiseShowing,
        let map = Self.minimapFrame(model: model, size: bounds.size, safe: insets)
      {
        // WideLayout.plan's place (or the upright one), still while a control is held
        pitch.scene.drawMap(in: ctx, rect: map, look: look)
      }
      // the other kubbs still lying, any of which may be raised next: a dashed outline
      for l in pitch.lyingShapes(in: bounds.size) { hud.pickOutline(l.shape.outline) }
      for e in pitch.raiseEnds(in: bounds.size) { hud.endLabel(e) }
      if let tilt = pitch.tiltPreview, let circle = pitch.marker(in: bounds.size) {
        hud.leaningBaton(at: circle, tiltDegrees: tilt)
      }
    }
    if let lens, pitch.canAim, !pitch.wideOn, !pitch.playing, !input.running, !backdrop {
      lens.draw(in: ctx, scene: pitch.scene, alpha: min(1, (lensUntil - now) / 0.18))
    }
    // the bursts are on the pitch: they shake with it
    king.shaken(ctx, size: bounds.size, now: now, reduced: reduced || backdrop) {
      for burst in pitch.bursts {
        burst.draw(in: ctx, size: bounds.size, camera: pitch.shownCamera, skin: hud.skin)
      }
    }
    // The tap's held display (its arm 1.2 s, gone at 1.6 s) stays up while the throw
    // flies, as on the web (Codex on PR 143: the flight starts at the tap, so drawn only
    // under the guard below it vanished at once); never over a watched raise or the
    // hand-off. The old ring's alone: a hand's throw never had this meter on screen.
    if pitch.playing, !pitch.throwsHand, model.screen == .practice || model.screen == .match, !pitch.raiseShowing, !pitch.wideOn,
      pitch.handoff == nil, let bar = hudShown()
    {
      let timed = timedDial(linear: true)
      ThrowHud.draw(ctx, bar.g, timed.dial, alpha: bar.alpha, mono: skin.mono)
      hud.hudWords(
        bar.g, timed.dial, lines: [MeterWords.distance(pitch.distance)].compactMap { $0 },
        width: bounds.width, alpha: bar.alpha)
    }
    if pitch.throwsHand, model.screen == .practice || model.screen == .match, !pitch.raiseShowing, !pitch.wideOn, pitch.handoff == nil {
      drawHand(ctx)
    }
    // the meter, its nudge and the THROW button: never over a watched raise
    if model.screen == .practice || model.screen == .match, !pitch.playing, !pitch.raiseShowing, !pitch.wideOn,
      pitch.handoff == nil, pitch.need == nil || pitch.need?.aims == true
    {
      // One display for every throw (the web's 3.1.15): the bar at its home over the
      // THROW button, the player's own while the ring runs, the computer's or another
      // player's swing on the same marks, faded, with WATCH in the thrower's team colour
      // and no distance. The words of what to do are the button's; the bar keeps only the
      // distance beside its knob. The idle hint is a ghost of the one throw on the bar,
      // the button pressed in at each tap.
      let timed = timedDial(linear: true)
      let watching = model.screen == .match && pitch.need?.aims == true && !pitch.canAim
      let distance = watching ? nil : MeterWords.distance(pitch.distance)
      var press = false
      if pitch.throwsHand, let dot = teacher.contact(pitch, in: bounds.size, level: model.timedThrowLevel) {
        ThrowTeacher.draw(in: ctx, at: dot)
      }
      if pitch.dial.timing != nil {
        // the hand is the meter (drawHand)
      } else if watching {
        // the old ring's alone: a hand's throw shows another's turn no meter, as on the web
        if !pitch.throwsHand {
          let team = pitch.need?.side == "B"
          let bar = homeBar
          let d = pitch.dial
          ThrowHud.draw(ctx, bar, d, alpha: ThrowHud.tune.watchAlpha, mono: skin.mono)
          hud.hudWords(
            bar, d, lines: [ThrowHud.watchWords], width: bounds.width, alpha: ThrowHud.tune.watchAlpha,
            fill: skin.mono ? .white : UIColor(team ? skin.teamB : skin.teamA))
        }
      } else if let bar = hudShown() {
        let d = timed.dial
        ThrowHud.draw(ctx, bar.g, d, alpha: bar.alpha, mono: skin.mono)
        hud.hudWords(bar.g, d, lines: [distance].compactMap { $0 }, width: bounds.width, alpha: bar.alpha)
      } else {
        if let t = ghostTime {
          // the idle hint: a ghost of the one throw on the bar at its home, gone at the
          // next press (ThrowGhost.swift; under Reduce Motion one still picture)
          let d = pitch.dial
          let bar = homeBar
          let level = model.timedThrowLevel
          let f = ThrowHud.ghostAt(
            t, d, sweep: TimedThrow.sweep(for: level), descent: TimedThrow.descent(for: level),
            reduced: ghostReduced)
          let alpha = reviewGhost ? 1 : CGFloat(nudgeShow.alpha)
          let button = throwButtonFrame != nil
          ThrowHud.drawGhost(ctx, bar, d, f, alpha: alpha, mono: skin.mono, finger: !button)
          hud.hudWords(
            bar, ThrowHud.ghostDial(d, f), lines: [f.step.words].compactMap { $0 }, width: bounds.width,
            alpha: alpha * CGFloat(f.alpha) * ThrowHud.ghostTune.alpha)
          press = button && !ghostReduced && f.down && f.finger > 0
        }
        // aiming with nothing running: the distance, light, over the THROW button (the
        // web's drawSummonHint; the button says the words)
        if let distance, let b = throwButtonFrame {
          if WideLayout.isWide(bounds.size) {
            // at the pitch's foot, its right, beside the rail (the web's drawSummonHint)
            let w = wideLook
            hud.hudWords(
              distance, at: CGPoint(x: w.pitchX1 - ThrowHud.tune.footIn, y: w.pitchY1 - ThrowHud.tune.footLift),
              right: true, alpha: 0.85)
          } else {
            let right = model.meter.side != .left
            // upright over the tray at the meter's edge (the web's drawSummonHint)
            let x =
              lookBand == nil
              ? (right ? b.maxX : b.minX)
              : (right ? bounds.width - insets.right - ThrowHud.tune.footIn : insets.left + ThrowHud.tune.footIn)
            let y = (lookBand?.minY ?? b.minY) - ThrowHud.tune.footLift
            hud.hudWords(distance, at: CGPoint(x: x, y: y), right: right, alpha: 0.85)
          }
        }
      }
      if let b = throwButtonFrame, let words = buttonWords {
        drawThrowButton(ctx, b, words: words, gold: input.running, pressed: press, look: lookBand != nil)
      } else if watching, lookBand != nil {
        // another's throw: the hint says WATCH, and is no button (the web's hintFor)
        drawThrowButton(ctx, lookHint, words: ThrowHud.watchWords, gold: false, pressed: false, look: true)
      }
    }
  }

  /// The bar at its home over the THROW button, at the meter's side: upright over the
  /// throw tray (MatchLook.dial, the web's linearBox), on its side in the rail
  /// (MatchLook.wide's dial).
  private var homeBar: LinearMeter {
    if !WideLayout.isWide(bounds.size) {
      return LinearMeter(
        box: MatchLook.dial(size: bounds.size, safe: insets, side: model.meter.side, headerBottom: model.headerBottom),
        side: model.meter.side)
    }
    return LinearMeter(box: wideLook.dial, side: model.meter.side)
  }

  /// The throw tray's place at an upright screen's foot, or the rail down a wide screen's
  /// meter edge, while a match or practice shows and no card covers the pitch; nil
  /// otherwise. Neither has a ground of its own since 3.1 (web 3.1.30): the pitch runs on
  /// under them and each control carries its own dark plate (SceneSkin.lookPlate).
  var lookBand: CGRect? {
    // a replay's bar has the foot
    guard model.screen == .practice || model.screen == .match, !bounds.isEmpty, model.replay == nil,
      pitch.handoff == nil, pitch.need?.winner == nil, !pitch.wideOn, !pitch.raiseShowing,
      pitch.need?.kind != "raise", pitch.need?.kind != "punish"
    else { return nil }
    if WideLayout.isWide(bounds.size) { return wideLook.rail }
    return MatchLook.bar(size: bounds.size, safe: insets)
  }

  /// The wide parts of the new look on this screen (MatchLook.wide).
  private var wideLook: MatchLook.Wide { model.wideLook(size: bounds.size, safe: insets) }

  /// The hint's frame: in the throw tray upright, in the rail on its side.
  private var lookHint: CGRect { model.throwButton(size: bounds.size, safe: insets) }

  /// The THROW button's frame while the player's own throw waits or runs (the web's
  /// hintFor: shown while this player may act and aims, nothing playing); nil otherwise.
  var throwButtonFrame: CGRect? {
    guard model.screen == .practice || model.screen == .match, pitch.canAim, pitch.acceptsInput, !pitch.playing,
      !pitch.raiseShowing, !pitch.wideOn, pitch.handoff == nil, pitch.need == nil || pitch.need?.aims == true,
      !bounds.isEmpty
    else { return nil }
    // the hint in the throw tray or the rail is the button (the web's look-hint act)
    return lookHint
  }

  /// The button's words (the web's hintFor): the step now, THROW, POWER or RELEASE; the
  /// last stroke's own words (TOO LATE, TOO EARLY, the timing) while they show; NEXT
  /// BATON or NEXT KUBB while the last throw's flag shows between two of a turn.
  var buttonWords: String? {
    if model.emoteOpen { return gameText("SEND ONE") }
    if let words = input.buttonWords(now: CACurrentMediaTime()) { return words }
    if pitch.dial.timing != nil { return HandWords.selected.button(.throw) }
    if let next = TimedThrow.nextWords(flag: pitch.result?.flag, railN: pitch.railN, projectile: pitch.projectile) {
      return next
    }
    return ThrowHud.summonWords
  }

  /// The throw's hand: over the swing, and for a moment after it lets go, while the throw
  /// is already in the air.
  private func drawHand(_ ctx: CGContext) {
    let now = CACurrentMediaTime()
    let pose = HandPose(pitch.canAim ? input.hand?.frame(at: now) : nil, stop: input.last?.stop, at: input.last?.at ?? 0, now: now)
    let grown = growth.scale(shown: pose != nil, at: now, reduceMotion: UIAccessibility.isReduceMotionEnabled)
    guard let pose else { return }
    let place = HandOverlay.place(size: bounds.size, safe: insets, side: model.meter.side,
                                  over: model.throwButton(size: bounds.size, safe: insets))
    HandOverlay.draw(in: ctx, at: place.grown(grown), pose: pose, piece: pitch.projectile == "kubb" ? .kubb : .baton,
                     words: .selected, mono: skin.mono)
  }

  /// The throw's step now, for the emotes to dim (the web's look-swing): "power" or
  /// "release" while the ring runs, nil otherwise. Written to the model only on a change.
  private func publishStep() {
    let step = input.step
    if model.throwStep != step { model.throwStep = step }
    let cue = teaches
      ? teacher.cue(input, at: CACurrentMediaTime(), level: model.timedThrowLevel, practice: model.screen == .practice) : nil
    if model.throwCue != cue { model.throwCue = cue }
  }

  /// The words teach this player's own throw with the hand, while nothing lies over the
  /// pitch and the king is out of its line (the web's `cue` in game.js).
  private var teaches: Bool {
    pitch.throwsHand && !pitch.kingInLine && throwButtonFrame != nil
  }

  /// The THROW button as the 1.0 design's plain or go button: paper (marigold while POWER
  /// and RELEASE run) with an ink outline and its hard shadow, the words in Londrina.
  /// Pressed: down a point with a light ring (the idle ghost's tap, the web's ghost-press).
  private func drawThrowButton(
    _ ctx: CGContext, _ frame: CGRect, words: String, gold: Bool, pressed: Bool, look: Bool = false
  ) {
    #if targetEnvironment(macCatalyst)
    if overThrow && active {
      ctx.saveGState()
      ctx.setStrokeColor(UIColor.systemBlue.cgColor)
      ctx.setLineWidth(3)
      ctx.addPath(UIBezierPath(roundedRect: frame.insetBy(dx: -4, dy: -4), cornerRadius: frame.height / 2 + 4).cgPath)
      ctx.strokePath()
      ctx.restoreGState()
    }
    #endif
    if look { return drawLookHint(ctx, frame, words: words, gold: gold, pressed: pressed) }
    let radius = frame.height / 2
    let ink = UIColor(skin.ink), face = UIColor(gold ? skin.accent : skin.paper)
    let text = UIColor(gold ? skin.onAccent : skin.ink)
    let shadow: CGFloat = 3
    ctx.saveGState()
    var f = frame
    if pressed {
      f = frame.offsetBy(dx: 0, dy: 1).insetBy(dx: frame.width * 0.015, dy: frame.height * 0.015)
      ctx.setStrokeColor(UIColor(white: 1, alpha: 0.55).cgColor)
      ctx.setLineWidth(5)
      ctx.addPath(UIBezierPath(roundedRect: f.insetBy(dx: -4, dy: -4), cornerRadius: radius + 4).cgPath)
      ctx.strokePath()
    } else {
      ctx.setFillColor(ink.cgColor)
      ctx.addPath(UIBezierPath(roundedRect: f.offsetBy(dx: shadow, dy: shadow), cornerRadius: radius).cgPath)
      ctx.fillPath()
    }
    let path = UIBezierPath(roundedRect: f.insetBy(dx: 1.5, dy: 1.5), cornerRadius: radius - 1.5).cgPath
    ctx.setFillColor(face.cgColor)
    ctx.addPath(path)
    ctx.fillPath()
    ctx.setStrokeColor(ink.cgColor)
    ctx.setLineWidth(3)
    ctx.addPath(path)
    ctx.strokePath()
    var size: CGFloat = 20
    var font = UIFont(name: "LondrinaSolid-Black", size: size) ?? .boldSystemFont(ofSize: size)
    var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: text]
    var w = (words as NSString).size(withAttributes: attrs)
    // longer words ("RIGHT ON TIME", "120 MS LATE") fit the button, never under 14
    while w.width > f.width - 20 && size > 14 {
      size -= 1
      font = UIFont(name: "LondrinaSolid-Black", size: size) ?? .boldSystemFont(ofSize: size)
      attrs[.font] = font
      w = (words as NSString).size(withAttributes: attrs)
    }
    UIGraphicsPushContext(ctx)
    (words as NSString).draw(at: CGPoint(x: f.midX - w.width / 2, y: f.midY - w.height / 2), withAttributes: attrs)
    UIGraphicsPopContext()
    ctx.restoreGState()
  }

  /// The hint in the throw tray (the web's .look-hint): paper, marigold while POWER and
  /// RELEASE run, round 22, a 2 pt ink line in Night, Neon and Black & White (SceneSkin.lookHintEdge),
  /// Londrina 18. Pressed: in a
  /// little, with a light ring (the idle ghost's tap, the web's ghost-press).
  private func drawLookHint(_ ctx: CGContext, _ frame: CGRect, words: String, gold: Bool, pressed: Bool) {
    let mine = pitch.throwsHand && throwButtonFrame != nil
    LookHint.draw(in: ctx, frame, words: words, gold: gold, pressed: pressed, wide: WideLayout.isWide(bounds.size), skin: skin,
                  baton: mine && !input.running, stripes: mine && input.step == "power", keyed: throwButtonFrame != nil)
  }

  #if targetEnvironment(macCatalyst)
    private var hover: UIHoverGestureRecognizer?
    private var overThrow = false
    private func addInteractionIfNeeded() {
      guard hover == nil else { return }
      let recognizer = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
      addGestureRecognizer(recognizer)
      hover = recognizer
    }
    @objc private func hovered(_ recognizer: UIHoverGestureRecognizer) {
      let over = active && (recognizer.state == .began || recognizer.state == .changed)
        && throwButtonFrame?.contains(recognizer.location(in: self)) == true
      if over != overThrow { overThrow = over; setNeedsDisplay() }
    }

    func pad(_ action: MacController.Action, at time: TimeInterval) {
      guard active, model.onPitch, model.macUnobstructed, tracking == nil, window?.isKeyWindow == true else { return }
      switch action {
      case .select:
        desktopKey(.keyboardSpacebar, at: time)
      case .trigger:
        if (!pitch.playing && pitch.canAim) || input.running { throwPress(at: time) }
      case .view: desktopKey(.keyboardV, at: time)
      case .next, .previous:
        desktopKey(action == .next ? .keyboardPageDown : .keyboardPageUp, at: time)
      case .move(let axis, let x, let y):
        guard !input.running, !pitch.playing, pitch.acceptsInput else { return }
        switch axis {
        case .aim:
          moveAim(CGVector(dx: x * 5, dy: y * 5))
        case .stand:
          moveStand(x: x, y: y)
        case .plan:
          if y != 0 { InputMarks.shared.arc = y < 0 }
          else if x != 0 { run { try pitch.adjustPlan(arc: InputMarks.shared.arc, step: x) } }
        }
        wake()
      default: break
      }
    }

    private func moveStand(x: Int, y: Int) {
      let step = StandPad.keyStep
      // Screen Y increases down. Ground Y increases toward the other team.
      run { try pitch.standStep(dx: Double(x) * step, dy: -Double(y) * step) }
    }

    private func moveAim(_ delta: CGVector) {
      run {
        if pitch.need?.kind == "punish" { try pitch.nudgePunishment(by: delta) }
        else { try pitch.nudgeAim(by: delta) }
      }
    }
    private var heldKeys = Set<UIKeyboardHIDUsage>()
    override var canBecomeFirstResponder: Bool { active }

    override var keyCommands: [UIKeyCommand]? { active ? KeyTab.commands(#selector(tabbed(_:))) : nil }
    @objc private func tabbed(_ key: UIKeyCommand) {
      InputMarks.shared.use(.keys)
      if !input.running { model.macKey(key.modifierFlags.contains(.shift) ? .reverse : .tab) }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
      var rest = presses
      for press in presses {
        guard let key = press.key,
          key.modifierFlags.intersection([.command, .control, .alternate]).isEmpty else { continue }
        let code = key.keyCode
        InputMarks.shared.use(.keys)
        if !heldKeys.contains(code), !input.running, model.mac.holds, code == .keyboardSpacebar || code == .keyboardReturnOrEnter,
          model.macKey(.select) {
          heldKeys.insert(code)
          rest.remove(press)
        } else if heldKeys.contains(code) || desktopKey(code, at: press.timestamp) {
          if [.keyboardSpacebar, .keyboardReturnOrEnter, .keyboardEscape, .keyboardV].contains(code) {
            heldKeys.insert(code)
          }
          rest.remove(press)
        } else if let action = MacKey(code), model.macKey(action) {
          rest.remove(press)
        }
      }
      if !rest.isEmpty { super.pressesBegan(rest, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
      for press in presses { if let key = press.key { heldKeys.remove(key.keyCode) } }
      super.pressesEnded(presses, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
      heldKeys.removeAll()
      super.pressesCancelled(presses, with: event)
    }

    // Only an unobstructed board takes game keys. Text fields keep normal editing.
    @discardableResult func desktopKey(_ key: UIKeyboardHIDUsage, at time: TimeInterval) -> Bool {
      guard active, window?.isKeyWindow == true, model.onPitch, model.macUnobstructed,
        pitch.need?.winner == nil, tracking == nil else { return false }
      if pitch.handoff != nil {
        guard key == .keyboardReturnOrEnter || key == .keyboardSpacebar else { return false }
        pitch.dismissHandoff()
        model.refresh()
        wake()
        return true
      }
      if key == .keyboardEscape {
        model.macCommand(.menu)
        return true
      }
      if key == .keyboardV, pitch.watching {
        model.watchWide.toggle()
        syncWide()
        wake()
        return true
      }
      if key == .keyboardV {
        pitch.flipWhole()
        wake()
        return true
      }
      if model.replay != nil {
        guard key == .keyboardSpacebar else { return false }
        model.replayRun { try $0.toggle() }
        wake()
        return true
      }
      if key == .keyboardSpacebar || key == .keyboardReturnOrEnter {
        if pitch.raiseShowing {
          run { if let online = model.online { try online.skipRaise() } else { try pitch.skipRaise() } }
        } else if pitch.computerTurn && model.online == nil {
          run { try pitch.skipComputer() }
        } else if pitch.playing {
          run { if let online = model.online { try online.skip() } else { try pitch.skipPlayback() } }
        } else if pitch.acceptsInput && pitch.need?.kind == "punish" {
          run { try pitch.placePunishment() }
        } else if pitch.acceptsInput && pitch.need?.kind == "raise" {
          run { try pitch.raise() }
        } else {
          throwPress(at: time)
        }
        wake()
        return true
      }
      guard !input.running, !pitch.playing, pitch.acceptsInput else { return false }
      switch key {
      case .keyboardLeftArrow, .keyboardRightArrow, .keyboardUpArrow, .keyboardDownArrow:
        let delta = CGVector(dx: key == .keyboardLeftArrow ? -5 : key == .keyboardRightArrow ? 5 : 0,
                             dy: key == .keyboardUpArrow ? -5 : key == .keyboardDownArrow ? 5 : 0)
        moveAim(delta)
      case .keyboardW, .keyboardA, .keyboardS, .keyboardD:
        moveStand(x: key == .keyboardA ? -1 : key == .keyboardD ? 1 : 0,
                  y: key == .keyboardS ? 1 : key == .keyboardW ? -1 : 0)
      case .keyboardR, .keyboardF, .keyboardQ, .keyboardE:
        run { try pitch.adjustPlan(arc: key == .keyboardR || key == .keyboardF,
                                   step: key == .keyboardR || key == .keyboardE ? 1 : -1) }
      case .keyboardPageUp, .keyboardPageDown:
        run { try pitch.stepTarget(key == .keyboardPageUp ? -1 : 1, size: bounds.size) }
      default: return false
      }
      wake()
      return true
    }
  #endif

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    #if targetEnvironment(macCatalyst)
    InputMarks.shared.use(nil)
    model.mac.resetFocus()
    #endif
    // the ring is running: a press anywhere is the POWER or RELEASE tap, before anything
    // else; with nothing running, a press on the THROW button is THROW
    if let t = touches.first {
      if input.running {
        throwPress(at: t.timestamp)
        return
      }
      if tracking == nil, freeTouches.isEmpty, let b = throwButtonFrame, b.insetBy(dx: -6, dy: -6).contains(t.location(in: self)) {
        throwPress(at: t.timestamp)
        return
      }
    }
    // a press on the throw tray's ground that misses its controls does nothing (web
    // 3.1.18): the plates and the emote button are views over it and take their own
    if let band = lookBand, pitch.need == nil || pitch.need?.aims == true, let t = touches.first, tracking == nil,
      band.contains(t.location(in: self))
    {
      return
    }
    if freeWanted {
      for t in touches where freeTouches.count < 2 { freeTouches.append((t, t.location(in: self))) }
      return
    }
    // the bar plays a replay, never the pitch
    if model.replay != nil { return }
    // a second finger while the first is on the pitch: the first press is let go of (a
    // pull not let go throws nothing) and the two walk the stance (the web's twoFingers)
    if let first = tracking, let second = touches.first(where: { $0 !== first }), twoFingers(first, second) {
      return
    }
    if pitch.raiseShowing {
      // a tap during a watched raise: the rest of it at once (AutoRaise.swift)
      // online, through the pitch: the actions waiting behind it go on at once
      run { if let online = model.online { try online.skipRaise() } else { try pitch.skipRaise() } }
      wake()
      return
    }
    guard pitch.acceptsInput, !pitch.playing, tracking == nil, let t = touches.first else { return }
    // the player starts to aim: the last verdict goes (it never stands in the way)
    if pitch.canAim, pitch.result != nil {
      pitch.verdictAway()
      model.refresh()
    }
    if pitch.openPlate != nil {
      // a tap outside the open plate closes it, and does nothing else
      run { try pitch.tapPlate(nil) }
      return
    }
    let p = t.location(in: self)
    startPoint = p
    moved = false
    stepNudge()
    nudge.input()
    if pitch.need?.kind == "raise" {
      gesture = .raise
      // a press on another lying kubb picks it (any order, engine 1.4.0); then, as on the
      // picked one, a drag tips it up
      pickedOnPress = false
      if let picked = try? pitch.pickLying(at: p, size: bounds.size) {
        pickedOnPress = true
        raiseShape = picked
        setNeedsDisplay()
      } else {
        let g = pitch.raiseGeometry(in: bounds.size)
        raiseShape = RaiseTouch.on(g, p) ? g : nil
      }
    } else if pitch.need?.kind == "punish" {
      gesture = .punishment
      run { try pitch.movePunishment(to: p, size: bounds.size) }
    } else if !pitch.canAim {
      return
    } else {
      // The thrower's mark drags the stance; every other press on the pitch aims (web
      // 3.1.15: the THROW button starts the throw, no pull down): a tap puts the circle
      // there, a drag anywhere moves it from where it is (AimDrag).
      let size = bounds.size
      switch meter.start(
        p, in: size, ring: pitch.targetRing(in: size), stance: pitch.stancePoint(in: size),
        aimable: pitch.tapCouldAim(p, size: size))
      {
      case .stance:
        gesture = .stance
      case .meter, .aim:
        gesture = .aim
        lastAimPoint = p
        lastAimTime = t.timestamp
        lens = nil
      }
    }
    tracking = t
    // both fingers landed in one event (Codex on PR 143): the pair walks the stance at
    // once, as when the second comes later
    if let second = touches.first(where: { $0 !== t }) { twoFingers(t, second) }
  }
  /// The fingers on the free camera moved: one turns round the pitch and raises or
  /// lowers the eye; two pinch closer or farther, twist to turn, and slide the ground.
  private func moveFree(_ touches: Set<UITouch>) {
    guard freeWanted else {
      freeTouches = []
      return
    }
    for i in freeTouches.indices where touches.contains(freeTouches[i].touch) {
      let from = freeTouches[i].at, to = freeTouches[i].touch.location(in: self)
      if freeTouches.count == 1 {
        pitch.moveFree { $0.oneFinger(dx: Double(to.x - from.x), dy: Double(to.y - from.y)) }
      } else {
        let other = freeTouches[1 - i].at
        pitch.moveFree { $0.twoFingers(from: from, to: to, other: other) }
      }
      freeTouches[i].at = to
    }
    model.refresh()
    setNeedsDisplay()
  }

  /// The THROW button, or a tap anywhere while the ring runs, at the touch's own `time`
  /// (the web's throwButton): THROW starts the ring down on its own, then POWER sets the
  /// backswing, then RELEASE throws. THROW closes an open plate first, and holds a meter
  /// contact until the release throws or the throw is let down.
  func throwPress(at time: TimeInterval) {
    if input.running {
      #if targetEnvironment(macCatalyst)
      let time = time - model.mac.correction
      #endif
      switch input.tap(at: time, dial: pitch.dial, now: CACurrentMediaTime()) {
      case .thrown(let back, let stop, let contact):
        release(back: back, stop: stop, contact: contact)
      case .letDown(let contact):
        if pitch.dial.timing != nil { model.count(.handLetDown) }
        letGo(contact)
        wake()
      case .swing, nil:
        wake()
      }
      publishStep()
      return
    }
    guard pitch.acceptsInput, pitch.canAim, !pitch.playing, pitch.held == nil, tracking == nil, gesture == nil,
      input.mayStart(now: CACurrentMediaTime())
    else { return }
    if pitch.result != nil {
      pitch.verdictAway()
      model.refresh()
    }
    if pitch.openPlate != nil { run { try pitch.tapPlate(nil) } }
    stepNudge()
    nudge.input()
    guard let contact = pitch.beginMeterInput() else { return }
    input.start(at: time, level: model.timedThrowLevel, contact: contact, dial: pitch.dial, guided: TimedThrowInput.tested)
    teacher.began(pitch)
    nudge.meterPressed()
    publishStep()
    wake()
  }

  /// A trackpad's two-finger scroll, a mouse's tilt wheel or shift and the wheel (the Mac,
  /// and an iPad with a trackpad or mouse): a sideways scroll walks the stance along the
  /// line, the view's width the whole line, in the web's direction (game.js `wheel`: a
  /// scroll to the right steps right). Scrolls only, never a touch.
  /// While looking round a watched pitch the wheel, and a trackpad's pinch, go closer or
  /// farther instead (the web's `freeCam.wheel`).
  private var scroll: UIPanGestureRecognizer?, scrollAt = CGPoint.zero
  private func addScrollIfNeeded() {
    guard scroll == nil else { return }
    let recognizer = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:)))
    recognizer.allowedScrollTypesMask = .all
    recognizer.allowedTouchTypes = []
    addGestureRecognizer(recognizer)
    scroll = recognizer
    let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
    pinch.allowedTouchTypes = []
    addGestureRecognizer(pinch)
  }
  @objc private func pinched(_ recognizer: UIPinchGestureRecognizer) {
    guard recognizer.state == .changed, freeWanted, recognizer.scale > 0 else { return }
    lookCloser(1 / Double(recognizer.scale))
    recognizer.scale = 1
  }
  private func lookCloser(_ factor: Double) {
    pitch.moveFree { $0.zoomBy(factor) }
    model.refresh()
    setNeedsDisplay()
  }
  @objc private func scrolled(_ recognizer: UIPanGestureRecognizer) {
    let t = recognizer.translation(in: self)
    switch recognizer.state {
    case .began, .changed:
      if recognizer.state == .began { scrollAt = .zero }
      var dx = t.x - scrollAt.x, dy = t.y - scrollAt.y
      scrollAt = t
      if freeWanted {
        if dy != 0 { lookCloser(FreeCam.wheel(dy)) }
        return
      }
      // shift and the wheel scroll sideways (the Mac's own rule, kept where a wheel's
      // event arrives still upright)
      if recognizer.modifierFlags.contains(.shift), abs(dy) > abs(dx) { (dx, dy) = (dy, 0) }
      guard let step = StandPad.scrollStep(dx: dx, dy: dy, width: bounds.width, span: pitch.standSpan),
        active, standWanted, gesture == nil, !input.running
      else { return }
      nudge.input()
      run { try pitch.standStep(dx: step, dy: 0) }
      wake()
    default:
      scrollAt = .zero
    }
  }

  /// May two fingers walk the stance now? (The web's standWanted.)
  private var standWanted: Bool {
    pitch.canAim && pitch.acceptsInput && !pitch.playing && pitch.openPlate == nil && pitch.need?.kind != "raise"
      && pitch.need?.kind != "punish" && !freeWanted
  }

  /// A second finger down while `first` is on the pitch: the first press is let go of and
  /// the two walk the stance. False where the first press is something else (a drag of
  /// the stance, a raise) or STAND is not wanted.
  @discardableResult private func twoFingers(_ first: UITouch, _ second: UITouch) -> Bool {
    guard standWanted, gesture == .aim else { return false }
    if gesture == .aim, moved { run { try pitch.settleAim() } }
    lens = nil
    dropTimed()
    input.forget()
    gesture = .two
    twoAt = [
      ObjectIdentifier(first): first.location(in: self), ObjectIdentifier(second): second.location(in: self),
    ]
    nudge.input()
    wake()
    return true
  }

  /// The two fingers moved: the middle of the two moves by half of one finger's move,
  /// the view's width the whole line, its height the ground from the farthest back to
  /// the farthest forward, up stepping forward (the web's twoMove and standBy).
  private func twoMove(_ touches: Set<UITouch>) {
    for t in touches {
      let id = ObjectIdentifier(t)
      guard let last = twoAt[id] else { continue }
      let p = t.location(in: self)
      twoAt[id] = p
      let dx = (p.x - last.x) / 2, dy = (p.y - last.y) / 2
      guard dx != 0 || dy != 0, standWanted else { continue }
      let span = pitch.standSpan
      run {
        try pitch.standStep(
          dx: Double(dx / max(1, bounds.width)) * (span.x1 - span.x0),
          dy: Double(-dy / max(1, bounds.height)) * (span.yFront - span.yBack))
      }
    }
  }

  /// RELEASE on the sweep (TimedThrowInput judged it on the touch's own time): thrown at
  /// that arm while the pitch still takes it on this contact, else let down.
  private func release(back: Double, stop: Double, contact: UInt64) {
    guard pitch.acceptsInput, !pitch.playing, pitch.isMeterContact(contact) else {
      letGo(contact)
      wake()
      return
    }
    run {
      let thrown: Bool
      let byHand = pitch.dial.timing != nil
      if byHand {
        let hand = HandThrow.Hand(back: back, stop: stop)
        thrown = try model.online?.applyHand(hand, contact: contact) ?? pitch.applyHand(hand, contact: contact)
      } else {
        thrown = try model.online?.applyTimedThrow(back: back, stop: stop, contact: contact)
          ?? pitch.applyTimedThrow(back: back, stop: stop, contact: contact)
      }
      nudge.pressEnded(thrown: thrown)
      if thrown { model.batonsThrown += 1 }
      // the 3.x throw's count: one with the hand does not add to it (the web's game.js), and
      // Home reads it as a player from before 4.0
      if thrown, !byHand { UserDefaults.standard.set(nudge.thrown, forKey: "pitch.throwsMade") }
    }
    meterChanged = true
    wake()
  }

  /// Where the ghost is in its loop while the idle hint shows (or a review freezes it).
  private var ghostTime: Double? {
    if reviewGhost { return reviewNudgeAt }
    return nudgeShow.show && nudgeShow.alpha > 0 ? nudgeShow.t : nil
  }
  private var ghostReduced: Bool {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if reviewGhost, ProcessInfo.processInfo.environment["NUDGE_STILL"] != nil { return true }
    #endif
    return UIAccessibility.isReduceMotionEnabled
  }
  private var reviewGhost: Bool { reviewNudgeAt != nil }
  private var reviewNudgeAt: Double? {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      return reviewNudge
    #else
      return nil
    #endif
  }

  /// The heads-up display's bar at its home and its alpha: while the ring runs (or a
  /// review still holds it), and while the tap's arm is held and fading.
  private func hudShown() -> (g: LinearMeter, alpha: CGFloat)? {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if reviewHeld { return (homeBar, 1) }
    #endif
    return input.hudAlpha(now: CACurrentMediaTime()).map { (homeBar, $0) }
  }

  /// The dial and prompt the meter draws: from the running ring while it runs, the
  /// last tap's arm and words a moment after it, else the engine's (the web's timedDial).
  private func timedDial(linear: Bool) -> (dial: DialState, prompt: String?) {
    var now = CACurrentMediaTime()
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let t = reviewNow { now = t }
    #endif
    let (shown, words) = input.dial(pitch.dial, now: now)
    if input.running { return (shown, words) }
    return (shown, words ?? timedWords(pitch.dial.prompt, linear: linear))
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    if !freeTouches.isEmpty {
      moveFree(touches)
      return
    }
    guard pitch.acceptsInput else {
      cancel()
      return
    }
    if gesture == .two {
      twoMove(touches)
      return
    }
    guard let t = tracking, touches.contains(t) else { return }
    let p = t.location(in: self)
    let slop = gesture == .aim ? AimDrag.slop : MeterLayout.tapSlop
    let crossed = !moved && hypot(p.x - startPoint.x, p.y - startPoint.y) > slop
    moved = moved || crossed
    switch gesture {
    case .aim:
      guard moved, p != lastAimPoint else { break }
      let dt = max(0.001, t.timestamp - lastAimTime)
      var d = CGVector(dx: p.x - lastAimPoint.x, dy: p.y - lastAimPoint.y)
      lastAimPoint = p
      lastAimTime = t.timestamp
      if pitch.throwsKubb {
        if !crossed { run { try pitch.nudgeAim(by: d) } }
        break
      }
      let travel = hypot(d.dx, d.dy)
      if crossed {
        lens = AimLens(camera: pitch.shownCamera)
        let amount = max(0, 1 - AimDrag.slop / travel)
        d = CGVector(dx: d.dx * amount, dy: d.dy * amount)
      }
      if var view = lens {
        run { try pitch.nudgeAim(by: d, speed: travel / dt, lens: view) }
        if let marker = pitch.marker(in: bounds.size) {
          let area: CGRect
          if WideLayout.isWide(bounds.size) {
            let w = wideLook
            area = CGRect(x: w.pitchX0, y: 0, width: w.pitchX1 - w.pitchX0, height: w.pitchY1)
          } else {
            area = CGRect(x: 0, y: 0, width: bounds.width, height: lookBand?.minY ?? bounds.height)
          }
          view.place(size: bounds.size, marker: marker, finger: p, pitch: area)
          lens = view
          lensUntil = .infinity
          setNeedsDisplay()
        }
      }
    case .stance: run { try pitch.stance(at: p, size: bounds.size) }
    case .punishment: run { try pitch.movePunishment(to: p, size: bounds.size) }
    case .raise where moved:
      if let g = raiseShape { run { try pitch.raiseDrag(g, from: startPoint, to: p) } }
    case .two, .raise, nil: break
    }
  }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    if !freeTouches.isEmpty {
      freeTouches.removeAll { touches.contains($0.touch) }
      return
    }
    guard pitch.acceptsInput else {
      cancel()
      return
    }
    if gesture == .two {
      // either finger lifted ends the stance's walk
      if touches.contains(where: { twoAt[ObjectIdentifier($0)] != nil }) {
        twoAt = [:]
        tracking = nil
        gesture = nil
      }
      return
    }
    guard let t = tracking, touches.contains(t) else { return }
    // the finger was down until now: a sleeping link saw none of it, and the
    // step after the lift would count the whole press as time stuck
    stepNudge()
    switch gesture {
    case .aim:
      if moved {
        run { try pitch.settleAim() }
        lensUntil = CACurrentMediaTime() + 0.35
        wake()
      } else {
        #if targetEnvironment(macCatalyst)
          if t.type == .indirectPointer {
            tracking = nil
            gesture = nil
            throwPress(at: t.timestamp)
            return
          }
        #endif
        run { try pitch.tapAim(at: t.location(in: self), size: bounds.size) }
      }
    case .raise:
      // a tap: the end it means; a drag: past half way it stands, short of that nothing
      if !moved {
        let p = t.location(in: self)
        if !pickedOnPress, let i = pitch.raisePick(at: p, size: bounds.size) { run { try pitch.raiseTap(i) } }
      } else {
        run { try pitch.raiseLetGo() }
      }
      raiseShape = nil
      wake()
    case .stance, .punishment, .two, nil: break
    }
    tracking = nil
    gesture = nil
  }
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    if !freeTouches.isEmpty {
      freeTouches.removeAll { touches.contains($0.touch) }
      return
    }
    if gesture == .two {
      if touches.contains(where: { twoAt[ObjectIdentifier($0)] != nil }) { cancel() }
      return
    }
    guard let t = tracking, touches.contains(t) else { return }
    stepNudge()
    cancel()
    wake()
  }

  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    /// Review stills use the actual pitch, dial input, clock and drawing layers.
    private func prepareReview(_ mode: String) throws {
      guard ["aim", "flight", "rest", "timing", "wind", "beside", "marks", "nudge", "power", "release", "slide"].contains(mode)
      else { return }
      let dt = 1.0 / 60
      // Snap the circle one kubb to the right of its initial target (REVIEW_DEFAULT_AIM: the
      // aim the engine offers, swung as it is: the king warning's pictures)
      if ProcessInfo.processInfo.environment["REVIEW_DEFAULT_AIM"] == nil, let m = pitch.marker(in: bounds.size) {
        try pitch.target(
          CGPoint(x: m.x + bounds.width * 0.22, y: m.y), size: bounds.size, snap: true)
      }
      if mode == "aim" { return }
      if mode == "slide" {
        // a slide on the closed ARC plate, held part way: the plate opened by it, its
        // slider moved from where it was (TrayView's slideGesture)
        try pitch.tapPlate(.arc)
        let f0 = pitch.arcPlace
        pitch.slide(.arc, to: f0, phase: .down)
        pitch.slide(.arc, to: min(1, f0 + 0.25), phase: .move)
        for _ in 0..<30 { try pitch.tick(dt) }
        return
      }
      if mode == "power" || mode == "release" {
        // THROW pressed, the ring frozen in the stripes (power), or the swing frozen half
        // way to the solid mark after the POWER tap (release)
        let back = ((pitch.dial.powerHi ?? 100) + (pitch.dial.powerLo ?? 80)) / 2
        let t0 = CACurrentMediaTime()
        throwPress(at: t0)
        let at = t0 + TimedThrow.descentAt(back: back, descent: TimedThrow.descent(for: model.timedThrowLevel))
        reviewNow = at - 0.08
        if mode == "release" {
          throwPress(at: at)
          reviewNow = at + 0.5 * back / TimedThrow.sweep(for: model.timedThrowLevel)
        }
        return
      }
      if mode == "nudge" {
        // the nudge frozen at NUDGE_AT s into its loop (NUDGE_STILL: reduced motion)
        reviewNudge = Double(ProcessInfo.processInfo.environment["NUDGE_AT"] ?? "") ?? 1.0
        return
      }
      let back = ((pitch.dial.powerHi ?? 100) + (pitch.dial.powerLo ?? 80)) / 2
      let stop = ((pitch.dial.releaseHi ?? 48) + (pitch.dial.releaseLo ?? 32)) / 2
      func arm(_ angle: Double) throws {
        let a = angle * .pi / 180
        pitch.sample(CGPoint(x: sin(a), y: cos(a)))
        try pitch.tick(dt)
      }
      try arm(0)
      var a = -5.0
      try arm(a)
      while a > -back {
        a = max(-back, a - 400 * dt)
        try arm(a)
      }
      if mode == "wind" || mode == "beside" {
        // Held at the back of the swing: the meter mid-throw, the finger still down
        // (beside: the same since the clock's spoke went with its drag).
        reviewHeld = true
        return
      }
      while a < stop {
        a = min(stop, a + 2400 * dt)
        try arm(a)
      }
      pitch.sample(nil)
      try pitch.tick(dt)
      guard pitch.playing else { throw ReviewError.noRelease }
      if mode == "timing" { return }
      if mode == "flight" {
        for _ in 0..<22 { try pitch.tick(dt) }
      } else {
        for _ in 0..<2000 where pitch.result == nil { try pitch.tick(dt) }
        guard pitch.result != nil else { throw ReviewError.noRest }
        // The next aim, with the last throw's marks on the meter.
        if mode == "marks" { for _ in 0..<2000 where pitch.playing { try pitch.tick(dt) } }
      }
    }
    private enum ReviewError: Error { case noRelease, noRest }

    /// A swing on the dial as a player makes it: back to `back` (nil: the power band's
    /// middle), a fast flick to the release band's middle, the finger lifted.
    private func reviewSwing(back: Double?) throws {
      let dt = 1.0 / 60
      let back = back ?? ((pitch.dial.powerHi ?? 100) + (pitch.dial.powerLo ?? 80)) / 2
      let stop = ((pitch.dial.releaseHi ?? 48) + (pitch.dial.releaseLo ?? 32)) / 2
      func arm(_ angle: Double) throws {
        let a = angle * .pi / 180
        pitch.sample(CGPoint(x: sin(a), y: cos(a)))
        try pitch.tick(dt)
      }
      try arm(0)
      var a = -5.0
      try arm(a)
      while a > -back {
        a = max(-back, a - 400 * dt)
        try arm(a)
      }
      while a < stop {
        a = min(stop, a + 2400 * dt)
        try arm(a)
      }
      pitch.sample(nil)
      try pitch.tick(dt)
    }

    /// Engine 0.16's drive (the advantage fixture): the thrower DRIVE_AT m short of the
    /// nearest field kubb (8: a far base kubb), ARC at its floor with DRIVE_FLOOR=1, then
    /// the shot's own step: the ARC plate open (the side view), a finger on its drive part
    /// (the caption), the meter wound to the band, a drive in flight (FLIGHT_FRAMES in),
    /// at rest with its verdict, one short of the band (SHORT) and the aim after it (the
    /// coach's lead).
    private func prepareDrive(_ mode: String) throws {
      let env = ProcessInfo.processInfo.environment
      let dt = 1.0 / 60
      try pitch.reviewStand(short: Double(env["DRIVE_AT"] ?? "") ?? 1.5)
      if env["DRIVE_FLOOR"] == "1" {
        pitch.slide(.arc, to: 0, phase: .up)
        for _ in 0..<90 { try pitch.tick(dt) }
      }
      switch mode {
      case "drivearcopen":
        try pitch.tapPlate(.arc)
        for _ in 0..<90 { try pitch.tick(dt) }
      case "drivecaption":
        try pitch.tapPlate(.arc)
        pitch.slide(.arc, to: pitch.driveFraction * 0.4, phase: .down)
        for _ in 0..<90 { try pitch.tick(dt) }
      case "drivemeterwound":
        let back = ((pitch.dial.powerHi ?? 100) + (pitch.dial.powerLo ?? 80)) / 2
        var a = 0.0
        while a > -back {
          a = max(-back, a - 400 * dt)
          let r = a * .pi / 180
          pitch.sample(CGPoint(x: sin(r), y: cos(r)))
          try pitch.tick(dt)
        }
        reviewHeld = true
      case "driveflight":
        try reviewSwing(back: nil)
        let n = Int(env["FLIGHT_FRAMES"] ?? "") ?? 8
        for _ in 0..<n where pitch.playing { try pitch.tick(dt) }
      case "driveverdict", "driveshort", "driveshortcoach":
        try reviewSwing(back: mode == "driveverdict" ? nil : (pitch.dial.powerLo ?? 100) - 30)
        for _ in 0..<2000 where pitch.result == nil { try pitch.tick(dt) }
        if mode == "driveshortcoach" {
          for _ in 0..<2000 where !pitch.canAim { try pitch.tick(dt) }
          pitch.verdictAway()
        }
      default: break
      }
    }
  #endif
}

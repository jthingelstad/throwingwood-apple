import KubbEngine
import KubbRenderer
import RealityKit
import SwiftUI

/// Life size: the pitch in true metres on the room's floor, the thrower's spot at the
/// person's feet, the wood waiting by their hand.
struct LifeSizeView: View {
  @Bindable var game: Game
  let switchPlace: () -> Void
  let goHome: () -> Void
  @State private var rig = LifeRig()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @GestureState private var pinching = false
  @Environment(\.scenePhase) private var phase

  var body: some View {
    RealityView { content, attachments in
      content.add(rig.place)
      rig.place.addChild(rig.stage.root)
      rig.stage.root.addChild(rig.scenery.root)
      rig.place.components.set(OpacityComponent(opacity: 0))
      content.add(rig.wood)
      rig.panel = attachments.entity(for: "panel")
      if let p = rig.panel { content.add(p) }
      for i in 0..<2 {
        if let e = attachments.entity(for: "end-\(i)") {
          e.components.set(BillboardComponent())
          rig.stage.root.addChild(e)
          rig.ends.append(e)
        }
      }
      if let e = attachments.entity(for: "place") {
        e.components.set(BillboardComponent())
        rig.stage.root.addChild(e)
        rig.placeButton = e
      }
      if let e = attachments.entity(for: "coach") {
        e.components.set(BillboardComponent())
        content.add(e)
        rig.coach = e
      }
      if let e = attachments.entity(for: "hud") {
        e.components.set(BillboardComponent())
        content.add(e)
        rig.hud = e
      }
    } update: { _, _ in
      let _ = game.revision
      rig.placeAttachments(game)
    } attachments: {
      Attachment(id: "panel") {
        MatchPanel(game: game, place: .life, switchPlace: switchPlace, goHome: goHome,
                   moveBoard: { rig.movePanelHere() })
      }
      ForEach(0..<2, id: \.self) { i in
        Attachment(id: "end-\(i)") { RaiseEndSlot(game: game, index: i) }
      }
      Attachment(id: "place") { PlaceKubbSlot(game: game) }
      Attachment(id: "coach") { CoachChip(game: game) }
      Attachment(id: "hud") { TimedHud(game: game) }
    }
    .gesture(pinchGesture)
    .onChange(of: phase, initial: true) {
      rig.active = phase == .active
      // in the background a computed throw lands and is kept, and nothing stays held
      if phase != .active {
        rig.dropGrip(tracked: true, game: game)
        rig.scenery.close()
        game.background()
      }
    }
    .onChange(of: pinching) {
      // a pinch the system took away (no onEnded, which may come after the state resets):
      // nothing is thrown
      guard !pinching else { return }
      DispatchQueue.main.async {
        guard let was = rig.pinch else { return }
        rig.pinch = nil
        if was == .wood { rig.dropGrip(tracked: false, game: game) }
      }
    }
    .preferredSurroundingsEffect(rig.dims(game) ? .systemDark : nil)
    .task {
      await rig.stage.prepareSound()
      await rig.prepareScenery()
      let clock = ContinuousClock()
      var last = clock.now
      while !Task.isCancelled {
        let now = clock.now
        let d = (now - last).components
        last = now
        let dt = min(0.05, Double(d.seconds) + Double(d.attoseconds) * 1e-18)
        if game.place == .life, rig.active {
          game.onCue = { [weak rig] cue, at in rig?.cue(cue, at: at) }
          game.tick(dt)
        }
        rig.stage.reduceMotion = reduceMotion
        game.session?.reduceMotion = reduceMotion
        rig.frame(game, dt: dt)
        try? await Task.sleep(for: .milliseconds(11))
      }
    }
    .task {
      // the head first, then the hands once their permission is answered; what the swing
      // can see goes to the coach line and the board
      rig.tracker.onAccess = { game.hands = $0 }
      await rig.tracker.run { hand in rig.hand(hand, game: game) }
    }
    .onDisappear {
      rig.tracker.stop()
      rig.scenery.close()
    }
  }

  /// One pinch-and-hold, by what it starts on: while the swing sweeps, anything (the
  /// release); the wood (without hand tracking, the pull); or the ground (look there: the
  /// target).
  private var pinchGesture: some Gesture {
    DragGesture(minimumDistance: 0)
      .targetedToAnyEntity()
      .updating($pinching) { _, state, _ in state = true }
      .onChanged { v in
        if rig.pinch == nil {
          let target = rig.stage.pinchTarget(of: v.entity, releasing: game.releasing)
          rig.pinch = target
          switch target {
          case .release: game.tap(at: Game.uptime(of: v.time))
          case let .piece(id): rig.tapped(piece: id, game: game)
          case .ground: game.aim(at: v.convert(v.startLocation3D, from: .local, to: rig.stage.root))
          case .wood, .other: break
          }
        }
        if rig.pinch == .wood {
          rig.drag(to: v.convert(v.location3D, from: .local, to: rig.place), time: v.time.timeIntervalSinceReferenceDate, game: game)
        }
      }
      .onEnded { v in
        switch rig.pinch {
        case .wood?: rig.dragEnded(at: Game.uptime(of: v.time), game: game)
        default: break
        }
        rig.pinch = nil
      }
  }
}

/// Marks the wood the person takes.
struct WoodComponent: Component {}

@MainActor final class LifeRig {
  let stage = PitchStage(tabletop: false)
  let place = Entity()
  let wood = Entity()
  let tracker = HandTracker()
  /// Camping's pines and the Tournament's live neighbours round the pitch.
  let scenery = SpatialScenery()
  var panel: Entity?
  var ends: [Entity] = []
  var placeButton: Entity?
  /// The scene is in the foreground: only then does the clock run.
  var active = true
  var coach: Entity?
  /// The timed throw's heads-up display, beside the wood.
  var hud: Entity?
  var pinch: SpatialPinchTarget?

  private var anchor = PitchAnchor(yaw: 0, translation: .zero)
  /// The yaw the space opened with: the way the person faced.
  private var entryYaw: Float?
  private var feet = SIMD3<Float>.zero
  private var hip: Float = 0.9
  private var placedFor = ""
  private var fade: (to: PitchAnchor, t: Double)?
  private var opacity: Float = 0
  private var woodKey = ""
  private var restPoint = SIMD3<Float>.zero
  private var waited = 0.0
  private var shownPieces: [SpatialPiece] = []
  private var moving: String?
  private var wasReplay = false
  /// The pitch was placed from the stand-in origin; the first real head pose replaces it.
  private var standIn = false
  private var replace = false

  // the timed throw: the wood taken (by a tracked hand, or the system's drag) and pulled
  private var grip: (origin: SIMD3<Float>, left: Bool, tracked: Bool, pull: SpatialPull)?
  /// Where the wood was let go, while the swing sweeps: it swings on from there.
  private var swingFrom: (origin: SIMD3<Float>, pull: SpatialPull)?
  /// Each tracked hand's fingers: closed (pinching) or open, with a gap between the two so
  /// a hand on the edge does not flicker (closed under 2 cm, open over 4.5 cm).
  private var closed: [Bool: Bool] = [:]

  /// A pull's offset in the frame that faces the throw, from a room-space move.
  private func alongThrow(_ roomDelta: SIMD3<Float>, game: Game) -> SIMD3<Float> {
    simd_quatf(angle: aimYaw(game), axis: [0, 1, 0]).act(anchor.rotation.inverse.act(roomDelta))
  }

  init() {
    wood.components.set(WoodComponent())
    wood.components.set(InputTargetComponent())
    wood.components.set(HoverEffectComponent())
    wood.isEnabled = false
  }

  func dims(_ game: Game) -> Bool {
    guard let look = game.session?.spatialLook, game.kind != nil else { return false }
    return look == "night" || look == "neon"
  }

  // MARK: Placing the pitch

  private var stanceSpot: SIMD3<Float> = [0, 0, 4]

  /// The spot the pitch was last brought to: the wood waits there, even when the engine's
  /// stance slides along the baseline as the target changes.
  private var anchoredSpot: SIMD3<Float> = [0, 0, 4]

  /// The anchor that puts the thrower's spot at the person's feet, facing as they first faced.
  private func baseAnchor() -> PitchAnchor {
    PitchAnchor.placing(stanceSpot, at: feet, yaw: entryYaw ?? 0)
  }

  /// Where a replay's viewpoint stands the person.
  private func replayAnchor(_ r: Replay) -> PitchAnchor? {
    guard let ends = r.ends, let base = entryYaw else { return nil }
    let d = ends.to - ends.from
    let flat = SIMD3<Float>(d.x, 0, d.z)
    guard simd_length(flat) > 0.2 else { return nil }
    let dir = simd_normalize(flat)
    let spot: SIMD3<Float>, look: SIMD3<Float>
    switch r.viewpoint {
    case .line:
      spot = ends.from - dir * 0.6
      look = dir
    case .target:
      let side = SIMD3<Float>(-dir.z, 0, dir.x)
      spot = ends.to + side * 1.8
      look = simd_normalize(ends.to - spot)
    }
    let angle = atan2(look.x, -look.z)
    return PitchAnchor.placing([spot.x, 0, spot.z], at: feet, yaw: base + angle, behind: 0)
  }

  private func moveTo(_ a: PitchAnchor) {
    guard a != anchor || opacity < 1 else { return }
    if fade == nil { fade = (a, 0) } else { fade?.to = a }
  }

  // MARK: Each frame

  func frame(_ game: Game, dt: Double) {
    if let head = tracker.head() {
      feet = [head.position.x, 0, head.position.z]
      hip = max(0.7, min(1.05, head.position.y * 0.56))
      if entryYaw == nil || standIn {
        // the first real pose: the pitch is placed from it, replacing any stand-in
        entryYaw = PitchAnchor.yaw(facing: head.forward)
        if standIn { standIn = false; placedFor = ""; replace = true }
      }
    } else {
      waited += dt
      // no head pose: the floor's origin facing -z stands in, at once where there is no world
      // tracking (the simulator), and only after a long wait where tracking is starting
      if entryYaw == nil && waited > (HandTracker.noWorldTracking ? 0.4 : 4) {
        entryYaw = 0
        feet = .zero
        standIn = true
      }
    }
    guard entryYaw != nil else { return }
    // where the person should be: at the line for their throw, or a replay's viewpoint
    let s = game.session
    if let spot = s?.spatialStanceSpot, s?.canAim == true { stanceSpot = spot }
    let key = [s?.need?.kind ?? "", String(s?.need?.turn ?? 0), String(s?.need?.setup?.n ?? 0), s?.need?.side ?? "",
               String(format: "%.1f", stanceSpot.z), game.replay.map { "r" + $0.viewpoint.rawValue } ?? "",
               String(game.kind != nil), String(s?.canAim == true)].joined(separator: "|")
    if key != placedFor {
      placedFor = key
      if let r = game.replay {
        if let a = replayAnchor(r) { moveTo(a) }
        wasReplay = true
      } else {
        // the pitch comes to the person for their own throw, never while they watch
        let a = baseAnchor()
        if opacity == 0 || wasReplay || replace
            || (s?.canAim == true && (anchor.yaw != a.yaw || anchor.needsMoving(stance: stanceSpot, feet: feet))) {
          moveTo(a)
          anchoredSpot = stanceSpot
          replace = false
        }
        wasReplay = false
      }
    }
    stepFade(dt)
    // no hand seen for a long while with the swing's throw waiting: say so (`unseen`)
    if game.canThrow, !game.pressing, grip == nil, fade == nil {
      unseenFor += dt
      if unseenFor > HandAccess.unseenAfter { tracker.seen(false) }
    } else {
      unseenFor = 0
    }
    #if DEBUG
    if ProcessInfo.processInfo.environment["VISION_FAKE_SWING"] == "1", !tracker.available { fakeSwing(game) }
    #endif
    // the pitch
    let shown = game.shown()
    shownPieces = shown.pieces
    moving = shown.movingId
    if let s {
      stage.update(look: s.spatialLook, surface: s.spatialSurface, set: s.spatialSet, ground: s.spatialGround,
                   shown: shown, inspection: game.inspection, dt: dt)
      // the scenery lives with the match, and stands still while a moment is replayed or held
      if game.kind == nil { scenery.close() }
      else if game.replay == nil, game.inspection == nil, active { scenery.tick(session: s, dt: dt) }
    }
    placeWood(game)
  }

  func prepareScenery() async {
    var takes: [AudioFileResource] = []
    for url in PitchSession.knockSounds {
      if let r = try? await AudioFileResource(contentsOf: url) { takes.append(r) }
    }
    scenery.use(knocks: takes)
  }

  private func stepFade(_ dt: Double) {
    guard var f = fade else { return }
    f.t += dt
    let out = opacity > 0.01 && f.t < 0.25
    if out {
      opacity = max(0, 1 - Float(f.t / 0.25))
    } else {
      if anchor != f.to {
        // a board brought here stays until the person has walked off (the pitch came a way)
        if let held = panelHeld, simd_distance(held, feet) > 0.5 { panelHeld = nil }
        anchor = f.to
        place.transform = Transform(rotation: anchor.rotation, translation: anchor.translation)
        if panelHeld == nil { placePanel() }
        f.t = max(f.t, 0.25)
      }
      opacity = min(1, Float((f.t - 0.25) / 0.35))
    }
    place.components.set(OpacityComponent(opacity: opacity))
    fade = opacity >= 1 && anchor == f.to ? nil : f
  }

  /// The board stands beside the pitch, just outside the sideline nearer the person and
  /// ahead of their line, facing them: never over their own half, where it would
  /// cover the kubbs being raised. "Move board here" puts it in front of them instead until
  /// the pitch next comes to them.
  private func placePanel() {
    guard let panel else { return }
    // the sidelines stand at x ±2.5 m in the pitch frame
    let side: Float = anchoredSpot.x > 0.8 ? 1 : -1
    // 3 m up the pitch: about 45 degrees aside, and nothing on the pitch lies behind it
    let beside = anchor.room([side * (2.5 + 0.6), 0, anchoredSpot.z - 3])
    face(panel, at: [beside.x, 1.2, beside.z], toward: feet + [0, 1.12, 0])
    panel.scale = .init(repeating: 1.8)
  }

  /// The board in front of where the person looks, at a comfortable reach.
  /// Where the person stood when they brought the board in front of them: the pitch's own
  /// moves leave it there until they walk off.
  private var panelHeld: SIMD3<Float>?

  func movePanelHere() {
    guard let panel else { return }
    panelHeld = feet
    let eye: SIMD3<Float>, ahead: SIMD3<Float>
    if let head = tracker.head() {
      eye = head.position
      let flat = SIMD3<Float>(head.forward.x, 0, head.forward.z)
      ahead = simd_length(flat) > 0.1 ? simd_normalize(flat) : simd_quatf(angle: entryYaw ?? 0, axis: [0, 1, 0]).act([0, 0, -1])
    } else {
      eye = feet + [0, 1.5, 0]
      ahead = simd_quatf(angle: entryYaw ?? 0, axis: [0, 1, 0]).act([0, 0, -1])
    }
    face(panel, at: eye + ahead * 1.3 + [0, -0.3, 0], toward: eye)
    panel.scale = .init(repeating: 1.1)
  }

  private func face(_ panel: Entity, at spot: SIMD3<Float>, toward: SIMD3<Float>) {
    panel.position = spot
    let d = toward - spot
    panel.orientation = simd_quatf(angle: atan2(d.x, d.z), axis: [0, 1, 0])
  }

  func placeAttachments(_ game: Game) {
    if panel?.position == .zero { placePanel() }
    let ends = game.session?.spatialRaiseEnds ?? []
    let points = RaiseButtons.apart(ends.map(\.point), minimum: 0.12)
    for (i, e) in self.ends.enumerated() {
      if let k = ends.firstIndex(where: { $0.index == i }) {
        e.isEnabled = true
        e.position = points[k] + [0, 0.2, 0]
        e.scale = .init(repeating: 1.4)
      } else { e.isEnabled = false }
    }
    if let b = placeButton {
      if let p = game.session?.spatialPunishment {
        b.isEnabled = true
        b.position = p.point + [0, 0.35, 0]
        b.scale = .init(repeating: 1.4)
      } else { b.isEnabled = false }
    }
  }

  // MARK: The wood

  private func placeWood(_ game: Game) {
    let show = game.canThrow && fade == nil && opacity >= 1
    wood.isEnabled = show || grip != nil || swingFrom != nil
    guard let s = game.session else { return }
    let key = "\(game.throwsKubb)|\(s.spatialLook)|\(s.spatialSet)"
    if key != woodKey {
      woodKey = key
      wood.children.removeAll()
      let piece = Wood.make(kind: game.throwsKubb ? "kubb" : "baton", team: "A", set: s.spatialSet, look: s.spatialLook)
      piece.components.remove(InputTargetComponent.self)
      wood.addChild(piece)
      wood.components.set(CollisionComponent(shapes: [.generateBox(size: [0.16, 0.34, 0.16])]))
    }
    let side: Float = game.leftHanded ? -1 : 1
    let rest = anchor.room(anchoredSpot + [side * 0.24, 0, -0.08])
    restPoint = [rest.x, hip, rest.z]
    if !game.swinging { swingFrom = nil }
    if let f = swingFrom, let stroke = game.timed {
      // let go: the wood swings on from the hand, forward along the throw as the arm sweeps
      // and rising a little past the bottom, so the eye follows the stroke to the release.
      // `along` points back toward the person; the hand was let go at the pulled arm, so
      // the wood moves by the arm's travel since (Codex on PR 147)
      let arm = stroke.arm(at: Game.now)
      let back = Float(f.pull.distance(forBack: -arm - stroke.back))
      let along = anchor.rotation.act(simd_quatf(angle: -aimYaw(game), axis: [0, 1, 0]).act([0, 0, 1]))
      let rise = Float(f.pull.full) * 0.5 * (1 - cos(Float(min(120, abs(arm))) * .pi / 180))
      wood.position = f.origin + along * back + [0, rise, 0]
    } else if grip == nil {
      wood.position = restPoint
      wood.orientation = anchor.rotation * simd_quatf(angle: game.throwsKubb ? 0 : -0.25 * side, axis: [0, 0, 1])
    }
    wood.isEnabled = show || grip != nil || swingFrom != nil
    // a hand near the wood: it grows a little, to say a pinch will take it
    let near = handNear && grip == nil
    wood.scale = .init(repeating: near ? 1.12 : 1)
    // the coach's line floats ahead of the person, under the heads-up display's words
    coach?.position = anchor.room(anchoredSpot + [side * 0.05, 0, -0.55]) + [0, hip + 0.35, 0]
    coach?.isEnabled = fade == nil && opacity >= 1
    // the heads-up display stands ahead and to the off-hand side, clear of the wood at rest
    // and of its swing down the middle, at
    // chest height, where a glance down from the target finds it; turned to the eyes and
    // leaning back a little, so it reads square whether standing or seated
    if let hud {
      let at = anchor.room(anchoredSpot + [side * -0.21, 0, -0.62]) + [0, hip + 0.36, 0]
      let eye = tracker.head()?.position ?? (feet + [0, hip / 0.56, 0])
      let d = eye - at
      hud.position = at
      hud.orientation = simd_quatf(angle: atan2(d.x, d.z), axis: [0, 1, 0])
        * simd_quatf(angle: atan2(d.y, simd_length(SIMD2(d.x, d.z))) * 0.8, axis: [-1, 0, 0])
      hud.scale = .init(repeating: 0.55)
      hud.isEnabled = fade == nil && opacity >= 1 && game.hud(at: Game.now) != nil
    }
  }

  private var handNear = false
  /// Seconds with the swing's throw waiting and no hand seen.
  private var unseenFor = 0.0

  #if DEBUG
  private var faked = 0.0
  /// The simulator has no hands: with VISION_FAKE_SWING=1 a test feeds the tracked-hand path
  /// (`hand`) one timed throw at the plan, 90 samples a second on the hands' own clock: the
  /// fingers open by the wood, a pinch at it, the pull back to the middle of the power
  /// band, the fingers opening, and a pinch as the sweep crosses the middle of the solid
  /// mark.
  private func fakeSwing(_ game: Game) {
    guard game.canThrow, !game.pressing, grip == nil, !game.releasing, fade == nil, opacity >= 1,
          let planned = game.session?.dial.plannedTimed else { faked = 0; return }
    faked += 1
    guard faked > 30 else { return }
    faked = -600
    let pull = SpatialPull.life
    let back = Float(pull.distance(forBack: planned.back))
    let turn = simd_quatf(angle: -aimYaw(game), axis: [0, 1, 0])
    var t = Game.now
    func at(_ offset: SIMD3<Float>, gap: Float, after: Double = 1.0 / 90) -> HandTracker.Hand {
      t += after
      return .init(left: game.leftHanded, pinch: restPoint + anchor.rotation.act(turn.act(offset)), gap: gap, time: t)
    }
    var hands = [at([0, 0.03, 0], gap: 0.06), at(.zero, gap: 0.01)]
    for i in 1...30 {
      let f = Float(i) / 30, ease = (1 - cos(.pi * f)) / 2
      hands.append(at([0, 0, back * ease], gap: 0.01))
    }
    hands.append(at([0, 0, back], gap: 0.06))
    // the pinch that releases, timed from the opening on the stroke's own sweep
    hands.append(at([0, 0.1, -0.1], gap: 0.01, after: (planned.back + planned.stop) / TimedThrow.sweep(for: ThrowChoice.load(.standard))))
    for h in hands { hand(h, game: game) }
  }
  #endif

  private func aimYaw(_ game: Game) -> Float {
    guard let s = game.session, let m = s.spatialMarker, let t = s.spatialStanceSpot else { return 0 }
    let d = m - t
    return atan2(d.x, -d.z)
  }

  /// A hand's time on the timed throw's clock. ARKit's timestamps are the system's; one
  /// that is not (far from now) is taken as now, so a throw is never judged on two clocks.
  private static func clock(_ time: TimeInterval) -> TimeInterval {
    abs(time - Game.now) < 2 ? time : Game.now
  }

  /// A hand from the tracker. A pinch at the wood takes it and the hand's pull back is the
  /// pull; opening the fingers starts the swing; while it sweeps, a pinch of either hand is
  /// the release, on the hand's own time.
  func hand(_ h: HandTracker.Hand, game: Game) {
    unseenFor = 0
    tracker.seen(true)
    let time = Self.clock(h.time)
    let was = closed[h.left]
    let now = was == true ? h.gap < 0.045 : h.gap < 0.02
    closed[h.left] = now
    // the first sample of a hand only says how it is
    guard let was else { return }
    let pinched = !was && now, opened = was && !now
    if game.swinging {
      if pinched { game.tap(at: time) }
      return
    }
    guard game.canThrow, !game.pressing else {
      if grip?.tracked == true { grip = nil; game.cancelTimed() }
      return
    }
    if let g = grip {
      guard g.tracked, g.left == h.left else { return }
      if opened {
        grip = nil
        game.letGo(at: time)
        if game.swinging { swingFrom = (h.pinch, g.pull) }
        return
      }
      game.trackPull(g.pull, alongThrow(h.pinch - g.origin, game: game))
      wood.position = h.pinch
      return
    }
    let distance = simd_distance(h.pinch, restPoint)
    handNear = distance < 0.3
    guard pinched, distance < 0.3, !game.releasing else { return }
    game.leftHanded = h.left
    if game.beginPull(.life, at: time) { grip = (h.pinch, h.left, true, .life) }
  }

  /// A pinch-and-drag on the wood, where there is no hand tracking (the tracked hand owns
  /// the wood where there is): pulled back or down is the pull. `at` is in the pitch's frame.
  func drag(to at: SIMD3<Float>, time: Double, game: Game) {
    guard game.canThrow, !game.pressing, !tracker.available, !game.swinging else { return }
    if grip == nil {
      guard game.beginPull(.lifeDrag, at: Game.uptime(of: Date(timeIntervalSinceReferenceDate: time))) else { return }
      grip = (at, game.leftHanded, false, .lifeDrag)
    }
    guard let g = grip, !g.tracked else { return }
    game.trackPull(g.pull, simd_quatf(angle: aimYaw(game), axis: [0, 1, 0]).act(at - g.origin))
    wood.position = anchor.room(at)
  }

  /// The wood let go without a throw: a pinch the system took away drops only its own drag
  /// (`tracked` false); leaving the scene drops a tracked hand's too.
  /// The grip let go with nothing thrown: a pull still held is dropped too, or the next
  /// pinch would find the old stroke and take nothing (Codex on PR 147).
  func dropGrip(tracked: Bool, game: Game) {
    guard let g = grip, tracked || !g.tracked else { return }
    grip = nil
    swingFrom = nil
    if game.timed?.phase == .pull { game.cancelTimed() }
  }

  /// The system's drag let go at `time`: the swing starts.
  func dragEnded(at time: TimeInterval, game: Game) {
    guard let g = grip, !g.tracked else { return }
    grip = nil
    game.letGo(at: time)
    if game.swinging { swingFrom = (wood.position, g.pull) }
  }

  func tapped(piece id: String, game: Game) {
    if let i = game.inspection { i.selected = id; game.bump(); return }
    if game.session?.spatialLying.contains(where: { $0.id == id }) == true { game.pickLying(id); return }
    if game.session?.canAim == true, let p = shownPieces.first(where: { $0.id == id }) { game.aim(at: p.position) }
  }

  func cue(_ cue: PitchFeedback, at: SIMD3<Float>?) {
    let point = at ?? moving.flatMap { id in shownPieces.first { $0.id == id }?.position }
    stage.play(cue, at: point)
  }
}

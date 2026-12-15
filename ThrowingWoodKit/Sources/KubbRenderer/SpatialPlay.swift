import Foundation
import KubbEngine
import simd

// What the visionOS app reads from a session and how a hand's stroke becomes the engine's
// throw. Nothing here decides a rule or a throw: the session and the engine do. Plain simd
// (no RealityKit), so the maths runs in the Mac's package tests.

/// The spatial frame, in metres: x across the pitch (Team A's right), y up, z = 4 - pitch y.
/// Team A's baseline is at z = +4 and Team A throws toward -z, as a person in a fresh
/// visionOS space faces -z.
public enum SpatialFrame {
  /// A pitch point (x, y on the ground, z height) in a session frame that may be turned
  /// half round (`PitchScene.neighboursTurned`), as a spatial point.
  public static func point(x: Double, y: Double, z: Double, turned: Bool) -> SIMD3<Float> {
    [Float(turned ? -x : x), Float(z), Float(turned ? y - 4 : 4 - y)]
  }

  /// A spatial point back to Team A's pitch frame (x, y) on the ground.
  public static func pitch(_ p: SIMD3<Float>) -> (x: Double, y: Double) {
    (Double(p.x), 4 - Double(p.z))
  }

  /// An engine orientation (z up, y down the pitch) as a spatial one (y up, -z down the pitch).
  public static func rotation(qw: Double, qx: Double, qy: Double, qz: Double, turned: Bool) -> simd_quatf {
    let turn = simd_quatf(angle: turned ? .pi : 0, axis: [0, 1, 0])
    return turn * simd_quatf(ix: Float(qx), iy: Float(qz), iz: Float(-qy), r: Float(qw))
  }
}

/// A piece's pose exactly as the engine gave it (the session frame, metres and a unit
/// quaternion), for the inspector.
public struct EnginePose: Equatable, Sendable {
  public let x, y, z, qw, qx, qy, qz: Double
  /// The frame the numbers are in: "A", or "B" when the session draws Team B's view.
  public let frame: String
}

public struct SpatialPiece: Equatable, Sendable {
  public let id: String
  /// "kubb", "king", "baton" or "stake".
  public let kind: String
  public let team: String?
  public let position: SIMD3<Float>
  public let rotation: simd_quatf
  /// Standing on an end (its long axis within 30 degrees of up).
  public var upright: Bool { abs(rotation.act([0, 1, 0]).y) > 0.866 }
  public let engine: EnginePose

  public init(id: String, kind: String, team: String?, position: SIMD3<Float>, rotation: simd_quatf, engine: EnginePose) {
    (self.id, self.kind, self.team, self.position, self.rotation, self.engine) = (id, kind, team, position, rotation, engine)
  }
}

/// One of the two ends a lying kubb may be raised on, where it is on the pitch.
public struct SpatialRaiseEnd: Equatable, Sendable {
  public let index, which: Int
  public let point: SIMD3<Float>
  public let ok: Bool
  public let why: String?
}

extension PitchSession {
  nonisolated static func spatial(_ items: [Piece], ground: PitchGround?, turned: Bool) -> [SpatialPiece] {
    items.map { item in
      let x = turned ? -item.x : item.x
      let y = turned ? 8 - item.y : item.y
      let lift = (item.aboveGround ?? (item.kind == "stake")) ? ground?.height(x: x, y: y) ?? 0 : 0
      return SpatialPiece(
        id: item.id, kind: item.kind, team: item.team,
        position: SpatialFrame.point(x: item.x, y: item.y, z: lift + item.z, turned: turned),
        rotation: SpatialFrame.rotation(qw: item.qw, qx: item.qx, qy: item.qy, qz: item.qz, turned: turned),
        engine: EnginePose(
          x: item.x, y: item.y, z: lift + item.z, qw: item.qw, qx: item.qx, qy: item.qy, qz: item.qz,
          frame: turned ? "B" : "A"))
    }
  }

  /// The pitch as it stands now, in the spatial frame. A raise or punishment scene draws
  /// only its group on a phone; here the rest of the pitch stays round it (the engine's
  /// own view), the group's pieces taking the place of theirs.
  public var spatialPieces: [SpatialPiece] {
    let turned = scene.neighboursTurned
    var shown = Self.spatial(scene.items, ground: scene.terrain, turned: turned)
    if let n = need, n.kind == "raise" || n.kind == "punish", !playing,
      let view: ViewOutput = try? read("view")
    {
      let own = Set(shown.map(\.id))
      let viewTurned = viewFrame(of: view.need) == "B"
      shown += Self.spatial(view.items.filter { !own.contains($0.id) }, ground: scene.terrain, turned: viewTurned)
    }
    return shown
  }

  /// The pitch's height field (engine 1.8 on; nil for a level pitch) in Team A's frame.
  public var spatialGround: PitchGround? { scene.terrain }
  public var spatialTurned: Bool { scene.neighboursTurned }
  /// The scene drawn: an id this build draws, else the day.
  public var spatialLook: String { SceneID.shown(scene.look) }
  public var spatialSurface: Surface { scene.surface }
  public var spatialSet: String { scene.set }

  private func onGround(_ x: Double, _ y: Double, lift: Double = 0) -> SIMD3<Float> {
    let turned = scene.neighboursTurned
    let h = scene.terrain?.height(x, y, turned: turned) ?? 0
    return SpatialFrame.point(x: x, y: y, z: h + lift, turned: turned)
  }

  /// Where the aim is: the target's centre on the ground.
  public var spatialMarker: SIMD3<Float>? {
    guard let m = scene.marker, m.shown != false else { return nil }
    return onGround(m.x, m.y)
  }
  /// The target ring's radius (m).
  public var spatialMarkerRadius: Double { scene.marker?.r ?? 0.3 }

  /// Where the thrower stands for the throw being aimed.
  public var spatialStanceSpot: SIMD3<Float>? {
    guard let t = scene.thrower else { return nil }
    return onGround(t.x, t.y)
  }

  /// The planned flight, hand to landing.
  public var spatialArc: [SIMD3<Float>] {
    (scene.arc ?? []).map { SpatialFrame.point(x: $0.x, y: $0.y, z: $0.z, turned: scene.neighboursTurned) }
  }

  /// The planned flight bent by a stroke in progress (the iPhone's Direct guide).
  public func spatialGuide(draw: Double, finish: Double, course: Double) -> [SIMD3<Float>] {
    directGuide(draw: draw, finish: finish, course: course).map {
      SpatialFrame.point(x: $0.x, y: $0.y, z: $0.z, turned: scene.neighboursTurned)
    }
  }

  /// The advantage line's spatial z, when there is one.
  public var spatialAdvantageZ: Float? {
    scene.advantageY.map { SpatialFrame.point(x: 0, y: $0, z: 0, turned: scene.neighboursTurned).z }
  }
  /// The Kid line's spatial z in a Kid match.
  public var spatialKidZ: Float? {
    scene.kidY.map { SpatialFrame.point(x: 0, y: $0, z: 0, turned: scene.neighboursTurned).z }
  }

  /// The picked lying kubb's two ends, where they would stand.
  public var spatialRaiseEnds: [SpatialRaiseEnd] {
    guard acceptsInput, !raiseShowing, let n = raiseNeed, n.kind == "raise", n.cpu != true else { return [] }
    return (n.ends ?? []).enumerated().map { i, e in
      SpatialRaiseEnd(index: i, which: e.which, point: onGround(e.pose.x, e.pose.y), ok: e.ok != false, why: e.why)
    }
  }

  /// The other kubbs still lying that may be raised next (engine 1.4 on), where they lie.
  public var spatialLying: [(id: String, point: SIMD3<Float>)] {
    guard acceptsInput, !raiseShowing, let n = need, n.kind == "raise", n.cpu != true, let lying = n.lying else {
      return []
    }
    let picked = raiseNeed?.kubb
    return lying.filter { $0.id != picked }.map { ($0.id, onGround($0.pose.x, $0.pose.y)) }
  }

  /// The kubb waiting to be placed as a punishment: where it is now and whether it may go there.
  public var spatialPunishment: (point: SIMD3<Float>, ok: Bool, label: String?)? {
    guard acceptsInput, let n = need, n.kind == "punish", n.cpu != true, let c = cursor else { return nil }
    return (onGround(c.x, c.y), placement?.ok == true, placement?.label)
  }

  /// A look and a pinch at the pitch (a spatial point in the frame above): the target, or the
  /// stance with `stance`, as the engine snaps it; under a punishment, where the kubb goes.
  public func aimSpatially(_ point: SIMD3<Float>, stance: Bool = false, snap: Bool = true) throws {
    let turned = scene.neighboursTurned
    let x = Double(turned ? -point.x : point.x)
    let y = Double(turned ? 4 + point.z : 4 - point.z)
    if need?.kind == "punish", acceptsInput, let b = need?.bounds {
      cursor = GroundMark(x: max(b.xMin, min(b.xMax, x)), y: max(b.yMin, min(b.yMax, y)))
      try settleScene()
      revision += 1
      return
    }
    guard canAim else { return }
    verdictAway()
    try replan(stance ? "setStance" : "setTarget", #"{"x":\#(x),"y":\#(y),"snap":\#(snap)}"#)
  }

  /// A recording is playing (a throw landing, the computer's or the player's).
  public var hasPlayback: Bool { playback != nil }

  /// How far into the playing recording the picture is (s), while one plays.
  public var spatialPlaybackTime: Double? { playback.map { min($0.nextTime, $0.recording.duration) } }

  /// The wood knocks the phone plays (Sounds/knock-1 to 9), for a spatial player.
  public nonisolated static var knockSounds: [URL] {
    (1...9).compactMap { Bundle.module.url(forResource: "knock-\($0)", withExtension: "wav", subdirectory: "Sounds") }
  }

  /// The throw playing now, kept whole for a replay and the inspector.
  public func spatialTrack() -> SpatialTrack? {
    playback.map { SpatialTrack($0, ground: scene.terrain, turned: scene.neighboursTurned) }
  }

  /// The engine's own body numbers the pieces were made with (kubbChamfer: the bevel cut
  /// off each long edge of a kubb and the king, 0 where the tune has none).
  public var spatialChamfer: Double { engine.kubbChamfer }
}

/// A finished recording, replayed on its own clock: never the player's session, so a replay
/// cannot act on their match.
public struct SpatialTrack {
  public struct Cue: Sendable {
    public let time: Double
    public let cue: PitchFeedback
  }
  public struct Impact: Sendable {
    public let time: Double
    public let point: SIMD3<Float>
    public let strength: Double
  }
  public struct Contact: Sendable {
    public let time: Double
    public let a, b: String
    public let strength: Double
  }

  private let playback: Playback
  private let ground: PitchGround?
  public let turned: Bool
  public var duration: Double { playback.recording.duration }
  public var headline: String? { playback.recording.result.headline }
  public var projectileIds: [String] { playback.recording.projectileIds }
  public let cues: [Cue]
  public let impacts: [Impact]
  public let contacts: [Contact]

  init(_ p: Playback, ground: PitchGround?, turned: Bool) {
    playback = p
    self.ground = ground
    self.turned = turned
    cues = p.feedback.map { Cue(time: $0.time, cue: $0.cue) }
    impacts = (p.recording.timeline.impacts ?? []).map { i in
      let x = turned ? -i.x : i.x, y = turned ? 8 - i.y : i.y
      return Impact(
        time: i.t, point: SpatialFrame.point(x: i.x, y: i.y, z: ground?.height(x: x, y: y) ?? 0, turned: turned),
        strength: i.strength ?? 0.5)
    }
    contacts = (p.recording.timeline.contacts ?? []).map { Contact(time: $0.t, a: $0.idA, b: $0.idB, strength: $0.strength) }
  }

  /// Every piece at `t` seconds into the throw.
  public func pieces(at t: Double) -> [SpatialPiece] {
    PitchSession.spatial(playback.pieces(at: max(0, min(duration, t))), ground: ground, turned: turned)
  }

  /// The thrown piece's path, sampled every `step` seconds.
  public func path(step: Double = 1.0 / 30) -> [SIMD3<Float>] {
    guard let id = projectileIds.first, duration > 0 else { return [] }
    return stride(from: 0, through: duration, by: step).compactMap { t in
      pieces(at: t).first { $0.id == id }?.position
    }
  }
}

// MARK: - The timed throw by hand

/// What a new pinch targets on either spatial board. The swing can release anywhere.
public enum SpatialPinchTarget: Equatable, Sendable {
  case release, wood, piece(String), ground, other

  public static func resolve(releasing: Bool, wood: @autoclosure () -> Bool,
                             piece: @autoclosure () -> String?, ground: @autoclosure () -> Bool) -> Self {
    if releasing { return .release }
    if wood() { return .wood }
    if let id = piece() { return .piece(id) }
    return ground() ? .ground : .other
  }
}

/// The timed throw (`TimedThrow`, the one way a person throws) taken by a hand in space:
/// pinch the wood and pull the hand back along the throw for distance, open the fingers to
/// start the swing, pinch again to release. Only the pull is spatial. The swing, the
/// release and the samples the engine hears are `TimedThrow`'s own, so a throw from the
/// headset is the same throw a phone's tap makes, and the release's error is the player's
/// timing alone.
///
/// Offsets are metres from where the wood was taken, in a frame that faces the throw (x to
/// the thrower's right, y up, -z toward the target).
///
/// - `.hand`: a tracked hand at life size; only the travel back along the throw counts, so
///   a hand that rises or drops as it pulls back pulls the same.
/// - `.drag`: a pinch-and-drag (the system's, without hand tracking, and the tabletop): the
///   wood pulled toward the body or down is the pull, so a pointer's downward drag and a
///   hand's pull back both wind the arm.
public struct SpatialPull: Equatable, Sendable {
  public enum Mode: Sendable { case hand, drag }
  public let mode: Mode
  /// The pull (m) that winds the arm right back (`TimedThrow.Tune.maxBack`).
  public let full: Double

  /// A tracked hand at life size: about 0.30 m, a comfortable pull of a hanging arm from
  /// the hip toward the back pocket, standing or seated, with no shoulder swing. A guess
  /// until a headset says otherwise.
  public static let lifePull = 0.30
  /// The system's pinch and drag at life size, without hand tracking: a drag reaches less
  /// than a free hand (the measured swing's 0.25 m for its draw, kept).
  public static let dragPull = 0.25
  /// The tabletop: half the life pull, a forearm's pull toward the chest from the table's
  /// near edge that stays in front of the volume.
  public static let tablePull = 0.15

  public init(mode: Mode, full: Double) {
    self.mode = mode
    self.full = max(0.01, full)
  }

  public static let life = SpatialPull(mode: .hand, full: lifePull)
  public static let lifeDrag = SpatialPull(mode: .drag, full: dragPull)
  public static let table = SpatialPull(mode: .drag, full: tablePull)

  /// `TimedThrow`'s unit for this pull, in millimetres (the stroke's own units, which it
  /// keeps at 1 or more): the travel that is `pullPerUnit` degrees, so that `full` is
  /// `maxBack`.
  public var unit: Double {
    let t = TimedThrow.tune
    return full * 1_000 * t.pullPerUnit / t.maxBack
  }

  /// How far an offset counts as pulled back (m): + behind where the wood was taken.
  public func distance(_ offset: SIMD3<Float>) -> Double {
    switch mode {
    case .hand: Double(offset.z)
    case .drag: Double(offset.z - offset.y)
    }
  }

  /// The pull (m) that winds the arm `back` degrees.
  public func distance(forBack back: Double) -> Double { back / TimedThrow.tune.pullPerUnit * unit / 1_000 }

  /// A stroke taken at `time` (any clock the release uses too).
  /// The stroke the hand starts at `time`, swinging at the device's throw `level` (Easy
  /// slower; `ThrowChoice`'s value, nil for Standard), as the board's THROW does.
  public func stroke(at time: TimeInterval, level: String? = nil) -> TimedThrow {
    TimedThrow(y: 0, time: time, unit: unit, level: level)
  }

  /// The stroke following the hand: `offset` as `distance(_:)` counts it.
  public func track(_ stroke: inout TimedThrow, _ offset: SIMD3<Float>) {
    stroke.track(y: distance(offset) * 1_000)
  }
}

extension DialState {
  /// The middle of the power band and of the release band: a throw pulled and released
  /// there is the planned throw. Nil when the dial has no bands (nothing to aim).
  public var plannedTimed: (back: Double, stop: Double)? {
    guard let pl = powerLo, let ph = powerHi, let rl = releaseLo, let rh = releaseHi else { return nil }
    return ((pl + ph) / 2, (rl + rh) / 2)
  }
}

extension PitchSession {
  /// The planned flight bent by a timed throw pulled back `back` degrees (the faint arc
  /// by the wood while it is pulled).
  public func spatialGuide(back: Double) -> [SIMD3<Float>] {
    spatialGuide(draw: back / DirectStroke.drawDegrees, finish: 0, course: 0)
  }
}

// MARK: - Placing a life-size pitch

/// Where a life-size pitch goes so the thrower's spot is at a person's feet. The pitch keeps
/// the yaw it was given when the space opened (turning the world round a person is not
/// comfortable); only its position moves, so a person who has walked to the far end to
/// look, or a stance that moved up to the advantage line, is met where they stand.
public struct PitchAnchor: Equatable, Sendable {
  /// Rotation about up (radians) from the pitch's frame to the room's.
  public let yaw: Float
  public let translation: SIMD3<Float>

  public init(yaw: Float, translation: SIMD3<Float>) {
    self.yaw = yaw
    self.translation = translation
  }

  public var rotation: simd_quatf { simd_quatf(angle: yaw, axis: [0, 1, 0]) }

  /// A room point for a pitch point.
  public func room(_ pitchPoint: SIMD3<Float>) -> SIMD3<Float> { rotation.act(pitchPoint) + translation }
  /// A pitch point for a room point.
  public func pitch(_ roomPoint: SIMD3<Float>) -> SIMD3<Float> { rotation.inverse.act(roomPoint - translation) }

  /// The yaw that makes the pitch's -z (Team A's throw) the way a person faces, given the
  /// direction their head looks in the room. A view straight down keeps -z.
  public static func yaw(facing forward: SIMD3<Float>) -> Float {
    let flat = SIMD2<Float>(forward.x, forward.z)
    guard simd_length(flat) > 0.05 else { return 0 }
    return atan2(-flat.x, -flat.y)
  }

  /// Put `stance` (a pitch point) at `feet` (a room point on the floor), keeping `yaw`.
  /// `behind` (m) stands the person that far behind the spot, so the wood is in front of
  /// them and the baseline under their toes. The height is the floor's: the pitch's own
  /// ground height stays the pitch's.
  public static func placing(_ stance: SIMD3<Float>, at feet: SIMD3<Float>, yaw: Float, behind: Float = 0.15) -> PitchAnchor {
    let rotation = simd_quatf(angle: yaw, axis: [0, 1, 0])
    let spot = SIMD3<Float>(stance.x, 0, stance.z + behind)
    let turned = rotation.act(spot)
    return PitchAnchor(yaw: yaw, translation: [feet.x - turned.x, 0, feet.z - turned.z])
  }

  /// Whether a person at `feet` is far enough from `stance` that the pitch should come to them.
  public func needsMoving(stance: SIMD3<Float>, feet: SIMD3<Float>, behind: Float = 0.15, tolerance: Float = 0.5) -> Bool {
    let spot = room([stance.x, 0, stance.z + behind])
    return simd_distance(SIMD2(spot.x, spot.z), SIMD2(feet.x, feet.z)) > tolerance
  }
}

// MARK: - Colours

/// A scene's ground and wood colours (the renderer's own palettes), for a spatial pitch.
public enum SpatialPalette {
  /// The pitch, its stripe and the rough round it (0xRRGGBB).
  public static func ground(look: String, surface: Surface) -> (pitch: Int, stripe: Int, rough: Int, line: Int) {
    switch look {
    case "night":
      let g = Night.ground(surface)
      return (g.pitch, g.pitch, g.rough, g.line)
    case "neon":
      let g = Neon.ground(surface)
      return (g.pitch, g.floor ?? g.pitch, g.floor ?? 0x02060c, g.line)
    case "bw": return (0xf4f4f4, 0xffffff, 0xdadada, 0x000000)
    default:
      let g = Daylit.looks.contains(look) ? Daylit.ground(look, surface) : GroundColors(surface)
      return (g.pitch, g.stripe, g.rough, g.line)
    }
  }

  /// Whether the pitch's ground at `x` (m across, Team A's frame) is a mowing stripe. Only
  /// the Tournament's grass is mown in stripes (the scenes brief; Park, Camping and Beach are
  /// plain): three 1 m bands along the pitch, where the phone's `PitchRenderer` draws them.
  public static func mown(look: String, surface: Surface, x: Double) -> Bool {
    guard look == "tournament", surface == .grass else { return false }
    return [-2.5, -0.5, 1.5].contains { x >= $0 && x < $0 + 1 }
  }

  /// A kubb set's name as the engine words it (`wood.sets`' names, 1.13.8: "USA", "NASA"),
  /// for the headset's labels; an id it does not know is shown as it is.
  public static func setName(_ id: String) -> String { Paint.names[id] ?? id }

  /// A set's painted bands on a kubb or the king: (from, to) as fractions of its height
  /// from the foot, and the colour. Classic wood is plain.
  public static func bands(set: String) -> [(lo: Double, hi: Double, rgb: Int)] {
    Paint(set)?.bands.map { ($0.lo, $0.hi, $0.rgb) } ?? []
  }

  /// Techno's lit team colours and the king's.
  public static let technoTeam: [String: Int] = ["A": Neon.team["A"]!.lit, "B": Neon.team["B"]!.lit]
  public static let technoKing = Neon.kingLit
  /// Camping's glowing pieces.
  public static let campingGlow = (kubb: Night.halo.kubb, king: Night.halo.king, stake: Night.halo.stake)
}

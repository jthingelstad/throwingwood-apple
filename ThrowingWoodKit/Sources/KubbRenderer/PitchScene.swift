import CoreGraphics
import Foundation
import KubbEngine
import simd

typealias V3 = SIMD3<Double>
typealias V2 = SIMD2<Double>

/// The ground a pitch is played on (core/world): grass, sand and snow outdoors, since
/// engine 0.14 `grid`, the Techno scene's flat electronic floor, Mars's `regolith`, and
/// from engine 1.10.0 `foam`, the Court's soft mat (which replaced `acrylic`).
public enum Surface: String, Codable, CaseIterable, Sendable {
  case grass, sand, snow, grid, foam, regolith
  /// The words for it (core/scenes' surfaceName).
  public var name: String { rawValue.capitalized }

  /// A surface this build does not know (a newer engine's) reads as grass, so a view, a
  /// recording or a landing never fails to decode for it and every lookup by surface
  /// (look, sound, haptic) has an answer (build 350 crashed on the first landing on a new
  /// surface; `SurfaceFeelTests`).
  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = Surface(rawValue: raw) ?? .grass
  }
}

public struct Camera: Decodable, Sendable, Equatable {
  let px, py, pz, fx, fy, fz, rx, ry, rz, ux, uy, uz, f, cx, cy: Double
  /// The point looked at (core/camera's lookAt keeps it; the free camera turns about it).
  var lx, ly, lz: Double?
  /// The engine's camera kind (engine 1.4.0): "end" at the viewer's end for the other
  /// side's throw, "raise" for a raise's one camera, and (engine 1.13.2) "watch", the watch
  /// camera that replaces "end" for the other side's recordings when `setView` names one
  /// (its `shot`, the angle, is not needed to draw it). All three are fitted to the `setView` box and drawn in the
  /// letterbox fit (`fitted`).
  var kind: String? = nil
  var fitted: Bool { kind == "end" || kind == "raise" || kind == "watch" || kind == WholePitch.kind }
  var eye: V3 { V3(px, py, pz) }
  var forward: V3 { V3(fx, fy, fz) }
  var right: V3 { V3(rx, ry, rz) }
  var up: V3 { V3(ux, uy, uz) }
}

extension PitchGround {
  func height(_ x: Double, _ y: Double, turned: Bool) -> Double {
    height(x: turned ? -x : x, y: turned ? 8 - y : y)
  }
}

public struct Piece: Decodable, Equatable, Sendable {
  let id, kind: String
  let team: String?
  var x, y, z, qw, qx, qy, qz: Double
  /// Raise and punishment needs give 2D poses. Their preview height is above the
  /// surface. Stakes also carry a centre height above the surface. Complete wood
  /// items and recording frames already have absolute z.
  var aboveGround: Bool? = nil
  /// Session items carry the ruling even after a rebound. Preview pieces may omit it.
  var toppled: Bool? = nil
  var standingForAim: Bool {
    if let toppled { return !toppled }
    return abs(rotation.act(V3(0, 0, 1)).z) > 0.9
  }
  /// Populated from the active session when preparing the wood for drawing.
  var chamfer: Double? = nil
  /// Kubb 99: a kubb a rival sent here is painted whole in their colour, with their number
  /// over it while it stands.
  struct Sent: Decodable, Equatable, Sendable { let from: String, colour: Int; var tag: String? = nil }
  var sent: Sent? = nil
  /// Baseball: a field kubb on the baseline, which must fall first, is painted red.
  var first: Bool? = nil
  func placed(in projection: PitchProjection) -> Piece {
    guard aboveGround ?? (kind == "stake") else { return self }
    var shown = self
    shown.z += projection.height(x, y)
    shown.aboveGround = false
    return shown
  }
  var center: V3 { V3(x, y, z) }
  var rotation: simd_quatd { simd_quatd(ix: qx, iy: qy, iz: qz, r: qw) }
}

public struct GroundMark: Decodable, Sendable {
  struct Blocker: Decodable, Sendable {
    let id: String
    let x, y, z: Double
  }
  var blocker: Blocker? = nil
  /// The piece it stands on.
  var on: String? = nil
  let x, y: Double
  let r, angle: Double?
  let chosen, allowed, shown: Bool?
  var kind: String? = nil
  let facing: Int?
  var point: V3 { V3(x, y, 0) }
}

public struct PitchScene: Decodable, Sendable {
  public internal(set) var surface: Surface
  var set: String
  var items: [Piece]
  var kubbChamfer: Double? = nil
  var geometry: [String: PieceGeometry]? = nil
  /// IDs in the displayed recording frame. A throw to go can show both batons.
  var projectileIds: [String]? = nil
  var projectileCentre: V3? {
    guard let ids = projectileIds else { return nil }
    var sum = V3.zero, count = 0
    for id in ids {
      if let piece = items.first(where: { $0.id == id }) {
        sum += piece.center
        count += 1
      }
    }
    return count > 0 ? sum / Double(count) : nil
  }
  var advantageY: Double?
  /// The Kid line (a Kid match, engine 0.15's `aim.kidY`): every kubb and every baton at a
  /// kubb is thrown from it. Drawn as short dots with a cone at each end.
  var kidY: Double?
  var marker, thrower: GroundMark?
  /// The marker is a drilled kubb's landing spot (the engine's `aim.landing`, 3.3.0: where
  /// it first touches the ground), drawn as a spot, not a target (the web's drawLanding).
  var landing: Bool? = nil
  /// The landing spot the throw's dots end at and are never drawn over; nil otherwise.
  var landingSpot: GroundMark? { landing == true && marker?.shown != false ? marker : nil }
  var weatherWind: V2?
  var arc: [V3]?
  // Release preserves the aim's projected x even as the camera starts tracking the throw.
  var focusX: Double? = nil
  /// The far baseline's frame y in the aim camera (`PitchProjection.farFrame`), taken at
  /// each throw's adopt: a tall screen places it at `PitchProjection.anchorAt` whoever
  /// throws from where (the web's Game.farFrameY).
  var farFrameY: Double? = nil
  var throwerRaiseBounds: CGRect? = nil
  var stillZoom: Double? = nil
  /// A raise on the engine's held camera (engine 1.4.0, `need.camera`): a still scene in
  /// the raiser's frame though it has no close zoom of its own.
  var heldRaise: Bool? = nil
  /// A raise or punishment scene's lowest point the player works on: a frame y
  /// and the screen points below it (WideLayout.stillLift).
  var stillLowest: Double? = nil, stillPad: Double? = nil
  /// Under the held raise camera, whose fit is the engine's box and not the 400 x 240
  /// frame: the ground points of the whole lying group and its ends, measured on the
  /// screen itself for the same lift (every lying kubb stays visible and touchable).
  var stillPoints: [V3]? = nil
  /// On a phone on its side, the top of the raise and punishment bar, in pt
  /// above the screen's foot (set by the app once it has measured the bar).
  var stillFloor: Double? = nil
  /// On a wide screen while the rail is drawn, the xs the frame is fitted in beside it
  /// (`MatchLook.fitRoom`, the web's railFit; set by the app through
  /// `PitchSession.railRoom`).
  var railRoom: ClosedRange<Double>? = nil
  /// The foot of Baseball's scoreboard over the pitch, pt down (`PitchSession.underBoard`).
  var underBoard: Double? = nil
  /// The match's scene (the engine view's `scene`, since 0.9), carried as given:
  /// nil or an id this build does not draw is the day (SceneID.shown).
  public internal(set) var look: String? = nil
  /// The watcher's wide view (WatchView): the 400 x 240 frame fitted whole, upright too.
  /// Not for a raise or punishment scene, which keeps its own close look. Never in the
  /// engine's view (optional, so a decoded scene leaves it off).
  var wideView: Bool? = nil
  /// The side whose view frame the pieces are in, from `PitchSession.viewFrame(of:)` at
  /// every adopt (never in the engine's view). The live neighbours turn with the field
  /// while it is Team B's (Neighbours.swift).
  var frameSide: String? = nil
  /// Baseball Kubb's ballpark round the pitch, and how long ago its crowd had something to
  /// cheer for (s).
  var park: ParkBoard? = nil
  var cheered: Double? = nil
  var speedLane: String?
  var speedBoard: SpeedBoard? = nil
  /// The pieces on the pitches beside yours in the race hall, by where each stands (1: to
  /// your right); one left out stands set up and still. nil draws none.
  var sidePitches: [Int: [Piece]]? = nil
  /// Kubb 99: your own field, under its kubbs (ManyPlay.swift).
  var speedField: SpeedField? = nil
  /// The venue can be visible before the engine has a score to display.
  struct Furnace: Decodable {
    let opponent: String
    let heat: Double
    /// How full each side's meter is, 0 to 1: its furnace burns that high.
    let levels: [String: Double]

    init(_ power: PowerScore?) {
      opponent = power?.frame == "B" ? "A" : "B"
      let cap = Double(max(power?.cap ?? 1, 1))
      levels = (power?.power ?? [:]).mapValues { max(0, min(1, Double($0) / cap)) }
      heat = levels[opponent] ?? 0
    }
  }
  var forge: Furnace?
  /// Bomb Batons gone off, and their scorches.
  var blasts: [PowerBlast]? = nil
  /// Power's moves on the pitch: a shield on its kubb, the boulder (PowerMarks.swift).
  var marks: PowerMarks? = nil
  /// The powered baton in the air (PowerFlight.swift).
  var flight: PowerFlight? = nil
  /// King Race from the side: the pitch the other racer plays on is beyond yours, where the
  /// picture has it. It stands to your right, which that camera has below its picture.
  var rivalAcross: Bool { wide && speedBoard.map { $0.still == nil } == true }
  /// The neighbours are drawn turned half round: the board draws in Team B's frame. The
  /// watcher's wide view is the world frame (Team A's), except a raise or punishment
  /// scene (`stillZoom`, or the engine's held raise camera), which keeps its own camera on
  /// the need's poses, in the defender's frame, for a watcher too.
  public var neighboursTurned: Bool { (!wide || stillZoom != nil || heldRaise == true) && frameSide == "B" }
  var wide: Bool {
    get { wideView == true }
    set { wideView = newValue ? true : nil }
  }
  var terrain: PitchGround? = nil
  func fixtureCenter(_ box: PitchGround.Box) -> V3 {
    neighboursTurned ? V3(-box.x, 8 - box.y, box.z) : V3(box.x, box.y, box.z)
  }

  func projection(_ size: CGSize, _ camera: Camera) -> PitchProjection {
    var result = fittedProjection(size, camera)
    result.terrain = terrain
    result.turned = neighboursTurned
    return result
  }

  private func fittedProjection(_ size: CGSize, _ camera: Camera) -> PitchProjection {
    if let bounds = throwerRaiseBounds, camera.kind == "end" {
      return PitchProjection(size: size, camera: camera, raiseBounds: bounds)
    }
    // the wide view's own camera is of kind "end" on a tall screen: only a held raise
    // camera leaves it for the fit below
    if wide && stillZoom == nil && camera.kind != "raise" { return PitchProjection(size: size, camera: camera, letterbox: true) }
    var lift = 0.0
    if let low = stillLowest, let floor = stillFloor {
      lift = WideLayout.stillLift(size: size, lowest: low, pad: stillPad ?? 0, floor: floor)
    } else if camera.fitted, let points = stillPoints, let floor = stillFloor, WideLayout.isShort(size) {
      let ys = points.compactMap { PitchProjection(size: size, camera: camera, letterbox: true).project($0).map { Double($0.y) } }
      if let low = ys.max(), let high = ys.min() {
        let over = low + (stillPad ?? 0) - (Double(size.height) - floor - Double(WideLayout.stillClear))
        // up by the shortfall, never so far the group's top leaves the screen
        lift = max(0, min(over, high - (stillPad ?? 0)))
      }
    }
    // the engine's end and raise cameras are fitted to the box it was given, in the
    // letterbox frame (engine 1.4.0, `setView`)
    if camera.fitted { return PitchProjection(size: size, camera: camera, lift: lift, letterbox: true, room: railRoom) }
    return PitchProjection(
      size: size, camera: camera, focusX: focusX ?? 200, stillZoom: stillZoom, lift: lift, anchorY: farFrameY,
      room: railRoom, board: park != nil && stillZoom == nil && stillLowest == nil ? underBoard : nil)
  }
  var footprints, keepOut: [GroundMark]?
  /// Round the kubb a mode has a player put down.
  var handle: PlaceHandle? = nil
  /// The pieces turning faster than the frames can show, by id (Spin.swift): set by the
  /// playback each shown frame, never by the engine.
  var spins: [String: Spin]? = nil
}

/// One map for painting and hit testing. Screen coordinates are points, y down.
public struct PitchProjection {
  private(set) var c: Camera
  /// The same screen fit, with a B-frame camera turned into permanent pitch coordinates.
  var fromOtherEnd: PitchProjection {
    var result = self
    result.c = Camera(
      px: -c.px, py: 8 - c.py, pz: c.pz, fx: -c.fx, fy: -c.fy, fz: c.fz,
      rx: -c.rx, ry: -c.ry, rz: c.rz, ux: -c.ux, uy: -c.uy, uz: c.uz,
      f: c.f, cx: c.cx, cy: c.cy, lx: c.lx.map { -$0 }, ly: c.ly.map { 8 - $0 },
      lz: c.lz, kind: c.kind)
    return result
  }
  let size: CGSize
  /// Visible bounds in projected coordinates. The aiming lens draws around (0, 0).
  var viewport: CGRect
  let k: Double
  let origin: V2
  let principal: V2
  static let near = 0.05
  /// A tall screen places the far baseline (frame y `anchorY`, the aim camera's own) this
  /// far down: 0.41 (the web's layout.js anchorAt; the owner, 2026-11-22: "I wonder if our
  /// camera view should be a touch lower so the kubbs we are aiming at are a little lower
  /// on the screen"). Before, frame y 112 stood at 0.33, which put the far baseline at 31%
  /// of the height from the baseline. The band under the header holds the minimap and
  /// the verdict.
  public static let anchorAt = 0.41
  /// The far baseline's frame y when no aim camera gave one (a throw from the baseline's).
  public static let anchorY = 96.0

  /// A phone on its side under Baseball's scoreboard (the web's layout.ts boardFit): pt from
  /// the board's foot to the far baseline, a kubb's height there, and the least of its size
  /// the frame keeps.
  static let farClear = 20.0, boardZoom = 0.7

  /// The far baseline's frame y in `camera` (the 400 x 240 frame): above it for a near aim.
  static func farFrame(_ camera: Camera) -> Double? {
    guard let p = PitchProjection(size: CGSize(width: 400, height: 240), camera: camera).project(V3(0, 8, 0)),
      p.y.isFinite
    else { return nil }
    return Double(p.y)
  }

  /// `lift`: pt a wide screen's frame moves up, the same scale (WideLayout.stillLift).
  /// `anchorY`: the far baseline's frame y in the aim camera (`farFrame`).
  /// `room`: on a wide screen, the xs the frame is fitted in beside the rail
  /// (`MatchLook.fitRoom`, the web's railFit).
  /// `board`: the foot of a tall scoreboard, pt down. Aimed at a near kubb, the camera has the
  /// far baseline as high as the board, which hid the kubbs on it: on a phone on its side the
  /// frame keeps its foot and shrinks until that line stands clear.
  public init(
    size: CGSize, camera: Camera, focusX: Double = 200, stillZoom: Double? = nil, lift: Double = 0,
    letterbox: Bool = false, anchorY: Double? = nil, raiseBounds: CGRect? = nil, room: ClosedRange<Double>? = nil,
    board: Double? = nil
  ) {
    c = camera
    self.size = size
    viewport = CGRect(origin: .zero, size: size)
    if let box = raiseBounds {
      // Same crop as web. The perspective stays at the engine's throwing baseline.
      k = min(5 * min(size.width / 400, size.height / 240),
        size.width * 0.8 / (box.width + 32), size.height * 0.4 / (box.height + 24))
      origin = V2(size.width / 2 - box.midX * k, size.height * 0.45 - box.midY * k)
    } else if !letterbox, size.height > size.width * 1.05, size.width > 0 {
      k = size.width / 400 * (stillZoom ?? 1.3)
      if stillZoom != nil {
        origin = V2(size.width / 2 - 200 * k, size.height * 0.42 - 120 * k)
      } else {
        let half = size.width / (2 * k)
        let room = half - 40
        let pan = max(focusX - room, min(focusX + room, 200))
        let center = max(half, min(400 - half, pan))
        let line = max(40, min(180, anchorY ?? Self.anchorY))
        origin = V2(size.width / 2 - center * k, size.height * Self.anchorAt - line * k)
      }
    } else if let board, let line = anchorY, WideLayout.isShort(size),
      case let whole = min(size.width / 400, size.height / 240),
      (size.height - 240 * whole) / 2 + line * whole < board + Self.farClear
    {
      let left = room?.lowerBound ?? 0, right = room?.upperBound ?? Double(size.width)
      k = max(whole * Self.boardZoom, (size.height - board - Self.farClear) / (240 - line))
      origin = V2((left + right) / 2 - 200 * k, size.height - 240 * k)
    } else if let room, room.upperBound - room.lowerBound > 0 {
      let w = room.upperBound - room.lowerBound
      k = min(w / 400, size.height / 240)
      origin = V2(room.lowerBound + (w - 400 * k) / 2, (size.height - 240 * k) / 2 - lift)
    } else {
      k = min(size.width / 400, size.height / 240)
      origin = V2(size.width - 400 * k, size.height - 240 * k) * 0.5 - V2(0, lift)
    }
    principal = origin + k * V2(c.cx, c.cy)
  }

  func view(_ p: V3) -> V3 {
    let d = p - c.eye
    return V3(dot(d, c.right), dot(d, c.up), dot(d, c.forward))
  }

  func screen(_ v: V3) -> CGPoint {
    let p = principal + (k * c.f / v.z) * V2(v.x, -v.y)
    return CGPoint(x: p.x, y: p.y)
  }

  func project(_ p: V3) -> CGPoint? {
    let v = view(p)
    return v.z >= Self.near ? screen(v) : nil
  }

  var terrain: PitchGround?
  var turned = false
  func height(_ x: Double, _ y: Double) -> Double {
    terrain?.height(x, y, turned: turned) ?? 0
  }
  func surfacePoint(_ p: V3) -> V3 { V3(p.x, p.y, height(p.x, p.y)) }

  func ground(_ point: CGPoint) -> V3? {
    let uv = (V2(point.x, point.y) - principal) / (k * c.f)
    let ray = c.forward + c.right * uv.x - c.up * uv.y
    guard ray.z < -1e-9 else { return nil }
    if let terrain, !terrain.flat {
      var near = max(Self.near, (Double(terrain.top) / 1000 - c.pz) / ray.z)
      var far = (Double(terrain.bottom) / 1000 - c.pz) / ray.z
      guard far >= near else { return nil }
      for _ in 0..<28 {
        let middle = (near + far) / 2
        let p = c.eye + middle * ray
        if p.z > height(p.x, p.y) { near = middle } else { far = middle }
      }
      return c.eye + ray * ((near + far) / 2)
    }
    let t = -c.pz / ray.z
    return t >= Self.near ? c.eye + t * ray : nil
  }

  /// Clip in eye space before dividing by depth, including polygons crossing the baseline.
  func polygon(_ world: [V3]) -> [CGPoint] {
    let corners = world.map(view)
    guard var a = corners.last else { return [] }
    var result: [CGPoint] = []
    for b in corners {
      if (a.z >= Self.near) != (b.z >= Self.near) {
        result.append(screen(a + (b - a) * ((Self.near - a.z) / (b.z - a.z))))
      }
      if b.z >= Self.near { result.append(screen(b)) }
      a = b
    }
    return result
  }
}

extension CGPoint {
  static func between(_ a: Self, _ b: Self, _ t: Double) -> Self {
    Self(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
  }
  func distance(to p: Self) -> Double { hypot(x - p.x, y - p.y) }
}

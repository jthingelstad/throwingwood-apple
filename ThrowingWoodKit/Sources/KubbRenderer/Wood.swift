import CoreGraphics
import Foundation
import simd
import KubbEngine

private let light = simd_normalize(V3(-0.55, 0.3, 1))
private let faces = [
  [0, 2, 6, 4], [1, 3, 7, 5], [0, 1, 5, 4], [2, 3, 7, 6], [0, 1, 3, 2], [4, 5, 7, 6],
]
private let chamferedSides = [[7, 6, 14, 15], [2, 3, 11, 10], [0, 1, 9, 8], [5, 4, 12, 13]]
private let pitchStakes = [0.0, 4, 8].flatMap { y in
  [-2.5, 2.5].map { x in
    Piece(id: "stake", kind: "stake", team: nil, x: x, y: y, z: 0.075, qw: 1, qx: 0, qy: 0, qz: 0)
  }
}

/// A kubb set's paint as the engine has it (kubb-engine core/wood `wood.sets`, the web's
/// palette, since 1.13.5): its bands, the king's head, the head band's detail and the
/// king's emblem. Only the drawing of a detail or emblem (stars, cross, wave, cheese) is
/// the renderer's; the colours and where they go are the engine's.
struct Paint {
  typealias Band = (lo: Double, hi: Double, rgb: Int)
  let bands: [Band]
  /// The king's painted head (the web's crown); nil: the head is the body's own.
  let head: Int?
  /// What a kubb's head band carries ("stars", "cross", "wave", "cheese") and in what.
  let detail: String, detailRgb: Int
  /// The king's mark ("star", "northstar", "cross", "cheese") and its colour.
  let emblem: String, emblemRgb: Int

  /// The set's paint, or nil for plain wood (classic, or an id the engine does not paint).
  init?(_ set: String) {
    guard let p = Self.sets[set] else { return nil }
    self = p
  }

  /// A mode's own set (the Forge's iron): bands on the kubbs and nothing painted on the king.
  init(bands: [Band]) {
    self.bands = bands
    (head, detail, detailRgb, emblem, emblemRgb) = (nil, "", 0, "", 0)
  }

  private init(_ w: Wire.Set) {
    bands = w.bands.filter { $0.count == 3 }.map { ($0[0], $0[1], Int($0[2])) }
    head = Int(w.head)
    detail = w.detail
    detailRgb = Int(w.detailRgb)
    emblem = w.emblem
    emblemRgb = Int(w.emblemRgb)
  }

  /// Read once from the engine (`wood.sets`); a failure is a bug, drawn as plain wood.
  static let sets: [String: Paint] = wire?.sets.mapValues(Paint.init).filter { !$0.value.bands.isEmpty } ?? [:]
  /// Every set's id, classic (plain wood) first, and the name each is shown by (engine
  /// 1.13.8: "USA", "NASA").
  static let order: [String] = wire?.order ?? []
  static let names: [String: String] = wire?.names ?? [:]

  private static let wire: Wire? = {
    guard let json = try? WoodEngine.shared.call("wood.sets", [:]) else { return nil }
    return try? JSONDecoder().decode(Wire.self, from: Data(json.utf8))
  }()

  private struct Wire: Decodable {
    struct Set: Decodable {
      let bands: [[Double]]
      let head, detailRgb, emblemRgb: Double
      let detail, emblem: String
    }
    let sets: [String: Set]
    let order: [String]?
    let names: [String: String]?
  }
}

struct Solid {
  let piece: Piece, axes: [V3], extents: V3, corners: [V3], depth: Double
  let fixture: Bool
  let profile: PieceGeometry?
  let outline: [V3]?
  let notch: Double?
  /// How it is drawn when it turns faster than the frames (Spin.swift).
  var spin: Spin?
  /// Painting and picking use the active engine's shape at the same pose.
  init(_ item: Piece, in scene: PitchScene, projection: PitchProjection) {
    var placed = item.placed(in: projection)
    if placed.kind == "kubb" { placed.chamfer = scene.kubbChamfer }
    self.init(placed, projection.c, profile: scene.geometry?[placed.kind], k: projection.k)
  }

  /// `k`: screen points in one of the frame's.
  init(_ item: Piece, _ c: Camera, halfSize: V3? = nil, profile: PieceGeometry? = nil, k: Double = 1) {
    fixture = halfSize != nil
    self.profile = profile
    piece = item
    depth = dot(item.center - c.eye, c.forward)
    let side: Double
    switch item.kind {
    case "king": side = 0.045
    case "baton": side = 0.022
    // never thinner than 1.5 points of the screen at its distance (the web's stakeMinPx)
    case "stake": side = max(0.0095, 1.5 * depth / (2 * c.f * k))
    default: side = 0.035
    }
    let length = ["king", "baton"].contains(item.kind) ? 0.15 : 0.075
    let radius = profile?.r ?? profile?.w.map { $0 / 2 } ?? side
    let halfLength = (profile?.length ?? profile?.h).map { $0 / 2 } ?? length
    let half = halfSize ?? V3(radius, radius, halfLength)
    notch = profile?.crownDepth.map { 1 - $0 / (2 * half.z) }
    extents = half
    let rot = item.rotation
    // Keep the decoration frame. Only the loaded model defines its silhouette.
    outline = profile?.outline.map { item.center + rot.act($0) }
    let x = rot.act(V3(1, 0, 0))
    let y = rot.act(V3(0, 1, 0))
    let z = rot.act(V3(0, 0, 1))
    axes = [x, y, z]
    if profile == nil, let cut = item.chamfer, cut > 0, item.kind == "kubb" {
      // Counterclockwise looking down on the end. The two rings are also the
      // vertices used to cast the shadow, including when a chamfer supports the piece.
      let hx = half.x, hy = half.y
      let ring = [V2(-hx + cut, -hy), V2(hx - cut, -hy), V2(hx, -hy + cut), V2(hx, hy - cut),
                  V2(hx - cut, hy), V2(-hx + cut, hy), V2(-hx, hy - cut), V2(-hx, -hy + cut)]
      let offsets = ring.map { x * $0.x + y * $0.y }
      let low = item.center - half.z * z, high = item.center + half.z * z
      corners = offsets.map { low + $0 } + offsets.map { high + $0 }
    } else {
      corners = (0..<8).map { i in
        let a = (i & 1 == 0 ? -half.x : half.x) * x
        let b = (i & 2 == 0 ? -half.y : half.y) * y
        let c = (i & 4 == 0 ? -half.z : half.z) * z
        return item.center + a + b + c
      }
    }
  }

  // For overlapping screen boxes, choose the separating plane with the largest gap.
  func precedes(_ b: Solid, eye: V3) -> Bool {
    var gap = -Double.infinity
    var behind = depth >= b.depth
    func consider(_ n: V3) {
      let ca = dot(piece.center, n)
      let cb = dot(b.piece.center, n)
      func radius(_ s: Solid) -> Double {
        (0..<3).reduce(0) { $0 + s.extents[$1] * abs(dot(n, s.axes[$1])) }
      }
      let ra = radius(self)
      let rb = radius(b)
      let separation = abs(cb - ca) - ra - rb
      if separation > gap {
        gap = separation
        let split = (ca + cb + (cb >= ca ? ra - rb : rb - ra)) / 2
        behind = cb >= ca ? dot(eye, n) > split : dot(eye, n) < split
      }
    }
    for n in axes + b.axes { consider(n) }
    for a in axes {
      for axis in b.axes {
        let n = cross(a, axis)
        let len = simd_length(n)
        if len > 1e-6 { consider(n / len) }
      }
    }
    return behind
  }
}

struct Projected {
  let solid: Solid, points: [CGPoint], bounds: CGRect
  let boundary: CGPath?
  init?(_ s: Solid, _ projection: PitchProjection) {
    let points: [CGPoint]
    if s.fixture {
      // A court board runs past the eye. Clip each box face before computing
      // bounds; the wood detail painter still needs all eight original corners.
      points = faces.flatMap { face in projection.polygon(face.map { s.corners[$0] }) }
      guard !points.isEmpty else { return nil }
    } else {
      points = s.corners.compactMap(projection.project)
      guard points.count == s.corners.count else { return nil }
    }
    var bounds = CGRect.null
    for p in points { bounds = bounds.union(CGRect(origin: p, size: .zero)) }
    self.bounds = bounds.insetBy(dx: -2, dy: -2)
    guard self.bounds.intersects(projection.viewport) else { return nil }
    boundary = s.outline.map { path(hull($0.compactMap(projection.project))) }
    self.points = points
    solid = s
  }
}

/// The king's notches, as a fraction of its height from the foot, measured from the
/// engine's model of the king (`wood.piece`: the lowest point of its carved top, the
/// engine's `wood.crownCut` below the points; 0.073 of its height since 1.13.8, Jamie
/// 2026-12-05: "a bit too pointy"), so the flat king's crown is as deep as the model's.
let kingNotch: Double = {
  guard let king = try? WoodPiece.load(kind: "king", set: "classic", look: "day", team: nil) else {
    return 1 - 0.073  // only if the engine cannot answer (a bug)
  }
  let m = king.mesh
  let ys = m.positions.map(\.y)
  guard let lo = ys.min(), let hi = ys.max(), hi > lo else { return 1 - 0.073 }
  // the carved top's lowest vertex: the bottom of the notches
  var notch = hi
  for (t, part) in m.parts.enumerated() where part == 1 {
    for k in 0..<3 { notch = min(notch, m.positions[Int(m.indices[t * 3 + k])].y) }
  }
  return Double((notch - lo) / (hi - lo))
}()

extension PitchProjection {
  /// One fire beside the A-frame left sideline. Both players see the same source. The
  /// fire is decoration (Jamie, 2026-12-04; the web's campfire.js): its light is a fixed
  /// point for the baked warm wash on the ground and the near pines' warm side, and no
  /// piece casts a shadow from it.
  func campfireLight() -> V3 {
    let x = turned ? 3.8 : -3.8
    return V3(x, 4, height(x, 4) + 0.85)
  }

  /// The flame's tip, swaying and flickering: drawn only, lighting nothing.
  func campfire(time: Double) -> V3 {
    let sway = 0.055 * sin(time * 3.1) + 0.025 * sin(time * 5.3)
    let height = 0.85 + 0.045 * sin(time * 4.3)
    let x = turned ? 3.8 : -3.8
    let y = turned ? 4 - sway : 4 + sway
    return V3(x, y, self.height(x, y) + height)
  }
}

extension Painter {
  /// `paint`: the scene's light and paint (the day by default). `before`: drawn
  /// after the shadows and under the pieces (a scene's halos), `baton`: a scene's
  /// own baton.
  func pieces(
    _ scene: PitchScene, paint pp: PiecePaint = .of("day"), shadows drawShadows: Bool = true, fire: V3? = nil,
    near marker: GroundMark? = nil, before: (([Projected]) -> Void)? = nil, baton sceneBaton: ((Solid, Double) -> Void)? = nil
  ) {
    var all = scene.items
    if let first = scene.park?.first, !first.isEmpty {
      for i in all.indices where first.contains(all[i].id) { all[i].first = true }
    }
    if !all.contains(where: { $0.kind == "stake" }) {
      all += pitchStakes
    }
    // The aiming lens only needs nearby wood and stakes.
    // (told apart before any is left out: two pieces can have one id, SpinTune.keys)
    let spins = scene.spins.map { spins in SpinTune.keys(all).map { spins[$0] } }
    var solids = all.indices.compactMap { i -> Solid? in
      if let marker, hypot(all[i].x - marker.x, all[i].y - marker.y) >= 0.5 { return nil }
      var solid = Solid(all[i], in: scene, projection: projection)
      solid.spin = spins?[i]
      return solid
    }
    for box in scene.terrain?.obstacles ?? [] where marker == nil {
      let p = scene.fixtureCenter(box)
      // the two opposite views see opposite faces of the same rock
      let turned = projection.turned && box.kind == "rock"
      let item = Piece(id: box.id, kind: box.kind, team: nil, x: p.x, y: p.y, z: p.z,
                       qw: turned ? 0 : 1, qx: 0, qy: 0, qz: turned ? 1 : 0)
      solids.append(Solid(item, projection.c, halfSize: V3(box.hx, box.hy, box.hz)))
    }
    // Power's boulder, standing (PowerMarks.swift): a piece like the rest, hiding and hidden
    for rock in scene.marks?.rocks ?? [] where rock.up && marker == nil {
      let p = PowerMarks.turn(rock.x, rock.y, scene.neighboursTurned)
      let item = Piece(id: "boulder\(rock.id)", kind: "rock", team: nil, x: p.x, y: p.y,
                       z: projection.height(p.x, p.y) + rock.hz + rock.lift(reduced: false),
                       qw: scene.neighboursTurned ? 0 : 1, qx: 0, qy: 0, qz: scene.neighboursTurned ? 1 : 0)
      solids.append(Solid(item, projection.c, halfSize: V3(rock.half, rock.half, rock.hz)))
    }
    if let fire {
      let item = Piece(id: "campfire", kind: "campfire", team: nil, x: fire.x, y: 4,
                       z: projection.height(fire.x, 4) + 0.45, qw: 1, qx: 0, qy: 0, qz: 0)
      solids.append(Solid(item, projection.c, halfSize: V3(0.45, 0.45, 0.45)))
    }
    var shown: [Projected] = []
    // a scene's shadows are one translucent fill, so two that overlap are not darker
    let shadows = CGMutablePath()
    for s in solids {
      let item = s.piece
      if item.kind != "stake" && item.kind != "campfire" && drawShadows {
        // every piece keeps the scene's own (moon) shadow: the fire casts none
        let shadow = (s.outline ?? s.corners).map { v in
          let h = max(v.z - projection.height(v.x, v.y), 0)
          return CGPoint(x: v.x + pp.shadowX * h, y: v.y + pp.shadowY * h)
        }
        let outline = groundPath(hull(shadow).map { V3($0.x, $0.y, 0) })
        if pp.isDay { fill(outline, pp.shadowFill) } else { shadows.addPath(outline) }
      }
      if let p = Projected(s, projection) { shown.append(p) }
    }
    if !pp.isDay && drawShadows { fill(shadows, pp.shadowFill, alpha: pp.shadowAlpha) }
    before?(shown)
    shown.sort { $0.solid.depth > $1.solid.depth }
    var before = Array(repeating: Set<Int>(), count: shown.count)
    for i in shown.indices {
      for j in 0..<i where shown[i].bounds.intersects(shown[j].bounds) {
        if shown[i].solid.precedes(shown[j].solid, eye: projection.c.eye) {
          before[j].insert(i)
        } else {
          before[i].insert(j)
        }
      }
    }
    var remaining = Array(shown.indices)
    while let fallback = remaining.first {
      let i = remaining.first { before[$0].isEmpty } ?? fallback
      if shown[i].solid.piece.kind == "campfire", let fire {
        drawCampfire(fire)
      } else if let spin = shown[i].solid.spin {
        spinning(shown[i], spin) { wood($0, set: scene.set, paint: pp, baton: sceneBaton) }
      } else {
        wood(shown[i], set: scene.set, paint: pp, baton: sceneBaton)
      }
      remaining.removeAll { $0 == i }
      for j in remaining { before[j].remove(i) }
    }
  }

  /// A broken cap, a bedding seam and a shadowed fracture, in the plane of the real face, so
  /// what a baton meets stays legible (the web's world.js `rockFace`, whose paints these are).
  private func rockFace(_ p: [V3], top: Bool, seed: Double) {
    func patch(_ uv: [(Double, Double)], _ rgb: Int) {
      let u = p[1] - p[0], v = p[3] - p[0]
      fill(poly(uv.map { p[0] + $0.0 * u + $0.1 * v }), rgb)
    }
    let cut = 0.24 + 0.22 * seed
    if top {
      patch([(0, 0), (1, 0), (1, 0.22), (0.54, 0.6), (cut, 0.43), (0, 0.77)], 0xe6bc93)
      patch([(1, 0.22), (1, 1), (0.68, 1), (0.54, 0.6)], 0xa5755a)
      return
    }
    patch([(0, 0), (cut, 0.34), (cut + 0.15, 0.76), (0, 1)], 0x714f41)
    patch([(0.5, 0), (1, 0), (1, 0.72), (0.82, 0.54)], 0x805d50)
    patch(
      [(0, 0.76), (cut, 0.48), (0.62, 0.5), (0.88, 0.24), (1, 0.26), (1, 0.36), (0.88, 0.35), (0.66, 0.62), (cut, 0.6), (0, 0.89)],
      0xcda582)
  }

  private func wood(
    _ projected: Projected, set: String, paint pp: PiecePaint, baton sceneBaton: ((Solid, Double) -> Void)?
  ) {
    let s = projected.solid
    if s.fixture {
      let board = s.piece.kind == "board"
      // the web's hash of the piece's id; both sides' boulders are one rock
      let seed = woodHash((s.piece.id.hasPrefix("boulder") ? "boulder" : s.piece.id).utf16.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 })
      for (i, face) in faces.enumerated() {
        let axis = i / 2
        let normal = s.axes[axis] * (i.isMultiple(of: 2) ? -1 : 1)
        guard dot(projection.c.eye - s.piece.center, normal) > s.extents[axis] else { continue }
        let path = poly(face.map { s.corners[$0] })
        fill(path, (board ? [0xa8bbbe, 0xc2d0cc, 0xf7eedb] : [0x765044, 0x9b6e53, 0xce9f80])[axis])
        if !board { rockFace(face.map { s.corners[$0] }, top: axis == 2, seed: seed) }
        stroke(path, board ? 0x33484b : 0x573e34, board ? 1.1 : 0.9)
      }
      return
    }
    let boundary = projected.boundary
    if let boundary {
      ctx.saveGState()
      ctx.addPath(boundary)
      ctx.clip()
    }
    defer { if boundary != nil { ctx.restoreGState() } }
    let p = projected.points
    let item = s.piece
    let tall = projection.k * projection.c.f * 2 * s.extents.z / s.depth
    let width = min(3.4, max(1, tall / 20))
    if item.kind == "baton" {
      if let sceneBaton { sceneBaton(s, width) } else { baton(s, width: width, paint: pp) }
      return
    }
    let king = item.kind == "king"
    let notch = s.notch ?? kingNotch
    let stake = item.kind == "stake"
    // a scene paints the whole body (the night's glowing set, the neon's solids)
    let paint = pp.own ?? (pp.isDay ? Paint(set) : nil)
    let lit = pp.litOf?(item)
    let edge = lit?.ink ?? pp.outline
    let tones = item.sent.map { .painted($0.colour) } ?? (item.first == true ? ParkPaint.read?.first.tones : nil) ?? (stake ? pp.stake : (king ? pp.kingWood : pp.wood))
    let light = pp.light
    let eye = projection.c.eye - item.center
    // Same cut across every face, including the inner walls seen from above.
    // Older bundles expose only the notch depth.
    func crownWall(_ base: Double, _ point: (Double, Double) -> CGPoint) -> CGPath {
      var points = [point(0, base), point(1, base)]
      if let profile = s.profile?.crownProfile {
        for cut in profile.reversed() {
          points.append(point(cut.x, 1 - cut.y * (1 - notch)))
        }
      } else {
        points += [point(1, 1), point(0.75, notch), point(0.5, 1), point(0.25, notch), point(0, 1)]
      }
      return path(points)
    }
    // The far walls and the recessed floor show through the crown's V cuts.
    if king && dot(eye, s.axes[2]) > 0 {
      let floor = (0..<4).map { CGPoint.between(p[$0], p[$0 + 4], notch) }
      for i in 0..<4 {
        let n = s.axes[i / 2] * (i.isMultiple(of: 2) ? -1.0 : 1)
        if dot(eye, n) > s.extents[i / 2] { continue }
        let a = faces[i][0]
        let b = faces[i][1]
        let wall = crownWall(0.73) { u, h in
          .between(.between(p[a], p[a + 4], h), .between(p[b], p[b + 4], h), u)
        }
        fill(wall, paint?.head ?? tones.shade)
        stroke(wall, edge, width * 0.55)
      }
      fill(path([floor[0], floor[1], floor[3], floor[2]]), paint?.head ?? tones.endShade)
    }
    let seed = item.id.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
    let cut = item.chamfer ?? 0
    let beveled = p.count == 16
    // Four broad sides, two ends, then four narrow sides. Decoration on the
    // broad faces keeps its face-local coordinates in either cross-section.
    for i in 0..<(beveled ? 10 : 6) {
      let narrow = i >= 6
      let axis = narrow ? 0 : i / 2
      let n: V3
      var outline: [CGPoint]?
      let f: [CGPoint]
      if narrow {
        let j = 2 * (i - 6) + 1, k = (j + 1) % 8
        let nx = i <= 7 ? 1.0 : -1.0, ny = (i == 7 || i == 8) ? 1.0 : -1.0
        n = (nx * s.axes[0] + ny * s.axes[1]) / sqrt(2)
        let distance = (s.extents.x + s.extents.y - cut) / sqrt(2)
        guard dot(eye, n) > distance else { continue }
        f = [p[j], p[k], p[k + 8], p[j + 8]]
      } else {
        n = s.axes[axis] * (i.isMultiple(of: 2) ? -1.0 : 1.0)
        guard dot(eye, n) > s.extents[axis] else { continue }
        if beveled && axis == 2 {
          let o = i == 4 ? 0 : 8
          outline = Array(p[o..<o + 8])
          f = [7, 1, 3, 5].map { j in .between(p[o + j], p[o + (j + 1) % 8], 0.5) }
        } else {
          f = (beveled ? chamferedSides[i] : faces[i]).map { p[$0] }
        }
      }
      func at(_ u: Double, _ h: Double) -> CGPoint {
        .between(.between(f[0], f[3], h), .between(f[1], f[2], h), u)
      }
      func band(_ lo: Double, _ hi: Double, _ rgb: Int, _ left: Double = 0, _ right: Double = 1) {
        fill(path([at(left, lo), at(right, lo), at(right, hi), at(left, hi)]), rgb)
      }
      func teeth(_ base: Double) -> CGPath {
        crownWall(base, at)
      }
      let dark = dot(n, light) <= pp.awayBelow
      func pigment(_ rgb: Int) -> Int {
        guard dark else { return rgb }
        func channel(_ shift: Int) -> Int {
          Int((Double((rgb >> shift) & 255) * 0.58 + Double((ink >> shift) & 255) * 0.42).rounded())
            << shift
        }
        return channel(16) | channel(8) | channel(0)
      }
      let end = axis == 2
      if king && i == 5 { continue }
      let face = king && !end ? teeth(0) : path(outline ?? f)
      let wood: Int =
        end
        ? (dark ? tones.endShade : tones.end)
        : (dark ? tones.shade : (dot(n, light) >= pp.topAbove ? tones.top : tones.light))
      fill(face, wood)
      if !stake {
        if !end {
          if !narrow && tall >= 26 {
            let top = king ? 0.6 : 1.0
            let count = king ? 3 : (tall >= 52 ? 4 : 2)
            let faceSeed = seed &+ UInt32(i * (king ? 7 : 101))
            for j in 0..<count {
              func hash(_ stride: Int) -> Double { woodHash(faceSeed &+ UInt32(j * stride)) }
              let u = 0.16 + 0.68 * (Double(j) + hash(17)) / Double(count)
              let lo = (0.06 + hash(29) * 0.18) * top
              let hi = (0.62 + hash(41) * 0.32) * top
              let grain = CGMutablePath()
              grain.move(to: at(u, lo))
              grain.addQuadCurve(
                to: at(u, hi), control: at(u + (hash(53) - 0.5) * 0.12, (lo + hi) / 2))
              stroke(grain, dark ? tones.grainShade : tones.grain, width * 0.5)
            }
          }
          if king {
            if let head = paint?.head { fill(teeth(0.66), pigment(head)) }
            band(0.66, 0.73, pp.kingMark)
            if tall >= 40 && !dark {
              stroke(path([at(0, 0.6), at(1, 0.6)], closed: false), pp.kingMark, width * 0.7)
              fill(path([at(0.5, 0.54), at(0.72, 0.47), at(0.5, 0.4), at(0.28, 0.47)]), pp.kingMark)
            }
          } else {
            if let team = item.team {
              if mono, team == "A" {
                monoTile(path([at(0, 0.05), at(1, 0.05), at(1, 0.13), at(0, 0.13)]), MonoLand.checker)
              } else if let b = lit?.band, let deep = lit?.bandDeep {
                band(0.05, 0.13, dark ? deep : b)
              } else {
                band(
                  0.05, 0.13,
                  team == "A" ? (dark ? 0xb98500 : 0xf2b705) : (dark ? 0x5e2777 : 0x8e44ad))
              }
            }
            for b in paint?.bands ?? [] { band(b.lo, b.hi, pigment(b.rgb)) }
          }
          if !narrow, let paint, !(king ? paint.emblem : paint.detail).isEmpty, tall >= (king ? 40 : 34), !king || !dark {
            let b = paint.bands[0]
            let lo = king ? 0.73 : b.lo
            let hi = king ? notch : b.hi
            let mid = (hi + lo) / 2
            let h = at(0.5, lo).distance(to: at(0.5, hi))
            let detail = pigment(king ? paint.emblemRgb : paint.detailRgb)
            let shape = king ? paint.emblem : paint.detail
            switch shape {
            case "cross":
              band(king ? lo : 0.76, hi, detail, 0.3, 0.4)
              if king { band(mid - 0.02, mid + 0.02, detail, 0.06, 0.94) }
            case "cheese":
              for (u, v, r) in [(0.2, 0.3, 0.09), (0.55, 0.62, 0.12), (0.8, 0.25, 0.07)] {
                let c = at(u, lo + (hi - lo) * v)
                fill(
                  CGPath(
                    ellipseIn: CGRect(
                      x: c.x - r * h, y: c.y - r * h, width: 2 * r * h, height: 1.6 * r * h),
                    transform: nil), detail)
              }
            case "wave":
              let wave = (0...12).map {
                at(0.08 + Double($0) * 0.07, mid + sin(Double($0) * 1.3) * (hi - lo) * 0.18)
              }
              stroke(path(wave, closed: false), detail, max(width * 0.7, h * 0.12))
            default:
              for u in king ? [0.5] : [0.25, 0.5, 0.75] {
                let c = at(u, mid)
                let count = shape == "northstar" ? 8 : 10
                let star = (0..<count).map { j in
                  let a = Double(j) * 2 * .pi / Double(count) - .pi / 2
                  let r = h * (j.isMultiple(of: 2) ? 0.37 : 0.15)
                  return CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
                }
                fill(path(star), detail)
              }
            }
          }
        } else if let paint, i == 5 {
          fill(face, pigment(paint.bands[0].rgb))
        } else if tall >= 34 {
          for radius in [0.19, 0.36] {
            let ring = (0..<18).map { j in
              let a = Double(j) * .pi / 9
              return at(0.5 + radius * cos(a), 0.5 + radius * sin(a))
            }
            stroke(path(ring), pp.isDay || !dark ? tones.ring : tones.grainShade, width * 0.45)
          }
        }
        if !narrow && !king && !dark && tall >= 46 {
          let center = at(0.5, 0.5)
          stroke(path((outline ?? f).map { .between($0, center, 0.07) }), lit?.bevel ?? tones.bevel, width * 0.55)
        }
      }
      if !beveled || tall >= 40 || end { stroke(face, edge, width * (king ? 1 : 0.55)) }
    }
    if !king {
      // The clip keeps the inside half of the stroke.
      if let boundary { stroke(boundary, edge, width * 2) }
      else { stroke(path(hull(p)), edge, width) }
    }
  }

  // Circular cross sections in world space. A baton is plain wood in every set,
  // with no bands (Jamie, 2026-11-20: "Batons are always plain and never
  // changed for the set."); the end cap shows its turn in flight.
  private func baton(_ s: Solid, width: Double, paint pp: PiecePaint) {
    let tones = pp.batonWood ?? pp.wood
    let c = s.piece.center
    let axis = s.axes[2]
    func section(_ t: Double, radius: Double) -> [CGPoint] {
      let center = c + axis * ((t - 0.5) * (2 * s.extents.z))
      return (0..<24).compactMap { i in
        let a = Double(i) * .pi / 12
        return projection.project(center + (s.axes[0] * cos(a) + s.axes[1] * sin(a)) * radius)
      }
    }
    let a = section(0, radius: s.extents.x)
    let b = section(1, radius: s.extents.x)
    let body = path(hull(a + b))
    fill(body, tones.light)
    let eye = simd_normalize(projection.c.eye - c)
    let normal = cross(axis, eye)
    if simd_length(normal) > 1e-8 {
      let side = simd_normalize(normal) * (dot(normal, light) > 0 ? -s.extents.x : s.extents.x)
      func edge(_ t: Double, _ r: Double) -> V3 { c + axis * ((t - 0.5) * (2 * s.extents.z)) + side * r }
      fill(poly([edge(0, 0.25), edge(1, 0.25), edge(1, 1), edge(0, 1)]), pp.batonShade ?? pp.outline, alpha: 0.32)
    }
    let projectedRadius = s.extents.x * projection.c.f * projection.k / s.depth
    if projectedRadius > 3 && simd_length(normal) > 1e-8 {
      let side = simd_normalize(normal) * (dot(normal, light) > 0 ? s.extents.x / 2 : -s.extents.x / 2)
      stroke(
        line(c - axis * s.extents.z + side, c + axis * s.extents.z + side), tones.bevel,
        max(width * 0.6, projectedRadius * 0.18))
    }
    stroke(body, pp.outline, width)
    let t = dot(axis, eye) > 0 ? 1.0 : 0
    let cap = path(t == 1 ? b : a)
    fill(cap, tones.end)
    stroke(cap, pp.outline, width * 0.7)
    if projectedRadius > 6 {
      for r in [0.35, 0.68] { stroke(path(section(t, radius: s.extents.x * r)), tones.ring, width * 0.45) }
    }
  }
}

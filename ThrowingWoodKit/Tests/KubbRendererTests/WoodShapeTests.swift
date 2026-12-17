import Foundation
import KubbEngine
import Testing
import simd

@testable import KubbRenderer

/// The headset's pieces (WoodShape.swift, the engine's models from kubb-engine core/wood):
/// each one block of wood, the engine's shape to the millimetre, closed and wound outward in
/// the spatial frame, with its paint a picture on that one surface
/// (Jamie, 2026-12-04: the Vision Pro's kubbs and king were a box with painted slabs laid
/// over it, the king's head flickering where two tops met, and the batons cut square).
struct WoodShapeTests {
  private func extent(_ m: WoodMesh) -> (lo: SIMD3<Float>, hi: SIMD3<Float>) {
    m.positions.reduce((SIMD3<Float>(repeating: .infinity), SIMD3<Float>(repeating: -.infinity))) {
      (simd_min($0.0, $1), simd_max($0.1, $1))
    }
  }

  /// Every triangle faces away from the middle (the shapes are convex), and none is
  /// degenerate.
  private func woundOutward(_ m: WoodMesh) -> Bool {
    stride(from: 0, to: m.indices.count, by: 3).allSatisfy { i in
      let a = m.positions[Int(m.indices[i])], b = m.positions[Int(m.indices[i + 1])]
      let c = m.positions[Int(m.indices[i + 2])]
      let n = simd_cross(b - a, c - a)
      return simd_length(n) > 1e-12 && simd_dot(n, (a + b + c) / 3) > 0
    }
  }

  /// A closed surface: every edge of a triangle is met, the other way round, by exactly
  /// one other triangle (no gap, no slab laid over another).
  private func closed(_ m: WoodMesh) -> Bool {
    func key(_ p: SIMD3<Float>) -> String {
      "\(Int((p.x * 1e5).rounded())),\(Int((p.y * 1e5).rounded())),\(Int((p.z * 1e5).rounded()))"
    }
    var edges: [String: Int] = [:]
    for i in stride(from: 0, to: m.indices.count, by: 3) {
      let t = (0..<3).map { key(m.positions[Int(m.indices[i + $0])]) }
      for k in 0..<3 where t[k] != t[(k + 1) % 3] { edges["\(t[k]) \(t[(k + 1) % 3])", default: 0] += 1 }
    }
    return edges.allSatisfy { e, n in
      let ends = e.split(separator: " ")
      return n == 1 && edges["\(ends[1]) \(ends[0])"] == 1
    }
  }

  private func piece(_ kind: String, _ set: String = "usa", _ look: String = "day", _ team: String? = "A") throws -> WoodPiece {
    try WoodPiece.load(kind: kind, set: set, look: look, team: team)
  }

  /// u at the middle of the block's first chamfer and of its first face (the engine's
  /// layout, core/wood `wood.layout`: faces and chamfers at their true widths round the
  /// piece). Since engine 3.2 a block's long edges are rounded (`sideRadius`), each a
  /// quarter circle round the piece where the 3.1 bevel was a flat cut.
  private func corner(_ p: WoodPiece) -> (chamfer: Float, face: Float) {
    let w = Float(p.size["w"]!)
    let c: Float, ch: Float
    if let r = p.size["sideRadius"] {
      c = Float(r)
      ch = c * .pi / 2
    } else {
      c = Float(p.size["bevel"]!)
      ch = c * Float(2).squareRoot()
    }
    let f = w - 2 * c, total = 4 * (f + ch)
    return ((f + ch / 2) / total, f / 2 / total)
  }

  @Test func aKubbAndTheKingAreTheEnginesBoxes() throws {
    let specs = try PieceSpecs.load()
    for (name, k) in [("kubb", specs.kubb), ("king", specs.king)] {
      let w = Float(2 * k.hx), h = Float(2 * k.hz)
      let model = try piece(name)
      let m = model.mesh
      let (lo, hi) = extent(m)
      #expect(abs(hi.x - w / 2) < 1e-6 && abs(lo.x + w / 2) < 1e-6)
      #expect(abs(hi.z - w / 2) < 1e-6 && abs(lo.z + w / 2) < 1e-6)
      // standing: the long axis is the spatial frame's up
      #expect(abs(hi.y - h / 2) < 1e-6 && abs(lo.y + h / 2) < 1e-6)
      #expect(woundOutward(m))
      #expect(closed(m))
      // the long edges rounded as the engine rounds them (engine 3.2's `sideRadius`, 6 mm,
      // docs/PIECES.md; the 3.1 bevel was a flat 7 mm cut): no point beyond the quarter
      // circle's middle, w - r (2 - sqrt 2) in |x| + |z|
      let r = Float(try #require(model.size["sideRadius"]))
      #expect(r > 0 && k.bevel == 0)
      #expect(m.positions.allSatisfy { abs($0.x) + abs($0.z) <= w - r * (2 - Float(2).squareRoot()) + 1e-6 })
      // one foot, flat; a kubb's top flat too, the king's carved into its crown (1.13.6),
      // every facet of it facing up
      for i in stride(from: 0, to: m.indices.count, by: 3) where m.parts[i / 3] != 0 {
        let n = m.normals[Int(m.indices[i])]
        if m.parts[i / 3] == 1 && name == "king" {
          #expect(n.y > 0)
        } else {
          #expect(abs(n.y - (m.parts[i / 3] == 1 ? 1 : -1)) < 1e-6)
        }
      }
    }
  }

  @Test func aBatonIsTheEnginesWithRoundedRims() throws {
    let specs = try PieceSpecs.load()
    let b = specs.baton
    let rim = Float(b.rim > 0 ? b.rim : specs.batonRim)
    let m = try piece("baton").mesh
    let (lo, hi) = extent(m)
    #expect(abs(hi.y - Float(b.length) / 2) < 1e-6 && abs(lo.y + Float(b.length) / 2) < 1e-6)
    #expect(abs(hi.x - Float(b.radius)) < 1e-5 && abs(lo.x + Float(b.radius)) < 1e-5)
    #expect(woundOutward(m))
    #expect(closed(m))
    // no sharp end: where the side meets an end, the rim curves back by the rim's radius
    let end = m.positions.filter { abs($0.y - Float(b.length) / 2) < 1e-6 }
    let widest = end.map { simd_length(SIMD2($0.x, $0.z)) }.max() ?? 0
    #expect(abs(widest - (Float(b.radius) - rim)) < 1e-5)
  }

  @Test func paintIsAPictureNeverASolid() throws {
    let usa = try piece("kubb")
    // the meshes have three parts at most, whatever the set
    #expect(Set(usa.mesh.parts) == [0, 1, 2])
    // USA: the blue head at the top, the two red bands below it, wood at the foot
    #expect(usa.light == .lit)
    #expect(usa.sides.at(u: 0.1, v: 0.9) == 0x1f3a7a)
    #expect(usa.sides.at(u: 0.1, v: 0.73) == 0xc8102e)
    #expect(usa.sides.at(u: 0.1, v: 0.3) == 0xdcb47e)
    #expect(usa.top?.at(u: 0.5, v: 0.5) == 0x1f3a7a)
    #expect(usa.foot?.at(u: 0.5, v: 0.5) == 0xdcb47e)
    // the picture's first row is the top (v = 1): the head band is in the top rows
    #expect(usa.sides.pixels[0] == 0x1f)
    // Classic is plain wood
    #expect(try piece("kubb", "classic").sides.at(u: 0.1, v: 0.9) == 0xdcb47e)
  }

  @Test func theKingsCrownIsCarvedAndPainted() throws {
    let king = try piece("king", "classic", "day", nil)
    let specs = try PieceSpecs.load()
    let h = Float(2 * specs.king.hz)
    // carved: its points reach the top, its notches are cut down 0.073 of its height (1.13.8)
    let top = king.mesh.positions.filter { $0.y > h / 2 - 0.2 * h }.map(\.y)
    #expect(abs((top.max() ?? 0) - h / 2) < 1e-6)
    #expect(abs((top.min() ?? 0) - (h / 2 - 0.073 * h)) < 1e-4)
    // painted gold from the notches' bottom up, the carved top gold, the rest wood
    let gold = 0xc9a227
    #expect(king.sides.at(u: 0.3, v: 0.95) == gold)
    #expect(king.sides.at(u: 0.3, v: 0.8) == 0xdcb47e)
    #expect(king.top?.at(u: 0.5, v: 0.5) == gold)
    #expect(king.foot?.at(u: 0.05, v: 0.05) == 0xdcb47e)
  }

  /// The stake is the engine's too (1.13.8): a turned post as tall as it stands, in the
  /// scene's stake tones.
  @Test func theStakeIsTheEngines() throws {
    let stake = try WoodPiece.load(kind: "stake", set: "classic", look: "day", team: nil)
    #expect(stake.kind == "stake")
    let ys = stake.mesh.positions.map(\.y)
    #expect(abs(((ys.max() ?? 0) - (ys.min() ?? 0)) - 0.15) < 1e-3)
    #expect(stake.top == nil)
  }

  /// The pitch's lines (`wood.field`) and the sets' names (`wood.sets`) are read, not typed.
  @Test func theLinesAndTheNamesAreTheEngines() {
    let plain = PitchField.plain
    #expect(plain.halfWidth == 2.5 && plain.length == 8 && plain.center == 4)
    #expect(plain.stakes.count == 6)
    // the outline, then the centre line's dashes
    #expect(plain.lines.count > 4 && plain.lines.dropFirst(4).allSatisfy { $0.y0 == 4 && $0.y1 == 4 })
    let adv = PitchField.field(advantageY: 2, kidY: nil)
    #expect(adv.lines.contains { $0.y0 == 2 } && adv.lines.count > plain.lines.count)
    #expect(Paint.order.first == "classic")
    // the flat king's notches are measured from the engine's king (wood.crownCut 0.073)
    #expect(abs(kingNotch - (1 - 0.073)) < 1e-4)
    #expect(SpatialPalette.setName("usa") == "USA" && SpatialPalette.setName("nasa") == "NASA")
    #expect(SpatialPalette.setName("unknown") == "unknown")
  }

  @Test func scenesPaintTheirEdgesOnTheChamfers() throws {
    let bw = try piece("kubb", "usa", "bw")
    let (chamfer, face) = corner(bw)
    #expect(bw.light == .unlit)
    #expect(bw.sides.at(u: chamfer, v: 0.5) == 0x000000)
    #expect(bw.sides.at(u: face, v: 0.5) == 0xffffff)
    let neon = try piece("kubb", "usa", "neon", "B")
    #expect(neon.light == .unlit)
    #expect(neon.sides.at(u: chamfer, v: 0.5) == SpatialPalette.technoTeam["B"])
    #expect(neon.sides.at(u: face, v: 0.5) != SpatialPalette.technoTeam["B"])
    let baton = try piece("baton", "usa", "neon")
    #expect(baton.sides.width == 4 && baton.top == nil)
  }
}

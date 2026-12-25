import CoreGraphics
import Foundation
import KubbEngine
import simd

/// The material contours on the sampled surface. Split a triangle at each tone
/// it crosses so a change in grit follows the field, without a visible grid.
final class GroundMaterial {
  // NSCache synchronizes access to the material for each match's immutable ground.
  nonisolated(unsafe) private static let cache: NSCache<PitchGround, GroundMaterial> = {
    let cache = NSCache<PitchGround, GroundMaterial>()
    cache.countLimit = 4
    return cache
  }()

  static func drawing(_ ground: PitchGround) -> GroundMaterial {
    if let drawing = cache.object(forKey: ground) { return drawing }
    let drawing = GroundMaterial(ground)
    cache.setObject(drawing, forKey: ground)
    return drawing
  }

  struct Face {
    let corners: Range<Int>
    let tone: Int
  }
  struct Patch {
    let faces: [Face]
    let contours: [Face]
    let vertices: [Int]
  }
  let vertices: [V3]
  let patches: [Patch]
  let indices: [Int]
  let levels: Int

  // Much of a throw plays with a fixed camera. Its projected contours change
  // only when the camera, its fit or the pitch's facing changes.
  private struct ProjectionKey: Equatable {
    let eye, right, up, forward: V3
    let principal: V2
    let focal: Double
    let turned: Bool

    init(_ projection: PitchProjection) {
      eye = projection.c.eye
      right = projection.c.right
      up = projection.c.up
      forward = projection.c.forward
      principal = projection.principal
      focal = projection.k * projection.c.f
      turned = projection.turned
    }
  }
  private let projectionLock = NSLock()
  private var lastProjection: (key: ProjectionKey, paths: [CGPath])?

  private init(_ g: PitchGround) {
    levels = 4
    typealias Sample = SIMD4<Double>
    var faces: [Face] = []
    var vertices: [V3] = []
    var indices: [Int] = []
    var ids: [V3: Int] = [:]
    func save(_ points: [Sample], _ tone: Int) {
      guard points.count >= 3, tone != 0 else { return }
      let start = indices.count
      for p in points {
        let vertex = V3(p.x, p.y, p.z)
        if let id = ids[vertex] { indices.append(id) }
        else {
          ids[vertex] = vertices.count
          indices.append(vertices.count)
          vertices.append(vertex)
        }
      }
      faces.append(Face(corners: start..<indices.count, tone: tone))
    }
    func triangle(_ a: Sample, _ b: Sample, _ c: Sample) {
      var upper = [a, b, c]
      let low = Int(floor(min(a.w, b.w, c.w)))
      let high = Int(floor(max(a.w, b.w, c.w)))
      for tone in low..<high {
        let level = Double(tone + 1)
        var below: [Sample] = []
        var above: [Sample] = []
        var previous = upper.last!
        for point in upper {
          if (point.w < level) != (previous.w < level) {
            // Always intersect the shared edge in the same direction on both faces.
            let (lo, hi) = previous.w < point.w ? (previous, point) : (point, previous)
            let edge = lo + (hi - lo) * ((level - lo.w) / (hi.w - lo.w))
            below.append(edge)
            above.append(edge)
          }
          if point.w < level { below.append(point) } else { above.append(point) }
          previous = point
        }
        save(below, tone)
        upper = above
      }
      save(upper, high)
    }
    GroundMesh.triangles(g, emit: triangle)
    // Adjacent faces of one tone share edges. Remove opposite pairs once so Quartz
    // fills the contours, including holes, instead of rasterizing every triangle.
    // Keep small patches so only patches that cross the eye's near plane need
    // per-face clipping (the clipped faces contribute a new boundary there).
    let tiles = Dictionary(grouping: faces) { face in
      let p = vertices[indices[face.corners.lowerBound]]
      return SIMD2<Int>(Int(floor(p.x / 2)), Int(floor(p.y / 2)))
    }
    self.patches = tiles.values.map { faces in
      let used = Set(faces.flatMap { indices[$0.corners] })
      let contours = Dictionary(grouping: faces, by: \.tone).flatMap { tone, group in
        Self.contours(of: group, tone: tone, indices: &indices)
      }
      return Patch(faces: faces, contours: contours, vertices: Array(used))
    }
    self.vertices = vertices
    self.indices = indices
  }

  /// The nonzero winding rule counts each directed edge. Cancelling its reverse
  /// preserves the winding at every pixel, including at holes and touching rings.
  private static func contours(of faces: [Face], tone: Int, indices: inout [Int]) -> [Face] {
    var balance: [SIMD2<Int>: Int] = [:]
    for face in faces {
      var a = indices[face.corners.upperBound - 1]
      for b in indices[face.corners] {
        if a != b {
          let edge = SIMD2(min(a, b), max(a, b))
          let count = balance[edge, default: 0] + (a < b ? 1 : -1)
          balance[edge] = count == 0 ? nil : count
        }
        a = b
      }
    }

    var outgoing: [Int: [Int]] = [:]
    for (edge, count) in balance {
      let (start, end) = count > 0 ? (edge.x, edge.y) : (edge.y, edge.x)
      outgoing[start, default: []].append(contentsOf: repeatElement(end, count: abs(count)))
    }
    var rings: [Face] = []
    while let start = outgoing.first?.key {
      let offset = indices.count
      var vertex = start
      // Each original face was closed. Each surviving arrival has a departure.
      repeat {
        indices.append(vertex)
        let next = outgoing[vertex]!.removeLast()
        if outgoing[vertex]!.isEmpty { outgoing[vertex] = nil }
        vertex = next
      } while vertex != start
      rings.append(Face(corners: offset..<indices.count, tone: tone))
    }
    return rings
  }

  func paths(in projection: PitchProjection) -> [CGPath] {
    let key = ProjectionKey(projection)
    if let cached = projectionLock.withLock({ lastProjection }), cached.key == key {
      return cached.paths
    }
    let paths = project(in: projection)
    projectionLock.withLock { lastProjection = (key, paths) }
    return paths
  }

  private func project(in projection: PitchProjection) -> [CGPath] {
    let bands = (0..<(2 * levels)).map { _ in CGMutablePath() }
    let view = vertices.map { p in
      projection.view(projection.turned ? V3(-p.x, 8 - p.y, p.z) : p)
    }
    let near = PitchProjection.near
    let screen = view.map { $0.z >= near ? projection.screen($0) : .zero }
    var shape: [CGPoint] = []
    for patch in patches {
      let crosses = patch.vertices.contains { view[$0].z < near }
      if crosses && !patch.vertices.contains(where: { view[$0].z >= near }) { continue }
      for face in crosses ? patch.faces : patch.contours {
        shape.removeAll(keepingCapacity: true)
        if crosses {
          var a = view[indices[face.corners.upperBound - 1]]
          for i in face.corners {
            let k = indices[i], b = view[k]
            if (a.z >= near) != (b.z >= near) {
              shape.append(projection.screen(a + (b - a) * ((near - a.z) / (b.z - a.z))))
            }
            if b.z >= near { shape.append(screen[k]) }
            a = b
          }
        } else {
          for i in face.corners { shape.append(screen[indices[i]]) }
        }
        if shape.count >= 3 {
          let path = bands[face.tone + levels]
          path.addLines(between: shape)
          path.closeSubpath()
        }
      }
    }
    return bands
  }
}

extension Painter {
  /// The ground's own tones, or nil where it is the same everywhere (the Beach, the Court,
  /// Techno, the speedway) and in black and white.
  private var patchedGround: PitchGround? {
    guard let ground = projection.terrain, ground.patched, !mono else { return nil }
    return ground
  }

  /// The pitch, on the ground round it (`rough`): where the ground has patches they cover
  /// everything out to the end of the engine's samples, and a pitch's stripes are drawn only
  /// where there are none, or on the Tournament's grass (the web's terrain.js and world.js).
  func patchedPitch(pitch: Int, rough: Int, stripe: Int?, always: Bool, alpha: Double = 1) {
    let ground = patchedGround
    if let g = ground {
      let far = V2(g.x0 + Double(g.nx - 1) * g.step, g.y0 + Double(g.ny - 1) * g.step)
      fill(quad(g.x0, g.y0, far.x, far.y), rough)
    }
    fill(quad(-2.5, 0, 2.5, 8), pitch, alpha: alpha)
    if let stripe, always || ground == nil {
      for x in [-2.5, -0.5, 1.5] { fill(quad(x, 0, x + 1, 8), stripe) }
    }
    guard let g = ground else { return }
    paintTerrainContours(GroundMaterial.drawing(g))
    if g.scene == "mars" { dust(g) }
  }

  /// Mars's short streaks of dust, two in every sample's square.
  private func dust(_ g: PitchGround) {
    let marks = CGMutablePath(), side = projection.turned ? -1.0 : 1.0
    func at(_ x: Double, _ y: Double) -> V3 { side < 0 ? V3(-x, 8 - y, 0) : V3(x, y, 0) }
    for j in 0..<(g.ny - 1) {
      for i in 0..<(g.nx - 1) {
        for n in 0..<2 {
          let seed = (g.seed ?? 0) + 103 * (j * g.nx + i) + n * 13
          func roll(_ k: Int) -> Double { woodHash(UInt32(truncatingIfNeeded: seed + k)) }
          let x = g.x0 + (Double(i) + 0.5 + roll(0) - 0.5) * g.step
          let y = g.y0 + (Double(j) + 0.5 + roll(1) - 0.5) * g.step
          let w = 0.017 + 0.027 * roll(2)
          guard let a = projection.project(at(x, y)), let b = projection.project(at(x + w, y + w * 0.2)),
            a.x >= 0, a.x <= projection.size.width, a.y >= 0, a.y <= projection.size.height
          else { continue }
          marks.move(to: a)
          marks.addLine(to: b)
        }
      }
    }
    stroke(marks, 0x693e30, 0.48 * projection.k, alpha: 0.42)
  }

  func paintTerrainContours(_ material: GroundMaterial) {
    let paths = material.paths(in: projection)
    ctx.saveGState()
    ctx.setShouldAntialias(false)
    for (i, band) in paths.enumerated() where !band.isEmpty {
      // each tone is three levels of every channel lighter or darker, whatever is under it
      let tone = i - material.levels, step = abs(tone) * 3
      ctx.setBlendMode(tone > 0 ? .plusLighter : .difference)
      fill(band, step << 16 | step << 8 | step)
    }
    ctx.restoreGState()
  }
}

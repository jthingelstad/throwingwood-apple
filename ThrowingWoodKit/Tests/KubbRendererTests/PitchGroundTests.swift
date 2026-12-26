import CoreGraphics
import Foundation
import ImageIO
import KubbEngine
import XCTest

@testable import KubbRenderer

final class PitchGroundTests: XCTestCase {
  struct Fixture: Decodable {
    let A, B: PitchScene
    let ground: PitchGround
    let camera: Camera
  }

  private func fixture(_ scene: String) throws -> Fixture {
    let url = try XCTUnwrap(
      Bundle.module.url(forResource: scene, withExtension: "json", subdirectory: "Fixtures/ground"))
    return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
  }

  func testMaterialContoursHaveExactlyTheOriginalOrientedBoundaries() throws {
    struct Beach: Decodable { let ground: PitchGround }
    let url = try XCTUnwrap(Bundle.module.url(forResource: "beach", withExtension: "json", subdirectory: "Fixtures/ground"))
    let ground = try JSONDecoder().decode(Beach.self, from: Data(contentsOf: url)).ground
    let material = GroundMaterial.drawing(ground)
    // Every edge of a tone contributes to its winding, including hole boundaries.
    func boundary(_ faces: [GroundMaterial.Face]) -> [SIMD3<Int>: Int] {
      var counts: [SIMD3<Int>: Int] = [:]
      for face in faces {
        let corners = material.indices[face.corners]
        for (a, b) in zip(corners, corners.dropFirst() + [corners.first!]) where a != b {
          counts[SIMD3(face.tone, min(a, b), max(a, b)), default: 0] += a < b ? 1 : -1
        }
      }
      return counts.filter { $0.value != 0 }
    }

    var faceCorners = 0, contourCorners = 0
    for patch in material.patches {
      XCTAssertEqual(boundary(patch.faces), boundary(patch.contours))
      faceCorners += patch.faces.reduce(0) { $0 + $1.corners.count }
      contourCorners += patch.contours.reduce(0) { $0 + $1.corners.count }
    }
    XCTAssertLessThan(contourCorners, faceCorners)
  }

  func testWorldLineRetainsHeightAboveSampledGround() throws {
    let f = try fixture("mars")
    var scene = f.A
    scene.terrain = f.ground
    let projection = scene.projection(CGSize(width: 640, height: 384), f.camera)
    let ctx = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
      bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let painter = Painter(ctx: ctx, projection: projection)
    let foot = projection.surfacePoint(V3(0, 4, 0)), top = foot + V3(0, 0, 1.35)
    let world = painter.line(foot, top)
    XCTAssertEqual(world.currentPoint, try XCTUnwrap(projection.project(top)))
    XCTAssertGreaterThan(world.boundingBoxOfPath.height, 1)
    XCTAssertEqual(painter.groundLine(foot, top).currentPoint, try XCTUnwrap(projection.project(foot)))
  }

  func testPitchCoordinatesAndTap() throws {
    let f = try fixture("mars")
    let g = f.ground
    XCTAssertEqual(g.obstacles?.count, 5)
    let size = CGSize(width: 640, height: 384)
    for side in ["A", "B"] {
      var scene = side == "A" ? f.A : f.B
      scene.terrain = g
      scene.frameSide = side
      let p = scene.projection(size, f.camera)
      // Pick an asymmetric wire sample and invert its projected screen position.
      let i = 4
      let j = 17
      let x = g.x0 + Double(i) * g.step
      let y = g.y0 + Double(j) * g.step
      let at = V3(side == "A" ? x : -x, side == "A" ? y : 8 - y, Double(g.h[j * g.nx + i]) / 1000)
      XCTAssertEqual(p.height(at.x, at.y), at.z, accuracy: 1e-12)
      let preview = MatchNeed.Pose(x: at.x, y: at.y, angle: 0, standing: true).piece(id: "a1")
      XCTAssertEqual(preview.placed(in: p).z, at.z + 0.075, accuracy: 1e-12)
      let item = try XCTUnwrap(scene.items.first)
      XCTAssertEqual(item.placed(in: p).z, item.z)
      let landed = try XCTUnwrap(p.ground(try XCTUnwrap(p.project(at))))
      XCTAssertEqual(landed.x, at.x, accuracy: 1e-7)
      XCTAssertEqual(landed.y, at.y, accuracy: 1e-7)
      let rock = try XCTUnwrap(g.obstacles?.first)
      XCTAssertEqual(
        scene.fixtureCenter(rock),
        V3(side == "A" ? rock.x : -rock.x, side == "A" ? rock.y : 8 - rock.y, rock.z))
      scene.wide = true
      XCTAssertEqual(scene.fixtureCenter(rock), V3(rock.x, rock.y, rock.z))
      scene.heldRaise = true
      XCTAssertEqual(scene.fixtureCenter(rock).x, side == "A" ? rock.x : -rock.x)
    }
  }

  /// The ground is the coarse grid alone from engine 1.10.0 (no fine patches: the pitch
  /// does not change during a match). A point on it lies where it is drawn and tapped,
  /// from either end.
  func testBeachHeightsFromBothEnds() throws {
    struct Beach: Decodable { let ground: PitchGround, scene: PitchScene }
    let url = try XCTUnwrap(Bundle.module.url(forResource: "beach", withExtension: "json", subdirectory: "Fixtures/ground"))
    let f = try JSONDecoder().decode(Beach.self, from: Data(contentsOf: url))
    let g = f.ground
    let x = g.x0 + 20.25 * g.step, y = g.y0 + 30.75 * g.step
    let s = g.surface(x: x, y: y)
    XCTAssertEqual(s.height, g.height(x: x, y: y), accuracy: 1e-12)
    for side in ["A", "B"] {
      var scene = f.scene
      scene.frameSide = side
      scene.terrain = g
      let camera = FreeCam.lookAt(px: 0, py: -3, pz: 2, tx: 0, ty: 4, tz: 0, f: 280, cx: 200, cy: 120)
      let projection = scene.projection(CGSize(width: 800, height: 480), camera)
      let at = V3(side == "A" ? x : -x, side == "A" ? y : 8 - y, s.height)
      let actor = MatchNeed.Pose(x: at.x, y: at.y, angle: 0, standing: true).piece(id: "a1")
      XCTAssertEqual(actor.placed(in: projection).z, at.z + 0.075, accuracy: 1e-12)
      let screen = try XCTUnwrap(projection.project(at))
      let tap = try XCTUnwrap(projection.ground(screen))
      XCTAssertEqual(tap.x, at.x, accuracy: 1e-7)
      XCTAssertEqual(tap.y, at.y, accuracy: 1e-7)
    }
  }

  func testBeachMeshSharesEveryInteriorEdge() throws {
    struct Beach: Decodable { let ground: PitchGround }
    let url = try XCTUnwrap(Bundle.module.url(forResource: "beach", withExtension: "json", subdirectory: "Fixtures/ground"))
    let g = try JSONDecoder().decode(Beach.self, from: Data(contentsOf: url)).ground
    struct Edge: Hashable {
      let a, b: SIMD3<Double>
      init(_ p: GroundMesh.Vertex, _ q: GroundMesh.Vertex) {
        let v = SIMD3(p.x, p.y, p.z), w = SIMD3(q.x, q.y, q.z)
        (a, b) = (v.x < w.x || (v.x == w.x && v.y < w.y)) ? (v, w) : (w, v)
      }
    }
    var counts: [Edge: Int] = [:]
    var area = 0.0
    GroundMesh.triangles(g) { a, b, c in
      let twice = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
      XCTAssertGreaterThan(twice, 0)
      area += twice / 2
      for e in [Edge(a, b), Edge(b, c), Edge(c, a)] { counts[e, default: 0] += 1 }
    }
    let right = g.x0 + Double(g.nx - 1) * g.step, far = g.y0 + Double(g.ny - 1) * g.step
    XCTAssertEqual(area, (right - g.x0) * (far - g.y0), accuracy: 1e-8)
    for (edge, count) in counts {
      let boundary = (edge.a.x == edge.b.x && [g.x0, right].contains(edge.a.x))
        || (edge.a.y == edge.b.y && [g.y0, far].contains(edge.a.y))
      XCTAssertEqual(count, boundary ? 1 : 2)
    }
  }

  func testDefaultPracticePitchCanOmitItsScene() throws {
    let data = Data(#"{"flat":true,"x0":0,"y0":0,"step":1,"nx":2,"ny":2,"bottom":0,"top":0,"h":[0,0,0,0],"hard":[0,0,0,0],"thick":[0,0,0,0],"slopeX":[0,0,0,0],"slopeY":[0,0,0,0]}"#.utf8)
    let ground = try JSONDecoder().decode(PitchGround.self, from: data)
    XCTAssertNil(ground.scene)
    XCTAssertEqual(ground.height(x: 1, y: 1), 0)
  }

  func testScenePostcardsUseTheirOwnSurfaceAndSet() throws {
    let scene = try fixture("court").A
    for (id, surface, set) in [("mars", Surface.regolith, "nasa"), ("court", .foam, "classic"), ("snow", .snow, "minnesota")] {
      let card = scene.dressed(id)
      XCTAssertEqual(SceneID.shown(id), id)
      XCTAssertEqual(card.surface, surface)
      XCTAssertEqual(card.set, set)
    }
    XCTAssertNotNil(SceneEffects(look: "snow", reduced: true))
    XCTAssertNotNil(SceneEffects(look: "minnesota", reduced: true))
  }

  func testCourtBoardSurvivesNearPlaneClipping() throws {
    let f = try fixture("court")
    var s = f.A
    s.terrain = f.ground
    let camera = FreeCam.lookAt(px: 0, py: 1, pz: 1.5, tx: -3.5, ty: 5, tz: 0, f: 260, cx: 200, cy: 120)
    let p = s.projection(CGSize(width: 400, height: 240), camera)
    let box = try XCTUnwrap(f.ground.obstacles?.first { $0.id == "board1" })
    let piece = Piece(id: box.id, kind: box.kind, team: nil, x: box.x, y: box.y, z: box.z, qw: 1, qx: 0, qy: 0, qz: 0)
    let shape = Solid(piece, camera, halfSize: V3(box.hx, box.hy, box.hz))
    XCTAssertTrue(shape.corners.contains { p.project($0) == nil })
    XCTAssertNotNil(Projected(shape, p))
  }

  func testSuppliedStakesFollowLocalGroundFromBothEnds() throws {
    let field = try fixture("mars")
    for side in ["A", "B"] {
      var scene = side == "A" ? field.A : field.B
      scene.terrain = field.ground
      scene.frameSide = side
      let size = CGSize(width: 640, height: 384)
      let projection = scene.projection(size, field.camera)
      let supplied = scene.items.filter { $0.kind == "stake" }
      XCTAssertEqual(supplied.count, 6)
      XCTAssertTrue(supplied.contains { abs(projection.height($0.x, $0.y)) > 0.001 })
      for stake in supplied {
        let fitted = stake.placed(in: projection)
        XCTAssertEqual(fitted.z, 0.075 + projection.height(stake.x, stake.y), accuracy: 1e-12)
        XCTAssertEqual(fitted.placed(in: projection).z, fitted.z)
      }
      func pixels(_ scene: PitchScene) throws -> Data {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 640, height: 384, bitsPerComponent: 8,
          bytesPerRow: 640 * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        PitchRenderer.draw(in: ctx, size: size, camera: field.camera, scene: scene, reduced: true)
        return Data(bytes: try XCTUnwrap(ctx.data), count: ctx.height * ctx.bytesPerRow)
      }
      let original = try pixels(scene)
      scene.items.removeAll { $0.kind == "stake" }
      XCTAssertTrue(try original == pixels(scene), "Supplied and fallback stakes in frame \(side)")
    }
  }

  func testPracticeUsesSampledGround() throws {
    let current = try Engine(appVersion: "test")
    _ = try current.call("new", json: #"{"mode":"practice"}"#)
    XCTAssertNotNil(try current.pitchGround())
  }

  func testRoverTracksOnlyTheRecordedPiecesAndParksUnderReducedMotion() throws {
    let field = try fixture("mars")
    var scene = field.A
    scene.terrain = field.ground
    // A spent baton is first in the item list during this kubb throw.
    let baton = Piece(id: "spent", kind: "baton", team: nil, x: 1, y: 2, z: 0.03,
      qw: 1, qx: 0, qy: 0, qz: 0)
    let kubb = Piece(id: "drilled", kind: "kubb", team: nil, x: -4.35, y: 6.4, z: 3,
      qw: 1, qx: 0, qy: 0, qz: 0)
    scene.items = [baton, kubb] + scene.items
    scene.projectileIds = ["spent", "drilled"]
    XCTAssertEqual(scene.projectileCentre, (baton.center + kubb.center) / 2)
    scene.projectileIds = ["missing", "drilled"]
    XCTAssertEqual(scene.projectileCentre, kubb.center)
    let size = CGSize(width: 480, height: 288)
    let camera = FreeCam.lookAt(px: -3.1, py: 3.2, pz: 1.6, tx: -4.35, ty: 7.4, tz: 0.9,
      f: 285, cx: 200, cy: 120)
    func render(_ reduced: Bool) throws -> Data {
      let ctx = try XCTUnwrap(CGContext(data: nil, width: 480, height: 288,
        bitsPerComponent: 8, bytesPerRow: 480 * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      ctx.translateBy(x: 0, y: size.height)
      ctx.scaleBy(x: 1, y: -1)
      PitchRenderer.draw(in: ctx, size: size, camera: camera, scene: scene, reduced: reduced)
      return Data(bytes: try XCTUnwrap(ctx.data), count: ctx.bytesPerRow * ctx.height)
    }
    let tracking = try render(false)
    let parked = try render(true)
    XCTAssertFalse(tracking == parked)
    scene.projectileIds = nil
    XCTAssertNil(scene.projectileCentre)
    XCTAssertTrue(try render(false) == parked)
  }

  func testCourtAndMarsFromBothSides() throws {
    let size = CGSize(width: 840, height: 504)
    let camera = FreeCam.lookAt(
      px: 3.2, py: -8, pz: 6, tx: 0, ty: 3.5, tz: 0, f: 265, cx: 200, cy: 120)
    for id in ["court", "mars"] {
      let fixture = try fixture(id)
      XCTAssertEqual(fixture.ground.obstacles?.count, id == "court" ? 4 : 5)
      for side in ["A", "B"] {
        var scene = side == "A" ? fixture.A : fixture.B
        scene.terrain = fixture.ground
        scene.frameSide = side
        XCTAssertEqual(scene.items.filter { $0.kind == "stake" }.count, 6)
        let ctx = try XCTUnwrap(
          CGContext(
            data: nil, width: Int(size.width), height: Int(size.height),
            bitsPerComponent: 8, bytesPerRow: 4 * Int(size.width),
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        PitchRenderer.draw(in: ctx, size: size, camera: camera, scene: scene)
        let image = try XCTUnwrap(ctx.makeImage())
        // At the upper face centre of a near rock or the far board, the shape
        // occupies its published screen position; a terrain-only image fails.
        let box = try XCTUnwrap(
          fixture.ground.obstacles?.first(where: {
            id == "mars" ? $0.id == "rock2" : $0.id == (side == "A" ? "board4" : "board3")
          }))
        let center = scene.fixtureCenter(box)
        let p = try XCTUnwrap(scene.projection(size, camera).project(center + V3(0, 0, box.hz)))
        let pixels = ctx.data!.assumingMemoryBound(to: UInt8.self)
        // the rock's top with its lit cap and its broken corner (the web's rockFace)
        let tones = id == "mars" ? [[206, 159, 128], [230, 188, 147], [165, 117, 90]] : [[194, 208, 204]]
        var found = false
        for y in max(0, Int(p.y) - 4)...min(Int(size.height) - 1, Int(p.y) + 4) {
          for x in max(0, Int(p.x) - 4)...min(Int(size.width) - 1, Int(p.x) + 4) {
            let k = y * ctx.bytesPerRow + 4 * x
            if tones.contains(where: { rgb in (0..<3).allSatisfy { abs(Int(pixels[k + $0]) - rgb[$0]) <= 12 } }) { found = true }
          }
        }
        XCTAssertTrue(found, "\(id) side \(side) fixture at \(p)")
        let data = NSMutableData()
        let output = try XCTUnwrap(
          CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(output))
        let attachment = XCTAttachment(data: data as Data, uniformTypeIdentifier: "public.png")
        attachment.name = "\(id)-\(side)"
        attachment.lifetime = .keepAlways
        add(attachment)
      }
    }
  }
}

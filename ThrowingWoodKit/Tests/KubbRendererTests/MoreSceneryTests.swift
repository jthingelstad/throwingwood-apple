import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import KubbRenderer

// The Court, Tournament, Beach, Snow, Mars and Black & White's scenery (MoreScenery.swift,
// the web's 1.40.0): its tables are the web's tests/fixtures/scenery.json, copied here,
// it is drawn only when asked for, and what moves holds still under Reduce Motion.

private func web() throws -> [String: Any] {
  let url = try #require(Bundle.module.url(forResource: "scenery", withExtension: "json", subdirectory: "Fixtures"))
  return try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
}
private func num(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? .nan }
private func hex(_ v: Any?) -> Int { Int((v as? String ?? "").dropFirst(), radix: 16) ?? -1 }
private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

private func campingScene() throws -> PitchScene {
  struct Camping: Decodable { let scene: PitchScene }
  let url = try #require(Bundle.module.url(forResource: "camping", withExtension: "json", subdirectory: "Fixtures/ground"))
  return try JSONDecoder().decode(Camping.self, from: Data(contentsOf: url)).scene
}

private func draw(
  _ look: String, scenery: Bool, time: Double = 1.5, reduced: Bool = false, camera: Camera
) throws -> [UInt8] {
  let w = 800, h = 480
  let ctx = CGContext(
    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.translateBy(x: 0, y: Double(h))
  ctx.scaleBy(x: 1, y: -1)
  PitchRenderer.draw(
    in: ctx, size: CGSize(width: w, height: h), camera: camera, scene: try campingScene(), look: look, time: time,
    reduced: reduced, scenery: scenery)
  if let dir = ProcessInfo.processInfo.environment["PITCH_RENDER_OUT"], let image = ctx.makeImage() {
    let dest = URL(fileURLWithPath: dir).appendingPathComponent("more-\(look)-\(scenery ? "on" : "off")-\(time).png")
    if let out = CGImageDestinationCreateWithURL(dest as CFURL, "public.png" as CFString, 1, nil) {
      CGImageDestinationAddImage(out, image, nil)
      CGImageDestinationFinalize(out)
    }
  }
  return Array(UnsafeBufferPointer(start: ctx.data!.assumingMemoryBound(to: UInt8.self), count: w * h * 4))
}

/// A person's eyes behind the near baseline, looking at `x`, `y`.
private func looking(_ x: Double, _ y: Double, _ z: Double = 1.2) -> Camera {
  FreeCam.lookAt(px: 0, py: -4, pz: 1.6, tx: x, ty: y, tz: z, f: 600, cx: 200, cy: 120)
}
private let level = looking(0, 40)

struct MoreSceneryTests {
  @Test func theCourtsTablesAreTheWebs() throws {
    let c = try #require(try web()["court"] as? [String: Any])
    let hall = try #require(c["hall"] as? [String: Any])
    #expect(near(num(hall["x"]), Court.hall.x) && near(num(hall["y0"]), Court.hall.y0) && near(num(hall["y1"]), Court.hall.y1))
    let boards = try #require(c["boards"] as? [[String: Any]])
    #expect(boards.count == Court.boards.count)
    for (b, s) in zip(boards, Court.boards) {
      #expect(near(num(b["x"]), s.x) && near(num(b["y"]), s.y) && near(num(b["hx"]), s.hx))
      #expect(near(num(b["hy"]), s.hy) && near(num(b["hz"]), s.hz))
    }
    let neighbours = try #require(c["neighbours"] as? [[String: Any]])
    #expect(neighbours.map { num($0["x"]) } == Court.neighbours.map(\.dx))
    #expect(neighbours.map { num($0["y"]) } == Court.neighbours.map(\.dy))
    #expect(neighbours.map { Int(num($0["id"])) } == Court.neighbours.map { $0.number - 1 })
    let benches = try #require(c["benches"] as? [[String: Any]])
    #expect(benches.map { num($0["x"]) } == Court.benches.map(\.x))
    #expect(benches.map { num($0["y"]) } == Court.benches.map(\.y))
    #expect(benches.map { Int(num($0["seed"])) } == Court.benches.map(\.seed))
    let banners = try #require(c["banners"] as? [[String: Any]])
    #expect(banners.map { num($0["x"]) } == Court.banners.map(\.x))
    #expect(banners.map { ($0["c"] as? [Any])?.map(hex) ?? [] } == Court.banners.map { [$0.c.0, $0.c.1] })
    // a still court has both baselines, the king, its stakes and a baton past the far line
    for n in Court.neighbours {
      #expect(n.pieces.filter { $0.kind == "kubb" && ($0.y == 0 || $0.y == 8) }.count == 10)
      #expect(n.pieces.filter { $0.kind == "stake" }.count == 6)
      #expect(n.pieces.contains { $0.kind == "baton" && $0.y == 8.6 })
    }
  }

  @Test func theOtherScenesTablesAreTheWebs() throws {
    let w = try web()
    let t = try #require(w["tournament"] as? [String: Any])
    let tents = try #require(t["tents"] as? [[String: Any]])
    #expect(tents.map { [num($0["x"]), num($0["y"]), num($0["w"]), num($0["h"])] } == Clubs.tents.map { [$0.x, $0.y, $0.w, $0.h] })
    #expect(tents.map { ($0["roof"] as? [Any])?.map(hex) ?? [] } == Clubs.tents.map { [$0.roof.0, $0.roof.1] })
    #expect((t["flags"] as? [Any])?.map(num) == Clubs.flags)
    #expect(num(t["flagsY"]) == Clubs.flagsY && num(t["flagH"]) == Clubs.flagH)

    let b = try #require(w["beach"] as? [String: Any])
    let lg = try #require(b["lifeguard"] as? [String: Any]), ca = try #require(b["castle"] as? [String: Any])
    #expect([num(lg["x"]), num(lg["y"]), num(lg["h"])] == [Shore.lifeguard.x, Shore.lifeguard.y, Shore.lifeguard.h])
    #expect([num(ca["x"]), num(ca["y"])] == [Shore.castle.x, Shore.castle.y])
    #expect(Int(num(b["gulls"])) == Shore.gulls)

    let s = try #require(w["snow"] as? [String: Any])
    for (key, at) in [("hut", Winter.hut), ("fishHouse", Winter.fishHouse), ("sled", Winter.sled)] {
      let e = try #require(s[key] as? [String: Any])
      #expect([num(e["x"]), num(e["y"])] == [at.x, at.y], "\(key)")
    }

    let m = try #require(w["mars"] as? [String: Any])
    let earth = try #require(m["earth"] as? [String: Any]), lander = try #require(m["lander"] as? [String: Any])
    let dome = try #require(m["dome"] as? [String: Any]), devil = try #require(m["devil"] as? [String: Any])
    #expect([num(earth["az"]), num(earth["el"]), num(earth["r"])] == [MarsTune.earth.az, MarsTune.earth.el, MarsTune.earth.r])
    #expect([num(lander["x"]), num(lander["y"]), num(lander["h"])] == [MarsTune.lander.x, MarsTune.lander.y, MarsTune.lander.h])
    #expect([num(dome["x"]), num(dome["y"]), num(dome["r"])] == [MarsTune.dome.x, MarsTune.dome.y, MarsTune.dome.r])
    #expect(
      [num(devil["r"]), num(devil["from"]), num(devil["speed"]), num(devil["h"])]
        == [MarsTune.devil.r, MarsTune.devil.from, MarsTune.devil.speed, MarsTune.devil.h])

    let bw = try #require(w["bw"] as? [String: Any])
    #expect(num(bw["hillR"]) == MonoLand.hillR && Int(num(bw["hillSegs"])) == MonoLand.hillSegs)
    #expect(num(bw["hillLow"]) == MonoLand.hillLow && num(bw["hillHigh"]) == MonoLand.hillHigh)
    let clouds = try #require(bw["clouds"] as? [[Any]])
    #expect(clouds.map { $0.map(num) } == MonoLand.clouds.map { [$0.az, $0.el, $0.size] })
    #expect(MonoLand.hills.count == MonoLand.hillSegs)
    for p in MonoLand.hills { #expect(p.z > MonoLand.hillLow - 0.31 && p.z < MonoLand.hillHigh + 0.31) }

    // Park's and the night's, from the 1.36.0 port
    let day = try #require(w["day"] as? [String: Any])
    let things = try #require(day["things"] as? [[String: Any]])
    #expect(things.map { [num($0["x"]), num($0["y"])] } == Park.things.map { [$0.x, $0.y] })
    let tune = try #require(day["tune"] as? [String: Any])
    #expect(Int(num(tune["trees"])) == Park.trees && Int(num(tune["clouds"])) == Park.clouds)
    let neon = try #require(w["neon"] as? [String: Any])
    #expect(num(neon["ridgeR"]) == Arena.ridgeR && Int(num(neon["ridgeN"])) == Arena.ridgeN)
  }

  /// Every new thing stands outside the player's boards (x ±3.5, y -3.5 to 11.5).
  @Test func nothingStandsInTheCourt() {
    func outside(_ x: Double, _ y: Double) -> Bool { abs(x) > 3.5 || y < -3.5 || y > 11.5 }
    for b in Court.benches { #expect(outside(b.x, b.y)) }
    for n in Court.neighbours { #expect(outside(n.dx, n.dy + 4)) }
    for t in Clubs.tents { #expect(outside(t.x, t.y)) }
    #expect(outside(Shore.lifeguard.x, Shore.lifeguard.y) && outside(Winter.hut.x, Winter.hut.y))
    // the castle and the sled sit just off the sidelines, as on the web
    #expect(abs(Shore.castle.x) > 2.5 && abs(Winter.sled.x) > 2.5)
  }

  @Test(arguments: [
    ("court", 0.0, 22.0), ("tournament", 0, 30), ("beach", -6, 10), ("snow", Winter.sled.x, Winter.sled.y),  // the pines hide the hut from here, as on the web
    ("mars", -16, 38), ("bw", 0, 40),
  ])
  func theSceneryIsDrawnOnlyWhenAskedFor(_ look: String, _ x: Double, _ y: Double) throws {
    let camera = looking(x, y)
    #expect(try draw(look, scenery: true, camera: camera) != draw(look, scenery: false, camera: camera))
  }

  /// The flags wave, the gulls wheel, the hut smokes and the devil walks; all still under
  /// Reduce Motion.
  @Test(arguments: [("tournament", 0.0, 30.0), ("beach", 0, 40), ("snow", -15, 29), ("mars", -52, 48)])
  func itMovesAndIsStillUnderReduceMotion(_ look: String, _ x: Double, _ y: Double) throws {
    let camera = looking(x, y, look == "mars" ? 4 : 1.2)
    #expect(PitchRenderer.sceneryMoves(look))
    #expect(try draw(look, scenery: true, time: 1.5, camera: camera) != draw(look, scenery: true, time: 9.5, camera: camera))
    // Drawn while another test draws the Beach, about one picture in fifty has a stray pale
    // outline (only on two threads at once; the app draws on one). What moves with the time
    // differs in every pair, so one equal pair of five says it is still.
    #expect(
      try (0..<5).contains { _ in
        try draw(look, scenery: true, time: 1.5, reduced: true, camera: camera)
          == draw(look, scenery: true, time: 9.5, reduced: true, camera: camera)
      })
  }

  @Test func theStillScenesDoNotAskToBeRedrawn() {
    for look in ["court", "bw", "night"] { #expect(!PitchRenderer.sceneryMoves(look), "\(look)") }
  }

  @Test func blackAndWhiteStaysBlackAndWhite() throws {
    SceneLooksTests.expectBlackAndWhite(try draw("bw", scenery: true, camera: level))
  }
}

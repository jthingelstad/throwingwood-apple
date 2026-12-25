import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import KubbRenderer

/// Baseball Kubb's park, against what the web's modes/baseball/ballpark.js makes.
@MainActor struct BallparkTests {
  @Test func theColoursAreTheWebs() throws {
    let paint = try #require(ParkPaint.read, "Places.json is in the bundle")
    #expect(paint.shirts.count == 8 && paint.skin.count == 4)
    #expect(GroundColors(paint.ground).pitch == paint.ground.pitch.rgb)
  }

  /// The little map in Camping and Techno takes the web's ground, by the kind of ground.
  @Test func theMapsInTheDarkTakeTheWebsGround() throws {
    let web = try #require(MapGrounds.web, "Places.json has the maps")
    for (look, ground) in [("night", web.night), ("neon", web.neon)] {
      for surface in [Surface.grass, .sand, .snow] {
        let map = MapPaint.of(look, surface), own = ground.on(surface)
        let drawn: [Int] = [map.rough, map.ground, map.line], web: [Int] = [own.rough.rgb, own.pitch.rgb, own.line.rgb]
        #expect(drawn == web, "\(look) \(surface)")
      }
    }
  }

  /// A place that is not there, or is not this shape, is an error to fall back from.
  @Test func aPlaceThatCannotBeReadIsAnErrorAndNotACrash() {
    struct Other: Decodable { let nothing: Places.Hex }
    #expect(throws: (any Error).self) { try Places.read("nowhere", as: ParkPaint.self) }
    #expect(throws: (any Error).self) { try Places.read("ballpark", as: Other.self) }
  }

  /// Home plate is behind the home side whichever end is drawn, and before the lag's winner
  /// has chosen it is at the near end.
  @Test func thePlateIsAtHomesEnd() {
    var board = ParkBoard()
    #expect(board.homeIsNear(turned: false) && board.homeIsNear(turned: true))
    board.settled = true
    board.away = "B"
    #expect(board.homeIsNear(turned: false) && !board.homeIsNear(turned: true))
    board.away = "A"
    #expect(!board.homeIsNear(turned: false) && board.homeIsNear(turned: true))
  }

  @Test func theWallMeetsTheFoulLinesAndGivesTrueDistances() {
    let first = Ballpark.wall[0], last = Ballpark.wall[26]
    #expect(abs(first.x - Ballpark.pole.x) < 1e-9 && abs(first.y - Ballpark.pole.y) < 1e-9)
    #expect(abs(first.x + last.x) < 1e-9)
    #expect(abs(first.y - Ballpark.plateY - first.x) < 1e-9, "45 degrees from the plate")
    #expect(Ballpark.marks.map(\.1) == ["13 M", "14 M", "15 M", "14 M", "13 M"])
    #expect(Ballpark.wall.allSatisfy { abs(hypot($0.nx, $0.ny) - 1) < 1e-9 })
  }

  /// Numbers read from the web's own module: the same wall, the same people in the same
  /// seats, the same trees and clouds.
  @Test func everythingStandsWhereTheWebsDoes() throws {
    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
    #expect(Ballpark.wall.count == 44 && near(Ballpark.wall[43].at, 52.00135491843218))
    #expect(Ballpark.crowd.count == 469)
    let first = try #require(Ballpark.crowd.first), last = try #require(Ballpark.crowd.last)
    #expect(near(first.x, 8.921577554687435) && near(first.y, 6.08472630881445) && near(first.z, 0.65))
    #expect(first.shirt == 1 && first.skin == 1 && near(first.when, 2.7418177458173685))
    #expect(near(last.x, 11.887810784433507) && near(last.y, 4.0790027858125155) && last.shirt == 2 && last.skin == 2)
    let tree = Ballpark.trees[7], cloud = Ballpark.clouds[3]
    #expect(near(tree.x, 15.036357623966111) && near(tree.y, 25.16857370800999) && near(tree.h, 6.540875057922676))
    #expect(near(cloud.az, 0.11657851382290119) && near(cloud.el, 11.43382053077221) && near(cloud.size, 2.5))
  }

  @Test func theCrowdJumpsOnceAndSettles() {
    #expect(Ballpark.jump(nil) == 0 && Ballpark.jump(0) == 1 && Ballpark.jump(0.7) == 0.75 && Ballpark.jump(1.4) == 0)
  }

  /// The park on a phone, an iPad and a TV, from both ends. TW_PARK_PICTURES names a
  /// folder for the pictures; each says how long it took.
  @Test func theParkDrawsFromBothEnds() throws {
    let defaults = try #require(UserDefaults(suiteName: "park-tests"))
    defer { defaults.removePersistentDomain(forName: "park-tests") }
    defaults.set(true, forKey: HandGame.learned)
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try game.begin(.init(mode: .baseball, seed: 7))
    var scene = game.picture(selected: .baseball, aiming: false)
    #expect(scene.items.contains { $0.kind == "king" })
    var board = ParkBoard()
    board.runs = ["A": [0, 2, 4], "B": [1, 0]]
    board.totals = ["A": 6, "B": 1]
    board.settled = true
    let folder = ProcessInfo.processInfo.environment["TW_PARK_PICTURES"]
    for (name, size) in [("phone", CGSize(width: 402, height: 874)), ("wide", CGSize(width: 1366, height: 1024)), ("tv", CGSize(width: 1920, height: 1080))] {
      var pictures: [Data] = []
      for away in ["B", "A"] {
        board.away = away
        scene.park = board
        let scale = name == "tv" ? 1.0 : 2.0
        let ctx = try #require(CGContext(
          data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.translateBy(x: 0, y: size.height * scale)
        ctx.scaleBy(x: scale, y: -scale)
        let camera = game.board.shownCamera
        var took = 0.0
        for _ in 0..<5 {
          let t = ContinuousClock.now
          PitchRenderer.draw(in: ctx, size: size, camera: camera, scene: scene, time: 1, scenery: true)
          let d = (ContinuousClock.now - t).components
          took = Double(d.attoseconds) / 1e15 + Double(d.seconds) * 1000
        }
        let image = try #require(ctx.makeImage())
        pictures.append(try #require(image.dataProvider?.data as Data?))
        guard let folder else { continue }
        print("park \(name) away \(away): \(took) ms")
        let url = URL(filePath: folder).appending(path: "park-\(name)-away-\(away).png")
        let out = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(out, image, nil)
        #expect(CGImageDestinationFinalize(out))
      }
      if name == "phone" { #expect(pictures[0] != pictures[1]) }
    }
  }
}

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import KubbPitch
@testable import KubbRenderer

/// The Forge, Power Kubb's place (ForgeScene.swift), in the web's colours and sizes.
@MainActor struct ForgeSceneTests {
  /// How many of a picture's pixels are each colour. `TW_FORGE_SHOTS=<folder>` keeps the
  /// picture there as `name`, to set beside the web's.
  private func counts(_ scene: PitchScene, _ camera: Camera, time: Double = 0, name: String) throws -> [Int: Int] {
    let w = 393, h = 852
    let ctx = try #require(
      CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: 1, y: -1)
    ctx.setShouldAntialias(false)
    PitchRenderer.draw(in: ctx, size: CGSize(width: w, height: h), camera: camera, scene: scene, time: time, scenery: true)
    if let dir = ProcessInfo.processInfo.environment["TW_FORGE_SHOTS"], !dir.isEmpty, let image = ctx.makeImage(),
      let file = CGImageDestinationCreateWithURL(
        URL(filePath: dir).appending(path: name + ".png") as CFURL, UTType.png.identifier as CFString, 1, nil)
    {
      CGImageDestinationAddImage(file, image, nil)
      CGImageDestinationFinalize(file)
    }
    let data = try #require(ctx.data)
    let bytes = data.bindMemory(to: UInt8.self, capacity: ctx.bytesPerRow * h)
    var seen: [Int: Int] = [:]
    for y in 0..<h {
      for x in 0..<w {
        let i = y * ctx.bytesPerRow + x * 4
        seen[(Int(bytes[i]) << 16) | (Int(bytes[i + 1]) << 8) | Int(bytes[i + 2]), default: 0] += 1
      }
    }
    return seen
  }

  @Test func theForgesShapesAreAsManyAsTheWebs() {
    let shape = Forge.shape
    #expect(Forge.tune("points") == 44 && shape.floor.count == 44 && shape.rim.count == 44 && shape.wall.count == 44)
    #expect(shape.embers.count == Int(Forge.tune("embers")) && shape.cracks.count == 18)
    // the floor reaches past the pitch on every side, the rim past the floor, the wall past both
    let centre = PitchField.plain.center
    let reach = { (p: Forge.Spot) in hypot(p.x, p.y - centre) }
    #expect(shape.floor.allSatisfy { reach($0) > 8.5 && reach($0) < Forge.tune("rim") })
    #expect(shape.wall.allSatisfy { reach($0.at) > Forge.tune("rim") + 3 && $0.top > 0.5 })
    // no speck on the pitch itself
    #expect(shape.specks.allSatisfy { abs($0.x) > 2.5 || $0.y < 0 || $0.y > 8 })
    // every colour the drawing asks for is in the vendored file
    for (name, n) in [("pitch", 1), ("rough", 1), ("speck", 1), ("line", 1), ("back", 1), ("sky", 2), ("cloud", 2), ("lava", 3),
                      ("basalt", 3), ("glow", 2), ("crater", 2), ("iron", 3), ("ember", 1), ("fireA", 3), ("fireB", 3),
                      ("ink", 1), ("window", 1), ("teamA", 2), ("teamB", 2)] {
      #expect(PowerLook.file?.forge?.colors[name]?.count == n, "\(name)")
    }
  }

  @Test func aGameOfPowerIsPlayedInTheForgeAndItsFurnaceBurnsAsHighAsTheMeter() throws {
    try PowerTrayTests.temporary { defaults, dir in
      let g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .power, seed: 7))
      var scene = g.picture(selected: .power, aiming: true)
      #expect(scene.forge != nil)
      func meters(_ a: Int, _ b: Int) throws -> PitchScene.Furnace {
        PitchScene.Furnace(
          try JSONDecoder().decode(
            PowerScore.self, from: Data(#"{"moves":[],"power":{"A":\#(a),"B":\#(b)},"cap":600,"frame":"A"}"#.utf8)))
      }
      scene.forge = try meters(0, 0)
      #expect(scene.forge?.levels == ["A": 0, "B": 0] && scene.forge?.heat == 0)
      let cold = try counts(scene, g.board.shownCamera, name: "forge-cold")
      // the floor, the pitch on it, the lava beyond the rim and the storm over it
      for name in ["pitch", "rough"] { #expect(cold[Forge.paint(name), default: 0] > 2000, "\(name)") }
      #expect(cold[Forge.paint("lava", 1), default: 0] > 50)
      #expect(cold[Forge.paint("crater", 0), default: 0] + cold[Forge.paint("crater", 1), default: 0] > 500)
      // a cold furnace has an empty window and no fire
      // (its fire's edge is the side's own colour, which the crown and the banners wear)
      let fire = Forge.fire("B").suffix(2)
      #expect(cold[Forge.paint("window"), default: 0] > 20)
      #expect(fire.allSatisfy { cold[$0, default: 0] == 0 })
      // the other side's meter full: their furnace is white hot, and breathes fire
      scene.forge = try meters(0, 600)
      #expect(scene.forge?.levels["B"] == 1 && scene.forge?.heat == 1)
      let hot = try counts(scene, g.board.shownCamera, name: "forge-hot")
      #expect(fire.allSatisfy { hot[$0, default: 0] > 10 })
      #expect(hot[Forge.paint("window"), default: 0] < cold[Forge.paint("window"), default: 0])
    }
  }
}

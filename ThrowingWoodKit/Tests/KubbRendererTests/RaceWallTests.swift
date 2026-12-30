#if canImport(CoreGraphics)
import CoreGraphics
import Foundation
import KubbPitch
import Testing
@testable import KubbRenderer

/// A race on a large screen: every racer's pitch at once (RaceWall), its camera and its words.
@Suite @MainActor struct RaceWallTests {
  @Test(arguments: [2, 4, 8, 12]) func everyPitchFitsAndNoneOverlaps(count: Int) {
    let room = CGSize(width: 1104, height: 720)
    let places = PitchLane.grid(count, in: room, gap: 4)
    #expect(places.count == count)
    for (i, a) in places.enumerated() {
      #expect(a.minX >= -0.01 && a.minY >= -0.01 && a.maxX <= room.width + 0.01 && a.maxY <= room.height + 0.01)
      for b in places[(i + 1)...] {
        let both = a.intersection(b)
        #expect(both.isNull || both.width < 0.01 || both.height < 0.01)
      }
    }
    let rows = Set(places.map { Int($0.minY.rounded()) }).count
    #expect(rows == [2: 1, 4: 1, 8: 2, 12: 3][count] || count == 4)
  }

  /// The far kubbs are in the tile, under the name at its top.
  @Test func aTileShowsTheWholeHalfThrownAt() throws {
    let scene = PitchScene(surface: .grass, set: "classic", items: [], look: "speedway")
    for size in [CGSize(width: 276, height: 358), CGSize(width: 550, height: 720)] {
      let camera = try #require(WholePitch.tile(size: size, head: 32, scene: scene))
      let p = scene.projection(size, camera)
      for x in [-2.4, 2.4] {
        let far = try #require(p.project(V3(x, 8, 0)))
        #expect(far.x > 0 && far.x < size.width && far.y > 32 && far.y < size.height)
      }
    }
    #expect(WholePitch.tile(size: .zero, head: 32, scene: scene) == nil)
  }

  /// The rail beside the player's own pitch moves nothing in a tile.
  @Test func aTileIsInTheMiddleBesideARailToo() throws {
    let size = CGSize(width: 566, height: 907)
    let plain = PitchScene(surface: .grass, set: "classic", items: [], look: "speedway")
    var own = plain
    own.railRoom = 0...900
    let camera = try #require(WholePitch.tile(size: size, head: 32, scene: plain))
    let king = try #require(own.lane([]).projection(size, camera).project(V3(0, 4, 0)))
    #expect(abs(king.x - size.width / 2) < 1)
  }

  @Test func eachGameHasItsOwnName() {
    #expect(PitchGame(variant: "speed", game: nil)?.name == "King Race")
    #expect(PitchGame(variant: "speed", game: "kingrace")?.name == "King Race")
    #expect(PitchGame(variant: "speed", game: "many")?.name == "Kubb 99")
  }

  /// Inter turns `5x9` into a times sign: the code shown is still the code.
  @Test func aCodeIsReadLetterByLetter() {
    let shown = PitchEndpoints.shownLink("ab5x9x2cxx7x")
    #expect(!shown.contains("5x") && !shown.contains("7x"))
    #expect(String(String.UnicodeScalarView(shown.unicodeScalars.filter { $0 != "\u{200C}" })) == "play.throwingwood.com/p/ab5x9x2cxx7x")
    #expect(PitchEndpoints.shownLink("mapkubb2") == "play.throwingwood.com/p/mapkubb2")
  }
}
#endif

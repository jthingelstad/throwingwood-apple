import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import KubbRenderer

struct OpeningTests {
  @Test func onePlayLogo() throws {
    let data = try #require(OpeningPark.logo())
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    #expect(CGImageSourceGetCount(source) == 87)
    let properties = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
    let png = try #require(properties?[kCGImagePropertyPNGDictionary] as? [CFString: Any])
    #expect(png[kCGImagePropertyAPNGLoopCount] as? Int == 1)
    for index in [0, 30, 58, 86] {
      let image = try #require(CGImageSourceCreateImageAtIndex(source, index, nil))
      #expect(image.width == 1200 && image.height == 600)
    }
  }

  @Test func theKingStaysBelowTheTitle() throws {
    #expect(OpeningPark.scene.items.count == 17)
    #expect(OpeningPark.arrival(0.41) == 1)
    for size in [
      CGSize(width: 390, height: 844), CGSize(width: 768, height: 1024),
      CGSize(width: 844, height: 390), CGSize(width: 1920, height: 1080),
    ] {
      var first: CGPoint?
      for elapsed in [0.0, 1.4, 2.95] {
        let camera = OpeningPark.camera(size, elapsed: elapsed)
        let projection = OpeningPark.scene.projection(size, camera)
        let crown = try #require(projection.project(V3(0, 4, 0.3)))
        let foot = try #require(projection.project(V3(0, 4, 0)))
        #expect(crown.y > size.height * 0.70)
        #expect(foot.y > crown.y && foot.y < size.height)
        #expect(abs(crown.x - size.width / 2) < size.width * 0.08)
        if let first { #expect(first != crown) } else { first = crown }
      }
    }
  }
}

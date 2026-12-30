import Foundation
import QuartzCore
import Testing

@testable import KubbRenderer

/// A board that has gone gives back its textures (about 40 MB on an iPhone).
@MainActor @Suite(.enabled(if: MetalPitch.wanted, "this machine has no GPU to draw with")) struct MetalPitchLifeTests {
  /// As `PitchLayer`, which is UIKit's: the layer owns what draws in it.
  private final class Owner: CAMetalLayer {
    var pitch: MetalPitch?
  }

  @Test func aLayerThatGoesTakesItsPitchWithIt() async throws {
    weak var layer: Owner?
    weak var pitch: MetalPitch?
    try autoreleasepool {
      let made = Owner()
      let drawn: MetalPitch = try #require(MetalPitch(made))
      made.pitch = drawn
      drawn.draw(size: CGSize(width: 64, height: 64), scale: 1) { _ in }
      (layer, pitch) = (made, drawn)
    }
    for _ in 0..<500 where layer != nil || pitch != nil { try await Task.sleep(for: .milliseconds(2)) }
    #expect(layer == nil && pitch == nil)
  }
}

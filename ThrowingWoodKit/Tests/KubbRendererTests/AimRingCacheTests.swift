import Testing
import KubbRenderer

@MainActor struct AimRingCacheTests {
  @Test func repeatedFramesAndMultiplePadsShareGeometry() {
    var cache = AimRingCache<Float>()
    for _ in 0..<60 {
      for _ in 0..<6 {
        let pad = cache.mesh(.pad, inner: 0.045, outer: 0.075) { _, r in r }
        #expect(pad == 0.075)
      }
      _ = cache.mesh(.marker, inner: 0.19, outer: 0.34) { _, r in r }
    }
    #expect(cache.builds == 2)
    _ = cache.mesh(.marker, inner: 0.2, outer: 0.34) { _, r in r }
    _ = cache.mesh(.marker, inner: 0.2, outer: 0.35) { _, r in r }
    _ = cache.mesh(.marker, inner: 0.19, outer: 0.34) { _, r in r }
    #expect(cache.builds == 5)
  }
}

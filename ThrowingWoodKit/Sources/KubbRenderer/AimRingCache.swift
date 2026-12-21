/// A stage retains at most one mesh per kind. Materials and positions stay with
/// the entities, so a scene or legality change never reuses a stale tint.
@MainActor public struct AimRingCache<Mesh> {
  public enum Kind: Hashable { case marker, stance, pad, cursor }
  private var entries: [Kind: (inner: Float, outer: Float, mesh: Mesh)] = [:]
  public private(set) var builds = 0

  public init() {}

  public mutating func mesh(
    _ kind: Kind, inner: Float, outer: Float, build: (Float, Float) -> Mesh
  ) -> Mesh {
    if let old = entries[kind], old.inner == inner, old.outer == outer { return old.mesh }
    let mesh = build(inner, outer)
    entries[kind] = (inner, outer, mesh)
    builds += 1
    return mesh
  }
}

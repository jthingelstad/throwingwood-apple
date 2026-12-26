import CoreGraphics
import simd

// The web's court.js and mars.js. The hall and expedition are scenery outside
// the pitch. All solid obstacles on the field come from the engine.
extension Painter {
  /// `time`: the scenery's clock (0 under Reduce Motion); `scenery`: the hall's benches,
  /// banners, nets and neighbouring courts, Mars's Earth, lander, dome and dust devil
  /// (MoreScenery.swift); `live`: the Court's live neighbours.
  func venue(_ scene: PitchScene, reduced: Bool, time: Double = 0, scenery: Bool = false, live: LiveNeighbours? = nil) {
    let court = scene.surface == .foam
    let turn = projection.turned ? -1.0 : 1.0
    let sun = V3(-0.3 * turn, 0.75 * turn, 0.16)  // low, above Team B's end
    var lighting = PiecePaint.of(court ? "court" : "mars")
    if court {
      lighting.shadowX = 0.23
      lighting.shadowY = -0.13
      lighting.shadowFill = 0x677c6c
      ground(scene, beyond: {
        courtHall(banners: scenery)
        // the mat runs out to the boards, round the pitch
        fill(quad(-3.5, -3.5, 3.5, 11.5), Court.enclosure)
      })
      if scenery { courtThings(scene, live: live, paint: lighting) }
    } else {
      ground(
        scene,
        sky: { a, b in
          skyGradient(a, b, [(0, 0xd79e84, 1), (1, 0xf0cbaa, 1)])
          if scenery { marsEarth() }
          if let p = direction(sun) {
            let r = 0.006 * projection.c.f * projection.k
            fill(
              CGPath(
                ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r),
                transform: nil), 0xfff2c4)
          }
        },
        beyond: {
          marsRim()
          if scenery { marsPlain(time: time) }
        })
      rover(reduced ? nil : scene.projectileCentre)
      lighting.light = simd_normalize(sun)
      lighting.shadowX = -sun.x / sun.z
      lighting.shadowY = -sun.y / sun.z
      lighting.shadowFill = 0x81513e
    }
    marks(scene)
    kidCones(scene)
    pieces(scene, paint: lighting)
    if let arc = scene.arc { trajectory(arc, ground: false, spot: scene.landingSpot) }
  }

  /// The Court's floor (engine 1.10.0, surface `foam`): a matte EVA mat in the court's two
  /// colours, a half each, laid in 1 m tiles. No sheen: foam does not shine (the hard
  /// acrylic it replaced had two bands of gloss).
  func courtPaint(_ g: GroundColors) {
    fill(quad(-2.5, projection.turned ? 0 : 4, 2.5, projection.turned ? 4 : 8), g.stripe)
    // the centre grouping bands, printed a shade deeper
    for y in [3.45, 4.09] { fill(quad(-2.5, y, 2.5, y + 0.46), Court.seam, alpha: 0.10) }
    for y in [0.0, 8] {
      let out = y == 0 ? -1.1 : 9.1
      fill(quad(-2.5, min(y, out), 2.5, max(y, out)), Court.box)
      for x in [-2.5, 2.5] { fill(quad(x - 0.02, min(y, out), x + 0.02, max(y, out)), g.line) }
      fill(quad(-2.52, out - 0.02, 2.52, out + 0.02), g.line)
    }
    courtTileSeams()
    let circle = CGMutablePath()
    circle.addPath(ring(V3(0, 4, 0), 0.333))
    circle.addPath(ring(V3(0, 4, 0), 0.30))
    ctx.addPath(circle)
    ctx.setFillColor(color(g.line))
    ctx.fillPath(using: .evenOdd)
    for (y, sign) in [(-2.32, 1.0), (10.32, -1.0)] {
      func stencil(_ x: Double, _ v: Double, _ X: Double, _ V: Double) {
        fill(quad(x * sign, y + v * sign, X * sign, y + V * sign), 0xd5dec8)
      }
      stencil(-0.36, 0, -0.28, 0.58)
      stencil(-0.13, 0, -0.05, 0.58)
      stencil(-0.28, 0, -0.13, 0.09)
      stencil(-0.28, 0.49, -0.13, 0.58)
      stencil(0.13, 0, 0.22, 0.58)
      stencil(0.04, 0.48, 0.13, 0.55)
    }
  }

  /// The mat's tile seams over the whole enclosure, a metre apart, a shade darker than the
  /// foam and never a line a player reads as a mark (the court's own lines are drawn over them).
  private func courtTileSeams() {
    let seams = CGMutablePath()
    let w = 0.006
    for x in stride(from: -3.5, through: 3.5, by: 1.0) { seams.addPath(quad(x - w, -3.5, x + w, 11.5)) }
    for y in stride(from: -3.0, through: 11.0, by: 1.0) { seams.addPath(quad(-3.5, y - w, 3.5, y + w)) }
    fillWinding(seams, Court.seam, alpha: 0.22)
  }

  private func marsRim() {
    for (radius, height, seed, rgb) in [(135.0, 9.0, 270, 0xc6876e), (76.0, 5.0, 327, 0xb8735b)] {
      func vertex(_ i: Int) -> V3 {
        let j = i % 48
        let a = Double(j) * .pi / 24
        let z = height * (0.25 + woodHash(UInt32(j / 3 + seed)) * 0.9) * (j % 3 == 2 ? 0.49 : 1)
        let sign = projection.turned ? -1.0 : 1.0
        return V3(sign * radius * cos(a), 4 + sign * radius * sin(a), z)
      }
      let rim = CGMutablePath()
      for i in 0..<48 {
        let a = vertex(i)
        let b = vertex(i + 1)
        rim.addPath(poly([V3(a.x, a.y, 0), V3(b.x, b.y, 0), b, a]))
      }
      fill(rim, rgb)
    }
  }

  private func rover(_ target: V3?) {
    let x = projection.turned ? 4.35 : -4.35
    let y = projection.turned ? 0.6 : 7.4
    let base = V3(x, y, projection.height(x, y))
    // the web's rover: one brown ink line, as thick as its size asks
    let line = inkFor(1.15 * unit(projection.view(base).z)), brown = MarsTune.ink
    billboard(base) { u in
      func slab(_ corners: [V2], _ rgb: Int) {
        inked(path(corners.map { CGPoint(x: $0.x, y: $0.y) }), rgb, brown, line / u)
      }
      slab(
        [
          V2(-0.89, 0.39), V2(-0.66, 0.63), V2(0.63, 0.63), V2(0.88, 0.40), V2(0.66, 0.26),
          V2(-0.65, 0.26),
        ], 0xede1bb)
      slab([V2(-0.76, 0.63), V2(-0.48, 0.79), V2(0.72, 0.72), V2(0.58, 0.62)], 0x8da8ab)
      // the rocker links behind the wheels
      slab(
        [
          V2(-0.75, 0.22), V2(-0.32, 0.48), V2(0.04, 0.23), V2(0.4, 0.44), V2(0.71, 0.24),
          V2(0.64, 0.18), V2(0.4, 0.33), V2(0.04, 0.13), V2(-0.32, 0.36), V2(-0.65, 0.15),
        ], 0xab967a)
      for wx in [-0.66, 0, 0.64] {
        inked(
          CGPath(ellipseIn: CGRect(x: wx - 0.18, y: 0, width: 0.36, height: 0.36), transform: nil),
          0x544641, brown, line / u)
        fill(
          CGPath(
            ellipseIn: CGRect(x: wx - 0.075, y: 0.105, width: 0.15, height: 0.15), transform: nil),
          0xb6ae93)
      }
    }
    guard projection.view(base).z > Self.sceneryNear else { return }
    let pivot = base + V3(0, 0, 1.22)
    let across = projection.c.right * 0.05
    let foot = base + V3(0, 0, 0.73) - across
    let mast = poly([foot - across, foot + across, pivot + across, pivot - across])
    inked(mast, 0xd1be99, brown, line)
    cameraHead(pivot, toward: target ?? V3(0, 4, projection.height(0, 4)), line: line)
  }

  private func cameraHead(_ pivot: V3, toward target: V3, line: Double) {
    let ray = target - pivot
    let range = hypot(ray.x, ray.y)
    let yaw = range > 0 ? V3(ray.x, ray.y, 0) / range : V3(projection.turned ? -1 : 1, 0, 0)
    let forward = simd_length_squared(ray) > 0 ? simd_normalize(ray) : yaw
    let right = V3(-yaw.y, yaw.x, 0)
    let up = simd_cross(forward, right)
    let eye = projection.c.eye - pivot
    func panel(_ vertices: [V3], _ paint: Int) {
      let face = poly(vertices.map { pivot + forward * $0.x + right * $0.y + up * $0.z })
      inked(face, paint, MarsTune.ink, line)
    }
    let n = 0.21, w = 0.275, h = 0.125
    let side = simd_dot(eye, right) >= 0 ? w : -w
    let lid = simd_dot(eye, up) >= 0 ? h : -h
    let front = simd_dot(eye, forward) > 0
    let end = front ? n : -n
    panel([V3(-n, side, -h), V3(n, side, -h), V3(n, side, h), V3(-n, side, h)], 0xc1af90)
    panel([V3(-n, -w, lid), V3(n, -w, lid), V3(n, w, lid), V3(-n, w, lid)], 0xf4e9cc)
    panel([V3(end, -w, -h), V3(end, w, -h), V3(end, w, h), V3(end, -w, h)], front ? 0x364654 : 0xd9cbb0)
    if front {
      for offset in [-0.128, 0.128] {
        panel((0..<8).map { i in
          let angle = Double(i) * .pi / 4
          return V3(end, offset + 0.073 * cos(angle), 0.073 * sin(angle))
        }, 0x9fc5ca)
      }
    }
  }
}

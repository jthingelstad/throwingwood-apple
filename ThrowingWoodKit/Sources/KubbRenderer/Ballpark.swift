import CoreGraphics
import Foundation
import simd

extension Painter {
  /// The small park around the regular grass pitch. Dimensions and colors
  /// follow the web's modes/baseball/ballpark.js and paint.js. Home plate
  /// stays behind the home side when the camera changes ends.
  func ballpark(away: String, scene: PitchScene) {
    let turned = (scene.neighboursTurned ? "B" : "A") == away
    func point(_ x: Double, _ y: Double, _ z: Double = 0) -> V3 {
      turned ? V3(-x, 8 - y, z) : V3(x, y, z)
    }
    func arc(_ r: Double, _ i: Int) -> V3 {
      let angle = Double(i) * .pi / 48
      return point(r * sin(angle), 3 + r * cos(angle))
    }
    func strip(_ a: Double, _ b: Double, _ paint: Int) {
      for i in -22..<22 {
        fill(poly([arc(a, i), arc(b, i), arc(b, i + 1), arc(a, i + 1)]), paint)
      }
    }
    // The dirt and chalk stop outside the pitch. No game item or mark
    // is moved. Paint them before the wood and the player's aim.
    strip(5.8, 7.3, 0xc79a58)
    strip(8.25, 9, 0xbd8d4b)
    fill(ring(point(0, -2.7), 1.35), 0xc79a58)
    for sign in [-1.0, 1.0] {
      let x = sign * 8.5
      fill(poly([point(-0.04, -2.7), point(0.04, -2.7), point(x + 0.04, 5.8), point(x - 0.04, 5.8)]), paper)
    }
    for (x, y) in [(0.0, 9.65), (6.45, 3.75), (-6.45, 3.75), (0.0, -2.7)] {
      let bag = poly([point(x - 0.23, y), point(x, y - 0.23), point(x + 0.23, y), point(x, y + 0.23)])
      fill(bag, paper)
      stroke(bag, 0x8d6535, 1.5)
    }

    // Six rows recede behind the wall. Keep the background still during a
    // throw and let the camera projection handle both ends and the replay.
    let shirts = [paper, 0xf2b705, 0xe2483d, 0x8e44ad, 0xecd09a, 0x2f6fb0]
    let faces = [0xf0c9a0, 0xd9a273, 0xa9713f, 0x6f4526]
    func stand(_ x: Double, _ row: Int, _ z: Double) -> V3 {
      let r = 9 + Double(row) * 0.55
      let y = turned ? -3.5 - Double(row) * 0.55 : 3 + sqrt(max(0, r * r - x * x))
      return point(x, y, z)
    }
    for row in stride(from: 6, through: 0, by: -1) {
      let top = 0.6 + Double(row) * 0.3
      for seat in -15...15 {
        let x = Double(seat) * 0.52
        let left = stand(x - 0.26, row, top), right = stand(x + 0.26, row, top)
        let base = V3(0, 0, top)
        fill(poly([left, right, right - base, left - base]), row == 0 ? 0x2f6b2a : 0x7a5530)
        stroke(line(left, right), row == 0 ? 0xf2b705 : 0xc79a58, row == 0 ? 3 : 1)
        let n = (seat + 16) * 17 + row * 11
        guard row > 0, woodHash(UInt32(n)) < 0.78 else { continue }
        let center = stand(x, row, top)
        let shoulder = V3(0.16, 0, 0), rise = V3(0, 0, 0.28)
        fill(poly([center - shoulder, center + shoulder, center + shoulder + rise, center - shoulder + rise]),
             shirts[n % shirts.count])
        if let head = projection.project(center + V3(0, 0, 0.4)),
          let edge = projection.project(center + V3(0.11, 0, 0.4)) {
          let r = hypot(head.x - edge.x, head.y - edge.y)
          guard r > 0.4 && r < 64 else { continue }
          let shape = CGPath(ellipseIn: CGRect(x: head.x - r, y: head.y - r, width: r * 2, height: r * 2), transform: nil)
          fill(shape, faces[n % faces.count])
          stroke(shape, ink, 0.8)
        }
      }
    }
  }
}

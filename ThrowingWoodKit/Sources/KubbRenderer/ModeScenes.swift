import CoreGraphics
import Foundation

/// Distinct worlds for the two mode pitches. All decoration is outside
/// the play surface and projected by the same camera as the engine pieces.
// The 4.1 modes name venues with no separate palette entries yet. The race hall's
// colours are in SpeedwayColors.swift.
// The Forge's little map uses the tagged engine's neon and mars looks, including any
// served replacements; the Forge itself is ForgeScene.swift, in the web's colours.
enum ModePaint {
  static let colors: [String: Int] = {
    guard let raw = try? WoodEngine.shared.call("wood.palette", [:]),
      let root = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
    else { return [:] }
    var colors: [String: Int] = [:]
    func visit(_ object: [String: Any], prefix: String) {
      for (key, item) in object {
        if let next = item as? [String: Any] { visit(next, prefix: prefix + key + ".") }
        else if let n = item as? NSNumber { colors[prefix + key] = n.intValue }
      }
    }
    visit(root["scenes"] as? [String: Any] ?? [:], prefix: "")
    return colors
  }()
  private static func tone(_ route: String, fallback: Int) -> Int { colors[route] ?? fallback }
  static let dark = tone("neon.ground.floor", fallback: ink)
  static let amber = tone("neon.team.A.lit", fallback: paper)
  static let violet = tone("neon.team.B.lit", fallback: white)
  static let red = tone("neon.scenery.arena.red", fallback: amber)
  static let line = tone("neon.ground.line", fallback: paper)
  static let flame = tone("snow.cone.cone", fallback: amber)
  static let stone = tone("mars.ground.speck", fallback: ink)
  static let ash = tone("forge.ground.pitch", fallback: tone("neon.team.B.dimDeep", fallback: stone))
  static let beam = tone("forge.ground.line", fallback: tone("mars.ground.line", fallback: paper))
}

extension Painter {
  func finishMode(_ scene: PitchScene) {
    pitchLines(scene, paint: scene.forge == nil ? SpeedwayColors.floorLine : Forge.paint("line"))
    marks(scene, track: (white, 0.25))
    modeArc(scene)
    // Keep the wood legible even when looking directly down the arc.
    pieces(scene, paint: scene.forge == nil ? .of("day") : Forge.pieces)
  }

  func modeArc(_ scene: PitchScene) {
    guard let arc = scene.arc else { return }
    ctx.saveGState()
    defer { ctx.restoreGState() }
    // The projected arc can cross the entire target even after stopping
    // short in world space. Keep the air dots outside the aiming ring.
    if scene.landingSpot == nil, let mark = scene.marker, mark.shown != false,
       let center = projection.project(mark.point),
       let edge = projection.project(mark.point + V3(mark.r ?? 0.25, 0, 0)) {
      let radius = max(14, abs(edge.x - center.x) * 1.2)
      ctx.addRect(projection.viewport)
      ctx.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
      ctx.clip(using: .evenOdd)
    }
    trajectory(arc, ground: false, spot: scene.landingSpot)
  }
}

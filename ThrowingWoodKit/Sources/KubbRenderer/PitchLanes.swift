import CoreGraphics
import Foundation

/// One pitch among several in the same picture: a lane of Kubb 99 or King Race on a large
/// screen. The caller says where each goes (`rect`), so any platform can lay them out.
public struct PitchLane {
  public var rect: CGRect
  public var camera: Camera, scene: PitchScene, look: String?
  public var effects: SceneEffects?, time: Double

  public init(_ rect: CGRect, camera: Camera, scene: PitchScene, look: String? = nil, effects: SceneEffects? = nil, time: Double = 0) {
    (self.rect, self.camera, self.scene, self.look, self.effects, self.time) = (rect, camera, scene, look, effects, time)
  }
  /// `count` equal rectangles filling `size` in the grid whose tiles are nearest to `shape`
  /// (width to height), row by row: eight on a television are two rows of four.
  public static func grid(_ count: Int, in size: CGSize, shape: CGFloat = 0.8, gap: CGFloat = 0) -> [CGRect] {
    guard count > 0, size.width > 0, size.height > 0 else { return [] }
    func off(_ columns: Int) -> CGFloat {
      let rows = (count + columns - 1) / columns
      let tile = (size.width / CGFloat(columns)) / (size.height / CGFloat(rows))
      // an empty place costs as much as a tile of a poor shape
      return abs(log(tile / shape)) + CGFloat(columns * rows - count) * 0.2
    }
    let columns = (1...count).min { off($0) < off($1) } ?? 1, rows = (count + columns - 1) / columns
    let w = (size.width - gap * CGFloat(columns - 1)) / CGFloat(columns), h = (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
    return (0..<count).map { i in
      CGRect(x: CGFloat(i % columns) * (w + gap), y: CGFloat(i / columns) * (h + gap), width: w, height: h)
    }
  }
}

extension PitchRenderer {
  /// Every lane in its own rectangle of one canvas, so one picture is sent for them all.
  public static func draw(in canvas: PitchCanvas, lanes: [PitchLane], reduced: Bool = false) {
    for lane in lanes where lane.rect.width >= 1 && lane.rect.height >= 1 {
      canvas.tile(lane.rect) {
        draw(in: canvas, size: lane.rect.size, camera: lane.camera, scene: lane.scene, look: lane.look,
             effects: lane.effects, time: lane.time, reduced: reduced, scenery: true)
      }
    }
  }
}

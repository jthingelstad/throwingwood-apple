import CoreGraphics

/// How many pixels the board is drawn at. The budget is the old renderer's, for when Core
/// Graphics draws the board on the CPU (`MetalPitch.wanted` is false) and Core Animation rasterizes that drawing into the layer's backing
/// every frame. A phone's backing is small; a Mac window or a large iPad's at 2x is four
/// to six times a phone's, and at 120 Hz its rasterizing missed frames: a baton's flight
/// stuttered (docs/RENDER.md "The board on a large screen"). There the backing keeps to a
/// pixel budget for the display's refresh rate, a little under 2x in a large window, and
/// is rasterized off the main thread (`BoardView`, `drawsAsynchronously`).
public enum BoardBacking {
  /// Backing pixels a second the board's rasterizing keeps up with: 4.8 MP at 120 Hz.
  /// Measured on an M4 Pro MacBook Pro (Release, 2026-12-20): a 5.3 MP backing held every
  /// frame at 120 Hz off the main thread, 9.6 MP held about four frames in five.
  public static let pixelsPerSecond = 4_800_000.0 * 120
  /// The scale steps the backing takes as a window is resized (a step redraws everything).
  public static let step = 0.125

  /// The board's content scale: the screen's, at most 2 (as on the phone), and where
  /// `budgeted`, no more than `pixelsPerSecond` at `fps` allows, in `step`s, never under
  /// 1. `integral` (Black & White's one bit, scaled up pixel for pixel) takes whole
  /// pixels only.
  public static func scale(screen: Double, size: CGSize, fps: Int, budgeted: Bool, integral: Bool = false) -> Double {
    // Black & White's dots on a phone are the screen's own pixels: 2x on a 3x screen would
    // smear every other row (its drawing is the lightest of the scenes)
    var s = integral && !budgeted ? screen : min(screen, 2)
    let area = Double(size.width * size.height)
    if budgeted, area > 0 {
      let fit = (pixelsPerSecond / Double(max(fps, 1)) / area).squareRoot()
      s = min(s, (fit / step).rounded(.down) * step)
    }
    if integral { s = s.rounded(.down) }
    return max(min(1, screen), s)
  }
}

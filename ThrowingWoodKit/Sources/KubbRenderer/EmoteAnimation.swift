import CoreGraphics
import Foundation
import ImageIO

/// An emote's animation (an APNG, 492 by 372, 2.5 s) played once with ImageIO's own
/// player (`CGAnimateImageDataWithBlock`), each frame handed over on the main queue at the
/// file's own pace. `stop()` (or letting it go) ends it at its next frame, and ImageIO then
/// releases the decoder and its frames: a newer emote at the same place stops the one
/// before (the web revokes the old one's address).
@MainActor public final class EmoteAnimation {
  /// What the player's block reads to stop.
  private final class Flag: @unchecked Sendable {
    var stopped = false
  }

  private var flag: Flag?
  /// Frames shown so far.
  public private(set) var frames = 0

  public init() {}

  /// Plays `data` once; `frame` gets each frame, the first as soon as it is decoded. False
  /// when the data cannot be played (nothing is then shown but the still).
  @discardableResult public func play(_ data: Data, frame: @escaping @MainActor (CGImage) -> Void) -> Bool {
    stop()
    let flag = Flag()
    self.flag = flag
    let options = [kCGImageAnimationLoopCount: 1] as CFDictionary
    let status = CGAnimateImageDataWithBlock(data as CFData, options) { [weak self] _, image, stop in
      // ImageIO calls this on the main queue
      MainActor.assumeIsolated {
        guard !flag.stopped, let self else {
          stop.pointee = true
          return
        }
        self.frames += 1
        frame(image)
      }
    }
    if status != noErr { self.flag = nil }
    return status == noErr
  }

  /// Ends it at its next frame.
  public func stop() {
    flag?.stopped = true
    flag = nil
  }

  deinit {
    flag?.stopped = true
  }

  /// The number of frames an APNG holds, 0 for anything else.
  nonisolated public static func frameCount(_ data: Data) -> Int {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return 0 }
    return CGImageSourceGetCount(src)
  }
}

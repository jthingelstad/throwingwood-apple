import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

extension HandGame {
  /// The presses of one throw, from `now`; the time of the last. A throw to go's swing is
  /// started by its count, which runs first.
  @discardableResult func stroke(from now: Double, step: Double = 0.05) throws -> Double {
    let dial = try #require(board.dial.timing)
    var start = now
    if board.togoCounts {
      for _ in 0..<400 where !swinging && board.togoCounts {
        start += step
        try tick(dt: step, at: start)
      }
      guard swinging else { return start }
    } else {
      try down(.space, at: start)
      up(.space)
    }
    let power = start + dial.back / dial.descent, end = power + (dial.back + dial.stop) / dial.sweep
    for t in [power, end] {
      try down(.space, at: t)
      up(.space)
    }
    return end
  }
}

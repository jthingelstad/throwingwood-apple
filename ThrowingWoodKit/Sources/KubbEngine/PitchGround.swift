import Foundation

/// The session's ground samples and fixed boxes, in Team A's pitch frame. From engine
/// 1.10.0 the pitch does not change during a match: it is fetched once a match.
public final class PitchGround: Decodable, Sendable {
  public struct Box: Decodable, Sendable {
    public let id, kind: String
    public let x, y, z, hx, hy, hz: Double
  }

  /// The default practice pitch may carry no explicit scene id.
  public let scene: String?
  public let flat: Bool
  public let seed: Int?
  public let x0, y0, step: Double
  public let nx, ny, bottom, top: Int
  public let h, hard, thick, slopeX, slopeY: [Int]
  public let obstacles: [Box]?

  /// Whether the ground's material varies: every pitch is flat since engine 1.11.0, and
  /// most scenes still have thicker and harder patches (the web's terrain.js).
  public var patched: Bool { hard.contains { $0 != 0 } || thick.contains { $0 != 0 } }

  private struct Cell {
    let i, nx: Int
    let dx, dy: Double

    init(_ x: Double, _ y: Double, _ x0: Double, _ y0: Double, _ step: Double, _ nx: Int, _ ny: Int) {
      let u = min(Double(nx - 1), max(0, (x - x0) / step))
      let v = min(Double(ny - 1), max(0, (y - y0) / step))
      let col = min(nx - 2, Int(u)), row = min(ny - 2, Int(v))
      self.nx = nx
      i = row * nx + col
      dx = u - Double(col)
      dy = v - Double(row)
    }

    func value(_ samples: [Int]) -> Double {
      let a = Double(samples[i]) * (1 - dx) + Double(samples[i + 1]) * dx
      let b = Double(samples[i + nx]) * (1 - dx) + Double(samples[i + nx + 1]) * dx
      return a * (1 - dy) + b * dy
    }
  }

  public func height(x: Double, y: Double) -> Double {
    guard !flat else { return 0 }
    return Cell(x, y, x0, y0, step, nx, ny).value(h) / 1000
  }

  /// One mesh vertex: its height in metres and the ground's material there.
  public func surface(x: Double, y: Double) -> (height: Double, hard: Double, thick: Double, slopeX: Double, slopeY: Double) {
    let c = Cell(x, y, x0, y0, step, nx, ny)
    return (c.value(h) / 1000, c.value(hard), c.value(thick), c.value(slopeX), c.value(slopeY))
  }
}

/// The engine's `ground` (engine 1.8.0, feature "ground"): the pitch a match is played
/// on, fixed for the match from engine 1.10.0 (kubb-engine docs/CLIENTS.md "1.10.0").
struct GroundReply: Decodable {
  let on: Bool
  let pitch: PitchGround?
}

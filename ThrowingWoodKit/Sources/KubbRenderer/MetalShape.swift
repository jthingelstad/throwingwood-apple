import CoreGraphics
import simd

/// A path in the canvas's own pixels, curves already made into short lines, and the triangles
/// that fill or stroke it.
struct FlatPath {
  struct Sub {
    var from: Int, to: Int
    var closed = false
  }
  var points: [SIMD2<Float>] = []
  var subs: [Sub] = []
  private var open = false

  var isEmpty: Bool { subs.isEmpty }

  mutating func clear() {
    points.removeAll(keepingCapacity: true)
    subs.removeAll(keepingCapacity: true)
    open = false
  }
  mutating func move(_ p: SIMD2<Float>) {
    subs.append(Sub(from: points.count, to: points.count + 1))
    points.append(p)
    open = true
  }
  mutating func line(_ p: SIMD2<Float>) {
    guard !subs.isEmpty else { return move(p) }
    // after a closed one, a line starts from where that one began
    if !open { move(points[subs[subs.count - 1].from]) }
    points.append(p)
    subs[subs.count - 1].to = points.count
  }
  mutating func close() {
    guard open, !subs.isEmpty else { return }
    subs[subs.count - 1].closed = true
    open = false
  }
  var last: SIMD2<Float> {
    guard let s = subs.last else { return .zero }
    return open ? points[points.count - 1] : points[s.from]
  }
  mutating func quad(_ c: SIMD2<Float>, _ e: SIMD2<Float>) {
    let s = last
    curve(s + (c - s) * (2 / 3), e + (c - e) * (2 / 3), e)
  }
  mutating func curve(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ e: SIMD2<Float>) {
    let s = last
    // as many lines as keep every one within a tenth of a pixel of the curve
    let bend = max(simd_length(s - 2 * a + b), simd_length(a - 2 * b + e))
    let n = max(1, min(96, Int((bend * 7.5).squareRoot().rounded(.up))))
    for i in 1...n {
      if i == n { return line(e) }
      let t = Float(i) / Float(n), u = 1 - t
      line(u * u * u * s + 3 * u * u * t * a + 3 * u * t * t * b + t * t * t * e)
    }
  }
  /// Every part made larger by `d` pixels all round, its corners kept.
  mutating func swell(_ d: Float) {
    for s in subs {
      var p = Array(points[s.from..<s.to])
      while p.count > 1, simd_distance(p[p.count - 1], p[0]) < 1e-3 { p.removeLast() }
      let n = p.count
      guard n > 2 else { continue }
      let side: Float = Triangulate.area(p[...]) > 0 ? 1 : -1
      func out(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> SIMD2<Float> {
        let e = b - a, l = max(simd_length(e), 1e-6)
        return SIMD2(e.y, -e.x) * (side / l)
      }
      for i in 0..<n {
        let a = out(p[(i + n - 1) % n], p[i]), b = out(p[i], p[(i + 1) % n])
        points[s.from + i] = p[i] + (a + b) * (d / max(0.5, 1 + simd_dot(a, b)))
      }
      for i in n..<max(n, s.to - s.from) { points[s.from + i] = points[s.from] }
    }
  }
  /// `path` through `m`.
  mutating func add(_ path: CGPath, _ m: CGAffineTransform) {
    func at(_ p: CGPoint) -> SIMD2<Float> {
      SIMD2(Float(m.a * p.x + m.c * p.y + m.tx), Float(m.b * p.x + m.d * p.y + m.ty))
    }
    path.applyWithBlock { e in
      let p = e.pointee.points
      switch e.pointee.type {
      case .moveToPoint: move(at(p[0]))
      case .addLineToPoint: line(at(p[0]))
      case .addQuadCurveToPoint: quad(at(p[0]), at(p[1]))
      case .addCurveToPoint: curve(at(p[0]), at(p[1]), at(p[2]))
      case .closeSubpath: close()
      @unknown default: break
      }
    }
  }

  var box: PixelBox {
    var b = PixelBox.nothing
    for p in points { b.add(p) }
    return b
  }
}

struct PixelBox: Equatable {
  var min: SIMD2<Float>, max: SIMD2<Float>
  static let nothing = PixelBox(min: SIMD2(repeating: .infinity), max: SIMD2(repeating: -.infinity))
  mutating func add(_ p: SIMD2<Float>) {
    min = simd_min(min, p)
    max = simd_max(max, p)
  }
  func grown(_ d: Float) -> PixelBox { PixelBox(min: min - d, max: max + d) }
  func meeting(_ o: PixelBox) -> PixelBox { PixelBox(min: simd_max(min, o.min), max: simd_min(max, o.max)) }
  func meets(_ o: PixelBox) -> Bool { all(min .< o.max) && all(o.min .< max) }
  var isEmpty: Bool { !(min.x < max.x && min.y < max.y) }
  private func all(_ m: SIMDMask<SIMD2<Int32>>) -> Bool { m[0] && m[1] }
}

/// A corner of a triangle as the GPU reads it (`TWVertex` in MetalShaders.swift).
struct CanvasVertex {
  var at: SIMD2<Float>
  /// premultiplied, 16 bits a channel
  var color: SIMD4<UInt16>
  /// a stroke: how far from its middle, along and across, and its half width; a filled
  /// triangle: a half width below zero; a picture or a gradient: where in it
  var t: SIMD4<Float>
  static let filled = SIMD4<Float>(0, 0, -1, 0)
}

enum Triangulate {
  /// Twice the area, signed by which way round it goes.
  static func area(_ p: ArraySlice<SIMD2<Float>>) -> Float {
    guard p.count > 2 else { return 0 }
    var sum: Float = 0
    let o = p[p.startIndex]
    var a = p[p.startIndex + 1] - o
    for i in (p.startIndex + 2)..<p.endIndex {
      let b = p[i] - o
      sum += a.x * b.y - a.y * b.x
      a = b
    }
    return sum
  }
  private static func cross(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Float {
    (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
  }
  /// Turns only one way, once round.
  static func convex(_ p: ArraySlice<SIMD2<Float>>) -> Bool {
    let n = p.count, s = p.startIndex
    guard n > 3 else { return true }
    var sign: Float = 0, flips = 0
    var before = p[s] - p[s + n - 1]
    for i in 0..<n {
      let a = p[s + i], b = p[s + (i + 1) % n], c = p[s + (i + 2) % n]
      let x = cross(a, b, c)
      if abs(x) > 1e-3 {
        if sign != 0, (x > 0) != (sign > 0) { return false }
        sign = x
      }
      // a star turns one way too, but more than once round
      let d = b - a
      if (d.x > 0) != (before.x > 0), d.x != 0, before.x != 0 { flips += 1 }
      if d.x != 0 { before = d }
    }
    return flips <= 3
  }
  private static func crosses(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, _ d: SIMD2<Float>) -> Bool {
    cross(a, b, c) * cross(a, b, d) < 0 && cross(c, d, a) * cross(c, d, b) < 0
  }
  /// A shape that never crosses itself, cut into triangles; nil: it does, or it would not cut.
  static func ears(_ p: ArraySlice<SIMD2<Float>>) -> [Int]? {
    var ring = Array(p.indices)
    // points that repeat, the last on the first among them, make no corner
    ring = ring.enumerated().filter { i, k in simd_distance_squared(p[k], p[ring[(i + 1) % ring.count]]) > 1e-8 }.map(\.1)
    let n = ring.count
    guard n > 2, n <= 48 else { return n > 48 ? nil : [] }
    for i in 0..<n {
      for j in stride(from: i + 2, to: n, by: 1) where !(i == 0 && j == n - 1) {
        if crosses(p[ring[i]], p[ring[i + 1]], p[ring[j]], p[ring[(j + 1) % n]]) { return nil }
      }
    }
    let way: Float = area(p) < 0 ? -1 : 1
    var out: [Int] = []
    out.reserveCapacity(3 * (n - 2))
    var i = 0, tried = 0
    while ring.count > 3 {
      let n = ring.count
      let ia = ring[(i + n - 1) % n], ib = ring[i % n], ic = ring[(i + 1) % n]
      let a = p[ia], b = p[ib], c = p[ic]
      let turn = cross(a, b, c) * way
      var ear = turn >= 0
      if ear, turn > 1e-6 {
        for k in ring where k != ia && k != ib && k != ic {
          let q = p[k]
          if cross(a, b, q) * way >= 0, cross(b, c, q) * way >= 0, cross(c, a, q) * way >= 0,
            q != a, q != b, q != c
          {
            ear = false
            break
          }
        }
      }
      if ear {
        out.append(ia)
        out.append(ib)
        out.append(ic)
        ring.remove(at: i % n)
        tried = 0
        i = i % n == 0 ? 0 : i % n - 1
      } else {
        i = (i + 1) % n
        tried += 1
        if tried > n { return nil }
      }
    }
    out += ring
    return out
  }
}

/// A line's look, in pixels.
struct Pen {
  var half: Float
  var cap: CGLineCap, join: CGLineJoin
  var dash: [Float] = [], phase: Float = 0
}

/// Strokes as quads. Each knows how far a pixel is from the line's middle, so its edge is
/// smooth however thin it is, and a line under a pixel wide is fainter and never broken up.
struct Stroker {
  let pen: Pen
  let color: SIMD4<UInt16>
  /// false: only the shape (for a clip), its edges the GPU's own
  let soft: Bool
  private(set) var pieces = 0
  private var out: [CanvasVertex]
  private let reach: Float

  static func make(_ path: FlatPath, _ pen: Pen, _ color: SIMD4<UInt16>, soft: Bool = true, into out: inout [CanvasVertex]) -> Int {
    var s = Stroker(pen: pen, color: color, soft: soft, out: out)
    out = []  // one owner, so nothing is copied
    for sub in path.subs { s.sub(path.points[sub.from..<sub.to], closed: sub.closed) }
    out = s.out
    return s.pieces
  }
  private init(pen: Pen, color: SIMD4<UInt16>, soft: Bool, out: [CanvasVertex]) {
    (self.pen, self.color, self.soft, self.out) = (pen, color, soft, out)
    reach = soft ? pen.half + 0.5 : max(0.5, pen.half)
  }

  private func corner(_ p: SIMD2<Float>, _ along: Float, _ across: Float) -> CanvasVertex {
    CanvasVertex(at: p, color: color, t: SIMD4(along, across, soft ? pen.half : -1, 0))
  }
  private mutating func quad(_ a: CanvasVertex, _ b: CanvasVertex, _ c: CanvasVertex, _ d: CanvasVertex) {
    out.append(a)
    out.append(b)
    out.append(c)
    out.append(a)
    out.append(c)
    out.append(d)
  }
  /// A line's body from a to b, its ends cut along `na` and `nb` (its two sides' way out).
  private mutating func body(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ na: SIMD2<Float>, _ nb: SIMD2<Float>) {
    quad(corner(a + na * reach, 0, reach), corner(b + nb * reach, 0, reach),
         corner(b - nb * reach, 0, -reach), corner(a - na * reach, 0, -reach))
    pieces += 1
  }
  /// Half a disc on the end of a line going `d`; both halves of one: a dot or a round corner.
  private mutating func round(_ p: SIMD2<Float>, _ d: SIMD2<Float>) {
    let n = SIMD2(-d.y, d.x) * reach, e = d * reach
    if soft {
      quad(corner(p + n, 0, reach), corner(p + n + e, reach, reach), corner(p - n + e, reach, -reach), corner(p - n, 0, -reach))
    } else {
      let steps = max(3, min(24, Int(reach)))
      var from = p + n
      for i in 1...steps {
        let a = Float.pi * Float(i) / Float(steps)
        let to = p + n * cos(a) + e * sin(a)
        for v in [p, from, to] { out.append(corner(v, 0, 0)) }
        from = to
      }
    }
  }
  private mutating func disc(_ p: SIMD2<Float>, _ d: SIMD2<Float>) {
    round(p, d)
    round(p, -d)
    pieces += 1
  }
  private mutating func end(_ p: SIMD2<Float>, _ d: SIMD2<Float>) {
    switch pen.cap {
    case .round: round(p, d)
    case .square:
      let n = SIMD2(-d.y, d.x)
      let e = p + d * pen.half
      quad(corner(p + n * reach, 0, reach), corner(e + n * reach, 0, reach), corner(e - n * reach, 0, -reach), corner(p - n * reach, 0, -reach))
    default: break
    }
  }

  private mutating func sub(_ given: ArraySlice<SIMD2<Float>>, closed: Bool) {
    var p: [SIMD2<Float>] = []
    p.reserveCapacity(given.count)
    for q in given where p.last.map({ simd_distance_squared($0, q) > 1e-6 }) ?? true { p.append(q) }
    var closed = closed
    if closed, p.count > 1, simd_distance_squared(p[0], p[p.count - 1]) <= 1e-6 { p.removeLast() }
    if p.count < 2 {
      if let q = p.first, pen.cap == .round, given.count > 1 || closed { disc(q, SIMD2(1, 0)) }
      return
    }
    if p.count < 3 { closed = false }
    guard pen.dash.reduce(0, +) > 1e-3 else { return run(p, closed: closed) }
    if closed { p.append(p[0]) }
    dashed(p)
  }

  private mutating func dashed(_ p: [SIMD2<Float>]) {
    let dash = pen.dash.count.isMultiple(of: 2) ? pen.dash : pen.dash + pen.dash
    var k = 0, left = dash[0], skip = pen.phase
    while skip > 0 {
      let step = min(skip, left)
      skip -= step
      left -= step
      if left <= 0 {
        k = (k + 1) % dash.count
        left = dash[k]
        if left <= 0, skip <= 0 { break }
      }
    }
    var piece: [SIMD2<Float>] = k.isMultiple(of: 2) ? [p[0]] : []
    for i in 1..<p.count {
      let a = p[i - 1], b = p[i]
      let length = simd_distance(a, b)
      let d = (b - a) / length
      var at: Float = 0
      while at + left < length {
        at += left
        let q = a + d * at
        if k.isMultiple(of: 2) {
          piece.append(q)
          if piece.count == 2, simd_distance_squared(piece[0], q) < 1e-6 {
            if pen.cap == .round { disc(q, d) }
          } else {
            run(piece, closed: false)
          }
          piece = []
        } else {
          piece = [q]
        }
        k = (k + 1) % dash.count
        left = dash[k]
      }
      left -= length - at
      if k.isMultiple(of: 2) { piece.append(b) }
    }
    if piece.count > 1 { run(piece, closed: false) }
  }

  /// One unbroken line through `given`.
  private mutating func run(_ given: [SIMD2<Float>], closed: Bool) {
    var p = given
    if p.count > 2 {
      p = [given[0]]
      for q in given.dropFirst() where simd_distance_squared(p[p.count - 1], q) > 1e-6 { p.append(q) }
    }
    let n = p.count
    guard n > 1 else { return }
    let count = closed ? n : n - 1
    var dirs: [SIMD2<Float>] = []
    dirs.reserveCapacity(count)
    for i in 0..<count { dirs.append(simd_normalize(p[(i + 1) % n] - p[i])) }
    func normal(_ d: SIMD2<Float>) -> SIMD2<Float> { SIMD2(-d.y, d.x) }
    // where two lines meet at i (the end of dirs[a], the start of dirs[b]): one cut both share
    // when the turn is slight, else each its own square end and a corner over them
    func shared(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> SIMD2<Float>? {
      guard simd_dot(a, b) > 0.8 else { return nil }
      let m = simd_normalize(normal(a) + normal(b))
      return m / max(0.5, simd_dot(m, normal(a)))
    }
    for i in 0..<count {
      let d = dirs[i], own = normal(d)
      var from = own, to = own
      if i > 0 || closed, let s = shared(dirs[(i + count - 1) % count], d) { from = s }
      let last = i == count - 1 && !closed
      if !last {
        let next = dirs[(i + 1) % count]
        if let s = shared(d, next) { to = s } else { bend(p[(i + 1) % n], d, next) }
      }
      body(p[i], p[(i + 1) % n], from, to)
    }
    if !closed {
      end(p[0], -dirs[0])
      end(p[n - 1], dirs[count - 1])
    }
  }

  /// A sharp corner at p between lines going a and b.
  private mutating func bend(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) {
    if pen.join == .round { return disc(p, a) }
    let side: Float = a.x * b.y - a.y * b.x > 0 ? -1 : 1
    let na = SIMD2(-a.y, a.x) * side, nb = SIMD2(-b.y, b.x) * side
    let m = na + nb
    let long = simd_length_squared(m)
    // the outer corner filled in: to its point, or cut off when that is too far (Quartz's 10)
    var tip: SIMD2<Float>?
    if pen.join == .miter, long > 0.04 { tip = p + m * (2 / long) * reach }
    let A = p + na * reach, B = p + nb * reach
    out.append(corner(p, 0, 0))
    out.append(corner(A, 0, reach))
    out.append(corner(tip ?? B, 0, reach))
    if let tip {
      out.append(corner(p, 0, 0))
      out.append(corner(tip, 0, reach))
      out.append(corner(B, 0, reach))
    }
    pieces += 1
  }
}

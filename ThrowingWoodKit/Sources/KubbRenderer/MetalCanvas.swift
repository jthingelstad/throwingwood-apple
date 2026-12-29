import CoreGraphics
import Foundation
import Metal
import simd

/// Records what the painter paints as triangles for the GPU. It has Core Graphics' state and
/// its rules for paths, so the same calls make the same picture (`PitchCanvas`); nothing is
/// drawn until `MetalPitch` encodes the finished recording. One recording holds as many lanes
/// as are painted into it (`tile`).
///
/// A shape that cuts simply into triangles goes straight into one long run of them, and most
/// of a pitch is a few such runs. Any other shape is counted into the stencil and then
/// covered, a path's clip is the stencil's top bit, and a layer is a picture of its own made
/// before the one it goes into.
public final class MetalCanvas: PitchCanvas {
  // MARK: what is recorded

  enum Blend: Int, CaseIterable { case normal, plus, minus, invert }
  enum Kind: Int, CaseIterable { case shape, once, image, dots, gradient, stencil }
  enum Stencil: Int, CaseIterable {
    case free, inside
    case wind, flip, join
    case cover, coverInside
    case once, onceInside
    case wipe, wipeAll
    case clip, clipInside
  }
  struct Op: Equatable {
    var kind: Kind, blend: Blend, stencil: Stencil
    var scissor: SIMD4<Int32>
    var first: Int, count: Int
    var texture: ObjectIdentifier?
    /// a layer made earlier in this recording, or where a gradient's stops start
    var layer = -1, stops = -1
  }
  final class Pass {
    var vertices: [CanvasVertex] = []
    var ops: [Op] = []
    /// its corner in the canvas, and its size, in pixels
    var origin = SIMD2<Int32>.zero, size = SIMD2<Int32>.zero
    var applied: Clip?
    func clear() {
      vertices.removeAll(keepingCapacity: true)
      ops.removeAll(keepingCapacity: true)
      applied = nil
    }
  }
  private(set) var passes: [Pass] = []
  /// every gradient's numbers, one after another
  private(set) var stops: [SIMD4<Float>] = []
  /// what the ops name, kept for as long as they do
  private(set) var textures: [ObjectIdentifier: MTLTexture] = [:]
  private var spare: [Pass] = []

  // MARK: the state

  final class Clip {
    let parent: Clip?
    let vertices: [CanvasVertex]
    let stencil: Stencil
    let box: PixelBox
    init(_ parent: Clip?, _ vertices: [CanvasVertex], _ stencil: Stencil, _ box: PixelBox) {
      (self.parent, self.vertices, self.stencil, self.box) = (parent, vertices, stencil, box)
    }
  }
  private struct State {
    var m = CGAffineTransform.identity
    var fill = CGColor(gray: 0, alpha: 1), stroke = CGColor(gray: 0, alpha: 1)
    var alpha: CGFloat = 1
    var width: CGFloat = 1
    var cap = CGLineCap.butt, join = CGLineJoin.miter
    var dash: [CGFloat] = [], phase: CGFloat = 0
    var blend = CGBlendMode.normal
    var quality = CGInterpolationQuality.default
    var smooth = true
    var scissor = PixelBox.nothing
    var clip: Clip?
  }
  private var state = State()
  private var stack: [State] = []
  private var layers: [(pass: Pass, state: State)] = []
  private var pass = Pass()
  private var path = FlatPath()
  /// the path is the outline of its own stroke (replacePathWithStrokedPath)
  private var outlined = false
  private var scratch: [CanvasVertex] = []
  private let shop: MetalTextures
  private(set) var scale: CGFloat = 1
  private(set) var pixels = SIMD2<Int32>.zero

  init(_ shop: MetalTextures) { self.shop = shop }

  /// Starts a picture of `size` points at `scale` pixels a point.
  func begin(size: CGSize, scale: CGFloat) {
    for p in passes {
      p.clear()
      spare.append(p)
    }
    passes.removeAll(keepingCapacity: true)
    stops.removeAll(keepingCapacity: true)
    textures.removeAll(keepingCapacity: true)
    stack.removeAll(keepingCapacity: true)
    layers.removeAll()
    path.clear()
    outlined = false
    self.scale = scale
    pixels = SIMD2(Int32((size.width * scale).rounded()), Int32((size.height * scale).rounded()))
    pass = spare.popLast() ?? Pass()
    pass.origin = .zero
    pass.size = pixels
    state = State()
    state.m = CGAffineTransform(scaleX: scale, y: scale)
    state.scissor = PixelBox(min: .zero, max: SIMD2(Float(pixels.x), Float(pixels.y)))
    shop.next()
  }
  func end() {
    while !layers.isEmpty { endTransparencyLayer() }
    passes.append(pass)
  }

  // MARK: painting

  private func premultiplied(_ c: CGColor) -> SIMD4<UInt16> {
    let v = Self.rgba(c)
    let a = v.w * Float(state.alpha)
    return SIMD4<UInt16>(clamping: SIMD4<Int32>((simd_clamp(SIMD4(v.x * a, v.y * a, v.z * a, a), .zero, .one) * 65535).rounded(.toNearestOrAwayFromZero)))
  }
  private static let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
  static func rgba(_ given: CGColor) -> SIMD4<Float> {
    var c = given
    if c.numberOfComponents == 4, let space = c.colorSpace, space.model == .rgb, space.name != CGColorSpace.sRGB,
      let same = c.converted(to: srgb, intent: .defaultIntent, options: nil)
    {
      c = same
    }
    guard let v = c.components else { return .zero }
    switch v.count {
    case 4: return SIMD4(Float(v[0]), Float(v[1]), Float(v[2]), Float(v[3]))
    case 2: return SIMD4(Float(v[0]), Float(v[0]), Float(v[0]), Float(v[1]))
    default: return SIMD4(0, 0, 0, 1)
    }
  }
  private func blend(_ color: SIMD4<UInt16>) -> Blend {
    switch state.blend {
    case .plusLighter: return .plus
    // |under - over|: white turns the picture inside out, a faint grey takes a little away
    case .difference: return color.x == color.w ? .invert : .minus
    default: return .normal
    }
  }
  private var solid: Bool { state.alpha >= 1 && state.blend == .normal }

  private func scissor(_ box: PixelBox) -> SIMD4<Int32>? {
    let o = pass.origin
    let lo = SIMD2<Int32>(Int32(max(-1e6, min(1e6, box.min.x)).rounded()), Int32(max(-1e6, min(1e6, box.min.y)).rounded())) &- o
    let hi = SIMD2<Int32>(Int32(max(-1e6, min(1e6, box.max.x)).rounded()), Int32(max(-1e6, min(1e6, box.max.y)).rounded())) &- o
    let a = SIMD2(max(0, lo.x), max(0, lo.y)), b = SIMD2(min(pass.size.x, hi.x), min(pass.size.y, hi.y))
    guard b.x > a.x, b.y > a.y else { return nil }
    return SIMD4(a.x, a.y, b.x - a.x, b.y - a.y)
  }
  private var whole: SIMD4<Int32> { SIMD4(0, 0, pass.size.x, pass.size.y) }

  /// Everything appended since `first`, as one op, or as more of the last one.
  private func op(_ kind: Kind, _ blend: Blend, _ stencil: Stencil, _ scissor: SIMD4<Int32>, from first: Int,
                  texture: MTLTexture? = nil, layer: Int = -1, stops: Int = -1)
  {
    let count = pass.vertices.count - first
    guard count > 0 else { return }
    let id = texture.map { ObjectIdentifier($0) }
    if let texture, let id { textures[id] = texture }
    if let last = pass.ops.last, last.kind == kind, last.blend == blend, last.stencil == stencil, last.scissor == scissor,
      last.texture == id, layer < 0, stops < 0, last.first + last.count == first,
      stencil == .free || stencil == .inside
    {
      pass.ops[pass.ops.count - 1].count += count
      return
    }
    pass.ops.append(Op(kind: kind, blend: blend, stencil: stencil, scissor: scissor, first: first, count: count,
                       texture: id, layer: layer, stops: stops))
  }
  private func corners(_ b: PixelBox, _ color: SIMD4<UInt16> = .zero, _ t: SIMD4<Float> = CanvasVertex.filled) {
    let a = CanvasVertex(at: b.min, color: color, t: t), c = CanvasVertex(at: b.max, color: color, t: t)
    let q = CanvasVertex(at: SIMD2(b.max.x, b.min.y), color: color, t: t)
    let r = CanvasVertex(at: SIMD2(b.min.x, b.max.y), color: color, t: t)
    pass.vertices += [a, q, c, a, c, r]
  }

  /// Makes the stencil's top bit the state's clip.
  private func applyClip() {
    guard let clip = state.clip, clip !== pass.applied else { return }
    var chain: [Clip] = []
    var c: Clip? = clip
    while let k = c, k !== pass.applied {
      chain.append(k)
      c = k.parent
    }
    if c == nil, let old = pass.applied {
      let first = pass.vertices.count
      corners(old.box)
      op(.stencil, .normal, .wipeAll, whole, from: first)
    }
    for k in chain.reversed() {
      var first = pass.vertices.count
      pass.vertices += k.vertices
      op(.stencil, .normal, k.stencil, whole, from: first)
      first = pass.vertices.count
      // over the clip it is inside of, to put out what this one leaves
      corners((k.parent?.box ?? k.box).grown(1))
      op(.stencil, .normal, k.parent == nil ? .clip : .clipInside, whole, from: first)
      if k.parent != nil {
        // and what it counted beyond that one
        first = pass.vertices.count
        corners(k.box.grown(1))
        op(.stencil, .normal, .wipe, whole, from: first)
      }
    }
    pass.applied = clip
  }
  private var visible: PixelBox { state.clip.map { $0.box.meeting(state.scissor) } ?? state.scissor }

  private func fan(_ p: ArraySlice<SIMD2<Float>>, _ color: SIMD4<UInt16>, into out: inout [CanvasVertex]) {
    guard p.count > 2 else { return }
    let s = p.startIndex
    let o = CanvasVertex(at: p[s], color: color, t: CanvasVertex.filled)
    for i in (s + 1)..<(p.endIndex - 1) {
      out.append(o)
      out.append(CanvasVertex(at: p[i], color: color, t: CanvasVertex.filled))
      out.append(CanvasVertex(at: p[i + 1], color: color, t: CanvasVertex.filled))
    }
  }

  private func paintFill(_ rule: CGPathFillRule) {
    guard !path.isEmpty else { return }
    let color = premultiplied(state.fill)
    guard color.w > 0 else { return }
    if !state.smooth, color.w == 65535, blend(color) == .normal, let s = path.subs.first,
      upright(path.points[s.from..<s.to]) == nil
    {
      path.swell(0.5)
    }
    let box = path.box.meeting(visible.grown(1))
    guard !box.isEmpty, let cut = scissor(state.scissor) else { return }
    applyClip()
    let inside: Stencil = state.clip == nil ? .free : .inside
    let mode = blend(color)
    let first = pass.vertices.count
    if simple(rule, over: color.w == 65535 && mode == .normal), triangles(color) {
      op(.shape, mode, inside, cut, from: first)
      return
    }
    pass.vertices.removeSubrange(first...)
    for s in path.subs { fan(path.points[s.from..<s.to], .zero, into: &pass.vertices) }
    op(.stencil, .normal, rule == .evenOdd ? .flip : .wind, cut, from: first)
    let next = pass.vertices.count
    corners(path.box.grown(1), color)
    op(.shape, mode, state.clip == nil ? .cover : .coverInside, cut, from: next)
  }
  /// No hole and nothing painted twice, going by which way round each part goes and where it is.
  private func simple(_ rule: CGPathFillRule, over: Bool) -> Bool {
    let subs = path.subs
    if subs.count == 1 { return true }
    if over, rule == .winding {
      var sign: Float = 0, same = true
      for s in subs {
        let a = Triangulate.area(path.points[s.from..<s.to])
        if abs(a) < 1e-3 { continue }
        if sign != 0, (a > 0) != (sign > 0) {
          same = false
          break
        }
        sign = a
      }
      if same { return true }
    }
    guard subs.count <= 48 else { return false }
    var boxes: [PixelBox] = []
    for s in subs {
      var b = PixelBox.nothing
      for p in path.points[s.from..<s.to] { b.add(p) }
      for o in boxes where o.meets(b) { return false }
      boxes.append(b)
    }
    return true
  }
  private func triangles(_ color: SIMD4<UInt16>) -> Bool {
    for s in path.subs {
      let p = path.points[s.from..<s.to]
      if Triangulate.convex(p) {
        fan(p, color, into: &pass.vertices)
      } else {
        guard let ears = Triangulate.ears(p) else { return false }
        for i in ears { pass.vertices.append(CanvasVertex(at: p[i], color: color, t: CanvasVertex.filled)) }
      }
    }
    return true
  }

  private var thickness: Float {
    let m = state.m
    return Float(state.width * abs(m.a * m.d - m.b * m.c).squareRoot())
  }
  private var pen: Pen {
    let k = state.width > 0 ? CGFloat(thickness) / state.width : 1
    return Pen(half: max(0.02, thickness / 2), cap: state.cap, join: state.join, dash: state.dash.map { Float($0 * k) }, phase: Float(state.phase * k))
  }
  private func paintStroke() {
    guard !path.isEmpty, state.width > 0 else { return }
    let color = premultiplied(state.stroke)
    guard color.w > 0, let cut = scissor(state.scissor) else { return }
    let box = path.box.grown(thickness + 2)
    guard !box.meeting(visible).isEmpty else { return }
    applyClip()
    let mode = blend(color), first = pass.vertices.count
    let pieces = Stroker.make(path, pen, color, into: &pass.vertices)
    let clipped = state.clip != nil
    if (color.w == 65535 && mode == .normal) || pieces < 2 {
      op(.shape, mode, clipped ? .inside : .free, cut, from: first)
      return
    }
    // seen through, so a pixel is painted once however many of its pieces cross there
    op(.once, mode, clipped ? .onceInside : .once, cut, from: first)
    let next = pass.vertices.count
    corners(box)
    op(.stencil, .normal, .wipe, cut, from: next)
  }

  // MARK: the calls

  public func saveGState() { stack.append(state) }
  public func restoreGState() { if let s = stack.popLast() { state = s } }
  public func translateBy(x: CGFloat, y: CGFloat) { state.m = state.m.translatedBy(x: x, y: y) }
  public func scaleBy(x: CGFloat, y: CGFloat) { state.m = state.m.scaledBy(x: x, y: y) }
  public func rotate(by angle: CGFloat) { state.m = state.m.rotated(by: angle) }
  /// As a UIKit context's: y down is a negative scale.
  public var userSpaceToDeviceSpaceTransform: CGAffineTransform {
    state.m.concatenating(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: CGFloat(pixels.y)))
  }
  public func setFillColor(_ color: CGColor) { state.fill = color }
  public func setStrokeColor(_ color: CGColor) { state.stroke = color }
  public func setAlpha(_ alpha: CGFloat) { state.alpha = max(0, min(1, alpha)) }
  public func setLineWidth(_ width: CGFloat) { state.width = width }
  public func setLineCap(_ cap: CGLineCap) { state.cap = cap }
  public func setLineJoin(_ join: CGLineJoin) { state.join = join }
  public func setLineDash(phase: CGFloat, lengths: [CGFloat]) { (state.phase, state.dash) = (phase, lengths) }
  public func setBlendMode(_ mode: CGBlendMode) { state.blend = mode }
  /// Every edge here is the GPU's (four samples a pixel). Core Graphics without smoothing
  /// paints every pixel a shape touches, half a pixel more all round: that is what gives the
  /// grass its weight, so a shape is made that much larger. Not one whose edges are whole
  /// pixels already, and not the ground's tones, which must meet and never overlap.
  public func setShouldAntialias(_ on: Bool) { state.smooth = on }
  public var interpolationQuality: CGInterpolationQuality {
    get { state.quality }
    set { state.quality = newValue }
  }

  private func at(_ p: CGPoint) -> SIMD2<Float> {
    let m = state.m
    return SIMD2(Float(m.a * p.x + m.c * p.y + m.tx), Float(m.b * p.x + m.d * p.y + m.ty))
  }
  public func beginPath() {
    path.clear()
    outlined = false
  }
  public func move(to point: CGPoint) { path.move(at(point)) }
  public func addLine(to point: CGPoint) { path.line(at(point)) }
  public func addLines(between points: [CGPoint]) {
    guard let first = points.first else { return }
    move(to: first)
    for p in points.dropFirst() { addLine(to: p) }
  }
  public func addRect(_ r: CGRect) {
    path.move(at(CGPoint(x: r.minX, y: r.minY)))
    path.line(at(CGPoint(x: r.maxX, y: r.minY)))
    path.line(at(CGPoint(x: r.maxX, y: r.maxY)))
    path.line(at(CGPoint(x: r.minX, y: r.maxY)))
    path.close()
  }
  public func addEllipse(in rect: CGRect) { path.add(CGPath(ellipseIn: rect, transform: nil), state.m) }
  public func addArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {
    let arc = CGMutablePath()
    arc.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: clockwise)
    addPath(arc)
  }
  public func addPath(_ p: CGPath) { path.add(p, state.m) }
  public func closePath() { path.close() }
  public func replacePathWithStrokedPath() { outlined = true }

  public func fillPath(using rule: CGPathFillRule) {
    paintFill(rule)
    beginPath()
  }
  public func strokePath() {
    paintStroke()
    beginPath()
  }
  public func drawPath(using mode: CGPathDrawingMode) {
    switch mode {
    case .fill, .fillStroke: paintFill(.winding)
    case .eoFill, .eoFillStroke: paintFill(.evenOdd)
    default: break
    }
    if mode == .stroke || mode == .fillStroke || mode == .eoFillStroke { paintStroke() }
    beginPath()
  }
  public func fill(_ rect: CGRect) {
    beginPath()
    addRect(rect)
    fillPath()
  }
  public func fill(_ rects: [CGRect]) {
    beginPath()
    for r in rects { addRect(r) }
    fillPath()
  }
  public func fillEllipse(in rect: CGRect) {
    beginPath()
    addEllipse(in: rect)
    fillPath()
  }
  public func strokeEllipse(in rect: CGRect) {
    beginPath()
    addEllipse(in: rect)
    strokePath()
  }

  public func clip(using rule: CGPathFillRule) {
    defer { beginPath() }
    if outlined {
      var v: [CanvasVertex] = []
      _ = Stroker.make(path, pen, .zero, soft: false, into: &v)
      narrow(v, .join, path.box.grown(thickness / 2 + 1))
      return
    }
    guard !path.isEmpty else {
      state.scissor = PixelBox(min: .zero, max: .zero)
      return
    }
    if path.subs.count == 1, let r = upright(path.points[...]) {
      state.scissor = state.scissor.meeting(r)
      return
    }
    var v: [CanvasVertex] = []
    for s in path.subs { fan(path.points[s.from..<s.to], .zero, into: &v) }
    narrow(v, rule == .evenOdd ? .flip : .wind, path.box)
  }
  private func narrow(_ v: [CanvasVertex], _ stencil: Stencil, _ box: PixelBox) {
    let within = box.meeting(state.clip?.box ?? box)
    if within.isEmpty || v.isEmpty {
      state.scissor = PixelBox(min: .zero, max: .zero)
      return
    }
    state.clip = Clip(state.clip, v, stencil, box)
    state.scissor = state.scissor.meeting(box.grown(1))
  }
  /// A rectangle square to the screen, whose sides are whole pixels (nothing to smooth).
  private func upright(_ given: ArraySlice<SIMD2<Float>>) -> PixelBox? {
    var p = Array(given)
    if p.count == 5, p[4] == p[0] { p.removeLast() }
    guard p.count == 4 else { return nil }
    var b = PixelBox.nothing
    for (i, q) in p.enumerated() {
      let n = p[(i + 1) % 4]
      guard abs(q.x - n.x) < 1e-3 || abs(q.y - n.y) < 1e-3 else { return nil }
      b.add(q)
    }
    for v in [b.min.x, b.min.y, b.max.x, b.max.y] where abs(v - v.rounded()) > 0.02 && v > 0 && v < 1e5 { return nil }
    return b
  }
  public func clip(to rect: CGRect) {
    beginPath()
    addRect(rect)
    clip(using: .winding)
  }

  // MARK: gradients, pictures and layers

  private func gradient(_ g: PitchGradient, _ a: SIMD4<Float>, _ b: SIMD4<Float>, _ options: CGGradientDrawingOptions) {
    let box = visible
    guard !box.isEmpty, let cut = scissor(state.scissor), state.m.isInvertible else { return }
    applyClip()
    let start = stops.count, n = min(g.colors.count, g.locations.count)
    stops.append(SIMD4(Float(n), options.contains(.drawsBeforeStartLocation) ? 1 : 0,
                       options.contains(.drawsAfterEndLocation) ? 1 : 0, Float(state.alpha)))
    stops.append(a)
    stops.append(b)
    for i in 0..<n { stops.append(Self.rgba(g.colors[i])) }
    for i in 0..<n { stops.append(SIMD4(Float(g.locations[i]), 0, 0, 0)) }
    let back = state.m.inverted(), first = pass.vertices.count
    corners(box)
    for i in first..<pass.vertices.count {
      let p = pass.vertices[i].at
      let q = CGPoint(x: CGFloat(p.x), y: CGFloat(p.y)).applying(back)
      pass.vertices[i].t = SIMD4(Float(q.x), Float(q.y), 0, 0)
    }
    op(.gradient, state.blend == .plusLighter ? .plus : .normal, state.clip == nil ? .free : .inside, cut, from: first, stops: start)
  }
  public func drawLinearGradient(_ g: PitchGradient, start: CGPoint, end: CGPoint, options: CGGradientDrawingOptions) {
    gradient(g, SIMD4(Float(start.x), Float(start.y), Float(end.x), Float(end.y)), SIMD4(0, 0, 0, 0), options)
  }
  public func drawRadialGradient(
    _ g: PitchGradient, startCenter a: CGPoint, startRadius: CGFloat, endCenter b: CGPoint, endRadius: CGFloat,
    options: CGGradientDrawingOptions
  ) {
    gradient(g, SIMD4(Float(a.x), Float(a.y), Float(b.x), Float(b.y)), SIMD4(Float(startRadius), Float(endRadius), 1, 0), options)
  }

  /// `box` (this canvas's own space) filled from a texture, its first row along `minY`.
  private func stamp(_ texture: MTLTexture, _ kind: Kind = .image, _ box: CGRect, flipped: Bool, whole: Bool = false) {
    guard let cut = scissor(state.scissor) else { return }
    var p = [at(CGPoint(x: box.minX, y: box.minY)), at(CGPoint(x: box.maxX, y: box.minY)),
             at(CGPoint(x: box.maxX, y: box.maxY)), at(CGPoint(x: box.minX, y: box.maxY))]
    var reach = PixelBox.nothing
    for q in p { reach.add(q) }
    guard !reach.meeting(visible).isEmpty else { return }
    if whole {
      // words at the screen's own size sit on whole pixels, or they blur
      let d = p[0].rounded(.toNearestOrAwayFromZero) - p[0]
      for i in 0..<4 { p[i] += d }
    }
    applyClip()
    let a = UInt16((Float(state.alpha) * 65535).rounded())
    let color = SIMD4(repeating: a), top: Float = flipped ? 1 : 0
    let v = [
      CanvasVertex(at: p[0], color: color, t: SIMD4(0, top, 0, 0)), CanvasVertex(at: p[1], color: color, t: SIMD4(1, top, 0, 0)),
      CanvasVertex(at: p[2], color: color, t: SIMD4(1, 1 - top, 0, 0)), CanvasVertex(at: p[3], color: color, t: SIMD4(0, 1 - top, 0, 0)),
    ]
    let first = pass.vertices.count
    for i in [0, 1, 2, 0, 2, 3] { pass.vertices.append(v[i]) }
    op(kind, state.blend == .plusLighter ? .plus : .normal, state.clip == nil ? .free : .inside, cut, from: first, texture: texture)
  }
  public func draw(_ image: CGImage, in rect: CGRect, byTiling: Bool) {
    guard let texture = shop.texture(image) else { return }
    let dots = state.quality == CGInterpolationQuality.none
    guard byTiling else { return stamp(texture, dots ? .dots : .image, rect, flipped: true) }
    let box = visible
    guard !box.isEmpty, rect.width > 0, rect.height > 0, state.m.isInvertible, let cut = scissor(state.scissor) else { return }
    applyClip()
    let back = state.m.inverted(), first = pass.vertices.count
    let a = UInt16((Float(state.alpha) * 65535).rounded())
    corners(box, SIMD4(repeating: a))
    for i in first..<pass.vertices.count {
      let p = pass.vertices[i].at
      let q = CGPoint(x: CGFloat(p.x), y: CGFloat(p.y)).applying(back)
      pass.vertices[i].t = SIMD4(Float((q.x - rect.minX) / rect.width), Float((rect.maxY - q.y) / rect.height), 0, 0)
    }
    op(.dots, .normal, state.clip == nil ? .free : .inside, cut, from: first, texture: texture)
  }
  public func picture(_ key: AnyHashable, in box: CGRect, _ draw: (CGContext) -> Void) {
    let m = state.m
    let k = max(hypot(m.a, m.b), hypot(m.c, m.d))
    guard k > 0, box.width > 0, box.height > 0 else { return }
    // made at the screen's own size, or for a word that grows at the next of a few larger ones,
    // two to a doubling and none longer than half the screen: each is a picture to draw and to
    // keep, and a name on a kubb that flies past the camera was 27 MB at the screen's length
    let own = abs(k / scale - 1) < 0.002
    let most = CGFloat(max(pixels.x, pixels.y)) / 2 / max(box.width, box.height)
    let made = own ? scale : min(most, scale * pow(2, (log2(k / scale) * 2).rounded(.up) / 2))
    guard let texture = shop.picture(key, box: box, scale: made, draw) else { return }
    let size = CGSize(width: CGFloat(texture.width) / made, height: CGFloat(texture.height) / made)
    stamp(texture, .image, CGRect(origin: box.origin, size: size), flipped: false, whole: own && m.b == 0 && m.c == 0)
  }

  public func beginTransparencyLayer(auxiliaryInfo: CFDictionary?) { layer(visible) }
  public func beginTransparencyLayer(in rect: CGRect, auxiliaryInfo: CFDictionary?) {
    var b = PixelBox.nothing
    for p in [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY),
              CGPoint(x: rect.minX, y: rect.maxY)]
    { b.add(at(p)) }
    layer(b.meeting(visible))
  }
  private func layer(_ box: PixelBox) {
    layers.append((pass, state))
    let next = spare.popLast() ?? Pass()
    let lo = SIMD2<Int32>(Int32(max(0, box.min.x).rounded(.down)), Int32(max(0, box.min.y).rounded(.down)))
    let hi = SIMD2<Int32>(Int32(min(Float(pixels.x), box.max.x).rounded(.up)), Int32(min(Float(pixels.y), box.max.y).rounded(.up)))
    next.origin = box.isEmpty ? .zero : lo
    next.size = box.isEmpty ? .zero : SIMD2(max(0, hi.x - lo.x), max(0, hi.y - lo.y))
    pass = next
    state.alpha = 1
    state.blend = .normal
    state.clip = nil
    state.scissor = PixelBox(min: SIMD2(Float(lo.x), Float(lo.y)), max: SIMD2(Float(hi.x), Float(hi.y)))
    if next.size.x == 0 || next.size.y == 0 { state.scissor = PixelBox(min: .zero, max: .zero) }
  }
  public func endTransparencyLayer() {
    guard let (outer, was) = layers.popLast() else { return }
    let done = pass
    pass = outer
    state = was
    guard !done.ops.isEmpty, let cut = scissor(state.scissor) else {
      done.clear()
      spare.append(done)
      return
    }
    passes.append(done)
    applyClip()
    let a = UInt16((Float(state.alpha) * 65535).rounded())
    let lo = SIMD2(Float(done.origin.x), Float(done.origin.y)), size = SIMD2(Float(done.size.x), Float(done.size.y))
    let first = pass.vertices.count
    corners(PixelBox(min: lo, max: lo + size), SIMD4(repeating: a))
    // in the layer's own pixels: its texture may be larger than it is
    for i in first..<pass.vertices.count {
      let p = pass.vertices[i].at - lo
      pass.vertices[i].t = SIMD4(p.x, p.y, 0, 0)
    }
    op(.dots, state.blend == .plusLighter ? .plus : .normal, state.clip == nil ? .free : .inside, cut, from: first, layer: passes.count - 1)
  }

  /// Whether this recording would draw just what `last` drew.
  func same(as last: MetalCanvas) -> Bool {
    guard last.pixels == pixels, last.passes.count == passes.count, last.stops == stops else { return false }
    for (a, b) in zip(passes, last.passes) {
      guard a.origin == b.origin, a.size == b.size, a.vertices.count == b.vertices.count, a.ops == b.ops else { return false }
      let equal = a.vertices.withUnsafeBytes { p in
        b.vertices.withUnsafeBytes { q in
          guard let x = p.baseAddress, let y = q.baseAddress else { return true }
          return memcmp(x, y, p.count) == 0
        }
      }
      guard equal else { return false }
    }
    return true
  }
}

extension CGAffineTransform {
  var isInvertible: Bool { abs(a * d - b * c) > 1e-12 }
}

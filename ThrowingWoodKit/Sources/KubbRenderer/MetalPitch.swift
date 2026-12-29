import CoreGraphics
import Foundation
import Metal
import QuartzCore
import simd

/// The device, and what is made once for it: one for the whole app.
final class MetalGPU {
  /// Used from the main thread only: `MetalPitch` is the one way in.
  nonisolated(unsafe) static let shared = MetalGPU()
  static let format = MTLPixelFormat.bgra8Unorm
  static let samples = 4
  let device: MTLDevice
  let queue: MTLCommandQueue
  private let library: MTLLibrary
  private var pipelines: [Int: MTLRenderPipelineState] = [:]
  private var stencils: [MetalCanvas.Stencil: MTLDepthStencilState] = [:]
  /// the many-sample picture never leaves the GPU's own memory where it can stay there
  let passing: MTLStorageMode

  private init?() {
    guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
      device.supportsTextureSampleCount(Self.samples)
    else { return nil }
    do { library = try device.makeLibrary(source: MetalShaders.source, options: nil) } catch {
      assertionFailure("the pitch's shaders do not compile: \(error)")
      return nil
    }
    (self.device, self.queue) = (device, queue)
    #if targetEnvironment(simulator)
      passing = .private
    #else
      passing = device.supportsFamily(.apple1) ? .memoryless : .private
    #endif
    for s in MetalCanvas.Stencil.allCases { stencils[s] = makeStencil(s) }
  }

  func pipeline(_ kind: MetalCanvas.Kind, _ blend: MetalCanvas.Blend, layer: Bool) -> MTLRenderPipelineState? {
    let key = kind.rawValue * 16 + blend.rawValue * 2 + (layer ? 1 : 0)
    if let p = pipelines[key] { return p }
    let d = MTLRenderPipelineDescriptor()
    d.vertexFunction = library.makeFunction(name: "tw_vertex")
    let names: [MetalCanvas.Kind: String] = [
      .shape: "tw_shape", .once: "tw_once", .image: "tw_image", .dots: "tw_dots", .gradient: "tw_gradient", .stencil: "tw_stencil",
    ]
    d.fragmentFunction = library.makeFunction(name: layer ? "tw_layer" : names[kind] ?? "")
    d.rasterSampleCount = Self.samples
    d.stencilAttachmentPixelFormat = .stencil8
    guard let c = d.colorAttachments[0] else { return nil }
    c.pixelFormat = Self.format
    if kind == .stencil {
      c.writeMask = []
    } else {
      c.isBlendingEnabled = true
      (c.sourceRGBBlendFactor, c.sourceAlphaBlendFactor) = (.one, .one)
      (c.destinationRGBBlendFactor, c.destinationAlphaBlendFactor) = (.oneMinusSourceAlpha, .oneMinusSourceAlpha)
      switch blend {
      case .normal: break
      case .plus: (c.destinationRGBBlendFactor, c.destinationAlphaBlendFactor) = (.one, .one)
      case .minus: (c.rgbBlendOperation, c.destinationRGBBlendFactor) = (.reverseSubtract, .one)
      case .invert: c.sourceRGBBlendFactor = .oneMinusDestinationColor
      }
    }
    let made = try? device.makeRenderPipelineState(descriptor: d)
    assert(made != nil, "no pipeline for \(kind) \(blend)")
    pipelines[key] = made
    return made
  }

  func stencil(_ s: MetalCanvas.Stencil) -> MTLDepthStencilState? { stencils[s] }
  /// The value each one compares with, and writes where it replaces.
  static func reference(_ s: MetalCanvas.Stencil) -> UInt32 {
    switch s {
    case .inside, .coverInside, .onceInside, .clip, .clipInside: 0x80
    case .join: 1
    default: 0
    }
  }
  /// The top bit is the clip; the other seven count a shape, and are zero between shapes.
  private func makeStencil(_ s: MetalCanvas.Stencil) -> MTLDepthStencilState? {
    let d = MTLDepthStencilDescriptor()
    guard s != .free else { return device.makeDepthStencilState(descriptor: d) }
    func face(
      _ test: MTLCompareFunction, _ read: UInt32, _ write: UInt32, pass: MTLStencilOperation, fail: MTLStencilOperation = .keep
    ) -> MTLStencilDescriptor {
      let f = MTLStencilDescriptor()
      (f.stencilCompareFunction, f.readMask, f.writeMask) = (test, read, write)
      (f.depthStencilPassOperation, f.stencilFailureOperation) = (pass, fail)
      return f
    }
    let both: MTLStencilDescriptor
    switch s {
    case .free: return nil
    case .inside: both = face(.equal, 0x80, 0, pass: .keep)
    case .wind:
      d.frontFaceStencil = face(.always, 0xff, 0x7f, pass: .incrementWrap)
      d.backFaceStencil = face(.always, 0xff, 0x7f, pass: .decrementWrap)
      return device.makeDepthStencilState(descriptor: d)
    case .flip: both = face(.always, 0xff, 1, pass: .invert)
    case .join: both = face(.always, 0xff, 0x7f, pass: .replace)
    case .cover: both = face(.notEqual, 0x7f, 0x7f, pass: .zero)
    case .coverInside: both = face(.less, 0xff, 0x7f, pass: .zero, fail: .zero)
    case .once: both = face(.equal, 0x7f, 0x7f, pass: .incrementClamp)
    case .onceInside: both = face(.equal, 0xff, 0x7f, pass: .incrementClamp)
    case .wipe: both = face(.always, 0xff, 0x7f, pass: .zero)
    case .wipeAll: both = face(.always, 0xff, 0xff, pass: .zero)
    case .clip: both = face(.notEqual, 0x7f, 0xff, pass: .replace, fail: .zero)
    case .clipInside: both = face(.less, 0xff, 0xff, pass: .replace, fail: .zero)
    }
    (d.frontFaceStencil, d.backFaceStencil) = (both, both)
    return device.makeDepthStencilState(descriptor: d)
  }

  func target(_ width: Int, _ height: Int, _ format: MTLPixelFormat, samples: Int, _ storage: MTLStorageMode, read: Bool = false)
    -> MTLTexture?
  {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
    d.usage = read ? [.renderTarget, .shaderRead] : .renderTarget
    d.storageMode = storage
    if samples > 1 {
      d.textureType = .type2DMultisample
      d.sampleCount = samples
    }
    return device.makeTexture(descriptor: d)
  }
}

/// Pictures the GPU keeps: the painter's images, and what `picture` had Core Graphics draw.
final class MetalTextures {
  private struct Kept {
    var texture: MTLTexture
    var used: Int
    /// the image itself, so its identity is not given to another while it is a key
    var image: CGImage?
  }
  private struct Drawn: Hashable {
    var key: AnyHashable
    var scale: Int, width: Int, height: Int
  }
  private let gpu: MetalGPU
  private var kept: [AnyHashable: Kept] = [:]
  private var frame = 0
  init(_ gpu: MetalGPU) { self.gpu = gpu }

  /// A new frame; now and then, what has not been drawn for a while goes.
  func next() {
    frame += 1
    if frame.isMultiple(of: 120) { kept = kept.filter { frame - $0.value.used < 600 } }
  }
  var count: Int { kept.count }

  func texture(_ image: CGImage) -> MTLTexture? {
    find(ObjectIdentifier(image), image) {
      let full = CGRect(x: 0, y: 0, width: image.width, height: image.height)
      return make(image.width, image.height, mips: image.width > 8 && image.height > 8) { c in
        c.interpolationQuality = .none
        c.draw(image, in: full)
      }
    }
  }
  func picture(_ key: AnyHashable, box: CGRect, scale: CGFloat, _ draw: (CGContext) -> Void) -> MTLTexture? {
    let w = Int((box.width * scale).rounded(.up)), h = Int((box.height * scale).rounded(.up))
    guard w > 0, h > 0, w <= 4096, h <= 4096 else { return nil }
    return find(Drawn(key: key, scale: Int(scale * 1000), width: w, height: h), nil) {
      make(w, h, mips: false) { c in
        c.translateBy(x: 0, y: CGFloat(h))
        c.scaleBy(x: scale, y: -scale)
        c.translateBy(x: -box.minX, y: -box.minY)
        draw(c)
      }
    }
  }
  private func find(_ key: AnyHashable, _ image: CGImage?, _ make: () -> MTLTexture?) -> MTLTexture? {
    if kept[key] != nil {
      kept[key]?.used = frame
      return kept[key]?.texture
    }
    guard let made = make() else { return nil }
    kept[key] = Kept(texture: made, used: frame, image: image)
    return made
  }
  private func make(_ w: Int, _ h: Int, mips: Bool, _ draw: (CGContext) -> Void) -> MTLTexture? {
    let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info),
      let data = c.data
    else { return nil }
    draw(c)
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: MetalGPU.format, width: w, height: h, mipmapped: mips)
    d.usage = .shaderRead
    guard let t = gpu.device.makeTexture(descriptor: d) else { return nil }
    t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: c.bytesPerRow)
    if mips, t.mipmapLevelCount > 1, let b = gpu.queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() {
      e.generateMipmaps(for: t)
      e.endEncoding()
      b.commit()
    }
    return t
  }
}

/// One board drawn by the GPU: a layer to put in a view, and the way to paint it. The same on
/// every platform; what is painted, and how many lanes of it, is the caller's.
@MainActor
public final class MetalPitch {
  /// `TW_CG=1` in a debug build, or no GPU to draw with: the old renderer, on the CPU.
  nonisolated public static let wanted: Bool = {
    #if DEBUG
      if ProcessInfo.processInfo.environment["TW_CG"] == "1" { return false }
    #endif
    return MetalGPU.shared != nil
  }()

  /// Unowned: the layer owns this (`PitchLayer.pitch`), and held back it would keep itself and
  /// every texture of the board for as long as the app runs.
  public unowned let layer: CAMetalLayer
  private let painter: MetalPainter
  /// Told how long a frame took to paint and send, and how many pixels it was.
  public var drew: ((Double, Double) -> Void)?
  /// Told of a frame that was painted and not sent; true: the screen had no room for it.
  public var skipped: ((Bool) -> Void)?

  public init?(_ layer: CAMetalLayer, opaque: Bool = true) {
    guard Self.wanted, let gpu = MetalGPU.shared else { return nil }
    self.layer = layer
    painter = MetalPainter(gpu)
    layer.device = gpu.device
    layer.pixelFormat = MetalGPU.format
    layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    layer.framebufferOnly = true
    layer.isOpaque = opaque
    layer.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "frame": NSNull()]
  }

  /// Paints and shows a frame of `size` points, `scale` pixels to each. A frame that would be
  /// the very one on screen is not sent to the GPU.
  public func draw(size: CGSize, scale: CGFloat, _ paint: (PitchCanvas) -> Void) {
    let start = CACurrentMediaTime()
    let pixels = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    guard pixels.width >= 1, pixels.height >= 1 else { return }
    let resized = layer.drawableSize != pixels
    if resized { layer.drawableSize = pixels }
    if layer.contentsScale != scale { layer.contentsScale = scale }
    guard painter.record(size: size, scale: scale, paint) || resized || !shown else {
      skipped?(false)
      return
    }
    guard let drawable = layer.nextDrawable() else {
      // the screen had no room for it: ask again, or a pitch where nothing moves stays as it was
      shown = false
      skipped?(true)
      DispatchQueue.main.async { [layer] in layer.setNeedsDisplay() }
      return
    }
    shown = painter.send(to: drawable.texture) { $0.present(drawable) }
    guard shown else {
      // no memory for it just now: again in a moment, or a still pitch stays blank
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak layer] in layer?.setNeedsDisplay() }
      return
    }
    drew?(CACurrentMediaTime() - start, Double(pixels.width * pixels.height))
  }
  /// The next frame is sent whatever it is (the view was away, or its screen changed).
  public func refresh() { shown = false }
  private var shown = false

  /// The same painting as a picture, not shown.
  static func image(size: CGSize, scale: CGFloat, _ paint: (PitchCanvas) -> Void) -> CGImage? {
    guard let gpu = MetalGPU.shared else { return nil }
    let painter = MetalPainter(gpu)
    _ = painter.record(size: size, scale: scale, paint)
    return painter.image()
  }
}

#if canImport(UIKit)
  import UIKit

  /// The layer of a view that draws the pitch on the GPU. The view is written as if it drew
  /// itself: it asks with `setNeedsDisplay()`, and paints in `paint(_:)`.
  ///
  ///     override class var layerClass: AnyClass { PitchLayer.kind }
  ///     init … { PitchLayer.host(self) { [weak self] in self?.paint($0) } }
  ///     override func draw(_ rect: CGRect) { … paint(context) }  // the old renderer
  public final class PitchLayer: CAMetalLayer {
    /// A plain layer where the old renderer is asked for.
    public static var kind: AnyClass { MetalPitch.wanted ? PitchLayer.self : CALayer.self }
    private var paint: ((PitchCanvas) -> Void)?
    private var pitch: MetalPitch?

    @MainActor public static func host(_ view: UIView, _ paint: @escaping (PitchCanvas) -> Void) {
      guard let layer = view.layer as? PitchLayer else { return }
      layer.paint = paint
      layer.pitch = MetalPitch(layer)
      // what was asked for while the app was away was not drawn
      NotificationCenter.default.addObserver(
        layer, selector: #selector(back), name: UIApplication.didBecomeActiveNotification, object: nil)
      #if DEBUG
        layer.pitch?.drew = { BoardBench.drew($0, pixels: $1) }
        layer.pitch?.skipped = { BoardBench.skipped(refused: $0) }
      #endif
    }
    /// The next frame is sent even if it is the same picture.
    @MainActor public static func refresh(_ view: UIView) { (view.layer as? PitchLayer)?.pitch?.refresh() }

    @MainActor @objc private func back() {
      pitch?.refresh()
      setNeedsDisplay()
    }

    public override func display() {
      // a view's layer is asked for its picture on the main thread
      nonisolated(unsafe) let layer = self
      MainActor.assumeIsolated {
        // the GPU takes nothing from an app that is not on the screen
        guard let paint = layer.paint, let pitch = layer.pitch,
          UIApplication.shared.applicationState != .background
        else { return }
        pitch.draw(size: layer.bounds.size, scale: layer.contentsScale, paint)
      }
    }
  }
#endif

/// Records a frame and gives it to the GPU.
final class MetalPainter {
  private let gpu: MetalGPU
  private let shop: MetalTextures
  /// the frame being recorded and the last one sent
  private var canvas: MetalCanvas, last: MetalCanvas
  private var recorded = false
  private struct Room {
    var vertices: MTLBuffer?, stops: MTLBuffer?
  }
  private var rooms = [Room(), Room(), Room()]
  private var turn = 0
  private let free = DispatchSemaphore(value: 3)
  /// What a pass is drawn in: its many-sample picture and stencil, and for a layer the
  /// picture the board reads after.
  private struct Sheet {
    var many: MTLTexture, stencil: MTLTexture, picture: MTLTexture?
  }
  private var board: Sheet?, layers: [Sheet] = []

  init(_ gpu: MetalGPU) {
    self.gpu = gpu
    shop = MetalTextures(gpu)
    canvas = MetalCanvas(shop)
    last = MetalCanvas(shop)
  }

  /// False: it is what was sent last.
  func record(size: CGSize, scale: CGFloat, _ paint: (PitchCanvas) -> Void) -> Bool {
    canvas.begin(size: size, scale: scale)
    paint(canvas)
    canvas.end()
    return !(recorded && canvas.same(as: last))
  }

  private func room(_ buffer: inout MTLBuffer?, _ bytes: Int) -> MTLBuffer? {
    if let b = buffer, b.length >= bytes { return b }
    buffer = gpu.device.makeBuffer(length: max(1 << 16, bytes + bytes / 2), options: .storageModeShared)
    return buffer
  }

  @discardableResult
  func send(to target: MTLTexture, then: (MTLCommandBuffer) -> Void) -> Bool {
    free.wait()
    guard let commands = gpu.queue.makeCommandBuffer() else {
      free.signal()
      return false
    }
    commands.addCompletedHandler { [free] c in
      #if DEBUG
        BoardBench.shaded(c.gpuEndTime - c.gpuStartTime)
      #endif
      free.signal()
    }
    turn = (turn + 1) % rooms.count
    let stride = MemoryLayout<CanvasVertex>.stride
    let total = canvas.passes.reduce(0) { $0 + $1.vertices.count }
    guard let vertices = room(&rooms[turn].vertices, max(1, total) * stride),
      let stops = room(&rooms[turn].stops, max(1, canvas.stops.count) * 16)
    else {
      commands.commit()
      return false
    }
    canvas.stops.withUnsafeBytes { b in
      if let from = b.baseAddress { stops.contents().copyMemory(from: from, byteCount: b.count) }
    }
    // every layer's picture, then the board
    if board?.many.width != target.width || board?.many.height != target.height {
      board = sheet(target.width, target.height, picture: false)
    }
    var ready = board != nil
    for (i, pass) in canvas.passes.dropLast().enumerated() where ready { ready = fit(i, Int(pass.size.x), Int(pass.size.y)) }
    guard ready else {
      // a texture was refused: nothing of this frame is shown, and it is not taken as sent
      commands.commit()
      return false
    }
    var offset = 0
    for (i, pass) in canvas.passes.enumerated() {
      let main = i == canvas.passes.count - 1
      guard let into = main ? board : layers.indices.contains(i) ? layers[i] : nil else { break }
      pass.vertices.withUnsafeBytes { b in
        if let from = b.baseAddress { vertices.contents().advanced(by: offset).copyMemory(from: from, byteCount: b.count) }
      }
      encode(pass, on: into, to: into.picture ?? target, vertices, offset, stops, commands)
      offset += pass.vertices.count * stride
    }
    then(commands)
    commands.commit()
    swap(&canvas, &last)
    recorded = true
    return true
  }

  private func sheet(_ w: Int, _ h: Int, picture: Bool) -> Sheet? {
    guard let many = gpu.target(w, h, MetalGPU.format, samples: MetalGPU.samples, gpu.passing),
      let stencil = gpu.target(w, h, .stencil8, samples: MetalGPU.samples, gpu.passing)
    else { return nil }
    let read = picture ? gpu.target(w, h, MetalGPU.format, samples: 1, .private, read: true) : nil
    return picture && read == nil ? nil : Sheet(many: many, stencil: stencil, picture: read)
  }
  /// Room for layer `i`, at least `w` by `h`: a turning kubb's is a small corner of the board.
  /// False: there was no memory for it.
  private func fit(_ i: Int, _ w: Int, _ h: Int) -> Bool {
    let had = layers.indices.contains(i) ? layers[i].many : nil
    if let had, had.width >= w, had.height >= h { return true }
    func up(_ n: Int) -> Int { max(64, (n + 63) / 64 * 64) }
    guard let made = sheet(up(max(w, had?.width ?? 0)), up(max(h, had?.height ?? 0)), picture: true) else { return false }
    if had == nil { layers.append(made) } else { layers[i] = made }
    return true
  }

  private func encode(
    _ pass: MetalCanvas.Pass, on sheet: Sheet, to target: MTLTexture, _ vertices: MTLBuffer, _ offset: Int, _ stops: MTLBuffer, _ commands: MTLCommandBuffer
  ) {
    let d = MTLRenderPassDescriptor()
    guard let color = d.colorAttachments[0] else { return }
    (color.texture, color.resolveTexture) = (sheet.many, target)
    (color.loadAction, color.storeAction) = (.clear, .multisampleResolve)
    color.clearColor = MTLClearColorMake(0, 0, 0, 0)
    (d.stencilAttachment.texture, d.stencilAttachment.loadAction, d.stencilAttachment.storeAction) = (sheet.stencil, .clear, .dontCare)
    guard let e = commands.makeRenderCommandEncoder(descriptor: d) else { return }
    defer { e.endEncoding() }
    guard !pass.ops.isEmpty else { return }
    e.setVertexBuffer(vertices, offset: offset, index: 0)
    var frame = SIMD4(Float(pass.origin.x), Float(pass.origin.y), Float(sheet.many.width), Float(sheet.many.height))
    e.setVertexBytes(&frame, length: 16, index: 1)
    var pipeline: MTLRenderPipelineState?, stencil: MetalCanvas.Stencil?, scissor = SIMD4<Int32>(repeating: -1)
    var texture: ObjectIdentifier?
    for op in pass.ops {
      guard let p = gpu.pipeline(op.kind, op.blend, layer: op.layer >= 0) else { continue }
      if p !== pipeline {
        e.setRenderPipelineState(p)
        pipeline = p
      }
      if op.stencil != stencil, let s = gpu.stencil(op.stencil) {
        e.setDepthStencilState(s)
        e.setStencilReferenceValue(MetalGPU.reference(op.stencil))
        stencil = op.stencil
      }
      if op.scissor != scissor {
        scissor = op.scissor
        e.setScissorRect(MTLScissorRect(x: Int(scissor.x), y: Int(scissor.y), width: Int(scissor.z), height: Int(scissor.w)))
      }
      if op.layer >= 0 {
        e.setFragmentTexture(layers[op.layer].picture, index: 0)
        texture = nil
      } else if let id = op.texture, id != texture {
        e.setFragmentTexture(canvas.textures[id], index: 0)
        texture = id
      }
      if op.stops >= 0 { e.setFragmentBuffer(stops, offset: op.stops * 16, index: 0) }
      e.drawPrimitives(type: .triangle, vertexStart: op.first, vertexCount: op.count)
    }
  }

  /// What was just recorded, read back.
  func image() -> CGImage? {
    let w = Int(canvas.pixels.x), h = Int(canvas.pixels.y)
    guard w > 0, h > 0, let target = gpu.target(w, h, MetalGPU.format, samples: 1, .shared) else { return nil }
    var sent: MTLCommandBuffer?
    guard send(to: target, then: { sent = $0 }) else { return nil }
    sent?.waitUntilCompleted()
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    target.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
    return CGImage(
      width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space, bitmapInfo: info,
      provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
  }
}

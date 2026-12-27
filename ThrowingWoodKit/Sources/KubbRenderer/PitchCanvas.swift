import CoreGraphics
import Foundation

/// What the pitch is painted on. Two things are one: a Core Graphics context, which draws on
/// the CPU (the icons, a report's picture, the old renderer), and `MetalCanvas`, which draws
/// the same calls on the GPU. The painter makes one set of calls for both, so a scene cannot
/// look one way in the first and another way in the second because its drawing was written twice.
///
/// These are Core Graphics' own names and meanings, only the ones the painter uses, plus
/// gradients whose stops can be read (`PitchGradient`) and words (`picture`).
public protocol PitchCanvas: AnyObject {
  func saveGState()
  func restoreGState()
  func translateBy(x: CGFloat, y: CGFloat)
  func scaleBy(x: CGFloat, y: CGFloat)
  func rotate(by angle: CGFloat)
  var userSpaceToDeviceSpaceTransform: CGAffineTransform { get }

  func setFillColor(_ color: CGColor)
  func setStrokeColor(_ color: CGColor)
  func setAlpha(_ alpha: CGFloat)
  func setLineWidth(_ width: CGFloat)
  func setLineCap(_ cap: CGLineCap)
  func setLineJoin(_ join: CGLineJoin)
  func setLineDash(phase: CGFloat, lengths: [CGFloat])
  func setBlendMode(_ mode: CGBlendMode)
  func setShouldAntialias(_ on: Bool)
  var interpolationQuality: CGInterpolationQuality { get set }

  func beginPath()
  func move(to point: CGPoint)
  func addLine(to point: CGPoint)
  func addLines(between points: [CGPoint])
  func addRect(_ rect: CGRect)
  func addEllipse(in rect: CGRect)
  func addArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool)
  func addPath(_ path: CGPath)
  func closePath()
  func replacePathWithStrokedPath()

  func fillPath(using rule: CGPathFillRule)
  func strokePath()
  func drawPath(using mode: CGPathDrawingMode)
  func fill(_ rect: CGRect)
  func fill(_ rects: [CGRect])
  func fillEllipse(in rect: CGRect)
  func strokeEllipse(in rect: CGRect)
  func clip(using rule: CGPathFillRule)
  func clip(to rect: CGRect)

  func drawLinearGradient(_ gradient: PitchGradient, start: CGPoint, end: CGPoint, options: CGGradientDrawingOptions)
  func drawRadialGradient(
    _ gradient: PitchGradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint, endRadius: CGFloat,
    options: CGGradientDrawingOptions)
  func draw(_ image: CGImage, in rect: CGRect, byTiling: Bool)
  func beginTransparencyLayer(auxiliaryInfo: CFDictionary?)
  func beginTransparencyLayer(in rect: CGRect, auxiliaryInfo: CFDictionary?)
  func endTransparencyLayer()

  /// Something Core Graphics must draw (words, a soft shadow), inside `box`, in this canvas's
  /// own space. The same `key` always means the same picture: the GPU keeps it and stamps it.
  func picture(_ key: AnyHashable, in box: CGRect, _ draw: (CGContext) -> Void)
}

extension PitchCanvas {
  public func fillPath() { fillPath(using: .winding) }
  public func clip() { clip(using: .winding) }
  public func stroke(_ rect: CGRect) {
    beginPath()
    addRect(rect)
    strokePath()
  }
  public func draw(_ image: CGImage, in rect: CGRect) { draw(image, in: rect, byTiling: false) }

  /// `body` in `rect` of this canvas as if it were a canvas of its own, its corner at 0,0 and
  /// nothing outside it drawn: one lane of many (`PitchLane`).
  public func tile(_ rect: CGRect, _ body: () -> Void) {
    saveGState()
    clip(to: rect)
    translateBy(x: rect.minX, y: rect.minY)
    body()
    restoreGState()
  }
}

/// A gradient's colours and where each one is, in sRGB.
public final class PitchGradient {
  public let colors: [CGColor]
  public let locations: [CGFloat]
  /// `locations` nil: spread evenly.
  public init(_ colors: [CGColor], _ locations: [CGFloat]? = nil) {
    self.colors = colors
    self.locations = locations ?? colors.indices.map { CGFloat($0) / CGFloat(max(1, colors.count - 1)) }
  }
  private(set) lazy var cg: CGGradient? = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)
}

extension CGContext: PitchCanvas {
  public func drawLinearGradient(_ gradient: PitchGradient, start: CGPoint, end: CGPoint, options: CGGradientDrawingOptions) {
    guard let g = gradient.cg else { return }
    drawLinearGradient(g, start: start, end: end, options: options)
  }
  public func drawRadialGradient(
    _ gradient: PitchGradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint, endRadius: CGFloat,
    options: CGGradientDrawingOptions
  ) {
    guard let g = gradient.cg else { return }
    drawRadialGradient(
      g, startCenter: startCenter, startRadius: startRadius, endCenter: endCenter, endRadius: endRadius, options: options)
  }
  public func picture(_ key: AnyHashable, in box: CGRect, _ draw: (CGContext) -> Void) {
    saveGState()
    draw(self)
    restoreGState()
  }
}

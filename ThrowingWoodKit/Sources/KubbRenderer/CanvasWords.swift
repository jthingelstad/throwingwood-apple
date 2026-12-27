import CoreGraphics
import CoreText
import Foundation

/// Words on a canvas. Core Graphics draws them; the GPU keeps the picture and stamps it.
struct CanvasLine {
  let line: CTLine
  let width: CGFloat, ascent: CGFloat, descent: CGFloat, capHeight: CGFloat
  private let key: AnyHashable
  private struct Key: Hashable {
    var text: String, face: String
    var size: Double, fill: [CGFloat], edge: [CGFloat], edgeWidth: Double
  }
  private let size: CGFloat, fill: CGColor, edge: (color: CGColor, width: CGFloat)?

  /// `edge`: a line round the letters, under them, half of it outside.
  init(_ text: String, face: String = "LondrinaSolid-Black", size: CGFloat, _ fill: CGColor, edge: (color: CGColor, width: CGFloat)? = nil) {
    let font = CTFontCreateWithName(face as CFString, size, nil)
    line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
      NSAttributedString.Key(kCTFontAttributeName as String): font,
      NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
    ]))
    width = CTLineGetTypographicBounds(line, nil, nil, nil)
    (ascent, descent, capHeight) = (CTFontGetAscent(font), CTFontGetDescent(font), CTFontGetCapHeight(font))
    (self.size, self.fill, self.edge) = (size, fill, edge)
    key = Key(text: text, face: face, size: size, fill: fill.components ?? [], edge: edge?.color.components ?? [], edgeWidth: Double(edge?.width ?? 0))
  }

  /// With its baseline starting at `p`, y up.
  func draw(in canvas: PitchCanvas, at p: CGPoint) {
    let out = size * 0.2 + (edge?.width ?? 0)
    canvas.saveGState()
    canvas.translateBy(x: p.x, y: p.y)
    canvas.picture(key, in: CGRect(x: -out, y: -descent - out, width: width + 2 * out, height: ascent + descent + 2 * out)) { c in
      c.textMatrix = .identity
      c.setFillColor(fill)
      if let edge {
        c.setLineJoin(.round)
        c.setLineWidth(edge.width)
        c.setStrokeColor(edge.color)
        c.setTextDrawingMode(.stroke)
        c.textPosition = .zero
        CTLineDraw(line, c)
      }
      c.setTextDrawingMode(.fill)
      c.textPosition = .zero
      CTLineDraw(line, c)
    }
    canvas.restoreGState()
  }
}

#if canImport(UIKit)
  import UIKit

  extension PitchCanvas {
    public func fill(_ path: UIBezierPath, _ color: UIColor) {
      setFillColor(color.cgColor)
      addPath(path.cgPath)
      fillPath()
    }
    public func stroke(_ path: UIBezierPath, _ color: UIColor, _ width: CGFloat) {
      setStrokeColor(color.cgColor)
      setLineWidth(width)
      addPath(path.cgPath)
      strokePath()
    }
    /// `words` as UIKit lays them out, from the top left corner of `rect` and as wide.
    public func words(_ words: String, in rect: CGRect, _ attributes: [NSAttributedString.Key: Any]) {
      let text = NSAttributedString(string: words, attributes: attributes)
      let out: CGFloat = 6
      saveGState()
      translateBy(x: rect.minX, y: rect.minY)
      let box = CGRect(x: -out, y: -out, width: rect.width.rounded(.up) + 2 * out, height: rect.height.rounded(.up) + 2 * out)
      picture(text, in: box) { c in
        UIGraphicsPushContext(c)
        text.draw(in: CGRect(origin: .zero, size: rect.size))
        UIGraphicsPopContext()
      }
      restoreGState()
    }
    public func words(_ words: String, at p: CGPoint, _ attributes: [NSAttributedString.Key: Any]) {
      let size = (words as NSString).size(withAttributes: attributes)
      self.words(words, in: CGRect(x: p.x, y: p.y, width: size.width.rounded(.up) + 1, height: size.height.rounded(.up)), attributes)
    }
  }
#endif

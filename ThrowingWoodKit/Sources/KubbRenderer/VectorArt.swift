import CoreGraphics
import Foundation

/// One of the web's flat pictures (`Art/home/*.svg`), drawn at whatever size a screen asks
/// for. It reads what those files are written in and no more: groups with translate, rotate
/// and scale, paths of straight lines and curves, rectangles and ellipses, a fill (with
/// alpha, which the system's own SVG drawing paints solid) and a stroke. Anything else makes
/// the picture nil, so a new file that needs more fails its test instead of drawing wrong.
public final class VectorArt: @unchecked Sendable {  // never changed once read
  struct Shape {
    let path: CGPath
    let place: CGAffineTransform
    let fill: CGColor?
    let stroke: CGColor?
    let width: CGFloat
  }
  public let size: CGSize
  let shapes: [Shape]

  public init?(svg: Data) {
    let reader = Reader()
    let parser = XMLParser(data: svg)
    parser.delegate = reader
    guard parser.parse(), !reader.failed, let size = reader.size, !reader.shapes.isEmpty else { return nil }
    self.size = size
    shapes = reader.shapes
  }

  /// In a context whose y runs down, filling `size` (the picture's own proportions).
  public func draw(in cg: CGContext, size to: CGSize) {
    cg.saveGState()
    cg.clip(to: CGRect(origin: .zero, size: to))
    cg.scaleBy(x: to.width / size.width, y: to.height / size.height)
    cg.setLineCap(.round)
    cg.setLineJoin(.round)
    for shape in shapes {
      cg.saveGState()
      cg.concatenate(shape.place)
      if let fill = shape.fill {
        cg.setFillColor(fill)
        cg.addPath(shape.path)
        cg.fillPath()
      }
      if let stroke = shape.stroke, shape.width > 0 {
        cg.setStrokeColor(stroke)
        cg.setLineWidth(shape.width)
        cg.addPath(shape.path)
        cg.strokePath()
      }
      cg.restoreGState()
    }
    cg.restoreGState()
  }

  /// The picture `pixels` wide.
  public func image(pixels: Int) -> CGImage? {
    let wide = max(1, pixels), high = max(1, Int((CGFloat(wide) * size.height / size.width).rounded()))
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let cg = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    cg.translateBy(x: 0, y: CGFloat(high))
    cg.scaleBy(x: 1, y: -1)
    draw(in: cg, size: CGSize(width: wide, height: high))
    return cg.makeImage()
  }

  /// "#rrggbb" or "#rrggbbaa".
  static func color(_ hex: String) -> CGColor? {
    guard hex.first == "#", hex.count == 7 || hex.count == 9, let v = UInt32(hex.dropFirst(), radix: 16) else { return nil }
    let rgba = hex.count == 7 ? v << 8 | 0xFF : v
    func part(_ shift: UInt32) -> CGFloat { CGFloat(rgba >> shift & 0xFF) / 255 }
    return CGColor(srgbRed: part(24), green: part(16), blue: part(8), alpha: part(0))
  }

  /// An outline as an SVG path writes it.
  static func path(_ d: String) -> CGPath? { Reader.path(d) }

  private final class Reader: NSObject, XMLParserDelegate {
    struct Style {
      var place = CGAffineTransform.identity
      var fill: CGColor? = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
      var stroke: CGColor?
      var width: CGFloat = 1
    }
    var size: CGSize?
    var shapes: [Shape] = []
    var failed = false
    private var styles = [Style()]

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes a: [String: String]) {
      var style = styles.last ?? Style()
      func number(_ key: String) -> CGFloat { a[key].flatMap(Double.init).map { CGFloat($0) } ?? 0 }
      func paint(_ value: String) -> CGColor? {
        if value == "none" { return nil }
        let color = VectorArt.color(value)
        if color == nil { failed = true }
        return color
      }
      for (key, value) in a {
        switch key {
        case "fill": style.fill = paint(value)
        case "stroke": style.stroke = paint(value)
        case "stroke-width": style.width = number(key)
        case "stroke-linecap", "stroke-linejoin": if value != "round" { failed = true }
        case "transform":
          if let t = Self.transform(value) { style.place = t.concatenating(style.place) } else { failed = true }
        case "xmlns", "viewBox", "d", "x", "y", "width", "height", "cx", "cy", "rx", "ry": break
        default: failed = true
        }
      }
      styles.append(style)
      let path: CGPath
      switch name {
      case "svg":
        let box = (a["viewBox"] ?? "").split(separator: " ").compactMap { Double($0) }
        guard box.count == 4, box[0] == 0, box[1] == 0 else { return failed = true }
        return size = CGSize(width: box[2], height: box[3])
      case "g": return
      case "rect":
        let rect = CGRect(x: number("x"), y: number("y"), width: number("width"), height: number("height"))
        // a round corner is at most half the side, and one radius stands for both
        let rx = min(a["rx"] == nil ? number("ry") : number("rx"), rect.width / 2)
        let ry = min(a["ry"] == nil ? number("rx") : number("ry"), rect.height / 2)
        path = CGPath(roundedRect: rect, cornerWidth: rx, cornerHeight: ry, transform: nil)
      case "ellipse":
        path = CGPath(ellipseIn: CGRect(x: number("cx") - number("rx"), y: number("cy") - number("ry"),
                                        width: 2 * number("rx"), height: 2 * number("ry")), transform: nil)
      case "path":
        guard let d = a["d"], let read = Self.path(d) else { return failed = true }
        path = read
      default: return failed = true
      }
      shapes.append(Shape(path: path, place: style.place, fill: style.fill, stroke: style.stroke, width: style.width))
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
      styles.removeLast()
    }

    static func numbers(_ text: Substring) -> [CGFloat]? {
      let scan = Scanner(string: String(text))
      scan.charactersToBeSkipped = CharacterSet(charactersIn: " ,\n\t\r")
      var found: [CGFloat] = []
      while !scan.isAtEnd {
        guard let value = scan.scanDouble() else { return nil }
        found.append(value)
      }
      return found
    }

    /// Several apply from the last to the first, as SVG's do.
    static func transform(_ text: String) -> CGAffineTransform? {
      var all = CGAffineTransform.identity
      for part in text.split(separator: ")") {
        let bits = part.split(separator: "(")
        guard bits.count == 2, let n = numbers(bits[1]) else { return nil }
        let next: CGAffineTransform
        switch (bits[0].trimmingCharacters(in: .whitespaces), n.count) {
        case ("translate", 2): next = .init(translationX: n[0], y: n[1])
        case ("rotate", 1): next = .init(rotationAngle: n[0] * .pi / 180)
        case ("scale", 1): next = .init(scaleX: n[0], y: n[0])
        case ("scale", 2): next = .init(scaleX: n[0], y: n[1])
        default: return nil
        }
        all = next.concatenating(all)
      }
      return all
    }

    static func path(_ d: String) -> CGPath? {
      let path = CGMutablePath()
      var rest = Substring(d)
      while let command = rest.first {
        rest = rest.dropFirst()
        let end = rest.firstIndex { $0.isLetter } ?? rest.endIndex
        guard let n = numbers(rest[..<end]) else { return nil }
        rest = rest[end...]
        let step = ["M": 2, "L": 2, "H": 1, "V": 1, "h": 1, "v": 1, "Q": 4, "C": 6, "Z": 0][command]
        guard let step, step == 0 ? n.isEmpty : !n.isEmpty && n.count % step == 0, command == "M" || !path.isEmpty else { return nil }
        if command == "Z" { path.closeSubpath(); continue }
        for i in stride(from: 0, to: n.count, by: step) {
          let at = path.isEmpty ? .zero : path.currentPoint
          func point(_ k: Int) -> CGPoint { CGPoint(x: n[i + k], y: n[i + k + 1]) }
          switch command {
          case "M" where i == 0: path.move(to: point(0))
          case "M", "L": path.addLine(to: point(0))
          case "H": path.addLine(to: CGPoint(x: n[i], y: at.y))
          case "V": path.addLine(to: CGPoint(x: at.x, y: n[i]))
          case "h": path.addLine(to: CGPoint(x: at.x + n[i], y: at.y))
          case "v": path.addLine(to: CGPoint(x: at.x, y: at.y + n[i]))
          case "Q": path.addQuadCurve(to: point(2), control: point(0))
          default: path.addCurve(to: point(4), control1: point(0), control2: point(2))
          }
        }
      }
      return path.isEmpty ? nil : path
    }
  }
}

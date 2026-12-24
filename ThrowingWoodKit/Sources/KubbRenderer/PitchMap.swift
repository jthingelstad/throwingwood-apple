import CoreGraphics
import simd

extension PitchScene {
  public var scenery: PitchScene {
    var background = self
    background.arc = nil
    background.marker = nil
    background.thrower = nil
    return background
  }

  /// This scene's pieces and pitch dressed for scene `id`: its ground and set where it
  /// decides them (a tile or the pitch behind an options card shows the scene as a match
  /// in it would be: Beach on sand, Minnesota on snow with its set). A surface the scene
  /// allows is kept (Black & White on any).
  public func dressed(_ id: String?, surface: Surface? = nil) -> PitchScene {
    var s = self
    let e = SceneID.entry(id)
    s.surface = e.resolve(surface ?? self.surface)
    s.set = e.resolve(set: set)
    if terrain?.scene != id { s.terrain = nil }
    s.look = id
    return s
  }

  /// A scene tile's postcard of the pitch (the web's SYSTEM.md "Scene tiles"): a low
  /// camera from behind the near baseline, the eye at (0.6, -5.2, 1.5) m looking at (0, 9,
  /// 0.9) m, focal length 330 in the 400 by 240 frame, so the scene's sky and scenery show.
  public static let postcard: Camera = {
    let eye = V3(0.6, -5.2, 1.5), at = V3(0, 9, 0.9)
    let f = simd_normalize(at - eye)
    let r = simd_normalize(cross(f, V3(0, 0, 1)))
    let u = cross(r, f)
    return Camera(
      px: eye.x, py: eye.y, pz: eye.z, fx: f.x, fy: f.y, fz: f.z, rx: r.x, ry: r.y, rz: r.z, ux: u.x, uy: u.y,
      uz: u.z, f: 330, cx: 200, cy: 120, lx: at.x, ly: at.y, lz: at.z)
  }()

  /// The minimap's plate: the same as a tray plate's (the 1.0 design, "Minimap: one
  /// home"): a 3 pt ink line, radius 6 and a 3 pt hard shadow.
  public static let mapLine: CGFloat = 3, mapRadius: CGFloat = 6, mapShadow: CGFloat = 3

  /// From the same thrower-frame poses as the pitch, with the far baseline at the top.
  /// `look`: the scene the map is skinned for (the web's skin hud.mapGround). Teams are
  /// told apart by shape as well as colour (the 1.0 design): Team A circles, Team B
  /// squares, the king a triangle. `rect` is the plate, its shadow outside it.
  public func drawMap(in ctx: CGContext, rect: CGRect, look: String? = nil) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    let m = MapPaint.of(speedLane == nil ? forge == nil ? SceneID.shown(look ?? self.look) : "forge" : "speedway", surface)
    let ink = m.ink, white = m.line
    let r = Self.mapRadius
    ctx.setFillColor(color(m.drop.rgb, m.drop.a))
    ctx.addPath(CGPath(roundedRect: rect.offsetBy(dx: Self.mapShadow, dy: Self.mapShadow), cornerWidth: r, cornerHeight: r, transform: nil))
    ctx.fillPath()
    let inner = rect.insetBy(dx: Self.mapLine / 2, dy: Self.mapLine / 2)
    ctx.setFillColor(color(m.paper))
    ctx.addPath(CGPath(roundedRect: inner, cornerWidth: r - Self.mapLine / 2, cornerHeight: r - Self.mapLine / 2, transform: nil))
    ctx.fillPath()
    ctx.setStrokeColor(color(ink))
    ctx.setLineWidth(Self.mapLine)
    ctx.addPath(CGPath(roundedRect: inner, cornerWidth: r - Self.mapLine / 2, cornerHeight: r - Self.mapLine / 2, transform: nil))
    ctx.strokePath()
    let s = min((rect.width - 10) / 5, (rect.height - 10) / 8)
    let field = CGRect(x: rect.midX - 2.5 * s, y: rect.midY - 4 * s, width: 5 * s, height: 8 * s)
    ctx.setFillColor(color(m.ground))
    ctx.fill(field)
    ctx.setLineWidth(1)
    ctx.stroke(field)
    func point(_ x: Double, _ y: Double) -> CGPoint {
      CGPoint(x: field.midX + x * s, y: field.maxY - y * s)
    }
    for box in terrain?.obstacles ?? [] {
      let p = fixtureCenter(box)
      // The plate crops at the sidelines. The Court boards are outside it.
      let corner = point(p.x - box.hx, p.y + box.hy)
      let footprint = CGRect(origin: corner, size: CGSize(width: box.hx * 2 * s, height: box.hy * 2 * s))
      ctx.setFillColor(color(0x793d33))
      if footprint.intersects(field) { ctx.fill(field.intersection(footprint)) }
    }
    func segment(_ a: CGPoint, _ b: CGPoint, _ rgb: Int) {
      ctx.setStrokeColor(color(rgb))
      ctx.beginPath()
      ctx.move(to: a)
      ctx.addLine(to: b)
      ctx.strokePath()
    }
    ctx.setLineDash(phase: 0, lengths: [3, 2])
    segment(point(-2.5, 4), point(2.5, 4), white)
    if let y = advantageY { segment(point(-2.5, y), point(2.5, y), ink) }
    // the Kid line: dots (a Kid match), told apart from the advantage line's dashes
    if let y = shownKidY {
      ctx.setLineDash(phase: 0, lengths: [1, 2])
      segment(point(-2.5, y), point(2.5, y), ink)
    }
    ctx.setLineDash(phase: 0, lengths: [])
    if let t = thrower, let m = marker, m.shown != false {
      segment(point(t.x, t.y), point(m.x, m.y), white)
    }
    for piece in items where piece.kind != "stake" {
      let p = point(piece.x, piece.y)
      guard rect.contains(p) else { continue }
      let shape = Self.mapShape(piece)
      if shape == .baton {
        // a baton lying on the pitch: a short ink bar, as the web's minimap draws it
        ctx.setFillColor(color(ink))
        ctx.fill(CGRect(x: p.x - 2.6, y: p.y - 0.7, width: 5.2, height: 1.4))
        continue
      }
      let paint = shape == .square ? m.teamB : (shape == .circle ? m.teamA : m.king)
      let path = CGMutablePath()
      switch shape {
      case .baton: break
      case .circle: path.addEllipse(in: CGRect(x: p.x - 2.6, y: p.y - 2.6, width: 5.2, height: 5.2))
      case .square: path.addRect(CGRect(x: p.x - 2.2, y: p.y - 2.2, width: 4.4, height: 4.4))
      case .crown:
        // a square with a crown's three points on top
        path.addLines(between: [
          CGPoint(x: p.x - 2.6, y: p.y + 2.6), CGPoint(x: p.x - 2.6, y: p.y - 3.4), CGPoint(x: p.x - 1.3, y: p.y - 1.6),
          CGPoint(x: p.x, y: p.y - 3.6), CGPoint(x: p.x + 1.3, y: p.y - 1.6), CGPoint(x: p.x + 2.6, y: p.y - 3.4),
          CGPoint(x: p.x + 2.6, y: p.y + 2.6),
        ])
        path.closeSubpath()
      }
      ctx.setFillColor(color(paint))
      ctx.addPath(path)
      ctx.fillPath()
      ctx.setStrokeColor(color(ink))
      ctx.addPath(path)
      ctx.strokePath()
    }
    marks?.map(in: ctx, items: items, turned: neighboursTurned, scale: s, point: point)
    if let m = marker, m.shown != false {
      let p = point(m.x, m.y)
      if landing == true {
        // a drill's landing spot in its own warm colour (PitchRenderer.landingSpot)
        ctx.setFillColor(color(Painter.land))
        ctx.fillEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
      }
      ctx.setStrokeColor(color(ink))
      ctx.strokeEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
    }
  }
}

extension PitchScene {
  /// A piece's mark on the minimap: Team A a circle, Team B a square (the 1.0 design's
  /// "Teams"), the king alone a square with a crown (the web's), anything else (a baton
  /// left lying, which has no team) a short bar.
  public enum MapShape: Sendable { case circle, square, crown, baton }
  public static func mapShape(_ p: Piece) -> MapShape {
    if p.kind == "king" { return .crown }
    return p.team == "A" ? .circle : (p.team == "B" ? .square : .baton)
  }


}

/// The minimap's colours in a scene (palette.js NIGHT.skin and NEON.skin
/// hud.mapGround, and the pieces in their scene's light).
struct MapPaint {
  let ink, paper, ground, line, teamA, teamB, king: Int
  let drop: (rgb: Int, a: Double)
  static func of(_ look: String, _ surface: Surface) -> MapPaint {
    switch look {
    case "forge":
      // (the web's forge.js SKIN: the little map takes the floor's colours)
      return MapPaint(ink: ModePaint.line, paper: ModePaint.dark, ground: Forge.paint("pitch"),
                      line: Forge.paint("line"), teamA: ModePaint.amber, teamB: ModePaint.violet, king: ModePaint.red,
                      drop: (ModePaint.dark, 0.45))
    case "night":
      let g: (Int, Int) =
        switch surface {
        case .grass, .grid, .foam: (0x284a3b, 0xe6f8ff)
        case .sand, .regolith: (0x6e6452, 0xfff3dc)
        case .snow: (0x9fb4d3, 0x1f5fd0)
        }
      return MapPaint(
        ink: 0xdbe9ff, paper: 0x0d1424, ground: g.0, line: g.1, teamA: 0xf2b705, teamB: 0xb07ad0,
        king: 0xf4cf6a, drop: (0x000000, 0.55))
    case "neon":
      let g: (Int, Int) =
        switch surface {
        case .grass, .grid, .foam: (0x0a2a33, 0xc8fdff)
        case .sand, .regolith: (0x30200a, 0xfff0c8)
        case .snow: (0x1c2a48, 0xffffff)
        }
      return MapPaint(
        ink: 0x5ff0ff, paper: 0x02050a, ground: g.0, line: g.1, teamA: 0xffc94a, teamB: 0xcf8bff,
        king: 0xff5c9d, drop: (0x2be4ff, 0.35))
    case "bw":
      // the Playdate's map: 1-bit, Team A white circles, Team B black squares
      return MapPaint(
        ink: 0x000000, paper: 0xffffff, ground: 0xffffff, line: 0x000000, teamA: 0xffffff, teamB: 0x000000,
        king: 0x000000, drop: (0x000000, 1))
    case _ where Daylit.looks.contains(look):
      let g = Daylit.ground(look, surface)
      return MapPaint(
        ink: dayInk, paper: dayPaper, ground: g.pitch, line: g.line, teamA: 0xf2b705, teamB: 0x8e44ad, king: dayInk,
        drop: (dayInk, 1))
    default:
      let ground: Int = switch surface {
      case .foam, .regolith: GroundColors(surface).pitch
      case .grass: 0x6bb146
      case .sand: 0xe8cf98
      case .grid, .snow: 0xd3dfec
      }
      return MapPaint(
        ink: dayInk, paper: dayPaper, ground: ground,
        line: dayWhite, teamA: 0xf2b705, teamB: 0x8e44ad, king: dayInk,
        drop: (dayInk, 1))
    }
  }
}
private let dayInk = ink, dayPaper = paper, dayWhite = white

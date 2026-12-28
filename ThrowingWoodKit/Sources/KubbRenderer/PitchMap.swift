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

  /// The ground a pitch's lobby stands over: the place of the game it plays now (`variant`,
  /// nil for Kubb in its scene `look`), never the one the last game there was played in.
  public func lobby(_ variant: String?, look: String) -> PitchScene {
    var s = variant == nil ? scenery.dressed(look) : scenery
    s.park = variant == "baseball" ? ParkBoard() : nil
    s.forge = variant == "power" ? Furnace(nil) : nil
    s.speedLane = variant == "speed" ? "A" : nil
    (s.cheered, s.speedBoard, s.sidePitches, s.speedField) = (nil, nil, nil, nil)
    (s.blasts, s.marks, s.flight) = (nil, nil, nil)
    return s
  }

  /// The pitch with nothing on it but its stakes: a scene's picture. Nothing of the live
  /// view's framing goes with it (a wide screen's room beside the rail is in that screen's
  /// points, and threw the pitch out of a small picture), nor whose end it is: a scene's
  /// picture is always the same one.
  public var bare: PitchScene {
    var s = scenery
    s.items = items.filter { $0.kind == "stake" }
    s.railRoom = nil
    (s.focusX, s.farFrameY, s.throwerRaiseBounds) = (nil, nil, nil)
    (s.stillZoom, s.heldRaise, s.stillLowest, s.stillPad, s.stillPoints, s.stillFloor) = (nil, nil, nil, nil, nil, nil)
    (s.wideView, s.frameSide) = (nil, nil)
    return s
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
  /// home"): a 3 pt ink line, radius 6 and a 3 pt hard shadow. `mapPad` of the pitch's
  /// width is rough ground round it.
  public static let mapLine: CGFloat = 3, mapRadius: CGFloat = 6, mapShadow: CGFloat = 3
  static let mapPad: CGFloat = 0.06

  /// The pitch's box in `rect` and its points a metre (minimap.js `minimapGeometry`): the
  /// plate hangs from the top of `rect` and is only as tall as the pitch.
  static func mapField(_ rect: CGRect) -> (field: CGRect, s: CGFloat) {
    let around = 2 * mapLine + mapShadow
    let s = min((rect.width - around) / (5 * (1 + 2 * mapPad)), (rect.height - around) / (8 + 10 * mapPad))
    return (CGRect(x: rect.minX + (rect.width - mapShadow - 5 * s) / 2, y: rect.minY + mapLine + 5 * s * mapPad,
                   width: 5 * s, height: 8 * s), s)
  }

  /// From the same thrower-frame poses as the pitch, with the far baseline at the top: the
  /// web's minimap.js, part for part. `look`: the scene the map is skinned for. Teams are
  /// told apart by shape as well as colour (the 1.0 design): Team A circles, Team B
  /// squares, the king a larger square with a crown.
  public func drawMap(in ctx: PitchCanvas, rect: CGRect, look: String? = nil) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    let m = MapPaint.of(speedLane == nil ? forge == nil ? SceneID.shown(look ?? self.look) : "forge" : "speedway", surface)
    let ink = color(m.ink), line = Self.mapLine
    let (field, s) = Self.mapField(rect), pad = 5 * s * Self.mapPad, lw = max(1, s * 0.12)
    ctx.setLineJoin(.round)
    ctx.setLineCap(.round)
    func round(_ r: CGRect, _ radius: CGFloat) -> CGPath {
      CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }
    let plate = field.insetBy(dx: -(pad + line), dy: -(pad + line)), inside = plate.insetBy(dx: line, dy: line)
    ctx.setFillColor(color(m.drop.rgb, m.drop.a))
    ctx.addPath(round(plate.offsetBy(dx: Self.mapShadow, dy: Self.mapShadow), Self.mapRadius))
    ctx.fillPath()
    ctx.setFillColor(ink)
    ctx.addPath(round(plate, Self.mapRadius))
    ctx.fillPath()
    ctx.setFillColor(color(m.rough))
    ctx.addPath(round(inside, max(1, Self.mapRadius - line)))
    ctx.fillPath()
    ctx.setFillColor(color(m.ground))
    ctx.fill(field)
    if let half = m.otherHalf {
      // the Court's blue half: Team B's end, whichever way round the map is
      ctx.setFillColor(color(half))
      ctx.fill(CGRect(x: field.minX, y: neighboursTurned ? field.midY : field.minY, width: field.width, height: field.height / 2))
    }
    func point(_ x: Double, _ y: Double) -> CGPoint {
      CGPoint(x: field.minX + (x + 2.5) * s, y: field.minY + (8 - y) * s)
    }
    ctx.saveGState()
    ctx.clip(to: field)
    for box in terrain?.obstacles ?? [] {
      // The plate crops at the sidelines. The Court boards are outside it.
      let c = point(fixtureCenter(box).x, fixtureCenter(box).y), hw = max(0.5, box.hx * s), hh = max(0.5, box.hy * s)
      ctx.setFillColor(color(m.fixture))
      ctx.fill(CGRect(x: c.x - hw, y: c.y - hh, width: 2 * hw, height: 2 * hh))
    }
    ctx.restoreGState()
    func across(_ y: Double, dash: [CGFloat]) {
      ctx.setLineDash(phase: 0, lengths: dash)
      ctx.move(to: point(-2.5, y))
      ctx.addLine(to: point(2.5, y))
      ctx.strokePath()
    }
    ctx.setStrokeColor(color(m.line))
    ctx.setLineWidth(lw)
    ctx.stroke(field)
    across(4, dash: m.otherHalf == nil ? [s * 0.24, s * 0.16] : [])
    if let advantageY { across(advantageY, dash: [s * 0.1, s * 0.1]) }
    ctx.setLineDash(phase: 0, lengths: [])
    // the Kid line (a Kid match): dots and a cone at each end, as on the pitch
    if let y = shownKidY, y != advantageY {
      ctx.setFillColor(color(m.line))
      let r = max(0.8, s * 0.045), c = max(3, s * 0.22)
      for i in 0...9 {
        let p = point(-2.5 + 5 * Double(i) / 9, y)
        ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
      }
      for x in [field.minX - 1, field.maxX + 1] {
        let ky = point(0, y).y
        ctx.addLines(between: [CGPoint(x: x - c * 0.5, y: ky + c * 0.5), CGPoint(x: x, y: ky - c * 0.7), CGPoint(x: x + c * 0.5, y: ky + c * 0.5)])
        ctx.closePath()
        ctx.setFillColor(color(m.mono ? 0xffffff : 0xff7a1f))
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(max(1, lw * 0.6))
        ctx.drawPath(using: .fillStroke)
      }
    }
    let aimed = marker?.shown != false ? marker : nil
    if let aimed {
      // a drill's landing spot in its own warm colour (PitchRenderer.landingSpot)
      let p = point(aimed.x, aimed.y), r = max(3, (aimed.r ?? 0) * s)
      ctx.setFillColor(landing == true ? color(Painter.land) : color(0xfff6c8, 0.35))
      ctx.setStrokeColor(ink)
      ctx.setLineWidth(lw)
      ctx.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
      ctx.drawPath(using: .fillStroke)
    }
    marks?.map(in: ctx, items: items, turned: neighboursTurned, scale: s, point: point)
    // standing pieces solid, fallen ones hollow, a lying baton a short stroke
    for piece in items where piece.kind != "stake" {
      let p = point(min(2.6, max(-2.6, piece.x)), min(7.85, max(0.15, piece.y))), shape = Self.mapShape(piece)
      if shape == .baton {
        ctx.setFillColor(ink)
        ctx.fill(CGRect(x: p.x - s * 0.15, y: p.y - s * 0.04, width: s * 0.3, height: max(1, s * 0.08)))
        continue
      }
      let king = shape == .crown, r = max(king ? 3 : 2.2, s * (king ? 0.17 : 0.12))
      let paint = king ? m.king : piece.sent?.colour ?? (shape == .circle ? m.teamA : m.teamB)
      ctx.setLineWidth(max(1, min(lw, r * 0.4)))
      ctx.setStrokeColor(ink)
      if piece.toppled == true {
        ctx.setFillColor(color(0x16130f, 0.25))
        ctx.addRect(CGRect(x: p.x - r * 1.4, y: p.y - r * 0.7, width: r * 2.8, height: r * 1.4))
        ctx.drawPath(using: .fillStroke)
        continue
      }
      ctx.setFillColor(color(paint))
      if shape == .circle {
        // as large as Team B's square reads
        ctx.addEllipse(in: CGRect(x: p.x - r * 1.12, y: p.y - r * 1.12, width: r * 2.24, height: r * 2.24))
      } else {
        ctx.addRect(CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
      }
      ctx.drawPath(using: .fillStroke)
      if king {
        ctx.setFillColor(ink)
        ctx.addLines(between: [
          CGPoint(x: p.x - r, y: p.y - r), CGPoint(x: p.x - r, y: p.y - r * 1.9), CGPoint(x: p.x - r * 0.5, y: p.y - r * 1.35),
          CGPoint(x: p.x, y: p.y - r * 1.9), CGPoint(x: p.x + r * 0.5, y: p.y - r * 1.35),
          CGPoint(x: p.x + r, y: p.y - r * 1.9), CGPoint(x: p.x + r, y: p.y - r),
        ])
        ctx.closePath()
        ctx.fillPath()
      }
    }
    // the aim's line, pale on ink inside the plate, and the thrower's arrow head
    if let t = thrower {
      let from = point(t.x, t.y)
      if let marker {
        ctx.saveGState()
        ctx.clip(to: inside)
        for (paint, width) in [(ink, lw * 2.4), (color(m.mono ? 0xffffff : 0xfff6c8), lw)] {
          ctx.setStrokeColor(paint)
          ctx.setLineWidth(width)
          ctx.move(to: from)
          ctx.addLine(to: point(marker.x, marker.y))
          ctx.strokePath()
        }
        ctx.restoreGState()
      }
      let a = s * 0.22, y = min(from.y, inside.maxY - a * 1.6)
      ctx.setFillColor(color(0xffffff))
      ctx.setStrokeColor(ink)
      ctx.setLineWidth(lw)
      ctx.addLines(between: [CGPoint(x: from.x, y: y - a), CGPoint(x: from.x + a, y: y + a * 0.9), CGPoint(x: from.x - a, y: y + a * 0.9)])
      ctx.closePath()
      ctx.drawPath(using: .fillStroke)
    }
    // the wind: an arrow across the middle, longer as it blows harder (its speed is the
    // caption's words), turned with the pieces when the thrower faces us
    if let wind = weatherWind, simd_length(wind) > 0.01 {
      let speed = simd_length(wind), ux = CGFloat(wind.x / speed), uy = CGFloat(-wind.y / speed)
      let long = min(field.width * 0.9, field.width * (0.3 + 0.1 * CGFloat(speed)))
      let head = CGPoint(x: field.midX + ux * long / 2, y: field.midY + uy * long / 2)
      let tail = CGPoint(x: field.midX - ux * long / 2, y: field.midY - uy * long / 2)
      let hw = s * 0.22, hl = s * 0.38
      // pale in a dark scene, whose ink is pale too
      let pale = m.mono || m.ink == dayInk ? color(0xffffff) : ink
      for (paint, width) in [(ink, lw * 2.6), (pale, lw * 1.2)] {
        ctx.setStrokeColor(paint)
        ctx.setLineWidth(width)
        ctx.move(to: tail)
        ctx.addLine(to: CGPoint(x: head.x - ux * hl * 0.6, y: head.y - uy * hl * 0.6))
        ctx.strokePath()
      }
      ctx.setFillColor(pale)
      ctx.setStrokeColor(ink)
      ctx.setLineWidth(lw)
      ctx.addLines(between: [
        CGPoint(x: head.x + ux * hl * 0.3, y: head.y + uy * hl * 0.3),
        CGPoint(x: head.x - ux * hl - uy * hw, y: head.y - uy * hl + ux * hw),
        CGPoint(x: head.x - ux * hl + uy * hw, y: head.y - uy * hl - ux * hw),
      ])
      ctx.closePath()
      ctx.drawPath(using: .fillStroke)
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
  /// `rough`: the ground round the pitch, inside the plate's line; `king` the king's face.
  let ink, rough, ground, line, teamA, teamB, king: Int
  let drop: (rgb: Int, a: Double)
  var mono = false
  /// The Court's far half, and what stands on the pitch (Mars's rocks).
  var otherHalf: Int? = nil
  var fixture = 0x654337
  static func of(_ look: String, _ surface: Surface) -> MapPaint {
    func day(_ g: GroundColors) -> MapPaint {
      MapPaint(ink: dayInk, rough: g.rough, ground: g.pitch, line: g.line, teamA: 0xf2b705, teamB: 0x8e44ad, king: dayPaper, drop: (dayInk, 1))
    }
    switch look {
    case "forge":
      // the page's controls keep the day's ink; the little map takes the floor's colours
      return MapPaint(ink: dayInk, rough: Forge.paint("rough"), ground: Forge.paint("pitch"), line: Forge.paint("line"),
                      teamA: 0xf2b705, teamB: 0x8e44ad, king: dayPaper, drop: (dayInk, 1))
    case "night":
      guard let g = MapGrounds.web?.night.on(surface) else { return day(GroundColors(surface)) }
      return MapPaint(ink: 0xdbe9ff, rough: g.rough.rgb, ground: g.pitch.rgb, line: g.line.rgb, teamA: 0xf2b705, teamB: 0x6c3483,
                      king: 0x0d1424, drop: (0xdbe9ff, 1))
    case "neon":
      guard let g = MapGrounds.web?.neon.on(surface) else { return day(GroundColors(surface)) }
      return MapPaint(ink: 0xc8fdff, rough: g.rough.rgb, ground: g.pitch.rgb, line: g.line.rgb, teamA: 0xf2b705, teamB: 0x6c3483,
                      king: 0x02050a, drop: (0xc8fdff, 1))
    case "bw":
      // 1-bit: Team A white circles, Team B black squares
      return MapPaint(ink: 0x000000, rough: 0xffffff, ground: 0xffffff, line: 0x000000, teamA: 0xffffff, teamB: 0x000000,
                      king: 0xffffff, drop: (0x000000, 1), mono: true)
    case _ where Daylit.looks.contains(look): return day(Daylit.ground(look, surface))
    default:
      var m = day(GroundColors(surface))
      if surface == .foam { (m.otherHalf, m.fixture) = (Court.blue, 0x718484) }
      return m
    }
  }
}
private let dayInk = ink, dayPaper = paper

/// The map's ground in Camping and Techno, the web's (Places.json, "maps").
struct MapGrounds: Decodable {
  struct Ground: Decodable { let rough, pitch, line: Places.Hex }
  struct Look: Decodable {
    let grass, sand, snow: Ground
    func on(_ surface: Surface) -> Ground {
      switch surface {
      case .grass, .grid, .foam, .regolith: grass
      case .sand: sand
      case .snow: snow
      }
    }
  }
  let night, neon: Look
  /// Read once. Without it those maps have the day's ground.
  static let web: MapGrounds? = try? Places.read("maps")
}

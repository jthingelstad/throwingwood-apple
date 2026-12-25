import KubbPitch
import CoreGraphics
import simd

/// One of the engine's scenes (core/scenes, engine 0.14): what it is called, the
/// surfaces and kubb sets it allows (the default first) and what a renderer reads from
/// it. The engine decides a match's surface and set through it; the app draws them.
public struct SceneEntry: Equatable, Sendable {
  public let id: String
  fileprivate let title: String
  public var name: String { ScreenWords.shared.label(title) }
  /// The scene's row in the picker (core/scenes `group`, engine 2.1): "everyday",
  /// "demanding" or "unreal", from easy to hard.
  public let group: String
  public let surfaces: [Surface]
  public let sets: [String]
  /// A night sky: light drawn on dark.
  public let dark: Bool
  /// A ground impact rings (the session's `timeline.impacts`, `setImpacts`).
  public let ring: Bool
  /// Black and white only, the Playdate's own look.
  public let mono: Bool
  public var surface: Surface { surfaces[0] }
  public var set: String { sets[0] }
  /// The surface a match in this scene plays on: `s` if the scene allows it, else its
  /// own (core/scenes' resolve).
  public func resolve(_ s: Surface?) -> Surface { s.flatMap { surfaces.contains($0) ? $0 : nil } ?? surface }
  public func resolve(set s: String?) -> String { s.flatMap { sets.contains($0) ? $0 : nil } ?? set }
}

/// A match's scene (engine 0.9's `scene`): the whole look of a pitch, its world,
/// the skin on its controls and its effects. A look only: it never changes a
/// throw or a hash; since engine 0.14 the scene decides the surface and the set, in
/// the engine. The web's src/render/scenes.js is the reference for the look.
public enum SceneID {
  /// The engine's catalogue (core/scenes `list`, the session's `scenes()`), in the
  /// order a card offers it. `SceneTests.theCatalogueIsTheEnginesOwn` holds this copy to
  /// the vendored engine's, so the renderer can read it without a Lua call. The stored
  /// ids of three are older than their names: `day` is Park, `night` Camping, `neon`
  /// Techno (the owner, 2026-11-22).
  public static let catalogue: [SceneEntry] = [
    SceneEntry(id: "day", title: "Park", group: "everyday", surfaces: [.grass], sets: ["classic"], dark: false, ring: false, mono: false),
    SceneEntry(id: "beach", title: "Beach", group: "everyday", surfaces: [.sand], sets: ["classic"], dark: false, ring: false, mono: false),
    SceneEntry(id: "night", title: "Camping", group: "everyday", surfaces: [.grass], sets: ["classic"], dark: true, ring: false, mono: false),
    SceneEntry(id: "tournament", title: "Tournament", group: "demanding", surfaces: [.grass], sets: ["usa"], dark: false, ring: false, mono: false),
    SceneEntry(id: "court", title: "Court", group: "demanding", surfaces: [.foam], sets: ["classic"], dark: false, ring: false, mono: false),
    SceneEntry(id: "snow", title: "Snow", group: "demanding", surfaces: [.snow], sets: ["minnesota"], dark: false, ring: false, mono: false),
    SceneEntry(id: "bw", title: "Black & White", group: "unreal", surfaces: [.grass], sets: ["classic"], dark: false, ring: false, mono: true),
    SceneEntry(id: "neon", title: "Techno", group: "unreal", surfaces: [.grid], sets: ["classic"], dark: true, ring: true, mono: false),
    SceneEntry(id: "mars", title: "Mars", group: "unreal", surfaces: [.regolith], sets: ["nasa"], dark: false, ring: false, mono: false),
  ]
  // No engine this build carries offers this scene; its drawing stays (docs/ENGINES.md).
  private static let minnesota =
    SceneEntry(id: "minnesota", title: "Minnesota", group: "demanding", surfaces: [.snow], sets: ["minnesota"], dark: false, ring: false, mono: false)
  public static let drawn = Set(catalogue.dropFirst().map(\.id)).union([minnesota.id])
  /// The names a player sees, from the catalogue (the engine's `optionRows` Scene row
  /// carries the same words; a card reads them from there).
  public static var shownNames: [(id: String, name: String)] { catalogue.map { ($0.id, $0.name) } }
  /// The catalogue's entry for `id`; an id it does not have is Park's, as the engine
  /// reads it (scenes.get).
  public static func entry(_ id: String?) -> SceneEntry {
    id == minnesota.id ? minnesota : catalogue.first { $0.id == id } ?? catalogue[0]
  }
  /// The kubb set a scene plays with: its own (the engine decides; no card has a Kubbs
  /// row while no scene allows two).
  public static func kubbs(of id: String?) -> String { entry(id).set }
  /// The scene drawn for `id`: a scene this build draws, else the day. An unknown
  /// id is drawn as the day and passed through untouched wherever it is carried.
  public static func shown(_ id: String?) -> String {
    guard let id, drawn.contains(id) else { return "day" }
    return id
  }
  /// The engine takes a scene (0.9 on): `scene` is in its OPTION_DEFAULTS.
  static func taken(by optionDefaults: [String: String]) -> Bool {
    optionDefaults["scene"] != nil
  }
}

/// The tones a piece's faces take, by how they face the light (the web's WOOD; the keys of
/// a scene's `wood` and `stake` in the engine's palette).
struct Tones: Equatable {
  let top, light, shade, end, endShade, grain, grainShade, ring, bevel: Int

  /// These tones with each one `entry` has (a palette's `wood` or `stake`) in its place.
  func served(_ entry: [String: Int]) -> Tones {
    Tones(
      top: entry["top"] ?? top, light: entry["light"] ?? light, shade: entry["shade"] ?? shade,
      end: entry["end"] ?? end, endShade: entry["endShade"] ?? endShade, grain: entry["grain"] ?? grain,
      grainShade: entry["grainShade"] ?? grainShade, ring: entry["ring"] ?? ring, bevel: entry["bevel"] ?? bevel)
  }
}

/// How a scene lights one piece (the neon's litOf): its edges, bevel and band.
struct Lit {
  let ink, bevel: Int
  let band, bandDeep: Int?
}

/// A scene's light and paint for the pieces (the web's DAYLIGHT and DAY_PAINT,
/// or a look's `light` and `paint`). The tones, outline, king's marks and Black & White's
/// baton shade are the engine's (`wood.palette`'s `wood`, `stake`, `ink`, `kingMark`,
/// `batonShade`; Jamie, 2026-12-08), so a served look recolours them: `of` reads them. The
/// constants below are the fallback when the engine cannot answer, and the light and
/// shadows, which the engine does not describe.
struct PiecePaint {
  let isDay: Bool
  var wood, kingWood, stake: Tones
  var outline, kingMark: Int
  var light: V3
  let awayBelow, topAbove: Double
  /// Shadows fall this far along x and y per metre of height.
  var shadowX, shadowY: Double
  var shadowFill: Int
  let shadowAlpha: Double
  var litOf: (@Sendable (Piece) -> Lit)?
  /// A plain baton's shaded side (Black & White's `batonShade`); the outline when nil.
  var batonShade: Int? = nil
  /// A mode's own set, painted instead of the match's (the Forge's iron).
  var own: Paint? = nil
  /// The batons' wood where it is not the kubbs' (the Forge: plain wood beside iron).
  var batonWood: Tones? = nil

  static let dayWood = Tones(
    top: 0xf6e4bf, light: 0xecd2a0, shade: 0xb88a4f, end: 0xe2bf86, endShade: 0xa87a42,
    grain: 0xc79d63, grainShade: 0x8d6535, ring: 0xc0935a, bevel: 0xfff3d8)
  /// The day as Wood.swift drew it before the engine's tones: the fallback.
  static let day = PiecePaint(
    isDay: true, wood: dayWood, kingWood: dayWood,
    stake: Tones(
      top: 0xc9a06a, light: 0xc9a06a, shade: 0x8a6234, end: 0xb38550, endShade: 0xb38550,
      grain: 0, grainShade: 0, ring: 0, bevel: 0),
    outline: ink, kingMark: 0x2a2118, light: simd_normalize(V3(-0.55, 0.3, 1)),
    awayBelow: -0.35, topAbove: 0.75, shadowX: 0.55, shadowY: -0.3, shadowFill: ink,
    shadowAlpha: 1, litOf: nil)

  static let night: PiecePaint = {
    let l = simd_normalize(V3(Night.lightX, Night.lightY, 1))
    return PiecePaint(
      isDay: false,
      wood: Tones(
        top: 0xf4fffc, light: 0xc8f8ec, shade: 0x82d3c2, end: 0xddfcf4, endShade: 0x6fbfae,
        grain: 0xa9ebdc, grainShade: 0x66b5a5, ring: 0xa4e7d8, bevel: 0xffffff),
      kingWood: Tones(
        top: 0xfff8dc, light: 0xffe8a6, shade: 0xe1b45c, end: 0xfff1c4, endShade: 0xcb9c48,
        grain: 0xf1cf80, grainShade: 0xba8b3c, ring: 0xeec872, bevel: 0xffffff),
      stake: Tones(
        top: 0xeafaff, light: 0xc4ecff, shade: 0x86bddf, end: 0xdcf5ff, endShade: 0x86bddf,
        grain: 0, grainShade: 0, ring: 0, bevel: 0),
      outline: 0x060a13, kingMark: 0x6e4512, light: l, awayBelow: -0.8, topAbove: 0.72,
      shadowX: -Night.lightX * 0.9, shadowY: -Night.lightY * 0.9, shadowFill: 0x01030a,
      shadowAlpha: 0.5, litOf: nil)
  }()

  static let neon: PiecePaint = {
    let l = simd_normalize(V3(0.12, -0.2, 1))
    let solid = Tones(
      top: 0x111827, light: 0x0b111c, shade: 0x060a12, end: 0x0e1522, endShade: 0x05080e,
      grain: 0x0b111c, grainShade: 0x060a12, ring: 0x0e1522, bevel: 0x5d6b80)
    return PiecePaint(
      isDay: false, wood: solid, kingWood: solid, stake: solid, outline: Neon.stakeLit,
      kingMark: Neon.kingLit, light: l, awayBelow: -0.8, topAbove: 0.72,
      shadowX: -l.x * 0.5, shadowY: -l.y * 0.5, shadowFill: 0, shadowAlpha: 0.6,
      litOf: Neon.litOf)
  }()

  /// Snow: the low sun is behind the pitch and to the right, so the shadows fall long and
  /// slate blue toward the thrower's left and the near faces are in shade (the web's
  /// minnesota.js light).
  static let snow: PiecePaint = {
    var p = day
    p.shadowX = -0.78
    p.shadowY = -0.52
    p.light = simd_normalize(V3(0.78, 0.52, 1))
    p.shadowFill = DayPaint.snow?("shadow") ?? p.shadowFill
    return p
  }()

  /// Black & White: the day's drawing made 1-bit by the painter
  /// (`Painter.mono`): white faces, black where they face away, black shadows and stakes.
  static let mono: PiecePaint = {
    var p = day
    return p
  }()

  /// The app's own paint for a scene's look: the fallback, and the light and shadows.
  static func bundled(_ look: String) -> PiecePaint {
    switch look {
    case "night": night
    case "neon": neon
    case "bw": mono
    case "minnesota", "snow": snow
    default: day
    }
  }

  /// A scene's paint for its pieces: the engine's tones for the scene (`ScenePalette.pieces`,
  /// a served look included; minnesota reads snow's) over the app's own; the app's own alone
  /// when the engine cannot answer; a look this build does not draw is the day's. Read once
  /// a launch, as the grounds are.
  static func of(_ look: String) -> PiecePaint {
    engines[look] ?? engines["day"]!
  }
  private static let engines: [String: PiecePaint] = Dictionary(
    uniqueKeysWithValues: SceneID.drawn.union(["day"]).map { look in
      (look, bundled(look).served(ScenePalette.pieces[ScenePalette.id(look)]))
    })

  /// This paint with an engine entry's tones laid over it: `wood` and `stake` key by key,
  /// `ink` the outline (and a daylight scene's hard shadows, which are ink), `kingMark`,
  /// `batonShade`. A king painted apart from the wood (Camping's gold: the engine has no such
  /// entry) keeps its own; a scene's own lights (Techno's) take the new outline and king's
  /// marks where they drew the old. Nil changes nothing.
  func served(_ e: ScenePalette.PieceEntry?) -> PiecePaint {
    guard let e else { return self }
    var p = self
    p.wood = wood.served(e.wood)
    p.kingWood = kingWood == wood ? p.wood : kingWood
    p.stake = stake.served(e.stake)
    p.outline = e.ink ?? outline
    if shadowFill == outline { p.shadowFill = p.outline }
    p.kingMark = e.kingMark ?? kingMark
    p.batonShade = e.batonShade ?? batonShade
    if let lit = litOf, p.outline != outline || p.kingMark != kingMark {
      let swaps = Dictionary([(outline, p.outline), (kingMark, p.kingMark)], uniquingKeysWith: { a, _ in a })
      p.litOf = { piece in
        let l = lit(piece)
        func s(_ c: Int) -> Int { swaps[c] ?? c }
        return Lit(ink: s(l.ink), bevel: s(l.bevel), band: l.band, bandDeep: l.bandDeep)
      }
    }
    return p
  }
}

/// A scene's ground on one surface.
struct SceneGround {
  var pitch, rough, speck, sky, line, glow: Int
  var pitchAlpha = 1.0
  /// Night's rim and clearing edge; neon's grid and its spacing.
  var edge = 0, rim = 0, grid = 0
  var gridEvery = 1.0
  /// Night snow's bloom is painted, not added (it would wash out the snow).
  var additiveGlow = true
  /// Techno's grid floor: its own near-black under the horizon, a sheen where it meets
  /// the haze, the grid's strength, and how strongly it mirrors what stands on it.
  var floor: Int? = nil, sheen = 0
  var gridAlpha = 1.0, reflect = 0.0
}

enum Night {
  static let lightX = -0.1, lightY = 0.62
  static let clearing = (x0: -6.5, x1: 6.5, y0: -7.0, y1: 10.6)
  static func ground(_ s: Surface) -> SceneGround {
    switch s {
    case .grass, .grid, .foam:
      // the engine's `night` entry (wood.palette), so a served look reaches it
      ScenePalette.served(
        "night",
        over: SceneGround(
          pitch: 0x284a3b, rough: 0x1a3329, speck: 0x10241b, sky: 0x02040b,
          line: 0xe6f8ff, glow: 0x6fcfff, edge: 0x0b1813, rim: 0x04090a))
    case .sand, .regolith:
      SceneGround(
        pitch: 0x6e6452, rough: 0x554c3e, speck: 0x3e372d, sky: 0x02040b,
        line: 0xfff3dc, glow: 0xffc86b, edge: 0x29241d, rim: 0x0a0907)
    case .snow:
      SceneGround(
        pitch: 0xb9cbe4, rough: 0x9fb4d3, speck: 0x8399bd, sky: 0x02040b,
        line: 0x1f7bff, glow: 0x3f9dff, edge: 0x61779c, rim: 0x0b1222, additiveGlow: false)
    }
  }
  static let halo = (kubb: 0x5ff0d2, king: 0xffcf5c, stake: 0x7fd4ff)
}

enum Neon {
  static let stakeLit = 0xe9fbff
  static let kingLit = 0xff5c9d, kingDim = 0x7c2d4c
  static let team: [String: (lit: Int, dim: Int, deep: Int, dimDeep: Int)] = [
    "A": (0xffc94a, 0x7a5b1c, 0xd99a14, 0x4a3710),
    "B": (0xcf8bff, 0x5f3f7c, 0x9a55d6, 0x3a2650),
  ]
  static func ground(_ s: Surface) -> SceneGround {
    switch s {
    case .grid, .foam:
      // the Techno scene's own floor (engine 0.14's `grid`): flat, glossy and electronic,
      // nothing organic: a faint grid a metre apart on a near-black floor that mirrors
      // what stands on it, the pitch a pane a shade lighter, the lines cyan light (the
      // web's palette.js NEON grid)
      // the engine's `neon` entry (wood.palette), so a served look reaches it
      ScenePalette.served(
        "neon",
        over: SceneGround(
          pitch: 0x0a3c50, rough: 0, speck: 0, sky: 0, line: 0xd8feff, glow: 0x2be4ff,
          pitchAlpha: 0.34, grid: 0x1fd7ee, gridEvery: 1, floor: 0x02060c, sheen: 0x0d3a4c, gridAlpha: 0.55,
          reflect: 0.26))
    case .grass:
      SceneGround(
        pitch: 0x04242e, rough: 0, speck: 0, sky: 0, line: 0xc8fdff, glow: 0x2be4ff,
        pitchAlpha: 0.4, grid: 0x11a3b4, gridEvery: 1)
    case .sand, .regolith:
      SceneGround(
        pitch: 0x301c02, rough: 0, speck: 0, sky: 0, line: 0xfff0c8, glow: 0xffad33,
        pitchAlpha: 0.4, grid: 0xc07a12, gridEvery: 2)
    case .snow:
      SceneGround(
        pitch: 0x1a2646, rough: 0, speck: 0, sky: 0, line: 0xffffff, glow: 0x9cc2ff,
        pitchAlpha: 0.4, grid: 0x8fb4ff, gridEvery: 0.5)
    }
  }
  /// A piece that lies: its long axis well off upright, on the floor.
  static func lying(_ p: Piece) -> Bool {
    let az = 1 - 2 * (p.qx * p.qx + p.qy * p.qy)
    return abs(az) < 0.6 && p.z < 0.2
  }
  /// What lights a piece: its side's colour (the king his own), dimmed while it lies.
  @Sendable static func litOf(_ p: Piece) -> Lit {
    if p.kind == "stake" { return Lit(ink: stakeLit, bevel: stakeLit, band: nil, bandDeep: nil) }
    let down = lying(p)
    if p.kind == "king" {
      return down
        ? Lit(ink: kingDim, bevel: kingDim, band: nil, bandDeep: nil)
        : Lit(ink: kingLit, bevel: kingDim, band: nil, bandDeep: nil)
    }
    if let team = p.team, let t = team.isEmpty ? nil : Self.team[team] {
      return down
        ? Lit(ink: t.dim, bevel: t.dimDeep, band: t.dim, bandDeep: t.dimDeep)
        : Lit(ink: t.lit, bevel: t.deep, band: t.lit, bandDeep: t.deep)
    }
    return Lit(ink: stakeLit, bevel: 0x5d6b80, band: nil, bandDeep: nil)
  }
}

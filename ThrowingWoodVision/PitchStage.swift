import KubbEngine
import KubbRenderer
import RealityKit
import UIKit

/// The pitch drawn in RealityKit, in pitch metres (the spatial frame of `SpatialFrame`).
/// The same stage stands at life size in the room and, scaled, on the table. It draws what
/// the session, a replay or an inspected moment says; it decides nothing.
@MainActor final class PitchStage {
  let root = Entity()
  let ground = ModelEntity()
  private let lines = ModelEntity()
  private let fixtures = Entity()
  private let piecesRoot = Entity()
  private var pieces: [String: ModelEntity] = [:]
  private var pieceKeys: [String: String] = [:]
  private var aimMeshes = AimRingCache<MeshResource>()
  #if DEBUG
    private(set) var lastAimMeshBuilds = 0
    private(set) var lastUpdateSeconds: TimeInterval = 0
  #endif

  private func ring(_ kind: AimRingCache<MeshResource>.Kind, inner: Float, outer: Float) -> MeshResource {
    aimMeshes.mesh(kind, inner: inner, outer: outer) { Self.annulus(inner: $0, outer: $1) }
  }

  private let marker = ModelEntity()
  private let stancePlate = ModelEntity()
  private let cursor = ModelEntity()
  private var endPads: [ModelEntity] = []
  private var arcDots: [ModelEntity] = []
  private let arcRoot = Entity()
  private let effectsRoot = Entity()
  private let overlays = Entity()
  private let audio = Entity()
  private var trail: [SIMD3<Float>] = []
  private var trailDots: [ModelEntity] = []
  private var rings: [(entity: ModelEntity, age: Double)] = []
  private let crossRoot = Entity()
  private var crossKey = ""
  private var snow: Entity?
  private var ringsDone: Int = 0
  private var ringClock: Double?
  private var groundKey = ""
  private var overlayKey = ""
  private var knocks: [AudioFileResource] = []

  /// Sizes are drawn bigger on the table where a centimetre is a millimetre.
  let tabletop: Bool
  var reduceMotion = false
  private(set) var look = "day"

  init(tabletop: Bool) {
    self.tabletop = tabletop
    ground.name = "ground"
    ground.components.set(InputTargetComponent())
    ground.components.set(CollisionComponent(shapes: [ShapeResource.generateBox(size: [7.4, 0.06, 11.4]).offsetBy(translation: [0, -0.02, 0])]))
    for e in [ground, lines, crossRoot, fixtures, piecesRoot, marker, stancePlate, cursor, arcRoot, effectsRoot, overlays, audio] as [Entity] {
      root.addChild(e)
    }
    audio.components.set(SpatialAudioComponent(gain: 0))
    let dot = MeshResource.generateSphere(radius: tabletop ? 0.045 : 0.016)
    for _ in 0..<28 {
      let d = ModelEntity(mesh: dot, materials: [UnlitMaterial(color: .white)])
      d.components.set(OpacityComponent(opacity: 0.55))
      arcRoot.addChild(d)
      arcDots.append(d)
    }
    let trailMesh = MeshResource.generateSphere(radius: tabletop ? 0.03 : 0.014)
    for _ in 0..<36 {
      let d = ModelEntity(mesh: trailMesh, materials: [UnlitMaterial(color: .white)])
      d.components.set(OpacityComponent(opacity: 0))
      d.isEnabled = false
      effectsRoot.addChild(d)
      trailDots.append(d)
    }
  }

  // MARK: Sound

  func prepareSound() async {
    guard knocks.isEmpty else { return }
    for url in PitchSession.knockSounds {
      if let r = try? await AudioFileResource(contentsOf: url) { knocks.append(r) }
    }
    // the scene's own sounds, the kit's (SceneSounds), as spatial buffers; calm is Reduce
    // Motion's Techno without its bends and warble
    for calm in [false, true] {
      let key = calm ? "calm" : "full"
      technoHits[key] = SceneSounds.hitSteps.compactMap { Synth.resource(SceneSounds.technoHit(step: $0, calm: calm)) }
      technoFloors[key] = SceneSounds.floorSteps.compactMap { Synth.resource(SceneSounds.technoFloor(step: $0, calm: calm)) }
      technoKing[key] = Synth.resource(SceneSounds.technoKing(calm: calm))
    }
    foamThud = Synth.resource(SceneSounds.foamThud())
  }

  private var technoHits: [String: [AudioBufferResource]] = [:]
  private var technoFloors: [String: [AudioBufferResource]] = [:]
  private var technoKing: [String: AudioBufferResource] = [:]
  private var foamThud: AudioBufferResource?

  /// A sound where it happened, in the scene's own voice (SceneSounds.kit): Techno's
  /// synthesized hits, floor tones and king; the Court's foam thud on landing; the recorded
  /// wood everywhere else.
  func play(_ cue: PitchFeedback, at point: SIMD3<Float>?) {
    guard let sound = cue.sound else { return }
    let techno = SceneSounds.kit(look) == .techno
    let calm = reduceMotion ? "calm" : "full"
    switch sound {
    case .knock(let gain):
      let take: AudioResource? = techno ? technoHits[calm]?.randomElement() : knocks.randomElement()
      if let take { self.sound(take, at: point, gain: 20 * log10(max(0.001, gain))) }
    case .kingChord:
      let take: AudioResource? = techno ? technoKing[calm] : knocks.randomElement()
      if let take { self.sound(take, at: point, gain: 0) }
    case .land(let surface, let gain):
      let take: AudioResource?
      switch surface.landingVoice {
      case .foamThud?: take = foamThud
      case .gridTone?: take = technoFloors[calm]?.randomElement()
      case nil: take = nil
      }
      if let take { self.sound(take, at: point, gain: 20 * log10(max(0.001, gain))) }
    }
  }

  private func sound(_ resource: AudioResource, at point: SIMD3<Float>?, gain: Double) {
    if let point { audio.position = point }
    let c = audio.playAudio(resource)
    c.gain = gain
  }

  // MARK: Drawing

  struct Shown {
    var pieces: [SpatialPiece]
    var marker: SIMD3<Float>?
    var markerRadius: Double = 0.3
    var stance: SIMD3<Float>?
    var guide: [SIMD3<Float>] = []
    var ends: [SpatialRaiseEnd] = []
    var punish: (point: SIMD3<Float>, ok: Bool)?
    var track: SpatialTrack?
    var trackTime: Double?
    var movingId: String?
    /// Dashed lines across the pitch at these z: the advantage line, the Kid line.
    var crossLines: [Float] = []
  }

  func update(look newLook: String, surface: Surface, set: String, ground terrain: PitchGround?,
              shown: Shown, inspection: Inspection?, dt: Double) {
    #if DEBUG
      let started = ProcessInfo.processInfo.systemUptime
      let before = aimMeshes.builds
      defer {
        lastAimMeshBuilds = aimMeshes.builds - before
        lastUpdateSeconds = ProcessInfo.processInfo.systemUptime - started
      }
    #endif
    let looksChanged = newLook != look
    look = newLook
    let key = "\(look)|\(surface.rawValue)|\(terrain.map { ObjectIdentifier($0).hashValue } ?? 0)"
    if key != groundKey {
      groundKey = key
      buildGround(terrain, surface: surface)
      buildFixtures(terrain)
    }
    if looksChanged { for (id, e) in pieces { e.removeFromParent(); pieces[id] = nil } }
    drawPieces(shown.pieces, set: set, inspecting: inspection != nil)
    let skin = SceneSkin.of(look)
    let accent = color(skin.mono ? skin.ink : skin.accent)

    // the aim: a ring on the ground where it is, a plate where the thrower stands
    marker.isEnabled = shown.marker != nil && inspection == nil
    if marker.isEnabled, let m = shown.marker {
      let r = Float(shown.markerRadius)
      marker.model = ModelComponent(mesh: ring(.marker, inner: r - (tabletop ? 0.11 : 0.035), outer: r + (tabletop ? 0.04 : 0)), materials: [UnlitMaterial(color: accent)])
      marker.position = m + [0, 0.012, 0]
    }
    stancePlate.isEnabled = shown.stance != nil && inspection == nil
    if stancePlate.isEnabled, let s = shown.stance {
      stancePlate.model = ModelComponent(mesh: ring(.stance, inner: 0.20, outer: 0.24), materials: [UnlitMaterial(color: accent.withAlphaComponent(0.8))])
      stancePlate.position = s + [0, 0.01, 0]
    }
    // the predicted flight while the wood is drawn back
    for (i, d) in arcDots.enumerated() {
      let n = shown.guide.count
      let k = n > 1 ? Int(Float(i) / Float(arcDots.count - 1) * Float(n - 1)) : 0
      d.isEnabled = n > 1 && inspection == nil
      if d.isEnabled { d.position = shown.guide[k] }
    }
    // the ends a lying kubb may be raised on
    while inspection == nil && endPads.count < shown.ends.count {
      let pad = ModelEntity()
      root.addChild(pad)
      endPads.append(pad)
    }
    for (i, pad) in endPads.enumerated() {
      pad.isEnabled = i < shown.ends.count && inspection == nil
      guard pad.isEnabled else { continue }
      let e = shown.ends[i]
      let tint: UIColor = e.ok ? accent : UIColor(white: 0.55, alpha: 0.9)
      pad.model = ModelComponent(mesh: ring(.pad, inner: 0.045, outer: 0.075), materials: [UnlitMaterial(color: tint)])
      pad.position = e.point + [0, 0.012, 0]
    }
    cursor.isEnabled = shown.punish != nil && inspection == nil
    if cursor.isEnabled, let p = shown.punish {
      let tint: UIColor = p.ok ? accent : .systemRed
      cursor.model = ModelComponent(mesh: ring(.cursor, inner: 0.09, outer: 0.13), materials: [UnlitMaterial(color: tint)])
      cursor.position = p.point + [0, 0.012, 0]
    }
    drawCrossLines(inspection == nil ? shown.crossLines : [], terrain: terrain, accent: accent)
    drawSnow()
    drawEffects(shown, dt: dt)
    drawOverlays(inspection, terrain: terrain)
  }

  /// The advantage line (and a Kid match's line): dashes across the pitch on the ground.
  private func drawCrossLines(_ zs: [Float], terrain: PitchGround?, accent: UIColor) {
    let key = zs.map { String(format: "%.3f", $0) }.joined(separator: ",") + look
    guard key != crossKey else { return }
    crossKey = key
    crossRoot.children.removeAll()
    let dash = MeshResource.generateBox(size: [0.18, 0.006, tabletop ? 0.06 : 0.035])
    for z in zs {
      for x in stride(from: Float(-2.4), through: 2.4, by: 0.3) {
        let (px, py) = SpatialFrame.pitch([x, 0, z])
        let h = Float(terrain?.height(x: px, y: py) ?? 0)
        let d = ModelEntity(mesh: dash, materials: [UnlitMaterial(color: accent)])
        d.position = [x, h + 0.008, z]
        crossRoot.addChild(d)
      }
    }
  }

  /// Snow falls in the Snow scene (a look only: it never touches the ground), not under Reduce Motion.
  private func drawSnow() {
    let wanted = look == "snow" && !reduceMotion
    if wanted, snow == nil {
      var p = ParticleEmitterComponent.Presets.snow
      p.emitterShape = .box
      p.emitterShapeSize = [7, 0.1, 10]
      p.mainEmitter.birthRate = tabletop ? 150 : 400
      let e = Entity()
      e.components.set(p)
      e.position = [0, tabletop ? 4 : 3.2, 0]
      root.addChild(e)
      snow = e
    } else if !wanted, let s = snow {
      s.removeFromParent()
      snow = nil
    }
  }

  func pinchTarget(of entity: Entity, releasing: Bool) -> SpatialPinchTarget {
    .resolve(releasing: releasing,
             wood: entity.components.has(WoodComponent.self) || entity.parent?.components.has(WoodComponent.self) == true,
             piece: pieceID(of: entity), ground: entity === ground)
  }

  /// The piece an entity belongs to (its model or one of the model's bands, edges or crown):
  /// the id of the model that hangs from the pieces' container, or nil for anything else.
  func pieceID(of entity: Entity) -> String? {
    var e: Entity? = entity
    while let x = e {
      if x.parent === piecesRoot { return x.name.isEmpty ? nil : x.name }
      e = x.parent
    }
    return nil
  }

  private func drawPieces(_ shown: [SpatialPiece], set: String, inspecting: Bool) {
    let ids = Set(shown.map(\.id))
    for (id, e) in pieces where !ids.contains(id) {
      e.removeFromParent()
      pieces[id] = nil
    }
    for p in shown {
      let key = "\(p.kind)|\(p.team ?? "")|\(set)|\(look)"
      var e = pieces[p.id]
      if e == nil || pieceKeys[p.id] != key {
        e?.removeFromParent()
        let made = Wood.make(kind: p.kind, team: p.team, set: set, look: look)
        made.name = p.id
        made.components.set(InputTargetComponent())
        made.components.set(HoverEffectComponent())
        piecesRoot.addChild(made)
        pieces[p.id] = made
        pieceKeys[p.id] = key
        e = made
      }
      e?.position = p.position
      e?.orientation = p.rotation
    }
  }

  // MARK: Effects: Techno's light trail and rings, every scene's knocks

  private func drawEffects(_ shown: Shown, dt: Double) {
    let neon = look == "neon"
    // the trail of the thrown piece (Techno), never under Reduce Motion
    if neon, !reduceMotion, let id = shown.movingId, let p = shown.pieces.first(where: { $0.id == id }) {
      if trail.last.map({ simd_distance($0, p.position) > 0.04 }) ?? true { trail.append(p.position) }
      if trail.count > trailDots.count { trail.removeFirst(trail.count - trailDots.count) }
    } else if !trail.isEmpty {
      trail.removeFirst(min(trail.count, 2))
    }
    let tint = color(SpatialPalette.technoTeam[shown.pieces.first { $0.id == shown.movingId }?.team ?? "A"] ?? 0x2be4ff)
    for (i, d) in trailDots.enumerated() {
      d.isEnabled = i < trail.count
      guard d.isEnabled else { continue }
      d.position = trail[i]
      d.model?.materials = [UnlitMaterial(color: tint)]
      d.components.set(OpacityComponent(opacity: Float(i + 1) / Float(trail.count + 1) * 0.8))
    }
    // a ring where a piece meets the floor hard (Techno)
    if let track = shown.track, let t = shown.trackTime, neon {
      if ringClock.map({ t < $0 }) ?? true { ringsDone = 0 }
      ringClock = t
      while ringsDone < track.impacts.count, track.impacts[ringsDone].time <= t {
        let impact = track.impacts[ringsDone]
        ringsDone += 1
        guard impact.strength >= 0.1 else { continue }
        let ring = ModelEntity(mesh: Self.annulus(inner: 0.10, outer: 0.13), materials: [UnlitMaterial(color: color(0x2be4ff))])
        ring.position = impact.point + [0, 0.01, 0]
        ring.components.set(OpacityComponent(opacity: 1))
        effectsRoot.addChild(ring)
        rings.append((ring, 0))
      }
    } else {
      ringClock = nil
    }
    for i in rings.indices.reversed() {
      rings[i].age += dt
      let a = rings[i].age
      if a > 0.9 { rings[i].entity.removeFromParent(); rings.remove(at: i); continue }
      let grow: Float = reduceMotion ? 1 : 1 + Float(a) * 4
      rings[i].entity.scale = [grow, 1, grow]
      rings[i].entity.components.set(OpacityComponent(opacity: Float(1 - a / 0.9)))
    }
  }

  // MARK: The inspector's overlays

  private func drawOverlays(_ i: Inspection?, terrain: PitchGround?) {
    guard let i else {
      if !overlayKey.isEmpty { overlays.children.removeAll(); overlayKey = "" }
      return
    }
    let key = "\(ObjectIdentifier(i).hashValue)|\(i.shapes)|\(i.contacts)|\(i.path)|\(i.selected ?? "")"
    guard key != overlayKey else { return }
    overlayKey = key
    overlays.children.removeAll()
    let specs = try? PieceSpecs.load()
    let pieces = i.pieces
    if i.shapes, let specs {
      for p in pieces {
        let shape = Wood.collisionShape(p.kind, specs: specs)
        shape.position = p.position
        shape.orientation = p.rotation
        if i.selected == p.id { shape.model?.materials = [UnlitMaterial(color: UIColor.systemYellow.withAlphaComponent(0.55))] }
        overlays.addChild(shape)
      }
    }
    if i.contacts {
      // what each piece rests on: its lowest point, from its own shape and pose, against
      // the ground under it (green within 6 mm)
      if let specs {
        for p in pieces where p.kind != "stake" {
          let low = Self.lowestPoint(p, specs: specs)
          let (x, y) = SpatialFrame.pitch(low)
          let h = Float(terrain?.height(x: x, y: y) ?? 0)
          let ok = abs(low.y - h) < 0.006
          let dot = ModelEntity(mesh: .generateSphere(radius: 0.012), materials: [UnlitMaterial(color: ok ? .systemGreen : .systemOrange)])
          dot.position = [low.x, h + 0.004, low.z]
          overlays.addChild(dot)
        }
      }
      if let track = i.track {
        let until = i.at ?? track.duration
        for c in track.contacts where c.time <= until {
          let at = track.pieces(at: c.time)
          guard let a = at.first(where: { $0.id == c.a }), let b = at.first(where: { $0.id == c.b }) else { continue }
          let s = ModelEntity(mesh: .generateSphere(radius: 0.01 + 0.012 * Float(min(1, c.strength))),
                              materials: [UnlitMaterial(color: .systemPink)])
          s.position = (a.position + b.position) / 2
          overlays.addChild(s)
        }
      }
    }
    if i.path, let track = i.track {
      let path = track.path(step: 1.0 / 30)
      let dot = MeshResource.generateSphere(radius: tabletop ? 0.03 : 0.008)
      for (k, p) in path.enumerated() where k % 2 == 0 {
        let d = ModelEntity(mesh: dot, materials: [UnlitMaterial(color: .systemCyan)])
        d.position = p
        overlays.addChild(d)
      }
      for impact in track.impacts {
        let r = ModelEntity(mesh: Self.annulus(inner: 0.05, outer: 0.07), materials: [UnlitMaterial(color: .systemCyan)])
        r.position = impact.point + [0, 0.01, 0]
        overlays.addChild(r)
      }
    }
  }

  /// A piece's lowest point (its support in the down direction), from the engine's shape: a
  /// box's half extents, or the baton's capsule or flat-ended cylinder.
  static func lowestPoint(_ p: SpatialPiece, specs: PieceSpecs) -> SIMD3<Float> {
    let ax = p.rotation.act([1, 0, 0]), ay = p.rotation.act([0, 1, 0]), az = p.rotation.act([0, 0, 1])
    switch p.kind {
    case "baton":
      let k = specs.baton
      let r = Float(k.radius)
      let end = ay * (ay.y > 0 ? -1 : 1)
      if specs.batonEnd {
        // a flat-ended cylinder: down its axis to the lower end, then across its face
        let half = Float(k.length / 2)
        var across = SIMD3<Float>(0, -1, 0) - ay * (-ay.y)
        across = simd_length(across) > 1e-4 ? simd_normalize(across) * r : .zero
        return p.position + end * half + across
      }
      return p.position + end * Float(k.halfLength) + [0, -r, 0]
    default:
      let k = p.kind == "king" ? specs.king : specs.kubb
      // the box's corner furthest down: each local axis signed against up
      let hx = Float(k.hx), hy = Float(k.hy), hz = Float(k.hz)
      let xOffset = ax * hx * (ax.y >= 0 ? 1 : -1)
      let yOffset = ay * hz * (ay.y >= 0 ? 1 : -1)
      let zOffset = az * hy * (az.y >= 0 ? 1 : -1)
      return p.position - xOffset - yOffset - zOffset
    }
  }

  // MARK: Ground

  private func buildGround(_ terrain: PitchGround?, surface: Surface) {
    let palette = SpatialPalette.ground(look: look, surface: surface)
    let step = 0.1
    let xs = stride(from: -3.6, through: 3.6001, by: step).map { $0 }
    let ys = stride(from: -1.6, through: 9.6001, by: step).map { $0 }
    var vertices: [SIMD3<Float>] = []
    vertices.reserveCapacity(xs.count * ys.count)
    for y in ys {
      for x in xs {
        let h = terrain?.height(x: x, y: y) ?? 0
        vertices.append(SpatialFrame.point(x: x, y: y, z: h, turned: false))
      }
    }
    var indices: [UInt32] = []
    var faces: [UInt32] = []
    let cols = xs.count
    for r in 0..<(ys.count - 1) {
      for c in 0..<(cols - 1) {
        let a = UInt32(r * cols + c), b = a + UInt32(cols)
        indices += [a, a + 1, b, a + 1, b + 1, b]
        let x = xs[c] + step / 2, y = ys[r] + step / 2
        let inside = abs(x) < 2.5 && y > 0 && y < 8
        // the rough round the pitch, the Tournament's mowing stripes, and plain ground
        let m: UInt32 = !inside ? 2 : SpatialPalette.mown(look: look, surface: surface, x: x) ? 1 : 0
        faces += [m, m]
      }
    }
    var d = MeshDescriptor(name: "ground")
    d.positions = MeshBuffer(vertices)
    d.primitives = .triangles(indices)
    d.materials = .perFace(faces)
    let mats: [any RealityKit.Material]
    if look == "neon" {
      var floor = PhysicallyBasedMaterial()
      floor.baseColor = .init(tint: color(0x03070d))
      floor.roughness = 0.25
      floor.metallic = 0.4
      var pane = floor
      pane.baseColor = .init(tint: color(0x0a2f40))
      pane.emissiveColor = .init(color: color(0x06222e))
      mats = [pane, pane, floor]
    } else if look == "night" {
      mats = [mat(palette.pitch, rough: 1), mat(palette.stripe, rough: 1), mat(palette.rough, rough: 1)]
    } else {
      mats = [mat(palette.pitch), mat(palette.stripe), mat(palette.rough)]
    }
    if let mesh = try? MeshResource.generate(from: [d]) {
      ground.model = ModelComponent(mesh: mesh, materials: mats)
    }
    buildLines(terrain, palette: palette)
  }

  private func buildLines(_ terrain: PitchGround?, palette: (pitch: Int, stripe: Int, rough: Int, line: Int)) {
    // the pitch's lines are the engine's (`wood.field`, 1.13.8: the outline and the centre
    // line's dashes); drawn wider than the web's 12 mm so they read in the headset
    var segments: [(SIMD2<Double>, SIMD2<Double>)] = PitchField.plain.lines.map { ([$0.x0, $0.y0], [$0.x1, $0.y1]) }
    let painted = segments.count
    if look == "neon" {
      // Techno's floor grid, a metre apart, beyond the pitch too
      for x in stride(from: -3.0, through: 3.0, by: 1.0) where abs(x) != 2.5 { segments.append(([x, -1.5], [x, 9.5])) }
      for y in stride(from: -1.0, through: 9.0, by: 1.0) where ![0.0, 4, 8].contains(y) { segments.append(([-3.5, y], [3.5, y])) }
    }
    var vertices: [SIMD3<Float>] = []
    var indices: [UInt32] = []
    var faces: [UInt32] = []
    for (k, s) in segments.enumerated() {
      let grid = k >= painted
      let width = (grid ? 0.012 : 0.04) * (tabletop ? 1.6 : 1)
      let length = simd_length(s.1 - s.0)
      let n = max(1, Int(length / 0.2))
      let dir = (s.1 - s.0) / length
      let side = SIMD2(-dir.y, dir.x) * width / 2
      let start = UInt32(vertices.count)
      for i in 0...n {
        let p = s.0 + (s.1 - s.0) * Double(i) / Double(n)
        for q in [p - side, p + side] {
          let h = (terrain?.height(x: q.x, y: q.y) ?? 0) + 0.006
          vertices.append(SpatialFrame.point(x: q.x, y: q.y, z: h, turned: false))
        }
      }
      for i in 0..<UInt32(n) {
        let a = start + i * 2
        indices += [a, a + 2, a + 1, a + 1, a + 2, a + 3]
        faces += [grid ? 1 : 0, grid ? 1 : 0]
      }
    }
    var d = MeshDescriptor(name: "lines")
    d.positions = MeshBuffer(vertices)
    d.primitives = .triangles(indices)
    d.materials = .perFace(faces)
    let lineColor = look == "neon" ? color(0xd8feff) : color(palette.line)
    let gridColor = color(0x1fd7ee).withAlphaComponent(0.6)
    if let mesh = try? MeshResource.generate(from: [d]) {
      lines.model = ModelComponent(mesh: mesh, materials: [UnlitMaterial(color: lineColor), UnlitMaterial(color: gridColor)])
    }
  }

  private func buildFixtures(_ terrain: PitchGround?) {
    fixtures.children.removeAll()
    for box in terrain?.obstacles ?? [] {
      let size = SIMD3<Float>(Float(2 * box.hx), Float(2 * box.hz), Float(2 * box.hy))
      let rock = look == "mars"
      let e = ModelEntity(mesh: .generateBox(size: size, cornerRadius: rock ? min(size.min() / 3, 0.05) : 0.004),
                          materials: [mat(rock ? 0x7a4a33 : 0x8a7f72, rough: 1)])
      e.name = box.id
      e.position = SpatialFrame.point(x: box.x, y: box.y, z: box.z, turned: false)
      fixtures.addChild(e)
    }
  }

  // MARK: Meshes and colours

  /// A flat ring on the ground, or part of one (`sweep` of a turn, from the far side, clockwise).
  static func annulus(inner: Float, outer: Float, sweep: Float = 1) -> MeshResource {
    let n = max(3, Int(48 * max(0.02, sweep)))
    var v: [SIMD3<Float>] = []
    var idx: [UInt32] = []
    for i in 0...n {
      let a = Float(i) / Float(n) * 2 * .pi * max(0.001, sweep)
      let d = SIMD3<Float>(sin(a), 0, -cos(a))
      v += [d * inner, d * outer]
    }
    for i in 0..<UInt32(n) {
      let a = i * 2
      idx += [a, a + 1, a + 2, a + 2, a + 1, a + 3, a, a + 2, a + 1, a + 2, a + 3, a + 1]
    }
    var d = MeshDescriptor(name: "ring")
    d.positions = MeshBuffer(v)
    d.primitives = .triangles(idx)
    return (try? MeshResource.generate(from: [d])) ?? .generatePlane(width: outer, depth: outer)
  }
}

func color(_ rgb: Int, alpha: CGFloat = 1) -> UIColor {
  UIColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
          blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

func color(_ p: SkinPaint) -> UIColor {
  UIColor(red: p.r, green: p.g, blue: p.b, alpha: p.a)
}

func mat(_ rgb: Int, rough: Float = 0.85) -> PhysicallyBasedMaterial {
  var m = PhysicallyBasedMaterial()
  m.baseColor = .init(tint: color(rgb))
  m.roughness = .init(floatLiteral: rough)
  m.metallic = .init(floatLiteral: 0)
  return m
}


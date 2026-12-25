import CoreGraphics
import Foundation
import simd

// The Beach, Snow and the Tournament as the web draws them (its src/render/beach.js,
// minnesota.js and tournament.js, number for number): the sky, the sun, the sea, and what
// stands round the pitch. A frame px of the web's is `projection.k` points; a CSS px is a
// point. The lifeguard's chair, the sandcastle, the gulls, the houses, the sled and the
// clubs' tents and flags are MoreScenery.swift's.

/// The colours of what stands in the daylight scenes, the engine's own (`wood.palette`,
/// each scene's `sky` and `scenery`). None is typed here.
struct DayPaint: Sendable {
  let top, low: Int
  /// By path ("sea.near"), a number or the colours a scene takes in turn ("umbrella").
  private let numbers: [String: Double]
  private let lists: [String: [Int]]

  static let scenes: [String: DayPaint] = {
    guard let json = try? WoodEngine.shared.call("wood.palette", [:]),
      let root = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
      let scenes = root["scenes"] as? [String: Any]
    else { return [:] }
    return scenes.compactMapValues { ($0 as? [String: Any]).flatMap(DayPaint.init) }
  }()
  static let beach = scenes["beach"], snow = scenes["snow"], tournament = scenes["tournament"]

  private init?(_ scene: [String: Any]) {
    guard let sky = scene["sky"] as? [String: Any], let top = sky["top"] as? NSNumber, let low = sky["low"] as? NSNumber
    else { return nil }
    var numbers: [String: Double] = [:], lists: [String: [Int]] = [:]
    func gather(_ entry: [String: Any], _ under: String) {
      for (k, v) in entry {
        if let n = v as? NSNumber { numbers[under + k] = n.doubleValue }
        if let list = v as? [NSNumber] { lists[under + k] = list.map(\.intValue) }
        if let more = v as? [String: Any] { gather(more, under + k + ".") }
      }
    }
    gather(scene["scenery"] as? [String: Any] ?? [:], "")
    (self.top, self.low, self.numbers, self.lists) = (top.intValue, low.intValue, numbers, lists)
  }

  /// The colour at `path`; black where the engine has none.
  func callAsFunction(_ path: String) -> Int { Int(number(path)) }
  func number(_ path: String) -> Double { numbers[path] ?? 0 }
  func list(_ path: String) -> [Int] { lists[path] ?? [] }
}

/// The web's beach.js tune.
enum BeachTune {
  /// m: where the sand meets the sea.
  static let shore = 11.2
  static let sun = (az: -18.0, el: 7.0, r: 0.02, halo: 2.2)
  static let waves = [0.0, 1.5, 3.8, 8], waveAmp = 0.18, waveLen = 3.1
  struct Umbrella { let x, y, h, r: Double; let c: Int }
  static let umbrellas = [
    Umbrella(x: -4.6, y: 9.7, h: 2.1, r: 1.0, c: 0), Umbrella(x: 5.0, y: 10.1, h: 2.2, r: 1.05, c: 2),
    Umbrella(x: -6.4, y: 3.2, h: 2.0, r: 1.0, c: 2), Umbrella(x: 6.8, y: 1.0, h: 2.0, r: 1.0, c: 0),
  ]
  struct Towel { let x, y, w, l: Double; let c: Int }
  static let towels = [
    Towel(x: -3.7, y: 9.1, w: 0.8, l: 1.6, c: 0), Towel(x: 4.1, y: 9.4, w: 0.8, l: 1.6, c: 2),
    Towel(x: -5.4, y: 2.6, w: 0.8, l: 1.6, c: 2),
  ]
  static let sail = (x: -14.0, y: 42.0, h: 4.0)
  static let grassFrom = 3.4
}

/// The web's minnesota.js tune: the low sun, the trees and the snowbanks, made once.
enum SnowTune {
  static let sun = (az: 32.0, el: 6.0, r: 0.018, halo: 2.6)
  static let flakes = 90, flakeFall = 0.09
  struct Tree { let x, y, h: Double; let pine: Bool; let seed: Int }
  static let trees: [Tree] = (0..<64).map { i in
    let a = sceneryHash(Double(i * 11 + 5))
    let x, y: Double
    if i % 3 == 0 {
      x = -10 + a * 20
      y = 17 + sceneryHash(Double(i * 7 + 1)) * 9
    } else {
      x = (i % 2 == 1 ? 1 : -1) * (5.5 + sceneryHash(Double(i * 5 + 2)) * 8)
      y = -8 + a * 26
    }
    return Tree(
      x: x, y: y, h: 4.2 + sceneryHash(Double(i * 31 + 4)) * 3.4, pine: sceneryHash(Double(i * 23 + 9)) < 0.62, seed: i + 1)
  }
  struct Bank { let x, y, r: Double }
  static let banks: [Bank] = {
    var out: [Bank] = []
    for i in 0..<22 {
      let side = i % 2 == 1 ? 1.0 : -1.0
      out.append(
        Bank(
          x: side * (3.7 + sceneryHash(Double(i * 3)) * 0.5), y: -3 + Double(i >> 1) * 1.25,
          r: 0.55 + sceneryHash(Double(i * 19)) * 0.5))
    }
    for i in 0..<9 {
      out.append(
        Bank(x: -4 + Double(i), y: 9.9 + sceneryHash(Double(i * 5)) * 0.4, r: 0.6 + sceneryHash(Double(i)) * 0.4))
    }
    return out
  }()
}

extension Painter {
  /// The sky over a daylight scene: two colours from the top of the picture to the horizon,
  /// and the sun low in it, its halo round it.
  func daySky(_ left: CGPoint, _ right: CGPoint, _ paint: DayPaint, sun: (az: Double, el: Double, r: Double, halo: Double)?) {
    let level = max(left.y, right.y)
    if level > 0 {
      rowGradient(
        CGRect(x: -2, y: -2, width: projection.size.width + 4, height: min(projection.size.height, level) + 4),
        from: 0, to: max(1, level), [(0, paint.top, 1), (1, paint.low, 1)])
    }
    guard let sun, let p = skyPoint(sun.az, sun.el) else { return }
    let r = sun.r * projection.c.f * projection.k
    fill(ellipse(p.x, p.y, r * sun.halo, r * sun.halo), paint("sun.halo"), alpha: paint.number("sun.haloAlpha"))
    fill(ellipse(p.x, p.y, r, r), paint("sun.face"))
  }

  // ---------- the Beach ----------

  /// The sea, the wet sand and the foam's lines, each a little out to sea.
  func beachSea(_ paint: DayPaint) {
    let S = BeachTune.shore
    fill(quad(-400, S - 1.6, 400, S + 0.3), paint("wet"))
    let water = quad(-400, S, 400, 2000)
    fill(quad(-400, S, 400, S + 30), paint("sea.near"))
    fill(quad(-400, S + 30, 400, 2000), paint("sea.far"))
    // the haze where the water meets the sky
    let c = projection.c, level = hypot(c.fx, c.fy)
    if level > 0.05, let far = projection.project(V3(c.px + c.fx / level * 2000, c.py + c.fy / level * 2000, 0)),
      far.y > 0, far.y < projection.size.height
    {
      let band = projection.size.height * 0.05
      ctx.saveGState()
      ctx.addPath(water)
      ctx.clip()
      let haze = paint("sea.haze")
      rowGradient(
        CGRect(x: -2, y: far.y - 0.5, width: projection.size.width + 4, height: band), from: far.y, to: far.y + band,
        [(0, haze, 1), (1, haze, 0)])
      ctx.restoreGState()
    }
    for (w, out) in BeachTune.waves.enumerated() {
      let foam = CGMutablePath()
      var pen = false
      for i in 0...240 {
        let x = -60 + Double(i) * 0.5
        let y = S + out + sin(x / BeachTune.waveLen * .pi * 2 + Double(w) * 1.7) * BeachTune.waveAmp * (w == 0 ? 1 : 0.6)
        guard let p = projection.project(V3(x, y, 0)) else {
          pen = false
          continue
        }
        if pen { foam.addLine(to: p) } else { foam.move(to: p) }
        pen = true
      }
      stroke(foam, paint("sea.foam"), w == 0 ? 2.6 : 1.6)
    }
  }

  /// The sail far out, the towels, the dune grass, and the umbrellas with the lifeguard's
  /// chair and the sandcastle (`more`), far to near.
  func beachThings(_ paint: DayPaint, more: Bool) {
    let nearest = middleDepth
    let t = BeachTune.sail
    if let s = stand(t.x, t.y, nearest: 0, size: 8), t.h * s.u >= 4 {
      let h = t.h, w = inkFor(h * s.u) * 0.7
      inked(path([s.at(-h * 0.35, h * 0.1), s.at(h * 0.35, h * 0.1), s.at(h * 0.25, -h * 0.02), s.at(-h * 0.25, -h * 0.02)]),
            paint("hull"), ink, w)
      inked(path([s.at(0, h * 0.12), s.at(0, h), s.at(h * 0.32, h * 0.16)]), paint("sail"), ink, w)
    }
    let cloth = paint.list("towel")
    if !cloth.isEmpty {
      for t in BeachTune.towels {
        for i in 0..<4 {
          let y = t.y - t.l / 2 + t.l * Double(i) / 4
          fill(quad(t.x - t.w / 2, y, t.x + t.w / 2, y + t.l / 4), cloth[(t.c + i % 2) % cloth.count])
        }
      }
    }
    for i in 0..<46 {
      let x = (i % 2 == 1 ? 1 : -1) * (BeachTune.grassFrom + sceneryHash(Double(i * 17 + 3)) * 6)
      let y = -6 + sceneryHash(Double(i * 29 + 7)) * 15
      guard y <= BeachTune.shore - 2.4, let s = stand(x, y, nearest: nearest, size: 0.5) else { continue }
      let h = 0.28 + sceneryHash(Double(i * 41)) * 0.2
      guard h * s.u >= 2 else { continue }
      let tuft = CGMutablePath()
      for b in -2...2 {
        tuft.move(to: s.at(Double(b) * h * 0.05, 0))
        tuft.addLine(to: s.at(Double(b) * h * 0.32, h * (1 - Double(abs(b)) * 0.15)))
      }
      stroke(tuft, paint("grass"), max(1, h * s.u * 0.08))
    }
    var things: [(at: V3, draw: () -> Void)] = BeachTune.umbrellas.map { u in
      (V3(u.x, u.y, 0), {
        if let s = self.stand(u.x, u.y, nearest: nearest, size: 3) { self.beachUmbrella(s, u, paint) }
      })
    }
    if more {
      let L = Shore.lifeguard, C = Shore.castle
      things.append((V3(L.x, L.y, 0), { if let s = self.stand(L.x, L.y, nearest: nearest, size: 3) { self.lifeguardChair(s) } }))
      things.append((V3(C.x, C.y, 0), { if let s = self.stand(C.x, C.y, nearest: nearest, size: 3) { self.sandcastle(s) } }))
    }
    scenery(things)
  }

  /// An umbrella: a pole and a canopy in gores of two colours.
  private func beachUmbrella(_ s: Standing, _ u: BeachTune.Umbrella, _ paint: DayPaint) {
    guard u.h * s.u >= 4 else { return }
    let gores = paint.list("umbrella")
    guard !gores.isEmpty else { return }
    let w = inkFor(u.h * s.u), r = u.r, n = 6
    inked(box(s, -0.025, 0, 0.025, u.h), paint("pole"), ink, w)
    let top = u.h + r * 0.42, rim = u.h - r * 0.06
    func edge(_ i: Int) -> Double { -r + 2 * r * Double(i) / Double(n) }
    for i in 0..<n {
      let gore = CGMutablePath()
      gore.move(to: s.at(0, top))
      gore.addLine(to: s.at(edge(i), rim))
      gore.addQuadCurve(to: s.at(edge(i + 1), rim), control: s.at((edge(i) + edge(i + 1)) / 2, rim - r * 0.1))
      gore.closeSubpath()
      fill(gore, gores[(u.c + i % 2) % gores.count])
    }
    let canopy = CGMutablePath()
    canopy.move(to: s.at(-r, rim))
    canopy.addQuadCurve(to: s.at(0, top), control: s.at(-r * 0.75, top + r * 0.05))
    canopy.addQuadCurve(to: s.at(r, rim), control: s.at(r * 0.75, top + r * 0.05))
    for i in stride(from: n, to: 0, by: -1) {
      canopy.addQuadCurve(to: s.at(edge(i - 1), rim), control: s.at((edge(i) + edge(i - 1)) / 2, rim - r * 0.1))
    }
    canopy.closeSubpath()
    stroke(canopy, ink, w)
  }

  // ---------- Snow ----------

  /// The park's pines and birches and the snowbanks round the pitch, with the sled by the
  /// right bank (`more`), far to near.
  func snowThings(_ paint: DayPaint, more: Bool) {
    let nearest = middleDepth
    var things: [(at: V3, draw: () -> Void)] = SnowTune.trees.map { t in
      (V3(t.x, t.y, 0), {
        guard let s = self.stand(t.x, t.y, nearest: nearest, size: 4) else { return }
        if t.pine { self.snowPine(s, t.h, paint) } else { self.snowBirch(s, t.h * 0.95, t.seed, paint) }
      })
    }
    things += SnowTune.banks.map { b in
      (V3(b.x, b.y, 0), {
        guard let s = self.stand(b.x, b.y, nearest: nearest, size: 2) else { return }
        let w = b.r * s.u, h = w * 0.32
        guard w >= 3 else { return }
        self.fill(self.ellipse(s.base.x, s.base.y, w, h * 0.5), paint("bankShade"))
        // the mound: the upper half of an ellipse
        let mound = (0...24).map { k -> CGPoint in
          let a = Double.pi + Double(k) / 24 * .pi
          return CGPoint(x: s.base.x + w * 0.96 * cos(a), y: s.base.y - h * 0.25 + h * 0.7 * sin(a))
        }
        self.fill(path(mound), paint("bank"))
      })
    }
    if more {
      let p = Winter.sled
      things.append((V3(p.x, p.y, 0), { if let s = self.stand(p.x, p.y, nearest: nearest, size: 4) { self.sled(s) } }))
    }
    scenery(things)
  }

  /// A pine: a trunk and three tiers, snow on each tier's top.
  private func snowPine(_ s: Standing, _ h: Double, _ paint: DayPaint) {
    guard h * s.u >= 3 else { return }
    let w = inkFor(h * s.u), line = paint("pine.ink")
    inked(box(s, -h * 0.07, 0, h * 0.07, h * 0.16), paint("pine.trunk"), line, w)
    for i in 0..<3 {
      let base = h * (0.12 + Double(i) * 0.26), top = base + h * 0.42, half = h * (0.3 - Double(i) * 0.07)
      inked(path([s.at(-half, base), s.at(0, top), s.at(half, base)]), paint("pine.leaf"), line, w)
      let d = top - base
      fill(path([s.at(-half * 0.48, top - d * 0.48), s.at(0, top), s.at(half * 0.48, top - d * 0.48),
                 s.at(half * 0.2, top - d * 0.4), s.at(0, top - d * 0.52), s.at(-half * 0.2, top - d * 0.4)]),
           paint("pine.snow"))
    }
  }

  /// A bare birch: a pale trunk with dark marks and a few bare branches under it.
  private func snowBirch(_ s: Standing, _ h: Double, _ seed: Int, _ paint: DayPaint) {
    guard h * s.u >= 3 else { return }
    let w = inkFor(h * s.u), tw = h * 0.035, line = paint("birch.ink")
    let branches = CGMutablePath()
    for i in 0..<5 {
      let y = h * (0.45 + Double(i) * 0.11), side = i % 2 == 1 ? 1.0 : -1.0
      let len = h * (0.22 - Double(i) * 0.03) * (0.8 + sceneryHash(Double(seed * 7 + i)) * 0.4)
      branches.move(to: s.at(0, y))
      branches.addLine(to: s.at(side * len, y + len * 0.75))
      branches.move(to: s.at(side * len * 0.55, y + len * 0.4))
      branches.addLine(to: s.at(side * len * 0.75, y + len * 0.85))
    }
    stroke(branches, line, max(w * 0.8, h * s.u * 0.012))
    inked(box(s, -tw, 0, tw, h), paint("birch.bark"), line, w)
    for i in 0..<6 {
      let y = h * (0.1 + Double(i) * 0.14 + sceneryHash(Double(seed * 13 + i)) * 0.05)
      let x = -tw * (sceneryHash(Double(seed + i)) > 0.5 ? 1 : 0.2)
      fill(box(s, x, y - h * 0.012, x + tw * 0.9, y), line)
    }
  }

  /// Snow falling: flakes drifting down the screen over everything in the world.
  func snowfall(_ paint: DayPaint, time: Double, drift: Double) {
    let size = projection.size
    let flakes = CGMutablePath()
    for i in 0..<SnowTune.flakes {
      let sp = 0.6 + sceneryHash(Double(i * 13)) * 0.8
      let y = (sceneryHash(Double(i * 7 + 3)) + time * SnowTune.flakeFall * sp).truncatingRemainder(dividingBy: 1)
      let lane = sceneryHash(Double(i * 3 + 1)) + sin(time * 0.9 + Double(i)) * 0.01 + drift
      let r = 0.9 + sp * 1.1
      flakes.addEllipse(
        in: CGRect(x: (lane - lane.rounded(.down)) * size.width - r, y: y * size.height - r, width: 2 * r, height: 2 * r))
    }
    fill(flakes, paint("flake"), alpha: 0.85)
  }
}

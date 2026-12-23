import CoreGraphics
import Foundation
import KubbEngine
import Testing
import simd

@testable import KubbRenderer

/// A thrown kubb at SPIN's most (about 69 rad/s, eleven turns a second) is drawn as a
/// spin where the frames cannot show the turn, and plainly where they can (Spin.swift).
@MainActor struct SpinTests {
  static let omega = 69.0  // rad/s: SPIN at its most

  /// A kubb standing up at (`x`, 4, 0.5), turned `deg` about its long axis (`twist`) or end
  /// over end.
  static func kubb(_ deg: Double, twist: Bool, id: String = "a1", x: Double = 0) -> Piece {
    let a = deg * .pi / 180
    let q = twist ? simd_quatd(angle: a, axis: V3(0, 0, 1)) : simd_quatd(angle: a, axis: V3(1, 0, 0))
    return Piece(id: id, kind: "kubb", team: "A", x: x, y: 4, z: 0.5, qw: q.real, qx: q.imag.x, qy: q.imag.y, qz: q.imag.z)
  }
  /// The turn a frame of `dt` s of shown time makes at `omega`, in degrees.
  static func perFrame(_ hz: Double, speed: Double = 1) -> Double { omega / hz * speed * 180 / .pi }

  @Test func atSixtyFramesASecondItIsASpin() {
    let turn = Self.perFrame(60)
    #expect(abs(turn - 65.9) < 0.1)
    #expect(SpinTune.amount(Self.kubb(10, twist: true), Self.kubb(10 + turn, twist: true), kind: "kubb") == 1)
  }

  /// At 120 frames a second the same spin turns half as far a frame (33 degrees): a
  /// touch of blur; in slow motion (a quarter speed, 16 degrees a frame at 60) none.
  @Test func at120HzAndInSlowMotionLessOrNone() {
    let k120 = SpinTune.amount(Self.kubb(10, twist: true), Self.kubb(10 + Self.perFrame(120), twist: true), kind: "kubb")
    #expect(k120 > 0 && k120 < 0.25)
    let slow = SpinTune.amount(
      Self.kubb(10, twist: true), Self.kubb(10 + Self.perFrame(60, speed: 0.25), twist: true), kind: "kubb")
    #expect(slow == 0)
    let slow120 = SpinTune.amount(
      Self.kubb(10, twist: true), Self.kubb(10 + Self.perFrame(120, speed: 0.25), twist: true), kind: "kubb")
    #expect(slow120 == 0)
  }

  /// End over end a half turn repeats: the blur starts at twice the twist's turn.
  @Test func endOverEndAndTheBaton() {
    #expect(SpinTune.amount(Self.kubb(0, twist: false), Self.kubb(45, twist: false), kind: "kubb") == 0)
    #expect(SpinTune.amount(Self.kubb(0, twist: false), Self.kubb(110, twist: false), kind: "kubb") == 1)
    // a baton is round about its long axis: its twist never blurs
    var b0 = Self.kubb(0, twist: true, id: "baton1"), b1 = Self.kubb(66, twist: true, id: "baton1")
    #expect(SpinTune.amount(b0, b1, kind: "baton") == 0)
    b0 = Self.kubb(0, twist: false, id: "baton1")
    b1 = Self.kubb(110, twist: false, id: "baton1")
    #expect(SpinTune.amount(b0, b1, kind: "baton") == 1)
  }

  @Test func spinKeepsTheLoadedProfileAtEveryRotation() throws {
    let camera = FreeCam.lookAt(px: 0, py: 3, pz: 0.5, tx: 0, ty: 4, tz: 0.5, f: 1000, cx: 200, cy: 120)
    let size = CGSize(width: 400, height: 240)
    let view = PitchProjection(size: size, camera: camera)
    // A distinctive outline with cut corners makes fallback to a box visible.
    let json = """
      {"w":0.08,"h":0.16,"outline":[[-0.04,0,0.06],[-0.02,0,0.08],[0.02,0,0.08],[0.04,0,0.06],
        [0.04,0,-0.06],[0.02,0,-0.08],[-0.02,0,-0.08],[-0.04,0,-0.06]]}
      """
    let profile = try JSONDecoder().decode(PieceGeometry.self, from: Data(json.utf8))
    let current = Solid(Self.kubb(0, twist: true), camera, profile: profile)
    let projected = try #require(Projected(current, view))
    let spin = Spin(u: 1, from: Self.kubb(-60, twist: true))
    var poses: [Solid] = []
    let ctx = SceneLooksTests.picture(size, scale: 1) { ctx in
      Painter(ctx: ctx, projection: view).spinning(projected, spin) { sample in
        poses.append(sample.solid)
        // Paint only the blur to inspect its clip independently of the face paint.
        if poses.count > 1 { ctx.fill(CGRect(origin: .zero, size: size)) }
      }
    }
    #expect(poses.count == SpinTune.ghosts + 1)
    for pose in poses.dropFirst() {
      let item = pose.piece
      #expect(pose.extents == current.extents)
      #expect(pose.outline == profile.outline.map { item.center + item.rotation.act($0) })
    }
    let pixels = SceneLooksTests.pixels(ctx)
    #expect(pixels[(120 * 400 + 200) * 4 + 3] > 0)
    #expect(pixels[(45 * 400 + 235) * 4 + 3] == 0)  // inside the box, outside the cut corner
  }

  /// The drawing: a spinning piece shows its in-between poses, and in Black & White they
  /// are solid, the picture still one bit.
  @Test(arguments: ["day", "neon", "bw"])
  func aSpinIsDrawn(look: String) throws {
    let app = try SceneLooksTests.match(look)
    app.dismissHandoff()
    let size = SceneLooksTests.upright
    var still = app.scene
    // in front of the thrower, where the camera looks: a match opens on either end's kubb
    // (engine 3.3.3), so the middle of the pitch may be out of the picture
    let x = try #require(still.thrower).x
    let from = Self.kubb(20, twist: true, id: "spinner", x: x)
    let to = Self.kubb(20 + Self.perFrame(60), twist: true, id: "spinner", x: x)
    still.items.append(to)
    var spun = still
    spun.spins = SpinTune.spins(from: ["spinner": from], to: still.items)
    #expect(spun.spins?["spinner"]?.u == 1)
    func draw(_ s: PitchScene) -> CGContext {
      SceneLooksTests.picture(size) { c in
        PitchRenderer.draw(in: c, size: size, camera: app.shownCamera, scene: s, look: look)
      }
    }
    let a = draw(still), b = draw(spun)
    SceneLooksTests.keep(b, "\(look)-spin")
    SceneLooksTests.keep(a, "\(look)-spin-plain")
    #expect(SceneLooksTests.pixels(a) != SceneLooksTests.pixels(b))
    // On a frame that also advances the throw, its spin still occupies one spot.
    var earlier = from
    earlier.x -= 0.4
    earlier.z += 0.12
    spun.spins = SpinTune.spins(from: ["spinner": earlier], to: still.items)
    #expect(SceneLooksTests.pixels(draw(spun)) == SceneLooksTests.pixels(b))
    if look == "bw" {
      let px = SceneLooksTests.pixels(b)
      var grey = 0
      for i in stride(from: 0, to: px.count, by: 4) where !(px[i] == px[i + 1] && px[i + 1] == px[i + 2] && (px[i] == 0 || px[i] == 255)) {
        grey += 1
      }
      #expect(grey == 0)
    }
  }
}

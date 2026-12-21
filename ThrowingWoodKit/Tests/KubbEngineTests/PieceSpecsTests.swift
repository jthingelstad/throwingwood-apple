import Foundation
import Testing

@testable import KubbEngine

/// The pieces' sizes and masses come from the engine's own Lua (core/body.lua) with the
/// host's pointer tune in force, which (since engine 1.7.0) applies tune/faithful.lua.
/// Since engine 3.2 that is the rounded pieces (kubb-engine docs/PIECES.md): the nominal
/// masses of core/piece.lua (kubb 400 g, king 1,200 g, baton 250 g), the baton's flat
/// rimmed end, and rounded long edges in place of the 7 mm planar chamfer.
@Suite(.tags(.everyChange)) struct PieceSpecsTests {
  private func near(_ a: Double, _ b: Double, _ tolerance: Double = 1e-12) -> Bool { abs(a - b) <= tolerance }

  @Test func theKubbAndTheKingAreTheEnginesBoxes() throws {
    let specs = try PieceSpecs.load()
    let kubb = specs.kubb, king = specs.king
    #expect(kubb.shape == .box && king.shape == .box)
    // a kubb is 7 x 7 x 15 cm, the king 9 x 9 x 30 cm
    #expect(near(kubb.hx, 0.035) && near(kubb.hy, 0.035) && near(kubb.hz, 0.075))
    #expect(near(kubb.size.x, 0.07) && near(kubb.size.y, 0.07) && near(kubb.size.z, 0.15))
    #expect(near(king.hx, 0.045) && near(king.hy, 0.045) && near(king.hz, 0.15))
    #expect(near(king.size.x, 0.09) && near(king.size.y, 0.09) && near(king.size.z, 0.30))
    // engine 3.2: the nominal masses within the rules' recommendations (docs/PIECES.md),
    // no longer the weighed kubb (460 g) and the king at its density (~1,521 g)
    #expect(near(kubb.mass, 0.40))
    #expect(near(king.mass, 1.20))
    // engine 3.2: rounded long edges (wood.geometry), no planar chamfer, the same as the
    // session's own engine reads
    #expect(kubb.bevel == 0 && king.bevel == 0)
    #expect(kubb.rim == 0 && king.rim == 0 && !kubb.isStatic && !king.isStatic)
    #expect(kubb.bevel == (try Engine(appVersion: testAppVersion)).kubbChamfer)
  }

  @Test func theBatonIsTheWeighedOneWithItsRimmedEnds() throws {
    let baton = try PieceSpecs.load().baton
    #expect(baton.shape == .capsule)
    // 30 cm long, 4.4 cm across: a 0.128 m half segment plus the 0.022 m radius
    #expect(near(baton.length, 0.30) && near(baton.radius, 0.022) && near(baton.halfLength, 0.128))
    #expect(near(baton.size.x, 0.044) && near(baton.size.z, 0.30))
    // engine 3.2: the nominal 250 g (docs/PIECES.md), no longer the weighed 320 g
    #expect(near(baton.mass, 0.25))
    #expect(near(baton.rim, 0.007) && baton.bevel == 0)
  }

  @Test func theStakeIsStaticAndThePitchStandsItsOwnSize() throws {
    let specs = try PieceSpecs.load()
    let stake = specs.stake
    #expect(stake.isStatic && stake.shape == .capsule)
    // the body template (its mass is never used: no weighed one, the template's); since
    // engine 3.2 the template is the exposed pin itself, 15 cm by 19 mm with a 2 mm rim
    // (core/piece.lua, docs/PIECES.md)
    #expect(near(stake.length, 0.15) && near(stake.radius, 0.0095) && near(stake.halfLength, 0.0655))
    #expect(near(stake.mass, 1) && stake.bevel == 0 && near(stake.rim, 0.002))
    // what world.addStakes stands on the pitch: 15 cm above the ground, 3/4 inch thick
    #expect(near(specs.stakeHeight, 0.15) && near(specs.stakeRadius, 0.0095))
  }

  @Test func thePointerTuneTurnsTheFaithfulPiecesOn() throws {
    let specs = try PieceSpecs.load()
    #expect(specs.tune == "pointer")
    #expect(specs.engineVersion == (try Engine.manifest(in: Engine.bundled())).version)
    // engine 3.2's faithful set: nominal masses and the rounded profile, so no weighed
    // masses and no planar bevel (the legacy cut's size is still read, unused)
    #expect(!specs.realWeights && specs.batonEnd && !specs.bevel)
    #expect(near(specs.batonRim, 0.007) && near(specs.bevelSize, 0.007))
    #expect(specs.rimPoints == 8)
    // read once and kept
    #expect(try PieceSpecs.load() == specs)
  }
}

@Suite struct SurfaceSpecsTests {
  @Test func everySurfaceTheScenesUseHasItsFrictionBounceAndRoll() throws {
    let specs = try PieceSpecs.load()
    let grass = try #require(specs.surfaces["grass"])
    #expect(grass["mu"] != nil && grass["e"] != nil && grass["roll"] != nil)
    #expect(specs.surfaces.count >= 5)
  }
}

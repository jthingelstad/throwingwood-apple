import CoreGraphics
import Foundation
import Testing

@testable import KubbRenderer

/// The upright match screen of the 3.1 look, held to the web's layout.js numbers
/// (`barParts`, `linearBox`, `plateRow`, `keepOn`).
struct MatchLookTests {
  static let phone = (size: CGSize(width: 390, height: 844), safe: ScreenInsets(top: 47, bottom: 34))

  @Test func theTrayIsTheWebsBandWithPlatesHintAndEmote() {
    let (size, safe) = Self.phone
    let t = MatchLook.tall(size: size, safe: safe, side: .right)
    #expect(t.bar == CGRect(x: 0, y: 844 - 34 - 80, width: 390, height: 114))
    let plates = t.plates.stack()
    // two 58×48 plates from the left, 8 apart, centred in the band's 72 over its foot
    #expect(plates[.arc] == CGRect(x: 12, y: 730 + 12, width: 58, height: 48))
    #expect(plates[.tilt] == CGRect(x: 78, y: 742, width: 58, height: 48))
    // the emote at the far end, round 56
    #expect(t.emote == CGRect(x: 390 - 12 - 56, y: 730 + 8, width: 56, height: 56))
    // the hint between them, 44 tall, centred on the plates
    #expect(t.hint == CGRect(x: 144, y: 744, width: 322 - 8 - 144, height: 44))
    #expect(!t.mirror)
  }

  @Test func theBarAtTheLeftMirrorsTheTray() {
    let (size, safe) = Self.phone
    let t = MatchLook.tall(size: size, safe: safe, side: .left)
    #expect(t.mirror)
    #expect(t.emote.minX == 12)
    #expect(t.plates.stack()[.tilt]?.maxX == CGFloat(390 - 12))
    #expect(t.hint.minX == t.emote.maxX + 8)
    #expect(t.hint.maxX == CGFloat(390 - 12 - 124 - 8))
  }

  @Test func theStepsSitUnderTheStripBesideTheMinimap() {
    let (size, safe) = Self.phone
    let t = MatchLook.tall(size: size, safe: safe, side: .right, headerBottom: 160)
    #expect(t.steps.minX == 12)
    #expect(t.steps.minY == 168)
    #expect(t.steps.height == CGFloat(3 * 30 + 2 * 6))
    #expect(t.steps.width == min(150, t.minimap.minX - 8 - 12))
    // practice: under its row of plates
    #expect(MatchLook.tall(size: size, safe: safe, side: .right, headerBottom: 160, cornerFoot: 220).steps.minY == 228)
  }

  @Test func theBarsHomeIsTheWebsLinearBox() {
    let (size, safe) = Self.phone
    for side in [MeterSide.right, .left] {
      let t = MatchLook.tall(size: size, safe: safe, side: side, headerBottom: 160)
      let d = t.dial
      #expect(d.width == 78)  // 0.2 of 390, within 64...96
      #expect(d.maxY == t.bar.minY - 7)
      #expect(d.minY >= t.minimap.maxY + 9.8 - 0.001)
      #expect(d.height <= 450)
      if side == .right {
        let body = LinearMeter(box: d, side: .right)
        #expect(abs(body.right + body.shadow - t.minimap.maxX) < 0.001)
      } else {
        #expect(d.minX == 7)
      }
    }
  }

  @Test func anOpenPlateGrowsUpFromItsPlaceAndKeepsOnScreen() {
    let (size, safe) = Self.phone
    for side in [MeterSide.right, .left] {
      let t = MatchLook.tall(size: size, safe: safe, side: side, headerBottom: 160)
      let closed = t.plates.stack()
      for p in TrayPlate.column {
        let open = t.plates.plates(open: p)
        let f = open[p]!
        #expect(f.maxY == closed[p]!.maxY)
        #expect(f.minY >= t.plates.ceiling)
        #expect(f.minX >= 12 && f.maxX <= 390 - 12)
        #expect(f.width == (p == .arc ? 86 : 200))
        // the other plate stays where it was
        for q in TrayPlate.column where q != p { #expect(open[q] == closed[q]) }
      }
    }
  }

  @Test func everyPartIsInsideTheSafeArea() {
    let screens: [(CGSize, ScreenInsets)] = [
      (CGSize(width: 390, height: 844), ScreenInsets(top: 47, bottom: 34)),
      (CGSize(width: 440, height: 956), ScreenInsets(top: 62, bottom: 34)),
      (CGSize(width: 375, height: 667), ScreenInsets(top: 20, bottom: 0)),
      (CGSize(width: 744, height: 1133), ScreenInsets(top: 32, bottom: 20)),
    ]
    for (size, safe) in screens {
      for side in [MeterSide.right, .left] {
        let t = MatchLook.tall(size: size, safe: safe, side: side)
        let inside = CGRect(
          x: safe.left, y: safe.top, width: size.width - safe.left - safe.right,
          height: size.height - safe.top - safe.bottom)
        for f in [t.emote, t.hint, t.steps, t.dial, t.minimap] + Array(t.plates.stack().values) {
          #expect(inside.contains(f), "\(size) \(side) \(f)")
        }
        #expect(t.hint.width >= 44)
      }
    }
  }
}

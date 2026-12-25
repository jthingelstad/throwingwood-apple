import CoreGraphics
import Foundation
import Testing

@testable import KubbRenderer

/// The wide match screen of the 3.1 look (the rail), held to the web's layout.js numbers
/// (`railParts`, `headerBox`, `minimapBox`, `plateRow`, `skipPlace`, `verdictBox`,
/// `cornerRow`, `railFit`), each case worked out by the web's own code at 3.1.22.
struct MatchLookWideTests {
  static func near(_ a: CGRect?, _ b: [CGFloat]) -> Bool {
    guard let a else { return false }
    return zip([a.minX, a.minY, a.width, a.height], b).allSatisfy { abs($0 - $1) < 0.02 }
  }

  /// A phone on its side, the bar at the right: no steps (too short), the strip beside
  /// the minimap, SKIP under the strip, the verdict at the pitch's foot.
  @Test func aPhoneOnItsSide() {
    let size = CGSize(width: 844, height: 390), safe = ScreenInsets(top: 0, left: 47, bottom: 21, right: 47)
    let w = MatchLook.wide(size: size, safe: safe, side: .right, stripHeight: 66)
    #expect(w.phone)
    #expect(Self.near(w.rail, [561, 0, 283, 390]))
    #expect(Self.near(w.header, [129.4, 10, 372, 66]))
    #expect(!w.stacked)
    #expect(Self.near(w.minimap, [59, 10, 62.4, 121.68]))
    #expect(Self.near(w.emote, [729, 301, 56, 56]))
    #expect(Self.near(w.hint, [573, 245, 212, 44]))
    #expect(w.steps == nil)
    #expect(Self.near(w.dial, [631, 12, 96, 219]))
    #expect(Self.near(w.plates.column, [573, 305, 148, 48]))
    #expect(w.plates.ceiling == 12)
    #expect(Self.near(w.plates.plates(open: .arc)[.arc], [467, 353 - 256, 86, 256]))
    #expect(Self.near(w.plates.plates(open: .tilt)[.tilt], [353, 353 - 84, 200, 84]))
    let skip = w.skip(safe: safe)
    #expect(skip.under && skip.top == 84)
    let v = w.verdict(size: size)
    #expect(v.foot)
    #expect(Self.near(v.box, [147, 283, 314, 74]))
    let room = MatchLook.fitRoom(size: size, safe: safe, side: .right)
    #expect(room == 0...561)
  }

  /// A big phone with the bar at the left: an open plate stands beside the rail, under
  /// the minimap there.
  @Test func theBarAtTheLeft() {
    let size = CGSize(width: 956, height: 440), safe = ScreenInsets(top: 0, left: 62, bottom: 21, right: 62)
    let w = MatchLook.wide(size: size, safe: safe, side: .left, stripHeight: 66)
    #expect(Self.near(w.rail, [0, 0, 298, 440]))
    #expect(Self.near(w.header, [388.4, 10, 372, 66]))
    #expect(Self.near(w.minimap, [310, 10, 70.4, 137.28]))
    #expect(Self.near(w.emote, [230, 351, 56, 56]))
    #expect(Self.near(w.hint, [74, 295, 212, 44]))
    #expect(Self.near(w.dial, [132, 12, 96, 269]))
    #expect(Self.near(w.plates.column, [74, 355, 148, 48]))
    #expect(abs(w.plates.ceiling - 155.28) < 0.01)
    #expect(Self.near(w.plates.plates(open: .arc)[.arc], [306, 403 - 247.72, 86, 247.72]))
    #expect(Self.near(w.plates.plates(open: .tilt)[.tilt], [306, 403 - 84, 200, 84]))
    #expect(!w.skip(safe: safe).under)
    // the bot's speed and skip, wider than SKIP: under the strip where SKIP was not
    // (Codex on #295: the row ran over the strip and MENU)
    let right = MatchLook.wide(size: size, safe: safe, side: .right, stripHeight: 66)
    #expect(!right.skip(safe: safe).under)
    #expect(right.skip(safe: safe, width: 160).under)
    let v = w.verdict(size: size)
    #expect(v.foot)
    #expect(Self.near(v.box, [398, 333, 396, 74]))
    #expect(MatchLook.fitRoom(size: size, safe: safe, side: .left) == 298...956)
  }

  /// An iPad mini on its side in practice: the steps in the rail, the corner's row
  /// beside the strip short of the rail, SKIP under it.
  @Test func anIPadInPractice() {
    let size = CGSize(width: 1133, height: 744), safe = ScreenInsets(top: 24, left: 0, bottom: 20, right: 0)
    let w = MatchLook.wide(size: size, safe: safe, side: .right, stripHeight: 66, corner: true)
    #expect(!w.phone)
    #expect(Self.near(w.rail, [853, 0, 280, 744]))
    #expect(Self.near(w.header, [116.31, 34, 372, 66]))
    #expect(Self.near(w.minimap, [12, 34, 96.31, 187.79]))
    #expect(Self.near(w.emote, [1059, 650, 56, 56]))
    #expect(Self.near(w.hint, [871, 594, 244, 44]))
    #expect(Self.near(w.steps, [871, 42, 244, 66]))
    #expect(Self.near(w.dial, [945, 122, 96, 458]))
    #expect(Self.near(w.plates.column, [871, 652, 180, 52]))
    #expect(w.plates.ceiling == 116)
    #expect(Self.near(w.plates.plates(open: .arc)[.arc], [759, 704 - 300, 86, 300]))
    #expect(Self.near(w.plates.plates(open: .tilt)[.tilt], [605, 704 - 84, 240, 84]))
    #expect(Self.near(w.corner, [609, 34, 232, 51]))
    #expect(!w.cornerUnder)
    let skip = w.skip(safe: safe)
    #expect(skip.under && skip.top == 108) // under the strip, clear of the corner's row
    #expect(Self.near(w.verdict(size: size).box, [216.5, 638, 420, 74]))
  }

  /// A big iPad with the bar at the left: the verdict beside the strip, centred on the
  /// pitch, SKIP in its corner.
  @Test func aBigIPad() {
    let size = CGSize(width: 1376, height: 1032), safe = ScreenInsets(top: 24, left: 0, bottom: 20, right: 0)
    let w = MatchLook.wide(size: size, safe: safe, side: .left, stripHeight: 66)
    #expect(Self.near(w.header, [416.96, 34, 372, 66]))
    #expect(Self.near(w.minimap, [292, 34, 116.96, 228.07]))
    #expect(Self.near(w.steps, [18, 42, 244, 66]))
    #expect(Self.near(w.dial, [92, 122, 96, 520]))
    #expect(Self.near(w.plates.column, [18, 940, 180, 52]))
    #expect(abs(w.plates.ceiling - 270.07) < 0.01)
    #expect(Self.near(w.plates.plates(open: .arc)[.arc], [288, 992 - 300, 86, 300]))
    #expect(!w.skip(safe: safe).under)
    let v = w.verdict(size: size)
    #expect(!v.foot)
    #expect(Self.near(v.box, [796.96, 34, 419.04, 66])) // short of the bot's buttons
  }

  /// An iPad on its side: the strip's row holds the verdict or SKIP, not both (the words
  /// "1 DOWN" lay under the bot's buttons, 2026-12-24).
  @Test func theVerdictKeepsClearOfSkip() {
    for width in stride(from: CGFloat(1000), through: 1500, by: 10) {
      let size = CGSize(width: width, height: 834), safe = ScreenInsets(top: 24, left: 0, bottom: 20, right: 0)
      let w = MatchLook.wide(size: size, safe: safe, side: .right, stripHeight: 66), t = MatchLook.tune
      let v = w.verdict(size: size), skip = w.skip(safe: safe, width: t.skipRowW)
      guard !v.foot else { continue }
      let row = CGRect(x: w.pitchX1 - t.plateEdge - t.skipRowW, y: skip.top, width: t.skipRowW, height: 46)
      #expect(!row.intersects(v.box) && v.box.width >= t.verdictCompactW, "\(width)")
    }
  }

  /// The frame is fitted in the room beside the rail (the web's railFit).
  @Test func theFrameFitsBesideTheRail() {
    let size = CGSize(width: 956, height: 440)
    let room = MatchLook.fitRoom(size: size, safe: ScreenInsets(left: 62, right: 62), side: .left)
    let p = PitchProjection(size: size, camera: Self.camera, letterbox: true, room: room)
    #expect(abs(p.k - 1.645) < 1e-9)
    #expect(abs(p.origin.x - 298) < 1e-9)
    #expect(abs(p.origin.y - 22.6) < 1e-9)
  }

  static let camera = Camera(
    px: 0, py: -1, pz: 1, fx: 0, fy: 1, fz: 0, rx: 1, ry: 0, rz: 0, ux: 0, uy: 0, uz: 1, f: 1, cx: 200, cy: 120,
    lx: nil, ly: nil, lz: nil, kind: "aim")

  /// Baseball's scoreboard on a phone on its side (the web's layout.test.mjs says the same):
  /// the frame keeps its foot and shrinks until the far line stands under the board.
  @Test func theFarLineStandsUnderTheScoreboard() {
    func fit(_ w: Double, _ h: Double, board: Double?, line: Double) -> PitchProjection {
      PitchProjection(size: CGSize(width: w, height: h), camera: Self.camera, anchorY: line, board: board)
    }
    for (w, h) in [(844.0, 390.0), (932.0, 430.0), (667.0, 375.0)] {
      let p = fit(w, h, board: 132, line: 40)
      #expect(Double(p.origin.y) + 40 * p.k >= 132 + 18)
      #expect(abs(Double(p.origin.y) + 240 * p.k - h) < 1e-6)
      #expect(abs(Double(p.origin.x) + 200 * p.k - w / 2) < 1e-6)
    }
    // an inkast's aim has the line higher still
    let inkast = fit(844, 390, board: 116, line: 14)
    #expect(Double(inkast.origin.y) + 14 * inkast.k >= 116 + 14)
    // clear already, upright, or a tall wide window: the picture is not made smaller
    for (w, h, board, line) in [(844.0, 390.0, 60.0, 96.0), (390, 844, 132, 40), (1280, 768, 132, 40)] {
      #expect(fit(w, h, board: board, line: line).k == fit(w, h, board: nil, line: line).k)
    }
  }
}

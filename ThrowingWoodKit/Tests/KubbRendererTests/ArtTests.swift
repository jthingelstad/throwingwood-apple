import Foundation
import Testing

@testable import KubbRenderer
@testable import KubbEngine
@testable import KubbPitch

/// The avatars and badge icons (2.1.2): the web's src/ui/art.js, tests/ui/art.test.mjs.
@Suite struct ArtTests {
  @Test func theArtIsThere() {
    #expect(Art.avatars.count == 28)
    #expect(Art.badgeIds.count == 73)  // the engine's 21 at three levels, and the served ten (3.0)
    #expect(Art.sizes == [64, 128, 256, 512])
  }

  @Test func everyBadgeOfTheEngineHasItsThreeLevels() throws {
    let engine = try Engine(appVersion: "0.0-test")
    let list = try JSONNode.parse(try engine.call("badges.list", json: "{}"))
    let ids = (list["badges"]?.items ?? []).compactMap { $0["id"]?.string }
    #expect(ids.count == 21)
    for id in ids {
      for level in ["beginner", "club", "pro"] { #expect(Art.badgeIds.contains("\(id)-\(level)"), "\(id)-\(level)") }
    }
    // drawn by the engine this build plays, to its patch: a patch changes no piece or
    // scene (3.0.3 only named bots; the web renders the art again on a minor)
    #expect(Engine.majorMinor(Art.engine) == Engine.majorMinor(engine.engineVersion))
  }

  @Test func aCardsKingIsAnAvatar() {
    #expect(Art.avatarId("mars-kubb") == "mars-kubb")
    #expect(Art.avatarId("night") == "night-king")  // a card from before the 28
    #expect(Art.avatarId("nowhere") == "day-king")
    #expect(Art.avatarId(nil) == "day-king")
    #expect(Art.avatarName("night") == "Camping king")
    #expect(Art.avatarName("neon-kubb-b") == "Techno kubb B")
    #expect(Art.avatarName("day-baton") == "Park baton")
    #expect(Art.avatarName("nowhere") == nil)
  }

  @Test func thePickerIsRowsOfThreeWithTechnoLast() {
    let all = Art.avatarChoices
    #expect(all.count == 28)
    for i in stride(from: 0, to: 24, by: 3) {
      #expect(all[i..<i + 3].map { $0.id.split(separator: "-")[1] } == ["king", "kubb", "baton"])
    }
    // the web's #410: Techno last, its two kubbs side by side
    #expect(all[24...].map(\.name) == ["Techno king", "Techno kubb A", "Techno kubb B", "Techno baton"])
  }

  /// The chip, everywhere it is drawn, at 2x and 3x: never a file smaller than its place.
  @Test func theChipIsNeverEnlarged() throws {
    for scale: CGFloat in [1, 2, 3] {
      for points: CGFloat in [22, 34, 36, 38, 40, 44, 64, 72] {
        let c = try #require(Art.chip(points: points, scale: scale))
        #expect(CGFloat(c.width) >= points * scale, "\(points) at \(scale)x")
      }
      for points: CGFloat in [16, 22, 26] {
        let c = try #require(Art.chip(.inline, points: points, scale: scale))
        #expect(CGFloat(c.width) >= points * scale, "\(points) at \(scale)x, beside a price")
      }
    }
    #expect(Art.chip(points: 72, scale: 3)?.width == 288)
    #expect(Art.chip(points: 22, scale: 3)?.width == 72)
  }

  @Test func theSmallestFileThatCovers() throws {
    #expect(Art.size(for: 32 * 3) == 128)
    #expect(Art.size(for: 148 * 3) == 512)
    #expect(Art.size(for: 2000) == 512)
    let a = try #require(Art.avatar("mars-kubb", points: 64, scale: 3))
    #expect(a.width == 256)
    let b = try #require(Art.badge("double", level: "club", points: 52, scale: 2))
    #expect(b.width == 128)
    #expect(Art.badge("newerBadge", level: "club", points: 52, scale: 2) == nil)
  }

  /// A bot's avatar by its level (3.0, web #403): the club bot's for a level the art lacks;
  /// a guest's face is the Park king (greyed by the view).
  @Test func aBotHasItsLevelsAvatar() throws {
    #expect(Art.botIds == ["bot-beginner", "bot-club", "bot-pro"])
    for level in ["beginner", "club", "pro"] {
      #expect(Art.bot(level, points: 24, scale: 3) != nil)
    }
    #expect(Art.bot("kid", points: 24, scale: 3) != nil)
    #expect(Art.bot(nil, points: 24, scale: 3) != nil)
    #expect(Art.face(.guest, points: 24, scale: 3) != nil)
    #expect(Art.face(.card(king: "beach-king"), points: 24, scale: 3) != nil)
  }
}

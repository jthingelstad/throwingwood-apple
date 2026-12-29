import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import KubbPitch
@testable import KubbRenderer

/// The modes on Home (the web's tests/modes/home.test.mjs and locked.test.mjs, where they
/// speak of the same things).
@Suite(.ownSaves) struct HomeModesTests {
  @MainActor private func with(_ body: (UserDefaults, ModeAccess) throws -> Void) throws {
    let suite = "home-modes-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let api = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0", session: MemoryAccountSession())
    try body(defaults, ModeAccess(api: api, defaults: defaults))
  }

  @Test func theWebsOrderAndArt() throws {
    let art = try #require(HomeArt.manifest)
    #expect(art.modes.map(\.id) == [HomeMode.kubb] + ModeAccess.modes)
    #expect(art.look.dim == 0.38 && art.look.saturation == 0.8 && art.look.fade == 0.35)
    #expect(art.look.tall == 0.69 && art.look.fadeFrom == 0.59)
    for mode in art.modes {
      #expect(HomeArt.picture(mode.id, scenery: false)?.size == CGSize(width: 300, height: 225))
      #expect(HomeArt.picture(mode.id, scenery: true)?.size == CGSize(width: 1500, height: 1000))
      // drawn at the size asked for, a television's too
      let picture = try #require(HomeArt.mode(mode.id, pixels: 960))
      #expect(picture.width == 960 && picture.height == 720)
      let tall = try #require(HomeArt.scenery(mode.id, size: CGSize(width: 90, height: 200)))
      #expect(tall.width == 90 && tall.height == 200)
      // a tall screen's foot is the base colour alone
      let foot = try #require(pixel(tall, x: 45, y: 190)), base = try #require(HomeArt.base(mode.id)?.components)
      for i in 0..<3 { #expect(abs(foot[i] - base[i]) < 0.02, "\(mode.id)") }
    }
  }

  private func pixel(_ image: CGImage, x: Int, y: Int) -> [CGFloat]? {
    var bytes = [UInt8](repeating: 0, count: 4)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let cg = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    cg.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
    return bytes.map { CGFloat($0) / 255 }
  }

  /// Every picture as a browser draws the same file (Fixtures/home-art, by Chromium): a path
  /// left out, a wrong colour or a shape out of place is a share of pixels far off.
  @Test func drawnAsTheBrowserDrawsThem() throws {
    let folder = try #require(Bundle.module.url(forResource: "home-art", withExtension: nil, subdirectory: "Fixtures"))
    let modes = try #require(HomeArt.manifest).modes.map(\.id)
    #expect(modes.count == 4)
    for id in modes {
      for scenery in [false, true] {
        let name = scenery ? id + "-scenery" : id
        let source = try #require(CGImageSourceCreateWithURL(folder.appending(path: name + ".png") as CFURL, nil), "\(name)")
        let browser = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let ours = try #require(HomeArt.picture(id, scenery: scenery)?.image(pixels: browser.width), "\(name)")
        #expect(ours.width == browser.width && ours.height == browser.height, "\(name)")
        let a = try #require(bytes(ours)), b = try #require(bytes(browser))
        try #require(a.count == b.count)
        var total = 0, far = 0
        for i in a.indices {
          let off = abs(Int(a[i]) - Int(b[i]))
          total += off
          if off > 64 { far += 1 }
        }
        // the edges differ a little, as two programs smooth them
        let mean = Double(total) / Double(a.count), share = Double(far) / Double(a.count)
        #expect(mean < 1.5 && share < 0.004, "\(name): mean \(mean), far off \(share)")
      }
    }
  }

  private func bytes(_ image: CGImage) -> [UInt8]? {
    var all = [UInt8](repeating: 0, count: image.width * image.height * 4)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let cg = CGContext(data: &all, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                         space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    cg.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return all
  }

  /// The Speedway's shadows are see-through: the system's own SVG drawing makes them black.
  @Test func aFillKeepsItsAlpha() throws {
    let art = try #require(VectorArt(svg: Data(##"<svg viewBox="0 0 10 10"><rect x="0" y="0" width="10" height="10" fill="#ffffff"/><g transform="translate(5 0) scale(0.5)"><path fill="#00000080" d="M0 0H10V20H0Z"/></g></svg>"##.utf8)))
    let image = try #require(art.image(pixels: 10))
    #expect(try #require(pixel(image, x: 2, y: 5))[0] == 1)
    #expect(abs(try #require(pixel(image, x: 7, y: 5))[0] - 0.5) < 0.02)
  }

  /// A file with something this does not draw is no picture, never a wrong one.
  @Test(arguments: [#"<circle cx="1" cy="1" r="1"/>"#, #"<path d="M0 0A1 1 0 0 1 2 2"/>"#, #"<path d="M0 0l1 1"/>"#,
                    #"<rect width="1" height="1" fill="red"/>"#, #"<rect width="1" height="1" opacity="0.5"/>"#,
                    #"<g transform="skewX(4)"><rect width="1" height="1"/></g>"#])
  func whatItCannotDraw(_ part: String) {
    #expect(VectorArt(svg: Data("<svg viewBox=\"0 0 4 4\">\(part)</svg>".utf8)) == nil)
  }

  @Test @MainActor func roundTheEndBothWays() throws {
    try with { defaults, access in
      access.finished()
      let modes = HomeModes.list(access: access, player: nil, defaults: defaults)
      #expect(modes.map(\.id) == ["kubb", "baseball", "power", "speed"])
      #expect(modes.allSatisfy { !$0.locked && !$0.resumeOnly })
      #expect(modes.filter(\.beta).map(\.id) == ["power"])
      #expect(HomeModes.beside("kubb", by: -1, in: modes)?.id == "speed")
      #expect(HomeModes.beside("speed", by: 1, in: modes)?.id == "kubb")
      #expect(HomeModes.beside("baseball", by: 1, in: modes)?.id == "power")
      #expect(HomeModes.beside("golf", by: 1, in: modes)?.id == "baseball")
      #expect(HomeModes.beside("kubb", by: 1, in: []) == nil)
    }
  }

  @Test @MainActor func aSwipeIsSidewaysAndFarEnough() {
    #expect(HomeModes.step(swipe: CGSize(width: -40, height: 10)) == 1)
    #expect(HomeModes.step(swipe: CGSize(width: 40, height: 10)) == -1)
    #expect(HomeModes.step(swipe: CGSize(width: -39, height: 0)) == nil)
    #expect(HomeModes.step(swipe: CGSize(width: -60, height: 60)) == nil)
  }

  @Test @MainActor func theModePickedIsKeptAndALockedOneOnlyLookedAt() throws {
    try with { defaults, access in
      var modes = HomeModes.list(access: access, player: nil, defaults: defaults)
      #expect(modes.dropFirst().allSatisfy(\.locked) && !modes[0].locked)
      let pick = HomeModePick(defaults: defaults)
      #expect(pick.shown(in: modes).isKubb)
      pick.choose(modes[2])
      #expect(pick.shown(in: modes).id == "power")
      // the next visit starts on Kubb
      #expect(HomeModePick(defaults: defaults).shown(in: modes).isKubb)
      // they open while it is looked at: it is the one picked
      access.finished()
      modes = HomeModes.list(access: access, player: nil, defaults: defaults)
      pick.opened(modes)
      #expect(pick.shown(in: modes).id == "power")
      #expect(HomeModePick(defaults: defaults).shown(in: modes).id == "power")
      // paused: Kubb, and back when the pause is over
      access.update(Data(#"{"engine":"4.1","public":[],"disabled":["power"],"beta":[]}"#.utf8))
      let paused = HomeModes.list(access: access, player: nil, defaults: defaults)
      #expect(paused.map(\.id) == ["kubb", "baseball", "speed"])
      #expect(pick.shown(in: paused).isKubb)
      #expect(pick.shown(in: modes).id == "power")
      pick.choose(modes[0])
      #expect(HomeModePick(defaults: defaults).shown(in: modes).isKubb)
    }
  }

  @Test @MainActor func allPausedLeavesHomeWithoutModes() throws {
    try with { defaults, access in
      access.finished()
      access.update(Data(#"{"engine":"4.1","public":[],"disabled":["baseball","power","speed"],"beta":[]}"#.utf8))
      #expect(HomeModes.list(access: access, player: nil, defaults: defaults).isEmpty)
      #expect(HomeModePick(defaults: defaults).shown(in: []).isKubb)
      // but for one with a pitch this player was on: that game only
      defaults.set("k7mpq2rstwxy", forKey: "com.throwingwood.modes.power.123")
      let player = Account(id: "123", email: "local@test.invalid", newsletter: false, card: nil)
      let modes = HomeModes.list(access: access, player: player, defaults: defaults)
      #expect(modes.map(\.id) == ["kubb", "power"] && modes[1].resumeOnly && !modes[1].locked)
      #expect(modes[1].go == "RESUME" && modes[1].versus("club") == "Your game is waiting")
    }
  }

  @Test @MainActor func aModesLevelIsItsOwn() throws {
    try with { defaults, _ in
      #expect(HomeModes.level("power", defaults: defaults) == "beginner")
      HomeModes.setLevel("pro", for: "power", defaults: defaults)
      #expect(HomeModes.level("power", defaults: defaults) == "pro")
      #expect(HomeModes.level("speed", defaults: defaults) == "beginner")
      HomeModes.setLevel("kid", for: "speed", defaults: defaults)
      #expect(HomeModes.level("speed", defaults: defaults) == "beginner")
    }
  }

  @Test func theCardsWords() {
    #expect(HomeMode(id: "baseball").versus("beginner") == "You vs Beginner Bot")
    #expect(HomeMode(id: "power").versus("pro") == "Kubb with power\u{a0}· you vs Pro Bot")
    #expect(HomeMode(id: "speed").versus("club") == "King Race or Kubb 99\u{a0}· you vs Club Bot")
    #expect(HomeMode(id: "baseball").go == "PLAY BALL" && HomeMode(id: "speed").go == "PLAY")
    #expect(HomeMode(id: "power", beta: true).status(shown: true) == "Preview")
    #expect(HomeMode(id: "speed").status(shown: true) == "PLAYING NOW")
    #expect(HomeMode(id: "speed", locked: true).status(shown: true) == ModeLaunch.lockedLine)
  }
}

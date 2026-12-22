import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import KubbPitch

/// The badges' pictures from the site, kept on the device (`BadgeArt`): a fake site and a
/// clock moved by hand, never the network.
@Suite @MainActor struct BadgeArtTests {
  /// The site: what it answers now, and every ask it was sent.
  private final class Site: @unchecked Sendable {
    private let lock = NSLock()
    private var answer: BadgeArt.Answer?
    private var log: [(path: String, tag: String?)] = []
    private var gate: AsyncStream<Void>?

    var asks: [(path: String, tag: String?)] { lock.withLock { log } }
    /// Nil: no answer comes (offline).
    func says(_ a: BadgeArt.Answer?) { lock.withLock { answer = a } }
    func serves(_ data: Data, tag: String?) { says(.init(status: 200, tag: tag, data: data)) }
    /// Every answer waits until the stream ends.
    func holds(_ g: AsyncStream<Void>) { lock.withLock { gate = g } }

    var fetch: BadgeArt.Fetch {
      { url, tag in
        let gate = self.lock.withLock {
          self.log.append((url.path, tag))
          return self.gate
        }
        if let gate { for await _ in gate {} }
        guard let a = self.lock.withLock({ self.answer }) else { throw URLError(.notConnectedToInternet) }
        return a
      }
    }
  }

  private final class Clock { var t = Date(timeIntervalSince1970: 1_800_000_000) }

  /// A device: its folder outlives a launch (`launch` opens the store again).
  @MainActor private final class Device {
    let site = Site()
    let clock = Clock()
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "badge-art-test-\(UUID().uuidString)", directoryHint: .isDirectory)
    func launch(app: String = "3.3.0 (1)", disk: Int = BadgeArt.maxDisk) -> BadgeArt {
      let clock = clock
      return BadgeArt(
        site: { URL(string: "http://127.0.0.1:4322")! }, folder: folder, app: app, disk: disk, fetch: site.fetch,
        now: { clock.t })
    }
    func pass(_ seconds: TimeInterval) { clock.t += seconds }
    var files: [String] {
      ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".png") }
    }
    deinit { try? FileManager.default.removeItem(at: folder) }
  }

  private static let day: TimeInterval = 24 * 60 * 60
  private let path = "/art/badges/double-club-256.png"

  /// A flat picture in a shade, `width` by `height`.
  private static func png(_ shade: CGFloat, _ width: Int = 64, _ height: Int? = nil) -> Data {
    let ctx = CGContext(
      data: nil, width: width, height: height ?? width, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(red: shade, green: shade, blue: shade, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height ?? width))
    let out = NSMutableData()
    let to = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(to, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(to)
    return out as Data
  }

  /// The red of a picture's first pixel, 0 to 255: which picture it is.
  private func shade(_ image: CGImage?) -> Int? {
    guard let image else { return nil }
    var pixel = [UInt8](repeating: 0, count: 4)
    let ctx = CGContext(
      data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    ctx?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return Int(pixel[0])
  }

  @Test func theFirstShowHasNoCopyAndTheAnswerIsSwappedInAndKept() async {
    let d = Device()
    d.site.serves(Self.png(1), tag: #""one""#)
    let art = d.launch()
    let picture = art.picture(path)
    #expect(picture.image == nil, "the app's own is drawn")
    #expect(d.site.asks.isEmpty, "drawing asks nothing")
    await art.ask(path)
    #expect(d.site.asks.map(\.path) == [path])
    #expect(d.site.asks[0].tag == nil)
    #expect(shade(picture.image) == 255, "the same picture, observed by its views")

    // the next launch, offline: there at once
    d.site.says(nil)
    #expect(shade(d.launch().picture(path).image) == 255)
    #expect(d.site.asks.count == 1)
  }

  @Test func a304KeepsTheCopy() async {
    let d = Device()
    d.site.serves(Self.png(1), tag: #""one""#)
    await d.launch().ask(path)
    d.pass(Self.day)
    d.site.says(.init(status: 304, tag: #""one""#, data: Data()))
    let art = d.launch()
    await art.ask(path)
    #expect(d.site.asks.last?.tag == #""one""#)
    #expect(shade(art.picture(path).image) == 255)
    // and it counts as that day's ask
    await d.launch().ask(path)
    #expect(d.site.asks.count == 2)
  }

  @Test func aChangedPictureTakesTheOldOnesPlace() async {
    let d = Device()
    d.site.serves(Self.png(1), tag: #""one""#)
    let art = d.launch()
    await art.ask(path)
    let picture = art.picture(path)
    d.pass(Self.day)
    d.site.serves(Self.png(0), tag: #""two""#)
    await art.ask(path)
    #expect(shade(picture.image) == 0)
    #expect(d.files.count == 1, "the old file is gone")
    d.pass(Self.day)
    let next = d.launch()
    #expect(shade(next.picture(path).image) == 0)
    await next.ask(path)
    #expect(d.site.asks.last?.tag == #""two""#)
  }

  @Test func badAnswersLeaveWhatIsDrawn() async {
    let good = Self.png(0.5, 512)
    let bad: [(String, BadgeArt.Answer)] = [
      ("not a picture", .init(status: 200, tag: "x", data: Data("<html>".utf8))),
      ("empty", .init(status: 200, tag: "x", data: Data())),
      ("cut short", .init(status: 200, tag: "x", data: good.prefix(good.count / 2))),
      ("too large a file", .init(status: 200, tag: "x", data: good + Data(count: BadgeArt.maxBytes))),
      ("not square", .init(status: 200, tag: "x", data: Self.png(0, 64, 32))),
      ("too many pixels", .init(status: 200, tag: "x", data: Self.png(0, 2048))),
      ("not found", .init(status: 404, tag: "x", data: good)),
      ("an error", .init(status: 500, tag: nil, data: good)),
    ]
    for (what, answer) in bad {
      let d = Device()
      // with no copy, still none
      d.site.says(answer)
      let first = d.launch()
      await first.ask(path)
      #expect(first.picture(path).image == nil, "\(what)")
      #expect(d.files.isEmpty, "\(what)")
      // with one, it and its tag stay
      d.pass(Self.day)
      d.site.serves(Self.png(1), tag: #""one""#)
      await first.ask(path)
      d.pass(Self.day)
      d.site.says(answer)
      await first.ask(path)
      #expect(shade(first.picture(path).image) == 255, "\(what)")
      d.pass(Self.day)
      let next = d.launch()
      #expect(shade(next.picture(path).image) == 255, "\(what)")
      await next.ask(path)
      #expect(d.site.asks.last?.tag == #""one""#, "\(what)")
    }
  }

  @Test func offlineChangesNothingAndIsTriedAgainInHalfAnHour() async {
    let d = Device()
    d.site.says(nil)
    let art = d.launch()
    await art.ask(path)
    await art.ask(path)
    #expect(art.picture(path).image == nil)
    #expect(d.site.asks.count == 1)
    d.pass(BadgeArt.retry)
    d.site.serves(Self.png(1), tag: "a")
    await art.ask(path)
    #expect(shade(art.picture(path).image) == 255)
  }

  @Test func aPictureIsAskedForOnceADayAcrossLaunches() async {
    let d = Device()
    d.site.serves(Self.png(1), tag: "a")
    await d.launch().ask(path)
    d.pass(Self.day - 1)
    let art = d.launch()
    await art.ask(path)
    #expect(d.site.asks.count == 1)
    // another size is another picture
    await art.ask("/art/badges/double-club-64.png")
    #expect(d.site.asks.count == 2)
    d.pass(1)
    await art.ask(path)
    #expect(d.site.asks.count == 3)
    // a clock set back does not stop it for good
    d.pass(-10 * Self.day)
    await art.ask(path)
    #expect(d.site.asks.count == 4)
  }

  @Test func aNewBuildDropsTheCopies() async {
    let d = Device()
    d.site.serves(Self.png(1), tag: "a")
    await d.launch().ask(path)
    let next = d.launch(app: "3.3.0 (2)")
    #expect(next.picture(path).image == nil, "the new build's own is drawn")
    #expect(d.files.isEmpty)
    await next.ask(path)
    #expect(d.site.asks.count == 2)
    #expect(d.site.asks.last?.tag == nil, "asked for whole")
  }

  @Test func twoViewsOfOnePictureShareAnAsk() async {
    let d = Device()
    d.site.serves(Self.png(1), tag: "a")
    let (gate, open) = AsyncStream<Void>.makeStream()
    d.site.holds(gate)
    let art = d.launch()
    let one = Task { await art.ask(path) }
    let two = Task { await art.ask(path) }
    while d.site.asks.isEmpty { await Task.yield() }
    // the first view goes: the ask is the other's too
    one.cancel()
    for _ in 0..<20 { await Task.yield() }
    open.finish()
    await one.value
    await two.value
    #expect(d.site.asks.count == 1)
    #expect(art.picture(path) === art.picture(path))
    #expect(shade(art.picture(path).image) == 255)
  }

  @Test func aBadgeTheAppLacksIsHadFromTheListsPath() async throws {
    let list = try #require(
      BadgeList(
        json: #"{"v":1,"badges":[{"id":"moonKubb","kind":"play","family":"night","name":"Moon kubb","words":"New.","levels":{"one":1},"icon":"/art/badges/moonKubb-{level}-{size}.png"}]}"#
      ))
    let path = try #require(list.iconPath("moonKubb", level: "one", px: 156))
    let d = Device()
    d.site.serves(Self.png(1), tag: "a")
    let art = d.launch()
    await art.ask(path)
    #expect(d.site.asks.map(\.path) == [path])
    #expect(shade(art.picture(path).image) == 255)
  }

  @Test func aSpoiledCopyIsAsIfNeverHad() async throws {
    let d = Device()
    d.site.serves(Self.png(1), tag: "a")
    await d.launch().ask(path)
    try Data("spoiled".utf8).write(to: d.folder.appending(path: try #require(d.files.first)))
    let art = d.launch()
    #expect(art.picture(path).image == nil)
    await art.ask(path)
    #expect(d.site.asks.last?.tag == nil)
    #expect(shade(art.picture(path).image) == 255)
  }

  @Test func theCopiesAreBoundedTheOldestShownGoFirst() async {
    let d = Device()
    let data = Self.png(1)
    d.site.serves(data, tag: "a")
    let art = d.launch(disk: data.count * 2)
    let paths = ["a", "b", "c"].map { "/art/badges/\($0)-one-64.png" }
    for p in paths {
      await art.ask(p)
      d.pass(1)
    }
    #expect(d.files.count == 2)
    #expect(art.picture(paths[0]).image != nil, "still drawn while the app runs")
    let next = d.launch(disk: data.count * 2)
    #expect(paths.map { next.picture($0).image != nil } == [false, true, true])
    // the one let go was asked for today
    await next.ask(paths[0])
    #expect(d.site.asks.count == 3)
  }
}

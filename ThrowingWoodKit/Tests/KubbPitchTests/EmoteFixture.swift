import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@testable import KubbPitch

/// A small emotes catalog in the served shape (the real one is
/// Fixtures/emotes-catalog.json): the free eight, three to buy (a Beginner, a Pro, a flag)
/// and the shells, beside the site's 127.0.0.1 address. Never production's.
enum EmoteFixture {
  static let free = ["crying-baton", "laughing-kubb", "my-bad", "crown-tip", "pitch-wave", "close-one", "heartwood", "ready"]
  static let paid = ["side-eye-king", "on-fire", "flag-se"]
  static let url = URL(string: "http://127.0.0.1:4322/art/emotes/catalog.json")!

  /// `tiered`: the catalog as the site serves it since the bubbles' outlines: the
  /// tail-free `collection` bubble and `bubbleShellsByTier` (Club and Pro outlined).
  static func json(revision: String = "aaaaaaaaaaaa", extra: [String] = [], tiered: Bool = false) -> String {
    var rows: [String] = []
    for (i, id) in free.enumerated() {
      rows.append(row(id, n: [1, 3, 4, 5, 6, 7, 8, 14][i], tier: "beginner", free: true))
    }
    rows.append(row("side-eye-king", n: 2, tier: "beginner"))
    rows.append(row("on-fire", n: 10, tier: "pro"))
    rows.append(row("flag-se", n: 67, tier: nil, flag: true))
    rows += extra
    return """
      {"schemaVersion":1,"catalogRevision":"\(revision)","artboard":{"width":164,"height":124},
      "playback":{"durationMs":2500},"bubbleRect":{"x":16,"y":28,"width":80,"height":68},
      "bubbleShells":{"opponent":"bubbles/bubble-opponent.png","you":"bubbles/bubble-you.png","spectator":"bubbles/bubble-spectator.png"\(tiered ? Self.tiers : "")},
      "button":{"asset":"button.png","accessibleName":"Emotes","width":120,"height":108,"scale":3},
      "emotes":[\(rows.joined(separator: ","))]}
      """
  }

  /// The plain collection bubble, then the tier map (Beginner's the plain ones, Club's
  /// and Pro's their own; Club's without a collection bubble of its own).
  static let tiers = """
    ,"collection":"bubbles/bubble-collection.png"},"bubbleShellsByTier":{\
    "beginner":{"opponent":"bubbles/bubble-opponent.png","you":"bubbles/bubble-you.png","spectator":"bubbles/bubble-spectator.png","collection":"bubbles/bubble-collection.png"},\
    "club":{"opponent":"bubbles/bubble-opponent-club.png","you":"bubbles/bubble-you-club.png","spectator":"bubbles/bubble-spectator-club.png"},\
    "pro":{"opponent":"bubbles/bubble-opponent-pro.png","spectator":"bubbles/bubble-spectator-pro.png","collection":"bubbles/bubble-collection-pro.png"}
    """

  static func row(_ id: String, n: Int, tier: String?, free: Bool = false, flag: Bool = false, ms: Int = 2500) -> String {
    let hash = String(repeating: String(n % 10), count: 12)
    return """
      {"id":"\(id)","n":\(n),"name":"\(id.capitalized)","collection":"\(flag ? "country-flags" : "reactions")",\
      "tier":\(tier.map { "\"\($0)\"" } ?? "null"),"defaultAvailable":\(free),\
      "asset":"animations/\(id).\(hash).png","still":"stills/\(id).\(hash).png","durationMs":\(ms)}
      """
  }

  static func catalog(tiered: Bool = false) -> EmoteCatalog { EmoteCatalog.read(json(tiered: tiered), url: url)! }

  /// An APNG of `frames` solid frames, 1/24 s each (an emote's animation, small).
  static func apng(frames: Int = 3, size: Int = 8) -> Data {
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, frames, nil)!
    CGImageDestinationSetProperties(
      dest, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 1]] as CFDictionary)
    for i in 0..<frames {
      let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      ctx.setFillColor(CGColor(red: CGFloat(i) / CGFloat(max(1, frames - 1)), green: 0.5, blue: 0.2, alpha: 1))
      ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
      CGImageDestinationAddImage(
        dest, ctx.makeImage()!,
        [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: 1.0 / 24]] as CFDictionary)
    }
    CGImageDestinationFinalize(dest)
    return data as Data
  }
}

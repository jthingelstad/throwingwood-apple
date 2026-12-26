import CoreGraphics
import Foundation
import ImageIO
import KubbPitch
import Observation

/// A mode as Home shows it, Kubb the first (the web's src/ui/look/modes.jsx and each
/// mode's `home`; its docs/MODES.md "Home").
public struct HomeMode: Identifiable, Equatable, Sendable {
  public static let kubb = "kubb"
  public let id: String
  /// A brand-new player's: looked at, not opened.
  public var locked = false
  /// Paused with a game under way in it: that game only.
  public var resumeOnly = false
  public var beta = false
  public var isKubb: Bool { id == Self.kubb }

  public init(id: String, locked: Bool = false, resumeOnly: Bool = false, beta: Bool = false) {
    self.id = id
    self.locked = locked
    self.resumeOnly = resumeOnly
    self.beta = beta
  }

  public var name: String {
    switch id {
    case "baseball": "Baseball Kubb"
    case "power": "Power Kubb"
    case "speed": "Speed Kubb"
    case PitchGame.many: "Kubb 99"
    default: "Kubb"
    }
  }
  public var line: String {
    switch id {
    case "baseball": gameText("Innings and runs")
    case "power": gameText("Earn power, spend it")
    case "speed": gameText("Race to the king")
    case PitchGame.many: gameText("Last one standing of eight")
    default: gameText("The standard game")
    }
  }
  public var about: String {
    switch id {
    case "baseball": gameText("Six to nine innings. Every base kubb is a run.")
    case "power": gameText("Every kubb you topple earns power. Spend it on a move for your next baton.")
    case "speed": gameText("Race the other player down your own pitch: five kubbs, then the king.")
    default: gameText("Scenes, wind and stacking.")
    }
  }
  /// Where it is played: its card's title.
  public var place: String {
    switch id {
    case "baseball": gameText("Ballpark")
    case "power": gameText("The Forge")
    case "speed": gameText("Speedway")
    default: gameText("Backyard")
    }
  }
  /// The wide Home's large line; nil for the usual hello.
  public var hello: String? { id == "baseball" && !locked ? gameText("Play ball!") : nil }
  /// The big button.
  public var go: String {
    resumeOnly ? gameText("RESUME") : id == "baseball" ? gameText("PLAY BALL") : gameText("PLAY")
  }
  /// The card's line: "Kubb with power · you vs Club Bot".
  public func versus(_ level: String) -> String {
    if resumeOnly { return gameText("Your game is waiting") }
    let said = gameText("you vs \(SeatWords.botName(level))")
    switch id {
    case "power": return gameText("Kubb with power") + "\u{a0}· " + said
    case "speed": return gameText("King Race or Kubb 99") + "\u{a0}· " + said
    default: return said.prefix(1).uppercased() + said.dropFirst()
    }
  }
  /// What the list of all modes says under it.
  public func status(shown: Bool) -> String {
    locked ? ModeLaunch.lockedLine : beta ? gameText("Preview") : shown ? gameText("PLAYING NOW") : ""
  }
}

public enum HomeModeWords {
  public static func region(_ name: String) -> String { gameText("Game mode: \(name). Use the arrow keys to change it") }
  public static func all(_ name: String) -> String { gameText("\(name). Show all modes") }
  public static func previous(_ name: String) -> String { gameText("Previous mode: \(name)") }
  public static func next(_ name: String) -> String { gameText("Next mode: \(name)") }
  public static var title: String { gameText("Choose a mode") }
  public static var sub: String { gameText("The same wood and the same throw, with different rules.") }
  public static var close: String { gameText("CLOSE") }
  public static var levels: String { gameText("Who do you play?") }
  public static var how: String { gameText("How it plays") }
  public static var howLine: String { gameText("What changes from Kubb") }
}

@MainActor public enum HomeModes {
  /// Every mode Home has, Kubb first; empty where there is only Kubb, and Home is as it was.
  public static func list(access: ModeAccess, player: Account?, defaults: UserDefaults = .standard) -> [HomeMode] {
    let rows = ModeLaunch.home(access: access, player: player, defaults: defaults)
    guard !rows.isEmpty else { return [] }
    return [HomeMode(id: HomeMode.kubb)] + rows.map { row in
      HomeMode(id: row.id, locked: row.locked, resumeOnly: !row.locked && !access.offers(row.id),
               beta: access.isBeta(row.id))
    }
  }

  /// The mode `by` steps from `id`, round the end.
  public static func beside(_ id: String, by step: Int, in modes: [HomeMode]) -> HomeMode? {
    guard !modes.isEmpty else { return nil }
    let at = modes.firstIndex { $0.id == id } ?? 0
    return modes[((at + step) % modes.count + modes.count) % modes.count]
  }

  /// A sideways swipe's step (the web's 40 px, more sideways than not): left is the next.
  public static func step(swipe: CGSize) -> Int? {
    guard abs(swipe.width) >= 40, abs(swipe.width) > abs(swipe.height) else { return nil }
    return swipe.width < 0 ? 1 : -1
  }

  // The computer's level in a mode: the one picked last.
  public static let levels = ["beginner", "club", "pro"]
  private static let levelsKey = "home.modeLevels"
  public static func level(_ id: String, defaults: UserDefaults = .standard) -> String {
    let kept = defaults.dictionary(forKey: levelsKey)?[id] as? String
    return kept.flatMap { levels.contains($0) ? $0 : nil } ?? "beginner"
  }
  public static func setLevel(_ level: String, for id: String, defaults: UserDefaults = .standard) {
    var all = defaults.dictionary(forKey: levelsKey) ?? [:]
    all[id] = level
    defaults.set(all, forKey: levelsKey)
  }
}

/// The mode Home shows, kept on this device. A locked one is only looked at: the next visit
/// starts on the one picked, and once the modes open it is the one picked.
@Observable @MainActor public final class HomeModePick {
  static let key = "home.mode"
  @ObservationIgnored private let defaults: UserDefaults
  private var picked: String?
  private var looking: String?

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    picked = defaults.string(forKey: Self.key)
  }

  /// As if `id` had been picked before.
  public convenience init(starting id: String, defaults: UserDefaults = .standard) {
    defaults.set(id, forKey: Self.key)
    self.init(defaults: defaults)
  }

  /// Kubb where the one picked is paused or not here; it is kept, for when it is back.
  public func shown(in modes: [HomeMode]) -> HomeMode {
    modes.first { $0.id == looking } ?? modes.first { $0.id == picked && !$0.locked } ?? HomeMode(id: HomeMode.kubb)
  }

  public func choose(_ mode: HomeMode) {
    looking = mode.locked ? mode.id : nil
    guard !mode.locked else { return }
    picked = mode.id
    defaults.set(mode.id, forKey: Self.key)
  }

  /// The modes have changed: one that opened while it was looked at is picked now.
  public func opened(_ modes: [HomeMode]) {
    if let mode = modes.first(where: { $0.id == looking }), !mode.locked { choose(mode) }
  }
}

/// The modes' pictures (`Art/home`, copied from the web by scripts/vendor-art.sh).
public enum HomeArt {
  struct Manifest: Decodable {
    struct File: Decodable { let file: String }
    struct Mode: Decodable {
      let id, base: String
      let art, scenery: File
    }
    let look: Look
    let modes: [Mode]
    /// The pictures beside Baseball's rules, in the page's order.
    let rules: [File]
  }
  /// The web's numbers on .lk-scenery: what lies over the picture and how much, its colour,
  /// the time from one to the next, and on a tall screen its share of the height and where
  /// it starts to fade into the base.
  public struct Look: Decodable, Sendable {
    public let dim, saturation, fade, tall, fadeFrom: Double
    let over: String
    public var overColor: CGColor { VectorArt.color(over) ?? CGColor(gray: 0, alpha: 1) }
  }

  static let manifest: Manifest? = {
    guard let url = Bundle.module.url(forResource: "home", withExtension: "json", subdirectory: "Art/home"),
      let data = try? Data(contentsOf: url) else { return nil }
    return try? JSONDecoder().decode(Manifest.self, from: data)
  }()
  public static let look = manifest?.look ?? Look(dim: 0, saturation: 1, fade: 0, tall: 1, fadeFrom: 1, over: "#000000")
  static func base(_ id: String) -> CGColor? { manifest?.modes.first { $0.id == id }.flatMap { VectorArt.color($0.base) } }

  static func rule(_ n: Int) -> CGImage? {
    guard let rules = manifest?.rules, rules.indices.contains(n),
      let url = Bundle.module.url(forResource: rules[n].file, withExtension: nil, subdirectory: "Art/home"),
      let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
  }

  static func picture(_ id: String, scenery: Bool) -> VectorArt? {
    guard let mode = manifest?.modes.first(where: { $0.id == id }) else { return nil }
    let name = (scenery ? mode.scenery : mode.art).file
    if let kept = pictures.object(forKey: name as NSString) { return kept }
    guard let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Art/home"),
      let data = try? Data(contentsOf: url), let art = VectorArt(svg: data) else { return nil }
    pictures.setObject(art, forKey: name as NSString)
    return art
  }
  private nonisolated(unsafe) static let pictures = NSCache<NSString, VectorArt>()
  private nonisolated(unsafe) static let images: NSCache<NSString, CGImage> = {
    let cache = NSCache<NSString, CGImage>()
    cache.totalCostLimit = 160 << 20
    return cache
  }()
  private static func kept(_ key: String, _ make: () -> CGImage?) -> CGImage? {
    if let image = images.object(forKey: key as NSString) { return image }
    guard let image = make() else { return nil }
    images.setObject(image, forKey: key as NSString, cost: image.bytesPerRow * image.height)
    return image
  }

  /// The mode's own picture, see-through, 4:3.
  public static func mode(_ id: String, pixels: Int) -> CGImage? {
    kept("\(id) \(pixels)") { picture(id, scenery: false)?.image(pixels: pixels) }
  }

  /// The scenery as it fills a screen of `size` pixels: all of it on a wide one; on a tall
  /// one from the top, then into its base colour.
  public static func scenery(_ id: String, size: CGSize) -> CGImage? {
    let wide = Int(size.width.rounded()), high = Int(size.height.rounded())
    guard wide > 0, high > 0, wide <= 8192, high <= 8192 else { return nil }
    return kept("\(id) \(wide)x\(high)") {
      guard let art = picture(id, scenery: true), let base = base(id), let space = CGColorSpace(name: CGColorSpace.sRGB),
        let cg = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                           bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
      cg.translateBy(x: 0, y: CGFloat(high))
      cg.scaleBy(x: 1, y: -1)
      let all = CGRect(x: 0, y: 0, width: wide, height: high)
      cg.setFillColor(base)
      cg.fill(all)
      let tall = high >= wide
      let box = CGSize(width: all.width, height: tall ? all.height * look.tall : all.height)
      let scale = max(box.width / art.size.width, box.height / art.size.height)
      let drawn = CGSize(width: art.size.width * scale, height: art.size.height * scale)
      cg.saveGState()
      cg.clip(to: CGRect(origin: .zero, size: box))
      cg.translateBy(x: (box.width - drawn.width) / 2, y: tall ? 0 : (box.height - drawn.height) / 2)
      art.draw(in: cg, size: drawn)
      cg.restoreGState()
      if tall, let clear = base.copy(alpha: 0), let fade = CGGradient(colorsSpace: space, colors: [clear, base] as CFArray, locations: nil) {
        cg.drawLinearGradient(fade, start: CGPoint(x: 0, y: all.height * look.fadeFrom),
                              end: CGPoint(x: 0, y: all.height * look.tall), options: .drawsAfterEndLocation)
      }
      return cg.makeImage()
    }
  }
}

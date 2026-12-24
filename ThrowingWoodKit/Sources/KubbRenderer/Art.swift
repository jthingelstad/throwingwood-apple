import CoreGraphics
import Foundation
import ImageIO
import KubbPitch

/// The avatars and badge icons (Throwing Wood 2.1.2; Jamie, 2026-12-09: renders of the
/// engine's own pieces and scenes, nothing drawn by hand). The web's public/art/, copied
/// byte for byte by `scripts/vendor-art.sh` into `Art/`: 28 avatars and 63 badge icons
/// (21 badges at Beginner, Club and Pro), each round with its ring built in, at 64, 128,
/// 256 and 512 px. The web's src/ui/art.js, function for function. The wood chip's pictures
/// (`chip`, the web's src/ui/chip-art.js) come the same way.
public enum Art {
  public struct Avatar: Sendable, Equatable {
    public let id, scene, piece: String
    /// Techno's two kubbs, "A" and "B"; nil for every other avatar.
    public let team: String?
  }

  struct Manifest: Decodable {
    struct Item: Decodable {
      let id: String
      let scene: String
      let piece: String?
      let team: String?
    }
    let engine: String
    let sizes: [Int]
    let avatars: [Item]
    /// (3.0, web #403) the bots' avatars, one per level: `bot-beginner`, `bot-club`, `bot-pro`.
    let bots: [Item]?
    let badges: [Item]
  }

  static let manifest: Manifest? = {
    guard let url = Bundle.module.url(forResource: "manifest", withExtension: "json", subdirectory: "Art"),
      let data = try? Data(contentsOf: url)
    else { return nil }
    return try? JSONDecoder().decode(Manifest.self, from: data)
  }()

  /// The engine the art was rendered from.
  public static var engine: String? { manifest?.engine }
  public static var sizes: [Int] { manifest?.sizes ?? [] }
  /// Every avatar, in the manifest's order (a scene's king, kubb and baton).
  public static let avatars: [Avatar] =
    (manifest?.avatars ?? []).map { Avatar(id: $0.id, scene: $0.scene, piece: $0.piece ?? "king", team: $0.team) }
  static let avatarIds = Set(avatars.map(\.id))
  static let avatarScenes = Set(avatars.map(\.scene))
  /// "bot-club": every bot avatar there is.
  public static let botIds = Set((manifest?.bots ?? []).map(\.id))
  /// "double-club": every badge icon there is.
  public static let badgeIds = Set((manifest?.badges ?? []).map(\.id))

  /// The avatar a card's `king` shows: an avatar's id, or a scene's (a card made before
  /// the 28) as that scene's king; anything else the Park king.
  public static func avatarId(_ king: String?) -> String {
    guard let king else { return "day-king" }
    if avatarIds.contains(king) { return king }
    if avatarScenes.contains(king), avatarIds.contains("\(king)-king") { return "\(king)-king" }
    return "day-king"
  }

  /// "Park king", "Techno kubb B", in the engine's scene names; nil for a `king` that is
  /// neither an avatar nor a scene.
  public static func avatarName(_ king: String?) -> String? {
    guard let king, avatarIds.contains(king) || avatarScenes.contains(king) else { return nil }
    let id = avatarId(king)
    guard let a = avatars.first(where: { $0.id == id }) else { return nil }
    let scene = SceneID.catalogue.first { $0.id == a.scene }?.name ?? a.scene
    // whole lines, not two words: "König (Schnee)", "Kubb (Techno) B" (the web's `PIECES`)
    let name = switch a.piece {
    case "king": gameText("\(scene) king")
    case "kubb": gameText("\(scene) kubb")
    case "baton": gameText("\(scene) baton")
    default: scene
    }
    return name + (a.team.map { " \($0)" } ?? "")
  }

  /// What the profile's picker offers, as (id, name): every avatar (Jamie, 2026-12-09:
  /// any avatar can be picked), a scene's king, kubb and baton to a row of three, and
  /// Techno's B kubb, the one fourth, last so the rows stay whole.
  public static var avatarChoices: [(id: String, name: String)] {
    // a scene's king, kubb and baton to a row of three; Techno, the one scene with two
    // kubbs, last with its kubbs side by side and its baton ending the grid (the web's
    // #410; QA 2026-12-10: B stood alone after Mars)
    let four = Set(avatars.filter { $0.team != nil }.map(\.scene))
    let order = avatars.filter { !four.contains($0.scene) } + avatars.filter { four.contains($0.scene) }
    return order.map { ($0.id, avatarName($0.id) ?? $0.id) }
  }

  /// The file's size for a picture `px` device pixels across: the smallest that covers it.
  public static func size(for px: CGFloat) -> Int {
    sizes.first { CGFloat($0) >= px } ?? sizes.last ?? 512
  }

  /// A card's avatar, `points` across at `scale`.
  public static func avatar(_ king: String?, points: CGFloat, scale: CGFloat) -> CGImage? {
    picture("avatars", avatarId(king), px: points * scale)
  }

  /// A bot's avatar at its level (3.0, the web's `botImg`): the club bot's for a level the
  /// art does not have.
  public static func bot(_ level: String?, points: CGFloat, scale: CGFloat) -> CGImage? {
    let id = botIds.contains("bot-\(level ?? "")") ? "bot-\(level!)" : "bot-club"
    return picture("bots", id, px: points * scale)
  }

  /// A face's picture (the web's `faceImg`): a card's avatar, a bot's, or for a guest the
  /// Park king, which the view greys.
  public static func face(_ face: PitchFace, points: CGFloat, scale: CGFloat) -> CGImage? {
    switch face {
    case .card(let king): avatar(king, points: points, scale: scale)
    case .bot(let level): bot(level, points: points, scale: scale)
    case .guest: avatar("day-king", points: points, scale: scale)
    }
  }

  /// A badge's icon at a level (beginner, club, pro), or nil for one the art does not
  /// have (a newer engine's badge).
  public static func badge(_ badge: String, level: String, points: CGFloat, scale: CGFloat) -> CGImage? {
    let id = "\(badge)-\(level)"
    return badgeIds.contains(id) ? picture("badges", id, px: points * scale) : nil
  }

  /// The wood chip's two drawings (the web's art/emotes/tools/build-chips.mjs): the chip
  /// with its inner ring, and the plainer one beside a price.
  public enum Chip: String, Sendable { case counter, inline }

  struct ChipIndex: Decodable {
    struct Size: Decodable {
      let asset: String
      let width: Int
    }
    struct Icon: Decodable {
      let id: String
      let sizes: [Size]
    }
    let icons: [Icon]
  }

  static let chips: [String: [ChipIndex.Size]] = {
    guard let url = Bundle.module.url(forResource: "index", withExtension: "json", subdirectory: "Art/chips"),
      let data = try? Data(contentsOf: url), let index = try? JSONDecoder().decode(ChipIndex.self, from: data)
    else { return [:] }
    return Dictionary(uniqueKeysWithValues: index.icons.map { ($0.id, $0.sizes.sorted { $0.width < $1.width }) })
  }()

  /// The wood chip, `points` across at `scale`: the smallest file that covers it.
  public static func chip(_ chip: Chip = .counter, points: CGFloat, scale: CGFloat) -> CGImage? {
    let sizes = chips[chip.rawValue] ?? []
    guard let file = sizes.first(where: { CGFloat($0.width) >= points * scale }) ?? sizes.last else { return nil }
    return load("chips", (file.asset as NSString).deletingPathExtension)
  }

  nonisolated(unsafe) private static var cache: [String: CGImage] = [:]
  private static let lock = NSLock()

  static func picture(_ group: String, _ id: String, px: CGFloat) -> CGImage? {
    load(group, "\(id)-\(size(for: px))")
  }

  private static func load(_ group: String, _ name: String) -> CGImage? {
    lock.lock()
    defer { lock.unlock() }
    if let hit = cache["\(group)/\(name)"] { return hit }
    guard let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Art/\(group)"),
      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }
    cache["\(group)/\(name)"] = image
    return image
  }
}

/// The picture beside a name wherever a player acts on a pitch (3.0, web #403, the web's
/// `faceImg` and `Pitch.faceOf`): a signed-in member's card avatar, a bot's level avatar,
/// or a guest's grey mark.
public enum PitchFace: Hashable, Sendable {
  case card(king: String)
  case bot(level: String)
  case guest
}

import Foundation
import KubbEngine
import KubbPitch

/// About, opened by the row at the foot of Settings on every app: the name, the version as
/// Settings showed it, and the web's credits (About.json).
@MainActor public enum AboutWords {
  public static var title: String { gameText("About") }
  public static let name = "Throwing Wood"

  /// Who made the game and who it thanks, in the language in use.
  public static var blocks: [AboutBlock] {
    let all = AboutBlock.languages
    return all[ScreenWords.shared.language.rawValue] ?? all["en"] ?? []
  }

  /// The credits in parts a screen can step through: the opening line, then each heading
  /// with what stands under it.
  public static var sections: [[AboutBlock]] {
    blocks.reduce(into: []) { out, block in
      if out.isEmpty || block.kind == .heading { out.append([block]) } else { out[out.count - 1].append(block) }
    }
  }

  /// This build's label where no board is at hand (the Apple TV's Settings).
  public static func version(app: String) -> VersionLabel? {
    Engine.carriedVersions.first.map { VersionLabel(app: app, build: VersionLabel.bundleBuild, newest: $0) }
  }
}

import KubbEngine
import KubbPitch

/// About, opened by the row at the foot of Settings on every app: the name, the version as
/// Settings showed it, and who made Baseball Kubb.
@MainActor public enum AboutWords {
  public static var title: String { gameText("About") }
  public static let name = "Throwing Wood"

  /// The credit, only for a player the app shows Baseball to (`ModeLaunch.choices`, as Home
  /// lists the modes): a mode nobody can see yet is never named.
  public static func credit(modes: [String]) -> String? {
    modes.contains("baseball") ? gameText("Baseball Kubb was created by Andy Terveer.") : nil
  }

  /// This build's label where no board is at hand (the Apple TV's Settings).
  public static func version(app: String) -> VersionLabel? {
    Engine.carriedVersions.first.map { VersionLabel(app: app, build: VersionLabel.bundleBuild, newest: $0) }
  }
}

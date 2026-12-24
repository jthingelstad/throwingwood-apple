import KubbEngine
import KubbPitch

/// About, opened by the row at the foot of Settings on every app: the name, the version as
/// Settings showed it, and who made Baseball Kubb.
@MainActor public enum AboutWords {
  public static var title: String { gameText("About") }
  public static let name = "Throwing Wood"

  /// Shown to everyone: every player has every mode in 4.0.
  public static var credit: String { gameText("Baseball Kubb was created by Andy Terveer.") }

  /// This build's label where no board is at hand (the Apple TV's Settings).
  public static func version(app: String) -> VersionLabel? {
    Engine.carriedVersions.first.map { VersionLabel(app: app, build: VersionLabel.bundleBuild, newest: $0) }
  }
}

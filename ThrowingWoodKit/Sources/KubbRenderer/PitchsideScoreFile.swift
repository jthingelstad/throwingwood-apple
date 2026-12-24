import KubbPitch
import Foundation

extension ScoreSheet {
  /// Pitchside imports finished standard-rules sheets with a turn. Its file and line
  /// limits are counted in UTF-8 bytes, as in PitchsideKit's FileLimits.
  public var canShareWithPitchside: Bool {
    done && shown.contains { $0 == "1." || $0.hasPrefix("1. ") }
      && !shown.contains { $0.hasPrefix("[Rules \"Kid") }
      && text.utf8.count <= 256 * 1024
      && text.utf8.split(separator: 10).allSatisfy { $0.count <= 8 * 1024 }
  }
}

/// A private, short-lived copy owned by one presentation of the iOS share sheet.
/// Each presentation gets its own directory, even when two games have the same name.
public final class PitchsideScoreFile: Identifiable, Sendable {
  public let url: URL
  public var id: URL { url }

  public init(sheet: ScoreSheet) throws {
    guard sheet.canShareWithPitchside else {
      throw CocoaError(.fileWriteUnknown, userInfo: [
        NSLocalizedDescriptionKey: gameText("This score sheet cannot be imported into Pitchside.")
      ])
    }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let stem = URL(fileURLWithPath: sheet.name).deletingPathExtension().lastPathComponent
    let file = directory.appendingPathComponent(stem.isEmpty ? "kubb-game.pkn" : stem + ".pkn")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    do {
      try Data(sheet.text.utf8).write(to: file, options: .atomic)
      url = file
    } catch {
      try? FileManager.default.removeItem(at: directory)
      throw error
    }
  }

  deinit { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
}

import KubbEngine
import Testing

@testable import KubbRenderer

/// `<app version> (<engine version>)` (VersionLabel.swift).
@MainActor struct VersionLabelTests {
  @Test func theLabelIsTheAppAndTheNewestEngine() {
    let label = VersionLabel(app: "0.2", build: "114", engine: "0.8.1", also: ["0.7.4"])
    #expect(label.text == "0.2 (0.8.1)")
    #expect(label.detail == ["build 114", "Also plays 0.7.4"])
    #expect(VersionLabel(app: "0.2", engine: "0.8.1").detail.isEmpty)
  }

  /// The engine follows the release (Jamie, 2026-12-08): the same number is said once,
  /// a different one beside it.
  @Test func theSameNumberIsSaidOnce() {
    #expect(VersionLabel(app: "2.1.0", engine: "2.1.0").text == "2.1.0")
    #expect(VersionLabel(app: "2.0.0", engine: "1.13.10").text == "2.0.0 (1.13.10)")
    #expect(VersionLabel(app: "2.1.0", engine: "2.1.1").text == "2.1.0 (2.1.1)")
    #expect(VersionLabel(app: "2.1.0", build: "570", engine: "2.1.0", also: ["2.0.3"]).detail == ["build 570", "Also plays 2.0.3"])
  }

  /// The engine's version comes from the engine itself, the newest in the parentheses.
  /// The previous release's engine the build carries (1.13 beside 2.1, docs/ENGINES.md) is
  /// the detail's "Also plays" line.
  @Test func thisBuildsLabelReadsItsEngines() throws {
    let session = try PitchSession(appVersion: "0.2")
    let newest = try Engine(appVersion: "0.2").engineVersion
    let label = session.versionLabel
    #expect(label.text == "0.2 (\(newest))")
    #expect(label.engine == Engine.carriedVersions.first)
    #expect(label.also == Array(Engine.carriedVersions.dropFirst()))
    #expect(label.detail.contains("Also plays " + label.also.joined(separator: ", ")) == !label.also.isEmpty)
    #expect(!label.text.contains("build"))
    #expect(AboutWords.version(app: "0.2") == label, "About without a board says the same")
  }
}

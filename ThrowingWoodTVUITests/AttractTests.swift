import XCTest

/// Attract mode left alone (docs/TVOS.md "Attract mode"): the computer against the computer
/// plays match after match, the next on the next scene, for `TV_ATTRACT_MINUTES` (default
/// 2), the probe logged every minute. Needs no pitch server, but runs only when asked for
/// (`TV_ATTRACT_MINUTES`), as it is long.
final class AttractTests: XCTestCase {
  @MainActor func testAttractPlaysOn() async throws {
    let env = ProcessInfo.processInfo.environment
    guard let minutes = env["TV_ATTRACT_MINUTES"].flatMap(Double.init) else {
      throw XCTSkip("Set TV_ATTRACT_MINUTES to watch attract mode play on.")
    }
    let shots = env["TV_SHOTS"].map { URL(fileURLWithPath: $0) }
    func shot(_ name: String) {
      guard let shots else { return }
      try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appending(path: name + ".png"))
    }
    let app = tvApp()
    if let port = env["TV_PITCH_PORT"] {
      app.launchEnvironment["PITCH_DEV_PORT"] = port
      app.launchEnvironment["API_DEV_PORT"] = port
    }
    app.launchEnvironment["TV_PITCH_PROBE"] = "1"
    app.launch()
    let probe = app.staticTexts["attract-probe"]
    XCTAssertTrue(probe.waitForExistence(timeout: 60))
    var scenes: [String] = []
    var last = ""
    let start = Date()
    var minute = 0
    while Date().timeIntervalSince(start) < minutes * 60 {
      let label = probe.exists ? probe.label : last
      if label != last {
        last = label
        if let scene = label.split(separator: " ").first.map(String.init), scenes.last != scene {
          scenes.append(scene)
          shot("attract-\(scenes.count)-\(scene)")
        }
      }
      let m = Int(Date().timeIntervalSince(start) / 60)
      if m != minute {
        minute = m
        print("attract minute \(m): \(label)")
        shot(String(format: "attract-minute-%02d", m))
      }
      try await Task.sleep(for: .seconds(2))
    }
    let parts = last.split(separator: " ").compactMap { Int($0) }
    print("attract after \(minutes) minutes: \(last); scenes \(scenes)")
    XCTAssertEqual(parts.count, 3)
    XCTAssertEqual(parts.last, 0, "no match given up")
    if minutes >= 15 {
      XCTAssertGreaterThanOrEqual(parts[1], 2, "two matches played to their end")
      XCTAssertGreaterThanOrEqual(scenes.count, 3, "and the scene changed with each")
    }
  }
}

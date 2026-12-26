import XCTest
// ci-screens: BoardView

/// Kubb while the computer aims: the button says WATCH and no throw meter is drawn, as on
/// the web. The match is a kept one of the test's own, at the computer's throw.
/// `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the xcodebuild line also saves the pictures.
@MainActor final class WatchedThrowTests: XCTestCase {
  func testAWatchedThrowShowsNoMeter() throws {
    // a file of the test's own: no other test, and no later run, opens into this match
    let own = UUID()
    let folder = try Self.keep(own)
    let app = XCUIApplication()
    defer {
      app.terminate()
      Self.forget(own, in: folder)
    }

    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    app.launchEnvironment = ["HOME_MODE": "kubb",
      "SOCIAL": "accounts", "API_DEV_PORT": "1", "PITCH_DEV_PORT": "1", "REELS_DEV_PORT": "1",
      "KEPT_MATCH_REVIEW": own.uuidString,
    ]
    app.launch()
    let watching = app.descendants(matching: .any).matching(
      NSPredicate(format: "label == %@", "Throw meter, shown for watching only.")).firstMatch
    XCTAssertTrue(watching.waitForExistence(timeout: 25), "the computer aims")

    var seen = 0
    let end = Date().addingTimeInterval(40)
    while seen < 3, Date() < end {
      let before = watching.exists
      let shot = XCUIScreen.main.screenshot()
      // the picture counts only when the computer aimed before it and after it
      guard before, watching.exists else { continue }
      seen += 1
      save(shot, "watched-\(seen)")
      XCTAssertNil(try meterColumn(shot), "a throw meter is drawn while the computer aims")
    }
    XCTAssertGreaterThan(seen, 0, "a picture of the computer's aim")
  }

  /// The x of an upright line, lighter than the ground on both its sides, over the button on
  /// the right: the old meter's rail. Nil without one.
  private func meterColumn(_ shot: XCUIScreenshot) throws -> Int? {
    let image = try XCTUnwrap(shot.image.cgImage)
    let w = Int(shot.image.size.width), h = Int(shot.image.size.height)
    var px = [UInt8](repeating: 0, count: w * h * 4)
    let ctx = try XCTUnwrap(CGContext(
      data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    func light(_ x: Int, _ y: Int) -> Int { (0..<3).reduce(0) { $0 + Int(px[(y * w + x) * 4 + $1]) } }
    for x in (w * 6 / 10)..<(w - 16) {
      var run = 0
      for y in (h * 4 / 10)..<(h * 85 / 100) {
        run = light(x, y) > light(x - 14, y) + 40 && light(x, y) > light(x + 14, y) + 40 ? run + 1 : 0
        if run >= 40 { return x }
      }
    }
    return nil
  }

  /// The match in the app's folder, for `KEPT_MATCH_REVIEW` to open; `forget` takes it away.
  static func keep(_ own: UUID) throws -> URL {
    let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "watched-throw", withExtension: "json"))
    let folder = try appFolder().appending(path: "tmp")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: fixture, to: folder.appending(path: "review-kept-\(own).json"))
    return folder
  }
  static func forget(_ own: UUID, in folder: URL) {
    for end in [".json", "-trail.jsonl"] {
      try? FileManager.default.removeItem(at: folder.appending(path: "review-kept-\(own)\(end)"))
    }
  }

  /// The app's own folder. In the simulator it is beside this runner's.
  private static func appFolder() throws -> URL {
    var here = URL(filePath: NSHomeDirectory())
    while here.lastPathComponent != "Application", here.path != "/" { here.deleteLastPathComponent() }
    for folder in try FileManager.default.contentsOfDirectory(at: here, includingPropertiesForKeys: nil) {
      let about = NSDictionary(contentsOf: folder.appending(path: ".com.apple.mobile_container_manager.metadata.plist"))
      if about?["MCMMetadataIdentifier"] as? String == "com.throwingwood.app" { return folder }
    }
    throw XCTSkip("the app has no folder here yet")
  }

  private func save(_ shot: XCUIScreenshot, _ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
  }
}

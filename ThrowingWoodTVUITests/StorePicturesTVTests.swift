import XCTest

/// The App Store's Apple TV pictures (docs/store/PICTURES.md, tools/store-pictures.sh):
/// skipped unless `TW_STORE_SCENES` names the folder tools/store-scenes.mjs wrote. The
/// matches there go where the app keeps its own, and the remote opens and throws them.
@MainActor final class StorePicturesTVTests: XCTestCase {
  private var scenes = URL(filePath: "/")
  private var shots = URL(filePath: "/")

  private func ready() throws {
    let env = ProcessInfo.processInfo.environment
    guard let from = env["TW_STORE_SCENES"], let to = env["TW_SHOTS_DIR"] else {
      throw XCTSkip("the store's pictures, on request")
    }
    continueAfterFailure = false
    scenes = URL(filePath: from)
    shots = URL(filePath: to)
    try FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
  }

  private func appFolder() throws -> URL {
    var here = URL(filePath: NSHomeDirectory())
    while here.lastPathComponent != "Application", here.path != "/" { here.deleteLastPathComponent() }
    for folder in try FileManager.default.contentsOfDirectory(at: here, includingPropertiesForKeys: nil) {
      let about = NSDictionary(contentsOf: folder.appending(path: ".com.apple.mobile_container_manager.metadata.plist"))
      if about?["MCMMetadataIdentifier"] as? String == "com.throwingwood.app" { return folder }
    }
    throw XCTSkip("the app has no folder here yet")
  }

  private func take(_ name: String, _ count: Int = 1) {
    for n in 0..<count {
      let file = "apple-tv-\(name)" + (count > 1 ? String(format: "-%02d", n) : "") + ".png"
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appending(path: file))
    }
  }

  func testBaseball() throws { try mode("baseball", "baseball", "Baseball") }
  func testPower() throws { try mode("power", "power", "Power") }
  func testRace() throws { try mode("race", "kingrace", "Speed") }
  func testMany() throws { try mode("many", "many", "Speed") }

  private func mode(_ scene: String, _ mode: String, _ title: String) throws {
    try ready()
    let app = tvApp()
    app.terminate()
    let kept = try appFolder().appending(path: "Library/Caches/solo-modes")
    try? FileManager.default.removeItem(at: kept)
    try FileManager.default.createDirectory(at: kept, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: scenes.appending(path: scene + ".json"), to: kept.appending(path: mode + ".json"))
    // measured already, so a mode opens on its game, not the latency check
    app.launchArguments = ["-pitch.finishedGame", "YES", "-tv.latency", "<real>0.05</real>", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    for name in ["API_DEV_PORT", "PITCH_DEV_PORT", "REELS_DEV_PORT"] { app.launchEnvironment[name] = "1" }
    app.launch()
    func choose(_ target: XCUIElement) {
      XCTAssertTrue(target.waitForExistence(timeout: 30), "\(target)")
      XCTAssertTrue(focus(app, on: target), "\(target)")
      XCUIRemote.shared.press(.select)
    }
    let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 30), title)
    if scene == "baseball" { take("home") }
    choose(row)
    if mode == "many" { choose(app.buttons["hand.mode.many"]) }
    choose(app.buttons["hand.resume"])
    let board = app.descendants(matching: .any)["hand.board"].firstMatch
    XCTAssertTrue(board.waitForExistence(timeout: 25))
    Thread.sleep(forTimeInterval: 1)
    take(scene + "-aim")
    XCUIRemote.shared.press(.select)
    take(scene + "-power", 4)
    // a press that starts no throw still leaves a picture, of the wrong thing
    XCTAssertEqual(board.label, "POWER")
    XCUIRemote.shared.press(.select)
    take(scene + "-release", 2)
  }
}

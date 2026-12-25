import CoreImage
import XCTest

/// What the TV is for, on this machine's local pitch server, with the browsers of
/// tools/tv-crossplay.mjs as the phones in the room (docs/TVOS.md "The start", "Verify"): its
/// code, a guest's scan, a whole match shown as the phones play it. Off without them.
final class KioskTests: XCTestCase {
  struct Slot: Decodable {
    let code: String?
    let side: String?
    let seq: Int
    let thrown: Int?
    let over: Bool
    let error: String?
  }
  struct Peer: Decodable {
    let port: Int
    let histories: [String: [String: String]]?
    let slots: [String: Slot]?
  }

  private var base: URL!
  private var shots: URL?

  override func setUp() async throws {
    let env = ProcessInfo.processInfo.environment
    guard let port = env["TV_BROWSER_PEER"].flatMap(UInt16.init) else {
      throw XCTSkip("Start tools/tv-crossplay.mjs to exercise the kiosk.")
    }
    base = URL(string: "http://127.0.0.1:\(port)")
    shots = env["TV_SHOTS"].map { URL(fileURLWithPath: $0) }
    continueAfterFailure = false
  }

  @MainActor func peer() async throws -> Peer {
    let (data, _) = try await URLSession.shared.data(from: base.appending(path: "state"))
    return try JSONDecoder().decode(Peer.self, from: data)
  }
  @MainActor func post(_ path: String, _ items: [String: String] = [:]) async throws -> Data {
    var r = URLRequest(url: base.appending(path: path).appending(queryItems: items.map { .init(name: $0.key, value: $0.value) }))
    r.httpMethod = "POST"
    return try await URLSession.shared.data(for: r).0
  }
  @MainActor func shot(_ name: String) {
    guard let shots else { return }
    try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appending(path: name + ".png"))
  }
  /// The QR codes on the screen now, read from a screenshot as a phone's camera would.
  @MainActor func qrOnScreen() -> [String] {
    guard let image = CIImage(data: XCUIScreen.main.screenshot().pngRepresentation),
      let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
    else { return [] }
    return detector.features(in: image).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
  }

  /// The code on the screen once it is live, checked against its QR code.
  @MainActor func liveCode(_ app: XCUIApplication, timeout: Double = 90, file: StaticString = #filePath, line: UInt = #line) -> String {
    let code = app.staticTexts["attract-code"]
    XCTAssertTrue(code.waitForExistence(timeout: timeout), "a live code", file: file, line: line)
    let c = code.label
    XCTAssertTrue(eventually(5) { qrOnScreen() == ["https://play.throwingwood.com/p/\(c)"] }, "the QR code is the pitch's link", file: file, line: line)
    return c
  }

  /// Every action the TV showed on `code`'s match while it was watched, against the browser's
  /// hash for it; true once `n` have matched.
  @MainActor func matchHashes(_ app: XCUIApplication, code: String, n: Int, minutes: Double) async throws -> Set<Int> {
    let probe = app.staticTexts["pitch-probe"]
    XCTAssertTrue(probe.waitForExistence(timeout: 60))
    var matched = Set<Int>()
    let deadline = Date().addingTimeInterval(minutes * 60)
    var frames = 0
    while Date() < deadline && matched.count < n {
      let p = try await peer()
      let parts = probe.label.split(separator: " ")
      if parts.count == 2, let seq = Int(parts[0]), seq > 0, let expected = p.histories?[code]?[String(seq)] {
        XCTAssertEqual(String(parts[1]), expected, "the TV's board at action \(seq)")
        matched.insert(seq)
      }
      frames += 1
      if frames % 10 == 0 { shot(String(format: "05-kiosk-match-%@-%03d", code, frames / 10)) }
      try await Task.sleep(for: .milliseconds(400))
    }
    return matched
  }

  @MainActor func testTheCodeAMatchAndBack() async throws {
    let initial = try await peer()
    let app = tvApp()
    app.launchEnvironment["PITCH_DEV_PORT"] = String(initial.port)
    app.launchEnvironment["API_DEV_PORT"] = String(initial.port)
    app.launchEnvironment["TV_PITCH_PROBE"] = "1"
    app.launch()

    // 1. the TV opens on its code, and nobody has pressed anything
    let here = app.buttons["tv-play-here"], lobby = app.staticTexts["pitch-code"]
    XCTAssertTrue(here.waitForExistence(timeout: 30))
    let code = liveCode(app)
    shot("01-start")

    // 2. two guests scan it, take a side each and start: no computer, nobody at the remote
    _ = try await post("join", ["code": code, "side": "A", "slot": "1"])
    XCTAssertTrue(lobby.waitForExistence(timeout: 60), "the TV goes to the lobby")
    XCTAssertEqual(lobby.label, code)
    XCTAssertEqual(qrOnScreen(), ["https://play.throwingwood.com/p/\(code)"], "the lobby's code scans too")
    shot("02-lobby")
    _ = try await post("join", ["code": code, "side": "B", "slot": "2"])

    XCTAssertTrue(app.descendants(matching: .any)["match-code"].firstMatch.waitForExistence(timeout: 60), "the match keeps a code")
    XCTAssertTrue(eventually(10) { qrOnScreen() == ["https://play.throwingwood.com/p/\(code)"] }, "somebody late scans it from the match")
    shot("03-match")

    // 3. every action at the browsers' hash, across the TV asleep for a moment
    let before = try await matchHashes(app, code: code, n: 5, minutes: 4)
    XCTAssertGreaterThanOrEqual(before.count, 5, "actions at the browser's hash: \(before.sorted())")
    XCUIRemote.shared.press(.home)
    try await Task.sleep(for: .seconds(5))
    app.activate()
    let after = try await matchHashes(app, code: code, n: 5, minutes: 4).subtracting(before)
    XCTAssertGreaterThanOrEqual(after.count, 3, "and after the app came back: \(after.sorted())")
    let slots = try await peer().slots
    for slot in ["1", "2"] {
      XCTAssertNil(slots?[slot]?.error)
      XCTAssertGreaterThan(slots?[slot]?.thrown ?? 0, 0, "phone \(slot) threw a baton")
    }
    let bug = app.descendants(matching: .any)["score-bug"].firstMatch
    XCTAssertTrue(bug.exists && bug.label.hasPrefix("Kubbs standing: "), bug.exists ? bug.label : "no score")

    // 4. Menu asks before leaving a match, STAY focused; LEAVE PITCH is the start, with a code
    // of its own again
    let question = app.descendants(matching: .any)["leave-question"].firstMatch
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(question.waitForExistence(timeout: 10), "Menu in a match asks before leaving")
    XCTAssertTrue(eventually(5) { focused(app.buttons["leave-stay"].firstMatch, in: app) }, "STAY has the focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(5) { !question.exists } && !here.exists, "STAY stays")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    XCTAssertTrue(focus(app, on: app.buttons["leave-confirm"].firstMatch))
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(here.waitForExistence(timeout: 20), "LEAVE PITCH: the start")
    let next = liveCode(app)
    XCTAssertNotEqual(next, code)

    // 5. everyone leaves the next one's lobby: the start again by itself
    _ = try await post("join", ["code": next, "side": "A", "slot": "3"])
    XCTAssertTrue(lobby.waitForExistence(timeout: 60))
    _ = try await post("leave", ["slot": "3"])
    XCTAssertTrue(here.waitForExistence(timeout: 60), "back from an empty lobby")
  }

  /// The pitch server dies and comes back empty: the code goes (never a dead one), and a live
  /// one, which a phone can join, comes once the server is back.
  @MainActor func testNeverADeadCode() async throws {
    let app = tvApp(), port = String(try await peer().port)
    app.launchEnvironment["PITCH_DEV_PORT"] = port
    app.launchEnvironment["API_DEV_PORT"] = port
    app.launch()
    _ = liveCode(app)
    _ = try await post("restart")
    XCTAssertTrue(eventually(30) { !app.staticTexts["attract-code"].exists }, "the dead code is taken away")
    let code = liveCode(app, timeout: 150)
    _ = try await post("join", ["code": code, "side": "A", "slot": "4"])
    XCTAssertTrue(app.staticTexts["pitch-code"].waitForExistence(timeout: 60))
    _ = try await post("leave", ["slot": "4"])
  }
}

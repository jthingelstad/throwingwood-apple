import CoreImage
import XCTest

/// Attract mode and the kiosk on this machine's local pitch server, with the browsers of
/// tools/tv-crossplay.mjs as the phones in the room (docs/TVOS.md "Attract mode", "Verify").
/// Off without the browser peer.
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

  /// The screensaver's code once it is live, checked against its QR code.
  @MainActor func liveCode(_ app: XCUIApplication, timeout: Double = 90, file: StaticString = #filePath, line: UInt = #line) -> String {
    let code = app.staticTexts["attract-code"]
    XCTAssertTrue(code.waitForExistence(timeout: timeout), "a live code on the screensaver", file: file, line: line)
    let c = code.label
    XCTAssertEqual(qrOnScreen(), ["https://play.throwingwood.com/p/\(c)"], "the QR code is the pitch's link", file: file, line: line)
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

  /// Launch to a kiosk match and back, twice, then a pitch server that dies and comes back.
  @MainActor func testScreensaverToKioskMatchAndBack() async throws {
    let initial = try await peer()
    let app = XCUIApplication()
    app.launchEnvironment["PITCH_DEV_PORT"] = String(initial.port)
    app.launchEnvironment["API_DEV_PORT"] = String(initial.port)
    app.launchEnvironment["TV_PITCH_PROBE"] = "1"
    app.launch()
    let launched = Date()

    // 1. the menu over the attract match, then the screensaver after about 20 s
    let host = app.buttons["display-host"]
    XCTAssertTrue(host.waitForExistence(timeout: 30))
    try await Task.sleep(for: .seconds(4))
    shot("01-menu")
    let cover = app.buttons["screensaver"]
    XCTAssertTrue(cover.waitForExistence(timeout: 40))
    let faded = Date().timeIntervalSince(launched)
    XCTAssertGreaterThan(faded, 17, "the menu stays about 20 s")
    XCTAssertFalse(host.isEnabled, "the menu is gone (faded, and off for the remote)")
    let code1 = liveCode(app)
    shot("02-screensaver")

    // 2. any press brings the menu back at once, and presses nothing in it
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(5) { !cover.exists && host.isEnabled })
    let woke = eventually(6) { host.hasFocus }
    shot("03-woken")
    XCTAssertTrue(woke, "NEW PITCH has the focus after the wake")
    XCTAssertFalse(app.staticTexts["pitch-code"].exists, "the press only woke the menu")
    shot("03-menu-again")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(cover.waitForExistence(timeout: 40), "and it fades again")
    XCTAssertEqual(liveCode(app), code1, "the same pitch, kept")

    // 3. a phone scans and takes Team A: the lobby, the countdown, the match, the computer
    // on Team B, every action at the browser's hash
    _ = try await post("join", ["code": code1, "side": "A", "slot": "1"])
    let pitchCode = app.staticTexts["pitch-code"]
    XCTAssertTrue(pitchCode.waitForExistence(timeout: 60), "the TV goes to the lobby")
    XCTAssertEqual(pitchCode.label, code1)
    XCTAssertTrue(app.descendants(matching: .any)["kiosk-countdown"].waitForExistence(timeout: 30), "the countdown")
    shot("04-kiosk-lobby")
    let matched = try await matchHashes(app, code: code1, n: 10, minutes: 8)
    XCTAssertGreaterThanOrEqual(matched.count, 10, "actions at the browser's hash: \(matched.sorted())")
    let p1 = try await peer()
    let thrown = p1.slots?["1"]?.thrown ?? 0
    let actions = p1.histories?[code1]?.count ?? 0
    XCTAssertGreaterThan(actions, thrown, "the computer threw for Team B (\(actions) actions, \(thrown) the browser's)")
    print("kiosk 1: TV matched \(matched.sorted()); \(actions) actions, \(thrown) thrown by the browser")

    // 4. the phone goes away mid-match: two minutes, then the screensaver with a new code
    _ = try await post("leave", ["slot": "1"])
    XCTAssertTrue(app.descendants(matching: .any)["kiosk-back"].waitForExistence(timeout: 20), "it says it will go back")
    shot("06-everyone-left")
    let left = Date()
    XCTAssertTrue(cover.waitForExistence(timeout: 180))
    let waited = Date().timeIntervalSince(left)
    XCTAssertGreaterThan(waited, 100, "about two minutes")
    let code2 = liveCode(app)
    XCTAssertNotEqual(code2, code1)
    shot("07-screensaver-again")

    // 5. two phones: the second joins during the countdown, takes the other side, and plays
    // it instead of the computer
    _ = try await post("join", ["code": code2, "side": "A", "slot": "1"])
    XCTAssertTrue(app.descendants(matching: .any)["kiosk-countdown"].waitForExistence(timeout: 60))
    try await Task.sleep(for: .seconds(7))
    let before = app.descendants(matching: .any)["kiosk-countdown"].label
    _ = try await post("join", ["code": code2, "side": "B", "slot": "2"])
    XCTAssertTrue(
      eventually(20) {
        let label = app.descendants(matching: .any)["kiosk-countdown"].firstMatch.label
        return label.hasSuffix(" 20") || label.hasSuffix(" 19") || label.hasSuffix(" 18")
      }, "the countdown starts again (was \(before))")
    shot("08-second-phone")
    let matched2 = try await matchHashes(app, code: code2, n: 6, minutes: 6)
    XCTAssertGreaterThanOrEqual(matched2.count, 6)
    let p2 = try await peer()
    XCTAssertEqual(p2.slots?["2"]?.side, "B")
    XCTAssertGreaterThan(p2.slots?["2"]?.thrown ?? 0, 0, "the second phone throws for Team B")
    XCTAssertGreaterThan(p2.slots?["1"]?.thrown ?? 0, 0, "and the first for Team A: no computer")
    print("kiosk 2: TV matched \(matched2.sorted()); browser 2 threw \(p2.slots?["2"]?.thrown ?? 0)")
    _ = try await post("leave", ["slot": "1"])
    _ = try await post("leave", ["slot": "2"])
    XCTAssertTrue(cover.waitForExistence(timeout: 180))
    let code3 = liveCode(app)
    XCTAssertNotEqual(code3, code2)

    // 6. the pitch server dies and comes back empty: the code goes (never a dead one), and a
    // live one comes once the server is back: the same Quick Pitch joined again (3.0: the
    // api made its code, so the new server takes it), or a new one
    _ = try await post("restart")
    let gone = Date()
    XCTAssertTrue(eventually(30) { !app.staticTexts["attract-code"].exists }, "the dead code is taken away")
    print("kiosk: the code went \(Int(Date().timeIntervalSince(gone))) s after the server stopped")
    shot("09-server-down")
    let code4 = liveCode(app, timeout: 150)
    print("kiosk: code \(code4 == code3 ? "kept" : "new") after the restart")
    print("kiosk: a new code \(Int(Date().timeIntervalSince(gone))) s after the server stopped")
    shot("10-new-code")
    // and it is a real pitch: a phone joins it
    _ = try await post("join", ["code": code4, "side": "A", "slot": "3"])
    XCTAssertTrue(pitchCode.waitForExistence(timeout: 60))
    XCTAssertEqual(pitchCode.label, code4)
    _ = try await post("leave", ["slot": "3"])
    XCTAssertTrue(cover.waitForExistence(timeout: 60), "back to the screensaver from an empty lobby")
  }
}

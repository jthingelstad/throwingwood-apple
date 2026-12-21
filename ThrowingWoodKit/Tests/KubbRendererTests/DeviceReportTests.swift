import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

/// An error report names the app as `client` and the device as `os` (web f6aaa1c7): the
/// recorded iPad report (contract/api-exchanges.json `report-error-ipad`) is this app's.
@Suite(.tags(.everyChange)) struct DeviceReportTests {
  @Test func anIPadsReportIsTheRecordedOne() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appending(path: "../KubbPitchTests/Fixtures/api-exchanges.json").standardized
    let all = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let exchanges = try #require(all["exchanges"] as? [[String: Any]])
    let e = try #require(exchanges.first { $0["id"] as? String == "report-error-ipad" })
    let request = try #require(e["request"] as? [String: Any])
    let recorded = try #require((request["body"] as? [String: Any])?["r"] as? [String: String])
    let report = try #require(
      ErrorReport(
        message: recorded["message"]!, stack: [recorded["stack"]!], version: recorded["version"],
        build: recorded["build"], engine: recorded["engine"], client: .ios, os: .ipados, mode: .pitch))
    let ours = try #require(
      (JSONSerialization.jsonObject(with: Data(report.body.ascii.utf8)) as? [String: Any])?["r"] as? [String: String])
    #expect(ours == recorded)
  }

  /// Each Apple app's report: the app as `client`, the device as `os`.
  @Test(arguments: [
    (ApplePlatform.ios, AppleDevice.ios), (.ios, .ipados), (.ios, .mac), (.tvos, .tvos), (.visionos, .visionos),
  ])
  func clientIsTheAppAndOsTheDevice(_ client: ApplePlatform, _ os: AppleDevice) throws {
    let r = try #require(
      ErrorReport(message: "Boom", stack: [], version: "3.3.0", build: "1", engine: nil, client: client, os: os, mode: nil))
    let body = try #require(
      (JSONSerialization.jsonObject(with: Data(r.body.ascii.utf8)) as? [String: Any])?["r"] as? [String: Any])
    #expect(body["client"] as? String == client.rawValue && body["os"] as? String == os.rawValue)
  }
}

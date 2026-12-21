import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

// The apps' error reports (the web's backend/api/API.md "An error report from an app"):
// the exact fields, the scrubbing, the caps and the switch. Every send is a stub.
@MainActor @Suite struct ErrorReportsTests {
  final class Sent: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [URLRequest] = []
    func add(_ r: URLRequest) { lock.withLock { all.append(r) } }
    var requests: [URLRequest] { lock.withLock { all } }
  }
  struct Boom: Error, CustomStringConvertible { var why = "the board broke"; var description: String { why } }

  func freshStore() -> UserDefaults {
    let name = "ErrorReportsTests.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    return d
  }
  func reporter(
    _ sent: Sent, store: UserDefaults? = nil, allowed: Bool = true, client: ApplePlatform = .ios,
    os: AppleDevice? = nil, now: @escaping () -> Date = { Date(timeIntervalSince1970: 1_800_000_000) }
  ) -> ErrorReporter {
    ErrorReporter(
      allowed: allowed, url: URL(string: "http://127.0.0.1:9/api/report")!, version: "2.1.0", build: "570",
      client: client, os: os, store: store ?? freshStore(), send: { sent.add($0) }, now: now)
  }
  func settle(_ sent: Sent, _ n: Int) async {
    for _ in 0..<500 where sent.requests.count < n { try? await Task.sleep(for: .milliseconds(2)) }
  }

  @Test func theReportIsTheAPIsFieldsAndNothingElse() async throws {
    let sent = Sent()
    let r = reporter(sent, client: .tvos, os: .tvos)
    #expect(r.report(Boom(), engine: "1.13.11", mode: .pitch, fileID: "KubbRenderer/OnlinePitch.swift", line: 88))
    await settle(sent, 1)
    let request = try #require(sent.requests.first)
    #expect(request.httpMethod == "POST")
    #expect(request.url == URL(string: "http://127.0.0.1:9/api/report"))
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    #expect(request.httpShouldHandleCookies == false)
    let body = try #require(request.httpBody)
    let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
    #expect(Array(json.keys) == ["r"])
    // version 2's parts (ErrorDetailTests) beside the fields every report has
    var all = try #require(json["r"] as? [String: Any])
    #expect(all["v"] as? Int == 2 && all["context"] is [String: Any])
    for k in ["v", "context", "crumbs", "game"] { all[k] = nil }
    let fields = try #require(all as? [String: String])
    #expect(
      fields == [
        "kind": "error", "source": "error", "message": "Boom: the board broke",
        "stack": "KubbRenderer/OnlinePitch.swift:88", "version": "2.1.0", "build": "570", "engine": "1.13.11",
        "client": "tvos", "mode": "pitch", "os": "tvos",
      ])
  }

  @Test func theMessageAndStackAreScrubbedAndCut() throws {
    let s = ErrorScrub.message(
      "at https://play.throwingwood.com/p/k7mpq2rstw?x=1#3 and wss://pitch.throwingwood.workers.dev/?pitch=abc code k7mpq2rstw in /Users/someone/Library/0A1B2C3D-0000-4000-8000-123456789ABC/x\u{0007}")
    #expect(!s.contains("k7mpq2rstw") && !s.contains("?") && !s.contains("#3") && !s.contains("someone"))
    #expect(!s.contains("0A1B2C3D") && !s.contains("\u{0007}"))
    #expect(s.contains("https://play.throwingwood.com/p/-") && s.contains("/Users/-/"))
    // words that are not codes stay
    #expect(ErrorScrub.message("engine load: bad move") == "engine load: bad move")
    let long = try #require(
      ErrorReport(
        message: String(repeating: "x", count: 400), stack: (1...80).map { "M/F.swift:\($0)" }, version: "2.1",
        build: "abc", engine: "1.13.11", client: .visionos, mode: nil))
    #expect(long.message.count == ErrorReport.messageMax)
    #expect(long.stack.count == ErrorReport.stackLines)
    #expect(long.version == nil && long.build == nil)
    #expect(ErrorReport(message: "  \n ", stack: [], version: nil, build: nil, engine: nil, client: .ios, mode: nil) == nil)
  }

  // The api counts a message's code points (`[...message].length`, 300 at most): a
  // Character of two code points (an emoji with a skin tone) must not take it over.
  @Test func theMessageIsCutByCodePointsAsTheAPICountsThem() throws {
    let wave = "\u{1F44B}\u{1F3FD}"
    let r = try #require(
      ErrorReport(
        message: String(repeating: wave, count: 200), stack: [], version: nil, build: nil, engine: nil,
        client: .tvos, mode: nil))
    #expect(r.message.unicodeScalars.count == ErrorReport.messageMax)
    #expect(r.message.count == ErrorReport.messageMax / 2)
  }

  @Test func eachErrorOnceAndAtMostFiveALaunch() async {
    let sent = Sent()
    let r = reporter(sent)
    #expect(r.report(Boom(why: "one"), line: 1))
    #expect(!r.report(Boom(why: "one"), line: 1))  // the same error
    #expect(r.report(Boom(why: "one"), line: 2))  // another first frame
    for i in 3...5 { #expect(r.report(Boom(why: "n\(i)"))) }
    #expect(!r.report(Boom(why: "sixth")))
    await settle(sent, 5)
    #expect(sent.requests.count == 5)
  }

  @Test func atMostTwentyADayOnTheDeviceByUTCDay() async {
    let sent = Sent()
    let store = freshStore()
    var t = Date(timeIntervalSince1970: 1_800_000_000)
    var made = 0
    for launch in 0..<5 {
      let r = reporter(sent, store: store, now: { t })
      for i in 0..<5 where r.report(Boom(why: "l\(launch)e\(i)")) { made += 1 }
    }
    #expect(made == ErrorReporter.perDay)
    // the next UTC day counts afresh
    t += 24 * 60 * 60
    #expect(reporter(sent, store: store, now: { t }).report(Boom(why: "tomorrow")))
  }

  @Test func offWhenNotAReleaseBuildOrSwitchedOff() async {
    let sent = Sent()
    #expect(!reporter(sent, allowed: false).report(Boom()))
    let r = reporter(sent)
    r.isOn = { false }
    #expect(!r.report(Boom()))
    // the app's own reporter, in a test (a debug build), never sends
    #expect(!ErrorReporter.shared.report(Boom(why: "never sent")))
    try? await Task.sleep(for: .milliseconds(20))
    #expect(sent.requests.isEmpty)
  }

  @Test func errorsTheAppSaysInItsOwnWordsAreNotReported() {
    #expect(!ErrorReporter.worth(OldMatch(engine: "1.12")))
    #expect(!ErrorReporter.worth(BadNamesMatch()))
    #expect(!ErrorReporter.worth(PitchError("closed")))
    #expect(!ErrorReporter.worth(URLError(.notConnectedToInternet)))
    #expect(!ErrorReporter.worth(CancellationError()))
    #expect(!ErrorReporter.worth(EngineError.notCarried("1.12")))
    #expect(ErrorReporter.worth(EngineError.call(method: "frame", message: "attempt to index a nil value")))
    #expect(ErrorReporter.worth(Boom()))
  }
}

@Suite struct CrashReportsTests {
  @Test func aCrashIsItsTypeAndSignalAlone() {
    #expect(CrashReports.message(exceptionType: 1, signal: 11, exceptionClass: nil) == "Crash: EXC_BAD_ACCESS SIGSEGV")
    #expect(
      CrashReports.message(exceptionType: 10, signal: 6, exceptionClass: "NSInvalidArgumentException")
        == "Crash: EXC_CRASH SIGABRT NSInvalidArgumentException")
    #expect(CrashReports.message(exceptionType: 99, signal: 31, exceptionClass: nil) == "Crash: exception 99 signal 31")
    // a class that is not a plain name is left out
    #expect(CrashReports.message(exceptionType: nil, signal: nil, exceptionClass: "a b /Users/x") == "Crash: unknown")
  }
}

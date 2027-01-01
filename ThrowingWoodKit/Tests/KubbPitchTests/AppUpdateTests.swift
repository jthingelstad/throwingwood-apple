import Foundation
import Testing

@testable import KubbPitch

// /versions.json (the web's docs/VERSIONS.md) read by this build: each state from a
// stubbed file, a missing or malformed file changing nothing, and a few asks a day at
// most. No test reaches the network: every fetch is a stub.
@MainActor @Suite struct AppUpdateTests {
  nonisolated static func file(
    appStore: String = "1.1.0", onlinePlay: String? = "1.0.0", supported: String? = nil, schema: Int = 1
  ) -> Data {
    func field(_ v: String?) -> String { v.map { "\"\($0)\"" } ?? "null" }
    return Data(
      """
      {"schema":\(schema),"ios":{"appStore":"\(appStore)","onlinePlay":\(field(onlinePlay)),"supported":\(field(supported))},\
      "web":{"version":"1.8.1","engines":["1.5.0","1.4.2","1.0.0"]}}
      """.utf8)
  }
  nonisolated static func versions(_ data: Data) -> AppVersions { AppVersions.parse(data)! }

  @Test func theSitesFileReads() {
    let v = Self.versions(Self.file())
    #expect(v.appStore == AppVersion("1.1.0"))
    #expect(v.onlinePlay == AppVersion("1.0.0"))
    #expect(v.supported == nil)
  }

  @Test func eachStateFromTheFile() {
    func state(_ app: String, _ data: Data) -> UpdateState { .of(app: app, versions: Self.versions(data)) }
    // the App Store's own version, and a TestFlight build newer than it: nothing to say
    #expect(state("1.1.0", Self.file()) == .current)
    #expect(state("1.2.0", Self.file()) == .current)
    // an older build: a quiet line on home
    #expect(state("1.0.0", Self.file()) == .available)
    #expect(state("1.1.0", Self.file(appStore: "1.1.1")) == .available)
    #expect(state("1.9.0", Self.file(appStore: "1.10.0")) == .available)
    // older than the oldest that plays online: online play is held
    #expect(state("1.0.0", Self.file(onlinePlay: "1.1.0")) == .updateToPlayOnline)
    #expect(state("1.1.0", Self.file(onlinePlay: "1.1.0")) == .current)
    // older than the oldest supported (set only by the owner): the launch card
    #expect(state("1.0.0", Self.file(onlinePlay: "1.1.0", supported: "1.1.0")) == .updateToKeepPlaying)
    #expect(state("1.1.0", Self.file(onlinePlay: "1.1.0", supported: "1.1.0")) == .current)
    // null floors hold nothing back
    #expect(state("0.1.0", Self.file(onlinePlay: nil, supported: nil)) == .available)
    #expect(UpdateState.updateToPlayOnline.blocksOnline && UpdateState.updateToKeepPlaying.blocksOnline)
    #expect(!UpdateState.available.blocksOnline && !UpdateState.current.blocksOnline)
  }

  @Test func aMissingOrMalformedFileChangesNothing() {
    // no file, and an app version that is not one, are `current`
    #expect(UpdateState.of(app: "1.0.0", versions: nil) == .current)
    #expect(UpdateState.of(app: "1.0", versions: Self.versions(Self.file(supported: "1.1.0"))) == .current)
    let bad: [Data] = [
      Data(),
      Data("not json".utf8),
      Data("[]".utf8),
      Data(#"{"ios":{"appStore":"1.1.0"}}"#.utf8),  // no schema
      Self.file(schema: 2),  // a schema this build does not know
      Data(#"{"schema":true,"ios":{"appStore":"1.1.0"}}"#.utf8),
      Data(#"{"schema":"1","ios":{"appStore":"1.1.0"}}"#.utf8),
      Data(#"{"schema":1}"#.utf8),
      Self.file(appStore: "1.1"),
      Self.file(appStore: "v1.1.0"),
      Self.file(appStore: "1.1.0-beta"),
      Self.file(onlinePlay: "soon"),
      Data(#"{"schema":1,"ios":{"appStore":"1.1.0","onlinePlay":110}}"#.utf8),
      // never sent to a version the App Store does not have
      Self.file(appStore: "1.1.0", onlinePlay: "1.2.0"),
      Self.file(appStore: "1.1.0", supported: "1.2.0"),
      Data(repeating: 0x20, count: AppVersions.maxBytes + 1),
    ]
    for data in bad { #expect(AppVersions.parse(data) == nil, "\(String(decoding: data.prefix(80), as: UTF8.self))") }
    // fields it does not know are left alone; missing floors are no floors
    let more = Data(#"{"schema":1,"ios":{"appStore":"1.1.0","later":"x"},"android":{}}"#.utf8)
    #expect(AppVersions.parse(more) == AppVersions(appStore: AppVersion("1.1.0")!))
  }

  @Test func versionsCompareByPart() {
    #expect(AppVersion("1.10.0")! > AppVersion("1.9.9")!)
    #expect(AppVersion("2.0.0")! > AppVersion("1.99.99")!)
    #expect(AppVersion("1.2.0") == AppVersion("1.2.0"))
    for text in ["", "1", "1.2", "1.2.3.4", "1..2", "a.b.c", "1.2.-3", " 1.2.3", "١.٢.٣"] {
      #expect(AppVersion(text) == nil, "\(text)")
    }
  }

  /// A store of its own, a clock and a stubbed site.
  final class Site: @unchecked Sendable {
    var answer: Result<Data, Error> = .success(AppUpdateTests.file())
    var asks = 0
    var urls: [URL] = []
  }
  func check(app: String = "1.0.0", site: Site, store: UserDefaults, clock: @escaping () -> Date) -> UpdateCheck {
    UpdateCheck(
      url: URL(string: "http://127.0.0.1:4322/versions.json")!, app: app, store: store,
      fetch: { url in
        site.asks += 1
        site.urls.append(url)
        return try site.answer.get()
      }, now: clock)
  }
  func freshStore() -> UserDefaults {
    let name = "AppUpdateTests.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    return d
  }

  @Test func asksAFewTimesADayAndKeepsTheLastGoodAnswer() async {
    let site = Site()
    let store = freshStore()
    var t = Date(timeIntervalSince1970: 1_800_000_000)
    let c = check(site: site, store: store, clock: { t })
    var told: [UpdateState] = []
    c.onChange = { told.append($0) }
    #expect(c.state == .current)
    #expect(await c.ask())
    #expect(c.state == .available)
    #expect(told == [.available])
    #expect(site.urls == [URL(string: "http://127.0.0.1:4322/versions.json")!])
    // launch, PLAY ONLINE and a return to the app soon after: no more asks
    t += 60
    #expect(await !c.ask())
    t += UpdateCheck.every - 120
    #expect(await !c.ask())
    #expect(site.asks == 1)
    // hours later it asks again
    t += 120
    site.answer = .success(Self.file(onlinePlay: "1.1.0"))
    #expect(await c.ask())
    #expect(c.state == .updateToPlayOnline)
    #expect(told == [.available, .updateToPlayOnline])
    // the next launch reads what was kept, before and without asking (offline)
    let later = check(site: site, store: store, clock: { t })
    #expect(later.state == .updateToPlayOnline)
  }

  @Test func aFailedOrMalformedAskChangesNothing() async {
    let site = Site()
    let store = freshStore()
    var t = Date(timeIntervalSince1970: 1_800_000_000)
    let c = check(site: site, store: store, clock: { t })
    #expect(await c.ask())
    #expect(c.state == .available)
    // hours on, offline: what was shown stays, and it tries again only after a while
    t += UpdateCheck.every
    site.answer = .failure(URLError(.notConnectedToInternet))
    #expect(await c.ask())
    #expect(c.state == .available)
    t += 60
    #expect(await !c.ask())
    // then a broken file: still nothing changes, and nothing broken is kept
    t += UpdateCheck.retry
    site.answer = .success(Data("<html>".utf8))
    #expect(await c.ask())
    #expect(c.state == .available)
    #expect(check(site: site, store: store, clock: { t }).state == .available)
    #expect(site.asks == 3)
  }

  @Test func noFileEverMeansNothingToSay() async {
    let site = Site()
    site.answer = .failure(URLError(.cannotFindHost))
    let c = check(app: "0.1.0", site: site, store: freshStore(), clock: Date.init)
    #expect(await c.ask())
    #expect(c.state == .current)
    #expect(c.versions == nil)
  }

  /// Sign in waits for the file: a first launch offline does not wait half an hour.
  @Test func withNoFileEverReadItAsksAgainAtOnce() async {
    let site = Site()
    let store = freshStore()
    let t = Date(timeIntervalSince1970: 1_800_000_000)
    site.answer = .failure(URLError(.notConnectedToInternet))
    #expect(await check(site: site, store: store, clock: { t }).ask())
    // the app opened again a moment later, the site back
    site.answer = Site().answer
    let c = check(site: site, store: store, clock: { t })
    #expect(await c.ask())
    #expect(c.settings != nil)
    #expect(await !c.ask())
    #expect(site.asks == 2)
    #expect(UpdateCheck.firstWait(0) == 15)
    #expect(UpdateCheck.firstWait(1) == 30)
    #expect(UpdateCheck.firstWait(50) == UpdateCheck.retry)
  }

  /// An app first opened with no network, and left open: it asks again by itself, more and
  /// more slowly, and stops once it has read the file.
  @Test func goesOnAskingUntilAFileIsRead() async {
    let site = Site()
    let good = site.answer
    site.answer = .failure(URLError(.notConnectedToInternet))
    let c = check(site: site, store: freshStore(), clock: { Date(timeIntervalSince1970: 1_800_000_000) })
    await c.ask()
    #expect(c.settings == nil)
    var waits: [TimeInterval] = []
    await c.askUntilRead { wait in
      waits.append(wait)
      if waits.count == 3 { site.answer = good } // the network is back
    }
    #expect(waits == [15, 30, 60])
    #expect(site.asks == 4)
    #expect(c.settings != nil)
    // with a file kept there is nothing to wait for
    await c.askUntilRead { _ in Issue.record("no wait with a file kept") }
    #expect(site.asks == 4)
  }

  @Test func askingStopsWhenItsTaskIsCancelled() async {
    let site = Site()
    site.answer = .failure(URLError(.notConnectedToInternet))
    let c = check(site: site, store: freshStore(), clock: { Date(timeIntervalSince1970: 1_800_000_000) })
    await c.askUntilRead { _ in throw CancellationError() }
    #expect(site.asks == 0)
  }

  @Test func aClockSetBackAsksAgain() async {
    let site = Site()
    var t = Date(timeIntervalSince1970: 1_800_000_000)
    let c = check(site: site, store: freshStore(), clock: { t })
    #expect(await c.ask())
    t -= 24 * 60 * 60
    #expect(await c.ask())
    #expect(site.asks == 2)
  }
}

// The rest of /versions.json (the web's docs/VERSIONS.md "What the Apple apps mirror"):
// each platform's block, the pitch server and its checks, the switches and the
// announcement, and the defaults when any part is absent.
@MainActor @Suite struct RemoteSettingsTests {
  static func json(_ text: String) -> Data { Data(text.utf8) }
  static func read(_ text: String, _ platform: ApplePlatform = .ios) -> RemoteSettings? {
    RemoteSettings.parse(json(text), platform: platform)
  }
  /// The web's file as it stands (src/site/versions.mjs), every part filled.
  static let whole = """
    {"schema":1,\
    "ios":{"appStore":"2.0.0","onlinePlay":"1.9.0","supported":null},\
    "tvos":{"appStore":null,"onlinePlay":null,"supported":null},\
    "visionos":{"appStore":"2.0.0","onlinePlay":null,"supported":null},\
    "pitch":{"servers":["wss://pitch.throwingwood.workers.dev","wss://kubb-pitch.throwingwood.workers.dev"]},\
    "features":{"reels":true,"share":true,"openGames":true,"bestOf":true,"holler":false,"errorReports":true},\
    "announcement":null,\
    "web":{"version":"2.0.0","engines":["1.13.10"]}}
    """

  @Test func eachPlatformReadsItsOwnBlock() throws {
    let ios = try #require(Self.read(Self.whole, .ios))
    #expect(ios.versions == AppVersions(appStore: AppVersion("2.0.0")!, onlinePlay: AppVersion("1.9.0")))
    // the TV is in no store: its block says nothing, and the rest of the file still counts
    let tv = try #require(Self.read(Self.whole, .tvos))
    #expect(tv.versions == nil)
    #expect(UpdateState.of(app: "1.0.0", versions: tv.versions) == .current)
    #expect(tv.pitchServer == URL(string: "wss://pitch.throwingwood.workers.dev"))
    let vision = try #require(Self.read(Self.whole, .visionos))
    #expect(vision.versions == AppVersions(appStore: AppVersion("2.0.0")!))
    #expect(UpdateState.of(app: "1.9.0", versions: vision.versions) == .available)
    // a block missing or not valid says nothing; the file is still read
    let bad = try #require(Self.read(#"{"schema":1,"ios":{"appStore":"2.0"},"announcement":"Hi"}"#))
    #expect(bad.versions == nil && bad.announcement == "Hi")
    #expect(Self.read(#"{"schema":1}"#, .visionos) == RemoteSettings())
  }

  @Test func aFileThisBuildCannotReadIsNoFile() {
    for text in ["", "[]", "nope", #"{"schema":2,"ios":{"appStore":"2.0.0"}}"#, #"{"schema":true}"#, #"{"schema":"1"}"#] {
      #expect(Self.read(text) == nil, "\(text)")
    }
    #expect(RemoteSettings.parse(Data(repeating: 0x20, count: AppVersions.maxBytes + 1)) == nil)
  }

  @Test func thePitchServerIsTheFirstAnAppMayTake() {
    func server(_ list: String) -> URL? { Self.read(#"{"schema":1,"pitch":{"servers":\#(list)}}"#)?.pitchServer }
    #expect(server(#"["wss://next.throwingwood.workers.dev","wss://pitch.throwingwood.workers.dev"]"#)
      == URL(string: "wss://next.throwingwood.workers.dev"))
    // each that is not a bare wss:// workers.dev address under throwingwood is passed over
    for bad in [
      "ws://pitch.throwingwood.workers.dev", "https://pitch.throwingwood.workers.dev",
      "wss://pitch.throwingwood.workers.dev/", "wss://pitch.throwingwood.workers.dev:443",
      "wss://pitch.throwingwood.workers.dev/p?x=1", "wss://pitch.throwingwood.workers.dev#a",
      "wss://user@pitch.throwingwood.workers.dev", "wss://pitch.evil.workers.dev",
      "wss://pitch.throwingwood.workers.dev.evil.com", "wss://a.b.throwingwood.workers.dev",
      "wss://PITCH.throwingwood.workers.dev", "wss://throwingwood.workers.dev", " wss://pitch.throwingwood.workers.dev",
    ] {
      #expect(server(#"["\#(bad)","wss://ok.throwingwood.workers.dev"]"#) == URL(string: "wss://ok.throwingwood.workers.dev"), "\(bad)")
      #expect(server(#"["\#(bad)"]"#) == nil, "\(bad)")
    }
    #expect(server(#"[1,null,{}]"#) == nil)
    #expect(server(#""wss://pitch.throwingwood.workers.dev""#) == nil)
    #expect(Self.read(#"{"schema":1}"#)?.pitchServer == nil)
  }

  @Test func noneSuchIsTheBuildsOwnServer() {
    let next = URL(string: "wss://next.throwingwood.workers.dev")!
    let file = RemoteSettings(pitchServer: next)
    #if targetEnvironment(simulator) || DEBUG
      // a debug or simulator build keeps its own and never takes the file's
      #expect(PitchEndpoints.server(from: file) == PitchEndpoints.server)
    #else
      // the optimized kit tests (the release check's, on the Mac) take the file's, as a
      // device's release build does
      #expect(PitchEndpoints.server(from: file) == next)
    #endif
    #expect(PitchEndpoints.server(from: nil) == PitchEndpoints.server)
  }

  @Test func aFeatureIsOffOnlyWhenExactlyFalse() throws {
    let s = try #require(
      Self.read(
        #"{"schema":1,"features":{"share":false,"openGames":"false","bestOf":null,"later":false}}"#))
    #expect(s.off == [.share])
    #expect(!s.isOn(.share))
    for f in [RemoteFeature.openGames, .bestOf, .errorReports] { #expect(s.isOn(f), "\(f)") }
    // `reels` is a name this build does not know (the reels went in web 3.0.24): ignored
    #expect(try #require(Self.read(#"{"schema":1,"features":{"reels":false}}"#)).off.isEmpty)
    // so is `holler` (the Holler is gone, 2026-12-21; the web keeps it false for older apps)
    #expect(try #require(Self.read(#"{"schema":1,"features":{"holler":false}}"#)).off.isEmpty)
    #expect(try #require(Self.read(#"{"schema":1,"features":{"errorReports":false}}"#)).off == [.errorReports])
    #expect(try #require(Self.read(#"{"schema":1,"features":[false]}"#)).off.isEmpty)
    // no file at all: everything on
    let check = UpdateCheck(url: URL(string: "http://127.0.0.1:9/versions.json")!, app: "2.0.0", store: freshStore())
    for f in RemoteFeature.allCases { #expect(check.isOn(f)) }
    #expect(check.announcement == nil)
  }

  @Test func theAnnouncementIsOnePlainLine() {
    func line(_ value: String) -> String? { Self.read(#"{"schema":1,"announcement":\#(value)}"#)?.announcement }
    #expect(line(#""Tournament this Saturday.""#) == "Tournament this Saturday.")
    #expect(line(#""\#(String(repeating: "k", count: 120))""#)?.count == 120)
    // a character is a code point: 120 of them, wide ones too
    #expect(line(#""\#(String(repeating: "é", count: 120))""#) != nil)
    for bad in [
      #""""#, #""   ""#, #""\#(String(repeating: "k", count: 121))""#, #""two\nlines""#, #""tab\there""#,
      #""a b""#, #""a b""#, #""bell\u0007""#, #""del\u007f""#, "null", "12", "true", #"["x"]"#,
    ] {
      #expect(line(bad) == nil, "\(bad)")
    }
  }

  @Test func closingAnAnnouncementHidesThatTextForGood() {
    let store = freshStore()
    #expect(ClosedAnnouncements.shown("A", store: store) == "A")
    ClosedAnnouncements.close("A", store: store)
    #expect(ClosedAnnouncements.shown("A", store: store) == nil)
    // a different text shows afresh, and closing it keeps the first closed
    #expect(ClosedAnnouncements.shown("B", store: store) == "B")
    ClosedAnnouncements.close("B", store: store)
    #expect(ClosedAnnouncements.shown("A", store: store) == nil)
    #expect(ClosedAnnouncements.shown(nil, store: store) == nil)
  }

  @Test func theCheckHoldsTheWholeFileAndTellsWhenItChanges() async {
    final class Answer: @unchecked Sendable { var data = Data() }
    let answer = Answer()
    answer.data = Self.json(Self.whole)
    let store = freshStore()
    var t = Date(timeIntervalSince1970: 1_800_000_000)
    let c = UpdateCheck(
      url: URL(string: "http://127.0.0.1:9/versions.json")!, app: "2.0.0", store: store,
      fetch: { _ in answer.data }, now: { t })
    var told: [RemoteSettings] = []
    c.onSettings = { told.append($0) }
    #expect(await c.ask())
    #expect(c.isOn(.bestOf) && c.announcement == nil && told.count == 1)
    t += UpdateCheck.every
    answer.data = Self.json(
      Self.whole.replacingOccurrences(of: #""bestOf":true"#, with: #""bestOf":false"#)
        .replacingOccurrences(of: #""announcement":null"#, with: #""announcement":"Hello""#))
    #expect(await c.ask())
    #expect(!c.isOn(.bestOf) && c.announcement == "Hello" && told.count == 2)
    // the same file again tells nothing new
    t += UpdateCheck.every
    #expect(await c.ask())
    #expect(told.count == 2)
    // a later launch reads the kept file, with no ask
    let later = UpdateCheck(url: c.url, app: "2.0.0", store: store, fetch: { _ in throw URLError(.notConnectedToInternet) })
    #expect(!later.isOn(.bestOf) && later.announcement == "Hello")
  }

  func freshStore() -> UserDefaults {
    let name = "RemoteSettingsTests.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    return d
  }
}

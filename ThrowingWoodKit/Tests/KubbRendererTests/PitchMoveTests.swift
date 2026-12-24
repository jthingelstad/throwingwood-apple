import Foundation
import KubbPitch
import Testing
@testable import KubbRenderer

@MainActor struct PitchMoveTests {
  @Test func aMovedTVWatcherWaitsOnlyForAnEmptyKubbPitchAndStopsAtTwelve() throws {
    let source = try #require(PitchLink("k7mpq2rstwxy"))
    let target = "kjk4t4fuewp2"
    let player = try #require(PitchMove(code: target, variant: nil, from: source, current: "baseball"))
    #expect(PitchMove.Watcher(player) == nil)
    let moved = try #require(PitchMove(code: target, variant: nil, from: source.observing(true), current: "speed"))
    var watcher = try #require(PitchMove.Watcher(moved))
    #expect(watcher.retry(source.observing(true), stage: .noGame) == nil)
    #expect(watcher.retry(player.link, stage: .noGame) == nil)
    #expect(watcher.retry(moved.link, stage: .match) == nil)
    #expect(watcher.retry(moved.link, stage: .notFound) == nil)
    for _ in 1...11 {
      watcher = try #require(watcher.retry(moved.link, stage: .noGame))
      #expect(watcher.link.observe)
    }
    #expect(watcher.retry(moved.link, stage: .noGame) == nil)
  }

  /// A TV watching Kubb goes with the group only when it can watch the mode.
  @Test func aWatcherFollowsAGroupToAModeItMayWatch() async throws {
    let source = try #require(PitchLink("k7mpq2rstwxy")).observing(true)
    let target = try #require(PitchMove(code: "kjk4t4fuewp2", variant: "speed", from: source, current: nil))
    func api(_ body: String, status: Int = 200) -> AccountAPI {
      AccountAPI(base: URL(string: "http://127.0.0.1:8798/api/")!, appVersion: "4.0.0", session: MemoryAccountSession(),
        fetch: { (Data(body.utf8), HTTPURLResponse(url: $0.url!, statusCode: status, httpVersion: nil,
          headerFields: ["Content-Type": "application/json"])!) })
    }
    let real = api(#"{"pitch":{"code":"kjk4t4fuewp2","mode":"invite","variant":"speed","scene":"speedway","game":"kingrace"}}"#)
    #expect(await PitchMove.follows(target, signedIn: true, offers: { $0 == "speed" }, api: real))
    #expect(await !PitchMove.follows(target, signedIn: false, offers: { _ in true }, api: real))
    #expect(await !PitchMove.follows(target, signedIn: true, offers: { _ in false }, api: real))
    #expect(await !PitchMove.follows(nil, signedIn: true, offers: { _ in true }, api: real))
    #expect(await !PitchMove.follows(target, signedIn: true, offers: { _ in true }, api: api("{}", status: 503)))
  }

  @Test func onlyASeparateSupportedPitchGetsTheWatcher() throws {
    let source = try #require(PitchLink("k7mpq2rstwxy")).observing(true)
    let target = "kjk4t4fuewp2"
    let proposed = try #require(PitchMove(code: target, variant: "speed", from: source, current: "power"))
    #expect(proposed.link.observe)
    #expect(proposed.link.code == target)
    #expect(PitchMove(code: source.code, variant: "speed", from: source, current: "power") == nil)
    #expect(PitchMove(code: target, variant: "power", from: source, current: "power") == nil)
    #expect(PitchMove(code: target, variant: "other", from: source, current: "power") == nil)
    #expect(PitchMove(code: source.url.absoluteString, variant: nil, from: source, current: "power") == nil)
    let yes = try JSONNode.parse(#"{"code":"kjk4t4fuewp2","variant":"speed","scene":"speedway","game":"kingrace"}"#)
    #expect(proposed.matches(yes))
    for no in [
      #"{"code":"kjk4t4fuewp2","variant":"speed","scene":"speedway","game":"many"}"#,
      #"{"code":"kjk4t4fuewp2","variant":"speed","scene":"day"}"#,
      #"{"code":"kjk4t4fuewp2","variant":"power","scene":"forge"}"#,
      #"{"code":"k7mpq2rstwxy","variant":"speed","scene":"speedway"}"#,
      #"{"code":"kjk4t4fuewp2","variant":"speed","scene":"speedway","faded":1}"#,
    ] { #expect(try !proposed.matches(JSONNode.parse(no))) }
    let ordinary = try #require(PitchMove(code: target, variant: nil, from: source.observing(false), current: "power"))
    #expect(!ordinary.link.observe)
    #expect(try ordinary.matches(JSONNode.parse(#"{"code":"kjk4t4fuewp2","scene":"day"}"#)))
    #expect(!ordinary.matches(yes))
  }
}

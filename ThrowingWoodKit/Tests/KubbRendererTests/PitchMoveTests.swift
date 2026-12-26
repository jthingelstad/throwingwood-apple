import Foundation
import KubbPitch
import Testing
@testable import KubbRenderer

@MainActor struct PitchMoveTests {
  @Test func aMovedTVWatcherWaitsOnlyForAnEmptyKubbPitchAndStopsAtTwelve() throws {
    let source = try #require(PitchLink("k7mpq2rstwxy"))
    let target = "kjk4t4fuewp2"
    let player = try #require(PitchMove(code: target, plays: PitchGame(nil)!, from: source, current: PitchGame("baseball")!))
    #expect(try PitchMove.Watcher(player) == nil)
    let moved = try #require(PitchMove(code: target, plays: PitchGame(nil)!, from: source.observing(true), current: PitchGame("speed")!))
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

  /// A watcher goes with the group, with an account or none, but never to a paused mode.
  @Test func aWatcherFollowsAGroupToAModeItMayWatch() async throws {
    let source = try #require(PitchLink("k7mpq2rstwxy")).observing(true)
    let target = try #require(PitchMove(code: "kjk4t4fuewp2", plays: PitchGame("speed")!, from: source, current: PitchGame(nil)!))
    func api(_ body: String, status: Int = 200) -> AccountAPI {
      AccountAPI(base: URL(string: "http://127.0.0.1:8798/api/")!, appVersion: "4.0.0", session: MemoryAccountSession(),
        fetch: { (Data(body.utf8), HTTPURLResponse(url: $0.url!, statusCode: status, httpVersion: nil,
          headerFields: ["Content-Type": "application/json"])!) })
    }
    let real = api(#"{"pitch":{"code":"kjk4t4fuewp2","mode":"invite","variant":"speed","scene":"speedway","game":"kingrace"}}"#)
    #expect(await PitchMove.follows(target, offers: { $0 == "speed" }, api: real))
    #expect(await !PitchMove.follows(target, offers: { _ in false }, api: real))
    #expect(await !PitchMove.follows(nil, offers: { _ in true }, api: real))
    #expect(await !PitchMove.follows(target, offers: { _ in true }, api: api("{}", status: 503)))
  }

  @Test func onlyASeparateSupportedPitchGetsTheWatcher() throws {
    let source = try #require(PitchLink("k7mpq2rstwxy")).observing(true)
    let target = "kjk4t4fuewp2"
    let proposed = try #require(PitchMove(code: target, plays: PitchGame("speed")!, from: source, current: PitchGame("power")!))
    #expect(proposed.link.observe)
    #expect(proposed.link.code == target)
    #expect(try PitchMove(code: source.code, plays: PitchGame("speed")!, from: source, current: PitchGame("power")!) == nil)
    #expect(try PitchMove(code: target, plays: PitchGame("power")!, from: source, current: PitchGame("power")!) == nil)
    #expect(PitchGame("other") == nil)
    #expect(try PitchMove(code: source.url.absoluteString, plays: PitchGame(nil)!, from: source, current: PitchGame("power")!) == nil)
    let yes = try JSONNode.parse(#"{"code":"kjk4t4fuewp2","variant":"speed","scene":"speedway","game":"kingrace"}"#)
    #expect(proposed.matches(yes))
    for no in [
      #"{"code":"kjk4t4fuewp2","variant":"speed","scene":"speedway","game":"many"}"#,
      #"{"code":"kjk4t4fuewp2","variant":"speed","scene":"day"}"#,
      #"{"code":"kjk4t4fuewp2","variant":"power","scene":"forge"}"#,
      #"{"code":"k7mpq2rstwxy","variant":"speed","scene":"speedway"}"#,
      #"{"code":"kjk4t4fuewp2","variant":"speed","scene":"speedway","faded":1}"#,
    ] { #expect(try !proposed.matches(JSONNode.parse(no))) }
    let ordinary = try #require(PitchMove(code: target, plays: PitchGame(nil)!, from: source.observing(false), current: PitchGame("power")!))
    #expect(!ordinary.link.observe)
    #expect(try ordinary.matches(JSONNode.parse(#"{"code":"kjk4t4fuewp2","scene":"day"}"#)))
    #expect(!ordinary.matches(yes))
  }
}

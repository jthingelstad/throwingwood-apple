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
